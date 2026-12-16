#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    . (Join-Path $script:RepositoryRoot 'scripts/agentic-workflows/Compile-BacklogGroomWorkflow.ps1')
    $script:RawWorkflow = @'
# gh-aw-metadata: {"compiler_version":"v1.2.2"}
jobs:
  activation:
    steps:
      - name: Checkout .github and .agents folders
        if: steps.resolve-host-repo.outputs.target_repo == github.repository
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false
          repository: ${{ steps.resolve-host-repo.outputs.target_repo }}
          ref: ${{ steps.resolve-host-repo.outputs.target_checkout_ref }}
          sparse-checkout: |
            .github
            .agents
            .claude
            .codex
            .gemini
            .pi
          sparse-checkout-cone-mode: true
          fetch-depth: 1
      - name: Existing toolkit pin
        uses: actions/github-script@3a2844b7e9c422d3c10d287c895573f7108da1b3 # v9.0.0
  agent:
    steps:
      - name: Set runtime paths
        id: set-runtime-paths
        env:
          GH_AW_RUNNER_TOOL_CACHE: ${{ runner.tool_cache }}
        run: | # zizmor: ignore[github-env] - runner.tool_cache is set by GitHub Actions, not user input.
          if [ -z "${RUNNER_TOOL_CACHE:-}" ]; then
            echo "RUNNER_TOOL_CACHE=${GH_AW_RUNNER_TOOL_CACHE}" >> "$GITHUB_ENV"
          fi
          {
            echo "GH_AW_SAFE_OUTPUTS=${RUNNER_TEMP}/gh-aw/safeoutputs/outputs.jsonl"
            echo "GH_AW_SAFE_OUTPUTS_CONFIG_PATH=${RUNNER_TEMP}/gh-aw/safeoutputs/config.json"
            echo "GH_AW_SAFE_OUTPUTS_TOOLS_PATH=${RUNNER_TEMP}/gh-aw/safeoutputs/tools.json"
          } >> "$GITHUB_OUTPUT"
'@
    $script:RawWorkflow = $script:RawWorkflow.Replace("`r`n", "`n") + "`n"
    $script:NodeFixtureRunner = Join-Path $TestDrive 'runtime-fixture.cjs'
    [IO.File]::WriteAllText($script:NodeFixtureRunner, @'
const fs = require('node:fs');
const input = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const exported = [];
const outputs = {};
const core = {
  exportVariable: (name, value) => exported.push([name, value]),
  setOutput: (name, value) => { outputs[name] = value; }
};
new Function('core', 'process', input.body)(core, {env: input.env});
process.stdout.write(JSON.stringify({exported, outputs}));
'@, [Text.UTF8Encoding]::new($false))
}

