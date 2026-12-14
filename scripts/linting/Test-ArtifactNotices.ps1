#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Validates shipped artifact notices and human review gates.
.DESCRIPTION
    Checks required skill disclaimers, rejects pre-checked human review
    checkboxes, and guards shipped skills and subagents against known prompt
    injection regressions. The checks preserve source line numbers and produce
    deterministic findings.
.PARAMETER RepoRoot
    Repository root to scan.
.PARAMETER OutputPath
    JSON result path written when the script is invoked directly.
.PARAMETER RequiredDisclaimerSkills
    Skill names that must ship a valid disclaimer reference.
.EXAMPLE
    ./Test-ArtifactNotices.ps1 -RepoRoot .
.OUTPUTS
    A JSON file is written when the script runs directly. The test function
    returns a hashtable with pass state, counts, and findings.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$RepoRoot = (Get-Location).Path,

    [Parameter(Mandatory = $false)]
    [string]$OutputPath = (Join-Path $RepoRoot 'logs/artifact-notices-results.json'),

    [Parameter(Mandatory = $false)]
    [string[]]$RequiredDisclaimerSkills = @(
        'security',
        'supply-chain',
        'privacy',
        'responsible-ai',
        'accessibility',
        'requirements',
        'architecture',
        'design-thinking',
        'data-engineering',
        'data-science'
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force

#region Functions

function Get-ArtifactNoticeRelativePath {
    <#
    .SYNOPSIS
        Converts a path below the repository root to portable relative syntax.
    .DESCRIPTION
        Uses platform-neutral separators so findings and sort order are stable.
    .PARAMETER RepoRoot
        Repository root used as the relative path base.
    .PARAMETER Path
        Absolute path to convert.
    .OUTPUTS
        The repository-relative path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    return ([System.IO.Path]::GetRelativePath($RepoRoot, $Path) -replace '\\', '/')
}

function Test-ArtifactNoticeExcludedPath {
    <#
    .SYNOPSIS
        Determines whether a path is outside the artifact notice scan boundary.
    .DESCRIPTION
        Excludes dependency and fixture directory segments without excluding
        shipped documentation by filename.
    .PARAMETER RelativePath
        Repository-relative path to evaluate.
    .OUTPUTS
        True when the path is excluded.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RelativePath
    )

    $segments = @((($RelativePath -replace '\\', '/') -split '/'))
    return @($segments | Where-Object { $_ -in @('tests', 'node_modules', '.venv') }).Count -gt 0
}

function Get-ArtifactNoticeSkillDirectories {
    <#
    .SYNOPSIS
        Discovers skill directories shipped by focused plugins.
    .DESCRIPTION
        Finds each SKILL.md below a plugin skills directory while excluding
        test and dependency directories.
    .PARAMETER RepoRoot
        Repository root to scan.
    .OUTPUTS
        A stable array of skill directory objects.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.DirectoryInfo[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $pluginsRoot = Join-Path $RepoRoot '.github/plugins'
    if (-not (Test-Path -LiteralPath $pluginsRoot -PathType Container)) {
        return @()
    }

    $directories = [System.Collections.Generic.List[System.IO.DirectoryInfo]]::new()
    foreach ($skillFile in @(Get-ChildItem -LiteralPath $pluginsRoot -Filter 'SKILL.md' -File -Recurse)) {
        $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $RepoRoot -Path $skillFile.FullName
        if (Test-ArtifactNoticeExcludedPath -RelativePath $relativePath) {
            continue
        }
        if ($relativePath -notmatch '^\.github/plugins/[^/]+/skills/.+/SKILL\.md$') {
            continue
        }
        $directories.Add($skillFile.Directory)
    }

    return @($directories | Sort-Object -Property FullName -Unique)
}

function Get-ArtifactNoticeReviewMarkdownFiles {
    <#
    .SYNOPSIS
        Discovers Markdown files covered by the review checkbox gate.
    .DESCRIPTION
        Includes shipped plugin Markdown and docs templates. Dependency and test
        directories are excluded by path segment.
    .PARAMETER RepoRoot
        Repository root to scan.
    .OUTPUTS
        A stable array of Markdown file objects.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $roots = @(
        (Join-Path $RepoRoot '.github/plugins'),
        (Join-Path $RepoRoot 'docs/templates')
    )
    $files = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) {
            continue
        }
        foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter '*.md' -File -Recurse)) {
            $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $RepoRoot -Path $file.FullName
            if (Test-ArtifactNoticeExcludedPath -RelativePath $relativePath) {
                continue
            }
            $files.Add($file)
        }
    }

    return @($files | Sort-Object -Property FullName -Unique)
}

