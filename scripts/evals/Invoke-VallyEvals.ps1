#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Executes vally evals for the AI artifacts changed in a pull request.

.DESCRIPTION
    Reads the changed-artifact manifest produced by `Get-ChangedAIArtifact.ps1`,
    resolves each artifact to its matching eval spec(s) via the same
    `StimulusIndex` used by `Test-StimulusPresence.ps1`, and invokes
    `vally eval` exactly once per unique spec path. Per-spec results are
    aggregated into:

      logs/eval-results-<kind>-<artifactId>.json - one file per artifact, with
                                                   its associated spec results
      logs/eval-summary.json                     - roll-up totals + perArtifact
                                                   + perSpec arrays for CI

    Exit codes:
      0 = all changed artifacts passed (or manifest is empty / only deletions).
      1 = at least one spec failed (non-zero vally exit code or failed trials).
      2 = invalid input: missing manifest, missing eval root, or missing
          coverage for any non-deleted artifact (should have been caught by
          `Test-StimulusPresence.ps1` upstream).

.PARAMETER ManifestPath
    Path to the changed-artifact manifest. Defaults to
    `logs/changed-ai-artifacts.json`. Resolved relative to the repository root
    when not absolute.

.PARAMETER ChangedSpecManifestPath
    Optional path to a synthetic-artifact manifest produced by
    `Get-ChangedSpecStimulus.ps1`. Its entries (one per stimulus added or
    modified in a changed eval spec) are unioned into the execution set, deduped
    by `kind:artifactId`, so a changed test runs even when the underlying AI
    artifact is unchanged (issue #2297). Resolved relative to the repository
    root when not absolute. Ignored when empty or missing.

.PARAMETER PlanPath
    Optional canonical eval plan. Must be supplied with ShardId. Planned
    workers validate plan and manifest digests plus exact artifact and run-key
    ownership before model-backed execution.

.PARAMETER ShardId
    Ordinary shard identifier from PlanPath. Must be supplied with PlanPath.

.PARAMETER EvalRoot
    Filesystem path to the eval spec root. Defaults to `evals/`. Resolved
    relative to the repository root when not absolute.

.PARAMETER LogsDir
    Directory where per-artifact JSON files and the eval-summary are written.
    Defaults to `logs/`. Created if it does not exist.

.PARAMETER Model
    Model passed to `vally eval --model`. Also forwarded to
    `Invoke-BaselineEquivalence.ps1` when baseline equivalence is explicitly
    enabled. Defaults to `gpt-6-luna`.

.PARAMETER VallyCommand
    Path or name of the vally executable. Defaults to `vally`. Tests pass the
    absolute path to `scripts/tests/evals/fixtures/stub-vally.ps1`.

.PARAMETER EquivalenceDriverPath
    Path to the baseline-equivalence driver script used when
    `-EnableBaselineEquivalence` is set. Defaults to
    `<RepoRoot>/scripts/evals/Invoke-BaselineEquivalence.ps1`. Tests override this
    to point at a stub script.

.PARAMETER EquivalenceTier
    Tier passed to the equivalence driver (`devloop`, `calibration`, or `ci`).
    Defaults to `devloop`. `calibration` runs the fixed two-model set while keeping
    comparison and divergence evidence report-only; deterministic and structural
    failures remain authoritative.
    Applies only when `-EnableBaselineEquivalence` is set. Per DD-01, `devloop`
    equivalence dispatch is advisory: failures surface in summary JSON but do
    not increment `failedSpecs` or change exit code. This ValidateSet must stay in
    step with the driver's accepted tiers, which reject the retired `pr` and
    `nightly` names outright rather than aliasing them.

.PARAMETER EnableBaselineEquivalence
    Enables Tier 2 baseline-equivalence dispatch for changed or affected agents.
    Disabled by default for PR-time eval execution.

.PARAMETER FailFast
    Stop after the first spec invocation that returns a non-zero exit code or
    any failed trial. Default: process every spec, then exit non-zero if any
    failed.

.PARAMETER SkipInputModeration
    Skip pre-eval content moderation of stimulus prompts. Default: $false.

.PARAMETER SkipOutputModeration
    Skip post-eval content moderation of model outputs. Default: $false.

.PARAMETER ModerationThreshold
    Toxicity threshold (0.0-1.0) for content moderation. Defaults to 0.5.
    Individual specs may override this via the optional top-level
    `moderation.threshold` field.

.PARAMETER RepoRoot
    Repository root. Defaults to `git rev-parse --show-toplevel`.

.EXAMPLE
    pwsh scripts/evals/Invoke-VallyEvals.ps1

    Reads `logs/changed-ai-artifacts.json`, runs the matched specs against
    `vally`, and writes per-artifact + summary JSON under `logs/`.

.NOTES
    Runs from the PR-time `eval-execute` job once coverage and lint pass.
#>
[CmdletBinding()]
param(
    [string]$ManifestPath,
    [string]$ChangedSpecManifestPath,
    [string]$PlanPath,
    [string]$ShardId,
    [string]$EvalRoot,
    [string]$LogsDir,
    [ValidateSet('agent','prompt','instruction','skill')]
    [string[]]$Kind = @(),
    [string]$Model = 'gpt-6-luna',
    [string]$ReasoningEffort,
    [string]$VallyCommand = 'vally',
    [string]$EquivalenceDriverPath,
    [ValidateSet('devloop','calibration','ci')]
    [string]$EquivalenceTier = 'devloop',
    [switch]$EnableBaselineEquivalence,

    # Restrict equivalence execution to agents whose guards match this corpus. Stimulus
    # backlinks identify related artifacts and do not authorize an equivalence subject:
    # the corpus and its customization-boundary guards encode the RPI agent's contract,
    # so scoring another agent against them fails for reasons unrelated to equivalence.
    [Parameter(Mandatory = $false)]
    [string[]]$EquivalenceSubject = @('rpi-agent'),
    [switch]$FailFast,
    [switch]$SkipInputModeration,
    [switch]$SkipOutputModeration,
    [double]$ModerationThreshold = 0.5,
    [string]$RepoRoot
)

$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Modules/StimulusIndex.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules/VallyRunner.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules/ArtifactDetection.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'Modules/EvalSpecSchema.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force

if (-not (Get-Module -Name powershell-yaml)) {
    Import-Module powershell-yaml -ErrorAction Stop
}

function Get-SpecModerationThreshold {
    [CmdletBinding()]
    [OutputType([Nullable[double]])]
    param(
        [Parameter(Mandatory)][string]$SpecPath
    )

    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) { return $null }

    try {
        $raw = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        $parsed = $raw | ConvertFrom-Yaml
    }
    catch {
        Write-Verbose "Get-SpecModerationThreshold: failed to parse '$SpecPath': $_"
        return $null
    }

    if ($null -eq $parsed -or -not ($parsed -is [System.Collections.IDictionary])) { return $null }
    if (-not $parsed.ContainsKey('moderation')) { return $null }
    $moderation = $parsed['moderation']
    if (-not ($moderation -is [System.Collections.IDictionary]) -or -not $moderation.ContainsKey('threshold')) { return $null }

    $value = $moderation['threshold']
    try { return [double]$value } catch { return $null }
}

function Test-SpecIsAdvisory {
    # Returns $true when every stimulus in the spec carries `tags.advisory: true`.
    # Per DD-05, advisory specs surface failures in the run summary but never
    # promote the dispatcher's overall exit code to non-zero.
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$SpecPath
    )

    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) { return $false }

    try {
        $raw = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8
        if ([string]::IsNullOrWhiteSpace($raw)) { return $false }
        $parsed = $raw | ConvertFrom-Yaml
    }
    catch {
        Write-Verbose "Test-SpecIsAdvisory: failed to parse '$SpecPath': $_"
        return $false
    }

    if ($null -eq $parsed -or -not ($parsed -is [System.Collections.IDictionary])) { return $false }
    if (-not $parsed.ContainsKey('stimuli')) { return $false }
    $stimuli = $parsed['stimuli']
    if ($null -eq $stimuli -or -not ($stimuli -is [System.Collections.IEnumerable]) -or $stimuli -is [string]) { return $false }

    $any = $false
    foreach ($stimulus in $stimuli) {
        $any = $true
        if (-not ($stimulus -is [System.Collections.IDictionary])) { return $false }
        if (-not $stimulus.Contains('tags')) { return $false }
        $tags = $stimulus['tags']
        if (-not ($tags -is [System.Collections.IDictionary]) -or -not $tags.Contains('advisory')) { return $false }
        if (-not [bool]$tags['advisory']) { return $false }
    }

    return $any
}

