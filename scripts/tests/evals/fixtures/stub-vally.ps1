#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Stub vally CLI for unit tests covering Vally eval and compare drivers.
#
# Honors the `eval` and `compare` subcommands. Eval writes deterministic
# results.jsonl under a timestamped run directory beneath --output-dir. Compare
# writes deterministic comparison JSONL to --output. Behavior is driven by
# environment variables so a single fixture script can model pass/fail/mixed
# scenarios:
#
#   STUB_VALLY_MODE            Default mode for any spec ('pass' when unset).
#   STUB_VALLY_MODES_JSON      Optional JSON object mapping spec basenames to
#                              modes; overrides STUB_VALLY_MODE per-spec.
#   STUB_VALLY_COMPARE_MODE    Compare mode: pass, fail-empty, echo, echo-scored,
#                              partial, or fail-first. echo pairs --baseline and
#                              --treatment trials by stimulus name and trial index and
#                              emits a tie per matched pair plus unmatched lists.
#                              echo-scored pairs the same way but assigns each pair
#                              a deterministic signed score and computes the summary
#                              over those scores with vally's formula, so it serves
#                              as an oracle for summary statistics. partial pairs like
#                              echo, marks the first pair as a judge error, and exits
#                              1, as vally does for a partial comparison. fail-first
#                              exits 1 with no output on the first call per --output
#                              path (tracked under STUB_VALLY_COMPARE_COUNT_DIR), then
#                              behaves like echo.
#
# Supported modes:
#   pass   - two passing trials, exit 0
#   typed-pass - two typed passing trials plus a typed run-summary, exit 0
#   fail   - two failing trials, exit 1
#   fail-noname - two failing trials with no trajectory.stimulus.name, exit 1
#                 (reproduces an empty perStimulus map)
#   mixed  - one pass, one fail, exit 0 (failed trial drives outer status)
#   empty  - no trials emitted, exit 0
#   errored - two trials with no gradeResult (executor errored before grading), exit 1
#   crash  - prints an error and exits 99 (does not write results.jsonl)
#   chatty-pass / chatty-fail - emit private stdout/stderr, then invocation-pass or exit 99
#   executor-error - typed error with a null trajectory and a synthetic sensitive message
#   executor-error-unknown - typed null-trajectory error with an uncategorized message
#   per-stim - emits one trial per entry of STUB_VALLY_STIM_RESULTS_JSON
#              (JSON object {stimulusName: passedBool}); exit 1 only when
#              any record failed AND STUB_VALLY_FAIL_ON_ANY=1.
#   graded-nonzero - one trial carrying named grader details for the stimulus in
#              STUB_VALLY_GRADED_STIMULUS, with the graders named in
#              STUB_VALLY_GRADED_PASSING all passing, then exits 1. Models a real
#              run where every declared grader passed but some other grader on
#              some other trial failed, which is how `vally eval` reports a
#              nonzero exit on an otherwise usable run.

# Note: $args is the automatic parameter variable when no param block exists.

if ($args.Count -eq 0 -or $args[0] -notin @('eval', 'compare')) {
    Write-Error "stub-vally: only the 'eval' and 'compare' subcommands are supported."
    exit 64
}

if ($env:STUB_VALLY_CALL_LOG) {
    Add-Content -LiteralPath $env:STUB_VALLY_CALL_LOG -Value (, $args | ConvertTo-Json -Compress) -Encoding utf8
}

