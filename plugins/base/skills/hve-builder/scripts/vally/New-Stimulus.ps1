#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Scaffolds a Vally 0.23.0 stimulus from a target artifact path.

.DESCRIPTION
    Emits or appends one stimulus block without invoking Vally, a network
    service, or a model. Duplicate prompts are skipped before an output file is
    changed.

.PARAMETER ArtifactPath
    Repository-relative path to the artifact under test.

.PARAMETER Kind
    Artifact kind: prompt, instructions, agent, or skill.

.PARAMETER PromptText
    Literal prompt text exercised by the stimulus.

.PARAMETER OutputPath
    Optional eval file to append to. The stimulus is written to stdout when
    this parameter is omitted.

.PARAMETER TargetSpecPath
    Repository-relative eval path used to calculate staged source paths. The
    default assumes the eval file is two directories below the repository root.

.PARAMETER GraderType
    Vally grader type or documented alias. Defaults to output-matches.

.PARAMETER Tags
    Caller-supplied string tags in key=value form.

.PARAMETER AdvisoryGrader
    Adds must_pass: false to the grader block.

.PARAMETER ExpectedPath
    Workspace-relative file path required for file-* graders.

.PARAMETER ExpectedValue
    Concrete literal substring, diff snippet, or regex pattern required for
    output-*, file-matches, file-not-matches, and diff-* graders.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ArtifactPath,

    [Parameter(Mandatory)]
    [ValidateSet('prompt', 'instructions', 'agent', 'skill')]
    [string]$Kind,

    [Parameter(Mandatory)]
    [string]$PromptText,

    [Parameter()]
    [string]$OutputPath,

    [Parameter()]
    [string]$TargetSpecPath,

    [Parameter()]
    [ValidateSet(
        'output-matches',
        'output-not-matches',
        'regex',
        'output-contains',
        'output-not-contains',
        'contains',
        'containsall',
        'equals',
        'completed',
        'exit-success',
        'error-count',
        'diff-empty',
        'diff-contains',
        'diff-not-contains',
        'file-exists',
        'file-not-exists',
        'file-matches',
        'file-not-matches',
        'skill-invocation',
        'tool-calls',
        'prompt',
        'semantic_similarity'
    )]
    [string]$GraderType = 'output-matches',

    [Parameter()]
    [string[]]$Tags = @(),

    [Parameter()]
    [switch]$AdvisoryGrader,

    [Parameter()]
    [string]$ExpectedPath,

    [Parameter()]
    [AllowEmptyString()]
    [string]$ExpectedValue
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function ConvertTo-RepositoryPath {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Label
    )

    if ($Path -match '[\r\n]') {
        throw "$Label must be a single-line path."
    }

    $normalized = $Path -replace '\\', '/'
    if ($normalized -match '^(/|[A-Za-z]:)') {
        throw "$Label must be repository-relative: '$Path'."
    }

    $segments = [Collections.Generic.List[string]]::new()
    foreach ($segment in ($normalized -split '/')) {
        if ($segment -eq '..') {
            throw "$Label must not contain '..' segments: '$Path'."
        }
        if (-not [string]::IsNullOrEmpty($segment) -and $segment -ne '.') {
            $segments.Add($segment)
        }
    }
    $result = $segments -join '/'
    if ([string]::IsNullOrWhiteSpace($result)) {
        throw "$Label must not be empty."
    }
    $result
}

function ConvertTo-Slug {
    param(
        [Parameter(Mandatory)][string]$Value,
        [Parameter()][int]$MaxLength = 0
    )

    $slug = $Value.ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $slug = $slug.Trim('-')
    if ([string]::IsNullOrEmpty($slug)) {
        $slug = 'artifact'
    }
    if ($MaxLength -gt 0 -and $slug.Length -gt $MaxLength) {
        $slug = $slug.Substring(0, $MaxLength).TrimEnd('-')
    }
    if ([string]::IsNullOrEmpty($slug)) {
        $slug = 'artifact'.Substring(0, [Math]::Min(8, $MaxLength))
    }
    $slug
}

