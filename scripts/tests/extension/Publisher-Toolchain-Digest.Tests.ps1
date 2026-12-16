#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force

    $script:DigestShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('find', 'sha256sum', 'sort', 'readlink')
    $script:RawApiShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
    $script:BashCommand = $script:DigestShellEnv.BashPath
    $script:GnuShimDir = if ($script:DigestShellEnv.BashPath) {
        New-GnuToolShimDirectory -ShellEnvironment $script:DigestShellEnv
    }
    else {
        $null
    }
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:DigestScript = Join-Path $script:RepositoryRoot 'scripts/extension/publisher-toolchain-digest.sh'
    $script:CommittedDigestPath = Join-Path $script:RepositoryRoot 'scripts/extension/marketplace-publisher/toolchain.sha256'
    $script:PublishWorkflowPath = Join-Path $script:RepositoryRoot '.github/workflows/extension-marketplace-publish.yml'
    $script:DigestWorkflowPath = Join-Path $script:RepositoryRoot '.github/workflows/publisher-toolchain-digest.yml'

    function Invoke-DigestScript {
        <#
        .SYNOPSIS
        Runs the committed digest script against a toolchain root.
        .PARAMETER Root
        Toolchain root holding package.json and node_modules.
        .PARAMETER ExpectedFile
        Optional committed digest file to compare with.
        .OUTPUTS
        [pscustomobject] Exit code and combined output.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Root,

            [Parameter(Mandatory = $false)]
            [string]$ExpectedFile
        )

        $arguments = @((Format-UnixPathForBash -Path $script:DigestScript), (Format-UnixPathForBash -Path $Root))
        if ($ExpectedFile) {
            $arguments += @('--expected', (Format-UnixPathForBash -Path $ExpectedFile))
        }
        $previousPath = $env:PATH
        if ($script:GnuShimDir) {
            $env:PATH = "$script:GnuShimDir$([IO.Path]::PathSeparator)$previousPath"
        }
        try {
            $output = & $script:BashCommand @arguments 2>&1
            return [pscustomobject]@{
                ExitCode = $LASTEXITCODE
                Output   = [string]::Join("`n", [string[]]@($output))
            }
        }
        finally {
            $env:PATH = $previousPath
        }
    }

    function New-ToolchainFixture {
        <#
        .SYNOPSIS
        Writes a small toolchain tree with a package, a nested package, and npm's hidden lockfile.
        .PARAMETER Root
        Directory to populate.
        .PARAMETER ReverseOrder
        Creates the same files in reverse order.
        .OUTPUTS
        None.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Root,

            [Parameter(Mandatory = $false)]
            [switch]$ReverseOrder
        )

        $files = [ordered]@{
            'package.json'                    = '{"name":"fixture"}'
            'node_modules/alpha/package.json' = '{"name":"alpha","main":"index.js"}'
            'node_modules/alpha/index.js'     = 'module.exports = 1;'
            'node_modules/beta/index.js'      = 'module.exports = 2;'
            'node_modules/.package-lock.json' = '{"lockfileVersion":3}'
        }
        $names = @($files.Keys)
        if ($ReverseOrder) {
            [array]::Reverse($names)
        }
        foreach ($name in $names) {
            $path = Join-Path $Root $name
            New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
            [IO.File]::WriteAllText($path, $files[$name], [Text.UTF8Encoding]::new($false))
        }
    }

    function Invoke-StepBody {
        <#
        .SYNOPSIS
        Runs a workflow step body under bash with the given environment.
        .PARAMETER Body
        Step run text.
        .PARAMETER WorkingDirectory
        Directory the step runs in.
        .PARAMETER Environment
        Environment variables the step reads.
        .OUTPUTS
        [pscustomobject] Exit code and combined output.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Body,

            [Parameter(Mandatory = $true)]
            [string]$WorkingDirectory,

            [Parameter(Mandatory = $true)]
            [hashtable]$Environment
        )

        $stepPath = Join-Path $WorkingDirectory 'step.sh'
        [IO.File]::WriteAllText($stepPath, ($Body -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        $effectiveEnvironment = @{} + $Environment
        if ($script:GnuShimDir -and -not $effectiveEnvironment.ContainsKey('PATH')) {
            $effectiveEnvironment['PATH'] = "$script:GnuShimDir$([IO.Path]::PathSeparator)$env:PATH"
        }
        $previousEnvironment = [ordered]@{}
        try {
            foreach ($name in $effectiveEnvironment.Keys) {
                $existing = [Environment]::GetEnvironmentVariable($name)
                $previousEnvironment[$name] = [pscustomobject]@{
                    Exists = $null -ne $existing
                    Value  = $existing
                }
                Set-Item -Path "Env:$name" -Value ([string]$effectiveEnvironment[$name])
            }
            Push-Location -LiteralPath $WorkingDirectory
            try {
                $output = & $script:BashCommand ./step.sh 2>&1
                return [pscustomobject]@{
                    ExitCode = $LASTEXITCODE
                    Output   = [string]::Join("`n", [string[]]@($output))
                }
            } finally {
                Pop-Location
            }
        } finally {
            foreach ($name in $previousEnvironment.Keys) {
                if ($previousEnvironment[$name].Exists) {
                    Set-Item -Path "Env:$name" -Value $previousEnvironment[$name].Value
                }
                else {
                    Remove-Item -Path "Env:$name" -ErrorAction SilentlyContinue
                }
            }
        }
    }
}

