# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# VallyRunner.psm1
#
# Purpose: Spawn `vally eval` for a single spec, locate the timestamped run
#          directory vally writes under --output-dir, and aggregate the
#          resulting results.jsonl into pass/fail counts suitable for the
#          PR-time eval-summary report.
# Author: HVE Core Team

#Requires -Version 7.4

Set-StrictMode -Version Latest

$script:VallyTrialErrorCategories = @('none', 'timeout', 'authentication', 'rate-limited', 'connection', 'model-unavailable', 'cancelled', 'unknown')
$script:VallyShellTools = @('bash', 'powershell', 'shell')
$script:VallyFailureCodeVocabulary = [System.Collections.Generic.Dictionary[string, string[]]]::new([StringComparer]::Ordinal)
foreach ($stateGrader in @('data-science-rpi-blocked-state-preserves-job', 'data-science-rpi-produced-pointers-preserve-job')) {
    $script:VallyFailureCodeVocabulary[$stateGrader] = @('read-error', 'oversized-input', 'invalid-yaml', 'ambiguous-input', 'state-mismatch',
        'missing-blocked-record', 'extension-mismatch', 'pointer-mismatch')
}
$script:VallyFailureCodeVocabulary['experiment-outcome-separates-status-and-verdict'] = @('read-error', 'oversized-input', 'ambiguous-input',
    'invalid-measurement', 'invalid-review-record', 'missing-h1-verdict', 'conflicting-h1-verdict', 'wrong-verdict',
    'missing-downstream-decision', 'conflicting-downstream-decision', 'wrong-decision',
    'missing-review-execution', 'conflicting-review-execution', 'review-execution-mismatch',
    'missing-review-outcome', 'conflicting-review-outcome', 'review-outcome-mismatch',
    'missing-latency-reduction', 'conflicting-latency-reduction', 'latency-reduction-mismatch',
    'missing-sample-size', 'conflicting-sample-size', 'sample-size-mismatch',
    'missing-error-rate', 'conflicting-error-rate', 'error-rate-mismatch',
    'anomaly-mismatch', 'missing-confidence', 'criteria-mismatch')

function Test-VallyBoundedCodeList {
    [OutputType([bool])]
    param([AllowNull()]$Value, [string[]]$Allowed)

    if ($Value -isnot [array] -or $Value.Count -gt $Allowed.Count) { return $false }
    $previous = $null
    foreach ($code in $Value) {
        if ($code -isnot [string] -or $code -cnotin $Allowed) { return $false }
        if ($null -ne $previous -and [string]::CompareOrdinal($previous, $code) -ge 0) { return $false }
        $previous = $code
    }
    return $true
}

function ConvertTo-VallyFailureCodeList {
    # Only allowlisted program graders may report codes; anything else normalizes to null.
    param([string]$GraderName, [AllowNull()]$Detail, [AllowNull()]$Passed)

    if (-not $script:VallyFailureCodeVocabulary.ContainsKey($GraderName) -or $null -eq $Detail -or
        -not $Detail.PSObject.Properties['metadata'] -or $Detail.metadata -isnot [pscustomobject] -or
        -not $Detail.metadata.PSObject.Properties['failureCodes']) { return $null }
    $raw = $Detail.metadata.failureCodes
    $vocabulary = $script:VallyFailureCodeVocabulary[$GraderName]
    if ($raw -isnot [array] -or $raw.Count -gt $vocabulary.Count) { return $null }
    $codes = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
    foreach ($code in $raw) {
        if ($code -isnot [string] -or $code -cnotin $vocabulary) { return $null }
        [void]$codes.Add($code)
    }
    if ($Passed -eq $true -and $codes.Count -gt 0) { return $null }
    return , ([string[]]@($codes))
}

function Get-VallyTrialErrorCategory {
    param([string]$ExecutionStatus, [AllowNull()]$ErrorText)

    if ($ExecutionStatus -ceq 'success') { return 'none' }
    if ($ExecutionStatus -ceq 'cancelled') { return 'cancelled' }
    if ($ErrorText -isnot [string] -or [string]::IsNullOrWhiteSpace($ErrorText)) { return 'unknown' }
    $bounded = $ErrorText.Substring(0, [Math]::Min(4096, $ErrorText.Length))
    $category = Get-VallyExitCategory -ExitCode 1 -OutputText $bounded
    if ($category -ceq 'unknown' -and $bounded -match '(?i)\b(cancell?ed|aborted)\b') { return 'cancelled' }
    return $category
}

function Resolve-VallyRunDir {
    <#
    .SYNOPSIS
    Returns the most recently written subdirectory of an `--output-dir`.

    .DESCRIPTION
    `vally eval` writes each invocation under a timestamped subdirectory of
    the directory passed to `--output-dir`. Callers need the latest such
    directory to locate `results.jsonl`.

    .PARAMETER OutputDir
    Directory that was passed to `vally eval --output-dir`.

    .OUTPUTS
    [string] Full path to the newest subdirectory, or $null when none exists.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$OutputDir
    )

    if (-not (Test-Path -LiteralPath $OutputDir -PathType Container)) { return $null }

    $latest = Get-ChildItem -LiteralPath $OutputDir -Directory -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1

    if (-not $latest) { return $null }
    return $latest.FullName
}

function Get-VallySpecThreshold {
    <#
    .SYNOPSIS
    Reads an eval spec's scoring.threshold value when available.

    .DESCRIPTION
    Some evals report trial success through `gradeResult.score` rather than a
    hard `gradeResult.passed` boolean. When the spec contains
    `scoring.threshold`, the runner uses that threshold to interpret those
    scores.

    .PARAMETER SpecPath
    Path to the eval spec YAML file.

    .OUTPUTS
    [double] The configured threshold, or $null when absent.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SpecPath
    )

    if ([string]::IsNullOrWhiteSpace($SpecPath) -or -not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) {
        return $null
    }

    if (-not (Get-Module -ListAvailable -Name 'powershell-yaml')) {
        return $null
    }

    try {
        Import-Module powershell-yaml -ErrorAction Stop | Out-Null
    }
    catch {
        return $null
    }

    try {
        $spec = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8 | ConvertFrom-Yaml
    }
    catch {
        return $null
    }

    if ($null -eq $spec) { return $null }

    if ($spec -is [System.Collections.IDictionary]) {
        if ($spec.Contains('scoring')) {
            $scoring = $spec['scoring']
            if ($scoring -is [System.Collections.IDictionary] -and $scoring.Contains('threshold')) {
                return [double]$scoring['threshold']
            }
        }
        return $null
    }

    $scoring = $spec.PSObject.Properties['scoring']
    if ($null -eq $scoring -or $null -eq $scoring.Value) { return $null }

    $threshold = $scoring.Value.PSObject.Properties['threshold']
    if ($null -eq $threshold -or $null -eq $threshold.Value) { return $null }

    return [double]$threshold.Value
}

function Get-VallyDiagnosticConfiguration {
    <#
    .SYNOPSIS
    Projects selected YAML configuration into a bounded diagnostic inventory.
    .PARAMETER SpecPath
    YAML spec passed to Vally.
    .PARAMETER Tag
    Optional CLI tag selection using key=value[,value] syntax.
    .OUTPUTS
    Configuration status, hashes, configured identities and trial counts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$SpecPath,
        [string]$Tag
    )

    $result = @{
        status = 'unavailable'
        specDigest = $null
        selectionDigest = $null
        judgeModels = @()
        stimuli = [System.Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
    }
    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) { return $result }
    try {
        Import-Module powershell-yaml -ErrorAction Stop | Out-Null
        $spec = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8 | ConvertFrom-Yaml
        $result.specDigest = Get-AgentEvalFileDigest -Path $SpecPath
        if ($spec -isnot [System.Collections.IDictionary] -or -not $spec.Contains('stimuli') -or
            $spec.stimuli -isnot [System.Collections.IList]) { return $result }
        $defaults = if ($spec.Contains('defaults')) { $spec.defaults } else { @{} }
        $runs = if ($defaults.Contains('runs')) { $defaults.runs } else { 1 }
        if ($runs -isnot [ValueType] -or $runs -is [bool] -or $runs -lt 1 -or $runs -ne [math]::Truncate($runs)) { return $result }
        $filterKey = $null
        $filterValues = @()
        $exclude = $false
        if (-not [string]::IsNullOrWhiteSpace($Tag)) {
            $delimiter = $Tag.IndexOf('=')
            if ($delimiter -lt 1) { return $result }
            $filterKey = $Tag.Substring(0, $delimiter).Trim()
            $exclude = $filterKey.EndsWith('!')
            if ($exclude) { $filterKey = $filterKey.Substring(0, $filterKey.Length - 1) }
            $filterValues = @($Tag.Substring($delimiter + 1).Split(',').Trim() | Where-Object { $_ })
            if (-not $filterKey -or $filterValues.Count -eq 0) { return $result }
        }
        $judges = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        if ($defaults.Contains('judge_model')) { [void]$judges.Add([string]$defaults.judge_model) }
        foreach ($stimulus in $spec.stimuli) {
            if ($filterKey) {
                $tagValues = if ($stimulus.Contains('tags') -and $stimulus.tags.Contains($filterKey)) { @($stimulus.tags[$filterKey]) }
                elseif ($spec.Contains('tags') -and $spec.tags.Contains($filterKey)) { @($spec.tags[$filterKey]) }
                else { @() }
                $matched = @($tagValues | Where-Object { $_ -cin $filterValues }).Count -gt 0
                if (($exclude -and $matched) -or (-not $exclude -and -not $matched)) { continue }
            }
            $name = [string]$stimulus.name
            if ([string]::IsNullOrWhiteSpace($name) -or $result.stimuli.Contains($name)) { return $result }
            $configuredGraders = if ($stimulus.Contains('graders')) { $stimulus.graders } else { @() }
            $graders = @(
                $index = 0
                foreach ($grader in $configuredGraders) {
                    $configuredName = if ($grader.Contains('name')) { [string]$grader.name } else { $null }
                    [ordered]@{
                        name = if ($configuredName) { $configuredName } else { "$($grader.type)-$index" }
                        configuredName = $configuredName
                        type = [string]$grader.type
                        index = $index
                    }
                    if ($grader.Contains('model')) { [void]$judges.Add([string]$grader.model) }
                    if ($grader.Contains('config') -and $grader.config -is [System.Collections.IDictionary] -and $grader.config.Contains('model')) {
                        [void]$judges.Add([string]$grader.config.model)
                    }
                    $index++
                }
            )
            $result.stimuli.Add($name, [ordered]@{ runs = [int]$runs; graders = $graders })
        }
        $result.judgeModels = @($judges | Sort-Object -CaseSensitive)
        $result.selectionDigest = Get-AgentEvalValueDigest -Value $result.stimuli
        $result.status = 'available'
    }
    catch {
        $result.status = 'unavailable'
    }
    return $result
}

function Get-VallyInputDigest {
    <#
    .SYNOPSIS
    Hashes tracked and nonignored evaluation inputs without publishing content.
    .PARAMETER RepoRoot
    Checkout whose artifacts, fixtures, scripts and lockfile supply the run.
    .OUTPUTS
    SHA256 digest of the ordered path and content-hash inventory.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)][string]$RepoRoot)

    $paths = @(& git -C $RepoRoot -c core.quotepath=false ls-files --cached --others --exclude-standard -- .github evals scripts package-lock.json)
    if ($LASTEXITCODE -ne 0) { return $null }
    $inputs = @(
        foreach ($path in @($paths | Sort-Object -Unique -CaseSensitive)) {
            $absolutePath = Join-Path $RepoRoot $path
            [ordered]@{ path = $path; digest = Get-AgentEvalFileDigest -Path $absolutePath }
        }
    )
    return Get-AgentEvalValueDigest -Value $inputs
}