if ($args[0] -eq 'compare') {
    $outputPath = $null
    $baselineInput = $null
    $treatmentInput = $null
    for ($i = 1; $i -lt $args.Count; $i++) {
        switch ($args[$i]) {
            '--output' { $outputPath = $args[++$i] }
            '--baseline' { $baselineInput = $args[++$i] }
            '--treatment' { $treatmentInput = $args[++$i] }
            default { }
        }
    }
    if (-not $outputPath) {
        Write-Error "stub-vally: compare requires --output."
        exit 65
    }

    if ($env:STUB_VALLY_COMPARE_MODE -eq 'fail-empty') {
        [System.IO.File]::WriteAllText($outputPath, '')
        exit 1
    }

    if ($env:STUB_VALLY_COMPARE_MODE -eq 'fail-first') {
        $countDir = [string]$env:STUB_VALLY_COMPARE_COUNT_DIR
        if (-not $countDir) {
            Write-Error "stub-vally: fail-first compare mode requires STUB_VALLY_COMPARE_COUNT_DIR."
            exit 71
        }
        New-Item -ItemType Directory -Path $countDir -Force | Out-Null
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            $key = -join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string]$outputPath)) | ForEach-Object { $_.ToString('x2') })
        }
        finally { $sha.Dispose() }
        $marker = Join-Path $countDir $key
        if (-not (Test-Path -LiteralPath $marker)) {
            Set-Content -LiteralPath $marker -Value '1' -Encoding ascii
            exit 1
        }
    }

    if ($env:STUB_VALLY_COMPARE_MODE -in @('echo', 'echo-scored', 'partial', 'fail-first')) {
        # Mirrors the pairing contract of `vally compare`: both inputs are loaded from a
        # JSONL file or the top-level *.jsonl and *.trajectory.json files of a directory,
        # and trials pair on trajectory stimulus name plus trial index. Matched pairs
        # become tie trials; one-sided trials are reported as unmatched.
        $readTrials = {
            param([string]$InputPath)
            $trials = [System.Collections.Generic.List[object]]::new()
            if (-not $InputPath -or -not (Test-Path -LiteralPath $InputPath)) { return , $trials }
            $texts = [System.Collections.Generic.List[string]]::new()
            if (Test-Path -LiteralPath $InputPath -PathType Leaf) {
                foreach ($line in [System.IO.File]::ReadLines($InputPath)) { $texts.Add($line) }
            }
            else {
                foreach ($file in @(Get-ChildItem -LiteralPath $InputPath -File -Filter '*.jsonl' | Sort-Object Name)) {
                    foreach ($line in [System.IO.File]::ReadLines($file.FullName)) { $texts.Add($line) }
                }
                foreach ($file in @(Get-ChildItem -LiteralPath $InputPath -File -Filter '*.trajectory.json' | Sort-Object Name)) {
                    $texts.Add(('{{"type":"trial-result","trialIndex":0,"trajectory":{0}}}' -f ([System.IO.File]::ReadAllText($file.FullName) -replace '\r?\n', '')))
                }
            }
            foreach ($text in $texts) {
                if ([string]::IsNullOrWhiteSpace($text)) { continue }
                try { $record = $text | ConvertFrom-Json -AsHashtable -Depth 100 -ErrorAction Stop } catch { continue }
                if ($record -isnot [System.Collections.IDictionary]) { continue }
                if ($record['type'] -and $record['type'] -ne 'trial-result') { continue }
                $trajectory = $record['trajectory']
                if ($trajectory -isnot [System.Collections.IDictionary] -or $trajectory['stimulus'] -isnot [System.Collections.IDictionary]) { continue }
                $name = [string]$trajectory['stimulus']['name']
                if (-not $name) { continue }
                $index = if ($record['trialIndex'] -is [int] -or $record['trialIndex'] -is [long]) { [int]$record['trialIndex'] } else { 0 }
                $trials.Add([pscustomobject]@{ Name = $name; Index = $index })
            }
            return , $trials
        }

        $baselineTrials = & $readTrials $baselineInput
        $treatmentTrials = & $readTrials $treatmentInput
        $treatmentKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($trial in $treatmentTrials) { [void]$treatmentKeys.Add("$($trial.Name)#$($trial.Index)") }
        $baselineKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($trial in $baselineTrials) { [void]$baselineKeys.Add("$($trial.Name)#$($trial.Index)") }

        $byStimulus = [ordered]@{}
        $unmatchedBaseline = [System.Collections.Generic.List[string]]::new()
        $scores = [System.Collections.Generic.List[double]]::new()
        $scored = $env:STUB_VALLY_COMPARE_MODE -eq 'echo-scored'
        foreach ($trial in $baselineTrials) {
            $key = "$($trial.Name)#$($trial.Index)"
            if (-not $treatmentKeys.Contains($key)) { $unmatchedBaseline.Add($key); continue }
            if (-not $byStimulus.Contains($trial.Name)) { $byStimulus[$trial.Name] = [System.Collections.Generic.List[object]]::new() }
            $score = 0.0
            if ($scored) {
                $seed = $trial.Index
                foreach ($character in $trial.Name.ToCharArray()) { $seed += [int]$character }
                $score = @(-1.0, 0.0, 0.5, 1.0)[$seed % 4]
            }
            $winner = if ($score -gt 0) { 'treatment' } elseif ($score -lt 0) { 'baseline' } else { 'tie' }
            $scores.Add($score)
            $byStimulus[$trial.Name].Add([ordered]@{ trialIndex = $trial.Index; winner = $winner; score = $score; errored = $false })
        }
        $unmatchedTreatment = @($treatmentTrials | Where-Object { -not $baselineKeys.Contains("$($_.Name)#$($_.Index)") } | ForEach-Object { "$($_.Name)#$($_.Index)" })

        $summary = [ordered]@{ meanScore = 0.0; ciLow = -0.2; ciHigh = 0.2; winRate = 0.0 }
        if ($scored -and $scores.Count -gt 0) {
            # Independent oracle for the vally summary: mean, two-sided 95% Student-t
            # interval (exact table to df 20, Cornish-Fisher above), and positive share.
            $count = $scores.Count
            $mean = ($scores | Measure-Object -Average).Average
            $low = $mean; $high = $mean
            if ($count -gt 1) {
                $table = @(0, 12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228, 2.201, 2.179, 2.16, 2.145, 2.131, 2.12, 2.11, 2.101, 2.093, 2.086)
                $df = $count - 1
                $critical = if ($df -le 20) { $table[$df] } else {
                    $z = 1.959963984540054; $z2 = $z * $z
                    $z + ($z * ($z2 + 1) / 4) / $df + ($z * (5 * $z2 * $z2 + 16 * $z2 + 3) / 96) / ($df * $df) +
                    ($z * (3 * $z2 * $z2 * $z2 + 19 * $z2 * $z2 + 17 * $z2 - 15) / 384) / ($df * $df * $df)
                }
                $sumSquares = 0.0
                foreach ($value in $scores) { $sumSquares += ($value - $mean) * ($value - $mean) }
                $margin = $critical * [math]::Sqrt($sumSquares / ($count - 1)) / [math]::Sqrt($count)
                $low = $mean - $margin; $high = $mean + $margin
            }
            $summary = [ordered]@{ meanScore = $mean; ciLow = $low; ciHigh = $high; winRate = @($scores | Where-Object { $_ -gt 0 }).Count / $count }
        }

        $comparison = [ordered]@{
            type               = 'comparison'
            stimuli            = @(foreach ($name in $byStimulus.Keys) { [ordered]@{ stimulusName = $name; trials = @($byStimulus[$name]) } })
            unmatchedBaseline  = @($unmatchedBaseline)
            unmatchedTreatment = $unmatchedTreatment
            summary            = $summary
        }
        $partial = $env:STUB_VALLY_COMPARE_MODE -eq 'partial' -and $comparison.stimuli.Count -gt 0
        if ($partial) {
            $comparison.stimuli[0].trials[0] = [ordered]@{ trialIndex = $comparison.stimuli[0].trials[0].trialIndex; errored = $true }
        }
        Set-Content -LiteralPath $outputPath -Value ($comparison | ConvertTo-Json -Depth 10 -Compress) -Encoding utf8NoBOM
        if ($partial) { exit 1 }
        exit 0
    }

    $comparison = [ordered]@{
        type    = 'comparison'
        stimuli = @([ordered]@{
                stimulusName = 'stim-1'
                trials       = @([ordered]@{ winner = 'tie'; errored = $false })
            })
        summary = [ordered]@{ meanScore = 0.0; ciLow = -0.2; ciHigh = 0.2; winRate = 0.0 }
    }
    Set-Content -LiteralPath $outputPath -Value ($comparison | ConvertTo-Json -Depth 10 -Compress) -Encoding utf8NoBOM
    exit 0
}