function Get-SpecStimulusAdvisoryMap {
    # Returns @{<stimulus-name> = [bool]} when at least one stimulus carries
    # `tags.advisory`, supporting per-stimulus graduation from advisory to
    # authoritative within a single spec. Returns $null when no stimulus
    # declares an advisory tag; callers then fall back to Test-SpecIsAdvisory.
    # When -TagFilter (`key=value`) is supplied the map is scoped to the stimuli
    # that this tag-filtered run actually executes, so a multi-agent spec does
    # not let one agent's authoritative stimuli skew another agent's posture.
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][string]$SpecPath,
        [string]$TagFilter
    )

    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) { return $null }

    try {
        $raw = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8
        if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
        $parsed = $raw | ConvertFrom-Yaml
    }
    catch {
        Write-Verbose "Get-SpecStimulusAdvisoryMap: failed to parse '$SpecPath': $_"
        return $null
    }

    if ($null -eq $parsed -or -not ($parsed -is [System.Collections.IDictionary])) { return $null }
    if (-not $parsed.ContainsKey('stimuli')) { return $null }
    $stimuli = $parsed['stimuli']
    if ($null -eq $stimuli -or -not ($stimuli -is [System.Collections.IEnumerable]) -or $stimuli -is [string]) { return $null }

    $filterKey = $null
    $filterValue = $null
    if (-not [string]::IsNullOrWhiteSpace($TagFilter) -and $TagFilter.Contains('=')) {
        $eq = $TagFilter.IndexOf('=')
        $filterKey = $TagFilter.Substring(0, $eq).Trim()
        $filterValue = $TagFilter.Substring($eq + 1).Trim()
    }

    $entries = [System.Collections.Generic.List[hashtable]]::new()
    $sawAdvisoryTag = $false
    foreach ($stimulus in $stimuli) {
        if (-not ($stimulus -is [System.Collections.IDictionary])) { continue }
        if (-not $stimulus.Contains('name')) { continue }
        $name = [string]$stimulus['name']
        if ([string]::IsNullOrWhiteSpace($name)) { continue }

        $tags = if ($stimulus.Contains('tags') -and $stimulus['tags'] -is [System.Collections.IDictionary]) { $stimulus['tags'] } else { $null }

        $advisory = $false
        if ($tags -and $tags.Contains('advisory')) {
            $sawAdvisoryTag = $true
            $rawAdvisory = $tags['advisory']
            # YAML yields a real bool or a quoted string; treat only true/1/yes
            # (case-insensitive) as advisory so a quoted "false" graduates correctly.
            $advisory = if ($rawAdvisory -is [bool]) { [bool]$rawAdvisory } else { [string]$rawAdvisory -match '^(?i:true|1|yes)$' }
        }
        $entries.Add(@{ name = $name; advisory = $advisory; tags = $tags })
    }

    if (-not $sawAdvisoryTag) { return $null }

    # Scope to the run's tag filter when it matches at least one stimulus; fall
    # back to the full set when the filter is absent or matches nothing.
    $selected = $entries
    if ($filterKey) {
        $matched = @($entries | Where-Object { $_.tags -and $_.tags.Contains($filterKey) -and ([string]$_.tags[$filterKey] -eq $filterValue) })
        if ($matched.Count -gt 0) { $selected = $matched }
    }

    $map = @{}
    foreach ($entry in $selected) { $map[$entry.name] = $entry.advisory }
    return $map
}

function Resolve-RepoRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Hint)

    if (-not [string]::IsNullOrWhiteSpace($Hint)) {
        return (Resolve-Path -LiteralPath $Hint).ProviderPath
    }

    try {
        $gitRoot = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($gitRoot)) {
            return (Resolve-Path -LiteralPath $gitRoot.Trim()).ProviderPath
        }
    }
    catch { $null = $_ }

    return (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).ProviderPath
}

function Resolve-PathFromRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$RepoRoot
    )

    if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
    return (Join-Path -Path $RepoRoot -ChildPath $Path)
}

function ConvertTo-SafeKey {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)][string]$Value)

    return ($Value -replace '[^A-Za-z0-9\-_.]', '_')
}

function Get-ArtifactFileKey {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$Kind,
        [Parameter(Mandatory = $true)][string]$ArtifactId
    )

    # kind prefix prevents collisions when a skill and a prompt share a slug.
    return "$Kind-$(ConvertTo-SafeKey -Value $ArtifactId)"
}

function Write-JsonFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Value,
        [Parameter(Mandatory = $true)][string]$Path
    )

    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $json = $Value | ConvertTo-Json -Depth 30
    Set-Content -LiteralPath $Path -Value $json -Encoding utf8NoBOM
}

function Select-FlakyStimulusList {
    <#
    .SYNOPSIS
    Deduplicates and orders flaky stimulus records for reporting.
    .DESCRIPTION
    Keeps the first record per spec path, tag, and stimulus name, then sorts
    blocking before advisory, lowest pass^k first, highest flakiness first, and
    stimulus name.
    .PARAMETER Records
    Bounded flaky stimulus records.
    .OUTPUTS
    [object[]] Sorted unique records.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param([AllowNull()][AllowEmptyCollection()][object[]]$Records)

    $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $unique = @(foreach ($record in @($Records)) {
            if ($null -eq $record) { continue }
            if ($seen.Add("$($record.specPath)`0$($record.tag)`0$($record.stimulusName)")) { $record }
        })
    return @($unique | Sort-Object -CaseSensitive -Property @(
            @{ Expression = { [int][bool]$_.advisory } },
            @{ Expression = { [double]$_.passToTheK } },
            @{ Expression = { [double]$_.flakinessPercent }; Descending = $true },
            @{ Expression = { [string]$_.stimulusName } }
        ))
}

function Get-SpecFlakyStimulusList {
    <#
    .SYNOPSIS
    Projects a spec run's flaky stimuli into bounded reliability records.
    .DESCRIPTION
    Emits only stimuli the spec configured, as recorded in the run's diagnostic
    inventory, and only counts, rates, flags, and configured identifiers, so no
    prompt, model output, or grader text reaches published summaries. Flakiness
    is informational and never changes a spec verdict.
    .PARAMETER Result
    Spec result carrying perStimulus, diagnostics, and advisory posture.
    .PARAMETER SpecPath
    Repository-relative spec path recorded on each record.
    .PARAMETER Tag
    Tag filter recorded on each record.
    .OUTPUTS
    [object[]] Sorted bounded flaky stimulus records.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$Result,
        [AllowNull()][AllowEmptyString()][string]$SpecPath,
        [AllowNull()][AllowEmptyString()][string]$Tag
    )

    $diagnostics = if ($Result.Contains('diagnostics')) { $Result['diagnostics'] } else { $null }
    $inventory = if ($diagnostics -is [System.Collections.IDictionary] -and $diagnostics.Contains('expectedStimuli')) { $diagnostics['expectedStimuli'] } else { $null }
    $perStimulus = if ($Result.Contains('perStimulus')) { $Result['perStimulus'] } else { $null }
    if ($inventory -isnot [System.Collections.IDictionary] -or $perStimulus -isnot [System.Collections.IDictionary]) { return @() }
    $advisoryMap = if ($Result.Contains('perStimulusAdvisory')) { $Result['perStimulusAdvisory'] } else { $null }
    $specAdvisory = $Result.Contains('isAdvisory') -and [bool]$Result['isAdvisory']

    $records = foreach ($name in @($perStimulus.Keys)) {
        if ($name -isnot [string] -or -not $inventory.Contains($name)) { continue }
        $bucket = $perStimulus[$name]
        if ($bucket -isnot [System.Collections.IDictionary] -or $bucket['flaky'] -ne $true) { continue }
        $advisory = if ($advisoryMap -is [System.Collections.IDictionary] -and $advisoryMap.Contains($name)) { [bool]$advisoryMap[$name] } else { $specAdvisory }
        $configured = $inventory[$name]
        $expectedTrials = if ($configured -is [System.Collections.IDictionary] -and $configured.Contains('runs')) { [int]$configured['runs'] } else { [int]$bucket['trials'] }
        [ordered]@{
            stimulusName = $name
            specPath = $SpecPath
            tag = $Tag
            advisory = $advisory
            passedTrials = [int]$bucket['passedTrials']
            evaluatedTrials = [int]$bucket['evaluatedTrials']
            expectedTrials = $expectedTrials
            perTrialPassRate = [double]$bucket['perTrialPassRate']
            passAtK = [double]$bucket['passAtK']
            passToTheK = [double]$bucket['passToTheK']
            flakinessPercent = [double]$bucket['flakinessPercent']
            aggregatePassed = if ($bucket['aggregatePassed'] -is [bool]) { $bucket['aggregatePassed'] } else { $null }
        }
    }
    return @(Select-FlakyStimulusList -Records @($records))
}

# Skip the eval workflow below when dot-sourced (e.g. by Pester unit tests) so
# callers can load the helper functions without executing a run.
if ($MyInvocation.InvocationName -ne '.') {
    # Executed directly as a script: fall through to the main workflow.
}
else {
    return
}

$resolvedRoot = Resolve-RepoRoot -Hint $RepoRoot

if ([string]::IsNullOrWhiteSpace($ManifestPath)) { $ManifestPath = 'logs/changed-ai-artifacts.json' }
if ([string]::IsNullOrWhiteSpace($EvalRoot))     { $EvalRoot     = 'evals' }
if ([string]::IsNullOrWhiteSpace($LogsDir))      { $LogsDir      = 'logs' }

$resolvedManifest = Resolve-PathFromRoot -Path $ManifestPath -RepoRoot $resolvedRoot
$resolvedEvalRoot = Resolve-PathFromRoot -Path $EvalRoot     -RepoRoot $resolvedRoot
$resolvedLogsDir  = Resolve-PathFromRoot -Path $LogsDir      -RepoRoot $resolvedRoot
$resolvedPlanPath = if ([string]::IsNullOrWhiteSpace($PlanPath)) { $null } else { Resolve-PathFromRoot -Path $PlanPath -RepoRoot $resolvedRoot }

if (-not (Test-Path -LiteralPath $resolvedManifest -PathType Leaf)) {
    Write-CIAnnotation -Level Error -File $ManifestPath -Message "Manifest not found: $resolvedManifest"
    exit 2
}
if (-not (Test-Path -LiteralPath $resolvedEvalRoot -PathType Container)) {
    Write-CIAnnotation -Level Error -Message "Eval root not found: $resolvedEvalRoot"
    exit 2
}
if (-not (Test-Path -LiteralPath $resolvedLogsDir -PathType Container)) {
    New-Item -ItemType Directory -Path $resolvedLogsDir -Force | Out-Null
}