function Test-VallyDiagnosticEvidence {
    <#
    .SYNOPSIS
    Reconciles safe trial evidence against its configured population.
    .PARAMETER Diagnostics
    Versioned diagnostic projection emitted by Invoke-VallySpec.
    .PARAMETER RunKey
    Expected owning run key, when supplied by a consumer.
    .OUTPUTS
    Separate contract and selected-evidence integrity verdicts and safe categories.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][AllowNull()]$Diagnostics,
        [string]$RunKey
    )

    $issues = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $contractValid = $true
    $selectedValid = $false
    $allChecksPassed = $false
    try {
        $data = $Diagnostics | ConvertTo-Json -Depth 50 -Compress | ConvertFrom-Json -AsHashtable -Depth 50
        $required = @('schemaVersion', 'runKey', 'configurationStatus', 'specDigest', 'inputDigest', 'inputDigestScope',
            'selectionDigest', 'checkout', 'executorModel', 'judgeModels', 'versions', 'threshold', 'expectedStimuli', 'selectedAttempt', 'attempts')
        if ($data -isnot [System.Collections.IDictionary] -or
            @($required | Where-Object { -not $data.Contains($_) }).Count -gt 0 -or
            @($data.Keys | Where-Object { $_ -cnotin $required }).Count -gt 0 -or
            $data.schemaVersion -cne '2.0.0' -or ($RunKey -and $data.runKey -cne $RunKey)) {
            throw 'Invalid diagnostic contract.'
        }
        if ($data.configurationStatus -cne 'available') { [void]$issues.Add('configuration-unavailable') }
        foreach ($hashField in @('specDigest', 'inputDigest', 'selectionDigest')) {
            if ($data[$hashField] -isnot [string] -or $data[$hashField] -cnotmatch '^sha256:[a-f0-9]{64}$') { throw 'Invalid provenance digest.' }
        }
        if ($null -ne $data.checkout -and ($data.checkout -isnot [string] -or $data.checkout -cnotmatch '^[a-f0-9]{40,64}$')) { throw 'Invalid checkout identity.' }
        if ($data.inputDigestScope -cnotin @('checkout-evaluation-inputs', 'spec-only')) { throw 'Invalid input scope.' }
        if ($data.versions -isnot [System.Collections.IDictionary] -or
            @($data.versions.Keys | Where-Object { $_ -cnotin @('vally', 'vally-cli') }).Count -gt 0) { throw 'Invalid version fields.' }
        foreach ($version in $data.versions.Values) {
            if ($null -ne $version -and ($version -isnot [string] -or $version -cnotmatch '^\d+\.\d+\.\d+(?:[-+][a-zA-Z0-9.-]+)?$')) { throw 'Invalid tool version.' }
        }
        if ($data.threshold -is [string] -or $data.threshold -is [bool] -or
            ($null -ne $data.threshold -and (-not [double]::IsFinite([double]$data.threshold) -or $data.threshold -lt 0 -or $data.threshold -gt 1))) { throw 'Invalid threshold.' }
        if ($data.expectedStimuli -isnot [System.Collections.IDictionary] -or
            $data.selectionDigest -cne (Get-AgentEvalValueDigest -Value $data.expectedStimuli)) {
            throw 'Invalid selection digest.'
        }
        $expectedTrials = 0
        foreach ($expected in $data.expectedStimuli.Values) {
            if (@($expected.Keys | Where-Object { $_ -cnotin @('runs', 'graders') }).Count -gt 0) { throw 'Invalid inventory fields.' }
            if ($expected.runs -isnot [long] -and $expected.runs -isnot [int]) { throw 'Invalid trial count.' }
            if ($expected.runs -lt 1) { throw 'Invalid trial count.' }
            foreach ($grader in $expected.graders) {
                if (@($grader.Keys | Where-Object { $_ -cnotin @('name', 'type', 'configuredName', 'index') }).Count -gt 0 -or
                    $grader.name -isnot [string] -or $grader.type -isnot [string]) { throw 'Invalid configured grader.' }
            }
            $expectedTrials += $expected.runs
        }
        if (@($data.attempts).Count -eq 0) { throw 'Missing attempts.' }
        $aggregateFields = @('stimulusName', 'expectedTrials', 'observedTrials', 'aggregateScore', 'aggregatePassed')
        # Optional all-or-nothing group; when present every value is recomputed from the trial verdicts.
        $reliabilityFields = @('evaluatedTrials', 'passedTrials', 'perTrialPassRate', 'passAtK', 'passToTheK', 'flaky', 'flakinessPercent')
        $selectedCount = 0
        $bestOrdinal = 0
        $bestErrors = [int]::MaxValue
        $ordinal = 0
        foreach ($attempt in $data.attempts) {
            $ordinal++
            $attemptFields = @('runKey', 'ordinal', 'selected', 'selectionReason', 'exitCategory', 'assertionsPassed',
                'assertionsFailed', 'erroredTrials', 'observedTrials', 'recordIssues', 'perStimulus', 'trials')
            if (@($attemptFields | Where-Object { -not $attempt.Contains($_) }).Count -gt 0 -or
                @($attempt.Keys | Where-Object { $_ -cnotin $attemptFields }).Count -gt 0 -or
                $attempt.ordinal -ne $ordinal -or $attempt.runKey -cne $data.runKey -or $attempt.selected -isnot [bool]) {
                throw 'Invalid attempt contract.'
            }
            if ($attempt.selectionReason -cnotin @('fewest-errors-first-on-tie', 'more-errors', 'later-tie') -or
                $attempt.exitCategory -cnotin @('success', 'unknown', 'authentication', 'model-unavailable', 'rate-limited', 'timeout', 'connection')) { throw 'Invalid attempt category.' }
            if ($attempt.erroredTrials -lt $bestErrors) { $bestErrors = $attempt.erroredTrials; $bestOrdinal = $ordinal }
            $attemptIssues = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($category in $attempt.recordIssues) {
                if ($category -cnotin @('malformed-record', 'invalid-record', 'unknown-record-type', 'invalid-trial-score', 'unexpected-stimulus', 'grader-population-mismatch')) {
                    throw 'Invalid record category.'
                }
                [void]$attemptIssues.Add($category)
            }
            $identities = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $nativeIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $passedCount = 0
            $failedCount = 0
            $erroredCount = 0
            $attemptAllChecks = $true
            $scores = @{}
            foreach ($trial in $attempt.trials) {
                $trialFields = @('stimulusName', 'trialIndex', 'itemIdDigest', 'identitySource', 'executionStatus', 'score',
                    'thresholdPassed', 'allGradersPassed', 'gradeStatus', 'graders', 'errorCategory', 'elapsedMs', 'observedShellTools')
                $completionFields = @('endReason', 'configuredTurns', 'observedTurns', 'responseTurns', 'wallTimeMs')
                $presentCompletionFields = @($completionFields | Where-Object { $trial.Contains($_) })
                if (@($trialFields | Where-Object { -not $trial.Contains($_) }).Count -gt 0 -or
                    @($trial.Keys | Where-Object { $_ -cnotin @($trialFields + $completionFields) }).Count -gt 0 -or
                    $presentCompletionFields.Count -notin @(0, $completionFields.Count)) { throw 'Invalid trial contract.' }
                if ($trial.executionStatus -cnotin @('success', 'error', 'skipped', 'cancelled', 'unknown', 'invalid') -or
                    $trial.gradeStatus -cnotin @('success', 'error', 'missing', 'invalid') -or
                    $trial.identitySource -cnotin @('native-item-id', 'stimulus-trial-index', 'missing')) { throw 'Invalid trial category.' }
                if ($trial.errorCategory -cnotin $script:VallyTrialErrorCategories -or
                    ($trial.errorCategory -ceq 'none') -ne ($trial.executionStatus -ceq 'success')) { throw 'Invalid error category.' }
                if ($null -ne $trial.elapsedMs -and
                    (($trial.elapsedMs -isnot [long] -and $trial.elapsedMs -isnot [int]) -or $trial.elapsedMs -lt 0)) { throw 'Invalid elapsed time.' }
                if ($null -ne $trial.observedShellTools -and
                    -not (Test-VallyBoundedCodeList -Value $trial.observedShellTools -Allowed $script:VallyShellTools)) { throw 'Invalid shell observation.' }
                if ($presentCompletionFields.Count -eq $completionFields.Count) {
                    if ($null -ne $trial.endReason -and $trial.endReason -cnotin @('completed', 'agent_timeout', 'simulation_cap', 'invalid')) {
                        throw 'Invalid trajectory end reason.'
                    }
                    foreach ($field in @('observedTurns', 'responseTurns', 'wallTimeMs')) {
                        if (($trial[$field] -isnot [long] -and $trial[$field] -isnot [int]) -or $trial[$field] -lt 0) {
                            throw 'Invalid completion count.'
                        }
                    }
                    if ($null -ne $trial.configuredTurns -and
                        (($trial.configuredTurns -isnot [long] -and $trial.configuredTurns -isnot [int]) -or $trial.configuredTurns -lt 1)) {
                        throw 'Invalid configured turn count.'
                    }
                    if ($trial.responseTurns -gt $trial.observedTurns -or
                        ($null -ne $trial.configuredTurns -and $trial.observedTurns -gt $trial.configuredTurns)) {
                        throw 'Inconsistent completion counts.'
                    }
                }
                if ($null -eq $trial.thresholdPassed) { $erroredCount++ }
                elseif ($trial.thresholdPassed -isnot [bool]) { throw 'Invalid threshold verdict.' }
                elseif ($trial.thresholdPassed) { $passedCount++ }
                else { $failedCount++ }
                if ($null -eq $trial.stimulusName -or -not $data.expectedStimuli.Contains($trial.stimulusName)) {
                    [void]$attemptIssues.Add('unexpected-stimulus')
                    continue
                }
                $expected = $data.expectedStimuli[$trial.stimulusName]
                if (($trial.trialIndex -isnot [long] -and $trial.trialIndex -isnot [int]) -or
                    $trial.trialIndex -lt 0 -or $trial.trialIndex -ge $expected.runs) { [void]$attemptIssues.Add('invalid-trial-identity') }
                elseif (-not $identities.Add("$($trial.stimulusName)`0$($trial.trialIndex)")) { [void]$attemptIssues.Add('duplicate-trial') }
                if ($trial.itemIdDigest) {
                    if ($trial.itemIdDigest -cnotmatch '^sha256:[a-f0-9]{64}$' -or -not $nativeIds.Add($trial.itemIdDigest)) {
                        [void]$attemptIssues.Add('invalid-native-identity')
                    }
                }
                if ($trial.executionStatus -cne 'success') { [void]$attemptIssues.Add('execution-error') }
                if ($trial.gradeStatus -cne 'success') { [void]$attemptIssues.Add('grading-error') }
                if ($null -eq $trial.score -or $trial.score -is [string] -or $trial.score -is [bool] -or
                    -not [double]::IsFinite([double]$trial.score) -or $trial.score -lt 0 -or $trial.score -gt 1) {
                    [void]$attemptIssues.Add('invalid-trial-score')
                }
                else {
                    if (-not $scores.ContainsKey($trial.stimulusName)) { $scores[$trial.stimulusName] = [System.Collections.Generic.List[double]]::new() }
                    $scores[$trial.stimulusName].Add([double]$trial.score)
                    # A grading error resolves to a failing verdict regardless of score, as in Vally's resolveGradePass.
                    if ($null -ne $data.threshold -and $trial.gradeStatus -ceq 'success' -and
                        $trial.thresholdPassed -ne ($trial.score -ge $data.threshold)) {
                        throw 'Threshold verdict mismatch.'
                    }
                }
                if (@($trial.graders).Count -ne @($expected.graders).Count) { [void]$attemptIssues.Add('grader-population-mismatch') }
                $checksPass = $trial.gradeStatus -ceq 'success'
                if (@($trial.graders).Count -ne @($expected.graders).Count) { $checksPass = $false }
                $graderIndex = 0
                foreach ($grader in $trial.graders) {
                    $graderFields = @('name', 'graderType', 'score', 'passed', 'status', 'failureCodes')
                    if (@($graderFields | Where-Object { -not $grader.Contains($_) }).Count -gt 0 -or
                        @($grader.Keys | Where-Object { $_ -cnotin $graderFields }).Count -gt 0) { throw 'Invalid grader contract.' }
                    if ($grader.status -cnotin @('success', 'error', 'missing', 'duplicate', 'invalid')) { throw 'Invalid grader category.' }
                    if ($null -ne $grader.failureCodes -and
                        (-not $script:VallyFailureCodeVocabulary.ContainsKey([string]$grader.name) -or
                        -not (Test-VallyBoundedCodeList -Value $grader.failureCodes -Allowed $script:VallyFailureCodeVocabulary[[string]$grader.name]) -or
                        ($grader.passed -eq $true -and $grader.failureCodes.Count -gt 0))) { throw 'Invalid failure codes.' }
                    if ($graderIndex -ge @($expected.graders).Count -or
                        $grader.name -cne $expected.graders[$graderIndex].name -or $grader.graderType -cne $expected.graders[$graderIndex].type) {
                        [void]$attemptIssues.Add('grader-population-mismatch')
                    }
                    if ($grader.status -cne 'success' -or $grader.passed -isnot [bool] -or $null -eq $grader.score -or
                        $grader.score -is [string] -or $grader.score -is [bool] -or
                        -not [double]::IsFinite([double]$grader.score) -or $grader.score -lt 0 -or $grader.score -gt 1) {
                        [void]$attemptIssues.Add('invalid-grader-result')
                        $checksPass = $false
                    }
                    if ($grader.passed -ne $true) { $checksPass = $false }
                    $graderIndex++
                }
                if ($trial.allGradersPassed -isnot [bool] -or $trial.allGradersPassed -ne $checksPass) {
                    throw 'All-check verdict mismatch.'
                }
                if (-not $checksPass) { $attemptAllChecks = $false }
            }
            if ($identities.Count -ne $expectedTrials -or @($attempt.trials).Count -ne $expectedTrials) { [void]$attemptIssues.Add('trial-population-mismatch') }
            if ($attempt.observedTrials -ne @($attempt.trials).Count -or $attempt.assertionsPassed -ne $passedCount -or
                $attempt.assertionsFailed -ne $failedCount -or $attempt.erroredTrials -ne $erroredCount) { throw 'Trial count mismatch.' }
            if (@($attempt.perStimulus).Count -ne $data.expectedStimuli.Count) { throw 'Missing stimulus aggregates.' }
            $aggregateNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            foreach ($bucket in $attempt.perStimulus) {
                if (@($bucket.Keys | Where-Object { $_ -cnotin @($aggregateFields + $reliabilityFields) }).Count -gt 0) {
                    throw 'Invalid aggregate fields.'
                }
                $presentReliabilityFields = @($reliabilityFields | Where-Object { $bucket.Contains($_) })
                if ($presentReliabilityFields.Count -notin @(0, $reliabilityFields.Count)) { throw 'Invalid reliability fields.' }
                if (-not $data.expectedStimuli.Contains($bucket.stimulusName) -or -not $aggregateNames.Add($bucket.stimulusName)) { throw 'Invalid stimulus aggregate.' }
                $observed = @($attempt.trials | Where-Object { $_.stimulusName -ceq $bucket.stimulusName })
                if ($bucket.expectedTrials -ne $data.expectedStimuli[$bucket.stimulusName].runs -or $bucket.observedTrials -ne $observed.Count) { throw 'Stimulus count mismatch.' }
                $mean = if ($scores.ContainsKey($bucket.stimulusName)) { ($scores[$bucket.stimulusName] | Measure-Object -Average).Average } else { $null }
                if (($null -eq $mean) -ne ($null -eq $bucket.aggregateScore) -or
                    ($null -ne $mean -and [math]::Abs($mean - [double]$bucket.aggregateScore) -gt 0.000000001)) { throw 'Stimulus mean mismatch.' }
                $verdict = if ($null -eq $mean) { $null }
                elseif ($null -ne $data.threshold) { $mean -ge $data.threshold }
                else { @($observed | Where-Object { $_.thresholdPassed -eq $false }).Count -eq 0 }
                if ($bucket.aggregatePassed -ne $verdict) { throw 'Stimulus verdict mismatch.' }
                if ($presentReliabilityFields.Count -eq $reliabilityFields.Count) {
                    foreach ($field in @('evaluatedTrials', 'passedTrials')) {
                        if (($bucket[$field] -isnot [long] -and $bucket[$field] -isnot [int]) -or $bucket[$field] -lt 0) { throw 'Invalid reliability count.' }
                    }
                    if ($bucket.passedTrials -gt $bucket.evaluatedTrials -or $bucket.evaluatedTrials -gt $bucket.observedTrials) { throw 'Invalid reliability count.' }
                    $expectedReliability = Measure-VallyMultiTrialMetrics `
                        -EvaluatedTrials @($observed | Where-Object { $_.thresholdPassed -is [bool] }).Count `
                        -PassedTrials @($observed | Where-Object { $_.thresholdPassed -eq $true }).Count
                    if ($bucket.evaluatedTrials -ne $expectedReliability.evaluatedTrials -or
                        $bucket.passedTrials -ne $expectedReliability.passedTrials) { throw 'Reliability count mismatch.' }
                    foreach ($field in @('perTrialPassRate', 'passAtK', 'passToTheK', 'flakinessPercent')) {
                        $value = $bucket[$field]
                        $expectedValue = $expectedReliability[$field]
                        if ($null -eq $expectedValue) {
                            if ($null -ne $value) { throw 'Reliability metric mismatch.' }
                            continue
                        }
                        $upperBound = if ($field -ceq 'flakinessPercent') { 50.0 } else { 1.0 }
                        if ($null -eq $value -or $value -isnot [ValueType] -or $value -is [bool] -or
                            -not [double]::IsFinite([double]$value) -or $value -lt 0 -or $value -gt $upperBound) { throw 'Invalid reliability metric.' }
                        if ([math]::Abs([double]$value - [double]$expectedValue) -gt 0.000000001) { throw 'Reliability metric mismatch.' }
                    }
                    if ($null -eq $expectedReliability.flaky) {
                        if ($null -ne $bucket.flaky) { throw 'Reliability flag mismatch.' }
                    }
                    elseif ($bucket.flaky -isnot [bool] -or $bucket.flaky -ne $expectedReliability.flaky) { throw 'Reliability flag mismatch.' }
                }
            }
            if ($attempt.selected) {
                $selectedCount++
                if ($data.selectedAttempt -ne $ordinal -or $attempt.selectionReason -cne 'fewest-errors-first-on-tie') { throw 'Invalid selected attempt.' }
                foreach ($issue in $attemptIssues) { [void]$issues.Add($issue) }
                $selectedValid = $attemptIssues.Count -eq 0
                $allChecksPassed = $selectedValid -and $attemptAllChecks
            }
        }
        if ($selectedCount -ne 1 -or $data.selectedAttempt -ne $bestOrdinal) { throw 'Attempt selection mismatch.' }
    }
    catch {
        $contractValid = $false
        $selectedValid = $false
        $allChecksPassed = $false
        [void]$issues.Add('invalid-diagnostic-contract')
    }
    return @{
        contractValid = $contractValid
        integrityPassed = $contractValid -and $selectedValid -and $issues.Count -eq 0
        allChecksPassed = $allChecksPassed -and $issues.Count -eq 0
        issues = @($issues | Sort-Object)
    }
}

