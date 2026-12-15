#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:Config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.github/dependabot.yml') -Raw -Encoding utf8 |
        ConvertFrom-Yaml
    $script:Updates = @($script:Config['updates'])
    $script:TrackedFiles = @(git -C $script:RepositoryRoot ls-files)
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to enumerate tracked repository files for Dependabot coverage.'
    }

    function Get-UpdateDirectory {
        <#
        .SYNOPSIS
            Returns the directories that a Dependabot update entry covers.
        .PARAMETER Entry
            One parsed entry from the updates list.
        .OUTPUTS
            [string[]] Values from the directories key, or the directory key.
        #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            $Entry
        )

        if ($Entry.Contains('directories')) {
            return @($Entry['directories'])
        }
        return @($Entry['directory'])
    }

    function Get-RepositoryDirectory {
        <#
        .SYNOPSIS
            Converts a tracked file path to its repository-relative Dependabot directory.
        .PARAMETER Path
            A tracked repository-relative file path.
        .OUTPUTS
            [string] Repository-rooted directory.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path
        )

        $Separator = $Path.LastIndexOf('/')
        if ($Separator -lt 0) {
            return '/'
        }
        return "/$($Path.Substring(0, $Separator))"
    }

    function Assert-DependabotDirectoryCoverage {
        <#
        .SYNOPSIS
            Ensures configured directory patterns exactly cover the expected inventory.
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)]
            [string[]]$Expected,

            [Parameter(Mandatory = $true)]
            [string[]]$Configured
        )

        $Missing = @($Expected | Where-Object {
                $ExpectedDirectory = $_
                @($Configured | Where-Object { $ExpectedDirectory -like $_ }).Count -eq 0
            })
        $Unmatched = @($Configured | Where-Object {
                $ConfiguredPattern = $_
                @($Expected | Where-Object { $_ -like $ConfiguredPattern }).Count -eq 0
            })

        $Missing | Should -BeNullOrEmpty
        $Unmatched | Should -BeNullOrEmpty
    }
}

Describe 'Dependabot update coverage' -Tag 'Unit' {
    It 'Gives every update entry a default cooldown of at least 7 days' {
        $Unmet = @($script:Updates | Where-Object {
                -not $_.Contains('cooldown') -or [int]$_['cooldown']['default-days'] -lt 7
            } | ForEach-Object {
                $Directories = (Get-UpdateDirectory -Entry $_) -join ', '
                "$($_['package-ecosystem']) $Directories"
            })
        $Unmet | Should -BeNullOrEmpty
    }

    It 'Covers all 11 tracked npm install roots' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -match '(^|/)package\.json$' } |
                ForEach-Object { Get-RepositoryDirectory -Path $_ } |
                Sort-Object -Unique)
        $Entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'npm' })
        $Entries | Should -HaveCount 1
        $Configured = @($Entries | ForEach-Object { Get-UpdateDirectory -Entry $_ })

        $Expected | Should -HaveCount 11
        Assert-DependabotDirectoryCoverage -Expected $Expected -Configured $Configured
    }

    It 'Covers all 20 tracked uv projects independently' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -match '(^|/)pyproject\.toml$' } |
                ForEach-Object { Get-RepositoryDirectory -Path $_ } |
                Sort-Object -Unique)
        $Entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'uv' })
        $Configured = @($Entries | ForEach-Object { Get-UpdateDirectory -Entry $_ })

        $Expected | Should -HaveCount 20
        $Entries | Should -HaveCount 20
        Assert-DependabotDirectoryCoverage -Expected $Expected -Configured $Configured
    }

    It 'Covers every tracked devcontainer configuration root' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -eq '.devcontainer/devcontainer.json' } |
                ForEach-Object { '/' })
        $Entries = @($script:Updates |
                Where-Object { $_['package-ecosystem'] -eq 'devcontainers' })
        $Configured = @($Entries | ForEach-Object { Get-UpdateDirectory -Entry $_ })

        $Expected | Should -HaveCount 1
        $Entries | Should -HaveCount 1
        Assert-DependabotDirectoryCoverage -Expected $Expected -Configured $Configured
    }

    It 'Covers every tracked digest-pinned Dockerfile and Compose root' {
        $PinnedFiles = @($script:TrackedFiles | Where-Object {
                $_ -match '(^|/)([^/]*(dockerfile|containerfile)[^/]*|(docker-)?compose[^/]*\.(yml|yaml))$'
            } | Where-Object {
                $Content = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot $_) -Raw -Encoding utf8
                $Content -match '@sha256:[0-9a-f]{64}'
            })
        $Expected = @($PinnedFiles | ForEach-Object {
                $Leaf = $_.Substring($_.LastIndexOf('/') + 1)
                $Ecosystem = if ($Leaf -match 'compose') { 'docker-compose' } else { 'docker' }
                "$Ecosystem $(Get-RepositoryDirectory -Path $_)"
            } | Sort-Object -Unique)
        $Configured = @($script:Updates |
                Where-Object { $_['package-ecosystem'] -in @('docker', 'docker-compose') } |
                ForEach-Object {
                    $Ecosystem = $_['package-ecosystem']
                    foreach ($Directory in (Get-UpdateDirectory -Entry $_)) {
                        "$Ecosystem $Directory"
                    }
                } | Sort-Object -Unique)

        $Expected | Should -Not -BeNullOrEmpty
        Assert-DependabotDirectoryCoverage -Expected $Expected -Configured $Configured
    }
}