Describe 'Backlog workflow compiler hardening' -Tag 'Unit' {
    It 'Preserves sparse checkout behavior while binding directly to the executing workflow' {
        $document = ConvertTo-HardenedBacklogWorkflow -Content $script:RawWorkflow | ConvertFrom-Yaml
        $checkout = $document.jobs.activation.steps[1]
        $checkout.with.Keys | Should -Not -Contain 'repository'
        $checkout.with.Keys | Should -Not -Contain 'ref'
        $checkout.with.'persist-credentials' | Should -BeFalse
        $checkout.with.'fetch-depth' | Should -Be 1
        $checkout.if | Should -BeExactly 'steps.resolve-host-repo.outputs.target_repo == github.repository'
        $checkout.with.'sparse-checkout' | Should -Match '\.github'
        $checkout.with.'sparse-checkout' | Should -Match '\.pi'
    }

    It 'Requires a full job SHA equal to the default checkout event SHA before checkout' -ForEach @(
        @{ JobSha = ('2' * 40); CallerSha = ('2' * 40); Succeeds = $true }
        @{ JobSha = ('2' * 40); CallerSha = ('3' * 40); Succeeds = $false }
        @{ JobSha = ''; CallerSha = ''; Succeeds = $false }
        @{ JobSha = 'main'; CallerSha = 'main'; Succeeds = $false }
        @{ JobSha = (('2' * 40) + "`n"); CallerSha = (('2' * 40) + "`n"); Succeeds = $false }
    ) {
        $document = ConvertTo-HardenedBacklogWorkflow -Content $script:RawWorkflow | ConvertFrom-Yaml
        $guard = $document.jobs.activation.steps[0]
        $guard.name | Should -BeExactly 'Validate activation checkout identity'
        $guard.if | Should -BeExactly $document.jobs.activation.steps[1].if
        $guard.env.JOB_WORKFLOW_SHA | Should -BeExactly '${{ job.workflow_sha }}'
        $guard.env.EVENT_SHA | Should -BeExactly '${{ github.sha }}'
        $inputPath = Join-Path $TestDrive 'identity-input.json'
        @{ body = $guard.with.script; env = @{ JOB_WORKFLOW_SHA = $JobSha; EVENT_SHA = $CallerSha } } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $inputPath -Encoding utf8NoBOM
        $result = & node $script:NodeFixtureRunner $inputPath 2>&1
        if ($Succeeds) {
            $LASTEXITCODE | Should -Be 0
        }
        else {
            $LASTEXITCODE | Should -Not -Be 0
            ($result -join "`n") | Should -Match 'same-commit self-repository workflow caller'
        }
    }

    It 'Is idempotent and accepts the actual generated repository output' {
        $first = ConvertTo-HardenedBacklogWorkflow -Content $script:RawWorkflow
        ConvertTo-HardenedBacklogWorkflow -Content $first | Should -BeExactly $first
        $lockPath = Join-Path $script:RepositoryRoot '.github/workflows/backlog-groom.lock.yml'
        $actual = [IO.File]::ReadAllText($lockPath).Replace("`r`n", "`n")
        ConvertTo-HardenedBacklogWorkflow -Content $actual | Should -BeExactly $actual
    }

    It 'Rejects unsupported compiler output and changed or duplicated targets' -ForEach @(
        @{ Old = 'v1.2.2'; New = 'v1.3.0' }
        @{ Old = 'fetch-depth: 1'; New = 'fetch-depth: 2' }
        @{ Old = 'outputs.jsonl'; New = 'other.jsonl' }
        @{ Old = '      - name: Set runtime paths'; New = "      - name: Set runtime paths`n      - name: Set runtime paths" }
    ) {
        { ConvertTo-HardenedBacklogWorkflow -Content $script:RawWorkflow.Replace($Old, $New) } | Should -Throw
    }

    It 'Passes newline-bearing runner paths as single toolkit values and preserves an existing cache' {
        $document = ConvertTo-HardenedBacklogWorkflow -Content $script:RawWorkflow | ConvertFrom-Yaml
        $runtime = $document.jobs.agent.steps[0]
        $runtime.id | Should -BeExactly 'set-runtime-paths'
        $runtime.uses | Should -Match '^actions/github-script@[0-9a-f]{40}$'
        foreach ($cache in @('', '/existing/cache')) {
            $inputPath = Join-Path $TestDrive 'runtime-input.json'
            @{
                body = $runtime.with.script
                env = @{
                    RUNNER_TOOL_CACHE = $cache
                    GH_AW_RUNNER_TOOL_CACHE = "/cache`nINJECTED=yes"
                    RUNNER_TEMP = "/temp`r`nINJECTED=yes"
                }
            } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $inputPath -Encoding utf8NoBOM
            $actual = & node $script:NodeFixtureRunner $inputPath | ConvertFrom-Json -AsHashtable
            $LASTEXITCODE | Should -Be 0
            if ($cache) {
                $actual.exported.Count | Should -Be 0
            }
            else {
                $actual.exported.Count | Should -Be 1
                $actual.exported[0][0] | Should -BeExactly 'RUNNER_TOOL_CACHE'
                $actual.exported[0][1] | Should -BeExactly "/cache`nINJECTED=yes"
            }
            $actual.outputs.Count | Should -Be 3
            $actual.outputs.GH_AW_SAFE_OUTPUTS | Should -BeExactly "/temp`r`nINJECTED=yes/gh-aw/safeoutputs/outputs.jsonl"
            $actual.outputs.GH_AW_SAFE_OUTPUTS_CONFIG_PATH | Should -BeExactly "/temp`r`nINJECTED=yes/gh-aw/safeoutputs/config.json"
            $actual.outputs.GH_AW_SAFE_OUTPUTS_TOOLS_PATH | Should -BeExactly "/temp`r`nINJECTED=yes/gh-aw/safeoutputs/tools.json"
        }
    }
}

Describe 'Backlog compiler failure recovery' -Tag 'Unit' {
    BeforeEach {
        $script:FixtureRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $workflowDirectory = Join-Path $script:FixtureRoot '.github/workflows'
        New-Item -ItemType Directory -Path $workflowDirectory -Force | Out-Null
        $script:FixtureLock = Join-Path $workflowDirectory 'backlog-groom.lock.yml'
        $script:PriorBytes = [Text.Encoding]::UTF8.GetBytes("prior lock`r`n")
        [IO.File]::WriteAllBytes($script:FixtureLock, $script:PriorBytes)
        $script:CompilerOutput = $script:RawWorkflow
        $script:CompilerExitCode = 0
        Mock gh {
            $script:CompilerArguments = $args -join ' '
            [IO.File]::WriteAllText($script:FixtureLock, $script:CompilerOutput)
            $global:LASTEXITCODE = $script:CompilerExitCode
        }
    }

    It 'Compiles with pinned action mode and writes only fully hardened output' {
        Invoke-BacklogGroomCompilation -RepositoryRoot $script:FixtureRoot
        $script:CompilerArguments | Should -BeExactly 'aw compile backlog-groom --action-mode action --action-tag v1.2.2'
        [IO.File]::ReadAllText($script:FixtureLock) | Should -BeExactly (ConvertTo-HardenedBacklogWorkflow $script:RawWorkflow)
    }

    It 'Restores the exact prior bytes when compiler output drifts' {
        $script:CompilerOutput = $script:RawWorkflow.Replace('outputs.jsonl', 'other.jsonl')
        { Invoke-BacklogGroomCompilation -RepositoryRoot $script:FixtureRoot } | Should -Throw '*step shape*'
        [IO.File]::ReadAllBytes($script:FixtureLock) | Should -Be $script:PriorBytes
    }

    It 'Restores the exact prior bytes after a compiler failure' {
        $script:CompilerExitCode = 17
        { Invoke-BacklogGroomCompilation -RepositoryRoot $script:FixtureRoot } | Should -Throw '*exit code 17*'
        [IO.File]::ReadAllBytes($script:FixtureLock) | Should -Be $script:PriorBytes
    }
}
