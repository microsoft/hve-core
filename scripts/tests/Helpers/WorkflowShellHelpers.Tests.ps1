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

    It 'Resolves Bash 4+ and builds working GNU tool shims when available' {
        $envInfo = Get-WorkflowShellEnvironment -RequiredTools @('find', 'sha256sum', 'sort', 'readlink')
        if ($envInfo.Skip) {
            Set-ItResult -Skipped -Because $envInfo.SkipReason
            return
        }

        $envInfo.CanRun | Should -BeTrue
        $envInfo.BashPath | Should -Not -BeNullOrEmpty
        $shimDir = New-GnuToolShimDirectory -ShellEnvironment $envInfo
        try {
            $unixShim = Format-UnixPathForBash -Path $shimDir
            $probe = & $envInfo.BashPath -c "export PATH='$unixShim':`$PATH; (( BASH_VERSINFO[0] >= 4 )) && find . -maxdepth 0 -printf '%f' >/dev/null && printf 'b\0a\0' | sort -z >/dev/null && printf 'ok' | sha256sum >/dev/null && readlink --version >/dev/null && echo OK" 2>&1
            $LASTEXITCODE | Should -Be 0
            ($probe -join "`n") | Should -Match 'OK'
        }
        finally {
            Remove-Item -LiteralPath $shimDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}
