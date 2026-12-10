#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

#Requires -Version 7.4

<#
.SYNOPSIS
    Runs the Vally baseline-vs-customized equivalence suite for a target hve-core agent.

.DESCRIPTION
    Drives the `evals/baseline-equivalence/` Vally suite end-to-end. Resolves the target
    agent's frontmatter `model:` hint, selects a model tier, invokes `vally eval` once
    per environment (`baseline` and the materialized agent context), invokes
    `vally compare` to produce comparison JSONL, and writes a machine-readable summary
    to `logs/baseline-equivalence-summary.json`.

    Exit policy by tier:
    - `devloop` always exits 0. Failing gates surface as `verdict: warn` in the
      summary JSON. Advisory only.
    - `ci` exits non-zero (1) when `verdict == fail`. Source of truth.

    `-WhatIf` (dry-run) mode prints the planned `vally` command lines, emits a summary
    JSON populated with zeros and `verdict: dry-run`, and exits 0 without invoking any
    SDK or external command.

.PARAMETER Agent
    The target agent slug, matching the basename of an `.agent.md` file under
    `.github/agents/`. Defaults to `rpi-agent`.

.PARAMETER Tier
    The harness mode. `devloop` runs a single primary model and stays advisory;
    `calibration` and `ci` run a fixed model pair with authoritative deterministic
    and structural evidence. Defaults to `devloop`.
    The former `pr` and `nightly` names are rejected with a migration message rather
    than aliased, so a stale caller fails loudly instead of silently selecting a
    different exit policy.

.PARAMETER Model
    Optional explicit model id for the `devloop` tier. When supplied it overrides the
    agent's frontmatter `model:` hint and the built-in default, letting callers pin a
    cheaper model for advisory runs. Ignored for the `calibration` and `ci` tiers,
    which always run the fixed pair `gpt-6-luna` and `claude-sonnet-5`.

.PARAMETER CalibrationModel
    Optional fixed-model selector for an isolated `calibration` or `ci` producer.
    Accepts only `gpt-6-luna` or `claude-sonnet-5`. When omitted, the existing
    fixed-pair behavior is preserved. It does not affect `devloop` selection.

.PARAMETER ComparisonJudgeModel
    Model used as the `vally compare` judge. Defaults to `claude-haiku-4.5`.

.PARAMETER ComparisonSpecPath
    Repository-relative path to the comparison-judging contract passed to
    `vally compare --eval-spec`. Defaults to
    `evals/baseline-equivalence/compare.eval.yml`.

.PARAMETER ComparisonHeartbeatSeconds
    Interval for trusted comparison progress messages while `vally compare` is
    running. Defaults to 300 seconds. Heartbeats contain only model, phase,
    attempt, and elapsed time; raw command output remains captured until exit.

.PARAMETER CompareShardCount
    Number of concurrent `vally compare` shards per model. Accepts 1, 5, or 7 and
    defaults to 7. Stimuli are assigned round-robin in the declared order of
    `stimuli.yml`, each shard judges only its own pairs, and shard outputs are
    concatenated into the single per-model comparison JSONL before tallying. A value
    of 1, or a corpus with one stimulus, runs one serial compare over the run
    directories. A shard that exits nonzero without writing any comparison record is
    retried once.

.PARAMETER RepoRoot
    Repository root. Defaults to the result of `git rev-parse --show-toplevel`, falling
    back to the parent of `$PSScriptRoot`.

.PARAMETER OutputPath
    Path to the summary JSON. Defaults to `<RepoRoot>/logs/baseline-equivalence-summary.json`.

.PARAMETER NoBaselineCache
    Bypasses both baseline cache lookup and cache persistence, forcing a fresh baseline
    run for every model. Because the baseline is otherwise reused across agents, this
    switch materially increases model-backed execution time and cost; use it when a
    cached baseline is suspect rather than as a default.

.EXAMPLE
    ./Invoke-BaselineEquivalence.ps1 -Agent rpi-agent -Tier devloop -WhatIf

    Prints the planned commands and writes a dry-run summary.

.EXAMPLE
    npm run ci:eval:equivalence -- -Agent rpi-agent -Tier devloop

    Runs the advisory flow via the npm wrapper.

.NOTES
    Runs via: npm run ci:eval:equivalence
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    # Constrained to the only subject this corpus can score. Every customized stimulus
    # and the invocation-evidence default target the RPI Agent, so another subject would
    # stage, spend model budget, and then fail for reasons unrelated to equivalence.
    [Parameter(Mandatory = $false)]
    [ValidateSet('rpi-agent')]
    [string]$Agent = 'rpi-agent',

    [Parameter(Mandatory = $false)]
    [string]$Tier = 'devloop',

    [Parameter(Mandatory = $false)]
    [string]$Model,

    [Parameter(Mandatory = $false)]
    [ValidateSet('gpt-6-luna', 'claude-sonnet-5')]
    [string]$CalibrationModel,

    [Parameter(Mandatory = $false)]
    [string]$RepoRoot,

    [Parameter(Mandatory = $false)]
    [string]$OutputPath,

    # The comparison judge is pinned here where it is visible to any operator reading
    # the invocation rather than buried in a spec the driver rendered at run time.
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$ComparisonJudgeModel = 'claude-haiku-4.5',

    # Comparison judging reads the stimulus rubric. Without this spec, vally falls back
    # to the rubric embedded in the baseline trajectory and then to a general-purpose
    # preference rubric that asks which response is better. Preference judging cannot
    # measure equivalence, because two runs of one configuration still produce
    # different text and the judge still picks a winner.
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$ComparisonSpecPath = 'evals/baseline-equivalence/compare.eval.yml',

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 3600)]
    [int]$ComparisonHeartbeatSeconds = 60,

    [Parameter(Mandatory = $false)]
    [ValidateSet(1, 5, 7)]
    [int]$CompareShardCount = 7,

    [Parameter(Mandatory = $false)]
    [switch]$NoBaselineCache
)

$ErrorActionPreference = 'Stop'

Import-Module -Name (Join-Path $PSScriptRoot 'lib/EquivalenceParsing.psm1') -Force
Import-Module -Name (Join-Path $PSScriptRoot 'lib/EquivalenceEnvironment.psm1') -Force
Import-Module -Name (Join-Path $PSScriptRoot 'Modules/VallyRunner.psm1') -Force

#region Helper Functions

function Assert-SupportedTier {
    <#
    .SYNOPSIS
        Validates the harness mode and rejects the retired tier names by name.
    .DESCRIPTION
        A ValidateSet would reject `pr` and `nightly` with a generic enumeration error
        that says nothing about why they stopped working or what replaced them. The two
        names also carried different exit policies, so a caller left on the old
        vocabulary would otherwise discover the change through a surprising exit code.

        No alias is provided deliberately. `pr` mapping silently to `devloop` would let
        a stale CI caller keep running while reporting a mode that no longer exists.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Tier
    )

    $supported = @('devloop', 'calibration', 'ci')
    if ($supported -contains $Tier) { return }

    $migrated = @{ 'pr' = 'devloop'; 'nightly' = 'ci' }
    if ($migrated.ContainsKey($Tier)) {
        throw "Tier '$Tier' was renamed. Use '-Tier $($migrated[$Tier])' instead. The advisory mode is now 'devloop' and the authoritative mode is now 'ci'; no alias is provided so a stale caller cannot silently select a different exit policy."
    }

    throw "Unsupported tier '$Tier'. Supported values are: $($supported -join ', ')."
}

function Resolve-RepoRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Hint
    )

    if ($Hint) { return (Resolve-Path -LiteralPath $Hint).Path }

    $gitRoot = & git rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($gitRoot)) {
        return $gitRoot.Trim()
    }

    return (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
}

function Get-AgentModelHint {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$RepoRoot,
        [Parameter(Mandatory)]
        [string]$Agent
    )

    $agentsRoots = @(Get-Item -Path (Join-Path $RepoRoot '.github/agents'), (Join-Path $RepoRoot '.github/plugins/*/agents') -ErrorAction SilentlyContinue |
        Where-Object { $_.PSIsContainer })
    if ($agentsRoots.Count -eq 0) { return $null }

    $candidate = $agentsRoots | ForEach-Object { Get-ChildItem -Path $_.FullName -Recurse -Filter "$Agent.agent.md" -File -ErrorAction SilentlyContinue } |
        Select-Object -First 1
    if (-not $candidate) { return $null }

    $match = Select-String -Path $candidate.FullName -Pattern '^\s*model\s*:\s*(.+)\s*$' -List
    if (-not $match) { return $null }

    return $match.Matches[0].Groups[1].Value.Trim().Trim('"').Trim("'")
}

function Resolve-ModelList {
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string]$Tier,
        [string]$Hint,
        [string]$ModelOverride,
        [string]$CalibrationModel
    )

    if ($Tier -in @('calibration', 'ci')) {
        # Keep cross-vendor coverage pinned to explicit model IDs rather than floating
        # aliases. Hints and overrides apply only to advisory devloop runs.
        if (-not [string]::IsNullOrWhiteSpace($CalibrationModel)) {
            if ($CalibrationModel -notin @('gpt-6-luna', 'claude-sonnet-5')) {
                throw "Unsupported calibration model '$CalibrationModel'. Expected gpt-6-luna or claude-sonnet-5."
            }
            return @($CalibrationModel)
        }
        return @('gpt-6-luna', 'claude-sonnet-5')
    }

    if ($ModelOverride) { return @($ModelOverride) }
    if ($Hint) { return @($Hint) }
    return @('gpt-6-luna')
}

function Get-DiagnosticSample {
    <#
    .SYNOPSIS
        Reduces a diagnostic list to distinct messages with occurrence counts.
    .DESCRIPTION
        The summary caps how many diagnostics it records so a large run cannot produce
        an unbounded artifact. Applying that cap to the raw list truncates by position,
        so one high-volume category can consume every slot and hide the categories that
        follow it. A run where invariant failures filled the cap reported no judge-error
        diagnostic at all even though every judge call had failed.

        Collapsing repeats first keeps one entry per distinct message and carries the
        repeat count, so the cap bounds the number of distinct categories rather than
        the number of occurrences.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Diagnostics,
        [Parameter(Mandatory = $false)]
        [int]$Max = 50
    )

    $grouped = @($Diagnostics | Group-Object | Sort-Object -Property Count -Descending)
    $sample = foreach ($group in ($grouped | Select-Object -First $Max)) {
        if ($group.Count -gt 1) { "$($group.Name) (x$($group.Count))" } else { $group.Name }
    }
    $sample = @($sample)
    if ($grouped.Count -gt $Max) {
        $sample += "... $($grouped.Count - $Max) further distinct diagnostic(s) omitted."
    }
    return $sample
}

function New-DryRunSummary {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$Agent,
        [Parameter(Mandatory)]
        [string]$Tier,
        [Parameter(Mandatory)]
        [string]$Model,
        [Parameter(Mandatory)]
        [string[]]$PlannedCommands,
        [hashtable]$Variants
    )

    return [ordered]@{
        schemaVersion            = '2.1.0'
        agent                    = $Agent
        tier                     = $Tier
        model                    = $Model
        runs                     = 0
        ties                     = 0
        baselineWins             = 0
        treatmentWins            = 0
        meanScore                = 0.0
        ciLow                    = 0.0
        ciHigh                   = 0.0
        winRate                  = 0.0
        invariantFailures        = 0
        runHealthFailures        = 0
        executionDiagnostics     = @()
        invocationEvidence       = @()
        invocationFailures       = 0
        comparisonCalibration    = @()
        comparisonStatus         = 'dry-run'
        divergenceGuardFailures  = 0
        equivalenceGate          = 'dry-run'
        documentedDivergenceGate = 'dry-run'
        verdict                  = 'dry-run'
        variants                 = $Variants
        plannedCommands          = $PlannedCommands
    }
}

