#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Emits one Vally 0.23.0 grader list entry.

.DESCRIPTION
    Resolves omitted grader types through a fixed table keyed by artifact kind
    and documented check title. No reference prose is interpreted at runtime.

.PARAMETER Kind
    Artifact kind: prompt, instructions, agent, or skill.

.PARAMETER Check
    Documented check identifier or heading title.

.PARAMETER GraderType
    Optional grader type override.

.PARAMETER Advisory
    Adds must_pass: false to the emitted grader.

.PARAMETER TargetSkill
    Optional target skill name for skill-invocation graders, separated from the
    grader name slug.

.PARAMETER ExpectedPath
    Optional workspace-relative file path for file-* graders.

.PARAMETER ExpectedValue
    Optional literal substring, diff snippet, or regex pattern for output-*,
    file-*, or diff-* graders.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('prompt', 'instructions', 'agent', 'skill')]
    [string]$Kind,

    [Parameter(Mandatory)]
    [string]$Check,

    [Parameter()]
    [ValidateSet(
        'completed',
        'exit-success',
        'error-count',
        'skill-invocation',
        'tool-calls',
        'diff-empty',
        'diff-contains',
        'diff-not-contains',
        'file-exists',
        'file-not-exists',
        'file-matches',
        'file-not-matches',
        'output-contains',
        'output-not-contains',
        'output-matches',
        'output-not-matches',
        'prompt',
        'regex',
        'contains',
        'containsall',
        'equals',
        'semantic_similarity'
    )]
    [string]$GraderType,

    [Parameter()]
    [switch]$Advisory,

    [Parameter()]
    [string]$TargetSkill,

    [Parameter()]
    [string]$ExpectedPath,

    [Parameter()]
    [string]$ExpectedValue
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$checkTable = @{
    prompt = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 2; Title = 'Agent Delegation Without Duplication'; Type = 'prompt' }
        [pscustomobject]@{ Number = 3; Title = 'Inputs Documentation Format'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 4; Title = 'Argument Hint Format'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 5; Title = 'Protocol Structure Presence'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 6; Title = 'Step and Phase Heading Consistency'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 7; Title = 'File References as Markdown Links'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 8; Title = 'URL References as Markdown Links'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 9; Title = 'List Type Matches Purpose'; Type = 'prompt' }
        [pscustomobject]@{ Number = 10; Title = 'Prompt Design Principles'; Type = 'prompt' }
        [pscustomobject]@{ Number = 11; Title = 'Few-Shot Examples in Fenced Code Blocks'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 12; Title = 'Subagent Invocation Uses Human-Readable Names'; Type = 'output-matches' }
    )
    instructions = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 2; Title = 'ApplyTo Glob Validity'; Type = 'prompt' }
        [pscustomobject]@{ Number = 3; Title = 'Scope or Applicability Statement'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 4; Title = 'Core Conventions as Bulleted Rules'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 5; Title = 'Code Examples in Fenced Blocks'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 6; Title = 'Patterns to Avoid Section'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 7; Title = 'Validation Tooling References'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 8; Title = 'Cross-File Consistency With Shared Standards'; Type = 'prompt' }
    )
    agent = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 2; Title = 'Conversational vs Autonomous Protocol Distinction'; Type = 'prompt' }
        [pscustomobject]@{ Number = 3; Title = 'Next Agent Named in the Body'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 4; Title = 'Subagent user-invocable Flag'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 5; Title = 'Subagent Structural Template'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 6; Title = 'Skill Preloads and Named Activation'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 7; Title = 'Tool Restrictions Format'; Type = 'prompt' }
        [pscustomobject]@{ Number = 8; Title = 'Subagent Delegation by Human-Readable Name'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 9; Title = 'Phase and Step Heading Consistency'; Type = 'output-matches' }
    )
    skill = @(
        [pscustomobject]@{ Number = 1; Title = 'Natural Positive Trigger'; Type = 'skill-invocation' }
        [pscustomobject]@{ Number = 2; Title = 'Near-Miss Negative Route'; Type = 'skill-invocation' }
        [pscustomobject]@{ Number = 3; Title = 'Manual Slash Activation'; Type = 'skill-invocation' }
        [pscustomobject]@{ Number = 4; Title = 'Required Frontmatter Fields and Directory Match'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 5; Title = 'Relative Path Portability'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 6; Title = 'Progressive Disclosure Structure'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 7; Title = 'Read-Only Mode Discipline'; Type = 'diff-empty' }
        [pscustomobject]@{ Number = 8; Title = 'Script Parity for Cross-Platform Helpers'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 9; Title = 'H1 Purpose Alignment'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 10; Title = 'Required Frontmatter Fields'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 11; Title = 'Troubleshooting Section'; Type = 'output-matches' }
    )
}

function ConvertTo-Slug {
    param([Parameter(Mandatory)][string]$Value)

    $slug = $Value.ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $slug = $slug.Trim('-')
    if ([string]::IsNullOrEmpty($slug)) {
        $slug = 'check'
    }
    if ($slug.Length -gt 60) {
        $slug = $slug.Substring(0, 60).TrimEnd('-')
    }
    $slug
}