AfterAll {
    if ($script:GnuShimDir -and (Test-Path -LiteralPath $script:GnuShimDir)) {
        Remove-Item -LiteralPath $script:GnuShimDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'Protected publisher manifest fetch' -Tag 'Unit', 'ProtectedPublisherManifests' {
    BeforeAll {
        $publisher = Get-Content -Raw -LiteralPath $script:PublishWorkflowPath | ConvertFrom-Yaml
        $script:ManifestBody = [string]@($publisher['jobs']['prepare-publisher']['steps'] |
                Where-Object { $_['name'] -eq 'Fetch protected publisher manifests' })[0]['run']
    }

    BeforeEach {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:RawApiShellEnv) { return }
        $script:FetchRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $bin = Join-Path $script:FetchRoot 'bin'
        New-Item -ItemType Directory -Path $bin -Force | Out-Null
        $fakeGh = Join-Path $bin 'gh'
        [IO.File]::WriteAllText($fakeGh, @'
#!/bin/sh
printf '%s\n' "$2" >> "$REQUEST_LOG"
case "$2" in
  *"$FAIL_FILE?ref="*) exit 7 ;;
esac
printf '%s' '{"fixture":true}'
'@, [Text.UTF8Encoding]::new($false))
        & $script:BashCommand -c 'chmod +x "$1"' -- (Format-UnixPathForBash -Path $fakeGh)
        $script:FetchEnvironment = @{
            PUBLISHER_DIGEST = '2' * 40
            REPOSITORY = 'microsoft/hve-core'
            REQUEST_LOG = Join-Path $script:FetchRoot 'requests'
            FAIL_FILE = 'never-match'
            PATH = "$bin$([IO.Path]::PathSeparator)$env:PATH"
        }
    }

    It 'Fetches only the three required files at the validated immutable SHA' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:RawApiShellEnv) { return }
        $result = Invoke-StepBody -Body $script:ManifestBody -WorkingDirectory $script:FetchRoot -Environment $script:FetchEnvironment
        $result.ExitCode | Should -Be 0 -Because $result.Output
        $files = @('.node-version', 'scripts/extension/marketplace-publisher/package.json', 'scripts/extension/marketplace-publisher/package-lock.json')
        $requests = @(Get-Content -LiteralPath $script:FetchEnvironment.REQUEST_LOG)
        $requests | Should -Be @($files | ForEach-Object { "repos/microsoft/hve-core/contents/$_`?ref=$('2' * 40)" })
        foreach ($file in $files) {
            Get-Content -Raw -LiteralPath (Join-Path $script:FetchRoot $file) | Should -BeExactly '{"fixture":true}'
        }
    }

    It 'Rejects a malformed or newline-bearing digest before any request' -ForEach @(
        @{ Digest = 'main' }
        @{ Digest = "$('2' * 40)`nINJECTED=yes" }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:RawApiShellEnv) { return }
        $script:FetchEnvironment.PUBLISHER_DIGEST = $Digest
        $result = Invoke-StepBody -Body $script:ManifestBody -WorkingDirectory $script:FetchRoot -Environment $script:FetchEnvironment
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'Publisher digest must be a full commit SHA'
        Test-Path -LiteralPath $script:FetchEnvironment.REQUEST_LOG | Should -BeFalse
    }

    It 'Stops after a contents API failure instead of installing partial input' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:RawApiShellEnv) { return }
        $script:FetchEnvironment.FAIL_FILE = 'package.json'
        $result = Invoke-StepBody -Body $script:ManifestBody -WorkingDirectory $script:FetchRoot -Environment $script:FetchEnvironment
        $result.ExitCode | Should -Be 7
        @(Get-Content -LiteralPath $script:FetchEnvironment.REQUEST_LOG) | Should -HaveCount 2
        Test-Path -LiteralPath (Join-Path $script:FetchRoot 'scripts/extension/marketplace-publisher/package-lock.json') | Should -BeFalse
    }
}

