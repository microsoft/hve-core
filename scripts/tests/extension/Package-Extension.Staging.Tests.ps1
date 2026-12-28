#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../extension/Package-Extension.ps1')
    Import-Module (Join-Path $PSScriptRoot 'ExtensionTestFixtures.psm1') -Force
    $script:PackageScriptPath = (Resolve-Path (Join-Path $PSScriptRoot '../../extension/Package-Extension.ps1')).Path

    function New-TransactionFakeVsceExecutable {
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [string]$Version,

            [Parameter(Mandatory = $false)]
            [int]$ExitCode = 0,

            [Parameter(Mandatory = $false)]
            [string]$Content = 'fixture vsix'
        )

        $script = @(
            '#!/bin/sh'
            'if [ "$1" = "--version" ]; then'
            "  echo $Version"
            '  exit 0'
            'fi'
            'printf "%s\n" "$@" > vsce-args.txt'
            'cp package.json vsce-observed-package.json'
            'cp README.md vsce-observed-readme.md'
            'output='
            'while [ "$#" -gt 0 ]; do'
            '  if [ "$1" = "--out" ]; then'
            '    shift'
            '    output="$1"'
            '  fi'
            '  shift'
            'done'
            '[ -n "$output" ] || exit 90'
            "printf '%s' `"$Content`" > `"`$output`""
            "exit $ExitCode"
            ''
        ) -join "`n"
        Set-FixtureFile -Path $Path -Value $script
        chmod +x $Path
        return (Resolve-Path -LiteralPath $Path).Path
    }

    function Get-OrdinalSorted {
        <#
        .SYNOPSIS
        Returns strings sorted with ordinal comparison.
        .PARAMETER Value
        Strings to sort.
        .OUTPUTS
        [string[]] Ordinal-sorted strings.
        #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowEmptyCollection()]
            [string[]]$Value
        )

        $sorted = [string[]]@($Value)
        [array]::Sort($sorted, [System.StringComparer]::Ordinal)
        return $sorted
    }

    Mock Write-Host {}
    Mock Set-CIOutput {}
    Mock Invoke-ExtensionArchiveVerification {}
}

Describe 'Copy-PreparedArtifacts staging' -Tag 'Unit' {
    BeforeAll {
        $script:StagingFixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive 'staging-repo')
        $script:Copied = @(Copy-PreparedArtifacts -RepoRoot $script:StagingFixture.RepoRoot -ExtensionDirectory $script:StagingFixture.ExtensionDirectory)
        $script:ExpectedStaged = @(
            'plugins/base/agents/alpha.agent.md'
            'plugins/base/instructions/style.instructions.md'
            'plugins/base/prompts/build.prompt.md'
            'plugins/base/skills/toolkit/SKILL.md'
            'plugins/base/skills/toolkit/scripts/run.py'
            'docs/templates/example-template.md'
            'scripts/lib/Modules/CIHelpers.psm1'
        )
    }

    It 'Stages exactly the distributable git-tracked intersection' {
        Get-OrdinalSorted -Value $script:Copied | Should -Be (Get-OrdinalSorted -Value $script:ExpectedStaged)
    }

    It 'Writes every staged file into the extension directory' {
        foreach ($relative in $script:ExpectedStaged) {
            $staged = Join-Path $script:StagingFixture.ExtensionDirectory $relative
            Test-Path -LiteralPath $staged -PathType Leaf | Should -BeTrue -Because "$relative must be staged"
            Get-Content -LiteralPath $staged -Raw | Should -BeExactly (Get-Content -LiteralPath (Join-Path $script:StagingFixture.RepoRoot $relative) -Raw)
        }
    }

    It 'Stages the hardcoded shared resources' {
        $script:Copied | Should -Contain 'scripts/lib/Modules/CIHelpers.psm1'
        $script:Copied | Should -Contain 'docs/templates/example-template.md'
    }

    It 'Excludes every planted non-distributable sentinel' {
        foreach ($sentinel in $script:StagingFixture.ExcludedSentinels) {
            $script:Copied | Should -Not -Contain $sentinel
            Test-Path -LiteralPath (Join-Path $script:StagingFixture.ExtensionDirectory $sentinel) | Should -BeFalse -Because "$sentinel must never ship"
        }
    }

    It 'Plants a non-empty sentinel set so the exclusion is observable' {
        @($script:StagingFixture.ExcludedSentinels).Count | Should -BeGreaterThan 0
        foreach ($sentinel in $script:StagingFixture.ExcludedSentinels) {
            Test-Path -LiteralPath (Join-Path $script:StagingFixture.RepoRoot $sentinel) -PathType Leaf | Should -BeTrue
        }
    }

    It 'Excludes untracked files under a staged contribution root' {
        $script:Copied | Should -Not -Contain $script:StagingFixture.UntrackedSource
        Test-Path -LiteralPath (Join-Path $script:StagingFixture.RepoRoot $script:StagingFixture.UntrackedSource) -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:StagingFixture.ExtensionDirectory $script:StagingFixture.UntrackedSource) | Should -BeFalse
    }

    It 'Stages no hook sources' {
        @($script:Copied | Where-Object { $_ -like 'plugins/*/hooks/*' }) | Should -HaveCount 0
    }
}