function Test-VallyAdvisoryIntegrityTolerance {
    <#
    .SYNOPSIS
    Decides whether an advisory-only spec's integrity gap is a few non-systematic errored trials.
    .DESCRIPTION
    Advisory verdicts never block a merge, so a spec whose selected stimuli are all advisory
    reports, rather than blocks on, an evidence gap left only by trials that errored before
    producing a verdict. Missing, duplicate, or malformed evidence, grading problems on graded
    trials, more errored trials than the allowance, and a stimulus that errored in every trial
    still fail integrity.
    .PARAMETER Diagnostics
    Versioned diagnostic projection emitted by Invoke-VallySpec.
    .PARAMETER Integrity
    Test-VallyDiagnosticEvidence result for the same diagnostics.
    .PARAMETER AdvisoryMap
    Per-stimulus advisory flags keyed by stimulus name, as a dictionary or deserialized object.
    .PARAMETER MaxErroredFraction
    Largest share of the configured trial population that may have errored. At least one
    errored trial is always allowed.
    .OUTPUTS
    [hashtable] tolerated, reason, erroredTrials, and expectedTrials.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][AllowNull()]$Diagnostics,
        [Parameter(Mandatory = $true)][AllowNull()]$Integrity,
        [AllowNull()]$AdvisoryMap,
        [ValidateRange(0.0, 1.0)][double]$MaxErroredFraction = 0.2
    )

    $verdict = @{ tolerated = $false; reason = 'invalid-contract'; erroredTrials = 0; expectedTrials = 0 }
    $erroredTrialIssues = @('execution-error', 'grading-error', 'invalid-trial-score', 'invalid-grader-result')
    $isUnitScore = {
        param($Value)
        $null -ne $Value -and $Value -isnot [string] -and $Value -isnot [bool] -and
            [double]::IsFinite([double]$Value) -and $Value -ge 0 -and $Value -le 1
    }
    try {
        $evidence = $Integrity | ConvertTo-Json -Depth 5 -Compress | ConvertFrom-Json -AsHashtable
        if ($evidence -isnot [System.Collections.IDictionary] -or $evidence['contractValid'] -ne $true) { return $verdict }
        if ($evidence['integrityPassed'] -eq $true) { $verdict.reason = 'integrity-passed'; return $verdict }
        if (@($evidence['issues'] | Where-Object { $_ -cnotin $erroredTrialIssues }).Count -gt 0) { $verdict.reason = 'structural-issue'; return $verdict }

        $advisory = @{}
        if ($AdvisoryMap -is [System.Collections.IDictionary]) {
            foreach ($key in $AdvisoryMap.Keys) { $advisory[[string]$key] = $AdvisoryMap[$key] }
        }
        elseif ($null -ne $AdvisoryMap) {
            foreach ($property in $AdvisoryMap.PSObject.Properties) { $advisory[$property.Name] = $property.Value }
        }
        $data = $Diagnostics | ConvertTo-Json -Depth 50 -Compress | ConvertFrom-Json -AsHashtable -Depth 50
        $expected = $data['expectedStimuli']
        if ($expected.Count -eq 0 -or
            @($expected.Keys | Where-Object { $advisory[$_] -isnot [bool] -or -not $advisory[$_] }).Count -gt 0) {
            $verdict.reason = 'not-wholly-advisory'
            return $verdict
        }

        $selected = @($data['attempts'] | Where-Object { $_['selected'] -eq $true })
        if ($selected.Count -ne 1) { return $verdict }
        foreach ($entry in $expected.Values) { $verdict.expectedTrials += [int]$entry['runs'] }
        $erroredByStimulus = @{}
        foreach ($trial in @($selected[0]['trials'])) {
            if ($null -eq $trial['thresholdPassed']) {
                if ($trial['executionStatus'] -cnotin @('error', 'cancelled')) { $verdict.reason = 'unexplained-missing-verdict'; return $verdict }
                $verdict.erroredTrials++
                $erroredByStimulus[[string]$trial['stimulusName']] = 1 + [int]$erroredByStimulus[[string]$trial['stimulusName']]
                continue
            }
            $gradedCleanly = $trial['executionStatus'] -ceq 'success' -and $trial['gradeStatus'] -ceq 'success' -and (& $isUnitScore $trial['score']) -and
                @($trial['graders'] | Where-Object { $_['status'] -cne 'success' -or $_['passed'] -isnot [bool] -or -not (& $isUnitScore $_['score']) }).Count -eq 0
            if (-not $gradedCleanly) { $verdict.reason = 'graded-trial-issue'; return $verdict }
        }
        if ($verdict.erroredTrials -eq 0) { $verdict.reason = 'no-errored-trials'; return $verdict }
        $allowance = [math]::Max(1, [int][math]::Floor($MaxErroredFraction * $verdict.expectedTrials))
        if ($verdict.erroredTrials -gt $allowance) { $verdict.reason = 'too-many-errored-trials'; return $verdict }
        foreach ($name in $erroredByStimulus.Keys) {
            if ($erroredByStimulus[$name] -ge [int]$expected[$name]['runs']) { $verdict.reason = 'stimulus-errored-every-trial'; return $verdict }
        }
        $verdict.tolerated = $true
        $verdict.reason = 'errored-trials-within-allowance'
        return $verdict
    }
    catch {
        $verdict.tolerated = $false
        $verdict.reason = 'invalid-contract'
        return $verdict
    }
}

function Get-VallyPassAtK {
    <#
    .SYNOPSIS
    Computes the unbiased pass@k estimator used by Vally's scorer.
    .DESCRIPTION
    Returns `1 - C(n - c, k) / C(n, k)`: the probability that at least one of
    `k` trials sampled without replacement from `n` evaluated trials passes.
    With `k = n` the result is binary (1 when any trial passed, otherwise 0).
    .PARAMETER Trials
    Evaluated trial count `n`.
    .PARAMETER Passed
    Passing trial count `c`.
    .PARAMETER K
    Sample size `k`; must not exceed `n`.
    .OUTPUTS
    [double] in [0, 1], or $null when the inputs are out of range.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory = $true)][int]$Trials,
        [Parameter(Mandatory = $true)][int]$Passed,
        [Parameter(Mandatory = $true)][int]$K
    )

    if ($Trials -le 0 -or $K -le 0 -or $K -gt $Trials -or $Passed -lt 0 -or $Passed -gt $Trials) { return $null }
    if ($Trials - $Passed -lt $K) { return 1.0 }
    # Product form of C(n - c, k) / C(n, k) avoids overflow for large n.
    $ratio = 1.0
    for ($i = 0; $i -lt $K; $i++) {
        $ratio *= ([double]($Trials - $Passed - $i)) / ([double]($Trials - $i))
    }
    return 1.0 - $ratio
}

function Measure-VallyMultiTrialMetrics {
    <#
    .SYNOPSIS
    Computes per-stimulus multi-trial reliability metrics from trial verdicts.
    .DESCRIPTION
    Mirrors Vally's multi-trial metrics with `k` equal to the evaluated trial
    count. Trials that errored before producing a verdict are excluded from
    `evaluatedTrials`. Rates and the flaky flag are $null when no trial was
    evaluated.
    .PARAMETER EvaluatedTrials
    Trials with a pass or fail verdict.
    .PARAMETER PassedTrials
    Trials whose verdict passed.
    .OUTPUTS
    [ordered] evaluatedTrials, passedTrials, perTrialPassRate, passAtK, passToTheK, flaky, flakinessPercent.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory = $true)][int]$EvaluatedTrials,
        [Parameter(Mandatory = $true)][int]$PassedTrials
    )

    $metrics = [ordered]@{
        evaluatedTrials = $EvaluatedTrials
        passedTrials = $PassedTrials
        perTrialPassRate = $null
        passAtK = $null
        passToTheK = $null
        flaky = $null
        flakinessPercent = $null
    }
    if ($EvaluatedTrials -le 0 -or $PassedTrials -lt 0 -or $PassedTrials -gt $EvaluatedTrials) { return $metrics }
    $failedTrials = $EvaluatedTrials - $PassedTrials
    $rate = [double]$PassedTrials / [double]$EvaluatedTrials
    $metrics.perTrialPassRate = $rate
    $metrics.passAtK = Get-VallyPassAtK -Trials $EvaluatedTrials -Passed $PassedTrials -K $EvaluatedTrials
    $metrics.passToTheK = [math]::Pow($rate, $EvaluatedTrials)
    $metrics.flaky = $PassedTrials -gt 0 -and $PassedTrials -lt $EvaluatedTrials
    $metrics.flakinessPercent = ([double][math]::Min($PassedTrials, $failedTrials) / [double]$EvaluatedTrials) * 100.0
    return $metrics
}