function ConvertTo-YamlString {
    param([Parameter(Mandatory)][string]$Value)

    ConvertTo-Json -InputObject $Value -Compress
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

function Resolve-CheckGraderType {
    param(
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Check
    )

    $candidate = $Check
    foreach ($entry in $checkTable[$Kind]) {
        $number = [string]$entry.Number
        $title = $entry.Title
        $slug = ConvertTo-Slug -Value $title
        $aliases = @(
            $title
            $slug
            "check $number`: $title"
            "check-$number-$slug"
        )
        if ($aliases -contains $candidate) {
            return $entry.Type
        }
    }
    throw "Check '$Check' not found in the $Kind mapping."
}

if (-not $PSBoundParameters.ContainsKey('GraderType')) {
    $GraderType = Resolve-CheckGraderType -Kind $Kind -Check $Check
}
else {
    $GraderType = Resolve-CanonicalGraderType -Type $GraderType
}

$checkSlug = ConvertTo-Slug -Value $Check
$graderName = $checkSlug
$graderTypeNames = @(
    'completed'
    'exit-success'
    'error-count'
    'skill-invocation'
    'tool-calls'
    'diff-empty'
    'diff-contains'
    'diff-not-contains'
    'file-exists'
    'file-not-exists'
    'file-contains'
    'file-not-contains'
    'file-matches'
    'file-not-matches'
    'output-contains'
    'output-not-contains'
    'output-matches'
    'output-not-matches'
    'transcript-contains'
    'transcript-not-contains'
    'transcript-matches'
    'transcript-not-matches'
    'assistant-contains-tool-output'
    'system-event'
    'custom-metrics'
    'max-repeat'
    'loop-outcome'
    'run-command'
    'program'
    'prompt'
    'panel'
    'turn-count'
    'token-budget'
    'tool-call-count'
    'step-count'
    'wall-time'
)
if ($graderTypeNames -contains $graderName) {
    $graderName = ConvertTo-Slug -Value "$graderName-check"
}

$resolvedSkill = if (-not [string]::IsNullOrWhiteSpace($TargetSkill)) {
    ConvertTo-Slug -Value $TargetSkill
}
else {
    $checkSlug
}

$resolvedPath = if (-not [string]::IsNullOrWhiteSpace($ExpectedPath)) {
    $ExpectedPath
}
else {
    $null
}

$resolvedValue = if (-not [string]::IsNullOrWhiteSpace($ExpectedValue)) {
    $ExpectedValue
}
else {
    $null
}

$lines = [Collections.Generic.List[string]]::new()
$lines.Add("  - type: $GraderType")
$lines.Add("    name: $graderName")
if ($Advisory.IsPresent) {
    $lines.Add('    must_pass: false')
}

switch ($GraderType) {
    'completed' {
    }
    'diff-empty' {
    }
    'error-count' {
        $lines.Add('    config:')
        $lines.Add('      max: 0')
    }
    'skill-invocation' {
        $quotedSkill = ConvertTo-YamlString -Value $resolvedSkill
        $lines.Add('    config:')
        $lines.Add("      required: [$quotedSkill]")
    }
    'tool-calls' {
        $lines.Add('    config:')
        $lines.Add('      required: ["view"]')
    }
    'diff-contains' {
        $value = if ($null -ne $resolvedValue) { $resolvedValue } else { '<expected diff snippet>' }
        $lines.Add('    config:')
        $lines.Add("      value: $(ConvertTo-YamlString -Value $value)")
    }
    'diff-not-contains' {
        $value = if ($null -ne $resolvedValue) { $resolvedValue } else { '<forbidden diff snippet>' }
        $lines.Add('    config:')
        $lines.Add("      value: $(ConvertTo-YamlString -Value $value)")
    }
    'file-exists' {
        $path = if ($null -ne $resolvedPath) { $resolvedPath } else { '<expected-file-path>' }
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $path)")
    }
    'file-not-exists' {
        $path = if ($null -ne $resolvedPath) { $resolvedPath } else { '<forbidden-file-path>' }
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $path)")
    }
    'file-matches' {
        $path = if ($null -ne $resolvedPath) { $resolvedPath } else { '<expected-file-path>' }
        $pattern = if ($null -ne $resolvedValue) { $resolvedValue } else { '(?i)<expected-file-pattern>' }
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $path)")
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $pattern)")
    }
    'file-not-matches' {
        $path = if ($null -ne $resolvedPath) { $resolvedPath } else { '<expected-file-path>' }
        $pattern = if ($null -ne $resolvedValue) { $resolvedValue } else { '(?i)<forbidden-file-pattern>' }
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $path)")
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $pattern)")
    }
    'output-contains' {
        $substring = if ($null -ne $resolvedValue) { $resolvedValue } else { '<literal phrase>' }
        $lines.Add('    config:')
        $lines.Add("      substring: $(ConvertTo-YamlString -Value $substring)")
    }
    'output-not-contains' {
        $substring = if ($null -ne $resolvedValue) { $resolvedValue } else { '<forbidden literal phrase>' }
        $lines.Add('    config:')
        $lines.Add("      substring: $(ConvertTo-YamlString -Value $substring)")
    }
    'output-matches' {
        $pattern = if ($null -ne $resolvedValue) { $resolvedValue } else { '(?i)<regex-source-of-truth>' }
        $lines.Add('    config:')
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $pattern)")
    }
    'output-not-matches' {
        $pattern = if ($null -ne $resolvedValue) { $resolvedValue } else { '(?i)<forbidden-regex-pattern>' }
        $lines.Add('    config:')
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $pattern)")
    }
    'prompt' {
        $lines.Add('    config:')
        $lines.Add('      prompt: |')
        $lines.Add('        Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.')
        $lines.Add('      scoring: scale_1_5')
        $lines.Add('      threshold: 0.85')
        $lines.Add('      evidence:')
        $lines.Add('        - trajectory')
    }
}

$lines -join "`n"