function Get-ArtifactLeaf {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Kind
    )

    $leaf = ($Path -split '/')[-1]
    if ($Kind -eq 'skill' -and $leaf -ieq 'SKILL.md') {
        $directory = $Path.Substring(0, [Math]::Max(0, $Path.Length - '/SKILL.md'.Length))
        $leaf = ($directory -split '/')[-1]
    }
    else {
        $leaf = $leaf -replace '\.(prompt|instructions|agent)\.md$', ''
    }
    ConvertTo-Slug -Value $leaf
}

function Get-SkillDirectory {
    param([Parameter(Mandatory)][string]$Path)

    if ($Path -match '/SKILL\.md$') {
        $directory = $Path -replace '/SKILL\.md$', ''
        if ([string]::IsNullOrEmpty($directory)) {
            return '.'
        }
        return $directory.TrimEnd('/')
    }
    return $Path
}

function Get-NormalizedPromptHash {
    param([Parameter(Mandatory)][string]$Text)

    $normalized = $Text.Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant()
    $normalized = ($normalized -replace '\s+', ' ').Trim()
    $bytes = [Text.Encoding]::UTF8.GetBytes($normalized)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        ($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join ''
    }
    finally {
        $sha.Dispose()
    }
}

function ConvertFrom-YamlScalarText {
    param([Parameter(Mandatory)][string]$Value)

    $text = $Value.Trim()
    if ($text.Length -ge 2 -and $text.StartsWith("'") -and $text.EndsWith("'")) {
        return $text.Substring(1, $text.Length - 2).Replace("''", "'")
    }
    if ($text.Length -ge 2 -and $text.StartsWith('"') -and $text.EndsWith('"')) {
        try {
            return [string](ConvertFrom-Json -InputObject $text)
        }
        catch {
            return $text.Substring(1, $text.Length - 2)
        }
    }
    return ($text -split '\s+#', 2)[0].Trim()
}