# Optional argv capture: when STUB_VALLY_ARGV_OUT is set, record the full
# invocation argv (one token per line) so tests can assert pass-through of
# flags such as --tag. Opt-in to keep default behavior unchanged.
if ($env:STUB_VALLY_ARGV_OUT) {
    Set-Content -LiteralPath $env:STUB_VALLY_ARGV_OUT -Value $args -Encoding utf8
}

$specPath  = $null
$outputDir = $null
$model = ''
$tag = ''
for ($i = 1; $i -lt $args.Count; $i++) {
    switch ($args[$i]) {
        '--eval-spec'  { $specPath  = $args[++$i] }
        '--output-dir' { $outputDir = $args[++$i] }
        '--model'      { $model = [string]$args[++$i] }
        '--tag'        { $tag = [string]$args[++$i] }
        default        { }
    }
}

if (-not $outputDir) {
    Write-Error "stub-vally: --output-dir is required."
    exit 65
}

$specBase = if ($specPath) { Split-Path -Leaf $specPath } else { '' }

$modes = @{}
if ($env:STUB_VALLY_MODES_JSON) {
    try {
        $modes = $env:STUB_VALLY_MODES_JSON | ConvertFrom-Json -AsHashtable
    }
    catch {
        Write-Error "stub-vally: STUB_VALLY_MODES_JSON could not be parsed as JSON object."
        exit 67
    }
}