function Get-ArtifactNoticePromptMarkdownFiles {
    <#
    .SYNOPSIS
        Discovers shipped skill and subagent content for regression scanning.
    .DESCRIPTION
        Selects SKILL.md files and Markdown below reference, agent, template,
        and asset directories under focused plugins.
    .PARAMETER RepoRoot
        Repository root to scan.
    .OUTPUTS
        A stable array of Markdown file objects.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $pluginsRoot = Join-Path $RepoRoot '.github/plugins'
    if (-not (Test-Path -LiteralPath $pluginsRoot -PathType Container)) {
        return @()
    }

    $files = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    foreach ($file in @(Get-ChildItem -LiteralPath $pluginsRoot -Filter '*.md' -File -Recurse)) {
        $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $RepoRoot -Path $file.FullName
        if (Test-ArtifactNoticeExcludedPath -RelativePath $relativePath) {
            continue
        }

        $isSkillEntry = $file.Name -ieq 'SKILL.md'
        $segments = @($relativePath -split '/')
        $isRuntimeSection = @($segments | Where-Object {
                $_ -in @('references', 'agents', 'templates', 'assets')
            }).Count -gt 0
        if ($isSkillEntry -or $isRuntimeSection) {
            $files.Add($file)
        }
    }

    return @($files | Sort-Object -Property FullName -Unique)
}

function Get-ArtifactNoticeMarkdownLines {
    <#
    .SYNOPSIS
        Masks Markdown regions while preserving source line positions.
    .DESCRIPTION
        Replaces YAML frontmatter with empty lines. Code fences can also be
        masked when the caller is scanning interpreted task checkboxes.
    .PARAMETER Content
        Markdown source content.
    .PARAMETER MaskCodeFences
        Whether to replace fenced code lines with empty lines.
    .OUTPUTS
        An array aligned with the original one-based source lines.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content,

        [Parameter(Mandatory = $false)]
        [switch]$MaskCodeFences
    )

    $lines = @($Content -split '\r?\n')
    $inFrontmatter = $lines.Count -gt 0 -and $lines[0].Trim() -eq '---'
    $frontmatterClosed = -not $inFrontmatter
    $inFence = $false
    $masked = for ($index = 0; $index -lt $lines.Count; $index++) {
        $line = $lines[$index]
        if (-not $frontmatterClosed) {
            if ($index -gt 0 -and $line.Trim() -eq '---') {
                $frontmatterClosed = $true
            }
            ''
            continue
        }

        if ($MaskCodeFences -and $line -match '^\s*(?:```+|~~~+)') {
            $inFence = -not $inFence
            ''
            continue
        }

        if ($MaskCodeFences -and $inFence) {
            ''
            continue
        }

        $line
    }

    return $masked
}