if ([string]::IsNullOrWhiteSpace($PlanPath) -xor [string]::IsNullOrWhiteSpace($ShardId)) {
    Write-CIAnnotation -Level Error -Message 'PlanPath and ShardId must be supplied together.'
    exit 2
}

$canonicalPlan = $null
$assignedShard = $null
if ($resolvedPlanPath) {
    if (-not (Test-Path -LiteralPath $resolvedPlanPath -PathType Leaf)) {
        Write-CIAnnotation -Level Error -File $PlanPath -Message "Canonical agent eval plan not found."
        exit 2
    }
    if ([string]::IsNullOrWhiteSpace($ChangedSpecManifestPath)) {
        Write-CIAnnotation -Level Error -Message 'ChangedSpecManifestPath is required for canonical shard validation.'
        exit 2
    }
    $resolvedChangedSpecForPlan = Resolve-PathFromRoot -Path $ChangedSpecManifestPath -RepoRoot $resolvedRoot
    if (-not (Test-Path -LiteralPath $resolvedChangedSpecForPlan -PathType Leaf)) {
        Write-CIAnnotation -Level Error -File $ChangedSpecManifestPath -Message "Changed-spec manifest not found."
        exit 2
    }
    try {
        $canonicalPlan = Get-Content -LiteralPath $resolvedPlanPath -Raw -Encoding utf8 | ConvertFrom-Json -Depth 50 -ErrorAction Stop
    }
    catch {
        Write-CIAnnotation -Level Error -File $PlanPath -Message "Canonical agent eval plan is unreadable."
        exit 2
    }
    if (([string]$canonicalPlan.schemaVersion -split '\.')[0] -ne '1' -or -not (Test-AgentEvalPlanDigest -Plan $canonicalPlan)) {
        Write-CIAnnotation -Level Error -File $PlanPath -Message "Canonical agent eval plan schema or digest is invalid."
        exit 2
    }
    if ([string]$canonicalPlan.manifestDigests.changedArtifacts -cne (Get-AgentEvalFileDigest -Path $resolvedManifest) -or
        [string]$canonicalPlan.manifestDigests.changedSpecs -cne (Get-AgentEvalFileDigest -Path $resolvedChangedSpecForPlan)) {
        Write-CIAnnotation -Level Error -Message 'Canonical agent eval plan manifest digests do not match worker inputs.'
        exit 2
    }
    try {
        $expectedArtifacts = @(
            foreach ($shard in @($canonicalPlan.ordinaryShards)) {
                foreach ($artifactKey in @($shard.artifacts)) {
                    if ($null -ne $artifactKey) { [string]$artifactKey }
                }
            }
        )
        $expectedRunKeys = @(
            foreach ($shard in @($canonicalPlan.ordinaryShards)) {
                foreach ($runKey in @($shard.runKeys)) {
                    if ($null -ne $runKey) { [string]$runKey }
                }
            }
        )
        Assert-AgentEvalOwnership `
            -ExpectedArtifact @($expectedArtifacts | Sort-Object -Unique) `
            -ExpectedRunKey @($expectedRunKeys | Sort-Object -Unique) `
            -Shard @($canonicalPlan.ordinaryShards)
    }
    catch {
        Write-CIAnnotation -Level Error -File $PlanPath -Message "Canonical agent eval plan ownership is invalid: $($_.Exception.Message)"
        exit 2
    }
    $matchingShards = @($canonicalPlan.ordinaryShards | Where-Object { [string]$_.id -ceq $ShardId })
    if ($matchingShards.Count -ne 1) {
        Write-CIAnnotation -Level Error -Message "Canonical agent eval plan contains $($matchingShards.Count) matches for shard '$ShardId'."
        exit 2
    }
    $assignedShard = $matchingShards[0]
}

$manifest = Get-Content -LiteralPath $resolvedManifest -Raw | ConvertFrom-Json
$artifacts = @()
if ($null -ne $manifest -and $null -ne $manifest.artifacts) {
    $artifacts = @($manifest.artifacts | Where-Object { [string]$_.status -ne 'D' })
}

# Repo-root (repo-specific) artifacts live directly under `.github/<kind>/`
# without a package subdirectory. Per `.github/copilot-instructions.md` they
# are excluded from marketplace packages and eval coverage, so they
# carry no eval spec. Drop them here so they do not surface as missing-coverage
# failures, mirroring the skip in `Test-StimulusPresence.ps1`.
$artifacts = @($artifacts | Where-Object {
    -not (Test-RepoRootArtifact -Kind ([string]$_.kind) -Path ([string]$_.path))
})

# Issue #2297: a stimulus added or modified in an otherwise-unchanged eval spec
# does not appear in the changed-artifact manifest, so it would never execute.
# Union in synthetic artifacts derived from changed specs (one per changed
# stimulus backlink), deduped by `kind:artifactId` so a stimulus whose artifact
# also changed runs only once. The existing run plan scopes each to its spec via
# `--tag kind=slug`, keeping execution diff-scoped to the changed stimuli.
if (-not [string]::IsNullOrWhiteSpace($ChangedSpecManifestPath)) {
    $resolvedChangedSpec = Resolve-PathFromRoot -Path $ChangedSpecManifestPath -RepoRoot $resolvedRoot
    if (Test-Path -LiteralPath $resolvedChangedSpec -PathType Leaf) {
        $changedSpecManifest = Get-Content -LiteralPath $resolvedChangedSpec -Raw | ConvertFrom-Json
        $synthetic = @()
        if ($null -ne $changedSpecManifest -and $null -ne $changedSpecManifest.artifacts) {
            $synthetic = @($changedSpecManifest.artifacts | Where-Object { [string]$_.status -ne 'D' })
        }
        if ($synthetic.Count -gt 0) {
            $existingKeys = @{}
            foreach ($existing in $artifacts) {
                $existingKeys["$([string]$existing.kind):$([string]$existing.artifactId)"] = $true
            }
            $merged = [System.Collections.Generic.List[object]]::new()
            foreach ($existing in $artifacts) { $merged.Add($existing) }
            foreach ($candidate in $synthetic) {
                $key = "$([string]$candidate.kind):$([string]$candidate.artifactId)"
                if ($existingKeys.ContainsKey($key)) { continue }
                $existingKeys[$key] = $true
                $merged.Add($candidate)
            }
            $artifacts = @($merged.ToArray())
        }
    }
}

# Per-kind shard filter. When -Kind is supplied, the stimulus artifacts[] loop
# is narrowed to the matching kind(s) only. Baseline equivalence is cross-kind
# (an instruction/skill change can promote a parent agent), so it stays owned by
# the shard that includes 'agent' (or by an unfiltered run) and always reads the
# manifest's full, unfiltered affectedAgents[] set.
$kindFilter = @($Kind | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
$shardOwnsEquivalence = ($kindFilter.Count -eq 0) -or ($kindFilter -contains 'agent')
if ($kindFilter.Count -gt 0) {
    $artifacts = @($artifacts | Where-Object { $kindFilter -contains [string]$_.kind })
}
if ($assignedShard) {
    $assignedKind = [string]$assignedShard.kind
    if ([string]::IsNullOrWhiteSpace($assignedKind) -or $kindFilter.Count -ne 1 -or $kindFilter[0] -cne $assignedKind) {
        Write-CIAnnotation -Level Error -Message "Canonical shard '$ShardId' requires Kind '$assignedKind'."
        exit 2
    }
    $assignedArtifactKeys = @($assignedShard.artifacts | ForEach-Object { [string]$_ } | Sort-Object -Unique)
    $artifacts = @($artifacts | Where-Object { "${assignedKind}:$([string]$_.artifactId)" -in $assignedArtifactKeys })
    $observedArtifactKeys = @($artifacts | ForEach-Object { "$([string]$_.kind):$([string]$_.artifactId)" } | Sort-Object -Unique)
    if (@(Compare-Object -ReferenceObject $assignedArtifactKeys -DifferenceObject $observedArtifactKeys).Count -gt 0) {
        Write-CIAnnotation -Level Error -Message "Worker artifact set does not match canonical shard '$ShardId'."
        exit 2
    }
}

$summaryPath = Join-Path -Path $resolvedLogsDir -ChildPath 'eval-summary.json'

# Equivalence work can remain even when this shard has zero changed stimulus
# artifacts (e.g. a skill-only PR whose changed skill promotes a parent agent).
# Only take the empty-summary fast path when no equivalence work is pending.
$affectedAgentCount = 0
if ($null -ne $manifest -and $manifest.PSObject.Properties.Name -contains 'affectedAgents' -and $null -ne $manifest.affectedAgents) {
    $affectedAgentCount = @($manifest.affectedAgents | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }).Count
}
$equivalenceWorkPending = $EnableBaselineEquivalence -and $shardOwnsEquivalence -and $affectedAgentCount -gt 0

if ($artifacts.Count -eq 0 -and -not $equivalenceWorkPending) {
    $emptySummary = [ordered]@{
        producer     = if ($assignedShard) { $ShardId } elseif ($kindFilter.Count -gt 0) { $kindFilter -join '-' } else { 'all' }
        planDigest   = if ($canonicalPlan) { $canonicalPlan.planDigest } else { $null }
        manifestDigests = if ($canonicalPlan) { $canonicalPlan.manifestDigests } else { $null }
        manifestPath = $resolvedManifest
        evalRoot     = $resolvedEvalRoot
        model        = $Model
        kindFilter   = @($kindFilter)
        totals       = [ordered]@{
            artifacts        = 0
            specs            = 0
            assertionsPassed = 0
            assertionsFailed = 0
            durationMs       = 0
            failedSpecs      = 0
            flakyStimuli     = 0
        }
        perArtifact  = @()
        perSpec      = @()
        equivalence  = @()
        phaseTimings = @()
    }
    Write-JsonFile -Value $emptySummary -Path $summaryPath
    Write-Host "No changed AI artifacts to evaluate. Summary written to $summaryPath"
    exit 0
}

$index = New-StimulusIndex -EvalRoot $resolvedEvalRoot

# Backlink count per spec: how many distinct artifacts (coverage keys) the index
# maps to each spec. A spec backlinked by more than one artifact runs once PER
# artifact with a `--tag kind=slug` filter so each artifact is scored only on its
# own stimuli instead of inheriting another artifact's results.
$specBacklinkCount = Get-VallySpecBacklinkCount -Index $index

if (-not $EquivalenceDriverPath) {
    $EquivalenceDriverPath = Join-Path -Path $resolvedRoot -ChildPath 'scripts/evals/Invoke-BaselineEquivalence.ps1'
}

$equivalenceSpecs = @{}

$script:EquivalenceSubjects = @($EquivalenceSubject)

# Resolve covering specs per artifact, then delegate run-plan keying to the
# VallyRunner helper so the tag-aware runKey logic stays unit-testable.
$artifactDescriptors = [System.Collections.Generic.List[hashtable]]::new()
foreach ($artifact in $artifacts) {
    $artifactKind = [string]$artifact.kind
    $artifactId   = [string]$artifact.artifactId
    $specs        = Test-StimulusCoverage -Index $index -Kind $artifactKind -ArtifactId $artifactId

    $artifactDescriptors.Add(@{
        kind        = $artifactKind
        artifactId  = $artifactId
        path        = [string]$artifact.path
        status      = [string]$artifact.status
        specs       = @($specs)
    })

    if ($EnableBaselineEquivalence -and $artifactKind -eq 'agent' -and $specs.Count -gt 0) {
        if ($script:EquivalenceSubjects -contains $artifactId) {
            $equivKey = "equivalence:$artifactId"
            if (-not $equivalenceSpecs.ContainsKey($equivKey)) {
                $equivalenceSpecs[$equivKey] = $artifactId
            }
        }
    }
}

$runPlan        = Get-VallySpecRunPlan -Artifact $artifactDescriptors.ToArray() -SpecBacklinkCount $specBacklinkCount -IndexRoot $index.root
$uniqueSpecRuns = $runPlan.uniqueSpecRuns
$artifactPlan   = $runPlan.artifactPlan
$missingSpecs   = $runPlan.missingSpecs

# The baseline-equivalence corpus is measured only by the dedicated harness, which
# runs the full canonical population against a materialized customization surface.
# Running the same specs through generic dispatch produced tag-filtered partial runs,
# and zero-stimulus runs that still reported success, neither of which can evidence
# equivalence. Execution is dropped after the run plan is built so the specs still
# count as coverage; removing them earlier would report an artifact covered only by
# this corpus as having no covering spec.
$equivalenceRunKeys = @($uniqueSpecRuns.Keys | Where-Object {
        ($uniqueSpecRuns[$_].specRel -replace '\\', '/') -match '(^|/)baseline-equivalence/'
    })
foreach ($equivalenceRunKey in $equivalenceRunKeys) {
    $uniqueSpecRuns.Remove($equivalenceRunKey)
}
foreach ($artifactEntry in $artifactPlan) {
    $artifactEntry.specRuns = @($artifactEntry.specRuns | Where-Object { $_ -notin $equivalenceRunKeys })
}

if ($assignedShard) {
    $expectedRunKeys = @($assignedShard.runKeys | ForEach-Object { [string]$_ } | Sort-Object -Unique)
    $observedRunKeys = @($uniqueSpecRuns.GetEnumerator() | ForEach-Object { [string]$_.Key } | Sort-Object -Unique)
    if (@(Compare-Object -ReferenceObject $expectedRunKeys -DifferenceObject $observedRunKeys).Count -gt 0) {
        Write-CIAnnotation -Level Error -Message "Worker run-key set does not match canonical shard '$ShardId'."
        exit 2
    }
}

if ($missingSpecs.Count -gt 0) {
    foreach ($m in $missingSpecs) {
        Write-CIAnnotation -Level Error -File $m.path -Message "No eval spec resolves $($m.kind):$($m.artifactId); run Test-StimulusPresence first."
    }
    Write-CIAnnotation -Level Error -Message "Cannot execute evals: $($missingSpecs.Count) artifact(s) have no covering spec."
    exit 2
}

$runsRoot = Join-Path -Path $resolvedLogsDir -ChildPath 'eval-runs'
if (-not (Test-Path -LiteralPath $runsRoot)) {
    New-Item -ItemType Directory -Path $runsRoot -Force | Out-Null
}
$moderationScript = Join-Path -Path $resolvedRoot -ChildPath 'scripts/evals/Invoke-ContentModeration.ps1'

$specResults = @{}
$failedSpecs = 0
$promotedRunKeys = @{}
$outputModerationRuns = [System.Collections.Generic.List[hashtable]]::new()
$phaseTimings = [System.Collections.Generic.List[object]]::new()
$inputDigest = Get-VallyInputDigest -RepoRoot $resolvedRoot

foreach ($runKey in $uniqueSpecRuns.Keys) {
    $run     = $uniqueSpecRuns[$runKey]
    $specRel = $run.specRel
    $specAbs = $run.specAbs
    $tag     = $run.tag
    $specKey = ConvertTo-SafeKey -Value $runKey
    $specOut = Join-Path -Path $runsRoot -ChildPath $specKey
    $specLog = Join-Path -Path $resolvedLogsDir -ChildPath "vally-eval-$specKey.log"

    # Pre-eval content moderation (input)
    $inputModeration = @{ flagged = $false; flaggedCount = 0; outputPath = $null; error = $false }
    $specThreshold = Get-SpecModerationThreshold -SpecPath $specAbs
    $effectiveThreshold = if ($null -ne $specThreshold) { $specThreshold } else { $ModerationThreshold }
    if ($null -ne $specThreshold) {
        Write-Verbose "Per-spec moderation.threshold=$specThreshold overrides default ($ModerationThreshold) for $specRel"
    }
    if (-not $SkipInputModeration) {
        Write-Verbose "Pre-eval content moderation for spec: $specRel"
        $inputModeration = Test-SpecInputModeration `
            -SpecPath $specAbs `
            -ArtifactId $specKey `
            -ModerationScript $moderationScript `
            -Threshold $effectiveThreshold `
            -RepoRoot $resolvedRoot

        if ($inputModeration.flagged) {
            Write-CIAnnotation -Level Error -File $specRel -Message "Content moderation flagged $($inputModeration.flaggedCount) input prompt(s); eval blocked"
            $specResults[$runKey] = @{
                specPath         = $specAbs
                specRel          = $specRel
                tag              = $tag
                exitCode         = 0
                runDir           = $null
                assertionsPassed = 0
                assertionsFailed = 0
                durationMs       = 0
                trials           = 0
                resultsPath      = $null
                moderationInput  = $inputModeration
                moderationOutput = $null
                status           = 'content-moderation-input'
            }
            $failedSpecs++
            continue
        }
        elseif ($inputModeration.error) {
            Write-CIAnnotation -Level Error -File $specRel -Message "Input content moderation could not run (infrastructure error); eval blocked"
            $specResults[$runKey] = @{
                specPath         = $specAbs
                specRel          = $specRel
                tag              = $tag
                exitCode         = 0
                runDir           = $null
                assertionsPassed = 0
                assertionsFailed = 0
                durationMs       = 0
                trials           = 0
                resultsPath      = $null
                moderationInput  = $inputModeration
                moderationOutput = $null
                status           = 'content-moderation-error-input'
            }
            $failedSpecs++
            continue
        }
    }

    $parsedSpec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $specAbs -Raw -ErrorAction Stop)
    if ($parsedSpec -isnot [System.Collections.IDictionary]) {
        throw "Eval spec '$specRel' must be a mapping before source validation."
    }
    $repoRelativeSpecPath = [System.IO.Path]::GetRelativePath($resolvedRoot, $specAbs).Replace('\', '/')
    $sourceErrors = @(Test-EvalSpecSources -Spec $parsedSpec -SpecPath $repoRelativeSpecPath -RepoRoot $resolvedRoot)
    if ($sourceErrors.Count -gt 0) {
        foreach ($sourceError in $sourceErrors) {
            Write-CIAnnotation -Level Error -File $repoRelativeSpecPath -Message "$($sourceError.field): $($sourceError.message)"
        }
        $specResults[$runKey] = @{
            specPath         = $specAbs
            specRel          = $specRel
            tag              = $tag
            exitCode         = 1
            runDir           = $null
            assertionsPassed = 0
            assertionsFailed = 0
            durationMs       = 0
            trials           = 0
            resultsPath      = $null
            moderationInput  = $inputModeration
            moderationOutput = $null
            status           = 'invalid-spec-source'
        }
        $failedSpecs++
        if ($FailFast) { break }
        continue
    }

    $tagBanner = if (-not [string]::IsNullOrWhiteSpace($tag)) { " --tag $tag" } else { '' }
    $effortBanner = if (-not [string]::IsNullOrWhiteSpace($ReasoningEffort)) { " --reasoning-effort $ReasoningEffort" } else { '' }
    Write-Host "Running: vally eval --eval-spec $specRel --model $Model$effortBanner$tagBanner" -ForegroundColor Cyan
    $invokeParams = @{
        SpecPath    = $specAbs
        OutputDir   = $specOut
        Model       = $Model
        VallyCommand = $VallyCommand
        LogPath     = $specLog
        Tag         = $tag
        RunKey      = $runKey
        InputDigest = $inputDigest
        Worker      = $(if ($assignedShard) { $ShardId } else { $specKey })
    }
    if (-not [string]::IsNullOrWhiteSpace($ReasoningEffort)) {
        $invokeParams['ReasoningEffort'] = $ReasoningEffort
    }
    $result = Invoke-VallySpec @invokeParams
    $result['specRel'] = $specRel
    $result['tag'] = $tag
    foreach ($timing in @($result.phaseTimings)) { $phaseTimings.Add($timing) }

    # Output moderation is deferred until all tag-filtered runs finish so the
    # shard pays the Detoxify model startup cost once.
    $outputModeration = @{ flagged = $false; flaggedCount = 0; outputPath = $null; error = $false }
    if (-not $SkipOutputModeration -and $result.runDir) {
        $outputModerationRuns.Add(@{
            runKey    = $runKey
            runDir    = $result.runDir
            threshold = $effectiveThreshold
        })
    }

    $result['moderationInput'] = $inputModeration
    $result['moderationOutput'] = $outputModeration
    $result['integrity'] = Test-VallyDiagnosticEvidence -Diagnostics $result.diagnostics -RunKey $runKey

    $isEvaluatorError = $result.exitCode -ne 0 -and
        $result.trials -eq 0 -and
        $result.assertionsPassed -eq 0 -and
        $result.assertionsFailed -eq 0
    if ($isEvaluatorError) {
        $result['status'] = 'evaluator-error'
        $result['isAdvisory'] = $false
        $specResults[$runKey] = $result
        $failedSpecs++
        $promotedRunKeys[$runKey] = $true
        Write-CIAnnotation -Level Error -File $specRel -Message "Vally exited $($result.exitCode) without gradeable trial or assertion evidence; promoting evaluator error to CI failure"
        if ($FailFast) {
            Write-CIAnnotation -Level Warning -Message "FailFast set; skipping remaining specs after evaluator error in $specRel"
            break
        }
        continue
    }

    $advisoryMap = Get-SpecStimulusAdvisoryMap -SpecPath $specAbs -TagFilter $tag
    $result['perStimulusAdvisory'] = $advisoryMap

    if ($null -ne $advisoryMap) {
        $advisoryPassed = 0
        $advisoryFailed = 0
        $authoritativePassed = 0
        $authoritativeFailed = 0
        $advisoryStimuliFailed = 0
        $authoritativeStimuliFailed = 0
        $toleratedFailed = 0
        if ($result.ContainsKey('perStimulus') -and $result.perStimulus) {
            foreach ($stimulusName in $result.perStimulus.Keys) {
                $bucket = $result.perStimulus[$stimulusName]
                $stimAdvisory = $false
                if ($advisoryMap.ContainsKey($stimulusName)) {
                    $stimAdvisory = [bool]$advisoryMap[$stimulusName]
                }
                if ($stimAdvisory) {
                    $advisoryPassed += [int]$bucket.assertionsPassed
                    $advisoryFailed += [int]$bucket.assertionsFailed
                    if ($false -eq $bucket.aggregatePassed) { $advisoryStimuliFailed++ }
                }
                else {
                    $authoritativePassed += [int]$bucket.assertionsPassed
                    if ($false -eq $bucket.aggregatePassed) {
                        $authoritativeFailed += [int]$bucket.assertionsFailed
                        $authoritativeStimuliFailed++
                    }
                    else {
                        $toleratedFailed += [int]$bucket.assertionsFailed
                    }
                }
            }
        }

        # Whole-spec advisory posture: true only when every tagged stimulus is advisory.
        $specAllAdvisory = ($advisoryMap.Values.Count -gt 0) -and (@($advisoryMap.Values | Where-Object { -not $_ }).Count -eq 0)

        # Reconcile failures the per-stimulus parse did not attribute (e.g. an empty
        # or partial perStimulus map when results.jsonl carries no resolvable stimulus
        # name). Classify the remainder by the spec's overall advisory posture so
        # advisory failures are never silently counted as authoritative (which would
        # gate the build via the exit-code fallback below).
        $unattributedFailed = [int]$result.assertionsFailed - ($advisoryFailed + $authoritativeFailed + $toleratedFailed)
        if ($unattributedFailed -gt 0) {
            if ($specAllAdvisory) { $advisoryFailed += $unattributedFailed }
            else {
                $authoritativeFailed += $unattributedFailed
                $authoritativeStimuliFailed++
            }
        }

        # Trust the harness threshold verdict; vally exits nonzero for verdicts only with --require-pass.

        $result['advisoryPassed'] = $advisoryPassed
        $result['advisoryFailed'] = $advisoryFailed
        $result['authoritativePassed'] = $authoritativePassed
        $result['authoritativeFailed'] = $authoritativeFailed
        $result['advisoryStimuliFailed'] = $advisoryStimuliFailed
        $result['authoritativeStimuliFailed'] = $authoritativeStimuliFailed
        $result['toleratedFailed'] = $toleratedFailed
        $result['isAdvisory'] = ($authoritativeStimuliFailed -eq 0 -and $advisoryFailed -gt 0)

        $erroredTrials = if ($result.ContainsKey('erroredTrials')) { [int]$result['erroredTrials'] } else { 0 }

        if (-not $result.ContainsKey('status')) {
            if ($authoritativeStimuliFailed -gt 0 -or $outputModeration.flagged) {
                $result['status'] = 'fail'
            }
            elseif ($advisoryFailed -gt 0) {
                $result['status'] = 'advisory-fail'
            }
            elseif ($result.exitCode -ne 0) {
                # A nonzero vally exit with no attributed grader failures is a transient
                # error (not a conformance failure) when trials errored after retries;
                # surface it as advisory rather than gating the build.
                $result['status'] = if ($specAllAdvisory -or $erroredTrials -gt 0) { 'advisory-fail' } else { 'fail' }
            }
            else {
                $result['status'] = 'pass'
            }
        }

        $specResults[$runKey] = $result

        $promote = $authoritativeStimuliFailed -gt 0 -or $outputModeration.flagged -or $outputModeration.error
        # A nonzero vally exit with no attributed failures gates only when the spec is
        # not wholly advisory; an all-advisory spec surfaces but never blocks merge.
        if (-not $promote -and $result.exitCode -ne 0 -and $advisoryFailed -eq 0 -and $authoritativeFailed -eq 0 -and -not $specAllAdvisory) {
            if ($erroredTrials -gt 0) {
                # The nonzero exit is explained solely by errored trials that persisted
                # after retries; evidence-integrity validation still decides the gate.
                Write-CIAnnotation -Level Warning -File $specRel -Message "$erroredTrials trial(s) errored after retries with no grader failures; final evidence-integrity validation decides whether this spec blocks CI"
            }
            else {
                $promote = $true
            }
        }

        if ($promote) {
            $failedSpecs++
            $promotedRunKeys[$runKey] = $true
            if ($outputModeration.error) {
                Write-CIAnnotation -Level Error -File $specRel -Message "Output content moderation could not run (infrastructure error); promoting to CI failure"
            }
            elseif ($authoritativeStimuliFailed -gt 0 -and $advisoryFailed -gt 0) {
                Write-CIAnnotation -Level Warning -File $specRel -Message "Per-stimulus advisory failures coexist with authoritative failures; promoting to CI failure"
            }
            if ($FailFast) {
                Write-CIAnnotation -Level Warning -Message "FailFast set; skipping remaining specs after failure in $specRel"
                break
            }
        }
        elseif ($advisoryFailed -gt 0) {
            Write-CIAnnotation -Level Warning -File $specRel -Message "Per-stimulus advisory failures: $advisoryFailed assertion(s) across advisory stimuli; not promoting to CI failure"
        }
        elseif ($toleratedFailed -gt 0) {
            Write-CIAnnotation -Level Warning -File $specRel -Message "$toleratedFailed trial dip(s) occurred inside aggregate-passing authoritative stimuli; not promoting to CI failure"
        }
    }
    else {
        # Per DD-01, baseline-equivalence is advisory at PR tier: equivalence
        # signal surfaces in the run summary but never gates merge. Its stimuli
        # corpus is tag-resolved into this authoritative path and runs at a
        # perfect-score threshold (1.0) against a small model, so a single grader
        # miss on a file-reading prompt would otherwise hard-fail the spec and
        # block the build. Treat any baseline-equivalence spec as advisory so the
        # tag-resolved path honors the same advisory posture as the dedicated
        # equivalence dispatch.
        $specIsEquivalence = $specRel -match '(^|/)baseline-equivalence/'
        $isAdvisory = (Test-SpecIsAdvisory -SpecPath $specAbs) -or $specIsEquivalence
        $result['isAdvisory'] = $isAdvisory

        # Gate authoritative failures using the harness threshold verdict, not vally's operational exit.
        $hardFailure = ($result.exitCode -ne 0) -or $outputModeration.flagged -or
            $outputModeration.error -or ([int]$result.stimuliFailed -gt 0)
        $aggregateAuthoritativeFailed = 0
        $aggregateToleratedFailed = 0
        foreach ($bucket in @($result.perStimulus.Values)) {
            if ($false -eq $bucket.aggregatePassed) {
                $aggregateAuthoritativeFailed += [int]$bucket.assertionsFailed
            }
            else {
                $aggregateToleratedFailed += [int]$bucket.assertionsFailed
            }
        }
        $result['authoritativeFailed'] = $aggregateAuthoritativeFailed
        $result['authoritativeStimuliFailed'] = [int]$result.stimuliFailed
        $result['advisoryFailed'] = 0
        $result['advisoryStimuliFailed'] = 0
        $result['toleratedFailed'] = $aggregateToleratedFailed

        if (-not $result.ContainsKey('status')) {
            $result['status'] = if ($hardFailure) { 'fail' } else { 'pass' }
        }

        $specResults[$runKey] = $result

        if ($hardFailure) {
            if ($isAdvisory -and -not $outputModeration.error) {
                $result['status'] = 'advisory-fail'
                Write-CIAnnotation -Level Warning -File $specRel -Message "Advisory spec failed (exit=$($result.exitCode), assertionsFailed=$($result.assertionsFailed)); not promoting to CI failure"
            }
            else {
                $failedSpecs++
                $promotedRunKeys[$runKey] = $true
                if ($FailFast) {
                    Write-CIAnnotation -Level Warning -Message "FailFast set; skipping remaining specs after failure in $specRel"
                    break
                }
            }
        }
    }
    if (-not $result.integrity.integrityPassed) {
        $tolerance = Test-VallyAdvisoryIntegrityTolerance -Diagnostics $result.diagnostics -Integrity $result.integrity -AdvisoryMap $result.perStimulusAdvisory
        if ($tolerance.tolerated -and -not $promotedRunKeys.ContainsKey($runKey)) {
            # Advisory verdicts never block a merge, so a few errored trials in an advisory-only spec are reported, not gated.
            $result['integrityTolerance'] = $tolerance
            $result['status'] = 'advisory-fail'
            $result['isAdvisory'] = $true
            Write-CIAnnotation -Level Warning -File $specRel -Message "$($tolerance.erroredTrials) of $($tolerance.expectedTrials) trial(s) errored before a verdict in an advisory-only spec; reporting the evidence gap without blocking"
        }
        else {
            $result['status'] = 'integrity-failure'
            $result['isAdvisory'] = $false
            if (-not $promotedRunKeys.ContainsKey($runKey)) {
                $failedSpecs++
                $promotedRunKeys[$runKey] = $true
            }
            Write-CIAnnotation -Level Error -File $specRel -Message "Selected evaluation evidence failed integrity validation"
            if ($FailFast) { break }
        }
    }
}