Describe 'Publisher toolchain digest script' -Tag 'Unit' {
    BeforeEach {
        $script:Tree = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-ToolchainFixture -Root $script:Tree
    }

    It 'Prints one SHA-256 digest that is the same on every run' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $first = Invoke-DigestScript -Root $script:Tree
        $second = Invoke-DigestScript -Root $script:Tree
        $first.ExitCode | Should -Be 0
        $first.Output | Should -Match '^[0-9a-f]{64}$'
        $second.Output | Should -BeExactly $first.Output
    }

    It 'Gives the same digest for trees built in reverse creation order' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $reversed = Join-Path $TestDrive 'reversed'
        New-ToolchainFixture -Root $reversed -ReverseOrder
        (Invoke-DigestScript -Root $reversed).Output |
            Should -BeExactly (Invoke-DigestScript -Root $script:Tree).Output
    }

    It 'Changes when file content changes' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $before = (Invoke-DigestScript -Root $script:Tree).Output
        Add-Content -LiteralPath (Join-Path $script:Tree 'node_modules/alpha/index.js') -Value '// changed'
        (Invoke-DigestScript -Root $script:Tree).Output | Should -Not -BeExactly $before
    }

    It 'Changes when a file is renamed' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $before = (Invoke-DigestScript -Root $script:Tree).Output
        Rename-Item -LiteralPath (Join-Path $script:Tree 'node_modules/beta/index.js') -NewName 'main.js'
        (Invoke-DigestScript -Root $script:Tree).Output | Should -Not -BeExactly $before
    }

    It 'Ignores npm''s hidden lockfile' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $before = (Invoke-DigestScript -Root $script:Tree).Output
        Set-Content -LiteralPath (Join-Path $script:Tree 'node_modules/.package-lock.json') -Value '{"lockfileVersion":3,"packages":{}}' -NoNewline
        (Invoke-DigestScript -Root $script:Tree).Output | Should -BeExactly $before
    }

    It 'Covers symbolic link targets' {
        if ($IsWindows) {
            Set-ItResult -Skipped -Because 'Symbolic link target fixture requires a Unix host'
            return
        }
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $bin = Join-Path $script:Tree 'node_modules/.bin'
        New-Item -ItemType Directory -Path $bin -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $bin 'tool') -Target '../alpha/index.js' | Out-Null
        $before = (Invoke-DigestScript -Root $script:Tree).Output
        Remove-Item -LiteralPath (Join-Path $bin 'tool')
        New-Item -ItemType SymbolicLink -Path (Join-Path $bin 'tool') -Target '../beta/index.js' | Out-Null
        (Invoke-DigestScript -Root $script:Tree).Output | Should -Not -BeExactly $before
    }

    It 'Fails closed when node_modules is absent' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        Remove-Item -LiteralPath (Join-Path $script:Tree 'node_modules') -Recurse -Force
        $result = Invoke-DigestScript -Root $script:Tree
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'node_modules is missing'
    }
}

