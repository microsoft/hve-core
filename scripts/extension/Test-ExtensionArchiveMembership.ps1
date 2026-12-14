#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Verifies the component membership and bytes of an HVE Core VSIX archive.
.DESCRIPTION
    Independently derives the tracked core extension payload and validates one
    or two VSIX archives without relying on packaging allowlists.
.PARAMETER VsixPath
    VSIX archive to verify.
.PARAMETER RepoRoot
    Repository root containing the tracked extension sources.
.PARAMETER CompareVsixPath
    Optional pre-release VSIX to compare with the stable archive in VsixPath.
.PARAMETER RequireChangelog
    Requires one supported changelog metadata entry in each archive.
.EXAMPLE
    ./Test-ExtensionArchiveMembership.ps1 -VsixPath ./extension/hve-core.vsix -RepoRoot .
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$VsixPath,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$RepoRoot,

    [Parameter(Mandatory = $false)]
    [string]$CompareVsixPath = '',

    [Parameter(Mandatory = $false)]
    [switch]$RequireChangelog
)

$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot '../plugins/PluginCatalog.psm1') -Force

function Get-OrdinalString {
    <#
    .SYNOPSIS
    Sorts strings with ordinal comparison.
    .DESCRIPTION
    Returns a stable array suitable for membership and archive comparisons.
    .PARAMETER Value
    Strings to sort.
    .OUTPUTS
    [string[]] Ordinal-sorted strings.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Value
    )

    $items = [string[]]@($Value)
    [array]::Sort($items, [System.StringComparer]::Ordinal)
    return $items
}

function Get-ExtensionGitIndex {
    <#
    .SYNOPSIS
    Reads repository index entries with their tracked modes.
    .DESCRIPTION
    Uses the NUL-delimited git index format so paths are preserved exactly.
    .PARAMETER RepoRoot
    Repository root.
    .OUTPUTS
    [object[]] Index entries with Mode and Path properties.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $output = & git -C $RepoRoot ls-files -s -z --full-name
    if ($LASTEXITCODE -ne 0) {
        throw "git ls-files failed with exit code $LASTEXITCODE in $RepoRoot"
    }

    $entries = @()
    foreach ($record in (($output -join '') -split "`0" | Where-Object { $_ })) {
        if ($record -notmatch '^(?<Mode>\d{6}) [0-9a-f]+ \d+\t(?<Path>[\s\S]+)$') {
            throw "Unexpected git ls-files entry: $record"
        }
        $entries += [pscustomobject]@{ Mode = $Matches['Mode']; Path = $Matches['Path'] }
    }
    return $entries
}

function Test-ExtensionDistributionPath {
    <#
    .SYNOPSIS
    Tests whether a tracked payload path is distributable.
    .DESCRIPTION
    Excludes development directories and Python bytecode from skill payloads.
    .PARAMETER Path
    Repository-relative path.
    .OUTPUTS
    [bool] True for a distributable path.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return $Path -notmatch '(?i)(^|/)(tests|\.venv|node_modules|__pycache__|\.ruff_cache|\.pytest_cache)(/|$)|\.pyc$'
}

function Get-ExtensionFrontmatter {
    <#
    .SYNOPSIS
    Reads leading YAML frontmatter from a Markdown file.
    .DESCRIPTION
    Returns only the text between the leading delimiter lines.
    .PARAMETER FilePath
    Markdown file to inspect.
    .OUTPUTS
    [string] YAML frontmatter text or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        return ''
    }

    $content = Get-Content -LiteralPath $FilePath -Raw -Encoding utf8
    if ($content -notmatch '(?s)^---\s*\r?\n(.*?)\r?\n---(?:\s*\r?\n|$)') {
        return ''
    }
    return $Matches[1] -replace '\r\n', "`n"
}

function Get-ExtensionFrontmatterScalar {
    <#
    .SYNOPSIS
    Gets a top-level scalar from YAML frontmatter.
    .DESCRIPTION
    Parses a simple top-level scalar without changing or resolving YAML types.
    .PARAMETER FilePath
    Markdown file to inspect.
    .PARAMETER Name
    Top-level YAML key.
    .OUTPUTS
    [string] Scalar text or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    $frontmatter = Get-ExtensionFrontmatter -FilePath $FilePath
    if (-not $frontmatter) {
        return ''
    }

    $pattern = "(?m)^$([regex]::Escape($Name)):\s*(.*?)\s*$"
    $match = [regex]::Match($frontmatter, $pattern)
    if (-not $match.Success) {
        return ''
    }
    return $match.Groups[1].Value.Trim().Trim('"').Trim("'")
}

function Get-ExtensionFrontmatterList {
    <#
    .SYNOPSIS
    Gets a top-level YAML string list from frontmatter.
    .DESCRIPTION
    Supports block lists and simple bracketed lists for skill preload declarations.
    .PARAMETER FilePath
    Markdown file to inspect.
    .PARAMETER Name
    Top-level YAML list key.
    .OUTPUTS
    [string[]] Declared list values.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    $frontmatter = Get-ExtensionFrontmatter -FilePath $FilePath
    if (-not $frontmatter) {
        return [string[]]@()
    }

    $lines = @($frontmatter -split "`n")
    $keyPattern = "^$([regex]::Escape($Name)):\s*(.*)$"
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -notmatch $keyPattern) {
            continue
        }

        $inline = $Matches[1].Trim()
        if ($inline) {
            if ($inline -match '^\[(.*)\]$') {
                $values = @($Matches[1] -split ',' | ForEach-Object {
                        $_.Trim().Trim('"').Trim("'")
                    } | Where-Object { $_ })
                return [string[]]$values
            }
            return [string[]]@($inline.Trim('"').Trim("'"))
        }

        $values = @()
        for ($itemIndex = $index + 1; $itemIndex -lt $lines.Count; $itemIndex++) {
            if ($lines[$itemIndex] -match '^\S[^:]*:\s*') {
                break
            }
            if ($lines[$itemIndex] -match '^\s+-\s+(.+?)\s*$') {
                $values += $Matches[1].Trim().Trim('"').Trim("'")
            }
        }
        return [string[]]$values
    }
    return [string[]]@()
}

