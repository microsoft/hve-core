#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

<#
    Locks where the Copilot token can reach in the eval workflows.

    Steps that install dependencies, sync environments, download or upload artifacts,
    or moderate model output run code from packages and the checkout. They must never
    receive the token. The token belongs only on steps that build the plan, test
    whether the token is present, probe the Copilot CLI, or invoke it.
#>

BeforeDiscovery {
    $script:EvalWorkflowFiles = @(
        Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot '../../../.github/workflows') -Filter '*.yml' -File |
            Where-Object { $_.Name -like 'eval-*.yml' -or $_.Name -eq 'agent-conformance.yml' } |
            ForEach-Object { @{ Name = $_.Name; Path = $_.FullName } }
    )
    $script:TokenJobs = @(
        @{ Job = 'agent-plan' }
        @{ Job = 'eval-execute' }
        @{ Job = 'equivalence-execute' }
        @{ Job = 'equivalence-advisory' }
    )
    $script:CliJobs = @(
        @{ Job = 'eval-execute' }
        @{ Job = 'equivalence-execute' }
        @{ Job = 'equivalence-advisory' }
    )
}

BeforeAll {
    $script:CopilotSecretPattern = '(?i)secrets\s*(\.|\[)\s*[''"]?copilot[-_]github[-_]token|toJSON\(\s*secrets\s*\)'

    function Test-StepReferencesCopilotSecret {
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Step)

        return ((ConvertTo-Json -InputObject $Step -Depth 20 -Compress) -match $script:CopilotSecretPattern)
    }

    function Get-CopilotStepRole {
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Step)

        $run = [string]$Step['run']
        if ($run -match '-ResumeOutputModeration') { return 'moderate' }
        if ($run -match 'if \(\[string\]::IsNullOrWhiteSpace\(\$env:COPILOT_GITHUB_TOKEN\)\)') { return 'guard' }
        if ($run -match 'Test-CopilotToken\.ps1') { return 'probe' }
        if ($run -match 'npm run ci:eval:(execute|equivalence)\b') { return 'invoke' }
        if ($run -match 'New-AgentEvalPlan\.ps1') { return 'plan' }
        return 'other'
    }

    function Test-InstallOrSyncStep {
        param([Parameter(Mandatory)][System.Collections.IDictionary]$Step)

        $run = [string]$Step['run']
        $uses = [string]$Step['uses']
        return ($run -match '\bnpm ci\b|\buv sync\b|\bpip install\b') -or
            ($uses -match 'setup-ps-modules|setup-uv|setup-node|setup-python|actions/checkout|actions/(down|up)load-artifact|actions/cache')
    }

    function Get-EvalStepsFor {
        param([Parameter(Mandatory)][string]$Job)

        return @($script:EvalWorkflow['jobs'][$Job]['steps'])
    }

    $script:EvalWorkflow = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../../../.github/workflows/eval-validation.yml') | ConvertFrom-Yaml
}