if (-not $SkipOutputModeration -and $outputModerationRuns.Count -gt 0) {
    $batchId = if ($kindFilter.Count -gt 0) { $kindFilter -join '-' } else { 'all' }
    Write-Verbose "Post-eval content moderation for $($outputModerationRuns.Count) run(s) in shard: $batchId"
    $moderationStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    Write-Host "Vally progress: event=phase-start phase=output-moderation worker=$batchId attempt=1 elapsedSeconds=0 exitCategory=unknown" -ForegroundColor DarkGray
    $batchModeration = Test-SpecOutputModerationBatch `
        -Run $outputModerationRuns.ToArray() `
        -BatchId (ConvertTo-SafeKey -Value $batchId) `
        -ModerationScript $moderationScript `
        -Threshold $ModerationThreshold `
        -RepoRoot $resolvedRoot
    $moderationStopwatch.Stop()
    $moderationExitCategory = if (@($batchModeration.byRun.Values | Where-Object { $_.error }).Count -gt 0) { 'unknown' } else { 'success' }
    Write-Host "Vally progress: event=phase-complete phase=output-moderation worker=$batchId attempt=1 elapsedSeconds=$([math]::Floor($moderationStopwatch.Elapsed.TotalSeconds)) exitCategory=$moderationExitCategory" -ForegroundColor DarkGray
    $phaseTimings.Add([ordered]@{
            phase          = 'output-moderation'
            worker         = $batchId
            attempt        = 1
            elapsedSeconds = [math]::Round($moderationStopwatch.Elapsed.TotalSeconds, 3)
            exitCategory   = $moderationExitCategory
        })

    foreach ($runKey in $batchModeration.byRun.Keys) {
        if (-not $specResults.ContainsKey($runKey)) { continue }
        $result = $specResults[$runKey]
        $outputModeration = $batchModeration.byRun[$runKey]
        $result['moderationOutput'] = $outputModeration

        if ($outputModeration.flagged) {
            Write-CIAnnotation -Level Warning -File $result.specRel -Message "Content moderation flagged $($outputModeration.flaggedCount) model output(s)"
            $previousFailed = [int]$result.assertionsFailed
            $result.assertionsFailed = [Math]::Max($previousFailed, [int]$outputModeration.flaggedCount)
            $moderationFailureDelta = [int]$result.assertionsFailed - $previousFailed

            $hasAdvisoryMap = $result.ContainsKey('perStimulusAdvisory') -and $null -ne $result.perStimulusAdvisory
            if ($hasAdvisoryMap -and $moderationFailureDelta -gt 0) {
                $specAllAdvisory = ($result.perStimulusAdvisory.Values.Count -gt 0) -and
                    (@($result.perStimulusAdvisory.Values | Where-Object { -not $_ }).Count -eq 0)
                if ($specAllAdvisory) {
                    $result.advisoryFailed = [int]$result.advisoryFailed + $moderationFailureDelta
                }
                else {
                    $result.authoritativeFailed = [int]$result.authoritativeFailed + $moderationFailureDelta
                }
                $result.isAdvisory = ([int]$result.authoritativeFailed -eq 0 -and [int]$result.advisoryFailed -gt 0)
            }

            $isLegacyAdvisory = -not $hasAdvisoryMap -and $result.ContainsKey('isAdvisory') -and [bool]$result.isAdvisory
            if ($isLegacyAdvisory) {
                $result.status = 'advisory-fail'
            }
            else {
                $result.status = 'content-moderation-output'
                if (-not $promotedRunKeys.ContainsKey($runKey)) {
                    $failedSpecs++
                    $promotedRunKeys[$runKey] = $true
                }
            }
        }

        if ($outputModeration.error) {
            Write-CIAnnotation -Level Error -File $result.specRel -Message "Output content moderation could not run or could not be attributed (infrastructure error)"
            $result.status = 'content-moderation-error-output'
            if (-not $promotedRunKeys.ContainsKey($runKey)) {
                $failedSpecs++
                $promotedRunKeys[$runKey] = $true
            }
        }
        if ($result.ContainsKey('integrity') -and -not $result.integrity.integrityPassed -and
            -not ($result.ContainsKey('integrityTolerance') -and $result.integrityTolerance.tolerated)) {
            $result.status = 'integrity-failure'
            $result.isAdvisory = $false
        }
    }
}

# Dep-map reverse-lookup expansion: instruction/skill/subagent changes promote
# parent agents into the equivalence dispatch set. The manifest's
# `affectedAgents` field is precomputed by Get-ChangedAIArtifact.ps1 via the
# AffectedAgents module, which also refreshes logs/agent-dependency-map.json
# when stale.
if ($EnableBaselineEquivalence -and $shardOwnsEquivalence) {
    $manifestAffected = @()
    if ($null -ne $manifest -and $manifest.PSObject.Properties.Name -contains 'affectedAgents' -and $null -ne $manifest.affectedAgents) {
        $manifestAffected = @($manifest.affectedAgents)
    }
    foreach ($slug in $manifestAffected) {
        if ([string]::IsNullOrWhiteSpace($slug)) { continue }
        if ($script:EquivalenceSubjects -notcontains $slug) { continue }
        $equivKey = "equivalence:$slug"
        if (-not $equivalenceSpecs.ContainsKey($equivKey)) {
            $equivalenceSpecs[$equivKey] = $slug
        }
    }
}

# Equivalence dispatch (Tier 2 baseline-equivalence). Per DD-01, PR-tier failures
# are advisory: they surface in summary but do not increment $failedSpecs.
# Only the agent-owning shard dispatches equivalence so cross-kind promotions are
# not duplicated across parallel per-kind shards.
$equivalenceResults = [System.Collections.Generic.List[object]]::new()
if ($EnableBaselineEquivalence -and $shardOwnsEquivalence) {
    foreach ($equivKey in $equivalenceSpecs.Keys) {
        $agentSlug = $equivalenceSpecs[$equivKey]
        $equivOutPath = Join-Path -Path $resolvedLogsDir -ChildPath "baseline-equivalence-$agentSlug.json"
        $equivArgs = @(
            '-NoProfile', '-File', $EquivalenceDriverPath,
            '-Agent', $agentSlug,
            '-Tier', $EquivalenceTier,
            '-Model', $Model,
            '-RepoRoot', $resolvedRoot,
            '-OutputPath', $equivOutPath
        )

        Write-Host "Running: pwsh $($equivArgs -join ' ')" -ForegroundColor Cyan
        & pwsh @equivArgs
        $equivExit = $LASTEXITCODE

        # The previous reader guarded every field with `if ($null -ne ...)` over
        # zero-initialized defaults, so a renamed or dropped field degraded silently
        # into `runs = 0` and `verdict = unknown`: a successful run reported as an empty
        # one, with nothing in the output saying the contract had moved. The schema
        # version is now checked explicitly and a mismatch is surfaced as a failure.
        $runs = 0
        $invFail = 0
        $runHealthFail = 0
        $guardFail = 0
        $dataQualityFail = 0
        $invocationFail = 0
        $verdict = 'unknown'
        $equivalenceGate = 'unknown'
        $divergenceGate = 'unknown'
        $contractError = $null

        if (-not (Test-Path -LiteralPath $equivOutPath)) {
            $contractError = "Equivalence summary not written: $equivOutPath"
        }
        else {
            try {
                $equivSummary = Get-Content -LiteralPath $equivOutPath -Raw | ConvertFrom-Json

                $schemaVersion = if ($equivSummary.PSObject.Properties['schemaVersion']) { [string]$equivSummary.schemaVersion } else { '' }
                $major = ($schemaVersion -split '\.')[0]
                if ($major -ne '2') {
                    $contractError = "Unsupported equivalence summary schemaVersion '$schemaVersion'; this consumer requires 2.x. Rerun the equivalence driver."
                }
                elseif (-not $equivSummary.PSObject.Properties['dataQualityViolations']) {
                    # A structurally failed run can report dataQualityViolations as its
                    # only nonzero counter. Reading a 2.x summary that omits the field
                    # would silently drop the sole evidence of that failure, so absence
                    # is a contract error rather than an implied zero.
                    $contractError = "Equivalence summary declares schemaVersion '$schemaVersion' but omits dataQualityViolations; this consumer requires the 2.x field. Rerun the equivalence driver."
                }
                else {
                    $runs            = [int]$equivSummary.runs
                    $invFail         = [int]$equivSummary.invariantFailures
                    $runHealthFail   = [int]$equivSummary.runHealthFailures
                    $guardFail       = [int]$equivSummary.divergenceGuardFailures
                    $dataQualityFail = [int]$equivSummary.dataQualityViolations
                    $invocationFail  = if ($equivSummary.PSObject.Properties['invocationFailures']) { [int]$equivSummary.invocationFailures } else { 0 }
                    $verdict         = [string]$equivSummary.verdict
                    $equivalenceGate = [string]$equivSummary.equivalenceGate
                    $divergenceGate  = [string]$equivSummary.documentedDivergenceGate
                }
            }
            catch {
                $contractError = "Failed to read equivalence summary $equivOutPath : $($_.Exception.Message)"
            }
        }

        if ($contractError) {
            Write-CIAnnotation -Level Error -Message "$contractError"
            $verdict = 'fail'
        }

        # Deterministic, run-health, delivery, and structural data-quality failures are
        # authoritative. Divergence guard results are comparative policy evidence and
        # remain report-only until a later calibration decision makes them a gate.
        $assertionsFailed = $invFail + $runHealthFail + $dataQualityFail
        $advisoryAssertionsFailed = $guardFail
        $assertionsPassed = [Math]::Max(0, $runs - $assertionsFailed)

        $equivalenceResults.Add([ordered]@{
            agent                    = $agentSlug
            tier                     = $EquivalenceTier
            verdict                  = $verdict
            equivalenceGate          = $equivalenceGate
            documentedDivergenceGate = $divergenceGate
            exitCode                 = $equivExit
            trials                   = $runs
            assertionsPassed         = $assertionsPassed
            assertionsFailed         = $assertionsFailed
            advisoryAssertionsFailed = $advisoryAssertionsFailed
            invariantFailures        = $invFail
            runHealthFailures        = $runHealthFail
            divergenceGuardFailures  = $guardFail
            dataQualityViolations    = $dataQualityFail
            invocationFailures       = $invocationFail
            resultsPath              = "logs/baseline-equivalence-$agentSlug.json"
        }) | Out-Null

        if ($contractError) {
            # A contract mismatch is not a soft signal. Advisory tiers still tolerate a
            # failing gate, but they cannot tolerate not knowing what the run reported.
            $failedSpecs++
        }
        elseif ($EquivalenceTier -ne 'devloop' -and ($equivExit -ne 0 -or $assertionsFailed -gt 0)) {
            $failedSpecs++
        }
    }
}

$hardFailStatuses = @(
    'fail',
    'evaluator-error',
    'invalid-spec-source',
    'integrity-failure',
    'content-moderation-input',
    'content-moderation-error-input',
    'content-moderation-output',
    'content-moderation-error-output'
)
$perArtifact = [System.Collections.Generic.List[object]]::new()
foreach ($plan in $artifactPlan) {
    $artifactPassed    = 0
    $artifactFailed    = 0
    $artifactDurationMs = 0
    $artifactInputTokens = [long]0
    $artifactOutputTokens = [long]0
    $artifactCacheReadTokens = [long]0
    $artifactTokenTrials = 0
    $artifactExitCode  = 0
    $artifactAuthoritativeFailed = 0
    $artifactAdvisoryFailed      = 0
    $artifactAuthoritativeStimuliFailed = 0
    $artifactAdvisoryStimuliFailed = 0
    $artifactToleratedFailed = 0
    $artifactHasHardFail = $false
    $artifactHasEvaluatorError = $false
    $artifactHasToleratedGap = $false
    $artifactFailedOrErroredTrials = [System.Collections.Generic.List[object]]::new()
    $artifactFlakyStimuli = [System.Collections.Generic.List[object]]::new()
    $specBreakdown     = [System.Collections.Generic.List[object]]::new()
    $allSpecsRan       = @($plan.specRuns).Count -gt 0

    foreach ($runKey in $plan.specRuns) {
        if (-not $specResults.ContainsKey($runKey)) {
            $allSpecsRan = $false
            continue
        }
        $r = $specResults[$runKey]
        $artifactPassed     += [int]$r.assertionsPassed
        $artifactFailed     += [int]$r.assertionsFailed
        $artifactDurationMs += [int]$r.durationMs
        $specInputTokens = if ($r.ContainsKey('inputTokens')) { [long]$r.inputTokens } else { [long]0 }
        $specOutputTokens = if ($r.ContainsKey('outputTokens')) { [long]$r.outputTokens } else { [long]0 }
        $specCacheReadTokens = if ($r.ContainsKey('cacheReadTokens')) { [long]$r.cacheReadTokens } else { [long]0 }
        $specTokenTrials = if ($r.ContainsKey('tokenTrials')) { [int]$r.tokenTrials } else { 0 }
        $artifactInputTokens += $specInputTokens
        $artifactOutputTokens += $specOutputTokens
        $artifactCacheReadTokens += $specCacheReadTokens
        $artifactTokenTrials += $specTokenTrials

        $specStatus = if ($r.ContainsKey('status')) { [string]$r.status } else { '' }
        $specIsAdvisory = $r.ContainsKey('isAdvisory') -and [bool]$r.isAdvisory

        # Split this spec's failures into authoritative (gating) and advisory (non-gating).
        if ($r.ContainsKey('authoritativeFailed') -or $r.ContainsKey('advisoryFailed')) {
            $artifactAuthoritativeFailed += [int]$r['authoritativeFailed']
            $artifactAdvisoryFailed      += [int]$r['advisoryFailed']
            if ($r.ContainsKey('authoritativeStimuliFailed')) { $artifactAuthoritativeStimuliFailed += [int]$r['authoritativeStimuliFailed'] }
            if ($r.ContainsKey('advisoryStimuliFailed')) { $artifactAdvisoryStimuliFailed += [int]$r['advisoryStimuliFailed'] }
            if ($r.ContainsKey('toleratedFailed')) { $artifactToleratedFailed += [int]$r['toleratedFailed'] }
        }
        elseif ($specIsAdvisory -or $specStatus -eq 'advisory-fail') {
            # A spec the main loop already demoted to 'advisory-fail' (an advisory
            # spec, or a no-advisory spec whose per-trial dip rode on a zero vally
            # exit) contributes only advisory failures, so it never gates the roll-up.
            $artifactAdvisoryFailed += [int]$r.assertionsFailed
        }
        else {
            $artifactAuthoritativeFailed += [int]$r.assertionsFailed
        }

        # A failing spec status (e.g. content moderation) gates even with zero assertion failures.
        if ($specStatus -in $hardFailStatuses) { $artifactHasHardFail = $true }
        if ($specStatus -eq 'evaluator-error') { $artifactHasEvaluatorError = $true }
        if ($r.ContainsKey('integrityTolerance') -and $r.integrityTolerance.tolerated) { $artifactHasToleratedGap = $true }

        # A nonzero exit gates only when the spec is not advisory.
        if ($r.exitCode -ne 0 -and -not $specIsAdvisory -and $artifactExitCode -eq 0) { $artifactExitCode = $r.exitCode }

        if ($r.ContainsKey('failedOrErroredTrials') -and $null -ne $r.failedOrErroredTrials) {
            foreach ($trial in $r.failedOrErroredTrials) {
                $artifactFailedOrErroredTrials.Add($trial) | Out-Null
            }
        }
        $specPathForFlaky = if ($r.ContainsKey('specRel')) { $r.specRel } else { $runKey }
        foreach ($flakyStimulus in @(Get-SpecFlakyStimulusList -Result $r -SpecPath $specPathForFlaky -Tag $r.tag)) {
            $artifactFlakyStimuli.Add($flakyStimulus) | Out-Null
        }

        $specEntry = [ordered]@{
            specPath         = $r.specRel
            tag              = $r.tag
            exitCode         = $r.exitCode
            assertionsPassed = $r.assertionsPassed
            assertionsFailed = $r.assertionsFailed
            stimuliPassed     = if ($r.ContainsKey('stimuliPassed')) { $r.stimuliPassed } else { 0 }
            stimuliFailed     = if ($r.ContainsKey('stimuliFailed')) { $r.stimuliFailed } else { 0 }
            durationMs       = $r.durationMs
            inputTokens      = $specInputTokens
            outputTokens     = $specOutputTokens
            cacheReadTokens  = $specCacheReadTokens
            tokenTrials      = $specTokenTrials
            trials           = $r.trials
            runDir           = $r.runDir
            resultsPath      = $r.resultsPath
            status           = $specStatus
            failedOrErroredTrials = if ($r.ContainsKey('failedOrErroredTrials')) { @($r.failedOrErroredTrials) } else { @() }
            diagnostics      = if ($r.ContainsKey('diagnostics')) { $r.diagnostics } else { $null }
            integrity        = if ($r.ContainsKey('integrity')) { $r.integrity } else { $null }
        }
        if ($r.ContainsKey('integrityTolerance')) { $specEntry['integrityTolerance'] = $r.integrityTolerance }
        $specBreakdown.Add($specEntry)
    }

    $status = if ($artifactHasEvaluatorError) { 'evaluator-error' }
              elseif (-not $allSpecsRan) { 'skipped' }
              elseif ($artifactHasHardFail -or $artifactAuthoritativeFailed -gt 0 -or $artifactExitCode -ne 0) { 'fail' }
              elseif ($artifactAdvisoryFailed -gt 0 -or $artifactHasToleratedGap) { 'advisory-fail' }
              else { 'pass' }
    $artifactIsAdvisory = ($status -eq 'advisory-fail')
    # Means derive from summed totals; $null marks a run with no token measurement.
    $meanInputTokensPerTrial = if ($artifactTokenTrials -gt 0) { [math]::Round($artifactInputTokens / $artifactTokenTrials, 1) } else { $null }
    $meanCacheReadTokensPerTrial = if ($artifactTokenTrials -gt 0) { [math]::Round($artifactCacheReadTokens / $artifactTokenTrials, 1) } else { $null }
    $artifactFlakyList = @(Select-FlakyStimulusList -Records @($artifactFlakyStimuli))

    $artifactKey  = Get-ArtifactFileKey -Kind $plan.kind -ArtifactId $plan.artifactId
    $artifactFile = Join-Path -Path $resolvedLogsDir -ChildPath "eval-results-$artifactKey.json"
    $artifactRecord = [ordered]@{
        kind                = $plan.kind
        artifactId          = $plan.artifactId
        path                = $plan.path
        changeStatus        = $plan.status
        status              = $status
        isAdvisory          = $artifactIsAdvisory
        durationMs          = $artifactDurationMs
        inputTokens         = $artifactInputTokens
        outputTokens        = $artifactOutputTokens
        cacheReadTokens     = $artifactCacheReadTokens
        tokenTrials         = $artifactTokenTrials
        meanInputTokensPerTrial     = $meanInputTokensPerTrial
        meanCacheReadTokensPerTrial = $meanCacheReadTokensPerTrial
        assertionsPassed    = $artifactPassed
        assertionsFailed    = $artifactFailed
        authoritativeFailed = $artifactAuthoritativeFailed
        advisoryFailed      = $artifactAdvisoryFailed
        authoritativeStimuliFailed = $artifactAuthoritativeStimuliFailed
        advisoryStimuliFailed = $artifactAdvisoryStimuliFailed
        toleratedFailed     = $artifactToleratedFailed
        flakyStimulusCount  = $artifactFlakyList.Count
        flakyStimuli        = $artifactFlakyList
        failedOrErroredTrials = @($artifactFailedOrErroredTrials)
        specs               = @($specBreakdown)
    }
    Write-JsonFile -Value $artifactRecord -Path $artifactFile

    $perArtifact.Add([ordered]@{
        kind                = $plan.kind
        artifactId          = $plan.artifactId
        path                = $plan.path
        changeStatus        = $plan.status
        status              = $status
        isAdvisory          = $artifactIsAdvisory
        durationMs          = $artifactDurationMs
        inputTokens         = $artifactInputTokens
        outputTokens        = $artifactOutputTokens
        cacheReadTokens     = $artifactCacheReadTokens
        tokenTrials         = $artifactTokenTrials
        meanInputTokensPerTrial     = $meanInputTokensPerTrial
        meanCacheReadTokensPerTrial = $meanCacheReadTokensPerTrial
        assertionsPassed    = $artifactPassed
        assertionsFailed    = $artifactFailed
        authoritativeFailed = $artifactAuthoritativeFailed
        advisoryFailed      = $artifactAdvisoryFailed
        authoritativeStimuliFailed = $artifactAuthoritativeStimuliFailed
        advisoryStimuliFailed = $artifactAdvisoryStimuliFailed
        toleratedFailed     = $artifactToleratedFailed
        flakyStimulusCount  = $artifactFlakyList.Count
        flakyStimuli        = $artifactFlakyList
        failedOrErroredTrials = @($artifactFailedOrErroredTrials)
        specCount           = $specBreakdown.Count
        resultsFile         = "logs/eval-results-$artifactKey.json"
    }) | Out-Null
}

$perSpec = [System.Collections.Generic.List[object]]::new()
foreach ($runKey in $specResults.Keys) {
    $r = $specResults[$runKey]
    $record = [ordered]@{
        specPath         = if ($r.ContainsKey('specRel')) { $r.specRel } else { $runKey }
        tag              = if ($r.ContainsKey('tag')) { $r.tag } else { '' }
        exitCode         = $r.exitCode
        assertionsPassed = $r.assertionsPassed
        assertionsFailed = $r.assertionsFailed
        stimuliPassed    = if ($r.ContainsKey('stimuliPassed')) { $r.stimuliPassed } else { 0 }
        stimuliFailed    = if ($r.ContainsKey('stimuliFailed')) { $r.stimuliFailed } else { 0 }
        durationMs       = $r.durationMs
        trials           = $r.trials
    }
    if ($r.ContainsKey('status')) { $record['status'] = $r.status }
    if ($r.ContainsKey('isAdvisory')) { $record['isAdvisory'] = [bool]$r.isAdvisory }
    $record['diagnostics'] = if ($r.ContainsKey('diagnostics')) { $r.diagnostics } else { $null }
    $record['integrity'] = if ($r.ContainsKey('integrity')) { $r.integrity } else { $null }
    if ($r.ContainsKey('integrityTolerance')) { $record['integrityTolerance'] = $r.integrityTolerance }
    if ($r.ContainsKey('failedOrErroredTrials')) { $record['failedOrErroredTrials'] = @($r.failedOrErroredTrials) }
    foreach ($field in @('advisoryFailed', 'authoritativeFailed', 'advisoryStimuliFailed', 'authoritativeStimuliFailed', 'toleratedFailed')) {
        if ($r.ContainsKey($field)) { $record[$field] = [int]$r[$field] }
    }
    if ($r.ContainsKey('perStimulusAdvisory') -and $null -ne $r.perStimulusAdvisory) {
        $record['advisoryPassed'] = [int]$r.advisoryPassed
        $record['authoritativePassed'] = [int]$r.authoritativePassed
        $record['perStimulusAdvisory'] = $r.perStimulusAdvisory
    }
    $specFlakyStimuli = @(Get-SpecFlakyStimulusList -Result $r -SpecPath $record.specPath -Tag $record.tag)
    $record['flakyStimulusCount'] = $specFlakyStimuli.Count
    $record['flakyStimuli'] = $specFlakyStimuli
    $perSpec.Add($record) | Out-Null
}

$totalPassed   = 0
$totalFailed   = 0
$totalDuration = 0
$totalFlakyStimuli = @(Select-FlakyStimulusList -Records @($perSpec | ForEach-Object { $_.flakyStimuli })).Count
foreach ($s in $perSpec) {
    $totalPassed   += [int]$s.assertionsPassed
    $totalFailed   += [int]$s.assertionsFailed
    $totalDuration += [int]$s.durationMs
}

$summary = [ordered]@{
    producer     = if ($assignedShard) { $ShardId } elseif ($kindFilter.Count -gt 0) { $kindFilter -join '-' } else { 'all' }
    planDigest   = if ($canonicalPlan) { $canonicalPlan.planDigest } else { $null }
    manifestDigests = if ($canonicalPlan) { $canonicalPlan.manifestDigests } else { $null }
    manifestPath = $resolvedManifest
    evalRoot     = $resolvedEvalRoot
    model        = $Model
    kindFilter   = @($kindFilter)
    totals       = [ordered]@{
        artifacts        = $perArtifact.Count
        specs            = $perSpec.Count
        assertionsPassed = $totalPassed
        assertionsFailed = $totalFailed
        durationMs       = $totalDuration
        failedSpecs      = $failedSpecs
        flakyStimuli     = $totalFlakyStimuli
    }
    perArtifact  = @($perArtifact)
    perSpec      = @($perSpec)
    equivalence  = @($equivalenceResults)
    phaseTimings = @($phaseTimings)
}

Write-JsonFile -Value $summary -Path $summaryPath
Write-Host "Eval summary: $summaryPath ($($perArtifact.Count) artifact(s), $($perSpec.Count) spec(s); $failedSpecs failed spec(s))"

if ($failedSpecs -gt 0) { exit 1 }
exit 0
