#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot 'WorkflowShellHelpers.psm1') -Force
}

AfterAll {
    Remove-Module WorkflowShellHelpers -Force -ErrorAction SilentlyContinue
}

Describe 'WorkflowShellHelpers' -Tag 'Unit' {
    It 'Normalizes backslashes for Bash paths' {
        Format-UnixPathForBash -Path 'C:\repo\scripts\tool.sh' | Should -BeExactly 'C:/repo/scripts/tool.sh'
        Format-UnixPathForBash -Path '/opt/homebrew/bin/bash' | Should -BeExactly '/opt/homebrew/bin/bash'
    }

    It 'Never skips on Linux hosts even when Bash is missing' {
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('find') -IsLinuxHost $true -BashPathOverride ''
        $envInfo.CanRun | Should -BeFalse
        $envInfo.Skip | Should -BeFalse
        $envInfo.MissingTools | Should -Contain 'bash (>= 4)'
        $envInfo.SkipReason | Should -Match 'Missing required workflow shell tools'
    }

    It 'Skips with an explicit reason on non-Linux hosts when Bash is missing' {
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('find') -IsLinuxHost $false -BashPathOverride ''
        $envInfo.CanRun | Should -BeFalse
        $envInfo.Skip | Should -BeTrue
        $envInfo.MissingTools | Should -Contain 'bash (>= 4)'
        $envInfo.SkipReason | Should -Match 'brew install bash findutils coreutils jq'
    }

    It 'Returns null when Resolve-Bash4Command receives no valid candidate' {
        Resolve-Bash4Command -CandidatePaths @('/nonexistent/path/to/bash') | Should -BeNullOrEmpty
    }

    It 'Throws explicitly via Test-SkipWorkflowShellFixture on Linux when required tools are missing' {
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('find') -IsLinuxHost $true -BashPathOverride ''
        { Test-SkipWorkflowShellFixture -ShellEnvironment $envInfo } | Should -Throw '*Missing required workflow shell tools*'
    }

    It 'Resolves shasum -a 256 fallback before deciding to skip when native sha256sum is absent' {
        if (-not (Get-Command shasum -CommandType Application -ErrorAction SilentlyContinue) -and
            -not (Test-Path -LiteralPath '/usr/bin/shasum' -PathType Leaf)) {
            Set-ItResult -Skipped -Because 'Host does not provide shasum for fallback testing'
            return
        }

        Mock Resolve-GnuToolCommand { return $null } -ModuleName WorkflowShellHelpers -ParameterFilter { $ToolName -eq 'sha256sum' }
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('sha256sum') -IsLinuxHost $false
        if (-not $envInfo.BashPath) {
            Set-ItResult -Skipped -Because $envInfo.SkipReason
            return
        }

        $envInfo.CanRun | Should -BeTrue
        $envInfo.Skip | Should -BeFalse
        $envInfo.ToolArgs['sha256sum'] | Should -Be @('-a', '256')

        $shimDir = $null
        try {
            $shimDir = New-GnuToolShimDirectory -ShellEnvironment $envInfo
            $env:HVE_TEST_SHIM_DIR = Format-UnixPathForBash -Path $shimDir
            try {
                $digestOut = & $envInfo.BashPath -c 'export PATH="$HVE_TEST_SHIM_DIR:$PATH"; printf test | sha256sum' 2>&1
                $LASTEXITCODE | Should -Be 0
                ($digestOut -join "`n") | Should -Match '^9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08\b'
            }
            finally {
                Remove-Item -Path Env:HVE_TEST_SHIM_DIR -ErrorAction SilentlyContinue
            }
        }
        finally {
            if ($shimDir -and (Test-Path -LiteralPath $shimDir)) {
                Remove-Item -LiteralPath $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    It 'Refuses to overwrite colliding wrappers in a caller-supplied directory' {
        $existingDir = Join-Path $TestDrive 'existing-shim-dir'
        New-Item -ItemType Directory -Path $existingDir -Force | Out-Null
        $existingBash = Join-Path $existingDir 'bash'
        Set-Content -LiteralPath $existingBash -Value 'sentinel-bash' -NoNewline

        $fakeEnv = [pscustomobject]@{
            BashPath = '/bin/sh'
            Tools    = [ordered]@{ find = '/usr/bin/find' }
            ToolArgs = [ordered]@{}
        }

        { New-GnuToolShimDirectory -ShellEnvironment $fakeEnv -Path $existingDir } |
            Should -Throw "*Refusing to overwrite existing shim 'bash'*"
        Get-Content -LiteralPath $existingBash -Raw | Should -BeExactly 'sentinel-bash'
        Test-Path -LiteralPath (Join-Path $existingDir 'find') | Should -BeFalse
    }

    It 'Rolls back created directory and files when chmod fails' {
        if ($IsWindows) {
            Set-ItResult -Skipped -Because 'chmod rollback applies only on Unix hosts'
            return
        }

        Mock Invoke-ChmodExecutable { throw 'simulated chmod failure' } -ModuleName WorkflowShellHelpers
        $targetDir = Join-Path $TestDrive 'rollback-dir'
        $fakeEnv = [pscustomobject]@{
            BashPath = '/bin/sh'
            Tools    = [ordered]@{}
            ToolArgs = [ordered]@{}
        }

        { New-GnuToolShimDirectory -ShellEnvironment $fakeEnv -Path $targetDir } |
            Should -Throw '*simulated chmod failure*'
        Test-Path -LiteralPath $targetDir | Should -BeFalse
    }

    It 'Resolves Bash 4+ and builds working GNU tool shims when available' {
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('find', 'sha256sum', 'sort', 'readlink')
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $envInfo) {
            return
        }

        $envInfo.CanRun | Should -BeTrue
        $envInfo.BashPath | Should -Not -BeNullOrEmpty
        $shimDir = $null
        try {
            $shimDir = New-GnuToolShimDirectory -ShellEnvironment $envInfo
            $env:HVE_TEST_SHIM_DIR = Format-UnixPathForBash -Path $shimDir
            try {
                $probe = & $envInfo.BashPath -c 'export PATH="$HVE_TEST_SHIM_DIR:$PATH"; (( BASH_VERSINFO[0] >= 4 )) && find . -maxdepth 0 -printf "%f" >/dev/null && printf "b\0a\0" | sort -z >/dev/null && printf "ok" | sha256sum >/dev/null && readlink --version >/dev/null && echo OK' 2>&1
                $LASTEXITCODE | Should -Be 0
                ($probe -join "`n") | Should -Match 'OK'
            }
            finally {
                Remove-Item -Path Env:HVE_TEST_SHIM_DIR -ErrorAction SilentlyContinue
            }
        }
        finally {
            if ($shimDir -and (Test-Path -LiteralPath $shimDir)) {
                Remove-Item -LiteralPath $shimDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