$variant = if (($specPath -replace '\\', '/') -match '/customized/') { 'customized' } else { 'baseline' }
$mode = if ($variant -eq 'customized' -and $env:STUB_VALLY_CUSTOMIZED_MODES) {
    $sequence = @(([string]$env:STUB_VALLY_CUSTOMIZED_MODES) -split ',' | Where-Object { $_ })
    $countPath = [string]$env:STUB_VALLY_CUSTOMIZED_COUNT_PATH
    $customizedCount = if ($countPath -and (Test-Path -LiteralPath $countPath)) {
        [int](Get-Content -LiteralPath $countPath -Raw)
    }
    else { 0 }
    if ($countPath) { Set-Content -LiteralPath $countPath -Value ($customizedCount + 1) -Encoding ascii }
    [string]$sequence[[Math]::Min($customizedCount, $sequence.Count - 1)]
}
elseif ($variant -eq 'baseline' -and $env:STUB_VALLY_BASELINE_MODE) {
    [string]$env:STUB_VALLY_BASELINE_MODE
}
elseif ($specBase -and $modes.ContainsKey($specBase)) {
    [string]$modes[$specBase]
}
elseif ($env:STUB_VALLY_MODE) {
    [string]$env:STUB_VALLY_MODE
}
else {
    'pass'
}

if ($mode -in @('chatty-pass', 'chatty-fail')) {
    Write-Output 'synthetic-private-stdout'
    Write-Error 'synthetic-private-stderr' -ErrorAction Continue
    $mode = if ($mode -eq 'chatty-pass') { 'invocation-pass' } else { 'silent-crash' }
}

if ($mode -eq 'crash') {
    Write-Error "stub-vally: simulated crash"
    exit 99
}
if ($mode -eq 'silent-crash') {
    exit 99
}

$timestamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssfffZ')
$runDir = Join-Path -Path $outputDir -ChildPath $timestamp
New-Item -ItemType Directory -Path $runDir -Force | Out-Null

function New-StubRecord {
    param(
        [string]$Name,
        [bool]$Passed,
        [int]$WallMs = 12,
        [switch]$Typed
    )
    $record = [ordered]@{
        type = 'trial-result'
        status = 'success'
        stimulus = $Name
        trialIndex = 0
        itemId = "synthetic::$Name::0"
        trajectory  = [ordered]@{
            stimulus = [ordered]@{ name = $Name; prompt = 'Synthetic prompt' }
            output   = "stub output for $Name"
            endReason = 'completed'
            events = @([ordered]@{ type = 'assistant_message'; turn = 0; data = [ordered]@{ content = 'Synthetic response' } })
            metrics  = [ordered]@{
                wallTimeMs = $WallMs
                tokenUsage = [ordered]@{ totalTokens = 7; inputTokens = 5; outputTokens = 2; cacheReadTokens = 3; callCount = 1 }
            }
        }
        gradeResult = [ordered]@{
            passed  = $Passed
            score   = $(if ($Passed) { 1.0 } else { 0.0 })
            details = @()
        }
    }
    if ($Typed) { $record['type'] = 'trial-result' }
    return $record
}