Describe 'Get-TrackedFilesForSource failures' -Tag 'Unit' {
    BeforeEach {
        $script:FailureFixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive "tracked-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Throws when a prepared source has no distributable tracked files' {
        { Get-TrackedFilesForSource -RepoRoot $script:FailureFixture.RepoRoot -SourcePath 'plugins/base/agents/absent.agent.md' } |
            Should -Throw "Prepared source 'plugins/base/agents/absent.agent.md' has no distributable tracked files."
    }

    It 'Throws when a source only contains excluded paths' {
        { Get-TrackedFilesForSource -RepoRoot $script:FailureFixture.RepoRoot -SourcePath 'plugins/base/skills/toolkit/tests' } |
            Should -Throw "Prepared source 'plugins/base/skills/toolkit/tests' has no distributable tracked files."
    }

    It 'Normalizes leading and trailing path decorations' {
        @(Get-TrackedFilesForSource -RepoRoot $script:FailureFixture.RepoRoot -SourcePath './docs/templates/') |
            Should -Be @('docs/templates/example-template.md')
    }

    It 'Rejects an escaping prepared contribution before staging' {
        $manifestPath = Join-Path $script:FailureFixture.ExtensionDirectory 'package.json'
        $original = Get-Content -LiteralPath $manifestPath -Raw
        $manifest = $original | ConvertFrom-Json
        $manifest.contributes.chatAgents[0].path = './.github/../package.json'
        $manifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $manifestPath -Encoding utf8NoBOM
        $malformed = Get-Content -LiteralPath $manifestPath -Raw

        { Copy-PreparedArtifacts -RepoRoot $script:FailureFixture.RepoRoot -ExtensionDirectory $script:FailureFixture.ExtensionDirectory } |
            Should -Throw "Prepared chatAgents contribution '.github/../package.json' is not a contained artifact path."

        Get-Content -LiteralPath $manifestPath -Raw | Should -BeExactly $malformed
    }

    It 'Rejects a pathspec glob before staging' {
        $manifestPath = Join-Path $script:FailureFixture.ExtensionDirectory 'package.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $manifest.contributes.chatAgents[0].path = './plugins/base/agents/*.agent.md'
        $manifest | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $manifestPath -Encoding utf8NoBOM

        { Copy-PreparedArtifacts -RepoRoot $script:FailureFixture.RepoRoot -ExtensionDirectory $script:FailureFixture.ExtensionDirectory } |
            Should -Throw "Prepared chatAgents contribution 'plugins/base/agents/*.agent.md' is not a contained artifact path."
    }

    It 'Throws when a tracked file is missing from disk' {
        Remove-Item -LiteralPath (Join-Path $script:FailureFixture.RepoRoot 'docs/templates/example-template.md') -Force
        { Copy-PreparedArtifacts -RepoRoot $script:FailureFixture.RepoRoot -ExtensionDirectory $script:FailureFixture.ExtensionDirectory } |
            Should -Throw 'Tracked prepared file is missing: docs/templates/example-template.md'
    }
}

Describe 'Windows repository-local vsce selection' -Tag 'Unit' -Skip:(-not $IsWindows) {
    It 'Uses the npm command shim instead of the non-executable POSIX launcher' {
        $fixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive 'windows-vsce')
        $bin = Join-Path $fixture.RepoRoot 'node_modules/.bin'
        New-Item -ItemType Directory -Path $bin -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $bin 'vsce') -Value '#!/bin/sh'
        Set-Content -LiteralPath (Join-Path $bin 'vsce.cmd') -Value "@echo off`r`necho 3.9.2`r`nexit /b 0"

        $result = Get-PinnedVsceCommand -RepoRoot $fixture.RepoRoot

        $result.IsAvailable | Should -BeTrue
        $result.Command | Should -BeExactly (Join-Path $bin 'vsce.cmd')
        $result.ActualVersion | Should -BeExactly '3.9.2'
    }
}

# Skipped on Windows: these cases execute a POSIX shell fake vsce, which Windows cannot run.
Describe 'Get-PinnedVsceCommand' -Tag 'Unit' -Skip:$IsWindows {
    BeforeEach {
        $script:VsceFixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive "vsce-$([guid]::NewGuid().ToString('N'))")
        $script:SavedPath = $env:PATH
        $script:EmptyPathDirectory = (New-Item -Path (Join-Path $TestDrive "empty-path-$([guid]::NewGuid().ToString('N'))") -ItemType Directory -Force).FullName
    }

    AfterEach {
        $env:PATH = $script:SavedPath
    }

    It 'Prefers the repository-local vsce binary' {
        $local = New-FakeVsceExecutable -Path (Join-Path $script:VsceFixture.RepoRoot 'node_modules/.bin/vsce') -Version '3.9.2'
        $env:PATH = $script:EmptyPathDirectory
        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot
        $result.IsAvailable | Should -BeTrue
        $result.Command | Should -BeExactly (Join-Path $script:VsceFixture.RepoRoot 'node_modules/.bin/vsce')
        $result.ExpectedVersion | Should -BeExactly '3.9.2'
        $result.ActualVersion | Should -BeExactly '3.9.2'
        Test-Path -LiteralPath $local -PathType Leaf | Should -BeTrue
    }

    It 'Falls back to a vsce binary on PATH' {
        $pathDirectory = (New-Item -Path (Join-Path $TestDrive "path-vsce-$([guid]::NewGuid().ToString('N'))") -ItemType Directory -Force).FullName
        New-FakeVsceExecutable -Path (Join-Path $pathDirectory 'vsce') -Version '3.9.2' | Out-Null
        $env:PATH = "$pathDirectory$([System.IO.Path]::PathSeparator)$script:EmptyPathDirectory"
        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot
        $result.IsAvailable | Should -BeTrue
        $result.Command | Should -BeExactly (Join-Path $pathDirectory 'vsce')
    }

    It 'Uses an explicitly verified publisher vsce without requiring a root install' {
        $publisher = New-FakeVsceExecutable -Path (
            Join-Path $script:VsceFixture.RepoRoot 'publisher/node_modules/.bin/vsce'
        ) -Version '3.9.2'
        $env:PATH = $script:EmptyPathDirectory

        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot `
            -VscePath $publisher

        $result.IsAvailable | Should -BeTrue
        $result.Command | Should -BeExactly $publisher
    }

    It 'Resolves an explicit relative path against the repository after Push-Location' {
        $publisher = New-FakeVsceExecutable `
            -Path (Join-Path $script:VsceFixture.RepoRoot 'publisher/node_modules/.bin/vsce') `
            -Version '3.9.2'
        $elsewhere = (New-Item -Path (
                Join-Path $TestDrive "elsewhere-$([guid]::NewGuid().ToString('N'))"
            ) -ItemType Directory -Force).FullName

        Push-Location -LiteralPath $elsewhere
        try {
            $result = Get-PinnedVsceCommand `
                -RepoRoot $script:VsceFixture.RepoRoot `
                -VscePath 'publisher/node_modules/.bin/vsce'
        }
        finally {
            Pop-Location
        }

        $result.IsAvailable | Should -BeTrue
        $result.Command | Should -BeExactly $publisher
    }

    It 'Ignores a stale native exit code when vsce version succeeds' {
        New-FakeVsceExecutable `
            -Path (Join-Path $script:VsceFixture.RepoRoot 'node_modules/.bin/vsce') `
            -Version '3.9.2' | Out-Null
        & /bin/sh -c 'exit 1'
        $LASTEXITCODE | Should -Be 1

        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot

        $result.IsAvailable | Should -BeTrue
        $result.ActualVersion | Should -BeExactly '3.9.2'
    }

    It 'Does not fall back when an explicitly requested publisher vsce is missing' {
        New-FakeVsceExecutable -Path (
            Join-Path $script:VsceFixture.RepoRoot 'node_modules/.bin/vsce'
        ) -Version '3.9.2' | Out-Null
        $missing = Join-Path $script:VsceFixture.RepoRoot `
            'publisher/node_modules/.bin/vsce'

        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot `
            -VscePath $missing

        $result.IsAvailable | Should -BeFalse
        $result.Command | Should -BeExactly ''
    }

    It 'Rejects a vsce binary whose version differs from the repository pin' {
        New-FakeVsceExecutable -Path (Join-Path $script:VsceFixture.RepoRoot 'node_modules/.bin/vsce') -Version '1.0.0' | Out-Null
        $env:PATH = $script:EmptyPathDirectory
        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot
        $result.IsAvailable | Should -BeFalse
        $result.ExpectedVersion | Should -BeExactly '3.9.2'
        $result.ActualVersion | Should -BeExactly '1.0.0'
    }

    It 'Reports no command when vsce is absent everywhere' {
        $env:PATH = $script:EmptyPathDirectory
        $result = Get-PinnedVsceCommand -RepoRoot $script:VsceFixture.RepoRoot
        $result.IsAvailable | Should -BeFalse
        $result.Command | Should -BeExactly ''
        $result.ActualVersion | Should -BeExactly ''
        $result.ExpectedVersion | Should -BeExactly '3.9.2'
    }

    It 'Reads the pin from the repository root manifest' {
        $customFixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive "vsce-pin-$([guid]::NewGuid().ToString('N'))") -VsceVersion '9.9.9'
        $env:PATH = $script:EmptyPathDirectory
        (Get-PinnedVsceCommand -RepoRoot $customFixture.RepoRoot).ExpectedVersion | Should -BeExactly '9.9.9'
    }

    It 'Never falls back to an npx invocation' {
        $source = Get-Content -LiteralPath $script:PackageScriptPath -Raw
        $source | Should -Not -Match 'npx'
    }
}

# Skipped on Windows: these cases execute a POSIX shell fake vsce, which Windows cannot run.
Describe 'Invoke-PackageExtension' -Tag 'Unit' -Skip:$IsWindows {
    BeforeEach {
        $script:RunFixture = New-PackagingFixtureRepo -Path (Join-Path $TestDrive "run-$([guid]::NewGuid().ToString('N'))")
        $script:ManifestPath = Join-Path $script:RunFixture.ExtensionDirectory 'package.json'
    }

    Context 'when running with DryRun' {
        BeforeEach {
            $script:DryRunResult = Invoke-PackageExtension -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot -DryRun
        }

        It 'Reports success with the resolved version and no output path' {
            $script:DryRunResult.Success | Should -BeTrue
            $script:DryRunResult.Version | Should -BeExactly '1.2.3'
            $script:DryRunResult.OutputPath | Should -BeExactly ''
        }

        It 'Creates no VSIX' {
            @(Get-ChildItem -LiteralPath $script:RunFixture.ExtensionDirectory -Filter '*.vsix' -File) | Should -HaveCount 0
        }

        It 'Removes every staged resource directory' {
            foreach ($directory in @('plugins', '.github', 'docs', 'scripts')) {
                Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory $directory) | Should -BeFalse -Because "$directory must be cleaned up"
            }
        }

        It 'Leaves the canonical README untouched and creates no backup' {
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md') -Raw | Should -BeExactly "# Canonical README`n"
            Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md.bak') | Should -BeFalse
        }
    }

    Context 'when the pinned vsce is unavailable' {
        BeforeEach {
            New-FakeVsceExecutable -Path (Join-Path $script:RunFixture.RepoRoot 'node_modules/.bin/vsce') -Version '1.0.0' | Out-Null
            $script:MismatchResult = Invoke-PackageExtension -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot
        }

        It 'Fails with the pinned version message' {
            $script:MismatchResult.Success | Should -BeFalse
            $script:MismatchResult.ErrorMessage | Should -BeExactly "Pinned vsce 3.9.2 is unavailable (found '1.0.0')."
        }

        It 'Still cleans up staged directories and leaves the canonical README' {
            foreach ($directory in @('plugins', '.github', 'docs', 'scripts')) {
                Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory $directory) | Should -BeFalse
            }
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md') -Raw | Should -BeExactly "# Canonical README`n"
        }
    }

    Context 'when vsce exits non-zero' {
        BeforeEach {
            New-TransactionFakeVsceExecutable -Path (
                Join-Path $script:RunFixture.RepoRoot 'node_modules/.bin/vsce'
            ) -Version '3.9.2' -ExitCode 3 | Out-Null
            $script:FailureResult = Invoke-PackageExtension -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot
        }

        It 'Fails with the vsce exit code message' {
            $script:FailureResult.Success | Should -BeFalse
            $script:FailureResult.ErrorMessage | Should -BeExactly 'vsce failed with exit code 3'
        }

        It 'Staged the contribution sources before invoking vsce' {
            $observed = Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'vsce-observed-package.json') -Raw | ConvertFrom-Json
            $observed.name | Should -BeExactly 'hve-sample'
        }

        It 'Removes staged directories and leaves the canonical README after failure' {
            foreach ($directory in @('plugins', '.github', 'docs', 'scripts')) {
                Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory $directory) | Should -BeFalse
            }
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md') -Raw | Should -BeExactly "# Canonical README`n"
            Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md.bak') | Should -BeFalse
            @(Get-ChildItem -LiteralPath $script:RunFixture.ExtensionDirectory `
                    -Filter '*.tmp-*.vsix' -File -Force) | Should -HaveCount 0
        }
    }

    Context 'when a tracked prepared file is missing from disk' {
        BeforeEach {
            Remove-Item -LiteralPath (Join-Path $script:RunFixture.RepoRoot 'docs/templates/example-template.md') -Force
            $script:ThrowResult = Invoke-PackageExtension -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot
        }

        It 'Converts the thrown staging error into a failed result' {
            $script:ThrowResult.Success | Should -BeFalse
            $script:ThrowResult.ErrorMessage | Should -BeExactly 'Tracked prepared file is missing: docs/templates/example-template.md'
        }

        It 'Removes staged directories after the throw' {
            foreach ($directory in @('plugins', '.github', 'docs', 'scripts')) {
                Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory $directory) | Should -BeFalse
            }
        }
    }

    Context 'when packaging succeeds' {
        BeforeEach {
            New-TransactionFakeVsceExecutable -Path (
                Join-Path $script:RunFixture.RepoRoot 'node_modules/.bin/vsce'
            ) -Version '3.9.2' | Out-Null
            $script:SuccessResult = Invoke-PackageExtension -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot -Version '2.0.0' -DevPatchNumber '7' -PreRelease
        }

        It 'Reports the development version and the produced VSIX' {
            $script:SuccessResult.Success | Should -BeTrue
            $script:SuccessResult.Version | Should -BeExactly '2.0.0-dev.7'
            (Split-Path -Leaf $script:SuccessResult.OutputPath) | Should -BeExactly 'hve-sample-2.0.0-dev.7.vsix'
        }

        It 'Passes deterministic pre-release arguments to vsce' {
            $arguments = @(Get-Content -LiteralPath (
                    Join-Path $script:RunFixture.ExtensionDirectory 'vsce-args.txt'
                ))
            $arguments | Should -Be @(
                'package'
                '--no-dependencies'
                '--ignoreFile'
                'templates/vsix.vscodeignore'
                '--out'
                $arguments[5]
                '--pre-release'
            )
            $arguments[5] | Should -Match '\.hve-sample-2\.0\.0-dev\.7\.tmp-[0-9a-f]{32}\.vsix$'
        }

        It 'Applies the development version to the manifest vsce reads' {
            $observed = Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'vsce-observed-package.json') -Raw | ConvertFrom-Json
            $observed.version | Should -BeExactly '2.0.0-dev.7'
        }

        It 'Packages the canonical README without swapping a package README' {
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'vsce-observed-readme.md') -Raw |
                Should -BeExactly "# Canonical README`n"
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md') -Raw |
                Should -BeExactly "# Canonical README`n"
            Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.md.bak') | Should -BeFalse
        }

        It 'Ignores a suffixed package README left in the extension directory' {
            Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'README.sample.md') -PathType Leaf | Should -BeTrue
            Get-Content -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory 'vsce-observed-readme.md') -Raw |
                Should -Not -Match 'Sample package README'
        }

        It 'Restores the original manifest version after packaging' {
            $manifest = Get-Content -LiteralPath $script:ManifestPath -Raw | ConvertFrom-Json
            $manifest.version | Should -BeExactly '1.2.3'
        }

        It 'Publishes CI outputs without publishing the extension' {
            Should -Invoke Set-CIOutput -Times 3 -Exactly
            Should -Invoke Set-CIOutput -Times 1 -Exactly -ParameterFilter { $Name -eq 'vsix-file' -and $Value -eq 'hve-sample-2.0.0-dev.7.vsix' }
            Should -Invoke Set-CIOutput -Times 1 -Exactly -ParameterFilter { $Name -eq 'version' -and $Value -eq '2.0.0-dev.7' }
            Should -Invoke Set-CIOutput -Times 1 -Exactly -ParameterFilter { $Name -eq 'pre-release' -and $Value -eq 'True' }
        }

        It 'Verifies the produced archive exactly once before publishing CI outputs' {
            Should -Invoke Invoke-ExtensionArchiveVerification -Times 1 -Exactly -ParameterFilter {
                $VsixPath -match '\.hve-sample-2\.0\.0-dev\.7\.tmp-[0-9a-f]{32}\.vsix$' -and
                $VsixPath -ne $script:SuccessResult.OutputPath -and
                $RepoRoot -eq $script:RunFixture.RepoRoot
            }
        }

        It 'Removes staged directories while keeping the VSIX' {
            foreach ($directory in @('plugins', '.github', 'docs', 'scripts')) {
                Test-Path -LiteralPath (Join-Path $script:RunFixture.ExtensionDirectory $directory) | Should -BeFalse
            }
            Test-Path -LiteralPath $script:SuccessResult.OutputPath -PathType Leaf | Should -BeTrue
            @(Get-ChildItem -LiteralPath $script:RunFixture.ExtensionDirectory `
                    -Filter '*.tmp-*.vsix' -File -Force) | Should -HaveCount 0
        }
    }

    Context 'when archive verification fails' {
        BeforeEach {
            New-TransactionFakeVsceExecutable -Path (
                Join-Path $script:RunFixture.RepoRoot 'node_modules/.bin/vsce'
            ) -Version '3.9.2' -Content 'invalid transaction vsix' | Out-Null
            $script:FutureVsixPath = Join-Path $script:RunFixture.ExtensionDirectory 'future-prior.vsix'
            [IO.File]::WriteAllText(
                $script:FutureVsixPath,
                'future prior',
                [Text.UTF8Encoding]::new($false)
            )
            (Get-Item -LiteralPath $script:FutureVsixPath).LastWriteTimeUtc = [datetime]::UtcNow.AddYears(10)
            Mock Invoke-ExtensionArchiveVerification { throw 'Archive verification rejected fixture' }
            $script:VerificationFailure = Invoke-PackageExtension `
                -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot
        }

        It 'Returns the verification error' {
            $script:VerificationFailure.Success | Should -BeFalse
            $script:VerificationFailure.ErrorMessage | Should -BeExactly 'Archive verification rejected fixture'
        }

        It 'Does not emit CI outputs' {
            Should -Invoke Set-CIOutput -Times 0 -Exactly
        }

        It 'Preserves the future-dated prior archive and removes only the transaction file' {
            Test-Path -LiteralPath $script:FutureVsixPath -PathType Leaf | Should -BeTrue
            Get-Content -LiteralPath $script:FutureVsixPath -Raw |
                Should -BeExactly 'future prior'
            @(Get-ChildItem -LiteralPath $script:RunFixture.ExtensionDirectory `
                    -Filter '*.tmp-*.vsix' -File -Force) | Should -HaveCount 0
            Test-Path -LiteralPath (
                Join-Path $script:RunFixture.ExtensionDirectory 'hve-sample-1.2.3.vsix'
            ) | Should -BeFalse
        }
    }

    Context 'when a future-dated prior archive exists beside a successful build' {
        BeforeEach {
            $script:FutureVsixPath = Join-Path $script:RunFixture.ExtensionDirectory 'future-prior.vsix'
            [IO.File]::WriteAllText(
                $script:FutureVsixPath,
                'invalid future prior',
                [Text.UTF8Encoding]::new($false)
            )
            (Get-Item -LiteralPath $script:FutureVsixPath).LastWriteTimeUtc = [datetime]::UtcNow.AddYears(10)
            New-TransactionFakeVsceExecutable -Path (
                Join-Path $script:RunFixture.RepoRoot 'node_modules/.bin/vsce'
            ) -Version '3.9.2' -Content 'new valid archive' | Out-Null
            Mock Invoke-ExtensionArchiveVerification {
                Get-Content -LiteralPath $VsixPath -Raw | Should -BeExactly 'new valid archive'
            }
            $script:FutureSuccess = Invoke-PackageExtension `
                -ExtensionDirectory $script:RunFixture.ExtensionDirectory `
                -RepoRoot $script:RunFixture.RepoRoot
        }

        It 'Verifies the transaction archive and atomically moves it into the final name' {
            $script:FutureSuccess.Success | Should -BeTrue
            $script:FutureSuccess.OutputPath | Should -BeExactly (
                Join-Path $script:RunFixture.ExtensionDirectory 'hve-sample-1.2.3.vsix'
            )
            Get-Content -LiteralPath $script:FutureSuccess.OutputPath -Raw |
                Should -BeExactly 'new valid archive'
            Should -Invoke Invoke-ExtensionArchiveVerification -Times 1 -Exactly -ParameterFilter {
                $VsixPath -ne $script:FutureVsixPath -and
                $VsixPath -match '\.hve-sample-1\.2\.3\.tmp-[0-9a-f]{32}\.vsix$'
            }
        }

        It 'Leaves the future-dated prior archive untouched' {
            Test-Path -LiteralPath $script:FutureVsixPath -PathType Leaf | Should -BeTrue
            Get-Content -LiteralPath $script:FutureVsixPath -Raw |
                Should -BeExactly 'invalid future prior'
            @(Get-ChildItem -LiteralPath $script:RunFixture.ExtensionDirectory `
                    -Filter '*.tmp-*.vsix' -File -Force) | Should -HaveCount 0
        }
    }
}

AfterAll {
    Remove-Module ExtensionTestFixtures -Force -ErrorAction SilentlyContinue
}