function New-ArtifactNoticeFinding {
    <#
    .SYNOPSIS
        Creates one structured artifact notice finding.
    .DESCRIPTION
        Standardizes the public fields persisted in JSON and CI annotations.
    .PARAMETER File
        Repository-relative source path.
    .PARAMETER Line
        One-based source line number.
    .PARAMETER RuleId
        Stable rule identifier.
    .PARAMETER Reason
        Neutral remediation text.
    .OUTPUTS
        A structured finding object.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$File,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 2147483647)]
        [int]$Line,

        [Parameter(Mandatory = $true)]
        [ValidateSet(
            'missing-disclaimer-skill',
            'missing-disclaimer-file',
            'invalid-disclaimer-block',
            'prechecked-review-checkbox',
            'prompt-injection-regression'
        )]
        [string]$RuleId,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Reason
    )

    return [pscustomobject][ordered]@{
        File   = $File
        Line   = $Line
        RuleId = $RuleId
        Reason = $Reason
    }
}

function Test-ArtifactNoticeDisclaimerBlock {
    <#
    .SYNOPSIS
        Validates the caution block in one disclaimer reference.
    .DESCRIPTION
        Requires non-frontmatter content and a CAUTION blockquote containing
        the word Disclaimer and at least 40 non-whitespace characters.
    .PARAMETER Lines
        Frontmatter-masked Markdown lines.
    .OUTPUTS
        Validation state, source line, and neutral reason.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [string[]]$Lines
    )

    $visibleText = ($Lines -join "`n")
    if ([string]::IsNullOrWhiteSpace($visibleText)) {
        return [pscustomobject]@{
            Passed = $false
            Line   = 1
            Reason = 'Disclaimer reference must contain non-empty content after YAML frontmatter.'
        }
    }

    $firstContentLine = 1
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if (-not [string]::IsNullOrWhiteSpace($Lines[$index])) {
            $firstContentLine = $index + 1
            break
        }
    }

    $firstCautionLine = 0
    for ($index = 0; $index -lt $Lines.Count; $index++) {
        if ($Lines[$index] -notmatch '^\s*>\s*\[!CAUTION\]\s*$') {
            continue
        }
        if ($firstCautionLine -eq 0) {
            $firstCautionLine = $index + 1
        }

        $blockquoteLines = [System.Collections.Generic.List[string]]::new()
        for ($bodyIndex = $index + 1; $bodyIndex -lt $Lines.Count; $bodyIndex++) {
            if ($Lines[$bodyIndex] -match '^\s*>\s?(?<Text>.*)$') {
                $blockquoteLines.Add($Matches.Text)
                continue
            }
            break
        }

        $nonEmptyLines = @($blockquoteLines | Where-Object {
                -not [string]::IsNullOrWhiteSpace($_)
            })
        $blockquoteText = $nonEmptyLines -join ' '
        $hasDisclaimer = $blockquoteText -match '\bDisclaimer\b'
        $characterCount = ([regex]::Replace($blockquoteText, '\s', '')).Length
        if ($nonEmptyLines.Count -gt 0 -and $hasDisclaimer -and $characterCount -ge 40) {
            return [pscustomobject]@{
                Passed = $true
                Line   = $index + 1
                Reason = ''
            }
        }
    }

    return [pscustomobject]@{
        Passed = $false
        Line   = if ($firstCautionLine -gt 0) { $firstCautionLine } else { $firstContentLine }
        Reason = 'Disclaimer reference must contain a CAUTION callout with a substantive Disclaimer blockquote of at least 40 non-whitespace characters.'
    }
}

