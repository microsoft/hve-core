#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../../security/Modules/PSModuleHash.psm1') -Force

    $script:ManifestPath = Join-Path $PSScriptRoot '../../../scripts/security/ps-module-versions.json'
    $script:Utf8 = [System.Text.UTF8Encoding]::new($false)

    function New-KnownAnswerTree {
        <#
        .SYNOPSIS
            Creates a module-shaped tree with fixed file contents.
        .OUTPUTS
            [string] Root of the tree.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Root
        )

        New-Item -ItemType Directory -Path (Join-Path $Root 'sub') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $Root 'root.txt'), 'alpha', $script:Utf8)
        [System.IO.File]::WriteAllText((Join-Path $Root 'sub/nested.txt'), 'beta', $script:Utf8)
        [System.IO.File]::WriteAllText((Join-Path $Root 'PSGetModuleInfo.xml'), 'install metadata', $script:Utf8)
        return $Root
    }
}

Describe 'Get-PSModuleContentHash' -Tag 'Unit' {
    It 'Matches the known-answer digest for a fixed module tree' {
        # SHA-256 of "root.txt:<sha256 of alpha>\nsub/nested.txt:<sha256 of beta>\n"; PSGetModuleInfo.xml is excluded.
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'known-answer')

        Get-PSModuleContentHash -Path $root |
            Should -Be '7a92a39c86a021e985c14a6cba7ae3c455d987cea513c385858ea0b25920e177'
    }

    It 'Ignores PSGetModuleInfo.xml, which PowerShellGet rewrites at install time' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'install-time')
        $before = Get-PSModuleContentHash -Path $root

        [System.IO.File]::WriteAllText((Join-Path $root 'PSGetModuleInfo.xml'), 'different install metadata', $script:Utf8)

        Get-PSModuleContentHash -Path $root | Should -Be $before
    }

    It 'Produces the same hash after the tree is restored to another location' {
        $source = New-KnownAnswerTree -Root (Join-Path $TestDrive 'source')
        $restored = Join-Path $TestDrive 'restored/Modules/Fake/1.0.0'
        New-Item -ItemType Directory -Path (Split-Path $restored -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $source -Destination $restored -Recurse

        Get-PSModuleContentHash -Path $restored | Should -Be (Get-PSModuleContentHash -Path $source)
    }

    It 'Changes when a file content changes' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'content-change')
        $before = Get-PSModuleContentHash -Path $root

        [System.IO.File]::WriteAllText((Join-Path $root 'root.txt'), 'alpha!', $script:Utf8)

        Get-PSModuleContentHash -Path $root | Should -Not -Be $before
    }

    It 'Changes when a file is added' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'file-added')
        $before = Get-PSModuleContentHash -Path $root

        [System.IO.File]::WriteAllText((Join-Path $root 'added.ps1'), 'Write-Output 1', $script:Utf8)

        Get-PSModuleContentHash -Path $root | Should -Not -Be $before
    }

    It 'Changes when a nested file is renamed, because files are keyed by path' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'renamed')
        $before = Get-PSModuleContentHash -Path $root

        Move-Item -LiteralPath (Join-Path $root 'sub/nested.txt') -Destination (Join-Path $root 'sub/renamed.txt')

        Get-PSModuleContentHash -Path $root | Should -Not -Be $before
    }

    It 'Rejects a directory that does not exist' {
        { Get-PSModuleContentHash -Path (Join-Path $TestDrive 'missing') } |
            Should -Throw '*Module directory not found*'
    }

    It 'Rejects a directory that holds no hashable files' {
        $root = Join-Path $TestDrive 'install-time-only'
        New-Item -ItemType Directory -Path $root | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $root 'PSGetModuleInfo.xml'), 'install metadata', $script:Utf8)

        { Get-PSModuleContentHash -Path $root } | Should -Throw '*contains no hashable files*'
    }

    It 'Rejects a module directory that contains a link' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'linked')
        try {
            New-Item -ItemType SymbolicLink -Path (Join-Path $root 'link.txt') -Target (Join-Path $root 'root.txt') `
                -ErrorAction Stop | Out-Null
        }
        catch {
            Set-ItResult -Skipped -Because 'creating symbolic links needs elevated rights on this host'
            return
        }

        { Get-PSModuleContentHash -Path $root } | Should -Throw '*contains a link*'
    }
}

Describe 'Get-PSModuleHash.ps1 command line' -Tag 'Unit' {
    BeforeAll {
        $script:CliPath = Join-Path $PSScriptRoot '../../security/Get-PSModuleHash.ps1'
    }

    It 'Prints the content hash of the directory given to -Path' {
        $root = New-KnownAnswerTree -Root (Join-Path $TestDrive 'cli-known-answer')

        $output = pwsh -NoProfile -File $script:CliPath -Path $root
        $exitCode = $LASTEXITCODE

        $exitCode | Should -Be 0
        $output | Select-Object -Last 1 | Should -Be '7a92a39c86a021e985c14a6cba7ae3c455d987cea513c385858ea0b25920e177'
    }

    It 'Fails when neither -Path nor -Generate is given' {
        $null = pwsh -NoProfile -File $script:CliPath 2>&1

        $LASTEXITCODE | Should -Not -Be 0
    }
}

Describe 'Invoke-PSModuleHashGeneration against PSGallery' -Tag 'Integration', 'RequiresNetwork' {
    BeforeAll {
        $script:Manifest = Get-Content -Raw -LiteralPath $script:ManifestPath | ConvertFrom-Json
        $script:FirstInstall = @(Invoke-PSModuleHashGeneration -ConfigPath $script:ManifestPath -Repository 'PSGallery' `
                -WorkingDirectory (Join-Path $TestDrive 'first'))
        $script:SecondInstall = @(Invoke-PSModuleHashGeneration -ConfigPath $script:ManifestPath -Repository 'PSGallery' `
                -WorkingDirectory (Join-Path $TestDrive 'second'))
    }

    It 'Generates every pinned module at its pinned version' {
        $script:FirstInstall.Count | Should -Be @($script:Manifest.modules.PSObject.Properties).Count
        foreach ($generated in $script:FirstInstall) {
            $generated.Version | Should -Be $script:Manifest.modules.PSObject.Properties[$generated.Name].Value.version
        }
    }

    It 'Produces the same content hash in two independent installs of each pinned module' {
        foreach ($first in $script:FirstInstall) {
            $second = $script:SecondInstall | Where-Object { $_.Name -eq $first.Name }
            $second.Sha256 | Should -Be $first.Sha256 -Because "$($first.Name) must hash identically on every fresh install"
        }
    }

    It 'Matches the content hash recorded in ps-module-versions.json for each pinned module' {
        foreach ($generated in $script:FirstInstall) {
            $recorded = $script:Manifest.modules.PSObject.Properties[$generated.Name].Value.sha256
            $generated.Sha256 | Should -Be $recorded -Because "$($generated.Name) $($generated.Version) must match its recorded hash"
        }
    }
}
