#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Emits the canonical Vally grader block for a (kind, check) pair.

.DESCRIPTION
    Reads `references/grader-catalog.md` and `references/<kind>.md` (sibling to
    this script under .github/skills/hve-core/vally-tests/) and emits the
    grader block recommended for the named check. Pure transformation: no
    Vally invocation, no network, no LLM call. The output is a fragment that
    nests cleanly under the `graders:` key of a stimulus block.

.PARAMETER Kind
    Artifact kind. One of: prompt, instructions, agent, skill.

.PARAMETER Check
    Check identifier as named in references/<kind>.md. Matched
    case-insensitively against any heading or anchor.

.PARAMETER GraderType
    Override the grader type. Defaults to the recommendation in the per-kind
    reference. Supports the Vally 0.21.0 three-tier grader contract.

.EXAMPLE
    ./Select-Grader.ps1 -Kind prompt -Check 'agent-attribution'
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
        'diff-empty', 'diff-contains', 'diff-not-contains', 'tool-calls', 'skill-invocation',
        'file-exists', 'file-not-exists', 'file-matches', 'file-not-matches', 'run-command',
        'completed', 'loop-outcome', 'max-repeat', 'error-count', 'output-contains',
        'output-not-contains', 'output-matches', 'output-not-matches', 'prompt', 'panel'
    )]
    [string]$GraderType
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$skillRoot = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$referencesDir = Join-Path $skillRoot 'references'
$kindReference = Join-Path $referencesDir "$Kind`s.md"
if ($Kind -eq 'instructions') { $kindReference = Join-Path $referencesDir 'instructions.md' }

if (-not (Test-Path -LiteralPath $kindReference)) {
    throw "Per-kind reference not found: $kindReference"
}

if (-not $PSBoundParameters.ContainsKey('GraderType')) {
    $referenceText = Get-Content -LiteralPath $kindReference -Raw
    $checkPattern = [Regex]::Escape($Check)
    $headingMatch = [Regex]::Match(
        $referenceText,
        "(?im)^\s*#{2,6}\s+.*$checkPattern.*?$"
    )
    if (-not $headingMatch.Success) {
        throw "Check '$Check' not found in $kindReference."
    }
    $tail = $referenceText.Substring($headingMatch.Index)
    $graderMatch = [Regex]::Match(
        $tail,
        '(?im)\b(skill-invocation|output-not-contains|output-not-matches|diff-not-contains|' +
        'file-not-exists|file-not-matches|output-contains|output-matches|diff-contains|' +
        'file-matches|loop-outcome|semantic_similarity|file-exists|diff-empty|tool-calls|' +
        'run-command|max-repeat|error-count|completed|prompt|panel|contains|regex)\b'
    )
    $token = if ($graderMatch.Success) { $graderMatch.Value.ToLowerInvariant() } else { 'output-matches' }
    $GraderType = switch ($token) {
        'semantic_similarity' { 'prompt' }
        'contains'            { 'output-contains' }
        'regex'               { 'output-matches' }
        default               { $token }
    }
}

switch ($GraderType) {
    'diff-empty' {
@"
  - type: diff-empty
    name: $Check
"@
    }
    'diff-contains' {
@"
  - type: diff-contains
    name: $Check
    config:
      value: "<expected diff text>"
"@
    }
    'diff-not-contains' {
@"
  - type: diff-not-contains
    name: $Check
    config:
      value: "<expected absent diff text>"
"@
    }
    'tool-calls' {
@"
  - type: tool-calls
    name: $Check
    config:
      required: ["<tool-name>"]
"@
    }
    'skill-invocation' {
@"
  - type: skill-invocation
    name: $Check
    config:
      required: ["<skill-name>"]
"@
    }
    'file-exists' {
@"
  - type: file-exists
    name: $Check
    config:
      path: "<workspace-relative-path>"
"@
    }
    'file-not-exists' {
@"
  - type: file-not-exists
    name: $Check
    config:
      path: "<workspace-relative-path>"
"@
    }
    'file-matches' {
@"
  - type: file-matches
    name: $Check
    config:
      path: "<workspace-relative-path>"
      pattern: "(?i)<regex>"
"@
    }
    'file-not-matches' {
@"
  - type: file-not-matches
    name: $Check
    config:
      path: "<workspace-relative-path>"
      pattern: "(?i)<regex>"
"@
    }
    'run-command' {
@"
  - type: run-command
    name: $Check
    config:
      command: "<verification-command>"
"@
    }
    'completed' {
@"
  - type: completed
    name: $Check
"@
    }
    'loop-outcome' {
@"
  - type: loop-outcome
    name: $Check
    config:
      max_acceptable_retries: 1
"@
    }
    'max-repeat' {
@"
  - type: max-repeat
    name: $Check
    config:
      max: 3
"@
    }
    'error-count' {
@"
  - type: error-count
    name: $Check
    config:
      max: 0
"@
    }
    'output-not-contains' {
@"
  - type: output-not-contains
    name: $Check
    config:
      substring: "<literal phrase>"
"@
    }
    'output-not-matches' {
@"
  - type: output-not-matches
    name: $Check
    config:
      pattern: "(?i)<regex-source-of-truth>"
"@
    }
    'prompt' {
@"
  - type: prompt
    name: $Check
    config:
      prompt: |
        Score 1 if the response satisfies the $Check contract. Score 0 otherwise.
      scoring: scale_1_5
      threshold: 0.85
      evidence: [trajectory]
      evidence_read_budget:
        max_tool_calls: 12
        max_result_chars: 16000
        max_total_chars: 64000
"@
    }
    'panel' {
@"
  - type: panel
    name: $Check
    config:
      models:
        - "<judge-model-a>"
        - model: "<judge-model-b>"
          reasoning_effort: "high"
      aggregation: unanimous
      criteria:
        - name: contract
          description: "Response satisfies the $Check contract."
          scoring: scale_1_5
          pass_threshold: 0.85
          required: true
      overall_threshold: 0.85
      evidence: [trajectory]
      evidence_read_budget:
        max_tool_calls: 12
        max_result_chars: 16000
        max_total_chars: 64000
"@
    }
    'output-contains' {
@"
  - type: output-contains
    name: $Check
    config:
      substring: "<literal phrase>"
"@
    }
    'output-matches' {
@"
  - type: output-matches
    name: $Check
    config:
      pattern: "(?i)<regex-source-of-truth>"
"@
    }
}