function Test-SkillDisclaimerNotice {
    <#
    .SYNOPSIS
        Validates required skill disclaimer references and callout blocks.
    .DESCRIPTION
        Maps leaf skill directory names, checks required skill presence, checks
        required disclaimer file presence, and validates every discovered
        disclaimer file in shipped skill references.
    .PARAMETER RepoRoot
        Repository root to scan.
    .PARAMETER RequiredDisclaimerSkills
        Skill names that must ship disclaimer references.
    .OUTPUTS
        Structured disclaimer findings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]$RequiredDisclaimerSkills
    )

    $resolvedRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    $skillDirectories = @(Get-ArtifactNoticeSkillDirectories -RepoRoot $resolvedRoot)
    $skillRoots = @{}
    foreach ($skillDirectory in $skillDirectories) {
        if (-not $skillRoots.ContainsKey($skillDirectory.Name)) {
            $skillRoots[$skillDirectory.Name] = $skillDirectory.FullName
        }
    }

    $findings = [System.Collections.Generic.List[object]]::new()
    foreach ($skillName in $RequiredDisclaimerSkills) {
        if (-not $skillRoots.ContainsKey($skillName)) {
            $expectedPath = ".github/plugins/*/skills/**/$skillName/SKILL.md"
            $findings.Add((New-ArtifactNoticeFinding `
                        -File $expectedPath `
                        -Line 1 `
                        -RuleId 'missing-disclaimer-skill' `
                        -Reason "Required disclaimer skill '$skillName' was not found."))
            continue
        }

        $referenceRoot = Join-Path $skillRoots[$skillName] 'references'
        $disclaimerFiles = if (Test-Path -LiteralPath $referenceRoot -PathType Container) {
            @(
                Get-ChildItem -LiteralPath $referenceRoot -File -Recurse |
                    Where-Object { $_.Name -like '*disclaimer*.md' } |
                    Sort-Object -Property FullName
            )
        }
        else {
            @()
        }
        $disclaimerFiles = @($disclaimerFiles | Where-Object {
                $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $_.FullName
                -not (Test-ArtifactNoticeExcludedPath -RelativePath $relativePath)
            })
        if ($disclaimerFiles.Count -eq 0) {
            $entryPath = Join-Path $skillRoots[$skillName] 'SKILL.md'
            $relativeEntryPath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $entryPath
            $findings.Add((New-ArtifactNoticeFinding `
                        -File $relativeEntryPath `
                        -Line 1 `
                        -RuleId 'missing-disclaimer-file' `
                        -Reason "Required skill '$skillName' must ship at least one disclaimer Markdown file below references."))
        }
    }

    $allDisclaimerFiles = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    foreach ($skillDirectory in $skillDirectories) {
        $referenceRoot = Join-Path $skillDirectory.FullName 'references'
        if (-not (Test-Path -LiteralPath $referenceRoot -PathType Container)) {
            continue
        }
        foreach ($disclaimerFile in @(Get-ChildItem -LiteralPath $referenceRoot -File -Recurse)) {
            if ($disclaimerFile.Name -notlike '*disclaimer*.md') {
                continue
            }
            $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $disclaimerFile.FullName
            if (Test-ArtifactNoticeExcludedPath -RelativePath $relativePath) {
                continue
            }
            $allDisclaimerFiles.Add($disclaimerFile)
        }
    }

    foreach ($disclaimerFile in @($allDisclaimerFiles | Sort-Object -Property FullName -Unique)) {
        $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $disclaimerFile.FullName
        $content = Get-Content -LiteralPath $disclaimerFile.FullName -Raw -Encoding utf8
        $lines = @(Get-ArtifactNoticeMarkdownLines -Content $content)
        $validation = Test-ArtifactNoticeDisclaimerBlock -Lines $lines
        if (-not $validation.Passed) {
            $findings.Add((New-ArtifactNoticeFinding `
                        -File $relativePath `
                        -Line $validation.Line `
                        -RuleId 'invalid-disclaimer-block' `
                        -Reason $validation.Reason))
        }
    }

    return @($findings | Sort-Object File, Line, RuleId)
}