function New-InvocationStubRecord {
    param(
        [ValidateSet('pass', 'failed-tool', 'no-exact-read')]
        [string]$InvocationMode
    )

    $record = New-StubRecord -Name 'stub-stimulus' -Passed $true -Typed
    $record['stimulus'] = 'stub-stimulus'
    $record['model'] = $model
    $record['trialIndex'] = 0
    $record.gradeResult['stimulusName'] = 'stub-stimulus'
    $record.gradeResult.details = @(
        [ordered]@{ name = 'stub-invariant'; kind = 'code'; passed = $true; score = 1.0 },
        [ordered]@{ name = 'stub-guard'; kind = 'code'; passed = $true; score = 1.0 }
    )
    $record.trajectory['events'] = if ($InvocationMode -eq 'no-exact-read') {
        @([ordered]@{ type = 'assistant_message'; data = [ordered]@{ status = 'complete' } })
    }
    else {
        @(
            [ordered]@{
                type = 'tool_call'
                data = [ordered]@{
                    toolCallId = 'stub-agent-read'
                    arguments = [ordered]@{ path = '.github/agents/hve-core/rpi-agent.agent.md' }
                }
            },
            [ordered]@{
                type = 'tool_result'
                data = [ordered]@{
                    toolCallId = 'stub-agent-read'
                    success = $InvocationMode -eq 'pass'
                    result = [ordered]@{ content = $(if ($InvocationMode -eq 'pass') { 'name: RPI Agent' } else { '' }) }
                }
            }
        )
    }
    return $record
}