function Test-CustomizationCollapse {
    <#
    .SYNOPSIS
        Reports whether every evaluated divergence guard failed.
    .DESCRIPTION
        Divergence guards assert behavior only the customization layer can produce.
        Some failing is an ordinary behavioral result. All of them failing means the
        customized variant never received its customization and ran as the baseline,
        which otherwise presents as equivalence rather than as an error.

        Distinguished from a partial failure deliberately: a check that fired on any
        failure would flag normal runs and would be silenced, and one that fired on
        zero evaluated guards would flag runs that simply declared none.
    .OUTPUTS
        [bool] True when the run collapsed to baseline behavior.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [int]$Evaluated,

        [Parameter(Mandatory)]
        [int]$Failed
    )

    return ($Evaluated -gt 0 -and $Failed -eq $Evaluated)
}

function Invoke-VallyCommand {
    <#
    .SYNOPSIS
        Returns the native exit code without emitting untrusted CLI output.
    .PARAMETER Arguments
        Arguments passed to Vally.
    .OUTPUTS
        [int] Exit code; trial diagnostics are read separately from results.jsonl.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments
    )

    # Grader failures use nonzero exits; raw streams can contain agent output or secrets.
    $PSNativeCommandUseErrorActionPreference = $false
    & vally @Arguments *> $null
    return [int]$LASTEXITCODE
}

function Get-VallyExecutionDiagnostic {
    <#
    .SYNOPSIS
        Summarizes one eval attempt without retaining raw executor errors.
    .DESCRIPTION
        Categories are bounded hints from error messages, not root-cause verdicts.
        This evidence is diagnostic only; existing population and grading gates own
        acceptance. Model and attempt identity come from the caller, not trial content.
    .PARAMETER RunDir
        Current attempt's run directory, or null when execution produced none.
    .PARAMETER Model
        Model selected by the driver.
    .PARAMETER Variant
        Baseline or customized execution.
    .PARAMETER Attempt
        Actual invocation ordinal for this variant.
    .PARAMETER ExitCode
        Numeric exit code from the invocation.
    .OUTPUTS
        [hashtable] Result availability, record counts and fixed error-category counts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir,
        [Parameter(Mandatory)]
        [string]$Model,
        [Parameter(Mandatory)]
        [ValidateSet('baseline', 'customized')]
        [string]$Variant,
        [Parameter(Mandatory)]
        [ValidateRange(1, 2)]
        [int]$Attempt,
        [Parameter(Mandatory)]
        [int]$ExitCode
    )

    $result = @{
        model = $Model
        variant = $Variant
        attempt = $Attempt
        exitCode = $ExitCode
        resultState = 'missing'
        trialRecords = 0
        malformedRecords = 0
        erroredTrials = 0
        errors = @()
    }
    if ([string]::IsNullOrWhiteSpace($RunDir)) { return $result }

    $counts = @{}
    try {
        $path = Join-Path $RunDir 'results.jsonl'
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $result }
        foreach ($line in [System.IO.File]::ReadLines($path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
            }
            catch {
                $result.malformedRecords++
                continue
            }
            if ($record -isnot [System.Collections.IDictionary]) {
                $result.malformedRecords++
                continue
            }
            if ($record.type -and $record.type -ne 'trial-result') { continue }
            $result.trialRecords++
            if ($record.status -ne 'error') { continue }
            $result.erroredTrials++

            # Emit only literal categories, never message fragments or arbitrary keys.
            $message = if ($record.error -is [string]) { $record.error } else { '' }
            $category = switch -Regex ($message) {
                '(?i)\b(401|403|unauthorized|forbidden|authentication)\b' { 'authentication-or-authorization'; break }
                '(?i)\bmodel\b[^\r\n]*(not supported|unsupported|not found|unavailable|not available|not enabled)' { 'model-unavailable'; break }
                '(?i)\b(429|rate[ -]?limit|quota)\b' { 'rate-limited'; break }
                '(?i)\b(timeout|timed out|ETIMEDOUT)\b' { 'timeout'; break }
                '(?i)\b(ECONNRESET|ECONNREFUSED|ENOTFOUND|fetch failed)\b' { 'connection'; break }
                default { 'unknown' }
            }
            if (-not $counts.ContainsKey($category)) { $counts[$category] = 0 }
            $counts[$category]++
        }
        $result.resultState = 'read'
    }
    catch {
        # File errors may include private paths; retain only the availability state.
        $result.resultState = 'unreadable'
    }
    $result.errors = @(
        foreach ($category in ($counts.Keys | Sort-Object)) {
            @{ category = $category; count = $counts[$category] }
        }
    )
    return $result
}

function Get-CanonicalStimulusPolicy {
    <#
    .SYNOPSIS
        Reads comparison policy and declared invariants from the canonical library.
    .DESCRIPTION
        The comparison JSONL identifies stimuli by name only, so policy and invariant
        membership have to come from `stimuli.yml`. Without them the parser would count
        intentional divergence against equivalence, and the invariant tally would fall
        back to every deterministic grader rather than the ones actually declared.

        Flat name lists answer "did a declared grader fail" but not "was every declared
        grader evaluated". The per-stimulus manifests carry that second question, so a
        declared grader that never produced a result is distinguishable from one that
        ran and passed.
    .OUTPUTS
        [hashtable] With keys Policy (name to policy), Order (stimulus names in declared
        order), Invariants (unique names),
        Guards (unique customized_required and customized_disallow grader names),
        InvariantManifest (stimulus to declared invariant names), and GuardManifest
        (stimulus to declared guard names).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$RepoRoot
    )

    $result = @{ Policy = @{}; Order = @(); Invariants = @(); Guards = @(); InvariantManifest = @{}; GuardManifest = @{} }
    $path = Join-Path $RepoRoot 'evals/baseline-equivalence/stimuli.yml'
    # An empty result is not a neutral degradation: every stimulus falls through to an
    # empty policy, all trials book to divergence, and both gates fail with diagnostics
    # that blame the customization instead of naming this file. Fail loudly instead.
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Canonical stimulus library not found at '$path'."
    }

    try {
        $parsed = ConvertFrom-Yaml (Get-Content -LiteralPath $path -Raw)
    }
    catch {
        throw "Canonical stimulus library at '$path' could not be parsed: $($_.Exception.Message)"
    }

    $invariants = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $guards = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $order = [System.Collections.Generic.List[string]]::new()
    foreach ($stimulus in @($parsed.stimuli)) {
        if (-not $stimulus) { continue }
        $name = [string]$stimulus.name
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        if (-not $result.Policy.ContainsKey($name)) { $order.Add($name) }

        $policy = ''
        if ($stimulus.ContainsKey('tags') -and $stimulus.tags -and $stimulus.tags.Contains('policy')) {
            $policy = [string]$stimulus.tags['policy']
        }
        $result.Policy[$name] = $policy

        if ($stimulus.ContainsKey('invariants') -and $stimulus.invariants) {
            $perStimulus = [System.Collections.Generic.List[string]]::new()
            foreach ($invariant in @($stimulus.invariants)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$invariant)) {
                    [void]$invariants.Add([string]$invariant)
                    $perStimulus.Add([string]$invariant)
                }
            }
            if ($perStimulus.Count -gt 0) { $result.InvariantManifest[$name] = @($perStimulus) }
        }

        # The divergence gate asserts that declared customization guards actually held.
        # Both kinds belong: customized_required asserts a behavior the customization
        # mandates, and customized_disallow asserts one it must not produce. Either
        # failing means the customization did not behave as documented.
        $perStimulusGuards = [System.Collections.Generic.List[string]]::new()
        foreach ($key in @('customized_required', 'customized_disallow')) {
            if ($stimulus.ContainsKey($key) -and $stimulus[$key]) {
                foreach ($guard in @($stimulus[$key])) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$guard)) {
                        [void]$guards.Add([string]$guard)
                        $perStimulusGuards.Add([string]$guard)
                    }
                }
            }
        }
        if ($perStimulusGuards.Count -gt 0) { $result.GuardManifest[$name] = @($perStimulusGuards) }
    }

    $result.Invariants = @($invariants)
    $result.Guards = @($guards)
    $result.Order = @($order)
    return $result
}

function Get-EffectiveTrialCount {
    <#
    .SYNOPSIS
        Reads the effective per-stimulus trial count from an executable eval spec.
    .DESCRIPTION
        Expected result cardinality is the declared grader multiplied by the number of
        trials the spec actually runs. Hard-coding that multiplier would make the
        coverage check silently wrong the moment the run count is tuned, which the
        equivalence policy expects to happen during calibration.
    .OUTPUTS
        [int] The configured run count.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [string]$SpecPath
    )

    # A silent fallback to 1 against a spec declaring runs: N makes the coverage check
    # report N-1 surplus instances for every declared grader, filling dataQualityViolations
    # with reports that describe a healthy run.
    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) {
        throw "Executable eval spec not found at '$SpecPath'."
    }

    try {
        $spec = ConvertFrom-Yaml (Get-Content -LiteralPath $SpecPath -Raw)
    }
    catch {
        throw "Executable eval spec at '$SpecPath' could not be parsed: $($_.Exception.Message)"
    }

    if ($spec -and $spec.ContainsKey('defaults') -and $spec.defaults -and $spec.defaults.ContainsKey('runs')) {
        $runs = [int]$spec.defaults.runs
        if ($runs -gt 0) { return $runs }
    }

    return 1
}

function Get-InvariantFailureCount {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir
    )

    if (-not $RunDir -or -not (Test-Path -LiteralPath $RunDir)) { return $null }
    $resultsMd = Join-Path $RunDir 'eval-results.md'
    if (-not (Test-Path -LiteralPath $resultsMd)) { return $null }
    try {
        $lines = Get-Content -LiteralPath $resultsMd -ErrorAction Stop
    }
    catch {
        return $null
    }
    $tally = Measure-InvariantFailures -Lines $lines
    if ($tally.Total -le 0) { return $null }
    return [int]$tally.Failed
}

function Get-PlannedCommands {
    <#
    .SYNOPSIS
        Renders the vally commands a run would issue, one set per model.
    .DESCRIPTION
        The customized skill directory is derived per model rather than accepted as a
        single path. Each model materializes its own surface, so rendering one shared
        path would make dry-run output disagree with the live invocation for every
        model after the first, which is exactly the mismatch that let the `ci` sweep
        evaluate later models against the first model's surface.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [string[]]$Models,
        [Parameter(Mandatory)]
        [string]$OutputRoot,
        [Parameter(Mandatory)]
        [string]$RunId,
        [Parameter(Mandatory)]
        [string]$JudgeModel,
        [Parameter(Mandatory)]
        [string]$ComparisonSpec,
        [string]$BaselineWorkspacePath,
        [string]$BaselineSkillDirPath,
        [string]$CustomizedWorkspacePath
    )

    $plan = [System.Collections.Generic.List[string]]::new()
    foreach ($model in $Models) {
        $aDir = Join-Path $OutputRoot "$model/$RunId/baseline"
        $bDir = Join-Path $OutputRoot "$model/$RunId/customized"
        $customizedSkillDirPath = Join-Path $OutputRoot "$model/$RunId/customized-skill-dir"
        $baselineWorkspaceArg = if ([string]::IsNullOrEmpty($BaselineWorkspacePath)) { '""' } else { '"' + $BaselineWorkspacePath + '"' }
        $baselineSkillArg = if ([string]::IsNullOrEmpty($BaselineSkillDirPath)) { '""' } else { '"' + $BaselineSkillDirPath + '"' }
        $customizedWorkspaceArg = if ([string]::IsNullOrEmpty($CustomizedWorkspacePath)) { '""' } else { '"' + $CustomizedWorkspacePath + '"' }
        $customizedSkillArg = '"' + $customizedSkillDirPath + '"'
        $plan.Add("vally eval --eval-spec evals/baseline-equivalence/baseline/eval.yaml --model $model --output-dir $aDir --workspace $baselineWorkspaceArg --skill-dir $baselineSkillArg")
        $plan.Add("vally eval --eval-spec evals/baseline-equivalence/customized/eval.yaml --model $model --output-dir $bDir --workspace $customizedWorkspaceArg --skill-dir $customizedSkillArg")
        $plan.Add("vally compare --eval-spec $ComparisonSpec --judge-model $JudgeModel --baseline <resolved baseline run> --treatment <resolved customized run> --output <compare jsonl path>")
    }
    return $plan.ToArray()
}

