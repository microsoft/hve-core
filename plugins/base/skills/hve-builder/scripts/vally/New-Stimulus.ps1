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
    Vally grader type. Defaults to output-matches.

.PARAMETER Tags
    Caller-supplied string tags in key=value form.

.PARAMETER AdvisoryGrader
    Adds must_pass: false to the grader block.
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
        'output-contains',
        'completed',
        'diff-empty',
        'skill-invocation',
        'tool-calls',
        'prompt'
    )]
    [string]$GraderType = 'output-matches',

    [Parameter()]
    [string[]]$Tags = @(),

    [Parameter()]
    [switch]$AdvisoryGrader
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

function ConvertTo-YamlString {
    param([Parameter(Mandatory)][string]$Value)

    ConvertTo-Json -InputObject $Value -Compress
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
    param([Parameter(Mandatory)][string]$Kind)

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

function Get-GraderBlock {
    param(
        [Parameter(Mandatory)][string]$Type,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$SkillSlug,
        [Parameter(Mandatory)][bool]$Advisory
    )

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
        'skill-invocation' {
            $quotedSlug = ConvertTo-YamlString -Value $SkillSlug
            $lines.Add('        config:')
            $lines.Add("          required: [$quotedSlug]")
        }
        'tool-calls' {
            $lines.Add('        config:')
            $lines.Add('          required: ["view"]')
        }
        'output-contains' {
            $lines.Add('        config:')
            $lines.Add('          substring: "<literal phrase>"')
        }
        'output-matches' {
            $lines.Add('        config:')
            $lines.Add('          pattern: "(?i)<regex-source-of-truth>"')
        }
        'prompt' {
            $lines.Add('        config:')
            $lines.Add('          prompt: |')
            $lines.Add('            Score 1 if the response satisfies the selected contract. Score 0 otherwise.')
            $lines.Add('          scoring: scale_1_5')
            $lines.Add('          threshold: 0.85')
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
if (-not [string]::IsNullOrWhiteSpace($TargetSpecPath)) {
    $null = ConvertTo-RepositoryPath -Path $TargetSpecPath -Label 'TargetSpecPath'
}

$hash = Get-NormalizedPromptHash -Text $PromptText
$hash8 = $hash.Substring(0, 8)
$name = "$artifactLeaf-conformance-$hash8"
$graderSuffix = "-$hash8-grader"
$graderLeaf = ConvertTo-Slug -Value $artifactLeaf -MaxLength (60 - $graderSuffix.Length)
$graderName = "$graderLeaf$graderSuffix"
$category = Get-CategoryForKind -Kind $Kind

$environmentArtifact = $stagedPath
if ($Kind -eq 'skill') {
    $environmentArtifact = Get-SkillDirectory -Path $stagedPath
}
$sourcePath = Get-SpecRelativePath -Artifact $environmentArtifact -TargetSpec $TargetSpecPath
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

$promptLines = @($PromptText -split '\r\n|\n|\r')
$promptYaml = @('    prompt: |')
$promptYaml += $promptLines | ForEach-Object { "      $_" }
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
$tagYaml = $tagLines -join "`n"
$graderYaml = Get-GraderBlock `
    -Type $GraderType `
    -Name $graderName `
    -SkillSlug $artifactLeaf `
    -Advisory $AdvisoryGrader.IsPresent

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
    $commentPattern = "#\s*sha256:\s*$hash(?![0-9a-f])"
    $tagPattern = "prompt_sha256:\s*['""]?$hash['""]?(?![0-9a-f])"
    if (
        [Regex]::IsMatch(
            $existing,
            $commentPattern,
            [Text.RegularExpressions.RegexOptions]::IgnoreCase
        ) -or
        [Regex]::IsMatch(
            $existing,
            $tagPattern,
            [Text.RegularExpressions.RegexOptions]::IgnoreCase
        )
    ) {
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