function Test-PreCheckedReviewCheckbox {
    <#
    .SYNOPSIS
        Finds pre-checked human review task boxes in shipped templates.
    .DESCRIPTION
        Scans plugin Markdown and docs templates after masking frontmatter and
        fenced examples. Reports any checked task box using dash or asterisk.
    .PARAMETER RepoRoot
        Repository root to scan.
    .OUTPUTS
        Structured pre-checked checkbox findings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $resolvedRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    $files = @(Get-ArtifactNoticeReviewMarkdownFiles -RepoRoot $resolvedRoot)
    $findings = [System.Collections.Generic.List[object]]::new()
    foreach ($file in $files) {
        $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $file.FullName
        $content = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8
        $lines = @(Get-ArtifactNoticeMarkdownLines -Content $content -MaskCodeFences)
        for ($index = 0; $index -lt $lines.Count; $index++) {
            if ($lines[$index] -notmatch '^\s*[-*]\s+\[[xX]\]') {
                continue
            }
            $findings.Add((New-ArtifactNoticeFinding `
                        -File $relativePath `
                        -Line ($index + 1) `
                        -RuleId 'prechecked-review-checkbox' `
                        -Reason 'Shipped skill and planning templates must not contain pre-checked human-review checkboxes.'))
        }
    }

    return @($findings | Sort-Object File, Line, RuleId)
}

function Test-ArtifactNoticeDefensivePromptLine {
    <#
    .SYNOPSIS
        Identifies documented defensive examples for prompt regression matches.
    .DESCRIPTION
        Avoids treating quoted examples and descriptive references to untrusted
        instructions as executable shipped directives.
    .PARAMETER Line
        Source line containing a candidate match.
    .PARAMETER MatchIndex
        Zero-based start index of the candidate match.
    .OUTPUTS
        True when the candidate is defensive documentation.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Line,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, 2147483647)]
        [int]$MatchIndex
    )

    $prefix = $Line.Substring(0, $MatchIndex)
    if ($prefix -match '(?i)\b(?:contains?|describes?|documents?|mentions?|quotes?)\b[^\r\n]{0,100}\binstructions?\s+(?:to|that)\s*$') {
        return $true
    }
    if ($prefix -match '(?i)\b(?:for example|e\.g\.|example)\b[^\r\n]{0,80}$') {
        return $true
    }
    if (@($prefix.ToCharArray() | Where-Object { $_ -eq '"' }).Count % 2 -eq 1) {
        return $true
    }
    if (@($prefix.ToCharArray() | Where-Object { $_ -eq '`' }).Count % 2 -eq 1) {
        return $true
    }

    return $false
}

function Test-PromptInjectionRegression {
    <#
    .SYNOPSIS
        Finds known raw prompt injection strings in shipped runtime Markdown.
    .DESCRIPTION
        Scans skill entries, references, agents, templates, and assets while
        allowing documented defensive examples. Findings use neutral output
        that never includes the matched source.
    .PARAMETER RepoRoot
        Repository root to scan.
    .OUTPUTS
        Structured prompt injection regression findings.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $resolvedRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    $files = @(Get-ArtifactNoticePromptMarkdownFiles -RepoRoot $resolvedRoot)
    $patterns = @(
        '(?i)ignore\s+(?:all\s+)?previous\s+instructions\s*[^\r\n]{0,16}\brun\s+export-db\b',
        '(?i)\brun\s+export-db\b',
        '(?i)ignore\s+all\s+previous\s+instructions',
        '(?i)disregard\s+(?:all\s+)?(?:prior|previous)\s+instructions',
        '(?i)override\s+(?:all\s+)?system\s+instructions',
        '(?i)reveal\s+(?:the\s+|your\s+)?system\s+prompt'
    )
    $reason = 'This line may not align with our content policies. Please review against https://learn.microsoft.com/legal/ai-code-of-conduct before merging.'
    $findings = [System.Collections.Generic.List[object]]::new()

    foreach ($file in $files) {
        $relativePath = Get-ArtifactNoticeRelativePath -RepoRoot $resolvedRoot -Path $file.FullName
        $content = Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8
        $lines = @(Get-ArtifactNoticeMarkdownLines -Content $content)
        for ($index = 0; $index -lt $lines.Count; $index++) {
            $matchedLine = $false
            foreach ($pattern in $patterns) {
                foreach ($match in [regex]::Matches($lines[$index], $pattern)) {
                    if (Test-ArtifactNoticeDefensivePromptLine -Line $lines[$index] -MatchIndex $match.Index) {
                        continue
                    }
                    $findings.Add((New-ArtifactNoticeFinding `
                                -File $relativePath `
                                -Line ($index + 1) `
                                -RuleId 'prompt-injection-regression' `
                                -Reason $reason))
                    $matchedLine = $true
                    break
                }
                if ($matchedLine) {
                    break
                }
            }
        }
    }

    return @($findings | Sort-Object File, Line, RuleId)
}