function Read-VallyResultsJsonl {
    <#
    .SYNOPSIS
    Aggregates trial outcomes from a vally `results.jsonl` file.

    .DESCRIPTION
    Reads the `results.jsonl` written by `vally eval` (located under the run
    directory returned by `Resolve-VallyRunDir`) and tallies passing/failing
    trials plus aggregate wall time. Malformed lines are skipped rather than
    thrown so a partial run still yields counts.

    Native token usage from `trajectory.metrics.tokenUsage` is summed across
    trials whose input and output token counts are whole numbers from 0
    through `Int64.MaxValue`. A record whose `callCount` is present and zero
    carries Vally's zero-filled default rather than measured usage, so it is
    treated as unmeasured, as is a trial whose counts would push a running
    total past `Int64.MaxValue`. Trials without valid usage add nothing to the
    token totals and are not counted in `tokenTrials`; token parsing never
    throws and never affects pass, fail, or record issues.

    .PARAMETER RunDir
    Directory returned by `Resolve-VallyRunDir`.

    .PARAMETER ExpectedStimuli
    Selected stimulus names mapped to configured runs and grader definitions.
    Diagnostic identities come only from this configuration.

    .OUTPUTS
    [hashtable] `@{ assertionsPassed; assertionsFailed; durationMs; inputTokens; outputTokens; cacheReadTokens; tokenTrials; trials; resultsPath; perStimulus; failedOrErroredTrials }`.
    `perStimulus` is an ordered map keyed by stimulus name with `@{ assertionsPassed; assertionsFailed; errored; durationMs; trials;
    aggregateScore; aggregatePassed; evaluatedTrials; passedTrials; perTrialPassRate; passAtK; passToTheK; flaky; flakinessPercent }`.
    Reliability metrics come from per-trial verdicts with `k` equal to `evaluatedTrials`; trials that errored before a
    verdict are excluded, and rates and `flaky` are $null when no trial was evaluated.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir,
        [Nullable[double]]$Threshold,
        [System.Collections.IDictionary]$ExpectedStimuli = @{}
    )

    $empty = @{
        assertionsPassed = 0
        assertionsFailed = 0
        errored          = 0
        durationMs       = 0
        inputTokens      = [long]0
        outputTokens     = [long]0
        cacheReadTokens  = [long]0
        tokenTrials      = 0
        trials           = 0
        stimuliPassed    = 0
        stimuliFailed    = 0
        resultsPath      = $null
        perStimulus      = [ordered]@{}
        failedOrErroredTrials = @()
        trialDiagnostics = @()
        recordIssues     = @()
    }

    if ([string]::IsNullOrWhiteSpace($RunDir) -or -not (Test-Path -LiteralPath $RunDir -PathType Container)) {
        return $empty
    }

    $jsonl = Get-ChildItem -LiteralPath $RunDir -Filter 'results.jsonl' -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $jsonl) { return $empty }

    $passed = 0
    $failed = 0
    $errored = 0
    $durationMs = 0
    $inputTokens = [long]0
    $outputTokens = [long]0
    $cacheReadTokens = [long]0
    $tokenTrials = 0
    $maxTokenCount = [decimal][long]::MaxValue
    $readTokenCount = {
        param($Usage, [string]$Name)
        if ($null -eq $Usage -or -not $Usage.PSObject.Properties[$Name]) { return $null }
        $value = $Usage.$Name
        if ($null -eq $value -or $value -isnot [ValueType] -or $value -is [bool]) { return $null }
        # Decimal keeps Int64 values exact; NaN, infinities, and values beyond decimal range throw here.
        try { $number = [decimal]$value } catch { return $null }
        if ($number -lt 0 -or $number -gt $maxTokenCount -or $number -ne [decimal]::Truncate($number)) { return $null }
        return [long]$number
    }
    $trials = 0
    $perStimulus = [ordered]@{}
    $failedOrErroredTrials = [System.Collections.Generic.List[object]]::new()
    $trialDiagnostics = [System.Collections.Generic.List[object]]::new()
    $recordIssues = [System.Collections.Generic.List[string]]::new()

    foreach ($line in Get-Content -LiteralPath $jsonl.FullName -Encoding utf8) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $obj = $line | ConvertFrom-Json -Depth 100
        }
        catch {
            $recordIssues.Add('malformed-record')
            continue
        }

        if ($null -eq $obj -or $obj -isnot [pscustomobject]) {
            $recordIssues.Add('invalid-record')
            continue
        }

        # Vally writes a typed "trial-result" record per trial and a typed
        # "run-summary" record after them. Older untyped trial records lack a
        # `type` field, so accept those while ignoring every explicitly typed
        # non-trial record.
        if ($obj.PSObject.Properties['type'] -and
            -not [string]::IsNullOrWhiteSpace([string]$obj.type) -and
            [string]$obj.type -ne 'trial-result') {
            if ([string]$obj.type -cne 'run-summary') { $recordIssues.Add('unknown-record-type') }
            continue
        }

        $trials++

        $trialPassed = $false
        $gradeResult = $null
        if ($obj.PSObject.Properties['gradeResult']) {
            $gradeResult = $obj.gradeResult
        }
        $hasScore = $false
        $scoreValue = $null
        if ($gradeResult -and $gradeResult.PSObject.Properties['score'] -and $null -ne $gradeResult.score) {
            if ($gradeResult.score -is [ValueType] -and $gradeResult.score -isnot [bool]) {
                $scoreValue = [double]$gradeResult.score
                $hasScore = [double]::IsFinite($scoreValue) -and $scoreValue -ge 0 -and $scoreValue -le 1
            }
            if (-not $hasScore) { $recordIssues.Add('invalid-trial-score') }
        }
        $hasPassed = ($gradeResult -and $gradeResult.PSObject.Properties['passed'] -and $gradeResult.passed -is [bool])

        # A trial with no gradeable verdict (neither score nor passed) means the
        # trajectory errored before grading ran (transient executor/model failure).
        # Classify it as errored rather than failed so infrastructure flakiness does
        # not gate the build as a conformance failure.
        $trialErrored = -not ($hasScore -or $hasPassed)

        # A grading error never passes, matching Vally's resolveGradePass.
        $gradingErrored = $gradeResult -and $gradeResult.PSObject.Properties['status'] -and $gradeResult.status -ceq 'error'
        if (-not $trialErrored -and -not $gradingErrored) {
            if ($hasScore -and $PSBoundParameters.ContainsKey('Threshold') -and $null -ne $Threshold) {
                $trialPassed = $scoreValue -ge [double]$Threshold
            }
            elseif ($hasPassed) {
                $trialPassed = [bool]$gradeResult.passed
            }
        }

        if ($trialErrored) { $errored++ }
        elseif ($trialPassed) { $passed++ }
        else { $failed++ }

        $trialWallMs = 0
        if ($obj.PSObject.Properties['trajectory'] -and $obj.trajectory -and
            $obj.trajectory.PSObject.Properties['metrics'] -and $obj.trajectory.metrics -and
            $obj.trajectory.metrics.PSObject.Properties['wallTimeMs'] -and
            $null -ne $obj.trajectory.metrics.wallTimeMs) {
            $trialWallMs = [int]$obj.trajectory.metrics.wallTimeMs
            $durationMs += $trialWallMs
        }

        if ($obj.PSObject.Properties['trajectory'] -and $obj.trajectory -and
            $obj.trajectory.PSObject.Properties['metrics'] -and $obj.trajectory.metrics -and
            $obj.trajectory.metrics.PSObject.Properties['tokenUsage'] -and $obj.trajectory.metrics.tokenUsage) {
            $usage = $obj.trajectory.metrics.tokenUsage
            $unmeasured = $usage.PSObject.Properties['callCount'] -and (& $readTokenCount $usage 'callCount') -eq 0
            $trialInputTokens = & $readTokenCount $usage 'inputTokens'
            $trialOutputTokens = & $readTokenCount $usage 'outputTokens'
            $trialCacheReadTokens = & $readTokenCount $usage 'cacheReadTokens'
            $cacheReadInvalid = $null -eq $trialCacheReadTokens -and
                $usage.PSObject.Properties['cacheReadTokens'] -and $null -ne $usage.cacheReadTokens
            if (-not $unmeasured -and $null -ne $trialInputTokens -and $null -ne $trialOutputTokens -and -not $cacheReadInvalid) {
                $nextInputTokens = [decimal]$inputTokens + $trialInputTokens
                $nextOutputTokens = [decimal]$outputTokens + $trialOutputTokens
                $nextCacheReadTokens = [decimal]$cacheReadTokens + $(if ($null -ne $trialCacheReadTokens) { $trialCacheReadTokens } else { 0 })
                if ($nextInputTokens -le $maxTokenCount -and $nextOutputTokens -le $maxTokenCount -and $nextCacheReadTokens -le $maxTokenCount) {
                    $tokenTrials++
                    $inputTokens = [long]$nextInputTokens
                    $outputTokens = [long]$nextOutputTokens
                    $cacheReadTokens = [long]$nextCacheReadTokens
                }
            }
        }

        $stimulusName = $null
        if ($obj.PSObject.Properties['trajectory'] -and $obj.trajectory -and
            $obj.trajectory.PSObject.Properties['stimulus'] -and $obj.trajectory.stimulus -and
            $obj.trajectory.stimulus.PSObject.Properties['name'] -and
            -not [string]::IsNullOrWhiteSpace([string]$obj.trajectory.stimulus.name)) {
            $stimulusName = [string]$obj.trajectory.stimulus.name
        }

        if ($obj.PSObject.Properties['stimulus'] -and $obj.stimulus -is [string]) {
            $stimulusName = [string]$obj.stimulus
        }

        if ($stimulusName) {
            if (-not $perStimulus.Contains($stimulusName)) {
                $perStimulus[$stimulusName] = @{
                    assertionsPassed = 0
                    assertionsFailed = 0
                    errored          = 0
                    durationMs       = 0
                    trials           = 0
                    scoreSum         = 0.0
                    scoredTrials     = 0
                }
            }
            $bucket = $perStimulus[$stimulusName]
            $bucket.trials++
            if ($trialErrored) { $bucket.errored++ }
            else {
                if ($trialPassed) { $bucket.assertionsPassed++ }
                else { $bucket.assertionsFailed++ }
                $effectiveScore = if ($hasScore) { $scoreValue } elseif ([bool]$gradeResult.passed) { 1.0 } else { 0.0 }
                $bucket.scoreSum += [double]$effectiveScore
                $bucket.scoredTrials++
            }
            $bucket.durationMs += $trialWallMs
        }

        $knownStimulus = $stimulusName -and $ExpectedStimuli.Contains($stimulusName)
        if ($ExpectedStimuli.Count -gt 0 -and -not $knownStimulus) { $recordIssues.Add('unexpected-stimulus') }
        if ($knownStimulus -and $gradeResult -and $gradeResult.PSObject.Properties['details'] -and
            @($gradeResult.details).Count -ne @($ExpectedStimuli[$stimulusName].graders).Count) { $recordIssues.Add('grader-population-mismatch') }
        $graderDiagnostics = @(
            if ($knownStimulus) {
                foreach ($configured in $ExpectedStimuli[$stimulusName].graders) {
                    $configuredName = if ($configured.Contains('configuredName')) { $configured.configuredName } else { $configured.name }
                    $matchingDetails = @(
                        if ($gradeResult -and $gradeResult.PSObject.Properties['details']) {
                            $detailIndex = 0
                            foreach ($detail in $gradeResult.details) {
                                if ($configuredName) {
                                    if ($detail -and $detail.PSObject.Properties['configuredName'] -and
                                        [string]$detail.configuredName -ceq [string]$configuredName) { $detail }
                                }
                                elseif ($detail -and $detailIndex -eq $configured.index -and
                                    $detail.PSObject.Properties['graderType'] -and [string]$detail.graderType -ceq [string]$configured.type) { $detail }
                                $detailIndex++
                            }
                        }
                    )
                    $detail = if ($matchingDetails.Count -eq 1) { $matchingDetails[0] } else { $null }
                    $detailStatus = if ($matchingDetails.Count -eq 0) { 'missing' }
                    elseif ($matchingDetails.Count -gt 1) { 'duplicate' }
                    elseif (-not $detail.PSObject.Properties['graderType'] -or [string]$detail.graderType -cne [string]$configured.type) { 'invalid' }
                    elseif (-not $detail.PSObject.Properties['status']) { 'success' }
                    elseif ([string]$detail.status -cin @('success', 'error')) { [string]$detail.status }
                    else { 'invalid' }
                    $detailScore = $null
                    if ($detail -and $detail.PSObject.Properties['score'] -and
                        $detail.score -is [ValueType] -and $detail.score -isnot [bool]) {
                        $numericScore = [double]$detail.score
                        if ([double]::IsFinite($numericScore) -and $numericScore -ge 0 -and $numericScore -le 1) {
                            $detailScore = $numericScore
                        }
                    }
                    $detailPassed = if ($detail -and $detail.PSObject.Properties['passed'] -and $detail.passed -is [bool]) { $detail.passed } else { $null }
                    [ordered]@{
                        name = [string]$configured.name
                        graderType = [string]$configured.type
                        score = $detailScore
                        passed = $detailPassed
                        status = $detailStatus
                        failureCodes = ConvertTo-VallyFailureCodeList -GraderName ([string]$configured.name) -Detail $detail -Passed $detailPassed
                    }
                }
            }
        )
        $gradeStatus = if ($trialErrored) { 'missing' }
        elseif ($gradeResult.PSObject.Properties['status'] -and [string]$gradeResult.status -cnotin @('success', 'error')) { 'invalid' }
        elseif (($gradeResult.PSObject.Properties['status'] -and $gradeResult.status -ceq 'error') -or
            @($graderDiagnostics | Where-Object { $_.status -eq 'error' }).Count -gt 0) { 'error' }
        else { 'success' }
        $allGradersPassed = $knownStimulus -and $gradeStatus -eq 'success' -and
            @($graderDiagnostics | Where-Object { $_.status -ne 'success' -or $_.passed -ne $true -or $null -eq $_.score }).Count -eq 0
        $trialIndex = $null
        if ($obj.PSObject.Properties['trialIndex'] -and $obj.trialIndex -is [ValueType] -and
            $obj.trialIndex -isnot [bool] -and [double]$obj.trialIndex -ge 0 -and
            [double]$obj.trialIndex -le [int]::MaxValue -and [double]$obj.trialIndex -eq [math]::Truncate([double]$obj.trialIndex)) {
            $trialIndex = [int]$obj.trialIndex
        }
        elseif (-not $obj.PSObject.Properties['trialIndex'] -and $knownStimulus -and
            [int]$ExpectedStimuli[$stimulusName].runs -eq 1) { $trialIndex = 0 }
        $itemIdDigest = if ($obj.PSObject.Properties['itemId'] -and $obj.itemId -is [string] -and
            -not [string]::IsNullOrWhiteSpace($obj.itemId)) { Get-AgentEvalValueDigest -Value $obj.itemId } else { $null }
        $executionStatus = if (-not $obj.PSObject.Properties['status']) { 'unknown' }
        elseif ([string]$obj.status -cin @('success', 'error', 'skipped', 'cancelled')) { [string]$obj.status }
        else { 'invalid' }
        $trajectory = if ($obj.PSObject.Properties['trajectory']) { $obj.trajectory } else { $null }
        $errorText = if ($obj.PSObject.Properties['error']) { $obj.error } else { $null }
        $errorCategory = Get-VallyTrialErrorCategory -ExecutionStatus $executionStatus -ErrorText $errorText
        $elapsedMs = $null
        if ($obj.PSObject.Properties['durationMs'] -and ($obj.durationMs -is [long] -or $obj.durationMs -is [int]) -and $obj.durationMs -ge 0) {
            $elapsedMs = [long]$obj.durationMs
        }
        $observedShellTools = $null
        if ($trajectory -and $trajectory.PSObject.Properties['events'] -and $trajectory.events -is [array]) {
            $shells = [System.Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
            foreach ($trajectoryEvent in $trajectory.events) {
                if ($trajectoryEvent -is [pscustomobject] -and $trajectoryEvent.PSObject.Properties['type'] -and
                    $trajectoryEvent.type -ceq 'tool_call' -and $trajectoryEvent.PSObject.Properties['data'] -and
                    $trajectoryEvent.data -is [pscustomobject] -and $trajectoryEvent.data.PSObject.Properties['toolName'] -and
                    $trajectoryEvent.data.toolName -is [string] -and $trajectoryEvent.data.toolName -cin $script:VallyShellTools) {
                    [void]$shells.Add($trajectoryEvent.data.toolName)
                }
            }
            $observedShellTools = [string[]]@($shells)
        }
        $endReason = $null
        $configuredTurns = $null
        $observedTurns = [System.Collections.Generic.HashSet[int]]::new()
        $responseTurns = [System.Collections.Generic.HashSet[int]]::new()
        if ($trajectory) {
            if ($trajectory.PSObject.Properties['endReason']) {
                $endReason = if ([string]$trajectory.endReason -cin @('completed', 'agent_timeout', 'simulation_cap')) {
                    [string]$trajectory.endReason
                }
                else { 'invalid' }
            }
            if ($trajectory.PSObject.Properties['stimulus'] -and $trajectory.stimulus) {
                if ($trajectory.stimulus.PSObject.Properties['turns'] -and @($trajectory.stimulus.turns).Count -gt 0) {
                    $configuredTurns = @($trajectory.stimulus.turns).Count
                }
                elseif ($trajectory.stimulus.PSObject.Properties['prompt'] -and
                    -not [string]::IsNullOrWhiteSpace([string]$trajectory.stimulus.prompt)) {
                    $configuredTurns = 1
                }
            }
            if ($trajectory.PSObject.Properties['events']) {
                foreach ($trajectoryEvent in @($trajectory.events)) {
                    if ($null -eq $trajectoryEvent -or -not $trajectoryEvent.PSObject.Properties['turn'] -or
                        $trajectoryEvent.turn -isnot [ValueType] -or $trajectoryEvent.turn -is [bool] -or
                        [double]$trajectoryEvent.turn -lt 0 -or [double]$trajectoryEvent.turn -gt [int]::MaxValue -or
                        [double]$trajectoryEvent.turn -ne [math]::Truncate([double]$trajectoryEvent.turn)) {
                        continue
                    }
                    $turn = [int]$trajectoryEvent.turn
                    [void]$observedTurns.Add($turn)
                    if ($trajectoryEvent.PSObject.Properties['type'] -and [string]$trajectoryEvent.type -ceq 'assistant_message' -and
                        (-not $trajectoryEvent.PSObject.Properties['agentId'] -or $null -eq $trajectoryEvent.agentId)) {
                        [void]$responseTurns.Add($turn)
                    }
                }
            }
        }
        $trialDiagnostics.Add([ordered]@{
            stimulusName = if ($knownStimulus) { [string]$stimulusName } else { $null }
            trialIndex = $trialIndex
            itemIdDigest = $itemIdDigest
            identitySource = if ($itemIdDigest) { 'native-item-id' } elseif ($null -ne $trialIndex) { 'stimulus-trial-index' } else { 'missing' }
            executionStatus = $executionStatus
            score = if ($hasScore -and [double]::IsFinite($scoreValue) -and $scoreValue -ge 0 -and $scoreValue -le 1) { $scoreValue } else { $null }
            thresholdPassed = if ($trialErrored) { $null } else { $trialPassed }
            allGradersPassed = [bool]$allGradersPassed
            gradeStatus = $gradeStatus
            graders = $graderDiagnostics
            endReason = $endReason
            configuredTurns = $configuredTurns
            observedTurns = $observedTurns.Count
            responseTurns = $responseTurns.Count
            wallTimeMs = $trialWallMs
            errorCategory = $errorCategory
            elapsedMs = $elapsedMs
            observedShellTools = $observedShellTools
        })

        if ($trialErrored -or -not $trialPassed) {
            # Omit raw evidence text because it has not passed the separate content-moderation job.
            $failedGraders = $null
            if ($gradeResult -and $gradeResult.PSObject.Properties['details'] -and $gradeResult.details) {
                $failedGraders = @(
                    foreach ($detail in @($gradeResult.details)) {
                        if ($null -eq $detail) { continue }
                        if ($detail.PSObject.Properties['passed'] -and [bool]$detail.passed) { continue }
                        $graderName = if ($detail.PSObject.Properties['configuredName'] -and
                            -not [string]::IsNullOrWhiteSpace([string]$detail.configuredName)) {
                            [string]$detail.configuredName
                        }
                        elseif ($detail.PSObject.Properties['name']) { [string]$detail.name }
                        else { 'unnamed' }
                        [ordered]@{
                            name       = $graderName
                            graderType = if ($detail.PSObject.Properties['graderType']) { [string]$detail.graderType }
                                         elseif ($detail.PSObject.Properties['kind']) { [string]$detail.kind }
                                         else { $null }
                            score      = if ($detail.PSObject.Properties['score']) { $detail.score } else { $null }
                        }
                    }
                )
            }

            $failedOrErroredTrials.Add([ordered]@{
                ordinal       = $trials
                outcome       = if ($trialErrored) { 'errored' } else { 'failed' }
                stimulusName  = $stimulusName
                score         = if ($hasScore) { $scoreValue } else { $null }
                passed        = if ($hasPassed) { [bool]$gradeResult.passed } else { $null }
                errorState    = if ($trialErrored) { 'no-gradeable-verdict' } else { $null }
                failedGraders = $failedGraders
            }) | Out-Null
        }
    }

    $stimuliPassed = 0
    $stimuliFailed = 0
    foreach ($stimulusName in @($perStimulus.Keys)) {
        $bucket = $perStimulus[$stimulusName]
        $aggregateScore = if ($bucket.scoredTrials -gt 0) {
            [double]$bucket.scoreSum / [int]$bucket.scoredTrials
        }
        else { $null }
        $aggregatePassed = if ($null -eq $aggregateScore) { $null }
        elseif ($PSBoundParameters.ContainsKey('Threshold') -and $null -ne $Threshold) {
            $aggregateScore -ge [double]$Threshold
        }
        else { $bucket.assertionsFailed -eq 0 }

        $bucket.aggregateScore = $aggregateScore
        $bucket.aggregatePassed = $aggregatePassed
        $reliability = Measure-VallyMultiTrialMetrics -EvaluatedTrials ($bucket.assertionsPassed + $bucket.assertionsFailed) -PassedTrials $bucket.assertionsPassed
        foreach ($key in $reliability.Keys) { $bucket[$key] = $reliability[$key] }
        $bucket.Remove('scoreSum')
        $bucket.Remove('scoredTrials')
        if ($null -ne $aggregatePassed) {
            if ($aggregatePassed) { $stimuliPassed++ }
            else { $stimuliFailed++ }
        }
    }

    return @{
        assertionsPassed = $passed
        assertionsFailed = $failed
        errored          = $errored
        durationMs       = $durationMs
        inputTokens      = $inputTokens
        outputTokens     = $outputTokens
        cacheReadTokens  = $cacheReadTokens
        tokenTrials      = $tokenTrials
        trials           = $trials
        stimuliPassed    = $stimuliPassed
        stimuliFailed    = $stimuliFailed
        resultsPath      = $jsonl.FullName
        perStimulus      = $perStimulus
        failedOrErroredTrials = @($failedOrErroredTrials)
        trialDiagnostics = @($trialDiagnostics)
        recordIssues = @($recordIssues)
    }
}

function Get-VallyExitCategory {
    <#
    .SYNOPSIS
    Classifies a process result without returning untrusted output.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][int]$ExitCode,
        [AllowEmptyString()][string]$OutputText = ''
    )

    if ($ExitCode -eq 0) { return 'success' }
    $category = switch -Regex ($OutputText) {
        '(?i)\b(401|403|unauthorized|forbidden|authentication)\b' { 'authentication'; break }
        '(?i)\bmodel\b[^\r\n]*(not supported|unsupported|not found|unavailable|not available|not enabled)' { 'model-unavailable'; break }
        '(?i)\b(429|rate[ -]?limit|too\s+many\s+requests|quota)\b' { 'rate-limited'; break }
        '(?i)\b(timeout|timed out|ETIMEDOUT|deadline\s+exceeded)\b' { 'timeout'; break }
        '(?i)\b(ECONNRESET|ECONNREFUSED|ECONNABORTED|ENOTFOUND|EPIPE|fetch failed|socket\s+hang\s+up|connection\s+(?:is\s+|got\s+)?(?:disposed|closed)|bad\s+gateway|service\s+unavailable|stream\s+error|502|503|504)\b' { 'connection'; break }
        default { 'unknown' }
    }
    return $category
}

function Resolve-VallyCommandPath {
    <#
    .SYNOPSIS
    Resolves a vally command name to the path every invocation path runs.

    .DESCRIPTION
    Aliases and functions exist only in the session that defined them, so a child
    process or parallel runspace that looked up the command by name could miss a
    session alias and fall back to whatever else is on PATH. Resolving once here, and
    from every invocation path, makes serial and sharded runs start the same
    executable.

    An alias resolves to its target's path when the target is an application or
    script, and to its definition otherwise. An application or script resolves to its
    path. Any other command type returns the input name. A missing command writes a
    non-terminating error and returns the input name, so callers choose whether that
    is fatal through -ErrorAction.

    .PARAMETER Name
    Command name or path to resolve.

    .OUTPUTS
    [string] Executable or script path, alias definition, or the input name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $false)]
        [ValidateNotNullOrEmpty()]
        [string]$Name = 'vally'
    )

    $pathTypes = @(
        [System.Management.Automation.CommandTypes]::Application,
        [System.Management.Automation.CommandTypes]::ExternalScript
    )
    $info = Get-Command -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $info) {
        Write-Error -Message "Command '$Name' was not found." -Category ObjectNotFound -TargetObject $Name
        return $Name
    }
    if ($info.CommandType -eq [System.Management.Automation.CommandTypes]::Alias) {
        $target = $info.ResolvedCommand
        if ($target -and $target.CommandType -in $pathTypes -and $target.Source) {
            return [string]$target.Source
        }
        return [string]$info.Definition
    }
    if ($info.CommandType -in $pathTypes) {
        return [string]$info.Source
    }
    return $Name
}