Describe 'Publisher toolchain digest comparison' -Tag 'Unit' {
    BeforeEach {
        $script:Tree = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-ToolchainFixture -Root $script:Tree
        if ($script:DigestShellEnv.CanRun) {
            $script:Digest = (Invoke-DigestScript -Root $script:Tree).Output
        }
        $script:Committed = Join-Path $TestDrive ([guid]::NewGuid().ToString('n') + '.sha256')
    }

    It 'Passes when the committed digest matches the tree <Name>' -ForEach @(
        @{ Name = 'without a trailing LF'; Suffix = '' }
        @{ Name = 'with one trailing LF'; Suffix = "`n" }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        [IO.File]::WriteAllText(
            $script:Committed,
            "$($script:Digest)$Suffix",
            [Text.UTF8Encoding]::new($false)
        )
        (Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed).ExitCode | Should -Be 0
    }

    It 'Fails and reports both digests when the committed digest differs' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        [IO.File]::WriteAllText(
            $script:Committed,
            ('0' * 64),
            [Text.UTF8Encoding]::new($false)
        )
        $result = Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'does not match'
        $result.Output | Should -Match $script:Digest
    }

    It 'Rejects a committed value that is not a SHA-256 digest' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        [IO.File]::WriteAllText(
            $script:Committed,
            'not-a-digest',
            [Text.UTF8Encoding]::new($false)
        )
        $result = Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed
        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'does not hold a SHA-256 digest'
    }

    It 'Rejects whitespace outside one optional trailing newline' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        [IO.File]::WriteAllText($script:Committed, "$($script:Digest)`n`n", [Text.UTF8Encoding]::new($false))

        $result = Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed

        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'does not hold a SHA-256 digest'
    }

    It 'Rejects a trailing NUL byte' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $digestBytes = [Text.Encoding]::ASCII.GetBytes($script:Digest)
        $nulBytes = [byte[]]::new($digestBytes.Length + 1)
        [Array]::Copy($digestBytes, $nulBytes, $digestBytes.Length)
        [IO.File]::WriteAllBytes($script:Committed, $nulBytes)

        $result = Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed

        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'does not hold a SHA-256 digest'
    }

    It 'Rejects an uppercase digest' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        [IO.File]::WriteAllText($script:Committed, $script:Digest.ToUpperInvariant(), [Text.UTF8Encoding]::new($false))

        $result = Invoke-DigestScript -Root $script:Tree -ExpectedFile $script:Committed

        $result.ExitCode | Should -Be 1
        $result.Output | Should -Match 'does not hold a SHA-256 digest'
    }
}

Describe 'Publisher toolchain digest gate' -Tag 'Unit' {
    It 'Commits one SHA-256 digest beside the publisher lockfile' {
        Test-Path -LiteralPath $script:CommittedDigestPath | Should -BeTrue
        Get-Content -Raw -LiteralPath $script:CommittedDigestPath |
            Should -CMatch '\A[0-9a-f]{64}\n?\z'
    }

    It 'Recomputes the committed digest through a read-only reusable workflow call' {
        $document = Get-Content -Raw -LiteralPath $script:DigestWorkflowPath | ConvertFrom-Yaml
        $document['on'].Keys | Should -Contain 'workflow_call'
        $document['on'].Keys | Should -Not -Contain 'pull_request'
        @($document['permissions'].Keys) | Should -BeNullOrEmpty

        $job = $document['jobs']['verify-digest']
        [string[]]@($job['permissions'].Keys) | Should -Be @('contents')
        $steps = @($job['steps'])
        $checkout = @($steps | Where-Object { ([string]$_['uses']) -like 'actions/checkout@*' })
        $checkout | Should -HaveCount 1
        $checkout[0]['with']['persist-credentials'] | Should -BeFalse
        @($steps | Where-Object { [string]$_['run'] -eq 'npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts' }) |
            Should -HaveCount 1
        @($steps | Where-Object {
                [string]$_['run'] -match 'publisher-toolchain-digest\.sh scripts/extension/marketplace-publisher --expected scripts/extension/marketplace-publisher/toolchain\.sha256$'
            }) | Should -HaveCount 1
    }

    It 'Accepts the extracted toolchain only when it matches the committed digest' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DigestShellEnv) { return }
        $publish = Get-Content -Raw -LiteralPath $script:PublishWorkflowPath | ConvertFrom-Yaml
        $step = @($publish['jobs']['publish']['steps'] | Where-Object { $_['name'] -eq 'Verify publisher toolchain digest' }) |
            Select-Object -First 1
        $step | Should -Not -BeNullOrEmpty
        $body = [string]$step['run']

        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('n'))
        New-ToolchainFixture -Root (Join-Path $root 'reference')
        $expected = (Invoke-DigestScript -Root (Join-Path $root 'reference')).Output
        New-ToolchainFixture -Root (Join-Path $root 'publisher')
        $environment = @{ PUBLISHER_ROOT = 'publisher'; EXPECTED_DIGEST = $expected }

        $accepted = Invoke-StepBody -Body $body -WorkingDirectory $root -Environment $environment
        $accepted.ExitCode | Should -Be 0

        Add-Content -LiteralPath (Join-Path $root 'publisher/node_modules/alpha/index.js') -Value 'tampered'
        $rejected = Invoke-StepBody -Body $body -WorkingDirectory $root -Environment $environment
        $rejected.ExitCode | Should -Not -Be 0
        $rejected.Output | Should -Match 'does not match the committed digest'
    }

    It 'Rejects malformed raw API digest bytes' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:RawApiShellEnv) { return }
        $publish = Get-Content -Raw -LiteralPath $script:PublishWorkflowPath | ConvertFrom-Yaml
        $step = @($publish['jobs']['validate-inputs']['steps'] |
                Where-Object { $_['name'] -eq 'Validate publication inputs' }) |
            Select-Object -First 1
        $step | Should -Not -BeNullOrEmpty
        $digest = '4e0522f85a013e30c8fc16d7c8f026b966559c6e4be38a68f0c4ba272df67949'
        $root = Join-Path $TestDrive "raw-digest-$([guid]::NewGuid().ToString('N'))"
        $bin = Join-Path $root 'bin'
        $runnerTemp = Join-Path $root 'runner-temp'
        New-Item -Path $bin -ItemType Directory -Force | Out-Null
        New-Item -Path $runnerTemp -ItemType Directory -Force | Out-Null
        $responsePath = Join-Path $root 'toolchain-response'
        $fakeGh = Join-Path $bin 'gh'
        $fakeGhContent = @'
