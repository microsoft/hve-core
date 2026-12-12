#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# The cache gate is bash, so its behavior tests need a bash on the host.
$script:BashCommand = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1).Source
$script:SkipGateTests = -not $script:BashCommand

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop

    $script:BashCommand = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1).Source
    $script:ActionPath = Join-Path $PSScriptRoot '../../../.github/actions/setup-ps-modules/action.yml'
    $script:ActionYaml = Get-Content -Raw $script:ActionPath | ConvertFrom-Yaml
    $script:ActionRaw  = Get-Content -Raw $script:ActionPath
    $script:EvalWorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/eval-validation.yml'
    $script:EvalWorkflow = Get-Content -Raw $script:EvalWorkflowPath | ConvertFrom-Yaml
    $script:ReleaseWorkflow = Get-Content -Raw (Join-Path $PSScriptRoot '../../../.github/workflows/release-vsix-publish.yml') | ConvertFrom-Yaml
    $script:UvActionYaml = Get-Content -Raw (Join-Path $PSScriptRoot '../../../.github/actions/setup-uv/action.yml') | ConvertFrom-Yaml
    $script:GateStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-gate' }

    function Invoke-PSModuleCacheGate {
        <#
        .SYNOPSIS
            Runs the cache gate step body in bash with a GitHub Actions environment.
        .PARAMETER Environment
            Variables that override the default push-to-main environment.
        .OUTPUTS
            [pscustomobject] Exit code, step output, and the cache and save values the step wrote.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Environment
        )

        $variables = @{
            RUNNER_ENVIRONMENT = 'github-hosted'
            GITHUB_EVENT_NAME  = 'push'
            GITHUB_REF         = 'refs/heads/main'
            INPUT_ENABLE_CACHE = 'auto'
            GITHUB_OUTPUT      = 'github-output.txt'
        }
        foreach ($name in $Environment.Keys) { $variables[$name] = $Environment[$name] }

        $fixture = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $fixture | Out-Null
        [IO.File]::WriteAllText((Join-Path $fixture 'gate.sh'), ($script:GateStep.run -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))

        $saved = @{}
        foreach ($name in $variables.Keys) {
            $saved[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, [string]$variables[$name])
        }
        Push-Location -LiteralPath $fixture
        try {
            $output = & $script:BashCommand ./gate.sh 2>&1
            $exitCode = $LASTEXITCODE
        }
        finally {
            Pop-Location
            foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
        }

        $values = @{}
        $outputPath = Join-Path $fixture 'github-output.txt'
        if (Test-Path -LiteralPath $outputPath) {
            foreach ($line in Get-Content -LiteralPath $outputPath) {
                $key, $value = $line -split '=', 2
                $values[$key] = $value
            }
        }
        return [pscustomobject]@{
            ExitCode = $exitCode
            Output   = [string]::Join("`n", [string[]]@($output))
            Cache    = $values['cache']
            Save     = $values['save']
        }
    }
}

