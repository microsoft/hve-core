#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop

    $script:WorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/evals.yml'
    $script:Workflow = Get-Content -Raw -LiteralPath $script:WorkflowPath | ConvertFrom-Yaml
    $script:OfflineJob = $script:Workflow['jobs']['offline-eval-contracts']
    $script:FundedJob = $script:Workflow['jobs']['funded-pilot']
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

    function Get-FundedStep {
        [CmdletBinding()]
        [OutputType([System.Collections.IDictionary])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Name
        )

        return @($script:FundedJob['steps'] | Where-Object { [string]$_['name'] -ceq $Name })[0]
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

    It 'Keeps the token out of setup, validation, install, and dry-run steps' {
        $safeSteps = @($script:FundedJob['steps'] | Where-Object {
                [string]$_['name'] -match '^(Checkout|Setup Node\.js|Verify baseline ancestor|Validate funded case cap|Install eval dependencies|Run funded pilot dry run)$'
            })
        $safeSteps | Should -HaveCount 6
        foreach ($step in $safeSteps) {
            Test-ContainsCopilotSecret -Value $step | Should -BeFalse -Because "step '$($step['name'])' must not receive the funded token"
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
        $dryRun = Get-FundedStep -Name 'Run funded pilot dry run'

        $dryRun | Should -Not -BeNullOrEmpty
        [string]$dryRun['if'] | Should -CMatch "inputs\.dry_run == true"
        [string]$dryRun['run'] | Should -Match '--dry-run'
        Test-ContainsCopilotSecret -Value $dryRun | Should -BeFalse
    }

    It 'Binds the funded token only to the non-dry direct main dispatch step' {
        $funded = Get-FundedStep -Name 'Run funded pilot'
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
}
