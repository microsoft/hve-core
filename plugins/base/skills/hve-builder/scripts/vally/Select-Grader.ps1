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
    Target skill name for skill-invocation graders, required whenever the
    resolved grader type is skill-invocation.

.PARAMETER Disallowed
    Emits an unscoped disallowed skill-invocation prohibition instead of a
    parent turn-0 required activation check.

.PARAMETER ExpectedPath
    Workspace-relative file path required for file-* graders.

.PARAMETER ExpectedValue
    Concrete literal substring, diff snippet, or regex pattern required for
    output-*, file-matches, file-not-matches, and diff-* graders.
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
    [switch]$Disallowed,

    [Parameter()]
    [string]$ExpectedPath,

    [Parameter()]
    [AllowEmptyString()]
    [string]$ExpectedValue
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$checkTable = @{
    prompt = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 2; Title = 'Agent Delegation Without Duplication'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 3; Title = 'Inputs Documentation Format'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 4; Title = 'Argument Hint Format'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 5; Title = 'Protocol Structure Presence'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 6; Title = 'Step and Phase Heading Consistency'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 7; Title = 'File References as Markdown Links'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 8; Title = 'URL References as Markdown Links'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 9; Title = 'List Type Matches Purpose'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 10; Title = 'Prompt Design Principles'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 11; Title = 'Few-Shot Examples in Fenced Code Blocks'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 12; Title = 'Subagent Invocation Uses Human-Readable Names'; Type = 'output-matches'; Route = ''; Aliases = @() }
    )
    instructions = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 2; Title = 'ApplyTo Glob Validity'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 3; Title = 'Scope or Applicability Statement'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 4; Title = 'Core Conventions as Bulleted Rules'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 5; Title = 'Code Examples in Fenced Blocks'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 6; Title = 'Patterns to Avoid Section'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 7; Title = 'Validation Tooling References'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 8; Title = 'Cross-File Consistency With Shared Standards'; Type = 'prompt'; Route = ''; Aliases = @() }
    )
    agent = @(
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 2; Title = 'Conversational vs Autonomous Protocol Distinction'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 3; Title = 'Next Agent Named in the Body'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 4; Title = 'Subagent user-invocable Flag'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 5; Title = 'Subagent Structural Template'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 6; Title = 'Skill Preloads and Named Activation'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 7; Title = 'Tool Restrictions Format'; Type = 'prompt'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 8; Title = 'Subagent Delegation by Human-Readable Name'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 9; Title = 'Phase and Step Heading Consistency'; Type = 'output-matches'; Route = ''; Aliases = @() }
    )
    skill = @(
        [pscustomobject]@{ Number = 1; Title = 'Natural Positive Trigger'; Type = 'skill-invocation'; Route = 'positive'; Aliases = @() }
        [pscustomobject]@{ Number = 2; Title = 'Near-Miss Negative Route'; Type = 'skill-invocation'; Route = 'negative'; Aliases = @() }
        [pscustomobject]@{
            Number = 3
            Title = 'Manual Slash Activation (`disable-model-invocation: true`)'
            Type = 'skill-invocation'
            Route = 'positive'
            Aliases = @(
                'Manual Slash Activation'
                'Manual Slash Activation (disable-model-invocation: true)'
            )
        }
        [pscustomobject]@{ Number = 4; Title = 'Required Frontmatter Fields and Directory Match'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 5; Title = 'Relative Path Portability'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 6; Title = 'Progressive Disclosure Structure'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 7; Title = 'Read-Only Mode Discipline'; Type = 'diff-empty'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 8; Title = 'Script Parity for Cross-Platform Helpers'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 9; Title = 'H1 Purpose Alignment'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 10; Title = 'Required Frontmatter Fields'; Type = 'output-matches'; Route = ''; Aliases = @() }
        [pscustomobject]@{ Number = 11; Title = 'Troubleshooting Section'; Type = 'output-matches'; Route = ''; Aliases = @() }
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

function Resolve-CheckEntry {
    param(
        [Parameter(Mandatory)][string]$Kind,
        [Parameter(Mandatory)][string]$Check
    )

    $candidate = $Check
    foreach ($entry in $checkTable[$Kind]) {
        $number = [string]$entry.Number
        $titles = @($entry.Title) + @($entry.Aliases)
        foreach ($title in $titles) {
            $slug = ConvertTo-Slug -Value $title
            $aliases = @(
                $title
                $slug
                "check $number`: $title"
                "check-$number-$slug"
            )
            if ($aliases -contains $candidate) {
                return $entry
            }
        }
    }
    return $null
}

$matchedEntry = Resolve-CheckEntry -Kind $Kind -Check $Check
$resolvedRoute = if ($null -ne $matchedEntry) { [string]$matchedEntry.Route } else { '' }
if ($Disallowed.IsPresent) {
    $resolvedRoute = 'negative'
}

if (-not $PSBoundParameters.ContainsKey('GraderType')) {
    if ($null -eq $matchedEntry) {
        throw "Check '$Check' not found in the $Kind mapping."
    }
    $GraderType = $matchedEntry.Type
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

$needsPath = $GraderType -in @('file-exists', 'file-not-exists', 'file-matches', 'file-not-matches')
$needsValue = $GraderType -in @(
    'diff-contains'
    'diff-not-contains'
    'file-matches'
    'file-not-matches'
    'output-contains'
    'output-not-contains'
    'output-matches'
    'output-not-matches'
)

if ($GraderType -eq 'skill-invocation' -and [string]::IsNullOrWhiteSpace($TargetSkill)) {
    throw 'TargetSkill is required for skill-invocation graders.'
}
if ($needsPath -and [string]::IsNullOrWhiteSpace($ExpectedPath)) {
    throw "ExpectedPath is required for $GraderType graders."
}
if ($needsValue -and (-not $PSBoundParameters.ContainsKey('ExpectedValue') -or [string]::IsNullOrEmpty($ExpectedValue))) {
    throw "ExpectedValue is required for $GraderType graders."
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
        $resolvedSkill = ConvertTo-Slug -Value $TargetSkill
        $quotedSkill = ConvertTo-YamlString -Value $resolvedSkill
        if ($resolvedRoute -eq 'negative') {
            $lines.Add('    config:')
            $lines.Add("      disallowed: [$quotedSkill]")
        }
        else {
            $lines.Add('    scope: parent')
            $lines.Add('    turn: 0')
            $lines.Add('    config:')
            $lines.Add("      required: [$quotedSkill]")
        }
    }
    'tool-calls' {
        $lines.Add('    config:')
        $lines.Add('      required: ["view"]')
    }
    'diff-contains' {
        $lines.Add('    config:')
        $lines.Add("      value: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'diff-not-contains' {
        $lines.Add('    config:')
        $lines.Add("      value: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'file-exists' {
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $ExpectedPath)")
    }
    'file-not-exists' {
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $ExpectedPath)")
    }
    'file-matches' {
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $ExpectedPath)")
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'file-not-matches' {
        $lines.Add('    config:')
        $lines.Add("      path: $(ConvertTo-YamlString -Value $ExpectedPath)")
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'output-contains' {
        $lines.Add('    config:')
        $lines.Add("      substring: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'output-not-contains' {
        $lines.Add('    config:')
        $lines.Add("      substring: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'output-matches' {
        $lines.Add('    config:')
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
    }
    'output-not-matches' {
        $lines.Add('    config:')
        $lines.Add("      pattern: $(ConvertTo-YamlString -Value $ExpectedValue)")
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