$records = switch ($mode) {
    'diagnostic' {
        Import-Module powershell-yaml -ErrorAction Stop
        $configuredSpec = Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Yaml
        $configuredRuns = if ($configuredSpec.defaults.runs) { [int]$configuredSpec.defaults.runs } else { 1 }
        $emitted = foreach ($stimulus in $configuredSpec.stimuli) {
            foreach ($trialIndex in 0..($configuredRuns - 1)) {
                $record = New-StubRecord -Name $stimulus.name -Passed $true -Typed
                $record['stimulus'] = $stimulus.name
                $record['status'] = 'success'
                $record['trialIndex'] = $trialIndex
                $record['totalTrials'] = $configuredRuns
                $record['itemId'] = "synthetic::$($stimulus.name)::$trialIndex"
                $record.gradeResult.details = @(foreach ($grader in $stimulus.graders) {
                    [ordered]@{ configuredName = $grader.name; graderType = $grader.type; passed = $true; score = 1.0 }
                })
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -eq 'graded-errors' -and $trialIndex -gt 0) {
                    $record['status'] = 'error'
                    $record.Remove('gradeResult')
                }
                # Models a flaky stimulus: the first stimulus fails its second trial on a graded verdict.
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -eq 'flaky' -and $stimulus.name -eq $configuredSpec.stimuli[0].name -and $trialIndex -eq 1) {
                    $record.gradeResult.passed = $false
                    $record.gradeResult.score = 0.0
                    foreach ($detail in $record.gradeResult.details) { $detail.passed = $false; $detail.score = 0.0 }
                }
                # Models a transient executor fault: the original run errors one trial, and
                # the filtered recovery copy of the spec runs cleanly.
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -eq 'transient-error' -and $specBase -notlike '.recovery-*' -and
                    $stimulus.name -eq $configuredSpec.stimuli[0].name -and $trialIndex -eq ($configuredRuns - 1)) {
                    $record['status'] = 'error'
                    $record['error'] = 'Transient executor failure'
                    $record['trajectory'] = $null
                    $record.Remove('gradeResult')
                }
                # Models a persistent executor fault that also fails during recovery rounds so
                # the remaining errored trial reaches the integrity gate.
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -eq 'persistent-error' -and
                    ($specBase -like '.recovery-*' -or ($stimulus.name -eq $configuredSpec.stimuli[0].name -and $trialIndex -eq ($configuredRuns - 1)))) {
                    $record['status'] = 'error'
                    $record['error'] = 'Persistent executor failure'
                    $record['trajectory'] = $null
                    $record.Remove('gradeResult')
                }
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -eq 'duplicate' -and $trialIndex -eq 1) {
                    $record.trialIndex = 0
                    $record.itemId = "synthetic::$($stimulus.name)::0"
                }
                if ($env:STUB_VALLY_DIAGNOSTIC_CASE -ne 'missing' -or $trialIndex -gt 0) { $record }
            }
        }
        @($emitted)
    }
    'pass'  { @((New-StubRecord -Name 'stim-1' -Passed $true),  (New-StubRecord -Name 'stim-2' -Passed $true)) }
    'typed-pass' {
        @(
            (New-StubRecord -Name 'stim-1' -Passed $true -Typed),
            (New-StubRecord -Name 'stim-2' -Passed $true -Typed)
        )
    }
    'fail'  { @((New-StubRecord -Name 'stim-1' -Passed $false), (New-StubRecord -Name 'stim-2' -Passed $false)) }
    'fail-noname' {
        # Two failing trials whose trajectory carries no resolvable stimulus name,
        # so Measure-VallyResults counts failures but leaves perStimulus empty.
        $mk = {
            [ordered]@{
                trajectory  = [ordered]@{
                    output  = 'stub output (no stimulus name)'
                    metrics = [ordered]@{ wallTimeMs = 12; tokenUsage = [ordered]@{ totalTokens = 7 } }
                }
                gradeResult = [ordered]@{ passed = $false; score = 0.0; details = @() }
            }
        }
        @((& $mk), (& $mk))
    }
    'mixed' { @((New-StubRecord -Name 'stim-1' -Passed $true),  (New-StubRecord -Name 'stim-2' -Passed $false)) }
    'empty' { @() }
    'executor-error' {
        @([ordered]@{
            type = 'trial-result'
            stimulus = 'stub-stimulus'
            model = $model
            trialIndex = 0
            status = 'error'
            error = 'Model is not supported. Authorization: Bearer synthetic-private-token https://example.invalid/?sig=synthetic-private-signature'
            durationMs = 5
            trajectory = $null
        })
    }
    'executor-error-unknown' {
        @([ordered]@{
            type = 'trial-result'
            stimulus = 'stub-stimulus'
            model = $model
            trialIndex = 0
            status = 'error'
            error = 'Unrecognized executor failure'
            durationMs = 5
            trajectory = $null
        })
    }
    'errored' {
        # Trials whose trajectory errored before grading; no gradeResult is emitted,
        # so the runner classifies them as errored (transient) rather than failed.
        $mk = {
            param($n)
            [ordered]@{
                trajectory = [ordered]@{
                    stimulus = [ordered]@{ name = $n }
                    output   = ''
                    metrics  = [ordered]@{ wallTimeMs = 5 }
                }
            }
        }
        @((& $mk 'stim-1'), (& $mk 'stim-2'))
    }
    'per-stim' {
        if (-not $env:STUB_VALLY_STIM_RESULTS_JSON) {
            Write-Error "stub-vally: per-stim mode requires STUB_VALLY_STIM_RESULTS_JSON."
            exit 68
        }
        try {
            $stimMap = $env:STUB_VALLY_STIM_RESULTS_JSON | ConvertFrom-Json -AsHashtable
        }
        catch {
            Write-Error "stub-vally: STUB_VALLY_STIM_RESULTS_JSON could not be parsed as JSON object."
            exit 69
        }
        $emitted = foreach ($key in $stimMap.Keys) {
            New-StubRecord -Name ([string]$key) -Passed ([bool]$stimMap[$key])
        }
        @($emitted)
    }
    'graded-nonzero' {
        if (-not $env:STUB_VALLY_GRADED_STIMULUS) {
            Write-Error "stub-vally: graded-nonzero mode requires STUB_VALLY_GRADED_STIMULUS."
            exit 70
        }
        $stimulusName = [string]$env:STUB_VALLY_GRADED_STIMULUS
        $graderNames = @(([string]$env:STUB_VALLY_GRADED_PASSING) -split ',' | Where-Object { $_ })
        $record = New-StubRecord -Name $stimulusName -Passed $true
        $record.gradeResult['stimulusName'] = $stimulusName
        $record.gradeResult['details'] = @(
            foreach ($grader in $graderNames) {
                [ordered]@{ name = $grader; kind = 'code'; passed = $true; score = 1.0 }
            }
        )
        @($record)
    }
    'invocation-pass' { @((New-InvocationStubRecord -InvocationMode 'pass')) }
    'invocation-failed-tool' { @((New-InvocationStubRecord -InvocationMode 'failed-tool')) }
    'invocation-no-exact-read' { @((New-InvocationStubRecord -InvocationMode 'no-exact-read')) }
    default {
        Write-Error "stub-vally: unknown mode '$mode'"
        exit 66
    }
}