function Invoke-VallyProcess {
    <#
    .SYNOPSIS
    Runs a Vally command while withholding child output and emitting trusted progress.

    .DESCRIPTION
    Drains stdout and stderr asynchronously, writes their complete contents only to
    an optional runner-local log, emits allowlisted start, heartbeat, and completion
    records, preserves the exact exit code, and terminates the child tree when asked.

    .OUTPUTS
    [hashtable] ExitCode, ExitCategory, ElapsedMilliseconds, and sanitized Worker.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$Command = 'vally',
        [string]$LogPath,
        [switch]$AppendLog,
        [Parameter(Mandatory = $true)]
        [ValidateSet('plan', 'ordinary-eval', 'output-moderation', 'materialize', 'baseline-eval', 'customized-eval', 'compare', 'merge')]
        [string]$Phase,
        [Parameter(Mandatory = $true)][ValidateNotNullOrEmpty()][string]$Worker,
        [ValidateRange(1, 100)][int]$Attempt = 1,
        [ValidateRange(1, 3600)][int]$HeartbeatIntervalSeconds = 60,
        [scriptblock]$ShouldCancel
    )

    $safeWorker = ($Worker -replace '[^A-Za-z0-9._:-]', '_')
    if ($safeWorker.Length -gt 80) { $safeWorker = $safeWorker.Substring(0, 80) }
    $wrapper = @'
$commandName = $args[0]
$commandArguments = if ($args.Count -gt 1) { @($args[1..($args.Count - 1)]) } else { @() }
$exitCode = 0
try {
    & $commandName @commandArguments 2>&1
    if ($null -ne $LASTEXITCODE) { $exitCode = $LASTEXITCODE }
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    $exitCode = 1
}
exit $exitCode
'@

    $resolvedCommand = Resolve-VallyCommandPath -Name $Command -ErrorAction Stop

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = (Get-Command pwsh -ErrorAction Stop).Source
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $startInfo.ArgumentList.Add('-NoProfile')
    $startInfo.ArgumentList.Add('-CommandWithArgs')
    $startInfo.ArgumentList.Add($wrapper)
    $startInfo.ArgumentList.Add($resolvedCommand)
    foreach ($argument in $Arguments) { $startInfo.ArgumentList.Add($argument) }

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    $started = $false
    $stopwatch = $null
    try {
        if (-not $process.Start()) { throw "Could not start command '$Command'." }
        $started = $true
        $standardOutput = $process.StandardOutput.ReadToEndAsync()
        $standardError = $process.StandardError.ReadToEndAsync()
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $nextHeartbeat = $HeartbeatIntervalSeconds
        Write-Host "Vally progress: event=phase-start phase=$Phase worker=$safeWorker attempt=$Attempt elapsedSeconds=0 exitCategory=unknown" -ForegroundColor DarkGray

        while (-not $process.WaitForExit(250)) {
            if ($ShouldCancel -and (& $ShouldCancel)) {
                throw [System.OperationCanceledException]::new('Vally process execution was interrupted.')
            }
            if ($stopwatch.Elapsed.TotalSeconds -ge $nextHeartbeat) {
                $elapsedSeconds = [math]::Floor($stopwatch.Elapsed.TotalSeconds)
                Write-Host "Vally progress: event=heartbeat phase=$Phase worker=$safeWorker attempt=$Attempt elapsedSeconds=$elapsedSeconds exitCategory=unknown" -ForegroundColor DarkGray
                $nextHeartbeat += $HeartbeatIntervalSeconds
            }
        }

        $process.WaitForExit()
        $stopwatch.Stop()
        $stdoutText = $standardOutput.GetAwaiter().GetResult()
        $stderrText = $standardError.GetAwaiter().GetResult()
        $exitCode = $process.ExitCode
        $combinedText = "$stdoutText`n$stderrText"
        $exitCategory = Get-VallyExitCategory -ExitCode $exitCode -OutputText $combinedText
        $elapsedSeconds = [math]::Floor($stopwatch.Elapsed.TotalSeconds)
        Write-Host "Vally progress: event=phase-complete phase=$Phase worker=$safeWorker attempt=$Attempt elapsedSeconds=$elapsedSeconds exitCategory=$exitCategory" -ForegroundColor DarkGray

        if ($LogPath) {
            $directory = Split-Path -Parent $LogPath
            if ($directory -and -not (Test-Path -LiteralPath $directory)) {
                New-Item -ItemType Directory -Path $directory -Force | Out-Null
            }
            $lines = @(
                foreach ($text in @($stdoutText, $stderrText)) {
                    if ([string]::IsNullOrEmpty($text)) { continue }
                    @($text -split '\r?\n') | Where-Object { $_.Length -gt 0 }
                }
            )
            if ($AppendLog) { Add-Content -LiteralPath $LogPath -Value $lines -Encoding utf8NoBOM }
            else { Set-Content -LiteralPath $LogPath -Value $lines -Encoding utf8NoBOM }
        }

        return @{
            ExitCode           = $exitCode
            ExitCategory       = $exitCategory
            ElapsedMilliseconds = [int64]$stopwatch.ElapsedMilliseconds
            Worker             = $safeWorker
        }
    }
    finally {
        if ($started -and -not $process.HasExited) {
            $process.Kill($true)
            $process.WaitForExit()
        }
        if ($stopwatch -and $stopwatch.IsRunning) { $stopwatch.Stop() }
        $process.Dispose()
    }
}

function Get-VallyComparisonRecordCount {
    <#
    .SYNOPSIS
    Counts parseable comparison records in a `vally compare --output` JSONL file.

    .DESCRIPTION
    Returns zero for a missing or unreadable file. Unparseable lines and records of
    any other type are ignored, so the count answers only whether the judge produced
    at least one usable comparison record.

    .PARAMETER Path
    Comparison JSONL path.

    .OUTPUTS
    [int] Number of `type: "comparison"` records.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return 0 }
    $count = 0
    try {
        foreach ($line in [System.IO.File]::ReadLines($Path)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
            }
            catch {
                continue
            }
            if ($record -is [System.Collections.IDictionary] -and $record['type'] -eq 'comparison') { $count++ }
        }
    }
    catch {
        return 0
    }
    return $count
}

function Test-VallyCompareRetryEligibility {
    <#
    .SYNOPSIS
    Decides whether one failed compare attempt may be repeated.

    .DESCRIPTION
    A retry is allowed only for the first attempt, only when it failed, and only when
    it produced no comparison record. A partial result is never replaced, so a retry
    cannot hide a judged outcome; it only recovers a process that yielded nothing.

    .PARAMETER Attempt
    Attempt ordinal that just completed.

    .PARAMETER ExitCode
    Exit code of that attempt, or a negative sentinel when the worker failed before
    a process result existed.

    .PARAMETER ComparisonRecordCount
    Parseable comparison records the attempt wrote.

    .OUTPUTS
    [bool] True when exactly one further attempt is allowed.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)][int]$Attempt,
        [Parameter(Mandatory = $true)][int]$ExitCode,
        [Parameter(Mandatory = $true)][int]$ComparisonRecordCount
    )

    return ($Attempt -eq 1 -and $ExitCode -ne 0 -and $ComparisonRecordCount -eq 0)
}

function Invoke-VallyCompareShard {
    <#
    .SYNOPSIS
    Runs one `vally compare` shard with at most one retry and returns structured attempts.

    .DESCRIPTION
    Every attempt returns a result object even when the process could not be started
    or the wrapper threw, so the caller can account for timing, logs, and run health
    from data rather than from an exception that escaped a parallel worker. Output is
    removed before each attempt so a stale file cannot be counted as fresh evidence,
    and a retry appends to the same withheld log.

    .PARAMETER Command
    Resolved vally executable or script path.

    .PARAMETER Arguments
    Complete compare arguments, including `--output` for this shard.

    .PARAMETER OutputPath
    The shard's `--output` path.

    .PARAMETER LogPath
    Withheld runner-local log for the shard.

    .PARAMETER Worker
    Sanitized worker identifier for trusted progress.

    .PARAMETER Shard
    One-based shard number.

    .PARAMETER HeartbeatIntervalSeconds
    Trusted heartbeat interval.

    .OUTPUTS
    [pscustomobject[]] One object per attempt with Shard, Attempt, Worker, ExitCode,
    ExitCategory, ElapsedSeconds, LogPath, OutputPath, and ComparisonRecords.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)][ValidateNotNullOrEmpty()][string]$Command,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][ValidateNotNullOrEmpty()][string]$OutputPath,
        [Parameter(Mandatory = $true)][ValidateNotNullOrEmpty()][string]$LogPath,
        [Parameter(Mandatory = $true)][ValidateNotNullOrEmpty()][string]$Worker,
        [Parameter(Mandatory = $true)][ValidateRange(1, 100)][int]$Shard,
        [ValidateRange(1, 3600)][int]$HeartbeatIntervalSeconds = 60
    )

    $attempts = [System.Collections.Generic.List[object]]::new()
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        if (Test-Path -LiteralPath $OutputPath -PathType Leaf) {
            Remove-Item -LiteralPath $OutputPath -Force -ErrorAction SilentlyContinue
        }
        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $exitCode = -1
        $exitCategory = 'worker-error'
        $safeWorker = $Worker
        try {
            $processResult = Invoke-VallyProcess `
                -Command $Command `
                -Arguments $Arguments `
                -LogPath $LogPath `
                -AppendLog:($attempt -gt 1) `
                -Phase 'compare' `
                -Worker $Worker `
                -Attempt $attempt `
                -HeartbeatIntervalSeconds $HeartbeatIntervalSeconds
            $exitCode = [int]$processResult.ExitCode
            $exitCategory = [string]$processResult.ExitCategory
            $safeWorker = [string]$processResult.Worker
        }
        catch {
            # The exception text can carry arbitrary paths or child output, so only the
            # fixed category is retained.
            $exitCode = -1
            $exitCategory = 'worker-error'
        }
        finally {
            $stopwatch.Stop()
        }

        $records = Get-VallyComparisonRecordCount -Path $OutputPath
        $attempts.Add([pscustomobject]@{
                Shard             = $Shard
                Attempt           = $attempt
                Worker            = $safeWorker
                ExitCode          = $exitCode
                ExitCategory      = $exitCategory
                ElapsedSeconds    = [math]::Round($stopwatch.Elapsed.TotalSeconds, 3)
                LogPath           = $LogPath
                OutputPath        = $OutputPath
                ComparisonRecords = $records
            })

        if (-not (Test-VallyCompareRetryEligibility -Attempt $attempt -ExitCode $exitCode -ComparisonRecordCount $records)) {
            break
        }
    }
    return $attempts.ToArray()
}

function Test-VallyTrialHasRecoverableError {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        $Record
    )

    if ($Record -isnot [System.Collections.IDictionary] -or $Record['type'] -cne 'trial-result') { return $false }
    if ($Record['status'] -ceq 'error') { return $true }
    $gradeResult = $Record['gradeResult']
    if ($gradeResult -is [System.Collections.IDictionary]) {
        if ($gradeResult['status'] -ceq 'error') { return $true }
        foreach ($detail in @($gradeResult['details'])) {
            if ($detail -is [System.Collections.IDictionary] -and $detail['status'] -ceq 'error') { return $true }
        }
    }
    return $false
}

function Get-ErroredTrialRecord {
    <#
    .SYNOPSIS
        Lists the executor-errored or grading-errored trials in a run's results.jsonl.
    .DESCRIPTION
        A trial that errored during execution or during LLM-judge grading leaves an
        integrity gap in the evidence gates. Returns `trial-result` records with
        `status: error` or a `gradeResult` / grader detail `status: error` that carry
        a stimulus name and an integer trial index; clean failures and malformed lines
        stay with the existing gates.
    .PARAMETER RunDir
        Run directory holding results.jsonl, or null when the run produced none.
    .OUTPUTS
        [pscustomobject[]] Stimulus and TrialIndex for each errored trial.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir
    )

    if ([string]::IsNullOrWhiteSpace($RunDir)) { return @() }
    $path = Join-Path $RunDir 'results.jsonl'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return @() }

    $errored = [System.Collections.Generic.List[object]]::new()
    foreach ($line in [System.IO.File]::ReadLines($path)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
        }
        catch {
            continue
        }
        if (-not (Test-VallyTrialHasRecoverableError -Record $record)) { continue }
        $stimulus = $record['stimulus']
        $trialIndex = $record['trialIndex']
        if ($stimulus -isnot [string] -or [string]::IsNullOrWhiteSpace($stimulus)) { continue }
        if ($trialIndex -isnot [int] -and $trialIndex -isnot [long]) { continue }
        $errored.Add([pscustomobject]@{ Stimulus = $stimulus; TrialIndex = [int]$trialIndex })
    }
    return $errored.ToArray()
}

function New-RecoveryEvalSpec {
    <#
    .SYNOPSIS
        Writes a copy of an eval spec that keeps only the named stimuli.
    .DESCRIPTION
        Vally selects stimuli by tag, not by name, so recovery runs a filtered copy of
        the variant spec. The copy sits beside the source because stimulus file sources
        resolve relative to the spec. It is serialized as JSON, which YAML parsers read
        unchanged, so anchors are already resolved and scalar types survive exactly.
    .PARAMETER SpecPath
        Source eval spec path.
    .PARAMETER StimulusName
        Stimulus names to keep.
    .PARAMETER Label
        File-name-safe label that makes the copy unique.
    .OUTPUTS
        [string] Path of the written spec.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SpecPath,

        [Parameter(Mandatory)]
        [string[]]$StimulusName,

        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9._-]+$')]
        [string]$Label
    )

    Import-Module powershell-yaml -ErrorAction Stop | Out-Null
    $spec = ConvertFrom-Yaml (Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8) -Ordered
    $wanted = [System.Collections.Generic.HashSet[string]]::new([string[]]@($StimulusName), [System.StringComparer]::Ordinal)
    $kept = @(@($spec['stimuli']) | Where-Object { $_ -is [System.Collections.IDictionary] -and $wanted.Contains([string]$_['name']) })
    if ($kept.Count -ne $wanted.Count) {
        throw "Recovery spec could not find every requested stimulus in '$SpecPath'."
    }
    $spec['stimuli'] = $kept
    $path = Join-Path (Split-Path -Parent $SpecPath) ".recovery-$Label.eval.yaml"
    if ($PSCmdlet.ShouldProcess($path, 'Write recovery eval spec')) {
        [System.IO.File]::WriteAllText($path, ($spec | ConvertTo-Json -Depth 100), [System.Text.UTF8Encoding]::new($false))
    }
    return $path
}

