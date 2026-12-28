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

    function Test-DependabotOrdinalPattern {
        [CmdletBinding()]
        [OutputType([bool])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Value,

            [Parameter(Mandatory = $true)]
            [string]$Pattern
        )

        if (-not $Pattern.Contains('*') -and -not $Pattern.Contains('?')) {
            return [System.StringComparer]::Ordinal.Equals($Value, $Pattern)
        }

        $escaped = [System.Text.StringBuilder]::new()
        foreach ($character in $Pattern.ToCharArray()) {
            switch ($character) {
                '*' { [void]$escaped.Append('.*') }
                '?' { [void]$escaped.Append('.') }
                default { [void]$escaped.Append([regex]::Escape([string]$character)) }
            }
        }
        $regex = [regex]::new(
            "\A$escaped\z",
            [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
        )
        return $regex.IsMatch($Value)
    }

    function Test-DependabotExcludedFile {
        [CmdletBinding()]
        [OutputType([bool])]
        param(
            [Parameter(Mandatory = $true)]
            $Entry,

            [Parameter(Mandatory = $true)]
            [pscustomobject]$Manifest
        )

        $patterns = [System.Collections.Generic.List[string]]::new()
        foreach ($key in @('exclude-paths', 'exclusions')) {
            if ($Entry.Contains($key)) {
                foreach ($pattern in @($Entry[$key])) {
                    $patterns.Add([string]$pattern)
                }
            }
        }
        if ($patterns.Count -eq 0) {
            return $false
        }

        $repositoryPath = [string]$Manifest.Path
        $rootPrefix = [string]$Manifest.Root -replace '^/', ''
        $relativePath = if ([string]::IsNullOrEmpty($rootPrefix)) {
            $repositoryPath
        }
        elseif ($repositoryPath.StartsWith("$rootPrefix/", [System.StringComparison]::Ordinal)) {
            $repositoryPath.Substring($rootPrefix.Length + 1)
        }
        else {
            $repositoryPath
        }
        $candidates = @(
            $repositoryPath
            "/$repositoryPath"
            $relativePath
            "/$relativePath"
        ) | Sort-Object -Unique
        foreach ($pattern in $patterns) {
            if (@($candidates | Where-Object {
                        Test-DependabotOrdinalPattern -Value $_ -Pattern $pattern
                    }).Count -gt 0) {
                return $true
            }
        }
        return $false
    }

    function Assert-DependabotDirectoryCoverage {
        <#
        .SYNOPSIS
            Ensures configured directory patterns exactly cover the expected inventory.
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)]
            [pscustomobject[]]$Expected,

            [Parameter(Mandatory = $true)]
            [object[]]$Entries
        )

        $occurrences = [System.Collections.Generic.List[string]]::new()
        $unmatched = [System.Collections.Generic.List[string]]::new()
        foreach ($entry in $Entries) {
            foreach ($directoryPattern in (Get-UpdateDirectory -Entry $entry)) {
                $matched = $false
                foreach ($manifest in $Expected) {
                    if (-not (Test-DependabotOrdinalPattern `
                                -Value $manifest.Root -Pattern ([string]$directoryPattern))) {
                        continue
                    }
                    if (Test-DependabotExcludedFile -Entry $entry -Manifest $manifest) {
                        continue
                    }
                    $occurrences.Add($manifest.Root)
                    $matched = $true
                }
                if (-not $matched) {
                    $unmatched.Add("$($entry['package-ecosystem']) $directoryPattern")
                }
            }
        }

        $missing = @($Expected.Root | Sort-Object -Unique | Where-Object {
                $occurrences -cnotcontains $_
            })
        $duplicates = @($occurrences | Group-Object | Where-Object Count -ne 1 |
                ForEach-Object Name)

        $missing | Should -BeNullOrEmpty
        $duplicates | Should -BeNullOrEmpty
        $unmatched | Should -BeNullOrEmpty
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

    It 'Covers every tracked npm lock root exactly once' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -cmatch '(^|/)package-lock\.json$' } |
                ForEach-Object {
                    [pscustomobject]@{ Path = $_; Root = Get-RepositoryDirectory -Path $_ }
                })
        $Entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'npm' })

        $Expected | Should -Not -BeNullOrEmpty
        Assert-DependabotDirectoryCoverage -Expected $Expected -Entries $Entries
    }

    It 'Covers every tracked uv lock root exactly once' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -cmatch '(^|/)uv\.lock$' } |
                ForEach-Object {
                    [pscustomobject]@{ Path = $_; Root = Get-RepositoryDirectory -Path $_ }
                })
        $Entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'uv' })

        $Expected | Should -Not -BeNullOrEmpty
        Assert-DependabotDirectoryCoverage -Expected $Expected -Entries $Entries
    }

    It 'Covers every tracked devcontainer configuration root exactly once' {
        $Expected = @($script:TrackedFiles |
                Where-Object { $_ -cmatch '(^|/)devcontainer\.json$' } |
                ForEach-Object {
                    $marker = $_.IndexOf('.devcontainer/', [System.StringComparison]::Ordinal)
                    $root = if ($marker -lt 0) {
                        Get-RepositoryDirectory -Path $_
                    }
                    elseif ($marker -eq 0) {
                        '/'
                    }
                    else {
                        "/$($_.Substring(0, $marker).TrimEnd('/'))"
                    }
                    [pscustomobject]@{ Path = $_; Root = $root }
                })
        $Entries = @($script:Updates |
                Where-Object { $_['package-ecosystem'] -eq 'devcontainers' })

        $Expected | Should -Not -BeNullOrEmpty
        Assert-DependabotDirectoryCoverage -Expected $Expected -Entries $Entries
    }

    It 'Covers every tracked Dockerfile and Compose root exactly once' {
        $Expected = @($script:TrackedFiles | Where-Object {
                $_ -cmatch '(^|/)([^/]*Dockerfile[^/]*|[^/]*Containerfile[^/]*|(docker-)?compose[^/]*\.(yml|yaml))$'
            } | ForEach-Object {
                $Leaf = $_.Substring($_.LastIndexOf('/') + 1)
                $Ecosystem = if ($Leaf -cmatch 'compose') { 'docker-compose' } else { 'docker' }
                [pscustomobject]@{
                    Path = $_
                    Root = Get-RepositoryDirectory -Path $_
                    Ecosystem = $Ecosystem
                }
            })

        $Expected | Should -Not -BeNullOrEmpty
        foreach ($ecosystem in @('docker', 'docker-compose')) {
            $entries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq $ecosystem })
            $roots = @($Expected | Where-Object Ecosystem -ceq $ecosystem)
            Assert-DependabotDirectoryCoverage -Expected $roots -Entries $entries
        }
    }

    It 'Declares Dependabot version 2 and the three expected multi-ecosystem-groups with weekly schedules and commit prefixes' {
        $script:Config['version'] | Should -Be 2
        $script:Config.Contains('multi-ecosystem-groups') | Should -BeTrue
        $groups = $script:Config['multi-ecosystem-groups']
        @($groups.Keys | Sort-Object) | Should -BeExactly @('devcontainer', 'hve-core', 'plugins')

        foreach ($groupName in @('devcontainer', 'hve-core', 'plugins')) {
            $group = $groups[$groupName]
            [string]$group['schedule']['interval'] | Should -BeExactly 'weekly'
            [string]$group['schedule']['day'] | Should -BeExactly 'monday'
            [string]$group['commit-message']['prefix'] | Should -BeExactly 'chore'
            [string]$group['commit-message']['include'] | Should -BeExactly 'scope'
            @($group['labels']) | Should -Contain 'dependencies'
            @($group['labels']) | Should -Contain $groupName
            [int]$group['open-pull-requests-limit'] | Should -BeGreaterOrEqual 1
        }
    }

    It 'Assigns every update entry to a declared multi-ecosystem-group with wildcard patterns and no group-only keys' {
        $declaredGroups = @('devcontainer', 'hve-core', 'plugins')
        $forbiddenKeys = @(
            'commit-message'
            'schedule'
            'groups'
            'open-pull-requests-limit'
            'milestone'
            'target-branch'
            'pull-request-branch-name'
        )

        $invalidGroup = [System.Collections.Generic.List[string]]::new()
        $invalidPatterns = [System.Collections.Generic.List[string]]::new()
        $forbiddenFound = [System.Collections.Generic.List[string]]::new()
        $usedGroups = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

        foreach ($entry in $script:Updates) {
            $label = "$($entry['package-ecosystem']) $((Get-UpdateDirectory -Entry $entry) -join ', ')"
            $groupName = if ($entry.Contains('multi-ecosystem-group')) {
                [string]$entry['multi-ecosystem-group']
            }
            else {
                ''
            }

            if ($declaredGroups -cnotcontains $groupName) {
                $invalidGroup.Add("$label -> '$groupName'")
            }
            else {
                [void]$usedGroups.Add($groupName)
            }

            $patterns = if ($entry.Contains('patterns')) {
                @($entry['patterns'] | ForEach-Object { [string]$_ })
            }
            else {
                @()
            }
            if ($patterns.Count -ne 1 -or $patterns[0] -cne '*') {
                $invalidPatterns.Add("$label -> [$($patterns -join ', ')]")
            }

            foreach ($key in $forbiddenKeys) {
                if ($entry.Contains($key)) {
                    $forbiddenFound.Add("$label has forbidden key '$key'")
                }
            }
        }

        $invalidGroup | Should -BeNullOrEmpty
        $invalidPatterns | Should -BeNullOrEmpty
        $forbiddenFound | Should -BeNullOrEmpty
        @($usedGroups | Sort-Object) | Should -BeExactly $declaredGroups
    }

    It 'Preserves GitHub Actions coverage, lockfile exclusion, and protected ignores under hve-core' {
        $actionsEntries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'github-actions' })
        $actionsEntries | Should -HaveCount 1

        $actions = $actionsEntries[0]
        [string]$actions['multi-ecosystem-group'] | Should -BeExactly 'hve-core'
        @(Get-UpdateDirectory -Entry $actions) | Should -BeExactly @('/')
        @($actions['exclude-paths']) | Should -Contain '.github/workflows/*.lock.yml'

        $ignoredNames = @($actions['ignore'] | ForEach-Object { [string]$_['dependency-name'] })
        $ignoredNames | Should -Contain 'github/gh-aw-actions'
        $ignoredNames | Should -Contain 'github/gh-aw-actions/**'
        $ignoredNames | Should -Contain 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml'
    }

    It 'Keeps core and plugin npm groups homogeneous and preserves the eslint >=10 hold on both' {
        $npmEntries = @($script:Updates | Where-Object { $_['package-ecosystem'] -eq 'npm' })
        $npmEntries | Should -HaveCount 2

        $coreNpm = @($npmEntries | Where-Object { $_['multi-ecosystem-group'] -eq 'hve-core' })
        $pluginNpm = @($npmEntries | Where-Object { $_['multi-ecosystem-group'] -eq 'plugins' })
        $coreNpm | Should -HaveCount 1
        $pluginNpm | Should -HaveCount 1

        @(Get-UpdateDirectory -Entry $coreNpm[0]) | ForEach-Object {
            $_ | Should -Not -Match '^/plugins/'
        }
        @(Get-UpdateDirectory -Entry $pluginNpm[0]) | ForEach-Object {
            $_ | Should -Match '^/plugins/'
        }

        foreach ($entry in $npmEntries) {
            $eslintHold = @($entry['ignore'] | Where-Object {
                    [string]$_['dependency-name'] -ceq 'eslint' -and
                    @($_['versions']) -ccontains '>=10'
                })
            $eslintHold | Should -HaveCount 1
        }
    }

    It 'Routes core, devcontainer, and plugin ecosystems to their designated multi-ecosystem-groups' {
        foreach ($entry in $script:Updates) {
            $ecosystem = [string]$entry['package-ecosystem']
            $group = [string]$entry['multi-ecosystem-group']
            $dirs = @(Get-UpdateDirectory -Entry $entry)

            if ($ecosystem -eq 'devcontainers' -or ($ecosystem -eq 'docker' -and ($dirs -ccontains '/.devcontainer'))) {
                $group | Should -BeExactly 'devcontainer'
            }
            elseif ($ecosystem -eq 'github-actions' -or ($ecosystem -eq 'uv' -and ($dirs -ccontains '/scripts/tools/pip-audit'))) {
                $group | Should -BeExactly 'hve-core'
            }
            elseif ($ecosystem -eq 'docker-compose') {
                $group | Should -BeExactly 'plugins'
            }
            elseif ($ecosystem -eq 'uv') {
                $dirs | ForEach-Object { $_ | Should -Match '^/plugins/' }
                $group | Should -BeExactly 'plugins'
            }
            elseif ($ecosystem -eq 'npm') {
                $pluginDirs = @($dirs | Where-Object { $_ -match '^/plugins/' })
                $coreDirs = @($dirs | Where-Object { $_ -notmatch '^/plugins/' })
                ($pluginDirs.Count -eq 0 -or $coreDirs.Count -eq 0) | Should -BeTrue
                $expectedGroup = if ($pluginDirs.Count -gt 0) { 'plugins' } else { 'hve-core' }
                $group | Should -BeExactly $expectedGroup
            }
        }
    }
}