#!/bin/sh
case "$*" in
  *"/git/ref/tags/"*)
    printf '%s' '{"ref":"refs/tags/v2.4.6","object":{"type":"commit","sha":"1111111111111111111111111111111111111111"}}'
    ;;
  *"/git/ref/heads/main"*)
    printf '%s' '{"ref":"refs/heads/main","object":{"type":"commit","sha":"2222222222222222222222222222222222222222"}}'
    ;;
  *"/contents/scripts/extension/marketplace-publisher/toolchain.sha256?ref="*)
    cat "$TOOLCHAIN_RESPONSE"
    ;;
  *)
    exit 2
    ;;
esac
'@
        [IO.File]::WriteAllText(
            $fakeGh,
            $fakeGhContent,
            [Text.UTF8Encoding]::new($false)
        )
        chmod +x $fakeGh
        $pathEntries = @($bin)
        if ($script:GnuShimDir) { $pathEntries += $script:GnuShimDir }
        $pathEntries += $env:PATH
        $environment = @{
            GH_TOKEN = 'fixture-token'
            INPUT_TAG = 'v2.4.6'
            INPUT_PRE_RELEASE = 'false'
            INPUT_PROVENANCE_PROFILE = 'push'
            INPUT_RECOVERY_CALLER_SHA = ''
            REPOSITORY = 'microsoft/hve-core'
            RUNNER_TEMP = $runnerTemp
            GITHUB_OUTPUT = Join-Path $root 'github-output'
            PATH = ($pathEntries -join [IO.Path]::PathSeparator)
            TOOLCHAIN_RESPONSE = $responsePath
        }

        [IO.File]::WriteAllText($responsePath, $digest, [Text.UTF8Encoding]::new($false))
        $acceptedNoLf = Invoke-StepBody -Body ([string]$step['run']) `
            -WorkingDirectory $root -Environment $environment
        $acceptedNoLf.ExitCode | Should -Be 0 -Because $acceptedNoLf.Output

        [IO.File]::WriteAllText(
            $responsePath,
            "$digest`n",
            [Text.UTF8Encoding]::new($false)
        )
        $acceptedLf = Invoke-StepBody -Body ([string]$step['run']) `
            -WorkingDirectory $root -Environment $environment
        $acceptedLf.ExitCode | Should -Be 0 -Because $acceptedLf.Output

        [IO.File]::WriteAllText(
            $responsePath,
            "$digest`n`n",
            [Text.UTF8Encoding]::new($false)
        )
        $rejected = Invoke-StepBody -Body ([string]$step['run']) `
            -WorkingDirectory $root -Environment $environment

        $rejected.ExitCode | Should -Not -Be 0
        $rejected.Output | Should -Match 'Committed publisher toolchain digest is missing or malformed'

        $digestBytes = [Text.Encoding]::ASCII.GetBytes($digest)
        $nulBytes = [byte[]]::new($digestBytes.Length + 1)
        [Array]::Copy($digestBytes, $nulBytes, $digestBytes.Length)
        [IO.File]::WriteAllBytes($responsePath, $nulBytes)
        $nulRejected = Invoke-StepBody -Body ([string]$step['run']) `
            -WorkingDirectory $root -Environment $environment

        $nulRejected.ExitCode | Should -Not -Be 0
        $nulRejected.Output | Should -Match 'Committed publisher toolchain digest is missing or malformed'
    }
}