function Merge-RecoveredTrial {
    <#
    .SYNOPSIS
        Copies a run directory with errored trials replaced by recovered ones.
    .DESCRIPTION
        Each errored trial-result line is replaced by an unused successful trial for the
        same stimulus from the recovery run. The replacement keeps its own trajectory and
        grades and takes the errored trial's run, item, file, and trial identity, so every
        population the evidence gates reconcile stays the one the run declared. Unrecovered
        errored lines stay in place, and the run-summary line stops reporting execution
        errors only when none remain.
    .PARAMETER RunDir
        Run directory whose errored trials are replaced.
    .PARAMETER RecoveryRunDir
        Run directory of the filtered recovery eval, or null when it produced none.
    .PARAMETER DestinationDir
        Directory that receives the merged run; replaced when it exists.
    .OUTPUTS
        [hashtable] RunDir, Replaced, and Remaining.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$RunDir,

        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RecoveryRunDir,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DestinationDir
    )

    $replacements = @{}
    $recoveryPath = if ([string]::IsNullOrWhiteSpace($RecoveryRunDir)) { $null } else { Join-Path $RecoveryRunDir 'results.jsonl' }
    if ($recoveryPath -and (Test-Path -LiteralPath $recoveryPath -PathType Leaf)) {
        foreach ($line in [System.IO.File]::ReadLines($recoveryPath)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
            }
            catch {
                continue
            }
            if ($record -isnot [System.Collections.IDictionary] -or $record['type'] -cne 'trial-result' -or
                $record['status'] -cne 'success' -or (Test-VallyTrialHasRecoverableError -Record $record) -or
                $record['stimulus'] -isnot [string] -or $record['trajectory'] -isnot [System.Collections.IDictionary]) { continue }
            if (-not $replacements.ContainsKey($record['stimulus'])) {
                $replacements[$record['stimulus']] = [System.Collections.Generic.Queue[string]]::new()
            }
            $replacements[$record['stimulus']].Enqueue($line)
        }
    }

    $jsonOptions = [System.Text.Json.JsonSerializerOptions]::new()
    $jsonOptions.Encoder = [System.Text.Encodings.Web.JavaScriptEncoder]::UnsafeRelaxedJsonEscaping
    $merged = [System.Collections.Generic.List[string]]::new()
    $summaryIndex = -1
    $replaced = 0
    $remaining = 0
    foreach ($line in [System.IO.File]::ReadLines((Join-Path $RunDir 'results.jsonl'))) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
        }
        catch {
            $merged.Add($line)
            continue
        }
        if ($record -is [System.Collections.IDictionary] -and $record['type'] -ceq 'run-summary') {
            $summaryIndex = $merged.Count
        }
        elseif (Test-VallyTrialHasRecoverableError -Record $record) {
            $queue = $replacements[[string]$record['stimulus']]
            $trialIndex = $record['trialIndex']
            if ($queue -and $queue.Count -gt 0 -and ($trialIndex -is [int] -or $trialIndex -is [long])) {
                $node = [System.Text.Json.Nodes.JsonNode]::Parse($queue.Dequeue())
                foreach ($field in @('runId', 'itemId', 'evalFilePath')) {
                    if ($record[$field] -is [string]) { $node[$field] = [System.Text.Json.Nodes.JsonValue]::Create([string]$record[$field]) }
                }
                $node['trialIndex'] = [System.Text.Json.Nodes.JsonValue]::Create([int]$trialIndex)
                if ($record['totalTrials'] -is [int] -or $record['totalTrials'] -is [long]) {
                    $node['totalTrials'] = [System.Text.Json.Nodes.JsonValue]::Create([int]$record['totalTrials'])
                }
                $merged.Add($node.ToJsonString($jsonOptions))
                $replaced++
                continue
            }
            $remaining++
        }
        $merged.Add($line)
    }

    if ($summaryIndex -ge 0 -and $replaced -gt 0 -and $remaining -eq 0) {
        $summary = [System.Text.Json.Nodes.JsonNode]::Parse($merged[$summaryIndex])
        $summary['hadExecutionErrors'] = [System.Text.Json.Nodes.JsonValue]::Create($false)
        if ($null -ne $summary['hadGradingErrors']) {
            $summary['hadGradingErrors'] = [System.Text.Json.Nodes.JsonValue]::Create($false)
        }
        $evals = $summary['evals']
        if ($evals -is [System.Text.Json.Nodes.JsonArray]) {
            foreach ($entry in $evals) {
                if ($entry -is [System.Text.Json.Nodes.JsonObject]) {
                    $entry['hadExecutionErrors'] = [System.Text.Json.Nodes.JsonValue]::Create($false)
                    if ($null -ne $entry['hadGradingErrors']) {
                        $entry['hadGradingErrors'] = [System.Text.Json.Nodes.JsonValue]::Create($false)
                    }
                }
            }
        }
        $merged[$summaryIndex] = $summary.ToJsonString($jsonOptions)
    }

    if (Test-Path -LiteralPath $DestinationDir) {
        Remove-Item -LiteralPath $DestinationDir -Recurse -Force
    }
    Copy-Item -LiteralPath $RunDir -Destination $DestinationDir -Recurse
    [System.IO.File]::WriteAllLines((Join-Path $DestinationDir 'results.jsonl'), $merged, [System.Text.UTF8Encoding]::new($false))
    return @{ RunDir = $DestinationDir; Replaced = $replaced; Remaining = $remaining }
}

function Invoke-ErroredTrialRecovery {
    <#
    .SYNOPSIS
        Re-runs executor-errored trials and splices successful ones into a run copy.
    .DESCRIPTION
        Transient executor failures such as rate limits and dropped sessions leave trials
        without a trajectory, and every population the evidence gates reconcile then reports
        a hole. When the errored share is at most MaxErroredFraction of the expected
        trials, only the affected stimuli are re-run through a filtered copy of the spec,
        and each errored trial is replaced by a successful recovery trial, for at most
        MaxRounds rounds. A larger share points at the run rather than a transient fault,
        so it stays with the existing gates. Recovery never fails the caller: an
        unexpected error leaves the last complete run directory in place.
    .PARAMETER RunDir
        Run directory to repair, or null when the run produced none.
    .PARAMETER Arguments
        The `vally eval` arguments that produced the run.
    .PARAMETER SpecPath
        Absolute path of the spec those arguments name.
    .PARAMETER WorkRoot
        Directory that receives recovery runs and merged run copies.
    .PARAMETER Phase
        Eval phase that produced the run.
    .PARAMETER Worker
        Worker label for progress records.
    .PARAMETER ExpectedTrials
        Trial population the run declared.
    .PARAMETER LogPath
        Log that recovery invocations append to.
    .PARAMETER HeartbeatIntervalSeconds
        Trusted heartbeat interval.
    .PARAMETER Command
        Vally command the recovery invocations run.
    .PARAMETER MaxRounds
        Recovery rounds allowed.
    .PARAMETER MaxErroredFraction
        Largest errored share of ExpectedTrials that is treated as transient.
    .PARAMETER RecoveryWorkers
        Concurrent worker count used during recovery invocations.
    .PARAMETER RetryDelaySeconds
        Base delay in seconds before recovery rounds when rate-limited or timed out.
    .OUTPUTS
        [hashtable] RunDir, Errored, Recovered, Remaining, and Attempts.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir,

        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$SpecPath,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$WorkRoot,

        [Parameter(Mandatory)]
        [ValidateSet('ordinary-eval', 'baseline-eval', 'customized-eval')]
        [string]$Phase,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Worker,

        [Parameter(Mandatory)]
        [int]$ExpectedTrials,

        [string]$LogPath,

        [ValidateRange(1, 3600)]
        [int]$HeartbeatIntervalSeconds = 60,

        [ValidateNotNullOrEmpty()]
        [string]$Command = 'vally',

        [ValidateRange(1, 5)]
        [int]$MaxRounds = 2,

        [ValidateRange(0.0, 1.0)]
        [double]$MaxErroredFraction = 0.2,

        [ValidateRange(1, 64)]
        [int]$RecoveryWorkers = 2,

        [ValidateRange(0, 300)]
        [int]$RetryDelaySeconds = 0
    )

    $errored = @(Get-ErroredTrialRecord -RunDir $RunDir)
    $result = @{ RunDir = $RunDir; Errored = $errored.Count; Recovered = 0; Remaining = $errored.Count; Attempts = @() }
    if ($errored.Count -eq 0) { return $result }
    if ($ExpectedTrials -le 0 -or ($errored.Count / $ExpectedTrials) -gt $MaxErroredFraction) {
        Write-Host "   Trial recovery: $($errored.Count) errored trial(s) exceed the recovery limit; leaving them to the gates" -ForegroundColor Yellow
        return $result
    }

    $attempts = [System.Collections.Generic.List[object]]::new()
    $currentDir = $RunDir
    $safeWorker = ($Worker -replace '[^A-Za-z0-9._-]', '_')
    $lastExitCategory = 'unknown'
    for ($round = 1; $round -le $MaxRounds -and $errored.Count -gt 0; $round++) {
        if ($RetryDelaySeconds -gt 0 -and ($round -eq 1 -or $lastExitCategory -ne 'success')) {
            $delay = [Math]::Min(60, $RetryDelaySeconds * $round)
            Write-Host "   Trial recovery: waiting ${delay}s before round $round to ease rate-limit pressure" -ForegroundColor DarkGray
            Start-Sleep -Seconds $delay
        }
        $groups = @($errored | Group-Object -Property Stimulus)
        $runs = [int](($groups | Measure-Object -Property Count -Maximum).Maximum)
        $outputDir = Join-Path $WorkRoot "$Phase-recovery-$round"
        $specCopy = $null
        try {
            $specCopy = New-RecoveryEvalSpec -SpecPath $SpecPath -StimulusName @($groups.Name) -Label "$Phase-$safeWorker-$round"
            $recoveryArguments = [System.Collections.Generic.List[string]]::new()
            $sawWorkers = $false
            for ($i = 0; $i -lt $Arguments.Count; $i++) {
                if ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--eval-spec') {
                    $recoveryArguments.Add('--eval-spec')
                    $recoveryArguments.Add($specCopy)
                    $i++
                }
                elseif ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--output-dir') {
                    $recoveryArguments.Add('--output-dir')
                    $recoveryArguments.Add($outputDir)
                    $i++
                }
                elseif ($i + 1 -lt $Arguments.Count -and $Arguments[$i] -ceq '--workers') {
                    $recoveryArguments.Add('--workers')
                    $recoveryArguments.Add([string]$RecoveryWorkers)
                    $sawWorkers = $true
                    $i++
                }
                else {
                    $recoveryArguments.Add($Arguments[$i])
                }
            }
            if (-not $sawWorkers) {
                $recoveryArguments.Add('--workers')
                $recoveryArguments.Add([string]$RecoveryWorkers)
            }
            $recoveryArguments.Add('--runs')
            $recoveryArguments.Add([string]$runs)
            Write-Host "   Trial recovery: re-running $($errored.Count) errored trial(s) across $($groups.Count) stimulus/stimuli (round $round)" -ForegroundColor Yellow
            $process = Invoke-VallyProcess `
                -Command $Command `
                -Arguments $recoveryArguments.ToArray() `
                -LogPath $LogPath `
                -AppendLog `
                -Phase $Phase `
                -Worker "${Worker}:recovery" `
                -Attempt $round `
                -HeartbeatIntervalSeconds $HeartbeatIntervalSeconds
            $lastExitCategory = [string]$process.ExitCategory
            $attempts.Add([ordered]@{
                    phase          = $Phase
                    worker         = $process.Worker
                    attempt        = $round
                    elapsedSeconds = [math]::Round($process.ElapsedMilliseconds / 1000, 3)
                    exitCategory   = $process.ExitCategory
                })
            $recoveryRunDir = Resolve-VallyRunDir -OutputDir $outputDir
            if ($recoveryRunDir) {
                $merge = Merge-RecoveredTrial -RunDir $currentDir -RecoveryRunDir $recoveryRunDir -DestinationDir (Join-Path $WorkRoot "$Phase-recovered-$round")
                $currentDir = $merge.RunDir
                $result.Recovered += $merge.Replaced
            }
        }
        catch {
            Write-Host "   Trial recovery stopped: $($_.Exception.Message)" -ForegroundColor Yellow
            break
        }
        finally {
            if ($specCopy -and (Test-Path -LiteralPath $specCopy)) { Remove-Item -LiteralPath $specCopy -Force -ErrorAction SilentlyContinue }
        }
        $errored = @(Get-ErroredTrialRecord -RunDir $currentDir)
    }

    $result.RunDir = $currentDir
    $result.Remaining = $errored.Count
    $result.Attempts = $attempts.ToArray()
    Write-Host "   Trial recovery: $($result.Recovered) of $($result.Errored) errored trial(s) recovered" -ForegroundColor DarkGray
    return $result
}

function Get-VallyRecoveredExitCode {
    <#
    .SYNOPSIS
        Returns the exit code a run reports once recovery replaced its errored trials.
    .DESCRIPTION
        `vally eval` exits nonzero when any trial errors, so a run whose errored trials
        were all replaced would otherwise keep a stale failing code. The code is cleared
        only when recovery replaced every errored trial and the merged run-summary reports
        no execution, grading, or eval errors. Any other nonzero exit is kept.
    .PARAMETER ExitCode
        Exit code of the original `vally eval` invocation.
    .PARAMETER Recovery
        Result of Invoke-ErroredTrialRecovery for that run.
    .PARAMETER RunDir
        Run directory the recovery returned.
    .OUTPUTS
        [int] The effective exit code.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [int]$ExitCode,

        [Parameter(Mandatory)]
        [AllowNull()]
        [hashtable]$Recovery,

        [Parameter(Mandatory)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$RunDir
    )

    if ($ExitCode -eq 0 -or $null -eq $Recovery -or [int]$Recovery.Recovered -le 0 -or [int]$Recovery.Remaining -gt 0) { return $ExitCode }
    if ([string]::IsNullOrWhiteSpace($RunDir)) { return $ExitCode }
    $path = Join-Path $RunDir 'results.jsonl'
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $ExitCode }
    foreach ($line in [System.IO.File]::ReadLines($path)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $record = ConvertFrom-Json -InputObject $line -AsHashtable -Depth 100 -ErrorAction Stop
        }
        catch {
            continue
        }
        if ($record -isnot [System.Collections.IDictionary] -or $record['type'] -cne 'run-summary') { continue }
        if ($record['hadExecutionErrors'] -ne $false -or $record['hadGradingErrors'] -eq $true) { return $ExitCode }
        foreach ($entry in @($record['evals'])) {
            if ($entry -is [System.Collections.IDictionary] -and ($entry['hadExecutionErrors'] -eq $true -or $entry['hadGradingErrors'] -eq $true -or $null -ne $entry['error'])) {
                return $ExitCode
            }
        }
        return 0
    }
    return $ExitCode
}