if ($mode -in @('pass', 'fail', 'mixed', 'typed-pass') -and (Test-Path -LiteralPath $specPath)) {
    Import-Module powershell-yaml -ErrorAction Stop
    $configuredSpec = Get-Content -LiteralPath $specPath -Raw | ConvertFrom-Yaml
    if ($configuredSpec.stimuli) {
        $configuredRuns = if ($configuredSpec.defaults.runs) { [int]$configuredSpec.defaults.runs } else { 1 }
        $recordOrdinal = 0
        $records = @(foreach ($stimulus in $configuredSpec.stimuli) {
            if ($tag) {
                $tagParts = $tag -split '=', 2
                if (@($stimulus.tags[$tagParts[0]]) -cnotcontains $tagParts[1]) { continue }
            }
            foreach ($trialIndex in 0..($configuredRuns - 1)) {
                $passed = $mode -ne 'fail' -and ($mode -ne 'mixed' -or $recordOrdinal -eq 0)
                $record = New-StubRecord -Name $stimulus.name -Passed $passed -Typed
                $record.trialIndex = $trialIndex
                $record.itemId = "synthetic::$($stimulus.name)::$trialIndex"
                $record.gradeResult.details = @(foreach ($grader in $stimulus.graders) {
                    [ordered]@{ configuredName = $grader.name; graderType = $grader.type; passed = $passed; score = $(if ($passed) { 1.0 } else { 0.0 }) }
                })
                $record
                $recordOrdinal++
            }
        })
    }
}

$resultsPath = Join-Path -Path $runDir -ChildPath 'results.jsonl'
$lines = foreach ($r in $records) { $r | ConvertTo-Json -Depth 10 -Compress }
if ($mode -eq 'typed-pass') {
    $lines += [ordered]@{ type = 'run-summary'; passed = $true } | ConvertTo-Json -Compress
}
# Real vally reports execution errors in the run-summary and exits nonzero for them.
$transientErrors = $mode -eq 'diagnostic' -and @($records | Where-Object { $_.status -eq 'error' }).Count -gt 0
if ($transientErrors) {
    $lines += [ordered]@{
        type = 'run-summary'; passed = $true; hadExecutionErrors = $true; hadGradingErrors = $false
        evals = @([ordered]@{ name = $specBase; hadExecutionErrors = $true; hadGradingErrors = $false })
    } | ConvertTo-Json -Depth 5 -Compress
}
Set-Content -LiteralPath $resultsPath -Value $lines -Encoding utf8NoBOM

Set-Content -LiteralPath (Join-Path $runDir 'eval-results.md') -Value "# stub eval ($mode)" -Encoding utf8NoBOM

if ($transientErrors) { exit 1 }

if ($mode -eq 'fail') { exit 1 }
if ($mode -eq 'fail-noname') { exit 1 }
if ($mode -eq 'errored') { exit 1 }
if ($mode -eq 'executor-error') { exit 1 }
if ($mode -eq 'executor-error-unknown') { exit 1 }
if ($mode -eq 'graded-nonzero') { exit 1 }
if ($mode -eq 'per-stim' -and $env:STUB_VALLY_FAIL_ON_ANY -eq '1') {
    foreach ($r in $records) {
        if (-not $r.gradeResult.passed) { exit 1 }
    }
}
exit 0