Describe 'setup-ps-modules composite action' -Tag 'Unit' {
    Context 'inputs' {
        It 'Does not expose a scope input' {
            $script:ActionYaml.inputs.Keys | Should -Not -Contain 'scope'
        }

        It 'Exposes import, force, modules, and cache-key-suffix inputs' {
            $script:ActionYaml.inputs.Keys | Should -Contain 'import'
            $script:ActionYaml.inputs.Keys | Should -Contain 'force'
            $script:ActionYaml.inputs.Keys | Should -Contain 'modules'
            $script:ActionYaml.inputs.Keys | Should -Contain 'cache-key-suffix'
        }

        It 'Exposes enable-cache, which defaults to auto' {
            $script:ActionYaml.inputs.Keys | Should -Contain 'enable-cache'
            $script:ActionYaml.inputs['enable-cache'].default | Should -Be 'auto'
        }
    }

    Context 'install step' {
        It 'Hardcodes Scope to CurrentUser' {
            $script:ActionRaw | Should -Match "Scope\s*=\s*'CurrentUser'"
        }

        It 'Does not reference inputs.scope' {
            $script:ActionRaw | Should -Not -Match 'inputs\.scope'
        }

        It 'Runs unconditionally without a cache-hit gate' {
            $installStep = $script:ActionYaml.runs.steps | Where-Object { $_.name -eq 'Install PowerShell modules' }
            $installStep.Keys | Should -Not -Contain 'if'
        }
    }

    Context 'cache path' {
        It 'Caches the CurrentUser module location' {
            $cacheStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache' }
            $cacheStep.with.path | Should -Be '~/.local/share/powershell/Modules'
        }

        It 'Keys a module selection apart from the full install' {
            $selectionStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-selection' }
            $selectionStep.if | Should -Be "inputs.modules != ''"
            $cacheStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache' }
            $cacheStep.with.key | Should -Match ([regex]::Escape("steps.ps-selection.outputs.key && format('-{0}', steps.ps-selection.outputs.key)"))
        }
    }

    Context 'eval workflow consumers' {
        It 'Uses fail-closed shared setup after checkout in <Job>' -ForEach @(
            @{ Job = 'eval-validation'; NextStep = 'Create logs directory' }
            @{ Job = 'content-moderation'; NextStep = 'Install uv' }
            @{ Job = 'agent-plan'; NextStep = 'Download changed-artifact manifest' }
            @{ Job = 'eval-execute'; NextStep = 'Install uv' }
            @{ Job = 'equivalence-execute'; NextStep = 'Create logs directory' }
        ) {
            $steps = @($script:EvalWorkflow.jobs[$Job].steps)
            $setupSteps = @($steps | Where-Object { $_.uses -eq '$/.github/actions/setup-ps-modules' })
            $setupSteps | Should -HaveCount 1
            $setupStep = $setupSteps[0]
            $setupIndex = [array]::IndexOf($steps, $setupStep)
            $checkoutStep = @($steps | Where-Object { $_.uses -like 'actions/checkout@*' })
            $checkoutStep | Should -HaveCount 1
            $setupIndex | Should -BeGreaterThan ([array]::IndexOf($steps, $checkoutStep[0]))
            $steps[$setupIndex + 1].name | Should -Be $NextStep
            $setupStep.Keys | Should -Not -Contain 'if'
            $setupStep.Keys | Should -Not -Contain 'continue-on-error'
            $setupStep.Keys | Should -Not -Contain 'run'
            $setupStep.with.Keys | Should -Not -Contain 'force'
            ($steps.run -join "`n") | Should -Not -Match '\bInstall-Module\b'
        }

        It 'Installs only PowerShell-Yaml in every eval job' {
            $setupSteps = @(foreach ($job in $script:EvalWorkflow.jobs.Values) {
                @($job.steps) | Where-Object { $_.uses -eq '$/.github/actions/setup-ps-modules' }
            })
            $setupSteps.Count | Should -BeGreaterThan 0
            foreach ($setupStep in $setupSteps) { $setupStep.with.modules | Should -Be 'PowerShell-Yaml' }
        }
    }

    Context 'release consumers' {
        It 'Turns the cache off for the published-release verification step' {
            $steps = @($script:ReleaseWorkflow.jobs['validate-release'].steps)
            $setupSteps = @($steps | Where-Object { $_.uses -eq '$/.github/actions/setup-ps-modules' })
            $setupSteps | Should -HaveCount 1
            $setupSteps[0].with['enable-cache'] | Should -Be 'false'
        }
    }

    Context 'cache gate' {
        It 'Saves only through the save step gated on cache and save' {
            $saveStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache' }
            $saveStep.if | Should -Be "steps.ps-gate.outputs.cache == 'true' && steps.ps-gate.outputs.save == 'true'"
        }

        It 'Restores without saving through a restore-only step gated on cache alone' {
            $restoreStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache-restore' }
            $restoreStep.uses | Should -Match '^actions/cache/restore@'
            $restoreStep.if | Should -Be "steps.ps-gate.outputs.cache == 'true' && steps.ps-gate.outputs.save != 'true'"
        }

        It 'Restores from the same path and key that the save step writes' {
            $saveStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache' }
            $restoreStep = $script:ActionYaml.runs.steps | Where-Object { $_.id -eq 'ps-cache-restore' }
            $restoreStep.with.path | Should -Be $saveStep.with.path
            $restoreStep.with.key | Should -Be $saveStep.with.key
        }

        It 'Pins the cache actions to the commit setup-uv uses' {
            $expected = @($script:UvActionYaml.runs.steps | ForEach-Object { [string]$_.uses } |
                    Where-Object { $_ -like 'actions/cache*' } | Sort-Object -Unique)
            $actual = @($script:ActionYaml.runs.steps | ForEach-Object { [string]$_.uses } |
                    Where-Object { $_ -like 'actions/cache*' } | Sort-Object -Unique)
            $expected | Should -Not -BeNullOrEmpty
            ($actual -join ',') | Should -Be ($expected -join ',')
        }
    }

    Context 'cache gate resolution' -Skip:$script:SkipGateTests {
        It 'Resolves cache=<Cache> and save=<Save> for <Name>' -ForEach @(
            @{ Name = 'a push to main'; Environment = @{}; Cache = 'true'; Save = 'true' }
            @{ Name = 'a tag push'; Environment = @{ GITHUB_REF = 'refs/tags/v3.1.44' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'a release'; Environment = @{ GITHUB_EVENT_NAME = 'release'; GITHUB_REF = 'refs/tags/v3.1.44' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'workflow_run'; Environment = @{ GITHUB_EVENT_NAME = 'workflow_run' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'pull_request_target'; Environment = @{ GITHUB_EVENT_NAME = 'pull_request_target' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'merge_group'; Environment = @{ GITHUB_EVENT_NAME = 'merge_group' }; Cache = 'true'; Save = 'false' }
            @{ Name = 'a self-hosted runner'; Environment = @{ RUNNER_ENVIRONMENT = 'self-hosted' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'enable-cache false'; Environment = @{ INPUT_ENABLE_CACHE = 'false' }; Cache = 'false'; Save = 'false' }
            @{ Name = 'enable-cache true on a release'; Environment = @{ GITHUB_EVENT_NAME = 'release'; GITHUB_REF = 'refs/tags/v3.1.44'; INPUT_ENABLE_CACHE = 'true' }; Cache = 'true'; Save = 'true' }
        ) {
            $result = Invoke-PSModuleCacheGate -Environment $Environment
            $result.ExitCode | Should -Be 0
            $result.Cache | Should -Be $Cache
            $result.Save | Should -Be $Save
        }

        It 'Fails on an enable-cache value other than auto, true, or false' {
            $result = Invoke-PSModuleCacheGate -Environment @{ INPUT_ENABLE_CACHE = 'yes' }
            $result.ExitCode | Should -Not -Be 0
            $result.Output | Should -Match 'enable-cache must be auto, true, or false'
        }
    }
}
