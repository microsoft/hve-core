#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:Config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.github/dependabot.yml') -Raw -Encoding utf8 |
        ConvertFrom-Yaml
    $script:Updates = @($script:Config['updates'])

    function script:Get-UpdateDirectory {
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

    It 'Scans the accessibility runtime npm project' {
        $Npm = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'npm' })
        $Npm | Should -HaveCount 1
        $Directories = Get-UpdateDirectory -Entry $Npm[0]
        $Directories | Should -Contain '/.github/plugins/sdlc-security/skills/accessibility/accessibility/scripts/runtime_a11y'
    }

    It 'Scans the root devcontainer configuration' {
        $Entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'devcontainers' })
        $Entries | Should -HaveCount 1
        $Entries[0]['directory'] | Should -BeExactly '/'
    }

    It 'Scans every directory with a digest-pinned Dockerfile or compose file' {
        # Dependabot reads only tracked files, so scan the index rather than the working tree.
        $PinnedFiles = @(git -C $script:RepositoryRoot ls-files | Where-Object {
                $_ -match '(^|/)([^/]*(dockerfile|containerfile)[^/]*|(docker-)?compose[^/]*\.ya?ml)$'
            } | Where-Object {
                (Get-Content -LiteralPath (Join-Path $script:RepositoryRoot $_) -Raw -Encoding utf8) -match '@sha256:[0-9a-f]{64}'
            })
        $Expected = @($PinnedFiles | ForEach-Object {
                $Leaf = $_.Substring($_.LastIndexOf('/') + 1)
                $Ecosystem = if ($Leaf -match 'compose') { 'docker-compose' } else { 'docker' }
                $Directory = if ($_.Contains('/')) { '/' + $_.Substring(0, $_.LastIndexOf('/')) } else { '/' }
                "$Ecosystem $Directory"
            } | Sort-Object -Unique)
        $Covered = @($script:Updates | Where-Object { $_['package-ecosystem'] -in 'docker', 'docker-compose' } | ForEach-Object {
                $Ecosystem = $_['package-ecosystem']
                foreach ($Directory in (Get-UpdateDirectory -Entry $_)) {
                    "$Ecosystem $Directory"
                }
            })
        $Expected | Should -Not -BeNullOrEmpty
        $Missing = @($Expected | Where-Object { $_ -notin $Covered })
        $Missing | Should -BeNullOrEmpty
    }
}