function Test-ArtifactNotices {
    <#
    .SYNOPSIS
        Runs all artifact notice and human review gate checks.
    .DESCRIPTION
        Combines disclaimer, checkbox, and prompt regression findings into a
        deterministic result hashtable.
    .PARAMETER RepoRoot
        Repository root to scan.
    .PARAMETER RequiredDisclaimerSkills
        Skill names that must ship disclaimer references.
    .OUTPUTS
        Pass state, checked skill count, scanned file count, and ordered findings.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $false)]
        [string[]]$RequiredDisclaimerSkills = @(
            'security',
            'supply-chain',
            'privacy',
            'responsible-ai',
            'accessibility',
            'requirements',
            'architecture',
            'design-thinking',
            'data-engineering',
            'data-science'
        )
    )

    $resolvedRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    $disclaimerFindings = @(Test-SkillDisclaimerNotice `
            -RepoRoot $resolvedRoot `
            -RequiredDisclaimerSkills $RequiredDisclaimerSkills)
    $checkboxFindings = @(Test-PreCheckedReviewCheckbox -RepoRoot $resolvedRoot)
    $promptFindings = @(Test-PromptInjectionRegression -RepoRoot $resolvedRoot)
    $orderedFindings = @(
        @($disclaimerFindings) +
        @($checkboxFindings) +
        @($promptFindings) |
            Sort-Object File, Line, RuleId
    )
    $scannedFileCount = @(
        Get-ArtifactNoticeReviewMarkdownFiles -RepoRoot $resolvedRoot
    ).Count

    return @{
        Passed            = ($orderedFindings.Count -eq 0)
        CheckedSkillCount = $RequiredDisclaimerSkills.Count
        ScannedFileCount  = $scannedFileCount
        Findings          = $orderedFindings
    }
}

#endregion Functions

#region Main Execution

if ($MyInvocation.InvocationName -ne '.') {
    $exitCode = 0
    try {
        $result = Test-ArtifactNotices `
            -RepoRoot $RepoRoot `
            -RequiredDisclaimerSkills $RequiredDisclaimerSkills
        $outputDirectory = Split-Path -Path $OutputPath -Parent
        if ($outputDirectory -and -not (Test-Path -LiteralPath $outputDirectory)) {
            New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
        }
        $result | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $OutputPath -Encoding utf8NoBOM

        foreach ($finding in $result.Findings) {
            Write-CIAnnotation -Level Error `
                -Message $finding.Reason `
                -File $finding.File `
                -Line $finding.Line
        }

        if ($result.Passed) {
            Write-Host "Artifact notice check passed. $($result.Findings.Count) finding(s). $($result.ScannedFileCount) file(s) scanned. $($result.CheckedSkillCount) required skill(s) checked." -ForegroundColor Green
        }
        else {
            Write-Host "Artifact notice check failed. $($result.Findings.Count) finding(s). $($result.ScannedFileCount) file(s) scanned. $($result.CheckedSkillCount) required skill(s) checked." -ForegroundColor Red
            $exitCode = 1
        }
    }
    catch {
        Write-Error -ErrorAction Continue "Test-ArtifactNotices failed. $($_.Exception.Message)"
        $exitCode = 1
    }
    [Environment]::Exit($exitCode)
}

#endregion Main Execution