Describe 'Eval workflow Copilot token scope' -Tag 'Unit' {
    It 'Keeps the Copilot secret out of workflow and job-level env in <Name>' -ForEach $script:EvalWorkflowFiles {
        $workflow = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Yaml
        $envScopes = [System.Collections.Generic.List[object]]::new()
        $envScopes.Add(@{ Scope = 'workflow'; Value = $workflow['env'] })
        foreach ($job in $workflow['jobs'].GetEnumerator()) {
            $envScopes.Add(@{ Scope = "job:$($job.Key)"; Value = $job.Value['env'] })
        }

        $leaks = @($envScopes | Where-Object {
                $null -ne $_['Value'] -and ((ConvertTo-Json -InputObject $_['Value'] -Depth 10 -Compress) -match $script:CopilotSecretPattern)
            } | ForEach-Object { $_['Scope'] })
        $leaks | Should -BeNullOrEmpty
    }

    It 'Reads the Copilot secret only in the four token jobs of eval-validation.yml' {
        $jobs = $script:EvalWorkflow['jobs']
        $referencing = @($jobs.Keys | Where-Object { Test-StepReferencesCopilotSecret -Step $jobs[$_] }) | Sort-Object
        $referencing | Should -Be @('agent-plan', 'equivalence-advisory', 'equivalence-execute', 'eval-execute')
    }

    It 'Gives the token only to plan, guard, probe, and invoke steps in <Job>' -ForEach $script:TokenJobs {
        $tokenSteps = @(Get-EvalStepsFor -Job $Job | Where-Object { Test-StepReferencesCopilotSecret -Step $_ })
        $tokenSteps | Should -Not -BeNullOrEmpty

        foreach ($step in $tokenSteps) {
            Get-CopilotStepRole -Step $step | Should -BeIn @('plan', 'guard', 'probe', 'invoke') -Because "step '$($step['name'])' must not carry the token"
        }
    }

    It 'Passes the token to every CLI probe and invocation in <Job>' -ForEach $script:CliJobs {
        $cliSteps = @(Get-EvalStepsFor -Job $Job | Where-Object { (Get-CopilotStepRole -Step $_) -in @('probe', 'invoke') })
        $cliSteps | Should -Not -BeNullOrEmpty

        foreach ($step in $cliSteps) {
            Test-StepReferencesCopilotSecret -Step $step | Should -BeTrue -Because "step '$($step['name'])' runs the Copilot CLI"
        }
    }

    It 'Keeps install, sync, and moderation steps in <Job> free of the token' -ForEach $script:TokenJobs {
        $offending = @(Get-EvalStepsFor -Job $Job | Where-Object {
                (((Test-InstallOrSyncStep -Step $_) -or ((Get-CopilotStepRole -Step $_) -eq 'moderate'))) -and
                (Test-StepReferencesCopilotSecret -Step $_)
            } | ForEach-Object { [string]$_['name'] })
        $offending | Should -BeNullOrEmpty
    }

    It 'Disables the uv cache for every uv install in <Job>' -ForEach $script:TokenJobs {
        $uvSteps = @(Get-EvalStepsFor -Job $Job | Where-Object { [string]$_['uses'] -like '*/setup-uv' })
        foreach ($step in $uvSteps) {
            $step['with']['enable-cache'] | Should -BeExactly 'false' -Because "a restored cache must not run code beside the token in '$Job'"
        }
    }

    It 'Installs uv in eval-execute, the job that invokes the CLI, with the cache disabled' {
        $uvSteps = @(Get-EvalStepsFor -Job 'eval-execute' | Where-Object { [string]$_['uses'] -like '*/setup-uv' })
        $uvSteps | Should -HaveCount 1
        $uvSteps[0]['with']['enable-cache'] | Should -BeExactly 'false'
    }

    It 'Keeps eval-execute a clean skip when the token is absent' {
        $steps = Get-EvalStepsFor -Job 'eval-execute'
        $guard = @($steps | Where-Object { (Get-CopilotStepRole -Step $_) -eq 'guard' })
        $guard | Should -HaveCount 1
        $guard[0]['run'].Contains("'EVAL_EXECUTE=false' >> `$env:GITHUB_ENV") | Should -BeTrue
        $guard[0]['run'] | Should -Not -Match 'npm run|Test-CopilotToken'

        $gated = @($steps | Where-Object {
                (Get-CopilotStepRole -Step $_) -in @('probe', 'invoke', 'moderate') -or
                $_['name'] -eq 'Upload eval execution results'
            })
        $gated | Should -HaveCount 4
        foreach ($step in $gated) {
            $step['if'] | Should -Match "env\.EVAL_EXECUTE == 'true'" -Because "step '$($step['name'])' must skip without the token"
        }
    }

    It 'Fails equivalence before any model work when the token is absent in <Job>' -ForEach @(
        @{ Job = 'equivalence-execute' }
        @{ Job = 'equivalence-advisory' }
    ) {
        $guard = @(Get-EvalStepsFor -Job $Job | Where-Object { (Get-CopilotStepRole -Step $_) -eq 'guard' })
        $guard | Should -HaveCount 1
        $guard[0]['run'] | Should -Match "throw 'COPILOT_GITHUB_TOKEN is required"
    }

    It 'Runs output moderation in a token-free step between execution and upload in eval-execute' {
        $steps = Get-EvalStepsFor -Job 'eval-execute'
        $execute = @($steps | Where-Object { ([string]$_['run']) -match '-DeferOutputModeration' })
        $moderate = @($steps | Where-Object { ([string]$_['run']) -match '-ResumeOutputModeration' })
        $upload = @($steps | Where-Object { $_['name'] -eq 'Upload eval execution results' })
        $execute | Should -HaveCount 1
        $moderate | Should -HaveCount 1
        $upload | Should -HaveCount 1

        $steps.IndexOf($execute[0]) | Should -BeLessThan $steps.IndexOf($moderate[0])
        $steps.IndexOf($moderate[0]) | Should -BeLessThan $steps.IndexOf($upload[0])
        Test-StepReferencesCopilotSecret -Step $moderate[0] | Should -BeFalse
        $moderate[0]['if'] | Should -Match "env\.EVAL_EXECUTE_FAILED != 'true'"
        $moderate[0]['if'] | Should -Match '!cancelled\(\)'
        (@($steps | ForEach-Object { [string]$_['run'] }) -join "`n") | Should -Not -Match 'SkipOutputModeration'
    }

    It 'Passes the same kind, model, changed-spec, and shard arguments to both eval-execute phases' {
        $steps = Get-EvalStepsFor -Job 'eval-execute'
        $execute = @($steps | Where-Object { ([string]$_['run']) -match '-DeferOutputModeration' })
        $moderate = @($steps | Where-Object { ([string]$_['run']) -match '-ResumeOutputModeration' })
        $fragments = @(
            "'-Kind', `$env:MATRIX_KIND"
            "'-ChangedSpecManifestPath', 'logs/changed-spec-stimuli.json'"
            "'-Model', 'gpt-6-luna'"
            "'-PlanPath', 'logs/agent-eval-plan.json', '-ShardId', `$env:MATRIX_SHARD"
        )

        foreach ($fragment in $fragments) {
            [string]$execute[0]['run'] | Should -Match ([regex]::Escape($fragment))
            [string]$moderate[0]['run'] | Should -Match ([regex]::Escape($fragment))
        }
    }

    It 'Uploads only aggregate results from eval-execute' {
        $upload = @(Get-EvalStepsFor -Job 'eval-execute' | Where-Object { $_['name'] -eq 'Upload eval execution results' })
        [string]$upload[0]['with']['path'] | Should -Not -Match 'eval-runs|vally-eval-|moderation-|results\.jsonl'
    }
}
