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
        'skill-invocation',
        'tool-calls',
        'diff-empty',
        'output-contains',
        'output-matches',
        'prompt',
        'regex',
        'contains',
        'semantic_similarity'
    )]
    [string]$GraderType,

    [Parameter()]
    [switch]$Advisory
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
        [pscustomobject]@{ Number = 1; Title = 'Required Frontmatter Fields'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 2; Title = 'Name Matches Directory'; Type = 'prompt' }
        [pscustomobject]@{ Number = 4; Title = 'H1 Title Matches Skill Purpose'; Type = 'prompt' }
        [pscustomobject]@{ Number = 5; Title = 'Required Content Sections'; Type = 'prompt' }
        [pscustomobject]@{ Number = 6; Title = 'Relative Path Portability'; Type = 'prompt' }
        [pscustomobject]@{ Number = 7; Title = 'Progressive Disclosure Structure'; Type = 'prompt' }
        [pscustomobject]@{ Number = 8; Title = 'Script Parity for Cross-Platform Helpers'; Type = 'prompt' }
        [pscustomobject]@{ Number = 9; Title = 'Troubleshooting Section'; Type = 'output-matches' }
        [pscustomobject]@{ Number = 10; Title = 'Semantic Invocation Alignment'; Type = 'prompt' }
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

function Resolve-CanonicalGraderType {
    param([Parameter(Mandatory)][string]$Type)

    switch ($Type) {
        'regex' { 'output-matches' }
        'contains' { 'output-contains' }
        'semantic_similarity' { 'prompt' }
        default { $Type }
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

$graderName = ConvertTo-Slug -Value $Check
$graderTypeNames = @(
    'completed'
    'skill-invocation'
    'tool-calls'
    'diff-empty'
    'output-contains'
    'output-matches'
    'prompt'
)
if ($graderTypeNames -contains $graderName) {
    $graderName = ConvertTo-Slug -Value "$graderName-check"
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
    'skill-invocation' {
        $required = ConvertTo-Slug -Value $Check
        $lines.Add('    config:')
        $lines.Add("      required: [""$required""]")
    }
    'tool-calls' {
        $lines.Add('    config:')
        $lines.Add('      required: ["view"]')
    }
    'output-contains' {
        $lines.Add('    config:')
        $lines.Add('      substring: "<literal phrase>"')
    }
    'output-matches' {
        $lines.Add('    config:')
        $lines.Add('      pattern: "(?i)<regex-source-of-truth>"')
    }
    'prompt' {
        $lines.Add('    config:')
        $lines.Add('      prompt: |')
        $lines.Add('        Score the response from 1 to 5 for satisfying the selected contract. Use 5 for complete satisfaction and 1 for no satisfaction.')
        $lines.Add('      scoring: scale_1_5')
        $lines.Add('      threshold: 0.85')
    }
}

$lines -join "`n"
