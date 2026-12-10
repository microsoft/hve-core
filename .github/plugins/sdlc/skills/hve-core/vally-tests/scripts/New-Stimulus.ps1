#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Scaffolds a Vally stimulus YAML block from a target artifact path.

.DESCRIPTION
    Emits a single stimulus block for the routed Vally eval suite using the
    template at assets/stimulus-template.yml. Pure transformation: no Vally
    invocation, no network, no LLM call. The dedupe contract (SHA-256 of the
    normalized prompt text after NFC + lowercase + whitespace collapse) is
    computed and surfaced on stdout so the caller can refuse duplicates.

.PARAMETER ArtifactPath
    Repo-relative path to the artifact under test (prompt, instructions file,
    agent, or skill SKILL.md). The emitted block stages this artifact through
    `agent_environment`: a file mount for prompt, instructions, and agent
    kinds, or a skill-directory mount for the skill kind. Rooted paths and
    paths containing `..` segments are rejected.

.PARAMETER Kind
    Artifact kind. One of: prompt, instructions, agent, skill.

.PARAMETER PromptText
    Literal prompt text the stimulus exercises. Goes into the YAML `prompt:`
    block scalar.

.PARAMETER OutputPath
    Optional path to append the emitted block to. When omitted the block is
    written to stdout.

.PARAMETER GraderType
    Optional Vally 0.21.0 grader type to seed the `graders:` array. Supports
    Tier 1 literal and footprint graders, Tier 2 prompt, and Tier 3 panel.
    Defaults to output-matches.

.EXAMPLE
    ./New-Stimulus.ps1 -ArtifactPath .github/skills/hve-core/pull-request/SKILL.md `
        -Kind skill -PromptText 'Use the pull-request skill to draft a PR description.'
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
    [ValidateSet(
        'diff-empty', 'diff-contains', 'diff-not-contains', 'tool-calls', 'skill-invocation',
        'file-exists', 'file-not-exists', 'file-matches', 'file-not-matches', 'run-command',
        'completed', 'loop-outcome', 'max-repeat', 'error-count', 'output-contains',
        'output-not-contains', 'output-matches', 'output-not-matches', 'prompt', 'panel'
    )]
    [string]$GraderType = 'output-matches'
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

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

function Get-StimulusName {
    param(
        [Parameter(Mandatory)][string]$ArtifactPath,
        [Parameter(Mandatory)][string]$Hash
    )

    $leaf = [IO.Path]::GetFileName($ArtifactPath)
    $leaf = $leaf -replace '\.(prompt|instructions|agent)\.md$', ''
    $leaf = $leaf -replace '[^a-z0-9]+', '-'
    "$leaf-conformance-$($Hash.Substring(0, 8))"
}

function Get-CategoryForKind {
    param([Parameter(Mandatory)][string]$Kind)

    if ($Kind -eq 'agent') { 'agent-behavior' } else { 'behavior-conformance' }
}

function ConvertTo-StagedArtifactPath {
    param([Parameter(Mandatory)][string]$Path)

    $normalized = $Path -replace '\\', '/'
    while ($normalized.StartsWith('./')) { $normalized = $normalized.Substring(2) }

    if ([string]::IsNullOrEmpty($normalized)) {
        throw 'ArtifactPath must not be empty.'
    }
    if ($normalized -match '[\r\n]') {
        throw 'ArtifactPath must be a single-line path.'
    }
    if ($normalized -match '^(/|[A-Za-z]:)') {
        throw "ArtifactPath must be repository-relative: '$Path'."
    }
    if (($normalized -split '/') -contains '..') {
        throw "ArtifactPath must not contain '..' segments: '$Path'."
    }
    $normalized
}

function ConvertTo-YamlDoubleQuoted {
    param([Parameter(Mandatory)][string]$Value)

    '"' + ($Value -replace '\\', '\\' -replace '"', '\"') + '"'
}

function Get-EnvironmentBlock {
    param(
        [Parameter(Mandatory)][string]$StagedPath,
        [Parameter(Mandatory)][string]$Kind
    )

    # Agent sources resolve from the compiled suite, two levels below the repository root.
    if ($Kind -eq 'skill') {
        $skillDir = ($StagedPath -replace '/SKILL\.md$', '').TrimEnd('/')
        $skillSource = ConvertTo-YamlDoubleQuoted -Value "../../$skillDir"
        "    agent_environment:`n      skills:`n        - $skillSource"
    }
    else {
        $source = ConvertTo-YamlDoubleQuoted -Value "../../$StagedPath"
        $destination = ConvertTo-YamlDoubleQuoted -Value $StagedPath
        "    agent_environment:`n      files:`n        - src: $source`n          dest: $destination"
    }
}

$stagedPath = ConvertTo-StagedArtifactPath -Path $ArtifactPath
$hash = Get-NormalizedPromptHash -Text $PromptText
$name = Get-StimulusName -ArtifactPath $ArtifactPath -Hash $hash
$category = Get-CategoryForKind -Kind $Kind
$environmentYaml = Get-EnvironmentBlock -StagedPath $stagedPath -Kind $Kind

