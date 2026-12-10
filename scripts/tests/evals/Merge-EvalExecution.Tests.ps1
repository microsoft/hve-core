#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../evals/Merge-EvalExecution.ps1')
    Import-Module powershell-yaml -ErrorAction Stop
    function New-FanInPlan {
        $plan = [pscustomobject][ordered]@{
            schemaVersion = '1.1.0'
            manifestDigests = [pscustomobject][ordered]@{ changedArtifacts = 'sha256:a'; changedSpecs = 'sha256:b' }
            planDigest = ''
            baseline = [pscustomobject][ordered]@{ required = $false; reason = 'agent-not-affected:rpi-agent'; models = @() }
            ordinaryShards = @(
                [pscustomobject][ordered]@{ id = 'ordinary-01'; kind = 'agent'; expectedTrialWeight = 2; artifacts = @('agent:alpha'); runKeys = @('alpha.yaml') }
                [pscustomobject][ordered]@{ id = 'instruction-01'; kind = 'instruction'; expectedTrialWeight = 1; artifacts = @('instruction:beta'); runKeys = @('instructions.yaml|instruction=beta') }
                [pscustomobject][ordered]@{ id = 'skill-01'; kind = 'skill'; expectedTrialWeight = 0; artifacts = @(); runKeys = @() }
            )
            expectedProducers = @('ordinary-01', 'instruction-01', 'skill-01', 'prompt')
        }
        $payload = [ordered]@{ schemaVersion = $plan.schemaVersion; manifestDigests = [ordered]@{ changedArtifacts = $plan.manifestDigests.changedArtifacts; changedSpecs = $plan.manifestDigests.changedSpecs }; baseline = [ordered]@{ required = $false; reason = $plan.baseline.reason; models = @() }; ordinaryShards = @($plan.ordinaryShards); expectedProducers = @($plan.expectedProducers) }
        $plan.planDigest = Get-AgentEvalValueDigest -Value $payload
        return $plan
    }
    function New-FanInSummary([string]$Producer, [string]$Kind = '', [string]$PlanDigest = $null) {
        return [pscustomobject][ordered]@{
            producer = $Producer
            planDigest = $PlanDigest
            manifestDigests = [pscustomobject][ordered]@{ changedArtifacts = 'sha256:a'; changedSpecs = 'sha256:b' }
            kindFilter = if ([string]::IsNullOrWhiteSpace($Kind)) { @() } else { @($Kind) }
            totals = [pscustomobject]@{ artifacts = 0; specs = 0; assertionsPassed = 0; assertionsFailed = 0; durationMs = 0; failedSpecs = 0 }
            perArtifact = @()
            perSpec = @()
            equivalence = @()
            phaseTimings = @()
        }
    }
    function New-ValidFanInSummary([psobject]$Plan) {
        $agent = New-FanInSummary 'ordinary-01' 'agent' $Plan.planDigest
        $agent.totals = [pscustomobject]@{ artifacts = 1; specs = 1; assertionsPassed = 2; assertionsFailed = 0; durationMs = 10; failedSpecs = 0 }
        $agent.perArtifact = @([pscustomobject]@{ kind = 'agent'; artifactId = 'alpha' })
        $agent.perSpec = @([pscustomobject]@{ specPath = 'alpha.yaml'; tag = ''; diagnostics = (New-FanInDiagnostics 'alpha.yaml' 2) })
        $instruction = New-FanInSummary 'instruction-01' 'instruction' $Plan.planDigest
        $instruction.totals = [pscustomobject]@{ artifacts = 1; specs = 1; assertionsPassed = 1; assertionsFailed = 0; durationMs = 5; failedSpecs = 0 }
        $instruction.perArtifact = @([pscustomobject]@{ kind = 'instruction'; artifactId = 'beta' })
        $instruction.perSpec = @([pscustomobject]@{ specPath = 'instructions.yaml'; tag = 'instruction=beta'; diagnostics = (New-FanInDiagnostics 'instructions.yaml|instruction=beta' 1) })
        return @($agent, $instruction, (New-FanInSummary 'skill-01' 'skill' $Plan.planDigest), (New-FanInSummary prompt))
    }
    function New-FanInDiagnostics([string]$RunKey, [int]$Runs) {
        $inventory = [ordered]@{ synthetic = [ordered]@{ runs = $Runs; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
        $trials = @(foreach ($trialIndex in 0..($Runs - 1)) {
            [ordered]@{ stimulusName = 'synthetic'; trialIndex = $trialIndex; itemIdDigest = $null; identitySource = 'stimulus-trial-index'
                executionStatus = 'success'; score = 1.0; thresholdPassed = $true; allGradersPassed = $true; gradeStatus = 'success'
                endReason = 'completed'; configuredTurns = 1; observedTurns = 1; responseTurns = 1; wallTimeMs = 5
                errorCategory = 'none'; elapsedMs = 5000; observedShellTools = @('bash', 'powershell')
                graders = @([ordered]@{ name = 'check'; graderType = 'program'; score = 1.0; passed = $true; status = 'success'; failureCodes = $null }) }
        })
        return [ordered]@{ schemaVersion = '2.0.0'; runKey = $RunKey; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
            inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
            versions = @{}; threshold = 0.7; expectedStimuli = $inventory; selectedAttempt = 1
            attempts = @([ordered]@{ runKey = $RunKey; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'success'
                assertionsPassed = $Runs; assertionsFailed = 0; erroredTrials = 0; observedTrials = $Runs; recordIssues = @(); trials = $trials
                perStimulus = @([ordered]@{ stimulusName = 'synthetic'; expectedTrials = $Runs; observedTrials = $Runs; aggregateScore = 1.0; aggregatePassed = $true }) }) }
    }
    function Add-FanInReliability([System.Collections.IDictionary]$Diagnostics) {
        $attempt = $Diagnostics.attempts[0]
        foreach ($bucket in $attempt.perStimulus) {
            $observed = @($attempt.trials | Where-Object { $_.stimulusName -eq $bucket.stimulusName })
            $metrics = Measure-VallyMultiTrialMetrics -EvaluatedTrials @($observed | Where-Object { $_.thresholdPassed -is [bool] }).Count `
                -PassedTrials @($observed | Where-Object { $_.thresholdPassed -eq $true }).Count
            foreach ($key in $metrics.Keys) { $bucket[$key] = $metrics[$key] }
        }
    }
    function Invoke-EvalReportScript([object[]]$Summary, [string]$Name) {
        $workflow = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../../.github/workflows/eval-validation.yml') -Raw | ConvertFrom-Yaml
        $step = @($workflow.jobs['eval-report'].steps | Where-Object { $_.name -eq 'Post aggregated eval summary comment' })[0]
        $caseRoot = Join-Path $TestDrive ('eval-report-' + $Name)
        $index = 0
        foreach ($item in $Summary) {
            $directory = Join-Path $caseRoot "shard-results/eval-authoritative-$index"
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            $item | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath (Join-Path $directory 'eval-summary.json') -Encoding utf8NoBOM
            $index++
        }
        Set-Content -LiteralPath (Join-Path $caseRoot 'report.js') -Value $step.with.script -Encoding utf8NoBOM
        @'
const fs = require('fs');
const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
const run = new AsyncFunction('github', 'context', 'require', fs.readFileSync('report.js', 'utf8'));
let body = '';
const capture = async (args) => { body = args.body; };
const github = { rest: { issues: { listComments: async () => ({ data: [] }), createComment: capture, updateComment: capture } } };
const context = { repo: { owner: 'owner', repo: 'repo' }, payload: { pull_request: { number: 1 } } };
run(github, context, require).then(() => process.stdout.write(body)).catch((error) => { console.error(error.message); process.exit(1); });
'@ | Set-Content -LiteralPath (Join-Path $caseRoot 'harness.js') -Encoding utf8NoBOM
        Push-Location $caseRoot
        try { $output = & node harness.js 2>&1 | Out-String }
        finally { Pop-Location }
        $LASTEXITCODE | Should -Be 0
        return $output
    }
    function New-ReportSummary([object[]]$Flaky, [switch]$Legacy) {
        $spec = [ordered]@{ specPath = 'evals/spec.yaml'; tag = 'skill=x' }
        if (-not $Legacy) { $spec.flakyStimuli = @($Flaky) }
        $totals = [ordered]@{ artifacts = 1; specs = 1; assertionsPassed = 3; assertionsFailed = 0; failedSpecs = 0 }
        if (-not $Legacy) { $totals.flakyStimuli = @($Flaky).Count }
        return [ordered]@{ totals = $totals; perSpec = @($spec)
            perArtifact = @([ordered]@{ kind = 'skill'; artifactId = 'x'; status = 'pass'; specCount = 1; assertionsPassed = 3; assertionsFailed = 0
                authoritativeFailed = 0; advisoryFailed = 0; toleratedFailed = 0 }) }
    }
    function New-ReportFlaky([string]$Name, [bool]$Advisory, [double]$ToK, [double]$Flakiness) {
        return [ordered]@{ stimulusName = $Name; specPath = 'evals/spec.yaml'; tag = 'skill=x'; advisory = $Advisory; passedTrials = 2; evaluatedTrials = 3
            expectedTrials = 3; perTrialPassRate = 0.6666666666666666; passAtK = 1.0; passToTheK = $ToK; flakinessPercent = $Flakiness; aggregatePassed = $true }
    }
}

Describe 'Merge-EvalExecution.ps1' -Tag 'Unit' {
    It 'merges the exact planned producer set in canonical order' {
        $plan = New-FanInPlan
        $result = Merge-EvalSummaryValue -Plan $plan -Summary (New-ValidFanInSummary -Plan $plan)
        $result.totals.artifacts | Should -Be 2
        @($result.producers) | Should -Be @('instruction-01', 'ordinary-01', 'prompt', 'skill-01')
    }
    It 'merges the prompt producer when the plan has no planned shards' {
        $plan = New-FanInPlan
        $plan.ordinaryShards = @()
        $plan.expectedProducers = @('prompt')
        $payload = [ordered]@{ schemaVersion = $plan.schemaVersion; manifestDigests = [ordered]@{ changedArtifacts = $plan.manifestDigests.changedArtifacts; changedSpecs = $plan.manifestDigests.changedSpecs }; baseline = [ordered]@{ required = $false; reason = $plan.baseline.reason; models = @() }; ordinaryShards = @(); expectedProducers = @($plan.expectedProducers) }
        $plan.planDigest = Get-AgentEvalValueDigest -Value $payload

        $result = Merge-EvalSummaryValue -Plan $plan -Summary @((New-FanInSummary prompt))

        @($result.producers) | Should -Be @('prompt')
    }
    It 'rejects missing producers' {
        $plan = New-FanInPlan
        $ordinary = New-FanInSummary 'ordinary-01' 'agent' $plan.planDigest
        { Merge-EvalSummaryValue -Plan $plan -Summary @($ordinary) } | Should -Throw '*Producer set*'
    }
    It 'rejects missing or poisoned ordinary diagnostic contracts' -ForEach @(
        @{ Mutation = 'missing' }
        @{ Mutation = 'poisoned' }
        @{ Mutation = 'wrong-owner' }
    ) {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        switch ($Mutation) {
            'missing' { $summaries[0].perSpec[0].diagnostics = $null }
            'poisoned' { $summaries[0].perSpec[0].diagnostics['rawOutput'] = 'synthetic-private-output' }
            'wrong-owner' { $summaries[0].perSpec[0].diagnostics.runKey = 'wrong.yaml' }
        }
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*invalid diagnostic contract*'
    }
    It 'rejects duplicate producer evidence' {
        $plan = New-FanInPlan
        { Merge-EvalSummaryValue -Plan $plan -Summary @((New-FanInSummary prompt), (New-FanInSummary prompt)) } | Should -Throw '*Duplicate producer*'
    }
    It 'reports invalid selected evidence even when producer failure totals are zero' {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $summaries[0].perSpec[0].diagnostics.attempts[0].trials[1].trialIndex = 0
        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries
        $result.totals.failedSpecs | Should -Be 1
        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.status | Should -Be 'integrity-failure'
        $spec.integrity.integrityPassed | Should -BeFalse
        $spec.integrity.issues | Should -Contain 'duplicate-trial'
    }
    It '<Outcome> one errored trial when its stimulus advisory flag is <Advisory>' -ForEach @(
        @{ Advisory = $true; Outcome = 'reports without blocking'; FailedSpecs = 0 }
        @{ Advisory = $false; Outcome = 'blocks'; FailedSpecs = 1 }
    ) {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $source = $summaries[0].perSpec[0]
        $attempt = $source.diagnostics.attempts[0]
        $trial = $attempt.trials[1]
        $trial.executionStatus = 'error'
        $trial.errorCategory = 'unknown'
        $trial.score = $null
        $trial.thresholdPassed = $null
        $trial.allGradersPassed = $false
        $trial.gradeStatus = 'missing'
        $trial.endReason = $null
        $trial.observedTurns = 0
        $trial.responseTurns = 0
        $trial.graders[0].score = $null
        $trial.graders[0].passed = $null
        $trial.graders[0].status = 'missing'
        $attempt.assertionsPassed = 1
        $attempt.erroredTrials = 1
        $attempt.exitCategory = 'unknown'
        $source | Add-Member -NotePropertyName perStimulusAdvisory -NotePropertyValue ([pscustomobject]@{ synthetic = $Advisory })

        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries

        $result.totals.failedSpecs | Should -Be $FailedSpecs
        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.integrity.integrityPassed | Should -BeFalse
        [bool]$spec.PSObject.Properties['integrityTolerance'] | Should -Be $Advisory
        ([string]$spec.status -eq 'integrity-failure') | Should -Be (-not $Advisory)
    }
    It 'preserves bounded completion evidence through authoritative fan-in' {
        $plan = New-FanInPlan
        $result = Merge-EvalSummaryValue -Plan $plan -Summary (New-ValidFanInSummary $plan)
        $trial = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0].diagnostics.attempts[0].trials[0]
        $trial.endReason | Should -Be 'completed'
        $trial.configuredTurns | Should -Be 1
        $trial.observedTurns | Should -Be 1
        $trial.responseTurns | Should -Be 1
        $trial.wallTimeMs | Should -Be 5
    }
    It 'preserves <Case> execution facts through authoritative fan-in' -ForEach @(
        @{ Case = 'observed shell and elapsed'; Elapsed = 5000; Shells = @('bash', 'powershell'); Expected = 'bash,powershell' }
        @{ Case = 'empty shell'; Elapsed = 0; Shells = @(); Expected = '' }
        @{ Case = 'unavailable'; Elapsed = $null; Shells = $null; Expected = '<null>' }
    ) {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $source = $summaries[0].perSpec[0].diagnostics.attempts[0].trials[0]
        $source.elapsedMs = $Elapsed
        $source.observedShellTools = $null
        if ($null -ne $Shells) { $source.observedShellTools = [string[]]$Shells }
        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries
        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.integrity.integrityPassed | Should -BeTrue
        $trial = $spec.diagnostics.attempts[0].trials[0]
        $trial.errorCategory | Should -Be 'none'
        $trial.elapsedMs | Should -Be $Elapsed
        if ($Expected -eq '<null>') { ($null -eq $trial.observedShellTools) | Should -BeTrue }
        else { ($trial.observedShellTools -join ',') | Should -BeExactly $Expected }
        ($null -eq $trial.graders[0].failureCodes) | Should -BeTrue
    }
    It 'handles outcome field codes through authoritative fan-in for <Case>' -ForEach @(
        @{ Case = 'independent Review fields'; Codes = @('missing-review-execution', 'missing-review-outcome'); Valid = $true }
        @{ Case = 'concurrent fields'; Codes = @('missing-sample-size', 'review-outcome-mismatch', 'wrong-decision'); Valid = $true }
        @{ Case = 'unsorted codes'; Codes = @('wrong-decision', 'missing-sample-size'); Valid = $false }
        @{ Case = 'retired generic code'; Codes = @('missing-field'); Valid = $false }
    ) {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $grader = 'experiment-outcome-separates-status-and-verdict'
        $diagnostics = $summaries[0].perSpec[0].diagnostics
        $diagnostics.expectedStimuli.synthetic.graders[0].name = $grader
        $diagnostics.selectionDigest = Get-AgentEvalValueDigest -Value $diagnostics.expectedStimuli
        foreach ($trial in $diagnostics.attempts[0].trials) {
            $trial.allGradersPassed = $false
            $trial.graders[0].name = $grader
            $trial.graders[0].passed = $false
            $trial.graders[0].score = 0.0
            $trial.graders[0].failureCodes = [string[]]$Codes
        }
        if (-not $Valid) {
            { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*invalid diagnostic contract*'
            return
        }
        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries
        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.integrity.integrityPassed | Should -BeTrue
        $spec.integrity.allChecksPassed | Should -BeFalse
        foreach ($trial in $spec.diagnostics.attempts[0].trials) {
            ($trial.graders[0].failureCodes -join ',') | Should -BeExactly ($Codes -join ',')
        }
    }
    It 'rejects a poisoned execution fact <Case>' -ForEach @(
        @{ Case = 'raw error text' }
        @{ Case = 'forged failure code' }
        @{ Case = 'unknown error category' }
    ) {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $trial = $summaries[0].perSpec[0].diagnostics.attempts[0].trials[0]
        switch ($Case) {
            'raw error text' { $trial['errorText'] = 'synthetic-private-error' }
            'forged failure code' { $trial.graders[0].failureCodes = @('state-mismatch') }
            'unknown error category' { $trial.errorCategory = 'synthetic-private' }
        }
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*invalid diagnostic contract*'
    }
    It 'rejects a self-consistent reduced population against the canonical plan' {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $summaries[0].perSpec[0].diagnostics = New-FanInDiagnostics 'alpha.yaml' 1
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*population differs from the canonical plan*'
    }
    It 'rejects an incomplete ordinary shard' {
        $plan = New-FanInPlan
        $summaries = @(New-ValidFanInSummary -Plan $plan)
        $summaries[0].perArtifact = @()
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*artifact evidence is incomplete*'
    }
    It 'rejects a wrong ordinary plan digest' {
        $plan = New-FanInPlan
        $summaries = @(New-ValidFanInSummary -Plan $plan)
        $summaries[0].planDigest = 'wrong'
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*wrong plan digest*'
    }
    It 'rejects a planned target shard with the wrong kind or manifest digests' {
        $plan = New-FanInPlan
        $summaries = @(New-ValidFanInSummary -Plan $plan)
        $summaries[1].kindFilter = @('skill')
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*wrong kind*'

        $summaries = @(New-ValidFanInSummary -Plan $plan)
        $summaries[1].manifestDigests.changedSpecs = 'sha256:wrong'
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*wrong manifest digests*'
    }

    It 'preserves reliability fields and sums optional flaky totals across producers' {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        Add-FanInReliability $summaries[0].perSpec[0].diagnostics
        $summaries[0].perSpec[0] | Add-Member -NotePropertyName flakyStimuli -NotePropertyValue @([ordered]@{ stimulusName = 'synthetic'; passToTheK = 0.25 })
        $summaries[0].totals | Add-Member -NotePropertyName flakyStimuli -NotePropertyValue 1
        $summaries[1].totals | Add-Member -NotePropertyName flakyStimuli -NotePropertyValue 2

        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries

        $result.totals.flakyStimuli | Should -Be 3
        $result.totals.failedSpecs | Should -Be 0
        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.integrity.integrityPassed | Should -BeTrue
        $spec.diagnostics.attempts[0].perStimulus[0].passToTheK | Should -Be 1.0
        $spec.flakyStimuli[0].stimulusName | Should -Be 'synthetic'
        ($result | ConvertTo-Json -Depth 50) | Should -Not -Match 'synthetic-private'
    }
    It 'records a grading-error trial with a passing score as an integrity failure rather than a contract failure' {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        $diagnostics = $summaries[0].perSpec[0].diagnostics
        $trial = $diagnostics.attempts[0].trials[1]
        $trial.gradeStatus = 'error'
        $trial.thresholdPassed = $false
        $trial.allGradersPassed = $false
        $diagnostics.attempts[0].assertionsPassed = 1
        $diagnostics.attempts[0].assertionsFailed = 1
        Add-FanInReliability $diagnostics

        $result = Merge-EvalSummaryValue -Plan $plan -Summary $summaries

        $spec = @($result.perSpec | Where-Object specPath -eq 'alpha.yaml')[0]
        $spec.integrity.contractValid | Should -BeTrue
        $spec.integrity.issues | Should -Contain 'grading-error'
        $spec.status | Should -Be 'integrity-failure'
        $spec.diagnostics.attempts[0].perStimulus[0].flaky | Should -BeTrue
    }
    It 'rejects tampered reliability fields on a shard' {
        $plan = New-FanInPlan
        $summaries = New-ValidFanInSummary $plan
        Add-FanInReliability $summaries[0].perSpec[0].diagnostics
        $summaries[0].perSpec[0].diagnostics.attempts[0].perStimulus[0].passToTheK = 0.5
        { Merge-EvalSummaryValue -Plan $plan -Summary $summaries } | Should -Throw '*invalid diagnostic contract*'
    }

    It 'writes bounded summary and status evidence on contract failure' {
        $planPath = Join-Path $TestDrive 'plan.json'
        $summaryDirectory = Join-Path $TestDrive 'summaries'
        $outputPath = Join-Path $TestDrive 'out/eval-summary.json'
        $statusPath = Join-Path $TestDrive 'out/status.json'
        New-Item -ItemType Directory -Path $summaryDirectory -Force | Out-Null
        New-FanInPlan | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $planPath -Encoding utf8NoBOM

        & (Join-Path $PSScriptRoot '../../evals/Merge-EvalExecution.ps1') `
            -PlanPath $planPath -SummaryDirectory $summaryDirectory `
            -OutputPath $outputPath -StatusPath $statusPath 2>$null

        $LASTEXITCODE | Should -Be 2
        $fallback = Get-Content -LiteralPath $outputPath -Raw | ConvertFrom-Json
        $fallback.fanInStatus | Should -Be 'contract-failure'
        $fallback.totals.flakyStimuli | Should -Be 0
        (Get-Content -LiteralPath $statusPath -Raw | ConvertFrom-Json).category | Should -Be 'contract'
    }

    It 'reports an evidence-category failure when a planned target shard fails specs' {
        $planPath = Join-Path $TestDrive 'evidence-plan.json'
        $summaryDirectory = Join-Path $TestDrive 'evidence-summaries'
        $outputPath = Join-Path $TestDrive 'evidence-out/eval-summary.json'
        $statusPath = Join-Path $TestDrive 'evidence-out/status.json'
        $plan = New-FanInPlan
        New-Item -ItemType Directory -Path $summaryDirectory -Force | Out-Null
        $plan | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $planPath -Encoding utf8NoBOM

        # Ownership, digests, and the producer set stay valid so the run fails on evidence, not contract.
        $summaries = New-ValidFanInSummary $plan
        $failing = @($summaries | Where-Object { $_.producer -eq 'instruction-01' })[0]
        $failing.totals.failedSpecs = 1
        $failing.totals.assertionsFailed = 1
        foreach ($summary in $summaries) {
            $producerDirectory = Join-Path $summaryDirectory ([string]$summary.producer)
            New-Item -ItemType Directory -Path $producerDirectory -Force | Out-Null
            $summary | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath (Join-Path $producerDirectory 'eval-summary.json') -Encoding utf8NoBOM
        }

        & (Join-Path $PSScriptRoot '../../evals/Merge-EvalExecution.ps1') `
            -PlanPath $planPath -SummaryDirectory $summaryDirectory `
            -OutputPath $outputPath -StatusPath $statusPath 2>$null

        $LASTEXITCODE | Should -Be 1
        $status = Get-Content -LiteralPath $statusPath -Raw | ConvertFrom-Json
        $status.status | Should -Be 'fail'
        $status.category | Should -Be 'evidence'
        (Get-Content -LiteralPath $outputPath -Raw | ConvertFrom-Json).totals.failedSpecs | Should -Be 1
    }
}

Describe 'eval-report comment' -Tag 'Unit' {
    It 'renders without a checkout step' {
        $workflow = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../../../.github/workflows/eval-validation.yml') -Raw | ConvertFrom-Yaml
        @($workflow.jobs['eval-report'].steps | Where-Object { $_.Contains('uses') -and $_.uses -like 'actions/checkout@*' }) | Should -HaveCount 0
    }
    It 'omits the flaky table for <Case>' -ForEach @(
        @{ Case = 'a clean summary'; Legacy = $false }
        @{ Case = 'a legacy summary without flaky fields'; Legacy = $true }
    ) {
        $body = Invoke-EvalReportScript -Summary @(New-ReportSummary -Flaky @() -Legacy:$Legacy) -Name ($Case -replace '\W', '-')
        $body | Should -Match '- Flaky stimuli \(advisory signal\): 0'
        $body | Should -Not -Match '<details>'
    }
    It 'lists flaky stimuli blocking first with bounded formatting' {
        $flaky = @(
            (New-ReportFlaky -Name 'advisory-low' -Advisory $true -ToK 0.04 -Flakiness 33.3),
            (New-ReportFlaky -Name 'blocking-high' -Advisory $false -ToK 0.2962962962962962 -Flakiness 33.33333333333333),
            (New-ReportFlaky -Name 'blocking-low' -Advisory $false -ToK 0.125 -Flakiness 50.0)
        )
        $body = Invoke-EvalReportScript -Summary @(New-ReportSummary -Flaky $flaky) -Name 'mixed'

        $body | Should -Match '- Flaky stimuli \(advisory signal\): 3'
        $body | Should -Match '<details><summary>\u26A0\uFE0F Flaky stimuli \(3\)</summary>'
        $rows = @($body -split "`n" | Where-Object { $_ -match '^\| `(advisory|blocking)-' })
        $rows | Should -HaveCount 3
        $rows[0] | Should -Match '^\| `blocking-low` \| `evals/spec\.yaml` \u00B7 `skill=x` \| blocking \| 2 / 3 \| 12\.5% \| 50% \| pass \|$'
        $rows[1] | Should -Match '^\| `blocking-high` .* \| 29\.6% \| 33% \|'
        $rows[2] | Should -Match '^\| `advisory-low` \| .* \| advisory \|'
    }
    It 'caps the flaky table and points to the authoritative artifact' {
        $flaky = @(foreach ($i in 1..30) { New-ReportFlaky -Name ('stim-{0:d2}' -f $i) -Advisory $false -ToK 0.5 -Flakiness 25.0 })
        $body = Invoke-EvalReportScript -Summary @(New-ReportSummary -Flaky $flaky) -Name 'capped'

        @($body -split "`n" | Where-Object { $_ -match '^\| `stim-' }) | Should -HaveCount 25
        $body | Should -Match '5 more flaky stimuli omitted; see `eval-summary\.json` in the `eval-authoritative` artifact\.'
    }
    It 'never renders untrusted fields or table-breaking characters' {
        $item = New-ReportFlaky -Name "pipe|name`nnext" -Advisory $false -ToK 0.5 -Flakiness 25.0
        $item.rawOutput = 'synthetic-private-output'
        $item.rationale = 'synthetic-private-rationale'
        $body = Invoke-EvalReportScript -Summary @(New-ReportSummary -Flaky @($item)) -Name 'untrusted'

        $body | Should -Not -Match 'synthetic-private'
        $body | Should -Match '\| `pipe name next` \|'
    }
}