function Test-ExtensionAgentUserInvocable {
    <#
    .SYNOPSIS
    Tests whether a shipped agent is user-invocable.
    .DESCRIPTION
    Returns false only when leading frontmatter declares user-invocable false.
    .PARAMETER FilePath
    Agent Markdown file.
    .OUTPUTS
    [bool] True unless explicitly declared non-user-invocable.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    return -not ((Get-ExtensionFrontmatterScalar -FilePath $FilePath -Name 'user-invocable') -match '(?i)^false$')
}

function Test-ExtensionOptInPlugin {
    <#
    .SYNOPSIS
    Tests whether a focused plugin is opt-in.
    .DESCRIPTION
    Applies the closed source, name, and keyword rule used by manifest synchronization.
    .PARAMETER Source
    Normalized plugin source.
    .PARAMETER Locator
    Catalog locator for the plugin.
    .OUTPUTS
    [bool] True when the plugin is excluded from the core extension.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Source,

        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [System.Collections.IDictionary]$Locator
    )

    if ($Source -ceq '.github/plugins/experimentation') {
        return $true
    }
    if ($null -ne $Locator) {
        if ($Locator.Contains('name') -and [string]$Locator['name'] -ceq 'hve-experimentation') {
            return $true
        }
        if ($Locator.Contains('keywords')) {
            foreach ($keyword in @($Locator['keywords'])) {
                if ([string]$keyword -cin @('opt-in', 'experimental')) {
                    return $true
                }
            }
        }
    }
    return $false
}

function Test-ExtensionNoncommercialLicense {
    <#
    .SYNOPSIS
    Tests whether a license excludes commercial distribution.
    .DESCRIPTION
    Recognizes the NC and noncommercial qualifiers accepted by manifest synchronization.
    .PARAMETER License
    Parsed skill license.
    .OUTPUTS
    [bool] True for a noncommercial license.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$License = ''
    )

    return [bool]($License -match '(?i)(^|[^a-z0-9])(nc|non-?commercial)([^a-z0-9]|$)')
}

function Get-ExtensionArtifactId {
    <#
    .SYNOPSIS
    Gets the contribution identity for a component path.
    .DESCRIPTION
    Uses the same source-relative identity convention as extension contributions.
    .PARAMETER Kind
    Component kind.
    .PARAMETER Path
    Repository-relative component path.
    .PARAMETER Source
    Component source root.
    .OUTPUTS
    [string] Component identity.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Agent', 'Prompt', 'Instruction', 'Skill')]
        [string]$Kind,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Source
    )

    $prefix = $Source.TrimEnd('/') + '/'
    $relative = if ($Path.StartsWith($prefix, [System.StringComparison]::Ordinal)) {
        $Path.Substring($prefix.Length)
    }
    else {
        $Path
    }

    switch ($Kind) {
        'Agent' { return ([System.IO.Path]::GetFileName($relative) -replace '\.agent\.md$', '') }
        'Prompt' { return ([System.IO.Path]::GetFileName($relative) -replace '\.prompt\.md$', '') }
        'Instruction' {
            return ($relative -replace '^instructions/', '' -replace '\.instructions\.md$', '')
        }
        'Skill' { return [System.IO.Path]::GetFileName($relative.TrimEnd('/')) }
    }
}