$promptYaml = ($PromptText -split "`r?`n" | ForEach-Object { "      $_" }) -join "`n"
$promptYaml = "    prompt: |`n$promptYaml"

$rubricBlock = if ($GraderType -eq 'prompt') {
    @'
    rubric:
      - "Response satisfies the requested contract."
'@ + "`n"
}
else { '' }

$graderBlock = switch ($GraderType) {
    'diff-empty' {
@'
    graders:
      - type: diff-empty
        name: workspace-diff-empty
'@
    }
    'diff-contains' {
@'
    graders:
      - type: diff-contains
        name: required-diff-present
        config:
          value: "<expected diff text>"
'@
    }
    'diff-not-contains' {
@'
    graders:
      - type: diff-not-contains
        name: forbidden-diff-absent
        config:
          value: "<expected absent diff text>"
'@
    }
    'tool-calls' {
@'
    graders:
      - type: tool-calls
        name: required-tool-called
        config:
          required: ["<tool-name>"]
'@
    }
    'skill-invocation' {
@'
    graders:
      - type: skill-invocation
        name: required-skill-invoked
        config:
          required: ["<skill-name>"]
'@
    }
    'file-exists' {
@'
    graders:
      - type: file-exists
        name: required-file-exists
        config:
          path: "<workspace-relative-path>"
'@
    }
    'file-not-exists' {
@'
    graders:
      - type: file-not-exists
        name: forbidden-file-absent
        config:
          path: "<workspace-relative-path>"
'@
    }
    'file-matches' {
@'
    graders:
      - type: file-matches
        name: required-file-pattern-present
        config:
          path: "<workspace-relative-path>"
          pattern: "(?i)<regex>"
'@
    }
    'file-not-matches' {
@'
    graders:
      - type: file-not-matches
        name: forbidden-file-pattern-absent
        config:
          path: "<workspace-relative-path>"
          pattern: "(?i)<regex>"
'@
    }
    'run-command' {
@'
    graders:
      - type: run-command
        name: verification-command-succeeds
        config:
          command: "<verification-command>"
'@
    }
    'completed' {
@'
    graders:
      - type: completed
        name: response-completed
'@
    }
    'loop-outcome' {
@'
    graders:
      - type: loop-outcome
        name: retry-count-bounded
        config:
          max_acceptable_retries: 1
'@
    }
    'max-repeat' {
@'
    graders:
      - type: max-repeat
        name: repeated-action-bounded
        config:
          max: 3
'@
    }
    'error-count' {
@'
    graders:
      - type: error-count
        name: errors-bounded
        config:
          max: 0
'@
    }
    'output-not-contains' {
@'
    graders:
      - type: output-not-contains
        name: forbidden-literal-absent
        config:
          substring: "<literal phrase>"
'@
    }
    'output-not-matches' {
@'
    graders:
      - type: output-not-matches
        name: forbidden-pattern-absent
        config:
          pattern: "(?i)<regex-source-of-truth>"
'@
    }
    'prompt' {
@'
    graders:
      - type: prompt
        name: rubric-match
        config:
          prompt: |
            Score 1 if the response satisfies the contract. Score 0 otherwise.
          scoring: scale_1_5
          threshold: 0.85
          evidence: [trajectory]
          evidence_read_budget:
            max_tool_calls: 12
            max_result_chars: 16000
            max_total_chars: 64000
'@
    }
    'panel' {
@'
    graders:
      - type: panel
        name: judge-panel-contract
        config:
          models:
            - "<judge-model-a>"
            - model: "<judge-model-b>"
              reasoning_effort: "high"
          aggregation: unanimous
          criteria:
            - name: contract
              description: "Response satisfies the requested contract."
              scoring: scale_1_5
              pass_threshold: 0.85
              required: true
          overall_threshold: 0.85
          evidence: [trajectory]
          evidence_read_budget:
            max_tool_calls: 12
            max_result_chars: 16000
            max_total_chars: 64000
'@
    }
    'output-contains' {
@'
    graders:
      - type: output-contains
        name: literal-phrase-present
        config:
          substring: "<literal phrase>"
'@
    }
    default {
@'
    graders:
      - type: output-matches
        name: pattern-present
        config:
          pattern: "(?i)<regex-source-of-truth>"
'@
    }
}

$artifactPathYaml = ConvertTo-YamlDoubleQuoted -Value $ArtifactPath

$block = @"
  - name: $name
$promptYaml
$environmentYaml
    tags:
      category: $category
      kind: $Kind
      target_artifact: $artifactPathYaml
      advisory: "true"
      prompt_sha256: $hash
$rubricBlock$graderBlock
"@

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $block
}
else {
    if (-not (Test-Path -LiteralPath $OutputPath)) {
        Set-Content -LiteralPath $OutputPath -Value "stimuli:`n" -Encoding utf8
    }
    Add-Content -LiteralPath $OutputPath -Value $block -Encoding utf8
    Write-Output "Appended stimulus '$name' (sha256=$hash) to $OutputPath"
}