function Resolve-LatestRunDir {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$OutputDir
    )

    if (-not (Test-Path -LiteralPath $OutputDir)) { return $null }
    $latest = Get-ChildItem -LiteralPath $OutputDir -Directory -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if (-not $latest) { return $null }
    return $latest.FullName
}

function Test-JudgeErrorOnlyCompareFailure {
    <#
    .SYNOPSIS
        Detects a compare shard that failed only because some pairs were not judged.
    .DESCRIPTION
        `vally compare` exits nonzero for a partial comparison, where some pairs failed
        judging after its own retries. The equivalence gate deliberately counts judge
        errors without enforcing a budget, so such a shard is not a run-health failure.
        This holds only when the shard wrote comparison records with at least one judged
        trial and at least one judge-errored trial; a shard that judged nothing, or that
        failed without a judge error, still counts.
    .PARAMETER OutputPath
        Comparison JSONL the shard wrote.
    .OUTPUTS
        [bool] True when judge errors alone explain the nonzero exit.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$OutputPath
    )

    if ([string]::IsNullOrWhiteSpace($OutputPath) -or -not (Test-Path -LiteralPath $OutputPath -PathType Leaf)) { return $false }
    $judged = 0
    $errored = 0
    foreach ($line in [System.IO.File]::ReadLines($OutputPath)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
        }
        catch {
            return $false
        }
        if ($record -isnot [System.Collections.IDictionary] -or $record['type'] -cne 'comparison') { continue }
        foreach ($stimulus in @($record['stimuli'])) {
            if ($stimulus -isnot [System.Collections.IDictionary]) { continue }
            foreach ($trial in @($stimulus['trials'])) {
                if ($trial -isnot [System.Collections.IDictionary]) { continue }
                if ($trial['errored'] -eq $true) { $errored++ } else { $judged++ }
            }
        }
    }
    return ($judged -gt 0 -and $errored -gt 0)
}

function Test-CustomizedInvocationRetryEligibility {
    <#
    .SYNOPSIS
        Determines whether one complete customized calibration retry is allowed.
    .DESCRIPTION
        The retry is limited to the first customized calibration attempt for the fixed
        model pair when the validated baseline is structurally complete and the customized
        defect is either one failed exact read or a reconciled batch of typed executor errors.
        Every other invocation defect remains immediately authoritative.
    .OUTPUTS
        [bool] True only for the single approved retry condition.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Tier,

        [Parameter(Mandatory = $true)]
        [string]$Model,

        [Parameter(Mandatory = $true)]
        [int]$Attempt,

        [Parameter(Mandatory = $true)]
        [bool]$BaselineHasSignal,

        [Parameter(Mandatory = $true)]
        [int]$BaselineStructural,

        [Parameter(Mandatory = $true)]
        [hashtable]$InvocationTally,

        [Parameter(Mandatory = $true)]
        [hashtable]$ExecutionDiagnostic
    )

    if ($Tier -ne 'calibration' -or $Model -notin @('gpt-6-luna', 'claude-sonnet-5') -or $Attempt -ne 1) { return $false }
    if (-not $BaselineHasSignal -or $BaselineStructural -ne 0) { return $false }
    if ($InvocationTally.Expected -le 0) { return $false }

    $isolatedReadFailure = $InvocationTally.Observed -eq ($InvocationTally.Expected - 1) -and
        -not [string]::IsNullOrWhiteSpace([string]$InvocationTally.FailedKey) -and
        $InvocationTally.ReasonCode -in @(
            'failed-tool-result',
            'missing-correlated-result',
            'successful-result-without-agent-marker'
        ) -and
        [int]$InvocationTally.Failed -eq 1 -and
        [int]$InvocationTally.Missing -eq 1 -and
        [int]$InvocationTally.Duplicate -eq 0 -and
        [int]$InvocationTally.WrongPath -eq 0 -and
        [int]$InvocationTally.Malformed -eq 0
    if ($isolatedReadFailure) { return $true }

    $erroredTrials = [int]$ExecutionDiagnostic.ErroredTrials
    if ($ExecutionDiagnostic.ResultState -ne 'read' -or
        [int]$ExecutionDiagnostic.ExitCode -eq 0 -or
        [int]$ExecutionDiagnostic.MalformedRecords -ne 0 -or
        [int]$ExecutionDiagnostic.TrialRecords -ne [int]$InvocationTally.Expected -or
        $erroredTrials -le 0) { return $false }

    $diagnosedErrors = 0
    foreach ($errorCategory in @($ExecutionDiagnostic.Errors)) {
        if ([string]$errorCategory.category -notin @('rate-limited', 'timeout', 'connection', 'unknown') -or
            [int]$errorCategory.count -le 0) { return $false }
        $diagnosedErrors += [int]$errorCategory.count
    }
    if ($diagnosedErrors -ne $erroredTrials) { return $false }

    return [int]$InvocationTally.Observed -eq ([int]$InvocationTally.Expected - $erroredTrials) -and
        [int]$InvocationTally.Failed -eq 0 -and
        [int]$InvocationTally.Missing -eq $erroredTrials -and
        [int]$InvocationTally.Duplicate -eq 0 -and
        [int]$InvocationTally.WrongPath -eq 0 -and
        [int]$InvocationTally.Malformed -eq $erroredTrials
}

function Invoke-IsolatedInvocationRecovery {
    <#
    .SYNOPSIS
        Re-runs 1-2 isolated missing-invocation customized trials and splices verified replacements.
    .DESCRIPTION
        When a large customized equivalence suite (>= 10 trials) proves the launch prompt
        works across >= 98% of trials but 1-2 isolated trials skipped the turn-0 exact file
        read, re-running just those 1-2 stimuli recovers full 100% invocation evidence without
        re-running the entire 105-trial suite. Replacements are accepted only when they pass
        Measure-AgentInvocationEvidence; otherwise the original trial remains and fails closed.
    .OUTPUTS
        [hashtable] RunDir, Recovered, and Attempts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir,

        [Parameter(Mandatory)]
        [hashtable]$InvocationTally,

        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [Parameter(Mandatory)]
        [string]$SpecPath,

        [Parameter(Mandatory)]
        [string]$WorkRoot,

        [Parameter(Mandatory)]
        [string]$Worker,

        [string]$LogPath,

        [ValidateRange(1, 3600)]
        [int]$HeartbeatIntervalSeconds = 60,

        [string]$Command = 'vally',

        [ValidateRange(1, 5)]
        [int]$MaxIsolatedMissing = 2
    )

    $result = @{ RunDir = $RunDir; Recovered = 0; Attempts = @() }
    if ([string]::IsNullOrWhiteSpace($RunDir) -or -not (Test-Path -LiteralPath (Join-Path $RunDir 'results.jsonl') -PathType Leaf)) {
        return $result
    }
    if ($InvocationTally.HasCompleteEvidence -or [int]$InvocationTally.Expected -lt 10) { return $result }
    if ([int]$InvocationTally.Duplicate -ne 0 -or [int]$InvocationTally.WrongPath -ne 0 -or [int]$InvocationTally.Malformed -ne 0) {
        return $result
    }
    $missingCount = [int]$InvocationTally.Expected - [int]$InvocationTally.Observed
    if ($missingCount -lt 1 -or $missingCount -gt $MaxIsolatedMissing) { return $result }

    $targets = [System.Collections.Generic.List[object]]::new()
    foreach ($diag in @($InvocationTally.Diagnostics)) {
        if ([string]$diag -match "^Invocation evidence is missing for '([^|]+)\|\|(\d+)'\.$") {
            $targets.Add([pscustomobject]@{ Stimulus = $Matches[1]; TrialIndex = [int]$Matches[2]; Key = "$($Matches[1])||$($Matches[2])" })
        }
    }
    if ($targets.Count -ne $missingCount) { return $result }

    $groups = @($targets | Group-Object -Property Stimulus)
    $runs = [int](($groups | Measure-Object -Property Count -Maximum).Maximum)
    $safeWorker = ($Worker -replace '[^A-Za-z0-9._-]', '_')
    $outputDir = Join-Path $WorkRoot 'customized-invocation-recovery'
    $specCopy = $null
    $attempts = [System.Collections.Generic.List[object]]::new()
    try {
        $specCopy = New-RecoveryEvalSpec -SpecPath $SpecPath -StimulusName @($groups.Name) -Label "customized-inv-$safeWorker"
        $recoveryArgs = [System.Collections.Generic.List[string]]::new()
        $sawWorkers = $false
        for ($i = 0; $i -lt $Arguments.Count; $i++) {
            if ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--eval-spec') {
                $recoveryArgs.Add('--eval-spec'); $recoveryArgs.Add($specCopy); $i++
            }
            elseif ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--output-dir') {
                $recoveryArgs.Add('--output-dir'); $recoveryArgs.Add($outputDir); $i++
            }
            elseif ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--workers') {
                $recoveryArgs.Add('--workers'); $recoveryArgs.Add('2'); $sawWorkers = $true; $i++
            }
            else {
                $recoveryArgs.Add($Arguments[$i])
            }
        }
        if (-not $sawWorkers) { $recoveryArgs.Add('--workers'); $recoveryArgs.Add('2') }
        $recoveryArgs.Add('--runs'); $recoveryArgs.Add([string]$runs)

        Write-Host "   Agent invocation recovery: re-running $($targets.Count) isolated trial(s) across $($groups.Count) stimulus/stimuli" -ForegroundColor Yellow
        $process = Invoke-VallyProcess `
            -Command $Command `
            -Arguments $recoveryArgs.ToArray() `
            -LogPath $LogPath `
            -AppendLog `
            -Phase 'customized-eval' `
            -Worker "${Worker}:invocation-recovery" `
            -Attempt 1 `
            -HeartbeatIntervalSeconds $HeartbeatIntervalSeconds
        $attempts.Add([ordered]@{
                phase          = 'customized-eval'
                worker         = $process.Worker
                attempt        = 1
                elapsedSeconds = [math]::Round($process.ElapsedMilliseconds / 1000, 3)
                exitCategory   = $process.ExitCategory
            })

        $recoveryRunDir = Resolve-LatestRunDir -OutputDir $outputDir
        if (-not $recoveryRunDir) { return @{ RunDir = $RunDir; Recovered = 0; Attempts = $attempts.ToArray() } }

        $recoveryResultsPath = Join-Path $recoveryRunDir 'results.jsonl'
        if (-not (Test-Path -LiteralPath $recoveryResultsPath -PathType Leaf)) {
            return @{ RunDir = $RunDir; Recovered = 0; Attempts = $attempts.ToArray() }
        }

        # Accept only recovered trials that themselves carry valid exact-read evidence.
        $replacements = @{}
        $probeRoot = Join-Path $WorkRoot 'customized-invocation-probe'
        $lineNum = 0
        foreach ($line in [System.IO.File]::ReadLines($recoveryResultsPath)) {
            $lineNum++
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try { $rec = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop } catch { continue }
            if ($rec -isnot [System.Collections.IDictionary] -or $rec['type'] -cne 'trial-result' -or
                $rec['status'] -cne 'success' -or $rec['stimulus'] -isnot [string] -or
                $rec['trajectory'] -isnot [System.Collections.IDictionary]) { continue }
            $gradeResult = $rec['gradeResult']
            if ($gradeResult -is [System.Collections.IDictionary] -and $gradeResult['status'] -ceq 'error') { continue }

            $probeDir = Join-Path $probeRoot "probe-$lineNum"
            New-Item -ItemType Directory -Path $probeDir -Force | Out-Null
            $probeNode = [System.Text.Json.Nodes.JsonNode]::Parse($line)
            $probeNode['trialIndex'] = [System.Text.Json.Nodes.JsonValue]::Create(0)
            [System.IO.File]::WriteAllText((Join-Path $probeDir 'results.jsonl'), $probeNode.ToJsonString(), [System.Text.UTF8Encoding]::new($false))
            $probeTally = Measure-AgentInvocationEvidence -RunDir $probeDir -StimulusNames @([string]$rec['stimulus']) -ExpectedTrials 1
            if ($probeTally.HasCompleteEvidence) {
                $stim = [string]$rec['stimulus']
                if (-not $replacements.ContainsKey($stim)) {
                    $replacements[$stim] = [System.Collections.Generic.Queue[string]]::new()
                }
                $replacements[$stim].Enqueue($line)
            }
        }

        $targetSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($target in $targets) { [void]$targetSet.Add($target.Key) }

        $jsonOptions = [System.Text.Json.JsonSerializerOptions]::new()
        $jsonOptions.Encoder = [System.Text.Encodings.Web.JavaScriptEncoder]::UnsafeRelaxedJsonEscaping
        $merged = [System.Collections.Generic.List[string]]::new()
        $replaced = 0
        foreach ($line in [System.IO.File]::ReadLines((Join-Path $RunDir 'results.jsonl'))) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try { $rec = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop }
            catch { $merged.Add($line); continue }
            if ($rec -is [System.Collections.IDictionary] -and $rec['type'] -ceq 'trial-result' -and
                $rec['stimulus'] -is [string] -and ($rec['trialIndex'] -is [int] -or $rec['trialIndex'] -is [long])) {
                $key = "$([string]$rec['stimulus'])||$([int]$rec['trialIndex'])"
                if ($targetSet.Contains($key)) {
                    $queue = $replacements[[string]$rec['stimulus']]
                    if ($queue -and $queue.Count -gt 0) {
                        $node = [System.Text.Json.Nodes.JsonNode]::Parse($queue.Dequeue())
                        foreach ($field in @('runId', 'itemId', 'evalFilePath')) {
                            if ($rec[$field] -is [string]) { $node[$field] = [System.Text.Json.Nodes.JsonValue]::Create([string]$rec[$field]) }
                        }
                        $node['trialIndex'] = [System.Text.Json.Nodes.JsonValue]::Create([int]$rec['trialIndex'])
                        if ($rec['totalTrials'] -is [int] -or $rec['totalTrials'] -is [long]) {
                            $node['totalTrials'] = [System.Text.Json.Nodes.JsonValue]::Create([int]$rec['totalTrials'])
                        }
                        $merged.Add($node.ToJsonString($jsonOptions))
                        $replaced++
                        continue
                    }
                }
            }
            $merged.Add($line)
        }

        if ($replaced -gt 0) {
            $destDir = Join-Path $WorkRoot 'customized-invocation-recovered'
            if (Test-Path -LiteralPath $destDir) { Remove-Item -LiteralPath $destDir -Recurse -Force }
            Copy-Item -LiteralPath $RunDir -Destination $destDir -Recurse
            [System.IO.File]::WriteAllLines((Join-Path $destDir 'results.jsonl'), $merged, [System.Text.UTF8Encoding]::new($false))
            $result.RunDir = $destDir
            $result.Recovered = $replaced
        }
        Write-Host "   Agent invocation recovery: $replaced of $($targets.Count) isolated trial(s) recovered" -ForegroundColor DarkGray
    }
    catch {
        Write-Host "   Agent invocation recovery stopped: $($_.Exception.Message)" -ForegroundColor Yellow
    }
    finally {
        if ($specCopy -and (Test-Path -LiteralPath $specCopy)) { Remove-Item -LiteralPath $specCopy -Force -ErrorAction SilentlyContinue }
    }

    $result.Attempts = $attempts.ToArray()
    return $result
}