function Get-FileSha256 {
    <#
    .SYNOPSIS
    Computes a lowercase SHA-256 digest for a file.
    .DESCRIPTION
    Reads the source file directly through .NET and returns hexadecimal text.
    .PARAMETER FilePath
    File to hash.
    .OUTPUTS
    [string] Lowercase SHA-256 digest.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    $stream = [System.IO.File]::OpenRead($FilePath)
    try {
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try {
            return [System.Convert]::ToHexString($sha256.ComputeHash($stream)).ToLowerInvariant()
        }
        finally {
            $sha256.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Get-StringSetFindings {
    <#
    .SYNOPSIS
    Compares two exact string sets.
    .DESCRIPTION
    Reports missing, unexpected, and duplicate entries for a named collection.
    .PARAMETER Label
    Collection label used in findings.
    .PARAMETER Expected
    Expected strings.
    .PARAMETER Actual
    Actual strings.
    .OUTPUTS
    [string[]] Collection mismatch findings.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Label,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Expected,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Actual
    )

    $findings = @()
    $expectedItems = @(Get-OrdinalString -Value $Expected | Get-Unique)
    $actualItems = @(Get-OrdinalString -Value $Actual)
    $uniqueActual = @($actualItems | Get-Unique)

    foreach ($missing in @($expectedItems | Where-Object { $_ -cnotin $uniqueActual })) {
        $findings += "$Label is missing: $missing"
    }
    foreach ($extra in @($uniqueActual | Where-Object { $_ -cnotin $expectedItems })) {
        $findings += "$Label has an unexpected entry: $extra"
    }
    foreach ($duplicate in @($actualItems | Group-Object -CaseSensitive | Where-Object Count -gt 1)) {
        $findings += "$Label has a duplicate entry: $($duplicate.Name)"
    }
    return $findings
}

function Get-ExpectedExtensionMembership {
    <#
    .SYNOPSIS
    Independently derives the expected VSIX payload from tracked core plugins.
    .DESCRIPTION
    Validates catalog ownership, classifies distributable core components,
    checks root manifest parity, and hashes every expected payload file.
    .PARAMETER RepoRoot
    Repository root.
    .OUTPUTS
    [pscustomobject] Expected files, hashes, ownership, component sets, and counts.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    $catalog = Get-PluginCatalog -RepoRoot $RepoRoot
    if (@($catalog.Violations).Count -gt 0) {
        throw "Plugin catalog validation failed:`n$(@($catalog.Violations) -join "`n")"
    }

    $indexEntries = @(Get-ExtensionGitIndex -RepoRoot $RepoRoot)
    $indexByPath = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    $findings = @()
    foreach ($entry in $indexEntries) {
        if ($entry.Mode -eq '120000') {
            $findings += "Tracked repository path is a symbolic link: $($entry.Path)"
        }
        $indexByPath[$entry.Path] = $entry.Mode
    }

    $registeredOwners = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $ownerEntries = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    $rootEntryCount = 0
    foreach ($plugin in @($catalog.Entries)) {
        if ($plugin.Source -ceq '.') {
            $rootEntryCount++
            continue
        }
        if ($plugin.Source -cnotmatch '^\.github/plugins/[^/]+$') {
            $findings += "Unsupported focused plugin source: $($plugin.Source)"
            continue
        }
        $owner = $plugin.Source.Substring('.github/plugins/'.Length)
        [void]$registeredOwners.Add($owner)
        $ownerEntries[$owner] = $plugin
    }
    if ($rootEntryCount -ne 1) {
        $findings += "Expected one root plugin catalog entry but found $rootEntryCount"
    }

    $focused = $registeredOwners.Count -gt 0
    if ($focused) {
        $pluginDirectory = Join-Path $RepoRoot '.github/plugins'
        if (Test-Path -LiteralPath $pluginDirectory -PathType Container) {
            foreach ($directory in @(Get-ChildItem -LiteralPath $pluginDirectory -Directory -Force)) {
                if (-not $registeredOwners.Contains($directory.Name)) {
                    $findings += "Unregistered focused plugin owner directory: $($directory.Name)"
                }
            }
        }

        $trackedOwners = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($entry in $indexEntries) {
            if ($entry.Path -match '^\.github/plugins/([^/]+)/') {
                [void]$trackedOwners.Add($Matches[1])
            }
        }
        foreach ($owner in @($trackedOwners | Sort-Object)) {
            if (-not $registeredOwners.Contains($owner)) {
                $findings += "Unregistered tracked focused plugin owner: $owner"
            }
        }
        foreach ($owner in @($registeredOwners | Sort-Object)) {
            if (-not $trackedOwners.Contains($owner)) {
                $findings += "Registered focused plugin owner has no tracked files: $owner"
            }
        }
    }

    $coreOwners = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $optInOwners = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $coreSources = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($owner in @($registeredOwners | Sort-Object)) {
        $plugin = $ownerEntries[$owner]
        if (Test-ExtensionOptInPlugin -Source $plugin.Source -Locator $plugin.Locator) {
            [void]$optInOwners.Add($owner)
        }
        else {
            [void]$coreOwners.Add($owner)
            $coreSources[$owner] = $plugin.Source
        }
    }

    $agents = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $prompts = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $instructions = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $skills = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $noncommercialSkills = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)

    $classificationSources = @()
    if ($focused) {
        $classificationSources = @($coreSources.Values)
    }
    else {
        $classificationSources = @('.github')
    }

    $skillRoots = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $componentSourceByPath = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($entry in $indexEntries) {
        if ($entry.Mode -eq '120000') {
            continue
        }
        foreach ($source in $classificationSources) {
            $prefix = "$source/"
            if (-not $entry.Path.StartsWith($prefix, [System.StringComparison]::Ordinal)) {
                continue
            }
            $relative = $entry.Path.Substring($prefix.Length)
            switch -Regex ($relative) {
                '^agents/[^/]+/.+\.agent\.md$' {
                    [void]$agents.Add($entry.Path)
                    $componentSourceByPath[$entry.Path] = $source
                    break
                }
                '^prompts/[^/]+/.+\.prompt\.md$' {
                    [void]$prompts.Add($entry.Path)
                    $componentSourceByPath[$entry.Path] = $source
                    break
                }
                '^instructions/[^/]+/.+\.instructions\.md$' {
                    [void]$instructions.Add($entry.Path)
                    $componentSourceByPath[$entry.Path] = $source
                    break
                }
                '^skills/[^/]+/[^/]+/SKILL\.md$' {
                    $skillRoot = $entry.Path -replace '/SKILL\.md$', ''
                    $skillFile = Join-Path $RepoRoot $entry.Path
                    if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) {
                        $findings += "Tracked skill entrypoint is missing on disk: $($entry.Path)"
                        break
                    }
                    $license = Get-ExtensionFrontmatterScalar -FilePath $skillFile -Name 'license'
                    if (Test-ExtensionNoncommercialLicense -License $license) {
                        [void]$noncommercialSkills.Add($skillRoot)
                        break
                    }
                    [void]$skills.Add($skillRoot)
                    [void]$skillRoots.Add($skillRoot)
                    $componentSourceByPath[$skillRoot] = $source
                    break
                }
            }
            break
        }
    }

    $componentInputs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($path in @($agents + $prompts + $instructions)) {
        if (Test-ExtensionDistributionPath -Path $path) {
            [void]$componentInputs.Add($path)
        }
    }
    foreach ($entry in $indexEntries) {
        if ($entry.Mode -eq '120000' -or -not (Test-ExtensionDistributionPath -Path $entry.Path)) {
            continue
        }
        foreach ($skillRoot in $skillRoots) {
            if ($entry.Path.StartsWith("$skillRoot/", [System.StringComparison]::Ordinal)) {
                [void]$componentInputs.Add($entry.Path)
                break
            }
        }
    }

    $artifactIds = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($component in @(
            @($agents | ForEach-Object { [pscustomobject]@{ Kind = 'Agent'; Path = $_ } }),
            @($prompts | ForEach-Object { [pscustomobject]@{ Kind = 'Prompt'; Path = $_ } }),
            @($instructions | ForEach-Object { [pscustomobject]@{ Kind = 'Instruction'; Path = $_ } }),
            @($skills | ForEach-Object { [pscustomobject]@{ Kind = 'Skill'; Path = $_ } })
        )) {
        foreach ($item in $component) {
            $source = $componentSourceByPath[$item.Path]
            $artifactId = Get-ExtensionArtifactId -Kind $item.Kind -Path $item.Path -Source $source
            if ($artifactIds.ContainsKey($artifactId)) {
                $findings += "Duplicate artifact ID '$artifactId': $($artifactIds[$artifactId]) and $($item.Path)"
            }
            else {
                $artifactIds[$artifactId] = $item.Path
            }
        }
    }

    $shippedSkillNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($skill in $skills) {
        [void]$shippedSkillNames.Add([System.IO.Path]::GetFileName($skill.TrimEnd('/')))
    }
    foreach ($agent in $agents) {
        foreach ($preload in @(Get-ExtensionFrontmatterList -FilePath (Join-Path $RepoRoot $agent) -Name 'skills')) {
            if (-not $shippedSkillNames.Contains($preload)) {
                $findings += "Agent preload refers to a missing core skill: $agent -> $preload"
            }
        }
    }

    $rootManifestPath = Join-Path $RepoRoot 'plugin.json'
    if (-not (Test-Path -LiteralPath $rootManifestPath -PathType Leaf)) {
        $findings += 'Root plugin manifest not found: plugin.json'
    }
    else {
        try {
            $rootManifest = Get-Content -LiteralPath $rootManifestPath -Raw -Encoding utf8 |
                ConvertFrom-Json -AsHashtable -NoEnumerate
            $expectedComponents = [ordered]@{
                agents   = [string[]]@($agents)
                commands = [string[]]@($prompts)
                rules    = [string[]]@($instructions)
                skills   = [string[]]@($skills)
            }
            foreach ($field in $expectedComponents.Keys) {
                $actual = [string[]]@(if ($rootManifest.Contains($field)) {
                        @($rootManifest[$field])
                    }
                    else {
                        @()
                    })
                $findings += @(Get-StringSetFindings -Label "Root plugin.json $field" `
                        -Expected $expectedComponents[$field] -Actual $actual)
                if ($field -ceq 'skills') {
                    foreach ($noncommercial in $noncommercialSkills) {
                        if ($noncommercial -cin $actual) {
                            $findings += "Root plugin.json includes noncommercial skill: $noncommercial"
                        }
                    }
                }
            }
        }
        catch {
            $findings += "Root plugin manifest is invalid: $($_.Exception.Message)"
        }
    }

    $supportFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $templateSupport = @($indexEntries | Where-Object {
            $_.Path.StartsWith('docs/templates/', [System.StringComparison]::Ordinal) -and
            $_.Mode -ne '120000' -and
            (Test-ExtensionDistributionPath -Path $_.Path)
        } | ForEach-Object { $_.Path })
    if ($templateSupport.Count -eq 0) {
        $findings += 'Tracked support root has zero files: docs/templates'
    }
    foreach ($path in $templateSupport) {
        [void]$supportFiles.Add($path)
    }

    $ciHelper = 'scripts/lib/Modules/CIHelpers.psm1'
    if (-not $indexByPath.ContainsKey($ciHelper)) {
        $findings += "Tracked support file is missing from the git index: $ciHelper"
    }
    else {
        [void]$supportFiles.Add($ciHelper)
    }

    $expectedFiles = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($path in @($componentInputs + $supportFiles)) {
        $fullPath = Join-Path $RepoRoot $path
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
            $findings += "Tracked expected payload file is missing on disk: $path"
        }
        [void]$expectedFiles.Add($path)
    }

    if ($findings.Count -gt 0) {
        throw "Expected extension membership validation failed:`n$($findings -join "`n")"
    }

    $sortedFiles = @(Get-OrdinalString -Value ([string[]]@($expectedFiles)))
    $fileHashes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($path in $sortedFiles) {
        $fileHashes[$path] = Get-FileSha256 -FilePath (Join-Path $RepoRoot $path)
    }

    $userInvocableAgentCount = @($agents | Where-Object {
            Test-ExtensionAgentUserInvocable -FilePath (Join-Path $RepoRoot $_)
        }).Count
    $componentCounts = [pscustomobject]@{
        Skills               = $skills.Count
        Agents               = $agents.Count
        UserInvocableAgents  = $userInvocableAgentCount
        Subagents            = $agents.Count - $userInvocableAgentCount
        Instructions         = $instructions.Count
        Prompts              = $prompts.Count
    }
    $coreComponents = [pscustomobject]@{
        Agents       = [string[]]@($agents)
        Prompts      = [string[]]@($prompts)
        Instructions = [string[]]@($instructions)
        Skills       = [string[]]@($skills)
    }

    return [pscustomobject]@{
        ExpectedFiles         = [string[]]$sortedFiles
        FileHashes            = $fileHashes
        CoreOwners            = [string[]]@($coreOwners)
        OptInOwners           = [string[]]@($optInOwners)
        ContributionRootCount = $agents.Count + $prompts.Count + $instructions.Count + $skills.Count
        ComponentInputCount   = $componentInputs.Count
        SupportFileCount      = $supportFiles.Count
        ComponentCounts       = $componentCounts
        CoreComponents        = $coreComponents
    }
}

function Get-ZipEntrySha256 {
    <#
    .SYNOPSIS
    Computes a lowercase SHA-256 digest for a ZIP entry.
    .DESCRIPTION
    Hashes the uncompressed entry stream without extracting it.
    .PARAMETER Entry
    ZIP archive entry.
    .OUTPUTS
    [string] Lowercase SHA-256 digest.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.Compression.ZipArchiveEntry]$Entry
    )

    $stream = $Entry.Open()
    try {
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        try {
            return [System.Convert]::ToHexString($sha256.ComputeHash($stream)).ToLowerInvariant()
        }
        finally {
            $sha256.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Get-ZipEntryText {
    <#
    .SYNOPSIS
    Reads a ZIP entry as UTF-8 text.
    .DESCRIPTION
    Reads the complete uncompressed entry without writing files to disk.
    .PARAMETER Entry
    ZIP archive entry.
    .OUTPUTS
    [string] Entry text.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.Compression.ZipArchiveEntry]$Entry
    )

    $stream = $Entry.Open()
    $reader = $null
    try {
        $reader = [System.IO.StreamReader]::new(
            $stream,
            [System.Text.UTF8Encoding]::new($false, $true),
            $true
        )
        return $reader.ReadToEnd()
    }
    finally {
        if ($reader) {
            $reader.Dispose()
        }
        else {
            $stream.Dispose()
        }
    }
}

function Get-ArchiveUnexpectedLabel {
    <#
    .SYNOPSIS
    Labels an unexpected archive payload entry.
    .DESCRIPTION
    Adds specific tags for experimentation, tests, and canvas extension paths.
    .PARAMETER Path
    Archive-relative repository path.
    .OUTPUTS
    [string] Finding label.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $labels = @()
    $segments = @($Path -split '/')
    if ($segments -ccontains 'experimentation') {
        $labels += 'experimentation'
    }
    if ($segments -ccontains 'tests') {
        $labels += 'tests'
    }
    if ($segments -ccontains 'extensions') {
        $labels += 'extensions/canvas'
    }
    if ($labels.Count -eq 0) {
        $labels += 'unexpected extra file'
    }
    return $labels -join ', '
}

function Test-ArchiveEntryName {
    <#
    .SYNOPSIS
    Validates a ZIP entry name.
    .DESCRIPTION
    Rejects unsafe separators, traversal segments, roots, and names outside VSIX structure.
    .PARAMETER Name
    ZIP entry full name.
    .OUTPUTS
    [string[]] Entry validation findings.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $findings = @()
    if ($Name.Contains('\')) {
        $findings += "Archive entry contains a backslash: $Name"
    }
    if ($Name.StartsWith('/', [System.StringComparison]::Ordinal)) {
        $findings += "Archive entry starts with a slash: $Name"
    }
    if (@($Name -split '/' | Where-Object { $_ -ceq '..' }).Count -gt 0) {
        $findings += "Archive entry contains a parent segment: $Name"
    }
    if ($Name -cnotin @('[Content_Types].xml', 'extension.vsixmanifest') -and
        -not $Name.StartsWith('extension/', [System.StringComparison]::Ordinal)) {
        $findings += "Archive entry is outside the VSIX extension root: $Name"
    }
    return $findings
}

function Get-ArchiveContributionPaths {
    <#
    .SYNOPSIS
    Gets normalized contributed paths from one package property.
    .DESCRIPTION
    Strips the leading dot-slash and validates path containment.
    .PARAMETER PropertyName
    Contribution property name.
    .PARAMETER Items
    Contribution item objects.
    .OUTPUTS
    [pscustomobject] Normalized Paths and Findings properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PropertyName,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Items
    )

    $paths = @()
    $findings = @()
    foreach ($item in $Items) {
        if ($item -isnot [System.Collections.IDictionary] -or
            -not $item.Contains('path') -or
            $item['path'] -isnot [string] -or
            [string]::IsNullOrWhiteSpace($item['path'])) {
            $findings += "Archived package.json $PropertyName entry has no path"
            continue
        }
        $path = $item['path'] -replace '^\./', ''
        if ($path.StartsWith('/', [System.StringComparison]::Ordinal) -or
            $path.Contains('\') -or
            @($path -split '/' | Where-Object { $_ -ceq '..' -or [string]::IsNullOrEmpty($_) }).Count -gt 0) {
            $findings += "Archived package.json $PropertyName entry is not contained: $path"
            continue
        }
        $paths += $path
    }
    return [pscustomobject]@{ Paths = [string[]]$paths; Findings = [string[]]$findings }
}

function Test-ExtensionArchiveMembership {
    <#
    .SYNOPSIS
    Verifies one VSIX archive against independently derived core membership.
    .DESCRIPTION
    Checks archive structure, metadata, payload membership, source hashes,
    contributions, description, and README safety text.
    .PARAMETER VsixPath
    VSIX archive to verify.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER RequireChangelog
    Requires one supported changelog metadata entry.
    .OUTPUTS
    [pscustomobject] Archive verification result.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$VsixPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $false)]
        [switch]$RequireChangelog
    )

    $findings = @()
    $expected = $null
    try {
        $expected = Get-ExpectedExtensionMembership -RepoRoot $RepoRoot
    }
    catch {
        $findings += $_.Exception.Message
    }

    $payloadHashes = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
    $expectedPayloadCount = if ($expected) { $expected.ExpectedFiles.Count } else { 0 }
    $componentCounts = if ($expected) {
        $expected.ComponentCounts
    }
    else {
        [pscustomobject]@{
            Skills = 0; Agents = 0; UserInvocableAgents = 0; Subagents = 0; Instructions = 0; Prompts = 0
        }
    }
    $archivePayloadCount = 0
    $isPreRelease = $false
    $version = ''
    $contributesJson = '{}'

    if (-not (Test-Path -LiteralPath $VsixPath -PathType Leaf)) {
        $findings += "VSIX archive not found: $VsixPath"
        return [pscustomobject]@{
            IsValid              = $false
            Findings             = [string[]]$findings
            ExpectedPayloadCount = $expectedPayloadCount
            ArchivePayloadCount  = 0
            IsPreRelease         = $false
            Version              = ''
            PayloadHashes        = $payloadHashes
            ContributesJson      = '{}'
            ComponentCounts      = $componentCounts
        }
    }

    $archive = $null
    try {
        $archive = [System.IO.Compression.ZipFile]::OpenRead($VsixPath)
        $entryNameCounts = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
        $entriesByName = [System.Collections.Generic.Dictionary[string, System.IO.Compression.ZipArchiveEntry]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($entry in $archive.Entries) {
            $findings += @(Test-ArchiveEntryName -Name $entry.FullName)
            if ($entryNameCounts.ContainsKey($entry.FullName)) {
                $entryNameCounts[$entry.FullName]++
            }
            else {
                $entryNameCounts[$entry.FullName] = 1
                $entriesByName[$entry.FullName] = $entry
            }
        }
        foreach ($duplicate in @($entryNameCounts.GetEnumerator() | Where-Object Value -gt 1)) {
            $findings += "Archive contains duplicate entry: $($duplicate.Key)"
        }

        $requiredEntries = @(
            '[Content_Types].xml',
            'extension.vsixmanifest',
            'extension/package.json',
            'extension/icon.png'
        )
        foreach ($required in $requiredEntries) {
            if (-not $entriesByName.ContainsKey($required)) {
                $findings += "Archive is missing required entry: $required"
            }
        }

        $metadataAliases = [ordered]@{
            Readme = [string[]]@('extension/README.md', 'extension/readme.md')
            License = [string[]]@('extension/LICENSE', 'extension/LICENSE.txt')
            Changelog = [string[]]@('extension/CHANGELOG.md', 'extension/changelog.md')
        }
        $selectedMetadataEntries = [System.Collections.Generic.Dictionary[string, string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($metadataKind in $metadataAliases.Keys) {
            $matchingEntries = @()
            foreach ($metadataPath in $metadataAliases[$metadataKind]) {
                if ($entryNameCounts.ContainsKey($metadataPath)) {
                    for ($entryIndex = 0; $entryIndex -lt $entryNameCounts[$metadataPath]; $entryIndex++) {
                        $matchingEntries += $metadataPath
                    }
                }
            }

            $isRequired = $metadataKind -cne 'Changelog' -or $RequireChangelog
            if ($matchingEntries.Count -eq 0 -and $isRequired) {
                $findings += "Archive is missing required entry: $($metadataAliases[$metadataKind][0])"
            }
            elseif ($matchingEntries.Count -gt 1) {
                $label = $metadataKind.ToLowerInvariant()
                $findings += "Archive contains multiple $label metadata entries: $($matchingEntries -join ', ')"
            }
            elseif ($matchingEntries.Count -eq 1) {
                $selectedMetadataEntries[$metadataKind] = $matchingEntries[0]
            }
        }

        $metadataEntries = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($metadata in @(
                'package.json',
                'icon.png'
            )) {
            [void]$metadataEntries.Add("extension/$metadata")
        }
        foreach ($metadataKind in $metadataAliases.Keys) {
            foreach ($metadataPath in $metadataAliases[$metadataKind]) {
                [void]$metadataEntries.Add($metadataPath)
            }
        }

        $payloadEntries = @()
        foreach ($entry in $archive.Entries) {
            if (-not $entry.FullName.StartsWith('extension/', [System.StringComparison]::Ordinal) -or
                $entry.FullName.EndsWith('/', [System.StringComparison]::Ordinal) -or
                $metadataEntries.Contains($entry.FullName)) {
                continue
            }
            $relative = $entry.FullName.Substring('extension/'.Length)
            $payloadEntries += [pscustomobject]@{ Path = $relative; Entry = $entry }
        }
        $archivePayloadCount = $payloadEntries.Count

        if ($expected) {
            $expectedSet = [System.Collections.Generic.HashSet[string]]::new(
                $expected.ExpectedFiles,
                [System.StringComparer]::Ordinal
            )
            $archiveSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($payload in $payloadEntries) {
                [void]$archiveSet.Add($payload.Path)
                if (-not $payloadHashes.ContainsKey($payload.Path)) {
                    $payloadHashes[$payload.Path] = Get-ZipEntrySha256 -Entry $payload.Entry
                }
                if (-not $expectedSet.Contains($payload.Path)) {
                    $label = Get-ArchiveUnexpectedLabel -Path $payload.Path
                    $findings += "Unexpected archive entry [$label]: $($payload.Path)"
                }
                elseif ($expected.FileHashes[$payload.Path] -cne (Get-ZipEntrySha256 -Entry $payload.Entry)) {
                    $findings += "Archive payload hash mismatch: $($payload.Path)"
                }
            }
            foreach ($missing in @($expected.ExpectedFiles | Where-Object { -not $archiveSet.Contains($_) })) {
                $findings += "Archive is missing expected payload file: $missing"
            }
        }

        if ($entriesByName.ContainsKey('extension.vsixmanifest')) {
            try {
                $manifestText = Get-ZipEntryText -Entry $entriesByName['extension.vsixmanifest']
                $settings = [System.Xml.XmlReaderSettings]::new()
                $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
                $textReader = [System.IO.StringReader]::new($manifestText)
                $xmlReader = $null
                try {
                    $xmlReader = [System.Xml.XmlReader]::Create($textReader, $settings)
                    $xml = [System.Xml.XmlDocument]::new()
                    $xml.XmlResolver = $null
                    $xml.Load($xmlReader)
                }
                finally {
                    if ($xmlReader) {
                        $xmlReader.Dispose()
                    }
                    $textReader.Dispose()
                }

                $identity = $xml.SelectSingleNode("//*[local-name()='Identity']")
                if ($identity) {
                    $identityId = $identity.Attributes['Id'].Value
                    $version = $identity.Attributes['Version'].Value
                    $publisher = $identity.Attributes['Publisher'].Value
                    if ([string]::IsNullOrWhiteSpace($identityId)) {
                        $findings += 'VSIX manifest Identity is missing Id'
                    }
                    if ([string]::IsNullOrWhiteSpace($version)) {
                        $findings += 'VSIX manifest Identity is missing Version'
                    }
                    if ([string]::IsNullOrWhiteSpace($publisher)) {
                        $findings += 'VSIX manifest Identity is missing Publisher'
                    }
                }
                else {
                    $findings += 'VSIX manifest is missing Identity'
                }
                $descriptionAdvertisesCanvases = $false
                foreach ($descriptionNode in @($xml.SelectNodes(
                            "//*[local-name()='Metadata']/*[local-name()='Description']"
                        ))) {
                    if ([string]$descriptionNode.InnerText -match '(?i)\bcanvases?\b') {
                        $descriptionAdvertisesCanvases = $true
                        break
                    }
                }
                if ($descriptionAdvertisesCanvases) {
                    $findings += 'VSIX manifest Description advertises canvases'
                }
                $preReleaseProperty = $xml.SelectSingleNode(
                    "//*[local-name()='Property' and @Id='Microsoft.VisualStudio.Code.PreRelease']"
                )
                $isPreRelease = $preReleaseProperty -and
                    [string]$preReleaseProperty.Attributes['Value'].Value -ieq 'true'
            }
            catch {
                $findings += "VSIX manifest XML is invalid: $($_.Exception.Message)"
            }
        }

        $hashedMetadata = @(
            if ($selectedMetadataEntries.ContainsKey('License')) {
                [pscustomobject]@{
                    ArchivePath = $selectedMetadataEntries['License']
                    SourcePath = 'extension/LICENSE'
                }
            }
            [pscustomobject]@{
                ArchivePath = 'extension/icon.png'
                SourcePath = 'extension/icon.png'
            }
        )
        foreach ($metadata in $hashedMetadata) {
            if (-not $entriesByName.ContainsKey($metadata.ArchivePath)) {
                continue
            }
            $sourcePath = Join-Path $RepoRoot $metadata.SourcePath
            if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
                $findings += "Tracked extension metadata is missing on disk: $($metadata.SourcePath)"
                continue
            }
            if ((Get-ZipEntrySha256 -Entry $entriesByName[$metadata.ArchivePath]) -cne
                (Get-FileSha256 -FilePath $sourcePath)) {
                $findings += "Archive metadata byte mismatch: $($metadata.ArchivePath)"
            }
        }

        if ($entriesByName.ContainsKey('extension/package.json')) {
            try {
                $package = Get-ZipEntryText -Entry $entriesByName['extension/package.json'] |
                    ConvertFrom-Json -AsHashtable -NoEnumerate
                if ($package -isnot [System.Collections.IDictionary]) {
                    throw 'Archived package is not a JSON object'
                }
                $contributes = if ($package.Contains('contributes')) { $package['contributes'] } else { @{} }
                $contributesJson = $contributes | ConvertTo-Json -Depth 20 -Compress

                if ([string]$package['description'] -match '(?i)\bcanvases?\b') {
                    $findings += 'Archived package.json description advertises canvases'
                }

                if ($expected) {
                    $propertySets = [ordered]@{
                        chatAgents       = [string[]]@($expected.CoreComponents.Agents)
                        chatPromptFiles  = [string[]]@($expected.CoreComponents.Prompts)
                        chatInstructions = [string[]]@($expected.CoreComponents.Instructions)
                        chatSkills       = [string[]]@($expected.CoreComponents.Skills |
                                ForEach-Object { "$_/SKILL.md" })
                    }
                    $archiveFileNames = [System.Collections.Generic.HashSet[string]]::new(
                        [System.StringComparer]::Ordinal
                    )
                    foreach ($name in $entriesByName.Keys) {
                        [void]$archiveFileNames.Add($name)
                    }

                    foreach ($property in $propertySets.Keys) {
                        $items = [object[]]@()
                        if ($contributes -is [System.Collections.IDictionary] -and
                            $contributes.Contains($property)) {
                            $items = [object[]]@($contributes[$property])
                        }
                        $paths = Get-ArchiveContributionPaths -PropertyName $property -Items $items
                        $findings += $paths.Findings
                        $findings += @(Get-StringSetFindings -Label "Archived package.json contributes.$property" `
                                -Expected $propertySets[$property] -Actual $paths.Paths)
                        foreach ($path in $paths.Paths) {
                            if (-not $archiveFileNames.Contains("extension/$path")) {
                                $findings += "Archived package.json contribution is missing from archive: $path"
                            }
                        }
                    }
                }
            }
            catch {
                $findings += "Archived package.json is invalid: $($_.Exception.Message)"
            }
        }

        if ($selectedMetadataEntries.ContainsKey('Readme')) {
            $readmePath = $selectedMetadataEntries['Readme']
            $readme = Get-ZipEntryText -Entry $entriesByName[$readmePath]
            if ($readme -match '(?i)agent picker drop-down') {
                $findings += 'Archived README contains retired agent-picker instructions'
            }
            if ($readme -match '(?im)^###\s+Canvases\s*$') {
                $findings += 'Archived README contains a canvas feature heading'
            }
        }
    }
    catch {
        $findings += "VSIX archive is invalid: $($_.Exception.Message)"
    }
    finally {
        if ($archive) {
            $archive.Dispose()
        }
    }

    return [pscustomobject]@{
        IsValid              = $findings.Count -eq 0
        Findings             = [string[]]$findings
        ExpectedPayloadCount = $expectedPayloadCount
        ArchivePayloadCount  = $archivePayloadCount
        IsPreRelease         = [bool]$isPreRelease
        Version              = [string]$version
        PayloadHashes        = $payloadHashes
        ContributesJson      = [string]$contributesJson
        ComponentCounts      = $componentCounts
    }
}