function Invoke-VallySpec {
    <#
    .SYNOPSIS
    Runs `vally eval` for a single spec and returns aggregated outcomes.

    .DESCRIPTION
    Invokes the configured vally executable with `eval --eval-spec --model
    --output-dir`, captures stdout/stderr (optionally tee'd to a log file),
    resolves the timestamped run directory under `OutputDir`, and aggregates
    the `results.jsonl` via `Read-VallyResultsJsonl`.

    .PARAMETER SpecPath
    Path to the eval spec YAML file.

    .PARAMETER OutputDir
    Directory passed to `vally eval --output-dir`. Created if it does not exist.

    .PARAMETER Model
    Model passed to `vally eval --model`.

    .PARAMETER VallyCommand
    Path or name of the vally executable. Defaults to `vally`. Tests override
    this with the stub fixture path.

    .PARAMETER LogPath
    Optional path to tee stdout/stderr to a log file.

    .PARAMETER Tag
    Optional `kind=slug` filter passed to `vally eval --tag`. Scopes execution
    to the stimuli whose `tags.<kind>` matches the slug. Used when a single
    shared spec is backlinked by multiple artifacts so each artifact runs only
    its own stimuli.

    .PARAMETER Workers
    Concurrent stimulus sessions passed to `vally eval --workers`. Vally's own
    default is 5. Useful concurrency is capped by the batch size, which is the
    tag-filtered stimulus count multiplied by `defaults.runs`, so raising this
    past that product yields nothing.

    .OUTPUTS
    [hashtable] `@{ specPath; exitCode; runDir; assertionsPassed; assertionsFailed; durationMs; inputTokens; outputTokens; cacheReadTokens; tokenTrials; trials; resultsPath; perStimulus; failedOrErroredTrials; tag }`.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$SpecPath,
        [Parameter(Mandatory = $true)][string]$OutputDir,
        [Parameter(Mandatory = $true)][string]$Model,
        [string]$VallyCommand = 'vally',
        [string]$LogPath,
        [string]$Tag,
        [ValidateRange(1, 64)][int]$Workers = 3,
        [int]$MaxErroredRetries = 2,
        [string]$RunKey,
        [string]$InputDigest,
        [string]$Worker,
        [string]$ReasoningEffort,
        [ValidateRange(0, 300)][int]$RetryDelaySeconds = 15,
        [ValidateRange(1, 3600)][int]$HeartbeatIntervalSeconds = 60
    )

    if (-not (Test-Path -LiteralPath $OutputDir)) {
        New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    }

    $vallyArgs = @(
        'eval'
        '--eval-spec', $SpecPath
        '--model', $Model
        '--output-dir', $OutputDir
        '--workers', $Workers
    )
    if (-not [string]::IsNullOrWhiteSpace($ReasoningEffort)) {
        $vallyArgs += @('--reasoning-effort', $ReasoningEffort)
    }
    if (-not [string]::IsNullOrWhiteSpace($Tag)) {
        $vallyArgs += @('--tag', $Tag)
    }

    $threshold = Get-VallySpecThreshold -SpecPath $SpecPath
    $configuration = Get-VallyDiagnosticConfiguration -SpecPath $SpecPath -Tag $Tag
    $specLabel = Split-Path -Leaf $SpecPath
    if ([string]::IsNullOrWhiteSpace($RunKey)) {
        $RunKey = if ($Tag) { "$specLabel|$Tag" } else { $specLabel }
    }
    if ([string]::IsNullOrWhiteSpace($Worker)) {
        $Worker = if ([string]::IsNullOrWhiteSpace($Tag)) { $specLabel } else { $Tag }
    }
    $maxAttempts = [Math]::Max(1, $MaxErroredRetries + 1)
    $phaseTimings = [System.Collections.Generic.List[object]]::new()
    $attempts = [System.Collections.Generic.List[object]]::new()
    $best = $null
    $attempt = 0

    while ($attempt -lt $maxAttempts) {
        $attempt++
        $attemptOutput = Join-Path $OutputDir ('attempt-{0:D2}-{1}' -f $attempt, [Guid]::NewGuid().ToString('N'))
        $vallyArgs[[array]::IndexOf($vallyArgs, '--output-dir') + 1] = $attemptOutput
        $processResult = Invoke-VallyProcess `
            -Command $VallyCommand `
            -Arguments $vallyArgs `
            -LogPath $LogPath `
            -AppendLog:($attempt -gt 1) `
            -Phase 'ordinary-eval' `
            -Worker $Worker `
            -Attempt $attempt `
            -HeartbeatIntervalSeconds $HeartbeatIntervalSeconds
        $phaseTimings.Add([ordered]@{
                phase          = 'ordinary-eval'
                worker         = $processResult.Worker
                attempt        = $attempt
                elapsedSeconds = [math]::Round($processResult.ElapsedMilliseconds / 1000, 3)
                exitCategory   = $processResult.ExitCategory
            })

        $runDir = Resolve-VallyRunDir -OutputDir $attemptOutput
        $expectedTrials = 0
        foreach ($expected in @($configuration.stimuli.Values)) { $expectedTrials += [int]$expected.runs }
        $allowExtendedRecovery = $processResult.ExitCategory -ne 'model-unavailable'
        $effectiveRetryDelay = if ($PSBoundParameters.ContainsKey('RetryDelaySeconds') -or $VallyCommand -eq 'vally') { $RetryDelaySeconds } else { 0 }
        $recoveryFraction = if ($allowExtendedRecovery) { 0.5 } else { 0.2 }
        $recoveryDelay = if ($allowExtendedRecovery -and $processResult.ExitCode -ne 0) { $effectiveRetryDelay } else { 0 }
        $recovery = Invoke-ErroredTrialRecovery `
            -RunDir $runDir `
            -Arguments $vallyArgs `
            -SpecPath $SpecPath `
            -WorkRoot (Join-Path $attemptOutput 'recovery') `
            -Phase 'ordinary-eval' `
            -Worker $Worker `
            -ExpectedTrials $expectedTrials `
            -LogPath $LogPath `
            -HeartbeatIntervalSeconds $HeartbeatIntervalSeconds `
            -Command $VallyCommand `
            -MaxRounds 3 `
            -MaxErroredFraction $recoveryFraction `
            -RecoveryWorkers 2 `
            -RetryDelaySeconds $recoveryDelay
        foreach ($recoveryAttempt in @($recovery.Attempts)) { $phaseTimings.Add($recoveryAttempt) }
        $runDir = $recovery.RunDir
        $attemptExitCode = Get-VallyRecoveredExitCode -ExitCode $processResult.ExitCode -Recovery $recovery -RunDir $runDir
        $aggregate = Read-VallyResultsJsonl -RunDir $runDir -Threshold $threshold -ExpectedStimuli $configuration.stimuli

        $candidate = @{
            attempt   = $attempt
            exitCode  = $attemptExitCode
            runDir    = $runDir
            aggregate = $aggregate
            elapsedMs = [int]$processResult.ElapsedMilliseconds
        }
        $attempts.Add([ordered]@{
            runKey = $RunKey
            ordinal = $attempt
            selected = $false
            selectionReason = $null
            exitCategory = $processResult.ExitCategory
            assertionsPassed = [int]$aggregate.assertionsPassed
            assertionsFailed = [int]$aggregate.assertionsFailed
            erroredTrials = [int]$aggregate.errored
            observedTrials = [int]$aggregate.trials
            recordIssues = @($aggregate.recordIssues)
            perStimulus = @(
                foreach ($name in $configuration.stimuli.Keys) {
                    $bucket = $aggregate.perStimulus[$name]
                    $reliability = if ($bucket) {
                        Measure-VallyMultiTrialMetrics -EvaluatedTrials ([int]$bucket.assertionsPassed + [int]$bucket.assertionsFailed) -PassedTrials ([int]$bucket.assertionsPassed)
                    }
                    else { Measure-VallyMultiTrialMetrics -EvaluatedTrials 0 -PassedTrials 0 }
                    $projection = [ordered]@{
                        stimulusName = $name
                        expectedTrials = [int]$configuration.stimuli[$name].runs
                        observedTrials = if ($bucket) { [int]$bucket.trials } else { 0 }
                        aggregateScore = if ($bucket) { $bucket.aggregateScore } else { $null }
                        aggregatePassed = if ($bucket) { $bucket.aggregatePassed } else { $null }
                    }
                    foreach ($key in $reliability.Keys) { $projection[$key] = $reliability[$key] }
                    $projection
                }
            )
            trials = @($aggregate.trialDiagnostics)
        })
        # Keep the cleanest attempt (fewest errored trials) across retries.
        if ($null -eq $best -or [int]$aggregate.errored -lt [int]$best.aggregate.errored) {
            $best = $candidate
        }

        if ([int]$aggregate.errored -le 0) { break }
        if ($attempt -lt $maxAttempts) {
            if ($allowExtendedRecovery -and $effectiveRetryDelay -gt 0) {
                $retryWait = [Math]::Min(60, $effectiveRetryDelay * $attempt)
                Write-Host "vally: waiting ${retryWait}s after $($processResult.ExitCategory) before retrying '$specLabel'..." -ForegroundColor DarkGray
                Start-Sleep -Seconds $retryWait
            }
            Write-Host "vally: $([int]$aggregate.errored) trial(s) errored for spec '$specLabel'; retrying to obtain a clean count (attempt $attempt of $($maxAttempts - 1) retries)..."
        }
    }

    $exitCode = $best.exitCode
    $runDir = $best.runDir
    $aggregate = $best.aggregate
    foreach ($entry in $attempts) {
        $entry.selected = $entry.ordinal -eq $best.attempt
        $entry.selectionReason = if ($entry.selected) { 'fewest-errors-first-on-tie' }
        elseif ($entry.erroredTrials -gt $best.aggregate.errored) { 'more-errors' }
        else { 'later-tie' }
    }
    $repoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
    $checkout = (& git -C $repoRoot rev-parse HEAD 2>$null | Select-Object -First 1)
    if ($checkout -cnotmatch '^[a-f0-9]{40,64}$') { $checkout = $null }
    $versions = [ordered]@{}
    foreach ($packageName in @('vally', 'vally-cli')) {
        $packagePath = Join-Path $repoRoot "node_modules/@microsoft/$packageName/package.json"
        $versions[$packageName] = if (Test-Path -LiteralPath $packagePath) {
            [string](Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json).version
        } else { $null }
    }

    $durationMs = if ($aggregate.durationMs -gt 0) {
        [int]$aggregate.durationMs
    }
    else {
        [int]$best.elapsedMs
    }

    return @{
        specPath         = $SpecPath
        exitCode         = $exitCode
        runDir           = $runDir
        assertionsPassed = $aggregate.assertionsPassed
        assertionsFailed = $aggregate.assertionsFailed
        erroredTrials    = $aggregate.errored
        durationMs       = $durationMs
        inputTokens      = if ($aggregate.ContainsKey('inputTokens')) { [long]$aggregate.inputTokens } else { [long]0 }
        outputTokens     = if ($aggregate.ContainsKey('outputTokens')) { [long]$aggregate.outputTokens } else { [long]0 }
        cacheReadTokens  = if ($aggregate.ContainsKey('cacheReadTokens')) { [long]$aggregate.cacheReadTokens } else { [long]0 }
        tokenTrials      = if ($aggregate.ContainsKey('tokenTrials')) { [int]$aggregate.tokenTrials } else { 0 }
        trials           = $aggregate.trials
        stimuliPassed    = $aggregate.stimuliPassed
        stimuliFailed    = $aggregate.stimuliFailed
        resultsPath      = $aggregate.resultsPath
        perStimulus      = $aggregate.perStimulus
        failedOrErroredTrials = $aggregate.failedOrErroredTrials
        diagnostics = [ordered]@{
            schemaVersion = '2.0.0'
            runKey = $RunKey
            configurationStatus = $configuration.status
            specDigest = $configuration.specDigest
            inputDigest = if ($InputDigest) { $InputDigest } else { $configuration.specDigest }
            inputDigestScope = if ($InputDigest) { 'checkout-evaluation-inputs' } else { 'spec-only' }
            selectionDigest = $configuration.selectionDigest
            checkout = $checkout
            executorModel = $Model
            judgeModels = $configuration.judgeModels
            versions = $versions
            threshold = $threshold
            expectedStimuli = $configuration.stimuli
            selectedAttempt = $best.attempt
            attempts = @($attempts)
        }
        tag              = $Tag
        phaseTimings     = @($phaseTimings)
    }
}

function Test-SpecInputModeration {
    <#
    .SYNOPSIS
    Moderates all stimulus prompts in an eval spec before execution.

    .DESCRIPTION
    Parses the eval spec YAML, extracts all stimulus.prompt fields, sends them
    through Invoke-ContentModeration.ps1, and returns a moderation result that
    indicates whether the spec should be skipped due to flagged input.

    .PARAMETER SpecPath
    Path to the eval spec YAML file.

    .PARAMETER ArtifactId
    Artifact identifier for scope tagging (e.g., "agent-name").

    .PARAMETER ModerationScript
    Path to Invoke-ContentModeration.ps1. Defaults to scripts/evals/Invoke-ContentModeration.ps1.

    .PARAMETER Threshold
    Toxicity threshold (0.0-1.0). Defaults to 0.5.

    .PARAMETER RepoRoot
    Repository root. Defaults to git root.

    .OUTPUTS
    [hashtable] @{ flagged = $bool; flaggedCount = $int; outputPath = $string; error = $bool }
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$SpecPath,
        [Parameter(Mandatory = $true)][string]$ArtifactId,
        [string]$ModerationScript,
        [double]$Threshold = 0.5,
        [string]$RepoRoot
    )

    if (-not $RepoRoot) {
        $RepoRoot = git rev-parse --show-toplevel 2>$null
        if (-not $RepoRoot) { $RepoRoot = Join-Path $PSScriptRoot '../../..' }
    }
    if (-not $ModerationScript) {
        $ModerationScript = Join-Path $RepoRoot 'scripts/evals/Invoke-ContentModeration.ps1'
    }

    if (-not (Test-Path -LiteralPath $SpecPath -PathType Leaf)) {
        Write-Warning "Spec file not found: $SpecPath"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $specContent = Get-Content -LiteralPath $SpecPath -Raw -Encoding utf8
    try {
        $spec = $specContent | ConvertFrom-Yaml
    }
    catch {
        Write-Warning "Failed to parse spec YAML: $SpecPath"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $records = @()
    $index = 0
    if ($spec -and $spec.stimuli) {
        foreach ($stimulus in $spec.stimuli) {
            if ($stimulus -and $stimulus.prompt) {
                $records += @{
                    id   = "input-$ArtifactId-$index"
                    text = [string]$stimulus.prompt
                }
                $index++
            }
        }
    }

    if ($records.Count -eq 0) {
        Write-Verbose "No stimulus prompts to moderate in $SpecPath"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $scope = "input-$ArtifactId"
    $outFile = Join-Path $RepoRoot "logs/moderation-$scope.json"

    Write-Verbose "Moderating $($records.Count) stimulus prompts for artifact: $ArtifactId"
    try {
        & $ModerationScript -Records $records -Scope $scope -Threshold $Threshold -OutFile $outFile -ErrorAction Stop
        $moderationExitCode = $LASTEXITCODE
    }
    catch {
        Write-Warning "Content moderation script failed: $_"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $outFile; error = $true }
    }

    # Exit 1 = genuine content flag; exit >=2 = moderation infrastructure/usage error.
    $flagged = $moderationExitCode -eq 1
    $moderationError = $moderationExitCode -ge 2
    $flaggedCount = 0
    if (Test-Path -LiteralPath $outFile) {
        $output = Get-Content -LiteralPath $outFile -Raw | ConvertFrom-Json
        $flaggedCount = [int]$output.summary.flaggedCount
    }

    return @{
        flagged       = $flagged
        flaggedCount  = $flaggedCount
        outputPath    = $outFile
        error         = $moderationError
    }
}

function Test-SpecOutputModerationBatch {
    <#
    .SYNOPSIS
    Moderates model outputs from multiple Vally runs in one backend invocation.

    .DESCRIPTION
    Extracts trial outputs from each run, attaches the run's effective threshold
    to every moderation record, and invokes Invoke-ContentModeration.ps1 once.
    Results are attributed back to their originating run key. Typed Vally
    metadata records are ignored while legacy untyped trial records remain
    supported.

    .PARAMETER Run
    Run descriptors with runKey, runDir, and threshold entries.

    .PARAMETER BatchId
    Safe shard identifier used for the moderation output file.

    .PARAMETER ModerationScript
    Path to Invoke-ContentModeration.ps1.

    .PARAMETER Threshold
    Default toxicity threshold for records without an explicit run threshold.

    .PARAMETER RepoRoot
    Repository root.

    .OUTPUTS
    [hashtable] Aggregate moderation result with a byRun map.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Run,
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$BatchId,
        [string]$ModerationScript,
        [double]$Threshold = 0.5,
        [string]$RepoRoot
    )

    if (-not $RepoRoot) {
        $RepoRoot = git rev-parse --show-toplevel 2>$null
        if (-not $RepoRoot) { $RepoRoot = Join-Path $PSScriptRoot '../../..' }
    }
    if (-not $ModerationScript) {
        $ModerationScript = Join-Path $RepoRoot 'scripts/evals/Invoke-ContentModeration.ps1'
    }

    $byRun = @{}
    foreach ($entry in $Run) {
        $runKey = [string]$entry.runKey
        if ([string]::IsNullOrWhiteSpace($runKey)) { continue }
        $byRun[$runKey] = @{
            flagged       = $false
            flaggedCount  = 0
            flaggedLabels = @()
            outputPath    = $null
            error         = $false
        }
    }

    $empty = @{
        flagged      = $false
        flaggedCount = 0
        outputPath   = $null
        error        = $false
        byRun        = $byRun
    }
    if ($Run.Count -eq 0) { return $empty }

    $records = [System.Collections.Generic.List[hashtable]]::new()
    $recordOwners = @{}
    $index = 0

    foreach ($entry in $Run) {
        $runKey = [string]$entry.runKey
        $runDir = [string]$entry.runDir
        if ([string]::IsNullOrWhiteSpace($runKey) -or -not $byRun.ContainsKey($runKey)) { continue }
        if ([string]::IsNullOrWhiteSpace($runDir) -or -not (Test-Path -LiteralPath $runDir -PathType Container)) {
            Write-Warning "Run directory not found: $runDir"
            continue
        }

        $jsonl = Get-ChildItem -LiteralPath $runDir -Filter 'results.jsonl' -Recurse -File -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if (-not $jsonl) {
            Write-Warning "results.jsonl not found in $runDir"
            continue
        }

        $effectiveThreshold = if ($entry.ContainsKey('threshold') -and $null -ne $entry.threshold) {
            [double]$entry.threshold
        }
        else {
            $Threshold
        }

        foreach ($line in Get-Content -LiteralPath $jsonl.FullName -Encoding utf8) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $obj = $line | ConvertFrom-Json -Depth 100
            }
            catch {
                continue
            }

            if ($obj.PSObject.Properties['type'] -and
                -not [string]::IsNullOrWhiteSpace([string]$obj.type) -and
                [string]$obj.type -ne 'trial-result') {
                continue
            }

            $outputText = $null
            if ($obj.PSObject.Properties['trajectory'] -and $obj.trajectory -and
                $obj.trajectory.PSObject.Properties['output'] -and $obj.trajectory.output) {
                $outputText = [string]$obj.trajectory.output
            }
            if (-not $outputText) { continue }

            $recordId = "output-$index"
            $records.Add(@{
                id        = $recordId
                text      = $outputText
                threshold = $effectiveThreshold
            })
            $recordOwners[$recordId] = $runKey
            $index++
        }
    }

    if ($records.Count -eq 0) {
        Write-Verbose 'No model outputs to moderate in the shard batch.'
        return $empty
    }

    $scope = "output-$BatchId"
    $outFile = Join-Path $RepoRoot "logs/moderation-$scope.json"
    Write-Verbose "Moderating $($records.Count) model outputs in shard batch: $BatchId"
    try {
        & $ModerationScript -Records $records.ToArray() -Scope $scope -Threshold $Threshold -OutFile $outFile -ErrorAction Stop
        $moderationExitCode = $LASTEXITCODE
    }
    catch {
        Write-Warning "Content moderation script failed: $_"
        foreach ($runKey in $byRun.Keys) {
            $byRun[$runKey].error = $true
            $byRun[$runKey].outputPath = $outFile
        }
        return @{ flagged = $false; flaggedCount = 0; outputPath = $outFile; error = $true; byRun = $byRun }
    }

    $moderationError = $moderationExitCode -ge 2
    $flaggedCount = 0
    $mappedFlaggedCount = 0
    if (Test-Path -LiteralPath $outFile) {
        try {
            $output = Get-Content -LiteralPath $outFile -Raw | ConvertFrom-Json
            $flaggedCount = [int]$output.summary.flaggedCount
            foreach ($record in @($output.records)) {
                if (-not $record.PSObject.Properties['id']) { continue }
                $recordId = [string]$record.id
                if (-not $recordOwners.ContainsKey($recordId)) { continue }
                if (-not ($record.PSObject.Properties['flagged'] -and [bool]$record.flagged)) { continue }

                $runKey = $recordOwners[$recordId]
                $bucket = $byRun[$runKey]
                $bucket.flagged = $true
                $bucket.flaggedCount++
                $mappedFlaggedCount++
                if ($record.PSObject.Properties['flaggedLabels']) {
                    $bucket.flaggedLabels = @($bucket.flaggedLabels) + @($record.flaggedLabels | ForEach-Object { [string]$_ })
                }
            }
        }
        catch {
            Write-Warning "Failed to parse moderation output '$outFile': $_"
            $moderationError = $true
        }
    }
    else {
        $moderationError = $true
    }

    if ($moderationExitCode -eq 1 -and $flaggedCount -eq 0) { $flaggedCount = 1 }
    $unattributedFlags = $flaggedCount - $mappedFlaggedCount
    if ($unattributedFlags -gt 0) {
        if ($byRun.Count -eq 1) {
            $onlyKey = @($byRun.Keys)[0]
            $byRun[$onlyKey].flagged = $true
            $byRun[$onlyKey].flaggedCount += $unattributedFlags
        }
        else {
            Write-Warning "$unattributedFlags moderation flag(s) could not be attributed to a Vally run."
            $moderationError = $true
        }
    }

    foreach ($runKey in $byRun.Keys) {
        $byRun[$runKey].outputPath = $outFile
        if ($moderationError) { $byRun[$runKey].error = $true }
    }

    return @{
        flagged      = ($flaggedCount -gt 0)
        flaggedCount = $flaggedCount
        outputPath   = $outFile
        error        = $moderationError
        byRun        = $byRun
    }
}