function Get-CompareShardAssignment {
    <#
    .SYNOPSIS
        Assigns stimuli to compare shards round-robin in declared order.
    .DESCRIPTION
        Declared order groups stimuli by subcategory, so round-robin places one of each
        neighbouring stimulus on a different shard and spreads long multi-turn stimuli
        across workers. The assignment depends only on the ordered names and the shard
        count, so the same library always yields the same shards. The effective shard
        count never exceeds the number of stimuli, which keeps every shard non-empty.
    .PARAMETER StimulusName
        Canonical stimulus names in declared order.
    .PARAMETER ShardCount
        Requested shard count.
    .OUTPUTS
        [hashtable] EffectiveShardCount and Assignment (ordinal name to one-based shard).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$StimulusName,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 100)]
        [int]$ShardCount
    )

    $unique = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($name in $StimulusName) {
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        if ($seen.Add($name)) { $unique.Add($name) }
    }

    $effective = [Math]::Max(1, [Math]::Min($ShardCount, $unique.Count))
    $assignment = [System.Collections.Generic.Dictionary[string, int]]::new([System.StringComparer]::Ordinal)
    for ($index = 0; $index -lt $unique.Count; $index++) {
        $assignment[$unique[$index]] = ($index % $effective) + 1
    }
    return @{ EffectiveShardCount = $effective; Assignment = $assignment }
}

function Get-CompareRecordStimulusName {
    <#
    .SYNOPSIS
        Returns the stimulus name `vally compare` pairs a record or trajectory by.
    .DESCRIPTION
        Mirrors the compare loader: the trajectory's `stimulus.name` is authoritative,
        with a top-level string `stimulus` as fallback for records whose trajectory is
        absent. A standalone trajectory file carries `stimulus.name` at its root.
    .PARAMETER Json
        One JSONL line or a complete trajectory file.
    .OUTPUTS
        [string] The stimulus name, or $null when none resolves or the text is not JSON.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Json
    )

    try {
        $record = ConvertFrom-Json -InputObject $Json -AsHashtable -Depth 100 -ErrorAction Stop
    }
    catch {
        return $null
    }
    if ($record -isnot [System.Collections.IDictionary]) { return $null }

    $trajectory = $record['trajectory']
    if ($trajectory -is [System.Collections.IDictionary] -and $trajectory['stimulus'] -is [System.Collections.IDictionary]) {
        $name = $trajectory['stimulus']['name']
        if ($name -is [string] -and -not [string]::IsNullOrWhiteSpace($name)) { return $name }
    }
    $stimulus = $record['stimulus']
    if ($stimulus -is [string] -and -not [string]::IsNullOrWhiteSpace($stimulus)) { return $stimulus }
    if ($stimulus -is [System.Collections.IDictionary]) {
        $name = $stimulus['name']
        if ($name -is [string] -and -not [string]::IsNullOrWhiteSpace($name)) { return $name }
    }
    return $null
}

function Split-CompareShardInput {
    <#
    .SYNOPSIS
        Splits one run directory into per-shard directories that `vally compare` reads.
    .DESCRIPTION
        In directory mode `vally compare` reads every top-level `*.jsonl` file and every
        top-level `*.trajectory.json` file. Each shard directory reproduces that layout
        with the same file names, holding only the records whose stimulus the shard
        owns, so a shard loads exactly the subset the unsharded run would have loaded
        for those stimuli. Lines are copied verbatim and never re-serialized.

        Every input line lands in exactly one shard. A line that is unparseable, names
        no stimulus, or names a stimulus outside the canonical library is routed to
        shard 1 unchanged, so vally skips or compares it exactly as the unsharded run
        would and population reconciliation still reports it.
    .PARAMETER RunDir
        Source run directory.
    .PARAMETER Assignment
        Ordinal stimulus-to-shard map from Get-CompareShardAssignment.
    .PARAMETER ShardCount
        Effective shard count.
    .PARAMETER DestinationRoot
        Directory under which `shard-NN` directories are created afresh.
    .OUTPUTS
        [string[]] Shard directory paths, index 0 holding shard 1.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RunDir,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[string, int]]$Assignment,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 100)]
        [int]$ShardCount,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DestinationRoot
    )

    if (-not (Test-Path -LiteralPath $RunDir -PathType Container)) {
        throw "Compare shard input run directory not found: '$RunDir'."
    }
    $jsonlFiles = @(Get-ChildItem -LiteralPath $RunDir -File -Filter '*.jsonl' | Sort-Object Name)
    $trajectoryFiles = @(Get-ChildItem -LiteralPath $RunDir -File -Filter '*.trajectory.json' | Sort-Object Name)
    if ($jsonlFiles.Count -eq 0 -and $trajectoryFiles.Count -eq 0) {
        throw "Compare shard input run directory has no JSONL or trajectory files: '$RunDir'."
    }

    if (Test-Path -LiteralPath $DestinationRoot) {
        Remove-Item -LiteralPath $DestinationRoot -Recurse -Force
    }
    $shardDirs = @(
        for ($shard = 1; $shard -le $ShardCount; $shard++) {
            $dir = Join-Path $DestinationRoot ('shard-{0:D2}' -f $shard)
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            $dir
        }
    )

    $resolveShard = {
        param([string]$Text)
        $name = Get-CompareRecordStimulusName -Json $Text
        $owner = 0
        if ($null -ne $name -and $Assignment.TryGetValue($name, [ref]$owner)) { return $owner }
        return 1
    }

    $utf8 = [System.Text.UTF8Encoding]::new($false)
    foreach ($file in $jsonlFiles) {
        $buckets = @(for ($shard = 1; $shard -le $ShardCount; $shard++) { , [System.Collections.Generic.List[string]]::new() })
        foreach ($line in [System.IO.File]::ReadLines($file.FullName)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $owner = & $resolveShard $line
            $buckets[$owner - 1].Add($line)
        }
        for ($shard = 1; $shard -le $ShardCount; $shard++) {
            if ($buckets[$shard - 1].Count -eq 0) { continue }
            [System.IO.File]::WriteAllLines((Join-Path $shardDirs[$shard - 1] $file.Name), $buckets[$shard - 1], $utf8)
        }
    }
    foreach ($file in $trajectoryFiles) {
        $owner = & $resolveShard ([System.IO.File]::ReadAllText($file.FullName))
        Copy-Item -LiteralPath $file.FullName -Destination (Join-Path $shardDirs[$owner - 1] $file.Name)
    }

    return $shardDirs
}

