#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop

    $script:WorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/evals.yml'
    $script:Workflow = Get-Content -Raw -LiteralPath $script:WorkflowPath | ConvertFrom-Yaml
    $script:OfflineJob = $script:Workflow['jobs']['offline-eval-contracts']
    $script:FundedJob = $script:Workflow['jobs']['funded-pilot']
    $script:WeeklyJob = $script:Workflow['jobs']['weekly-live-evals']
    $script:CopilotSecretPattern = '(?i)secrets\s*(\.|\[)\s*[''"]?copilot[-_]github[-_]token|toJSON\(\s*secrets\s*\)'

    function Test-ContainsCopilotSecret {
        [CmdletBinding()]
        [OutputType([bool])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowNull()]
            [object]$Value
        )

        return (ConvertTo-Json -InputObject $Value -Depth 50 -Compress) -match $script:CopilotSecretPattern
    }

    function Get-JobStep {
        [CmdletBinding()]
        [OutputType([System.Collections.IDictionary])]
        param(
            [Parameter(Mandatory = $true)]
            [System.Collections.IDictionary]$Job,

            [Parameter(Mandatory = $true)]
            [string]$Name
        )

        return @($Job['steps'] | Where-Object { [string]$_['name'] -ceq $Name })[0]
    }
}

Describe 'Eval Copilot token scope' -Tag 'Unit', 'Security' {
    It 'Keeps the token out of workflow and job environments' {
        Test-ContainsCopilotSecret -Value $script:Workflow['env'] | Should -BeFalse
        foreach ($job in $script:Workflow['jobs'].Values) {
            Test-ContainsCopilotSecret -Value $job['env'] | Should -BeFalse
        }
    }

    It 'Keeps the token out of the offline eval contract job' {
        Test-ContainsCopilotSecret -Value $script:OfflineJob | Should -BeFalse
    }

    It 'Keeps the token out of setup, validation, install, and dry-run steps in funded-pilot' {
        $safeSteps = @($script:FundedJob['steps'] | Where-Object {
                [string]$_['name'] -match '^(Checkout|Setup Node\.js|Verify baseline ancestor|Validate funded case cap|Install eval dependencies|Run funded pilot dry run)$'
            })
        $safeSteps | Should -HaveCount 6
        foreach ($step in $safeSteps) {
            Test-ContainsCopilotSecret -Value $step | Should -BeFalse -Because "step '$($step['name'])' must not receive the funded token"
        }
    }

    It 'Keeps the token out of checkout, setup, install, and upload steps in weekly-live-evals' {
        $safeSteps = @($script:WeeklyJob['steps'] | Where-Object {
                [string]$_['name'] -match '^(Checkout|Setup Node\.js|Install eval dependencies|Upload redacted summary)$'
            })
        $safeSteps | Should -HaveCount 4
        foreach ($step in $safeSteps) {
            Test-ContainsCopilotSecret -Value $step | Should -BeFalse -Because "step '$($step['name'])' must not receive the weekly live eval token"
        }
    }

    It 'Keeps the token out of declared workflow outputs and output steps' {
        Test-ContainsCopilotSecret -Value $script:Workflow['on']['workflow_call']['outputs'] | Should -BeFalse
        $outputSteps = @($script:Workflow['jobs'].Values | ForEach-Object { @($_['steps']) } |
                Where-Object { [string]$_['name'] -match '(?i)output' })
        foreach ($step in $outputSteps) {
            Test-ContainsCopilotSecret -Value $step | Should -BeFalse
        }
    }

    It 'Runs the dry path without the funded token' {
        $dryRun = Get-JobStep -Job $script:FundedJob -Name 'Run funded pilot dry run'

        $dryRun | Should -Not -BeNullOrEmpty
        [string]$dryRun['if'] | Should -CMatch 'inputs\.dry_run == true'
        [string]$dryRun['run'] | Should -Match '--dry-run'
        Test-ContainsCopilotSecret -Value $dryRun | Should -BeFalse
    }

    It 'Binds the funded token only to the non-dry direct main dispatch step' {
        $funded = Get-JobStep -Job $script:FundedJob -Name 'Run funded pilot'
        $funded | Should -Not -BeNullOrEmpty
        [string]$funded['if'] | Should -CMatch 'inputs\.dry_run != true'
        [string]$funded['env']['COPILOT_GITHUB_TOKEN'] |
            Should -CMatch 'secrets\.COPILOT_GITHUB_TOKEN'

        [string]$script:FundedJob['if'] | Should -CMatch "github\.event_name == 'workflow_dispatch'"
        [string]$script:FundedJob['if'] | Should -CMatch "github\.workflow == 'Eval contracts'"
        [string]$script:FundedJob['if'] | Should -CMatch "github\.ref == 'refs/heads/main'"

        $tokenSteps = @($script:FundedJob['steps'] | Where-Object { Test-ContainsCopilotSecret -Value $_ })
        $tokenSteps | Should -HaveCount 1
        $tokenSteps[0]['name'] | Should -BeExactly 'Run funded pilot'
    }

    It 'Binds the weekly token only to the scheduled main eval execution step' {
        $script:WeeklyJob | Should -Not -BeNullOrEmpty
        $schedule = @($script:Workflow['on']['schedule'])
        $schedule | Should -HaveCount 1
        [string]$schedule[0]['cron'] | Should -BeExactly '0 10 * * 1'

        [string]$script:WeeklyJob['if'] | Should -CMatch "github\.event_name == 'schedule'"
        [string]$script:WeeklyJob['if'] | Should -CMatch "github\.workflow == 'Eval contracts'"
        [string]$script:WeeklyJob['if'] | Should -CMatch "github\.ref == 'refs/heads/main'"
        [string]$script:WeeklyJob['if'] | Should -CMatch "vars\.WEEKLY_LIVE_EVALS_ENABLED != 'false'"
        [string]$script:WeeklyJob['needs'] | Should -BeExactly 'offline-eval-contracts'
        [string]$script:WeeklyJob['permissions']['contents'] | Should -BeExactly 'read'

        $matrixSpecs = @($script:WeeklyJob['strategy']['matrix']['spec'])
        $matrixSpecs | Should -BeExactly @(
            'hve-base'
            'hve-delivery'
            'hve-planning'
            'hve-trust-and-safety'
            'isolated-subagents'
            'investigation'
        )
        $matrixSpecs | Should -Not -Contain 'hve-experimentation'

        $weeklyRun = Get-JobStep -Job $script:WeeklyJob -Name 'Run weekly live evals'
        $weeklyRun | Should -Not -BeNullOrEmpty
        [string]$weeklyRun['env']['COPILOT_GITHUB_TOKEN'] |
            Should -CMatch 'secrets\.COPILOT_GITHUB_TOKEN'
        [string]$weeklyRun['env']['VALLY_TELEMETRY_OPTOUT'] | Should -BeExactly '1'
        [string]$weeklyRun['env']['COPILOT_HOME'] | Should -CMatch 'runner\.temp'

        $upload = Get-JobStep -Job $script:WeeklyJob -Name 'Upload redacted summary'
        $upload | Should -Not -BeNullOrEmpty
        [string]$upload['with']['path'] | Should -BeExactly '${{ runner.temp }}/pilot-summary-${{ matrix.spec }}.json'
        [int]$upload['with']['retention-days'] | Should -Be 30
        Test-ContainsCopilotSecret -Value $upload | Should -BeFalse

        $tokenSteps = @($script:WeeklyJob['steps'] | Where-Object { Test-ContainsCopilotSecret -Value $_ })
        $tokenSteps | Should -HaveCount 1
        $tokenSteps[0]['name'] | Should -BeExactly 'Run weekly live evals'
    }

    It 'Restricts COPILOT_GITHUB_TOKEN across the workflow to Run funded pilot and Run weekly live evals' {
        $allTokenSteps = @($script:Workflow['jobs'].Values |
                ForEach-Object { @($_['steps']) } |
                Where-Object { Test-ContainsCopilotSecret -Value $_ } |
                ForEach-Object { [string]$_['name'] } |
                Sort-Object)

        $allTokenSteps | Should -BeExactly @('Run funded pilot', 'Run weekly live evals')
    }
}