function Get-YamlBlockText {
    param(
        [AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines,
        [Parameter(Mandatory)][int]$Start,
        [Parameter(Mandatory)][int]$ParentIndent
    )

    $content = [Collections.Generic.List[string]]::new()
    $contentIndent = $null
    for ($index = $Start; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        $indent = $line.Length - $line.TrimStart().Length
        if ([string]::IsNullOrWhiteSpace($line)) {
            $content.Add('')
            continue
        }
        if ($indent -le $ParentIndent) {
            break
        }
        if ($null -eq $contentIndent) {
            $contentIndent = $indent
        }
        if ($indent -lt $contentIndent) {
            break
        }
        $content.Add($line.Substring($contentIndent))
    }
    $content -join "`n"
}

function Get-TurnPromptTexts {
    param(
        [AllowEmptyCollection()][AllowEmptyString()][string[]]$Lines,
        [Parameter(Mandatory)][int]$Start
    )

    $prompts = [Collections.Generic.List[string]]::new()
    for ($index = $Start; $index -lt $Lines.Count; $index++) {
        $line = $Lines[$index]
        $indent = $line.Length - $line.TrimStart().Length
        if (-not [string]::IsNullOrWhiteSpace($line) -and $indent -le 4) {
            break
        }
        if ($line -notmatch '^ {6}-\s*(.*)$') {
            continue
        }
        $value = $Matches[1].Trim()
        if ($value -match '^[|>][1-9+-]{0,2}$') {
            $prompts.Add((Get-YamlBlockText -Lines $Lines `
                -Start ($index + 1) -ParentIndent 6))
        }
        elseif (
            -not [string]::IsNullOrWhiteSpace($value) -and
            $value -notmatch '^(role|content|prompt|text):'
        ) {
            $prompts.Add((ConvertFrom-YamlScalarText -Value $value))
        }
        else {
            $role = 'user'
            $nestedPrompt = $null
            for ($nestedIndex = $index + 1; $nestedIndex -lt $Lines.Count; $nestedIndex++) {
                $nestedLine = $Lines[$nestedIndex]
                $nestedIndent = $nestedLine.Length - $nestedLine.TrimStart().Length
                if (
                    -not [string]::IsNullOrWhiteSpace($nestedLine) -and
                    $nestedIndent -le 6
                ) {
                    break
                }
                if ($nestedLine -match '^\s+(role|content|prompt|text):\s*(.*)$') {
                    if ($Matches[1] -eq 'role') {
                        $role = (ConvertFrom-YamlScalarText -Value $Matches[2]).ToLowerInvariant()
                    }
                    elseif ($null -eq $nestedPrompt) {
                        $nestedPrompt = ConvertFrom-YamlScalarText -Value $Matches[2]
                    }
                }
            }
            if ($role -eq 'user' -and $null -ne $nestedPrompt) {
                $prompts.Add($nestedPrompt)
            }
        }
    }
    $prompts.ToArray()
}

function Get-ExistingPromptTexts {
    param([Parameter(Mandatory)][string]$Text)

    $lines = @($Text -replace '\r\n', "`n" -replace '\r', "`n" -split "`n")
    $prompts = [Collections.Generic.List[string]]::new()
    for ($index = 0; $index -lt $lines.Count; $index++) {
        if ($lines[$index] -notmatch '^ {4}(prompt|turns):\s*(.*)$') {
            continue
        }
        $key = $Matches[1]
        $value = $Matches[2].Trim()
        if ($key -eq 'turns') {
            foreach ($prompt in (Get-TurnPromptTexts -Lines $lines -Start ($index + 1))) {
                $prompts.Add($prompt)
            }
        }
        elseif ($value -match '^[|>][1-9+-]{0,2}$') {
            $prompts.Add((Get-YamlBlockText -Lines $lines `
                -Start ($index + 1) -ParentIndent 4))
        }
        elseif (-not [string]::IsNullOrWhiteSpace($value)) {
            $prompts.Add((ConvertFrom-YamlScalarText -Value $value))
        }
    }
    $prompts.ToArray()
}

function Get-ExistingPromptHashes {
    param([Parameter(Mandatory)][string]$Text)

    $hashes = [Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    $markerPattern = '(?:#\s*sha256:\s*|prompt_sha256:\s*[''"]?)([0-9a-f]{64})(?![0-9a-f])'
    foreach ($match in [Regex]::Matches(
        $Text,
        $markerPattern,
        [Text.RegularExpressions.RegexOptions]::IgnoreCase
    )) {
        $null = $hashes.Add($match.Groups[1].Value.ToLowerInvariant())
    }
    foreach ($prompt in (Get-ExistingPromptTexts -Text $Text)) {
        if (-not [string]::IsNullOrWhiteSpace($prompt)) {
            $null = $hashes.Add((Get-NormalizedPromptHash -Text $prompt))
        }
    }
    Write-Output -InputObject $hashes -NoEnumerate
}

function ConvertTo-YamlString {
    param([Parameter(Mandatory)][string]$Value)

    ConvertTo-Json -InputObject $Value -Compress
}

function Test-YamlBlockPromptSafe {
    param([Parameter(Mandatory)][string]$Text)

    if (
        [string]::IsNullOrEmpty($Text) -or
        $Text -match '^[\s]' -or
        $Text -match '[\r\n]$' -or
        $Text.Contains("`r") -or
        $Text -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'
    ) {
        return $false
    }
    $true
}

function Get-SpecRelativePath {
    param(
        [Parameter(Mandatory)][string]$Artifact,
        [Parameter()][string]$TargetSpec
    )

    if ([string]::IsNullOrWhiteSpace($TargetSpec)) {
        return "../../$Artifact"
    }

    $specPath = ConvertTo-RepositoryPath -Path $TargetSpec -Label 'TargetSpecPath'
    $specParts = @($specPath -split '/')
    $specDirectory = @()
    if ($specParts.Count -gt 1) {
        $specDirectory = @($specParts[0..($specParts.Count - 2)])
    }
    $artifactParts = @($Artifact -split '/')
    $common = 0
    while (
        $common -lt $specDirectory.Count -and
        $common -lt $artifactParts.Count -and
        [string]::Equals(
            $specDirectory[$common],
            $artifactParts[$common],
            [StringComparison]::Ordinal
        )
    ) {
        $common++
    }

    $relativeParts = [Collections.Generic.List[string]]::new()
    for ($index = $common; $index -lt $specDirectory.Count; $index++) {
        $relativeParts.Add('..')
    }
    for ($index = $common; $index -lt $artifactParts.Count; $index++) {
        $relativeParts.Add($artifactParts[$index])
    }
    if ($relativeParts.Count -eq 0) {
        return '.'
    }
    $relativeParts -join '/'
}

function Get-CategoryForKind {
    param(
        [Parameter(Mandatory)][string]$Kind,
        [Parameter()][string]$TargetSpec
    )

    if (
        -not [string]::IsNullOrWhiteSpace($TargetSpec) -and
        $TargetSpec -match '^(?i:evals/specs/[^/]+\.eval\.ya?ml)$'
    ) {
        return 'behavior-conformance'
    }
    if ($Kind -eq 'agent') {
        return 'agent-behavior'
    }
    return 'behavior-conformance'
}

function Get-TagEntries {
    param([Parameter()][string[]]$TagValues)

    $reserved = @(
        'advisory',
        'prompt_sha256',
        'category',
        'kind',
        'target_artifact'
    )
    $seen = [Collections.Generic.HashSet[string]]::new(
        [StringComparer]::Ordinal
    )
    $entries = [Collections.Generic.List[object]]::new()
    foreach ($tag in $TagValues) {
        $separator = $tag.IndexOf('=')
        if ($separator -le 0) {
            throw "Tag '$tag' must use key=value form."
        }
        $key = $tag.Substring(0, $separator)
        $value = $tag.Substring($separator + 1)
        if ($key -cnotmatch '^[a-z0-9][a-z0-9_-]*$') {
            throw "Tag key '$key' is invalid."
        }
        if ($key -eq 'owner' -and [string]::IsNullOrWhiteSpace($value)) {
            throw 'Tag owner must be non-empty.'
        }
        if ($reserved -ccontains $key) {
            throw "Tag '$key' is reserved and cannot be overridden."
        }
        if (-not $seen.Add($key)) {
            throw "Tag '$key' is specified more than once."
        }
        $entries.Add([pscustomobject]@{ Key = $key; Value = $value })
    }
    $entries.ToArray()
}

function Resolve-CanonicalGraderType {
    param([Parameter(Mandatory)][string]$Type)

    switch ($Type.ToLowerInvariant()) {
        'exit-success' { 'completed' }
        'regex' { 'output-matches' }
        'contains' { 'output-contains' }
        'containsall' { 'output-contains' }
        'equals' { 'output-contains' }
        'semantic_similarity' { 'prompt' }
        default { $Type.ToLowerInvariant() }
    }
}

function Get-GraderBlock {
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$SkillSlug,
        [Parameter(Mandatory)][bool]$Advisory,
        [Parameter()][string]$ExpectedPath,
        [Parameter()][AllowEmptyString()][string]$ExpectedValue,
        [Parameter()][bool]$HasExpectedValue = $false
    )

    $needsPath = $Type -in @('file-exists', 'file-not-exists', 'file-matches', 'file-not-matches')
    $needsValue = $Type -in @(
        'diff-contains'
        'diff-not-contains'
        'file-matches'
        'file-not-matches'
        'output-contains'
        'output-not-contains'
        'output-matches'
        'output-not-matches'
    )
    if ($needsPath -and [string]::IsNullOrWhiteSpace($ExpectedPath)) {
        throw "ExpectedPath is required for $Type graders."
    }
    if ($needsValue -and (-not $HasExpectedValue -or [string]::IsNullOrEmpty($ExpectedValue))) {
        throw "ExpectedValue is required for $Type graders."
    }

    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('    graders:')
    $lines.Add("      - type: $Type")
    $lines.Add("        name: $Name")
    if ($Advisory) {
        $lines.Add('        must_pass: false')
    }
    switch ($Type) {
        'completed' {
        }
        'diff-empty' {
        }
        'error-count' {
            $lines.Add('        config:')
            $lines.Add('          max: 0')
        }
        'skill-invocation' {
            $quotedSlug = ConvertTo-YamlString -Value $SkillSlug
            $lines.Add('        config:')
            $lines.Add("          required: [$quotedSlug]")
        }
        'tool-calls' {
            $lines.Add('        config:')
            $lines.Add('          required: ["view"]')
        }
        'diff-contains' {
            $lines.Add('        config:')
            $lines.Add("          value: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'diff-not-contains' {
            $lines.Add('        config:')
            $lines.Add("          value: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'file-exists' {
            $lines.Add('        config:')
            $lines.Add("          path: $(ConvertTo-YamlString -Value $ExpectedPath)")
        }
        'file-not-exists' {
            $lines.Add('        config:')
            $lines.Add("          path: $(ConvertTo-YamlString -Value $ExpectedPath)")
        }
        'file-matches' {
            $lines.Add('        config:')
            $lines.Add("          path: $(ConvertTo-YamlString -Value $ExpectedPath)")
            $lines.Add("          pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'file-not-matches' {
            $lines.Add('        config:')
            $lines.Add("          path: $(ConvertTo-YamlString -Value $ExpectedPath)")
            $lines.Add("          pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'output-contains' {
            $lines.Add('        config:')
            $lines.Add("          substring: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'output-not-contains' {
            $lines.Add('        config:')
            $lines.Add("          substring: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'output-matches' {
            $lines.Add('        config:')
            $lines.Add("          pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'output-not-matches' {
            $lines.Add('        config:')
            $lines.Add("          pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
        }
        'prompt' {
            $lines.Add('        config:')
            $lines.Add('          prompt: |')
            $lines.Add('            Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.')
            $lines.Add('          scoring: scale_1_5')
            $lines.Add('          threshold: 0.85')
            $lines.Add('          evidence:')
            $lines.Add('            - trajectory')
        }
    }
    $lines -join "`n"
}

function Get-EvalName {
    param([Parameter(Mandatory)][string]$Path)

    $leaf = ($Path -replace '\\', '/' -split '/')[-1]
    $stem = $leaf -replace '\.eval\.ya?ml$', ''
    if ($stem -eq $leaf) {
        $stem = $leaf -replace '\.ya?ml$', ''
    }
    ConvertTo-Slug -Value $stem
}

$stagedPath = ConvertTo-RepositoryPath -Path $ArtifactPath -Label 'ArtifactPath'
$artifactLeaf = Get-ArtifactLeaf -Path $stagedPath -Kind $Kind
$tagEntries = @(Get-TagEntries -TagValues $Tags)
$normalizedTargetSpec = $TargetSpecPath
if (
    [string]::IsNullOrWhiteSpace($normalizedTargetSpec) -and
    -not [string]::IsNullOrWhiteSpace($OutputPath) -and
    ($OutputPath -replace '\\', '/') -match
    '^(?i:.*\/)?(evals/specs/[^/]+\.eval\.ya?ml)$'
) {
    $normalizedTargetSpec = $Matches[1]
}
if (-not [string]::IsNullOrWhiteSpace($TargetSpecPath)) {
    $normalizedTargetSpec = ConvertTo-RepositoryPath -Path $TargetSpecPath -Label 'TargetSpecPath'
}
$inRepoSpec = -not [string]::IsNullOrWhiteSpace($normalizedTargetSpec) -and
    $normalizedTargetSpec -match '^(?i:evals/specs/[^/]+\.eval\.ya?ml)$'
if ($inRepoSpec -and -not @($tagEntries | Where-Object Key -eq 'owner')) {
    if ($stagedPath -notmatch '^plugins/([^/]+)/') {
        throw 'Owner tag is required when the artifact owner cannot be derived.'
    }
    $ownerPlugin = $Matches[1]
    if (
        @(
            'base',
            'delivery',
            'experimentation',
            'planning',
            'trust-and-safety'
        ) -notcontains $ownerPlugin
    ) {
        throw 'Owner tag is required when the artifact owner cannot be derived.'
    }
    $tagEntries += [pscustomobject]@{
        Key = 'owner'
        Value = "hve-$ownerPlugin"
    }
}

$hash = Get-NormalizedPromptHash -Text $PromptText
$hash8 = $hash.Substring(0, 8)
$name = "$artifactLeaf-conformance-$hash8"
$graderSuffix = "-$hash8-grader"
$graderLeaf = ConvertTo-Slug -Value $artifactLeaf -MaxLength (60 - $graderSuffix.Length)
$graderName = "$graderLeaf$graderSuffix"
$category = Get-CategoryForKind -Kind $Kind -TargetSpec $normalizedTargetSpec

$environmentArtifact = $stagedPath
if ($Kind -eq 'skill') {
    $environmentArtifact = Get-SkillDirectory -Path $stagedPath
}
$sourcePath = Get-SpecRelativePath -Artifact $environmentArtifact -TargetSpec $normalizedTargetSpec
$sourceYaml = ConvertTo-YamlString -Value $sourcePath
$destinationYaml = ConvertTo-YamlString -Value $stagedPath

if ($Kind -eq 'skill') {
    $environmentYaml = @(
        '    agent_environment:'
        '      skills:'
        "        - $sourceYaml"
    ) -join "`n"
}
else {
    $environmentYaml = @(
        '    agent_environment:'
        '      files:'
        "        - src: $sourceYaml"
        "          dest: $destinationYaml"
    ) -join "`n"
}

$promptYaml = @()
if (Test-YamlBlockPromptSafe -Text $PromptText) {
    $promptLines = @($PromptText -split '\r\n|\n|\r')
    $promptYaml += '    prompt: |-'
    $promptYaml += $promptLines | ForEach-Object { "      $_" }
}
else {
    $promptYaml += "    prompt: $(ConvertTo-YamlString -Value $PromptText)"
}
$promptYaml = $promptYaml -join "`n"

$tagLines = @(
    '    tags:'
    "      category: $(ConvertTo-YamlString -Value $category)"
    "      kind: $(ConvertTo-YamlString -Value $Kind)"
    "      target_artifact: $(ConvertTo-YamlString -Value $stagedPath)"
    '      advisory: "true"'
    "      prompt_sha256: $(ConvertTo-YamlString -Value $hash)"
)
foreach ($entry in $tagEntries) {
    $tagLines += "      $($entry.Key): $(ConvertTo-YamlString -Value $entry.Value)"
}
$GraderType = Resolve-CanonicalGraderType -Type $GraderType
$tagYaml = $tagLines -join "`n"
$graderYaml = Get-GraderBlock `
    -Type $GraderType `
    -Name $graderName `
    -SkillSlug $artifactLeaf `
    -Advisory $AdvisoryGrader.IsPresent `
    -ExpectedPath $ExpectedPath `
    -ExpectedValue $ExpectedValue `
    -HasExpectedValue $PSBoundParameters.ContainsKey('ExpectedValue')

$blockLines = [Collections.Generic.List[string]]::new()
$blockLines.Add("# sha256:$hash")
$blockLines.Add("  - name: $name")
$blockLines.Add($promptYaml)
$blockLines.Add($environmentYaml)
$blockLines.Add($tagYaml)
if ($GraderType -eq 'prompt') {
    $blockLines.Add("    rubric:`n      - The response satisfies the selected contract.")
}
$blockLines.Add($graderYaml)
$block = $blockLines -join "`n"

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    Write-Output $block
    return
}

$utf8NoBom = [Text.UTF8Encoding]::new($false)
if (Test-Path -LiteralPath $OutputPath) {
    $existing = [IO.File]::ReadAllText($OutputPath, [Text.Encoding]::UTF8)
    $existingHashes = Get-ExistingPromptHashes -Text $existing
    if ($existingHashes.Contains($hash)) {
        Write-Output "Skipped duplicate stimulus '$name' (sha256=$hash) in $OutputPath"
        return
    }

    $separator = if (
        $existing.Length -gt 0 -and
        -not $existing.EndsWith("`n") -and
        -not $existing.EndsWith("`r")
    ) {
        "`n"
    }
    else {
        ''
    }
    [IO.File]::AppendAllText(
        $OutputPath,
        "$separator$block`n",
        $utf8NoBom
    )
}
else {
    $specName = Get-EvalName -Path $OutputPath
    $header = @(
        "name: $specName"
        'type: capability'
        'defaults:'
        '  executor: copilot-sdk'
        '  runs: 1'
        '  timeout: 90s'
        'stimuli:'
    ) -join "`n"
    [IO.File]::WriteAllText(
        $OutputPath,
        "$header`n$block`n",
        $utf8NoBom
    )
}

Write-Output "Appended stimulus '$name' (sha256=$hash) to $OutputPath"