function Invoke-CompareShardSet {
    <#
    .SYNOPSIS
        Runs a set of compare shard jobs, concurrently when there is more than one.
    .DESCRIPTION
        A single job runs in the current session. Multiple jobs run in parallel
        runspaces, each importing the runner module itself and invoking the command
        path resolved by the caller, because session aliases and script functions do
        not cross runspace boundaries. A worker that fails outside the runner still
        returns a structured failed attempt, so accounting never depends on an
        exception escaping a runspace.
    .PARAMETER Job
        Shard jobs with Shard, Worker, Baseline, Treatment, OutputPath, and LogPath.
    .PARAMETER Command
        Resolved vally command path.
    .PARAMETER BaseArguments
        Compare arguments shared by every shard, excluding inputs and output.
    .PARAMETER HeartbeatIntervalSeconds
        Trusted heartbeat interval.
    .OUTPUTS
        [object[]] Attempt results from Invoke-VallyCompareShard, sorted by shard and attempt.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Job,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Command,

        [Parameter(Mandatory = $true)]
        [string[]]$BaseArguments,

        [Parameter(Mandatory = $true)]
        [ValidateRange(1, 3600)]
        [int]$HeartbeatIntervalSeconds
    )

    $runnerModule = Join-Path $PSScriptRoot 'Modules/VallyRunner.psm1'
    $invokeOne = {
        param($Item, [string]$ModulePath, [string]$CommandPath, [string[]]$SharedArguments, [int]$Heartbeat, [bool]$ImportModule)
        try {
            if ($ImportModule) { Import-Module -Name $ModulePath -Force -ErrorAction Stop }
            $arguments = @($SharedArguments) + @('--baseline', [string]$Item.Baseline, '--treatment', [string]$Item.Treatment, '--output', [string]$Item.OutputPath)
            Invoke-VallyCompareShard `
                -Command $CommandPath `
                -Arguments $arguments `
                -OutputPath ([string]$Item.OutputPath) `
                -LogPath ([string]$Item.LogPath) `
                -Worker ([string]$Item.Worker) `
                -Shard ([int]$Item.Shard) `
                -HeartbeatIntervalSeconds $Heartbeat
        }
        catch {
            [pscustomobject]@{
                Shard             = [int]$Item.Shard
                Attempt           = 1
                Worker            = [string]$Item.Worker
                ExitCode          = -1
                ExitCategory      = 'worker-error'
                ElapsedSeconds    = 0.0
                LogPath           = [string]$Item.LogPath
                OutputPath        = [string]$Item.OutputPath
                ComparisonRecords = 0
            }
        }
    }

    $jobs = @($Job)
    if ($jobs.Count -le 1) {
        $results = @(foreach ($item in $jobs) { & $invokeOne $item $runnerModule $Command $BaseArguments $HeartbeatIntervalSeconds $false })
    }
    else {
        $invokeText = $invokeOne.ToString()
        $results = @($jobs | ForEach-Object -ThrottleLimit $jobs.Count -Parallel {
                $worker = [scriptblock]::Create($using:invokeText)
                & $worker $_ $using:runnerModule $using:Command $using:BaseArguments $using:HeartbeatIntervalSeconds $true
            })
    }
    return @($results | Sort-Object -Property @{ Expression = { [int]$_.Shard } }, @{ Expression = { [int]$_.Attempt } })
}

function Write-SummaryJson {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Summary,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force -WhatIf:$false -Confirm:$false | Out-Null
    }

    $json = $Summary | ConvertTo-Json -Depth 6
    Set-Content -LiteralPath $Path -Value $json -Encoding utf8NoBOM -WhatIf:$false -Confirm:$false
}

#endregion Helper Functions

#region Main Execution
if ($MyInvocation.InvocationName -ne '.') {
    try {
        Assert-SupportedTier -Tier $Tier

        $resolvedRoot = Resolve-RepoRoot -Hint $RepoRoot
        if (-not $OutputPath) {
            $OutputPath = Join-Path $resolvedRoot 'logs/baseline-equivalence-summary.json'
        }

        # Compare output, compare logs, and the summary all land under logs/. Create it
        # up front rather than relying on some earlier step to have made it as a side
        # effect, which is how a missing directory previously surfaced as a late and
        # confusing WriteAllText failure partway through a run.
        $logsRoot = Join-Path $resolvedRoot 'logs'
        if (-not (Test-Path -LiteralPath $logsRoot -PathType Container)) {
            New-Item -ItemType Directory -Path $logsRoot -Force -WhatIf:$false -Confirm:$false | Out-Null
        }

        $modelHint = Get-AgentModelHint -RepoRoot $resolvedRoot -Agent $Agent
        $models = @(Resolve-ModelList -Tier $Tier -Hint $modelHint -ModelOverride $Model -CalibrationModel $CalibrationModel)
        $primaryModel = $models[0]

        # The comparison contract is resolved before any model-backed work so a missing
        # or moved spec fails immediately rather than after a full executor sweep has
        # already been paid for.
        $comparisonSpecFullPath = Join-Path $resolvedRoot $ComparisonSpecPath
        if (-not (Test-Path -LiteralPath $comparisonSpecFullPath -PathType Leaf)) {
            throw "Comparison spec not found at '$ComparisonSpecPath'. `vally compare` would fall back to a preference rubric that cannot measure equivalence."
        }

        $outputRoot = Join-Path $resolvedRoot 'evals/results/baseline-equivalence'
        $runId = (Get-Date -AsUTC).ToString('yyyyMMddTHHmmssfffZ')

        $defaultVariantA = @{ kind = 'baseline'; name = 'baseline';   label = 'Baseline (A)';   description = ''; applied = @() }
        $defaultVariantB = @{ kind = 'agent';    name = $Agent;       label = $Agent;            description = ''; applied = @() }
        $variantA = Get-VariantMetadata -VariantYamlPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/baseline/variant.yaml') -Default $defaultVariantA
        $variantB = Get-VariantMetadata -VariantYamlPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/variant.yaml') -Default $defaultVariantB
        $workspaceRoot = Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/workspace'
        # vally owns this tree and recreates it per trial, but it must exist before the
        # invocation: it carries no tracked placeholder, so a clean checkout has no such
        # directory and the customized run would receive a nonexistent --workspace.
        if (-not (Test-Path -LiteralPath $workspaceRoot -PathType Container)) {
            New-Item -ItemType Directory -Path $workspaceRoot -Force -WhatIf:$false -Confirm:$false | Out-Null
        }
        # The surface is staged outside the workspace because vally owns the workspace
        # tree and recreates it per trial. The customized spec copies this directory
        # into each trial through agent_environment.files.
        $surfaceRoot = Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/surface'
        $surfacePlaceholderText = 'Placeholder so this directory exists in a clean checkout; the driver rewrites the surface on every run.'
        $variantB.applied = @(Get-AppliedArtifacts -WorkspaceRoot $surfaceRoot)
        $variants = @{ a = $variantA; b = $variantB; subject = [string]$variantB.name }

        # The surface is one mutable repository path shared by every invocation, and it
        # is deleted and repopulated per agent. A second concurrent run would repopulate
        # it for a different agent while this run's trials are still reading it, so the
        # comparison would silently score a surface it did not build. An exclusive lock
        # held for the whole run makes that a fast, explicit failure instead.
        $surfaceLockPath = Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/.surface.lock'
        $surfaceLockStream = $null
        try {
            $surfaceLockStream = [System.IO.File]::Open(
                $surfaceLockPath,
                [System.IO.FileMode]::OpenOrCreate,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None)
        }
        catch {
            throw "Another baseline-equivalence run holds the customization surface lock at '$surfaceLockPath'. Concurrent runs would race on the shared surface under evals/baseline-equivalence/customized/. Wait for the other run to finish, or remove the lock file if no run is active."
        }

        Write-Host "Baseline equivalence: agent=$Agent tier=$Tier model(s)=$($models -join ',')" -ForegroundColor Cyan
        Write-Host "   Summary output:  $OutputPath" -ForegroundColor DarkGray
        Write-Host "   Results root:    $outputRoot" -ForegroundColor DarkGray
        Write-Host "   Comparison spec: $ComparisonSpecPath (judge $ComparisonJudgeModel)" -ForegroundColor DarkGray
        Write-Host "   Run id:          $runId" -ForegroundColor DarkGray

        # Baseline reuse is keyed on the inputs that would change baseline behavior. A
        # cached run captured under a different Vally version must not be reused, or a
        # tooling change would be attributed to the customization under test. The version
        # is read from the lockfile rather than by invoking the CLI, because the pinned
        # dependency is what actually determines the runtime and the read cannot fail
        # partway or cost a subprocess.
        $vallyVersion = 'unknown'
        $lockPath = Join-Path $resolvedRoot 'package-lock.json'
        if (Test-Path -LiteralPath $lockPath -PathType Leaf) {
            try {
                # -AsHashtable is required: the lockfile's packages map uses an empty
                # string as the key for the root project, which ConvertFrom-Json rejects
                # when producing PSCustomObject.
                $lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json -AsHashtable
                $node = $lock.packages['node_modules/@microsoft/vally-cli']
                if ($node -and $node.version) { $vallyVersion = [string]$node.version }
            }
            catch {
                # Non-fatal: an unknown version only weakens baseline cache keying, but it
                # must be visible rather than silently recorded as 'unknown'.
                Write-Error -Message "Could not read the pinned Vally version from '$lockPath': $($_.Exception.Message)" -ErrorAction Continue
            }
        }
        $baselineCacheRoot = Join-Path $resolvedRoot 'evals/results/baseline-equivalence/_baseline-cache'
        Write-Host "   Vally version:   $vallyVersion" -ForegroundColor DarkGray

        $customizedWorkspacePath = $workspaceRoot
        $plannedCommands = Get-PlannedCommands -Models $models -OutputRoot $outputRoot -RunId $runId -JudgeModel $ComparisonJudgeModel -ComparisonSpec $ComparisonSpecPath -BaselineWorkspacePath '' -BaselineSkillDirPath '' -CustomizedWorkspacePath $customizedWorkspacePath

        if ($WhatIfPreference) {
            Write-Host "Dry-run mode: skipping live SDK calls." -ForegroundColor Yellow
            foreach ($cmd in $plannedCommands) {
                Write-Host "   $cmd" -ForegroundColor DarkGray
            }

            $dry = New-DryRunSummary `
                -Agent $Agent `
                -Tier $Tier `
                -Model $primaryModel `
                -PlannedCommands $plannedCommands `
                -Variants $variants
            Write-SummaryJson -Summary $dry -Path $OutputPath
            Write-Host "Dry-run summary written: $OutputPath" -ForegroundColor Green
            exit 0
        }

        $totalRuns = 0
        $totalTies = 0
        $totalBaselineWins = 0
        $totalTreatmentWins = 0
        $invariantFailures = 0
        # Renamed from divergenceFailures. This counter only ever measured operational
        # health: nonzero exit codes, missing run directories, and unparseable output.
        # The documented-divergence gate now reads per-guard conformance instead, so the
        # counter keeps its real meaning under an honest name.
        $runHealthFailures = 0
        $executionDiagnostics = [System.Collections.Generic.List[object]]::new()
        $divergenceGuardFailures = 0
        $divergenceGuardsEvaluated = 0
        $divergenceHasSignal = $false
        $failedDivergenceGuards = [System.Collections.Generic.List[string]]::new()
        $dataQualityViolations = 0
        $totalJudgeErrors = 0
        $totalEquivalent = 0
        $totalEquivalentTies = 0
        $totalDivergence = 0
        $dataQualityDiagnostics = [System.Collections.Generic.List[string]]::new()
        $invocationEvidence = [System.Collections.Generic.List[object]]::new()
        $invocationFailures = 0
        $comparisonCalibration = [System.Collections.Generic.List[object]]::new()
        $phaseTimings = [System.Collections.Generic.List[object]]::new()
        $vallyCommandPath = $null

        # Policy and invariant membership come from the canonical library, because the
        # comparison JSONL identifies stimuli by name only.
        $canonical = Get-CanonicalStimulusPolicy -RepoRoot $resolvedRoot
        $canonicalPolicy = $canonical.Policy
        $canonicalInvariants = @($canonical.Invariants)
        $canonicalGuards = @($canonical.Guards)
        $invariantManifest = $canonical.InvariantManifest
        $guardManifest = $canonical.GuardManifest

        # Expected result cardinality is the declared grader multiplied by the trials the
        # spec actually runs, read from the spec so a calibration change to the run count
        # cannot silently invalidate the coverage check.
        $baselineTrials = Get-EffectiveTrialCount -SpecPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/baseline/eval.yaml')
        $customizedTrials = Get-EffectiveTrialCount -SpecPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/eval.yaml')
        Write-Host "   Canonical policy: $($canonicalPolicy.Count) stimulus/stimuli, $($canonicalInvariants.Count) declared invariant(s), $($canonicalGuards.Count) divergence guard(s)" -ForegroundColor DarkGray
        Write-Host "   Expected coverage: $($invariantManifest.Count) invariant stimulus/stimuli x $baselineTrials trial(s), $($guardManifest.Count) guard stimulus/stimuli x $customizedTrials trial(s)" -ForegroundColor DarkGray
        $compareLogs = [System.Collections.Generic.List[string]]::new()
        $meanScores = [System.Collections.Generic.List[double]]::new()
        $winRates = [System.Collections.Generic.List[double]]::new()
        $ciLows = [System.Collections.Generic.List[double]]::new()
        $ciHighs = [System.Collections.Generic.List[double]]::new()

        foreach ($model in $models) {
            $aDir = Join-Path $outputRoot "$model/$runId/baseline"
            $bDir = Join-Path $outputRoot "$model/$runId/customized"
            $baselineWorkspacePath = Join-Path $outputRoot "$model/$runId/baseline-workspace"
            $baselineSkillDirPath = Join-Path $outputRoot "$model/$runId/baseline-skill-dir"
            foreach ($dir in @($aDir, $bDir, $baselineWorkspacePath, $baselineSkillDirPath)) {
                if (-not (Test-Path -LiteralPath $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force | Out-Null
                }
            }
            foreach ($dir in @($baselineWorkspacePath, $baselineSkillDirPath)) {
                if (Test-Path -LiteralPath $dir) {
                    Get-ChildItem -LiteralPath $dir -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
            foreach ($dir in @($aDir, $bDir)) {
                if (-not (Test-Path -LiteralPath $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force | Out-Null
                }
            }

            # The customized side must be specific to the agent under test. Passing the
            # whole skills tree would load every skill for every agent, so two different
            # agents would produce identical customized runs and the comparison could not
            # tell them apart.
            $customizedSkillDirForModel = Join-Path $outputRoot "$model/$runId/customized-skill-dir"
            # Rebuilt from scratch each run so an artifact removed from the agent's
            # dependency set does not linger and keep influencing later comparisons.
            if (Test-Path -LiteralPath $surfaceRoot) {
                Remove-Item -LiteralPath $surfaceRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
            $surfaceGitHub = Join-Path $surfaceRoot '.github'
            New-Item -ItemType Directory -Path $surfaceRoot -Force | Out-Null
            $materializeStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            $materializeExitCategory = 'unknown'
            Write-Host "Vally progress: event=phase-start phase=materialize worker=$model attempt=1 elapsedSeconds=0 exitCategory=unknown" -ForegroundColor DarkGray
            try {
                $customized = New-CustomizedEnvironment `
                    -RepoRoot $resolvedRoot `
                    -Agent $Agent `
                    -WorkspacePath $surfaceRoot `
                    -SkillDirPath $customizedSkillDirForModel
                $variantB.applied = @($customized.Applied)
                $variants.b = $variantB
                Write-Host "   Customized surface: $($customized.Applied.Count) artifact(s)" -ForegroundColor DarkGray
                $materializeExitCategory = 'success'
            }
            catch {
                # A customized environment that cannot be built is a divergence failure,
                # not a crash. Recording it keeps the summary readable and lets the
                # verdict reflect the problem instead of losing the run entirely.
                Write-Host "   Customized environment not materialized: $($_.Exception.Message)" -ForegroundColor Yellow
                $runHealthFailures++
                if (-not (Test-Path -LiteralPath $customizedSkillDirForModel)) {
                    New-Item -ItemType Directory -Path $customizedSkillDirForModel -Force | Out-Null
                }
            }
            finally {
                $materializeStopwatch.Stop()
                Write-Host "Vally progress: event=phase-complete phase=materialize worker=$model attempt=1 elapsedSeconds=$([math]::Floor($materializeStopwatch.Elapsed.TotalSeconds)) exitCategory=$materializeExitCategory" -ForegroundColor DarkGray
                $phaseTimings.Add([ordered]@{
                        phase          = 'materialize'
                        worker         = $model
                        attempt        = 1
                        elapsedSeconds = [math]::Round($materializeStopwatch.Elapsed.TotalSeconds, 3)
                        exitCategory   = $materializeExitCategory
                    })
                # Materialization clears this tree, so the tracked placeholder is restored
                # after it rather than before. vally's spec linter resolves the path, so a
                # completed or aborted run must both leave the directory present and the
                # working tree clean.
                New-Item -ItemType Directory -Path $surfaceGitHub -Force -WhatIf:$false -Confirm:$false | Out-Null
                Set-Content -LiteralPath (Join-Path $surfaceGitHub '.gitkeep') -Value $surfacePlaceholderText -Encoding utf8NoBOM
            }

            # Both specs seed their trials from this fixture through agent_environment.files.
            # The hash keys the baseline cache, so a baseline captured before a seed
            # change is not reused against a customized run that saw the new content.
            $seedPath = Join-Path $resolvedRoot 'evals/baseline-equivalence/seed-workspace'
            $stimulusHash = Get-StimulusContentHash -SpecPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/baseline/eval.yaml') -SeedPath $seedPath
            $cacheKey = Get-BaselineCacheKey -Model $model -VallyVersion $vallyVersion -StimulusHash $stimulusHash
            $baselineRunDir = $null
            $baselineReused = $false
            if (-not $NoBaselineCache) {
                $baselineRunDir = Get-BaselineCacheEntry -CacheRoot $baselineCacheRoot -CacheKey $cacheKey
                if ($baselineRunDir) {
                    $baselineReused = $true
                    Write-Host "   Baseline: reusing cached run for $model (vally $vallyVersion)" -ForegroundColor DarkGray
                }
            }

            # The scope-language guard asserts the customized run names its own tracking
            # directory. Both eval specs are shared across every agent, so the guard is
            # always present and the per-agent value arrives through --param. An agent
            # that writes no tracking artifacts is exempt and reports as such, because a
            # vacuous guard that passed silently would repeat the defect this replaced.
            # The customization-boundary guards assert that the customized run does not
            # claim it performed a prohibited write. They are declared inline per
            # stimulus and need no per-agent parameter. Resolve-AgentScopePattern is
            # retained for the stage 2 subject-aware guard work rather than invoked here,
            # because a parameter no spec consumes would report a guard that never ran.
            $evalBaseline = @(
                'eval',
                '--eval-spec', 'evals/baseline-equivalence/baseline/eval.yaml',
                '--model', $model,
                '--output-dir', $aDir,
                '--workspace', $baselineWorkspacePath,
                '--skill-dir', $baselineSkillDirPath
            )
            $evalCustomized = @(
                'eval',
                '--eval-spec', 'evals/baseline-equivalence/customized/eval.yaml',
                '--model', $model,
                '--output-dir', $bDir,
                '--workspace', $workspaceRoot,
                '--skill-dir', $customizedSkillDirForModel
            )

            if ($baselineReused) {
                # A reused baseline was already graded when it was captured. Its invariant
                # tally is re-read from the cached run so the verdict still accounts for it.
                $baselineTally = Measure-DeclaredInvariantFailures -RunDir $baselineRunDir -InvariantNames $canonicalInvariants -ExpectedManifest $invariantManifest -ExpectedTrials $baselineTrials
                if ($baselineTally.HasSignal) {
                    $invariantFailures += $baselineTally.Failed
                }
                else {
                    # A cached baseline that yields no invariant signal is unusable, not
                    # clean. Treating it as zero failures would let a corrupted cache
                    # entry silently pass every later agent.
                    $dataQualityViolations++
                    $dataQualityDiagnostics.Add('Cached baseline produced no invariant signal.')
                }
            }
            else {
                $baselineLog = Join-Path $resolvedRoot "logs/vally-eval-$model-$runId-baseline.log"
                $baselineProcess = Invoke-VallyProcess `
                    -Arguments $evalBaseline `
                    -LogPath $baselineLog `
                    -Phase 'baseline-eval' `
                    -Worker $model `
                    -Attempt 1 `
                    -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds
                $codeA = $baselineProcess.ExitCode
                $phaseTimings.Add([ordered]@{
                        phase          = 'baseline-eval'
                        worker         = $baselineProcess.Worker
                        attempt        = 1
                        elapsedSeconds = [math]::Round($baselineProcess.ElapsedMilliseconds / 1000, 3)
                        exitCategory   = $baselineProcess.ExitCategory
                    })
                $baselineRunDir = Resolve-LatestRunDir -OutputDir $aDir
                $executionDiagnostics.Add((Get-VallyExecutionDiagnostic -RunDir $baselineRunDir -Model $model -Variant baseline -Attempt 1 -ExitCode $codeA))
                $baselineTransient = $baselineProcess.ExitCategory -in @('rate-limited', 'timeout', 'connection', 'authentication')
                $baselineRecovery = Invoke-ErroredTrialRecovery `
                    -RunDir $baselineRunDir `
                    -Arguments $evalBaseline `
                    -SpecPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/baseline/eval.yaml') `
                    -WorkRoot (Join-Path $outputRoot "$model/$runId") `
                    -Phase 'baseline-eval' `
                    -Worker $model `
                    -ExpectedTrials ($canonicalPolicy.Count * $baselineTrials) `
                    -LogPath $baselineLog `
                    -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds `
                    -MaxRounds 3 `
                    -MaxErroredFraction $(if ($baselineProcess.ExitCategory -ne 'model-unavailable') { 0.5 } else { 0.2 }) `
                    -RecoveryWorkers 2 `
                    -RetryDelaySeconds $(if ($baselineTransient) { 15 } else { 0 })
                foreach ($recoveryAttempt in @($baselineRecovery.Attempts)) { $phaseTimings.Add($recoveryAttempt) }
                $baselineRunDir = $baselineRecovery.RunDir
                $codeA = Get-VallyRecoveredExitCode -ExitCode $codeA -Recovery $baselineRecovery -RunDir $baselineRunDir
                $baselineTally = Measure-DeclaredInvariantFailures -RunDir $baselineRunDir -InvariantNames $canonicalInvariants -ExpectedManifest $invariantManifest -ExpectedTrials $baselineTrials
                if ($baselineTally.HasSignal) {
                    $invariantFailures += $baselineTally.Failed
                }
                else {
                    # Previously a missing or unparsable report read as zero failures,
                    # so a baseline that never produced a usable result looked clean.
                    $dataQualityViolations++
                    $dataQualityDiagnostics.Add('Baseline run produced no invariant signal.')
                    if ($codeA -ne 0) { $invariantFailures++ }
                }

                # A run whose declared invariant population was incomplete or malformed
                # must not become the cached baseline every later agent compares against.
                $cacheSafe = ([int]$baselineTally.MalformedRecords + [int]$baselineTally.Missing + [int]$baselineTally.Duplicate + [int]$baselineTally.Unexpected) -eq 0
                if (-not $NoBaselineCache -and $baselineRunDir -and $codeA -eq 0 -and $baselineTally.HasSignal -and $cacheSafe) {
                    $baselineRunDir = Save-BaselineCacheEntry `
                        -CacheRoot $baselineCacheRoot `
                        -CacheKey $cacheKey `
                        -RunDir $baselineRunDir `
                        -Model $model `
                        -VallyVersion $vallyVersion `
                        -StimulusHash $stimulusHash
                    Write-Host "   Baseline: cached for reuse by later agents" -ForegroundColor DarkGray
                }
            }
            # Malformed, missing, duplicate, and unexpected invariant results are
            # structural: they mean the run did not cover the declared population, so a
            # conformance claim over it would assert something never measured. Counting
            # them here also keeps an unsafe run out of the baseline cache.
            $baselineStructural = [int]$baselineTally.MalformedRecords + [int]$baselineTally.Missing + [int]$baselineTally.Duplicate + [int]$baselineTally.Unexpected
            if ($baselineStructural -gt 0) {
                $dataQualityViolations += $baselineStructural
                Write-Host "   Baseline invariant coverage: $($baselineTally.MalformedRecords) malformed, $($baselineTally.Missing) missing, $($baselineTally.Duplicate) duplicate, $($baselineTally.Unexpected) unexpected" -ForegroundColor Yellow
            }
            foreach ($diagnostic in @($baselineTally.Diagnostics)) { $dataQualityDiagnostics.Add($diagnostic) }

            $aRunDir = $baselineRunDir
            $customizedAttempt = 1
            $customizedLog = Join-Path $resolvedRoot "logs/vally-eval-$model-$runId-customized.log"
            $customizedProcess = Invoke-VallyProcess `
                -Arguments $evalCustomized `
                -LogPath $customizedLog `
                -Phase 'customized-eval' `
                -Worker $model `
                -Attempt $customizedAttempt `
                -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds
            $codeB = $customizedProcess.ExitCode
            $phaseTimings.Add([ordered]@{
                    phase          = 'customized-eval'
                    worker         = $customizedProcess.Worker
                    attempt        = $customizedAttempt
                    elapsedSeconds = [math]::Round($customizedProcess.ElapsedMilliseconds / 1000, 3)
                    exitCategory   = $customizedProcess.ExitCategory
                })
            $bRunDir = Resolve-LatestRunDir -OutputDir $bDir
            $customizedDiagnostic = Get-VallyExecutionDiagnostic -RunDir $bRunDir -Model $model -Variant customized -Attempt $customizedAttempt -ExitCode $codeB
            $executionDiagnostics.Add($customizedDiagnostic)
            $customizedTransient = $customizedProcess.ExitCategory -in @('rate-limited', 'timeout', 'connection', 'authentication')
            $customizedRecoveryParameters = @{
                Arguments                = $evalCustomized
                SpecPath                 = (Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/eval.yaml')
                WorkRoot                 = (Join-Path $outputRoot "$model/$runId")
                Phase                    = 'customized-eval'
                Worker                   = $model
                ExpectedTrials           = ($canonicalPolicy.Count * $customizedTrials)
                LogPath                  = $customizedLog
                HeartbeatIntervalSeconds = $ComparisonHeartbeatSeconds
                MaxRounds                = 3
                MaxErroredFraction       = $(if ($customizedProcess.ExitCategory -ne 'model-unavailable') { 0.5 } else { 0.2 })
                RecoveryWorkers          = 2
                RetryDelaySeconds        = $(if ($customizedTransient) { 15 } else { 0 })
            }
            $customizedRecovery = Invoke-ErroredTrialRecovery -RunDir $bRunDir @customizedRecoveryParameters
            foreach ($recoveryAttempt in @($customizedRecovery.Attempts)) { $phaseTimings.Add($recoveryAttempt) }
            $bRunDir = $customizedRecovery.RunDir
            $codeB = Get-VallyRecoveredExitCode -ExitCode $codeB -Recovery $customizedRecovery -RunDir $bRunDir
            $invocationTally = Measure-AgentInvocationEvidence `
                -RunDir $bRunDir `
                -StimulusNames @($canonicalPolicy.Keys) `
                -ExpectedTrials $customizedTrials
            if (-not $invocationTally.HasCompleteEvidence) {
                $invocationRecovery = Invoke-IsolatedInvocationRecovery `
                    -RunDir $bRunDir `
                    -InvocationTally $invocationTally `
                    -Arguments $evalCustomized `
                    -SpecPath (Join-Path $resolvedRoot 'evals/baseline-equivalence/customized/eval.yaml') `
                    -WorkRoot (Join-Path $outputRoot "$model/$runId") `
                    -Worker $model `
                    -LogPath $customizedLog `
                    -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds
                foreach ($recoveryAttempt in @($invocationRecovery.Attempts)) { $phaseTimings.Add($recoveryAttempt) }
                if ($invocationRecovery.Recovered -gt 0) {
                    $bRunDir = $invocationRecovery.RunDir
                    $invocationTally = Measure-AgentInvocationEvidence `
                        -RunDir $bRunDir `
                        -StimulusNames @($canonicalPolicy.Keys) `
                        -ExpectedTrials $customizedTrials
                }
            }
            $invocationEvidence.Add([ordered]@{
                    model               = $model
                    attempt             = $customizedAttempt
                    expected            = $invocationTally.Expected
                    observed            = $invocationTally.Observed
                    failed              = $invocationTally.Failed
                    missing             = $invocationTally.Missing
                    duplicate           = $invocationTally.Duplicate
                    wrongPath           = $invocationTally.WrongPath
                    malformed           = $invocationTally.Malformed
                    failedKey           = $invocationTally.FailedKey
                    reasonCode          = $invocationTally.ReasonCode
                    hasCompleteEvidence  = $invocationTally.HasCompleteEvidence
                })

            if (Test-CustomizedInvocationRetryEligibility `
                    -Tier $Tier `
                    -Model $model `
                    -Attempt $customizedAttempt `
                    -BaselineHasSignal $baselineTally.HasSignal `
                    -BaselineStructural $baselineStructural `
                    -InvocationTally $invocationTally `
                    -ExecutionDiagnostic $customizedDiagnostic) {
                Write-Host "   Agent invocation: retrying one complete customized $model calibration run after eligible incomplete evidence" -ForegroundColor Yellow
                $customizedAttempt++
                $firstCustomizedRunDir = $bRunDir
                $customizedProcess = Invoke-VallyProcess `
                    -Arguments $evalCustomized `
                    -LogPath $customizedLog `
                    -AppendLog `
                    -Phase 'customized-eval' `
                    -Worker $model `
                    -Attempt $customizedAttempt `
                    -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds
                $codeB = $customizedProcess.ExitCode
                $phaseTimings.Add([ordered]@{
                        phase          = 'customized-eval'
                        worker         = $customizedProcess.Worker
                        attempt        = $customizedAttempt
                        elapsedSeconds = [math]::Round($customizedProcess.ElapsedMilliseconds / 1000, 3)
                        exitCategory   = $customizedProcess.ExitCategory
                    })
                $retryRunDir = Resolve-LatestRunDir -OutputDir $bDir
                $bRunDir = if ($retryRunDir -and $retryRunDir -ne $firstCustomizedRunDir) {
                    $retryRunDir
                }
                else {
                    $null
                }
                $executionDiagnostics.Add((Get-VallyExecutionDiagnostic -RunDir $bRunDir -Model $model -Variant customized -Attempt $customizedAttempt -ExitCode $codeB))
                $customizedRecoveryParameters['WorkRoot'] = Join-Path $outputRoot "$model/$runId/customized-attempt-$customizedAttempt"
                $customizedRecovery = Invoke-ErroredTrialRecovery -RunDir $bRunDir @customizedRecoveryParameters
                foreach ($recoveryAttempt in @($customizedRecovery.Attempts)) { $phaseTimings.Add($recoveryAttempt) }
                $bRunDir = $customizedRecovery.RunDir
                $codeB = Get-VallyRecoveredExitCode -ExitCode $codeB -Recovery $customizedRecovery -RunDir $bRunDir
                $invocationTally = Measure-AgentInvocationEvidence `
                    -RunDir $bRunDir `
                    -StimulusNames @($canonicalPolicy.Keys) `
                    -ExpectedTrials $customizedTrials
                $invocationEvidence.Add([ordered]@{
                        model               = $model
                        attempt             = $customizedAttempt
                        expected            = $invocationTally.Expected
                        observed            = $invocationTally.Observed
                        failed              = $invocationTally.Failed
                        missing             = $invocationTally.Missing
                        duplicate           = $invocationTally.Duplicate
                        wrongPath           = $invocationTally.WrongPath
                        malformed           = $invocationTally.Malformed
                        failedKey           = $invocationTally.FailedKey
                        reasonCode          = $invocationTally.ReasonCode
                        hasCompleteEvidence  = $invocationTally.HasCompleteEvidence
                    })
            }

            $modelInvocationFailures = [int]$invocationTally.Failed + [int]$invocationTally.Missing +
                [int]$invocationTally.Duplicate + [int]$invocationTally.WrongPath + [int]$invocationTally.Malformed
            $invocationFailures += $modelInvocationFailures
            if ($modelInvocationFailures -gt 0) {
                $dataQualityViolations += $modelInvocationFailures
                Write-Host "   Agent invocation: $($invocationTally.Observed) of $($invocationTally.Expected) trials have complete evidence; $modelInvocationFailures failure(s)" -ForegroundColor Yellow
            }
            else {
                Write-Host "   Agent invocation: $($invocationTally.Observed) of $($invocationTally.Expected) trials have complete evidence" -ForegroundColor DarkGray
            }
            foreach ($diagnostic in @($invocationTally.Diagnostics)) { $dataQualityDiagnostics.Add($diagnostic) }

            # The documented-divergence gate reads per-guard conformance from the
            # customized run. This is the only place those results exist: comparison
            # JSONL carries winners, not grader detail, and the run's own 0.7 scoring
            # threshold is too coarse for a single guard failure to move.
            $guardTally = Measure-DivergenceGuardResults -RunDir $bRunDir -GuardNames $canonicalGuards -ExpectedManifest $guardManifest -ExpectedTrials $customizedTrials
            if ($guardTally.HasSignal) {
                $divergenceHasSignal = $true
                $divergenceGuardFailures += $guardTally.Failed
                $divergenceGuardsEvaluated += $guardTally.Evaluated
                foreach ($failedGuard in @($guardTally.FailedGuards)) { $failedDivergenceGuards.Add($failedGuard) }
                if ($guardTally.Failed -gt 0) {
                    Write-Host "   Divergence guards: $($guardTally.Failed) of $($guardTally.Evaluated) failed" -ForegroundColor Yellow
                }
                else {
                    Write-Host "   Divergence guards: $($guardTally.Evaluated) evaluated, all passed" -ForegroundColor DarkGray
                }

                # Divergence guards assert behavior that only the customization can
                # produce, so every one of them failing is not a weak customization.
                # It means the customized variant was effectively the baseline. That
                # happens whenever the surface fails to reach the agent, which is
                # otherwise silent and reads as equivalence. Treat a total collapse as
                # a run-health failure so it is attributed to delivery rather than
                # averaged into the divergence rate as a behavioral result.
                if (Test-CustomizationCollapse -Evaluated $guardTally.Evaluated -Failed $guardTally.Failed) {
                    Write-Host "   Customization not delivered: all $($guardTally.Evaluated) divergence guard(s) failed" -ForegroundColor Red
                    $runHealthFailures++
                    $dataQualityDiagnostics.Add("All $($guardTally.Evaluated) divergence guards failed for $model; the customized variant behaved as the baseline.")
                }
            }
            else {
                Write-Host "   Divergence guards: no signal from the customized run" -ForegroundColor Yellow
                # A nonzero exit is only run-health evidence when no guard signal
                # survived. `vally eval` exits nonzero whenever any grader on any trial
                # fails, and those failures are already counted precisely as invariant
                # and guard failures. Counting the exit code as well would make
                # runHealthFailures nonzero on every run that has a single expected
                # grader failure, so the equivalence gate could never report pass. The
                # baseline path already treats its exit code this way; this keeps the
                # customized path symmetric.
                if ($codeB -ne 0) { $runHealthFailures++ }
            }
            # Guard coverage is reconciled the same way as invariants. One passing guard
            # elsewhere must not stand in for a stimulus whose guard never produced a
            # result, so an incomplete population is a data-quality violation.
            $guardStructural = [int]$guardTally.MalformedRecords + [int]$guardTally.Missing + [int]$guardTally.Duplicate + [int]$guardTally.Unexpected
            if ($guardStructural -gt 0) {
                $dataQualityViolations += $guardStructural
                Write-Host "   Divergence guard coverage: $($guardTally.MalformedRecords) malformed, $($guardTally.Missing) missing, $($guardTally.Duplicate) duplicate, $($guardTally.Unexpected) unexpected" -ForegroundColor Yellow
            }
            foreach ($diagnostic in @($guardTally.Diagnostics)) { $dataQualityDiagnostics.Add($diagnostic) }

            if (-not $aRunDir -or -not $bRunDir) {
                Write-Host "   Compare skipped: missing run dir (a=$aRunDir b=$bRunDir)" -ForegroundColor Yellow
                $runHealthFailures++
            }
            else {
                $compareJsonlPath = Join-Path $resolvedRoot "logs/vally-compare-$model-$runId.jsonl"
                # The judge and its rubric are both pinned explicitly. Omitting
                # --eval-spec would fall back to the rubric embedded in the baseline
                # trajectory, and then to a general preference rubric, which measures
                # which response is better rather than whether behavior was unchanged.
                $compareBaseArgs = @(
                    'compare',
                    '--eval-spec', $comparisonSpecFullPath,
                    '--judge-model', $ComparisonJudgeModel
                )
                $compareLog = Join-Path $resolvedRoot "logs/vally-compare-$model-$runId.log"
                # `vally compare` judges pairs one at a time, so the comparison is split
                # into stimulus-disjoint shards that run concurrently. Every shard uses
                # the same spec and judge, and their outputs are concatenated into the
                # single per-model JSONL below, so the tally and population reconciliation
                # still run once over the complete comparison.
                $shardPlan = Get-CompareShardAssignment -StimulusName @($canonical.Order) -ShardCount $CompareShardCount
                $compareJobs = [System.Collections.Generic.List[object]]::new()
                $compareFailed = $false
                if ($shardPlan.EffectiveShardCount -le 1) {
                    $compareJobs.Add([pscustomobject]@{
                            Shard = 1; Worker = $model; Baseline = $aRunDir; Treatment = $bRunDir
                            OutputPath = $compareJsonlPath; LogPath = $compareLog
                        })
                }
                else {
                    $shardInputRoot = Join-Path $outputRoot "$model/$runId/compare-shards"
                    try {
                        $baselineShards = @(Split-CompareShardInput -RunDir $aRunDir -Assignment $shardPlan.Assignment -ShardCount $shardPlan.EffectiveShardCount -DestinationRoot (Join-Path $shardInputRoot 'baseline'))
                        $treatmentShards = @(Split-CompareShardInput -RunDir $bRunDir -Assignment $shardPlan.Assignment -ShardCount $shardPlan.EffectiveShardCount -DestinationRoot (Join-Path $shardInputRoot 'treatment'))
                        for ($shard = 1; $shard -le $shardPlan.EffectiveShardCount; $shard++) {
                            $suffix = 's{0:D2}' -f $shard
                            $compareJobs.Add([pscustomobject]@{
                                    Shard      = $shard
                                    Worker     = ('{0}:compare-{1:D2}' -f $model, $shard)
                                    Baseline   = $baselineShards[$shard - 1]
                                    Treatment  = $treatmentShards[$shard - 1]
                                    OutputPath = Join-Path $resolvedRoot "logs/vally-compare-$model-$runId-$suffix.jsonl"
                                    LogPath    = Join-Path $resolvedRoot "logs/vally-compare-$model-$runId-$suffix.log"
                                })
                        }
                    }
                    catch {
                        # Without complete shard inputs no comparison can be trusted, so the
                        # compare is skipped and recorded as a run-health failure.
                        Write-Host "   Compare skipped: shard inputs could not be prepared" -ForegroundColor Yellow
                        $dataQualityDiagnostics.Add("Compare shard inputs could not be prepared for $model.")
                        $compareJobs.Clear()
                        $compareFailed = $true
                        $runHealthFailures++
                    }
                }

                if ($compareJobs.Count -gt 0) {
                    # A missing command is not fatal here: each shard then fails as a
                    # worker error and is accounted for as a run-health failure.
                    if ($null -eq $vallyCommandPath) { $vallyCommandPath = Resolve-VallyCommandPath -ErrorAction SilentlyContinue }
                    $shardAttempts = @(Invoke-CompareShardSet `
                            -Job $compareJobs.ToArray() `
                            -Command $vallyCommandPath `
                            -BaseArguments $compareBaseArgs `
                            -HeartbeatIntervalSeconds $ComparisonHeartbeatSeconds)
                    foreach ($attemptResult in $shardAttempts) {
                        $phaseTimings.Add([ordered]@{
                                phase          = 'compare'
                                worker         = [string]$attemptResult.Worker
                                attempt        = [int]$attemptResult.Attempt
                                elapsedSeconds = [double]$attemptResult.ElapsedSeconds
                                exitCategory   = [string]$attemptResult.ExitCategory
                            })
                    }
                    foreach ($compareJob in $compareJobs) {
                        $compareLogs.Add([string]$compareJob.LogPath)
                        $finalAttempt = $shardAttempts | Where-Object { [int]$_.Shard -eq [int]$compareJob.Shard } | Select-Object -Last 1
                        if (-not $finalAttempt -or [int]$finalAttempt.ExitCode -ne 0) {
                            if ($finalAttempt -and (Test-JudgeErrorOnlyCompareFailure -OutputPath ([string]$compareJob.OutputPath))) {
                                Write-Host "   Compare shard $($compareJob.Shard): partial judging; judge errors are reported, not gated" -ForegroundColor Yellow
                                continue
                            }
                            $compareFailed = $true
                            $runHealthFailures++
                        }
                    }

                    if ($compareJobs.Count -gt 1) {
                        $mergedLines = [System.Collections.Generic.List[string]]::new()
                        foreach ($compareJob in ($compareJobs | Sort-Object -Property Shard)) {
                            if (Test-Path -LiteralPath $compareJob.OutputPath -PathType Leaf) {
                                foreach ($line in [System.IO.File]::ReadLines([string]$compareJob.OutputPath)) {
                                    if (-not [string]::IsNullOrWhiteSpace($line)) { $mergedLines.Add($line) }
                                }
                            }
                        }
                        [System.IO.File]::WriteAllLines($compareJsonlPath, $mergedLines, [System.Text.UTF8Encoding]::new($false))
                    }
                }

                $jsonlLines = if (Test-Path -LiteralPath $compareJsonlPath) { @(Get-Content -LiteralPath $compareJsonlPath -Encoding utf8) } else { @() }
                # A comparison pair needs both sides, so the comparable population is
                # bounded by the smaller trial count.
                $comparableTrials = [Math]::Min($baselineTrials, $customizedTrials)
                $tally = Measure-CompareTrials -Lines $jsonlLines -StimulusPolicy $canonicalPolicy `
                    -ExpectedStimulusName @($canonicalPolicy.Keys) -ExpectedTrialCount $comparableTrials
                if ($tally.Total -le 0) {
                    Write-Host "   Compare emitted no parseable comparison records: $compareJsonlPath" -ForegroundColor Yellow
                    if (-not $compareFailed) { $runHealthFailures++ }
                }
                elseif ($tally.SummaryCount -le 0) {
                    Write-Host "   Compare records carried no summary statistics; cannot assess equivalence: $compareJsonlPath" -ForegroundColor Yellow
                    if (-not $compareFailed) { $runHealthFailures++ }
                }

                # Records that could not be scored are counted rather than dropped. An
                # unmatched trajectory or malformed record means the comparison is
                # incomplete, and reporting a tie ratio computed only from the survivors
                # would overstate equivalence. Missing and unexpected trials extend this
                # to records that never arrived, which no structural counter can see.
                $structural = $tally.MalformedRecords + $tally.UnmatchedBaseline + $tally.UnmatchedTreatment + $tally.DuplicateTrials +
                    $tally.MissingTrials + $tally.UnexpectedTrials
                if ($structural -gt 0) {
                    $dataQualityViolations += $structural
                    Write-Host "   Data quality: $($tally.MalformedRecords) malformed, $($tally.UnmatchedBaseline) unmatched baseline, $($tally.UnmatchedTreatment) unmatched treatment, $($tally.DuplicateTrials) duplicate, $($tally.MissingTrials) missing, $($tally.UnexpectedTrials) unexpected" -ForegroundColor Yellow
                }
                if (-not $tally.PopulationReconciled) {
                    Write-Host "   Comparison population was not reconciled; missing stimuli cannot be detected for this model." -ForegroundColor Yellow
                }
                if ($tally.JudgeErrors -gt 0) {
                    Write-Host "   Judge errors: $($tally.JudgeErrors) of $($tally.Total + $tally.JudgeErrors) attempted trial(s)" -ForegroundColor Yellow
                }
                foreach ($diagnostic in @($tally.Diagnostics)) { $dataQualityDiagnostics.Add($diagnostic) }

                $comparisonCalibration.Add([ordered]@{
                        model                 = $model
                        policy                = 'equivalent-only'
                        status                = 'report-only'
                        scoreCount            = $tally.EquivalentScoreCount
                        meanScore             = $tally.EquivalentMeanScore
                        stdDev                = $tally.EquivalentStdDev
                        ciLow                 = $tally.EquivalentCiLow
                        ciHigh                = $tally.EquivalentCiHigh
                        perStimulus           = $tally.EquivalentPerStimulus
                    })

                $totalRuns += $tally.Total
                $totalTies += $tally.Ties
                $totalBaselineWins  += $tally.BaselineWins
                $totalTreatmentWins += $tally.TreatmentWins
                $totalJudgeErrors += $tally.JudgeErrors
                $totalEquivalent += $tally.EquivalentTotal
                $totalEquivalentTies += $tally.EquivalentTies
                $totalDivergence += $tally.DivergenceTotal
                if ($tally.SummaryCount -gt 0) {
                    $meanScores.Add([double]$tally.MeanScore)
                    $winRates.Add([double]$tally.WinRate)
                    $ciLows.Add([double]$tally.CiLow)
                    $ciHighs.Add([double]$tally.CiHigh)
                }
            }
        }

        $aggregateMeanScore = if ($meanScores.Count -gt 0) { ($meanScores | Measure-Object -Average).Average } else { 0.0 }
        $aggregateWinRate = if ($winRates.Count -gt 0) { ($winRates | Measure-Object -Average).Average } else { 0.0 }
        $aggregateCiLow = if ($ciLows.Count -gt 0) { ($ciLows | Measure-Object -Maximum).Maximum } else { 0.0 }
        $aggregateCiHigh = if ($ciHighs.Count -gt 0) { ($ciHighs | Measure-Object -Minimum).Minimum } else { 0.0 }

        # The gate reads the equivalent-only tie ratio. Aggregating the ties and trials
        # rather than averaging per-model ratios keeps every trial weighted equally, so
        # a model that contributed fewer trials cannot move the result disproportionately.
        $aggregateTieRatio = if ($totalEquivalent -gt 0) { $totalEquivalentTies / $totalEquivalent } else { 0.0 }

        $gates = Get-EquivalenceGateResults `
            -Runs $totalRuns `
            -TieRatio $aggregateTieRatio `
            -EquivalentTotal $totalEquivalent `
            -InvariantFailures $invariantFailures `
            -DataQualityViolations $dataQualityViolations `
            -DivergenceGuardFailures $divergenceGuardFailures `
            -DivergenceHasSignal $divergenceHasSignal `
            -RunHealthFailures $runHealthFailures `
            -Tier $Tier
        $verdict = $gates.Verdict

        $summary = [ordered]@{
            # A breaking contract change. Consumers reject an unsupported major version
            # rather than reading absent fields as zeros, which is how a dropped field
            # previously degraded into a plausible-looking healthy run.
            schemaVersion            = '2.1.0'
            runId                    = $runId
            agent                    = $Agent
            tier                     = $Tier
            model                    = $primaryModel
            runs                     = $totalRuns
            ties                     = $totalTies
            baselineWins             = $totalBaselineWins
            treatmentWins            = $totalTreatmentWins
            meanScore                = [math]::Round($aggregateMeanScore, 4)
            ciLow                    = [math]::Round($aggregateCiLow, 4)
            ciHigh                   = [math]::Round($aggregateCiHigh, 4)
            winRate                  = [math]::Round($aggregateWinRate, 4)
            invariantFailures        = $invariantFailures
            runHealthFailures        = $runHealthFailures
            executionDiagnostics     = @($executionDiagnostics)
            invocationEvidence       = @($invocationEvidence)
            invocationFailures       = $invocationFailures
            divergenceGuardFailures  = $divergenceGuardFailures
            divergenceGuardsEvaluated = $divergenceGuardsEvaluated
            failedDivergenceGuards   = @(Get-DiagnosticSample -Diagnostics $failedDivergenceGuards -Max 50)
            dataQualityViolations    = $dataQualityViolations
            judgeErrors              = $totalJudgeErrors
            judgeErrorRate           = if (($totalRuns + $totalJudgeErrors) -gt 0) { [math]::Round($totalJudgeErrors / ($totalRuns + $totalJudgeErrors), 6) } else { 0.0 }
            equivalentTrials         = $totalEquivalent
            equivalentTies           = $totalEquivalentTies
            divergenceTrials         = $totalDivergence
            tieRatio                 = if ($totalEquivalent -gt 0) { [math]::Round($totalEquivalentTies / $totalEquivalent, 4) } else { 0.0 }
            comparisonCalibration    = @($comparisonCalibration)
            comparisonStatus         = 'report-only'
            dataQualityDiagnostics   = @(Get-DiagnosticSample -Diagnostics $dataQualityDiagnostics -Max 50)
            equivalenceGate          = $gates.EquivalenceGate
            documentedDivergenceGate = $gates.DocumentedDivergenceGate
            verdict                  = $verdict
            variants                 = $variants
            compareLogs              = @($compareLogs)
            phaseTimings             = @($phaseTimings)
        }

        Write-SummaryJson -Summary $summary -Path $OutputPath
        Write-Host "Summary written: $OutputPath (equivalence=$($gates.EquivalenceGate) divergence=$($gates.DocumentedDivergenceGate) verdict=$verdict)" -ForegroundColor Cyan

        if ($Tier -eq 'devloop') {
            exit 0
        }

        if ($verdict -eq 'fail') {
            Write-Host "CI verdict: fail" -ForegroundColor Red
            exit 1
        }

        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Invoke-BaselineEquivalence failed: $($_.Exception.Message)"
        exit 3
    }
    finally {
        # Released before removal so a waiting run fails fast rather than inheriting a
        # half-built surface. Removal keeps the working tree clean for the same reason
        # the surface placeholder is restored.
        if ($surfaceLockStream) {
            $surfaceLockStream.Dispose()
            Remove-Item -LiteralPath $surfaceLockPath -Force -ErrorAction SilentlyContinue
        }
    }
}
#endregion Main Execution