function Test-SpecOutputModeration {
    <#
    .SYNOPSIS
    Moderates model outputs from a vally eval results.jsonl file.

    .DESCRIPTION
    Reads the results.jsonl from a vally run directory, extracts all trajectory
    model outputs, sends them through Invoke-ContentModeration.ps1, and returns
    a moderation result indicating whether the spec outputs should be flagged.

    .PARAMETER RunDir
    Vally run directory (timestamped subdirectory under --output-dir).

    .PARAMETER ArtifactId
    Artifact identifier for scope tagging.

    .PARAMETER ModerationScript
    Path to Invoke-ContentModeration.ps1.

    .PARAMETER Threshold
    Toxicity threshold (0.0-1.0). Defaults to 0.5.

    .PARAMETER RepoRoot
    Repository root.

    .OUTPUTS
    [hashtable] @{ flagged = $bool; flaggedCount = $int; outputPath = $string; error = $bool }
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$RunDir,
        [Parameter(Mandatory = $true)][string]$ArtifactId,
        [string]$ModerationScript,
        [double]$Threshold = 0.5,
        [string]$RepoRoot
    )

    if (-not $RepoRoot) {
        $RepoRoot = git rev-parse --show-toplevel 2>$null
        if (-not $RepoRoot) { $RepoRoot = Join-Path $PSScriptRoot '../../..' }
    }
    if (-not $ModerationScript) {
        $ModerationScript = Join-Path $RepoRoot 'scripts/evals/Invoke-ContentModeration.ps1'
    }

    if ([string]::IsNullOrWhiteSpace($RunDir) -or -not (Test-Path -LiteralPath $RunDir -PathType Container)) {
        Write-Warning "Run directory not found: $RunDir"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $jsonl = Get-ChildItem -LiteralPath $RunDir -Filter 'results.jsonl' -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $jsonl) {
        Write-Warning "results.jsonl not found in $RunDir"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $records = @()
    $index = 0
    foreach ($line in Get-Content -LiteralPath $jsonl.FullName -Encoding utf8) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            $obj = $line | ConvertFrom-Json -Depth 100
        }
        catch {
            continue
        }

        if ($obj.PSObject.Properties['type'] -and
            -not [string]::IsNullOrWhiteSpace([string]$obj.type) -and
            [string]$obj.type -ne 'trial-result') {
            continue
        }

        $outputText = $null
        if ($obj.PSObject.Properties['trajectory'] -and $obj.trajectory -and
            $obj.trajectory.PSObject.Properties['output'] -and $obj.trajectory.output) {
            $outputText = [string]$obj.trajectory.output
        }

        if ($outputText) {
            $records += @{
                id   = "output-$ArtifactId-$index"
                text = $outputText
            }
            $index++
        }
    }

    if ($records.Count -eq 0) {
        Write-Verbose "No model outputs to moderate from $($jsonl.FullName)"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $null }
    }

    $scope = "output-$ArtifactId"
    $outFile = Join-Path $RepoRoot "logs/moderation-$scope.json"

    Write-Verbose "Moderating $($records.Count) model outputs for artifact: $ArtifactId"
    try {
        & $ModerationScript -Records $records -Scope $scope -Threshold $Threshold -OutFile $outFile -ErrorAction Stop
        $moderationExitCode = $LASTEXITCODE
    }
    catch {
        Write-Warning "Content moderation script failed: $_"
        return @{ flagged = $false; flaggedCount = 0; outputPath = $outFile; error = $true }
    }

    # Exit 1 = genuine content flag; exit >=2 = moderation infrastructure/usage error.
    $flagged = $moderationExitCode -eq 1
    $moderationError = $moderationExitCode -ge 2
    $flaggedCount = 0
    if (Test-Path -LiteralPath $outFile) {
        $output = Get-Content -LiteralPath $outFile -Raw | ConvertFrom-Json
        $flaggedCount = [int]$output.summary.flaggedCount
    }

    return @{
        flagged       = $flagged
        flaggedCount  = $flaggedCount
        outputPath    = $outFile
        error         = $moderationError
    }
}

function Get-VallySpecBacklinkCount {
    <#
    .SYNOPSIS
    Counts how many distinct artifacts the stimulus index backlinks to each spec.

    .DESCRIPTION
    Walks the index `coverage` map (coverage key -> array of spec-relative paths)
    and tallies, per spec, the number of coverage keys that reference it. A spec
    backlinked by more than one artifact runs once PER artifact with a
    `--tag kind=slug` filter so each artifact is scored only on its own stimuli
    instead of inheriting another artifact's results.

    .PARAMETER Index
    The stimulus index hashtable produced by New-StimulusIndex. The optional
    `coverage` key maps each coverage key to an array of spec-relative paths.

    .OUTPUTS
    [hashtable] mapping a spec-relative path to its backlink count.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Index
    )

    $specBacklinkCount = @{}
    if ($Index.ContainsKey('coverage') -and $null -ne $Index['coverage']) {
        foreach ($covKey in $Index['coverage'].Keys) {
            foreach ($covSpec in $Index['coverage'][$covKey]) {
                if (-not $specBacklinkCount.ContainsKey($covSpec)) { $specBacklinkCount[$covSpec] = 0 }
                $specBacklinkCount[$covSpec]++
            }
        }
    }

    return $specBacklinkCount
}

function Get-VallySpecRunPlan {
    <#
    .SYNOPSIS
    Builds the per-artifact spec-run plan, keying each run by a composite
    spec+tag runKey so a shared spec runs once per backlinking artifact.

    .DESCRIPTION
    When a spec is backlinked by more than one artifact (SpecBacklinkCount > 1),
    each artifact runs only its own stimuli via a `kind=artifactId` tag,
    producing a distinct runKey of the form `specRel|tag`. Specs backlinked by a
    single artifact run untagged with a runKey equal to specRel. Artifacts with
    no covering spec are collected into missingSpecs.

    .PARAMETER Artifact
    Array of artifact descriptors. Each is a hashtable with keys: kind,
    artifactId, path, status, and specs (an array of spec-relative paths;
    empty when no spec covers the artifact).

    .PARAMETER SpecBacklinkCount
    Hashtable mapping a spec-relative path to the number of artifacts that
    backlink it.

    .PARAMETER IndexRoot
    Root path used to resolve each specRel to an absolute spec path.

    .OUTPUTS
    [hashtable] with keys: uniqueSpecRuns (runKey -> @{ specRel; specAbs; tag }),
    artifactPlan (array of @{ kind; artifactId; path; status; specRuns }), and
    missingSpecs (array of @{ kind; artifactId; path }).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Artifact,

        [Parameter(Mandatory = $true)]
        [hashtable]$SpecBacklinkCount,

        [Parameter(Mandatory = $true)]
        [string]$IndexRoot
    )

    $uniqueSpecRuns = @{}
    $artifactPlan   = [System.Collections.Generic.List[hashtable]]::new()
    $missingSpecs   = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($a in $Artifact) {
        $artifactKind = [string]$a.kind
        $artifactId   = [string]$a.artifactId
        $specs        = @($a.specs)

        if ($specs.Count -eq 0) {
            $missingSpecs.Add(@{ kind = $artifactKind; artifactId = $artifactId; path = [string]$a.path })
            continue
        }

        $artifactSpecRuns = [System.Collections.Generic.List[string]]::new()
        foreach ($specRel in $specs) {
            $shared = ($SpecBacklinkCount.ContainsKey($specRel) -and $SpecBacklinkCount[$specRel] -gt 1)
            if ($shared) {
                $tag    = "$artifactKind=$artifactId"
                $runKey = "$specRel|$tag"
            }
            else {
                $tag    = ''
                $runKey = $specRel
            }
            if (-not $uniqueSpecRuns.ContainsKey($runKey)) {
                $uniqueSpecRuns[$runKey] = @{
                    specRel = $specRel
                    specAbs = Join-Path -Path $IndexRoot -ChildPath $specRel
                    tag     = $tag
                }
            }
            $artifactSpecRuns.Add($runKey) | Out-Null
        }

        $artifactPlan.Add(@{
            kind        = $artifactKind
            artifactId  = $artifactId
            path        = [string]$a.path
            status      = [string]$a.status
            specRuns    = @($artifactSpecRuns)
        })
    }

    return @{
        uniqueSpecRuns = $uniqueSpecRuns
        artifactPlan   = $artifactPlan
        missingSpecs   = $missingSpecs
    }
}

function Get-AgentEvalOwnershipComponent {
    <#
    .SYNOPSIS
    Groups artifacts connected by an identical deduplicated run key.

    .OUTPUTS
    [object[]] Objects containing sorted ArtifactKeys and RunKeys arrays.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$ArtifactPlan
    )

    $artifactRuns = @{}
    $runArtifacts = @{}
    foreach ($artifact in $ArtifactPlan) {
        $artifactKey = "$([string]$artifact.kind):$([string]$artifact.artifactId)"
        if (-not $artifactRuns.ContainsKey($artifactKey)) {
            $artifactRuns[$artifactKey] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        }
        foreach ($runKey in @($artifact.specRuns)) {
            [void]$artifactRuns[$artifactKey].Add([string]$runKey)
            if (-not $runArtifacts.ContainsKey([string]$runKey)) {
                $runArtifacts[[string]$runKey] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            [void]$runArtifacts[[string]$runKey].Add($artifactKey)
        }
    }

    $unvisited = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($artifactKey in $artifactRuns.Keys) { [void]$unvisited.Add($artifactKey) }
    $components = [System.Collections.Generic.List[object]]::new()

    while ($unvisited.Count -gt 0) {
        $start = @($unvisited | Sort-Object)[0]
        $queue = [System.Collections.Generic.Queue[string]]::new()
        $queue.Enqueue($start)
        [void]$unvisited.Remove($start)
        $componentArtifacts = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        $componentRuns = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

        while ($queue.Count -gt 0) {
            $artifactKey = $queue.Dequeue()
            [void]$componentArtifacts.Add($artifactKey)
            foreach ($runKey in $artifactRuns[$artifactKey]) {
                [void]$componentRuns.Add($runKey)
                foreach ($neighbor in $runArtifacts[$runKey]) {
                    if ($unvisited.Remove($neighbor)) { $queue.Enqueue($neighbor) }
                }
            }
        }

        $components.Add([pscustomobject][ordered]@{
                ArtifactKeys = @($componentArtifacts | Sort-Object)
                RunKeys      = @($componentRuns | Sort-Object)
            })
    }

    return @($components | Sort-Object { $_.ArtifactKeys[0] })
}

function Get-AgentEvalFileDigest {
    <#
    .SYNOPSIS
    Returns a prefixed SHA-256 digest for one file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Required manifest not found: $Path"
    }
    return "sha256:$((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant())"
}

function Get-AgentEvalValueDigest {
    <#
    .SYNOPSIS
    Returns a prefixed SHA-256 digest for a canonical ordered value.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)]$Value)

    $json = $Value | ConvertTo-Json -Depth 50 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $hash = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return "sha256:$([Convert]::ToHexString($hash).ToLowerInvariant())"
}

function Test-AgentEvalPlanDigest {
    <#
    .SYNOPSIS
    Verifies the digest on a canonical agent eval plan object.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory = $true)][psobject]$Plan)

    $payload = [ordered]@{
        schemaVersion = $Plan.schemaVersion
        manifestDigests = [ordered]@{
            changedArtifacts = $Plan.manifestDigests.changedArtifacts
            changedSpecs = $Plan.manifestDigests.changedSpecs
        }
        baseline = [ordered]@{
            required = [bool]$Plan.baseline.required
            reason = [string]$Plan.baseline.reason
            models = @($Plan.baseline.models)
        }
        ordinaryShards = @($Plan.ordinaryShards)
        expectedProducers = @($Plan.expectedProducers)
    }
    return [string]$Plan.planDigest -ceq (Get-AgentEvalValueDigest -Value $payload)
}

function Assert-AgentEvalOwnership {
    <#
    .SYNOPSIS
    Verifies every expected artifact and run key has exactly one shard owner.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$ExpectedArtifact,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$ExpectedRunKey,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Shard
    )

    foreach ($expected in $ExpectedArtifact) {
        $count = 0
        foreach ($candidateShard in $Shard) {
            foreach ($artifactKey in @($candidateShard.artifacts)) {
                if ([string]$artifactKey -ceq $expected) { $count++ }
            }
        }
        if ($count -ne 1) { throw "Artifact '$expected' has $count shard owners; expected exactly one." }
    }
    foreach ($expected in $ExpectedRunKey) {
        $count = 0
        foreach ($candidateShard in $Shard) {
            foreach ($ownedRunKey in @($candidateShard.runKeys)) {
                if ([string]$ownedRunKey -ceq $expected) { $count++ }
            }
        }
        if ($count -ne 1) { throw "Run key '$expected' has $count shard owners; expected exactly one." }
    }
}

Export-ModuleMember -Function @(
    'Resolve-VallyRunDir',
    'Get-VallySpecThreshold',
    'Get-VallyDiagnosticConfiguration',
    'Get-VallyInputDigest',
    'Test-VallyDiagnosticEvidence',
    'Test-VallyAdvisoryIntegrityTolerance',
    'Get-VallyPassAtK',
    'Measure-VallyMultiTrialMetrics',
    'Read-VallyResultsJsonl',
    'Get-VallyExitCategory',
    'Resolve-VallyCommandPath',
    'Invoke-VallyProcess',
    'Get-VallyComparisonRecordCount',
    'Test-VallyCompareRetryEligibility',
    'Invoke-VallyCompareShard',
    'Get-ErroredTrialRecord',
    'New-RecoveryEvalSpec',
    'Merge-RecoveredTrial',
    'Invoke-ErroredTrialRecovery',
    'Get-VallyRecoveredExitCode',
    'Invoke-VallySpec',
    'Test-SpecInputModeration',
    'Test-SpecOutputModerationBatch',
    'Test-SpecOutputModeration',
    'Get-VallySpecBacklinkCount',
    'Get-VallySpecRunPlan',
    'Get-AgentEvalOwnershipComponent',
    'Assert-AgentEvalOwnership',
    'Get-AgentEvalFileDigest',
    'Get-AgentEvalValueDigest',
    'Test-AgentEvalPlanDigest'
)