function Compare-ExtensionChannelArchives {
    <#
    .SYNOPSIS
    Compares stable and pre-release VSIX payloads.
    .DESCRIPTION
    Requires valid channel metadata and identical payload names, hashes, and contributions.
    .PARAMETER StableVsixPath
    Stable VSIX path.
    .PARAMETER PreReleaseVsixPath
    Pre-release VSIX path.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER RequireChangelog
    Requires a changelog in both archives.
    .OUTPUTS
    [pscustomobject] Channel parity result.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$StableVsixPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$PreReleaseVsixPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $false)]
        [switch]$RequireChangelog
    )

    $stable = Test-ExtensionArchiveMembership -VsixPath $StableVsixPath -RepoRoot $RepoRoot `
        -RequireChangelog:$RequireChangelog
    $preRelease = Test-ExtensionArchiveMembership -VsixPath $PreReleaseVsixPath -RepoRoot $RepoRoot `
        -RequireChangelog:$RequireChangelog
    $findings = @()

    if (-not $stable.IsValid) {
        $findings += @($stable.Findings | ForEach-Object { "Stable archive invalid: $_" })
    }
    if (-not $preRelease.IsValid) {
        $findings += @($preRelease.Findings | ForEach-Object { "PreRelease archive invalid: $_" })
    }
    if ($stable.IsPreRelease) {
        $findings += 'Stable archive declares pre-release channel metadata'
    }
    if (-not $preRelease.IsPreRelease) {
        $findings += 'PreRelease archive does not declare pre-release channel metadata'
    }

    $stablePaths = @(Get-OrdinalString -Value ([string[]]@($stable.PayloadHashes.Keys)))
    $preReleasePaths = @(Get-OrdinalString -Value ([string[]]@($preRelease.PayloadHashes.Keys)))
    $findings += @(Get-StringSetFindings -Label 'Channel payload membership' `
            -Expected $stablePaths -Actual $preReleasePaths)
    foreach ($path in $stablePaths) {
        if ($preRelease.PayloadHashes.ContainsKey($path) -and
            $stable.PayloadHashes[$path] -cne $preRelease.PayloadHashes[$path]) {
            $findings += "Channel payload hash mismatch: $path"
        }
    }
    if ($stable.ContributesJson -cne $preRelease.ContributesJson) {
        $findings += 'Channel contributes JSON differs'
    }

    return [pscustomobject]@{
        IsValid         = $findings.Count -eq 0
        Findings        = [string[]]$findings
        PayloadFileCount = $stablePaths.Count
        StableVersion   = $stable.Version
        PreReleaseVersion = $preRelease.Version
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if ($CompareVsixPath) {
            $result = Compare-ExtensionChannelArchives -StableVsixPath $VsixPath `
                -PreReleaseVsixPath $CompareVsixPath -RepoRoot $RepoRoot -RequireChangelog:$RequireChangelog
        }
        else {
            $result = Test-ExtensionArchiveMembership -VsixPath $VsixPath -RepoRoot $RepoRoot `
                -RequireChangelog:$RequireChangelog
        }
        $result
        if (-not $result.IsValid) {
            Write-Error -ErrorAction Continue 'Extension archive membership verification failed.'
            exit 1
        }
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Extension archive membership verification failed: $($_.Exception.Message)"
        exit 1
    }
}
