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
}
