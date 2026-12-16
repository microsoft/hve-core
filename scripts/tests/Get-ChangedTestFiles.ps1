#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Get-ChangedTestFiles.ps1
#
# Purpose: Detect changed PowerShell files and resolve corresponding Pester test paths
# Author: HVE Core Team

#Requires -Version 7.4

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$BaseBranch,

    [Parameter(Mandatory = $false)]
    [string[]]$FileFilter = @('*.ps1', '*.psm1'),

    [Parameter(Mandatory = $false)]
    [string[]]$SkillsRoot = @('.github/skills', 'plugins/*/skills'),

    [Parameter(Mandatory = $false)]
    [string]$TestRoot = 'scripts/tests'
)

$ErrorActionPreference = 'Stop'

# Import CI helpers for output writing
Import-Module (Join-Path $PSScriptRoot "../lib/Modules/CIHelpers.psm1") -Force

#region Functions

function Get-ReferencedHelperModulePaths {
    <#
    .SYNOPSIS
        Extracts resolved .psm1 module paths imported by a PowerShell test or helper file.
    .PARAMETER FilePath
        Full path to the .Tests.ps1 or .psm1 file to inspect.
    .PARAMETER KnownHelpers
        Set of normalized full paths for discovered helper .psm1 modules.
    .OUTPUTS
        [string[]] Resolved helper module full paths referenced by FilePath.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.HashSet[string]]$KnownHelpers
    )

    $results = [System.Collections.Generic.List[string]]::new()
    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        return [string[]]@()
    }

    $content = [System.IO.File]::ReadAllText($FilePath)
    if ([string]::IsNullOrWhiteSpace($content)) {
        return [string[]]@()
    }

    $baseDir = Split-Path -Path $FilePath -Parent
    $patterns = @(
        "(?im)^\s*using\s+module\s+['""]?([^'""\r\n;#]+\.psm1)['""]?",
        "(?i)Import-Module\b[^\r\n]*?['""]([^'""\r\n]+\.psm1)['""]",
        "(?i)\bJoin-Path\s+\$PSScriptRoot\s+['""]([^'""\r\n]+\.psm1)['""]"
    )

    $candidates = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pattern in $patterns) {
        foreach ($match in [regex]::Matches($content, $pattern)) {
            $raw = $match.Groups[1].Value.Trim()
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            $normalizedRaw = $raw -replace '^\$PSScriptRoot[\\/]+', ''
            try {
                $candidatePath = if ([System.IO.Path]::IsPathRooted($normalizedRaw)) {
                    [System.IO.Path]::GetFullPath($normalizedRaw)
                }
                else {
                    [System.IO.Path]::GetFullPath((Join-Path $baseDir $normalizedRaw))
                }
                if ($KnownHelpers.Contains($candidatePath)) {
                    $null = $candidates.Add($candidatePath)
                }
            }
            catch {
                continue
            }
        }
    }

    foreach ($item in $candidates) {
        $results.Add($item)
    }
    return [string[]]@($results)
}

function Get-ChangedTestFilesCore {
    <#
    .SYNOPSIS
        Detects changed PowerShell files and resolves corresponding Pester test paths.
    .DESCRIPTION
        Runs git diff against the specified base branch to find changed .ps1/.psm1 files,
        then maps each changed source file to its corresponding test file by searching
        test directories recursively across TestRoot and owned skill roots while excluding
        dependency, cache, and fixture trees.
    .PARAMETER BaseBranch
        The base branch to diff against (e.g., 'main').
    .PARAMETER FileFilter
        File extensions to include in the diff (default: *.ps1, *.psm1).
    .PARAMETER SkillsRoot
        One or more root paths or wildcard patterns for skill packages containing test files.
    .PARAMETER TestRoot
        Root directory for script tests.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseBranch,

        [string[]]$FileFilter = @('*.ps1', '*.psm1'),

        [string[]]$SkillsRoot = @('.github/skills', 'plugins/*/skills'),

        [string]$TestRoot = 'scripts/tests'
    )

    $excludedSubtreePattern = '(?i)(^|[/\\])(node_modules|\.venv|\.pytest_cache|\.ruff_cache|__pycache__|fixtures)([/\\]|$)'

    # Get changed files from git diff
    $diffOutput = git diff --name-only "origin/$BaseBranch...HEAD" -- @FileFilter 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "git diff failed with exit code $LASTEXITCODE"
        return [PSCustomObject]@{
            HasChanges   = $false
            TestPaths    = @()
            ChangedFiles = @()
        }
    }

    $changedFiles = @($diffOutput | Where-Object { $_ -and $_.Trim() })
    if ($changedFiles.Count -eq 0) {
        return [PSCustomObject]@{
            HasChanges   = $false
            TestPaths    = @()
            ChangedFiles = @()
        }
    }

    Write-Host "Changed PowerShell files:"
    $changedFiles | ForEach-Object { Write-Host "  - $_" }

    # Discover all owned Pester test files recursively under TestRoot and SkillsRoot
    $searchRoots = [System.Collections.Generic.List[string]]::new()
    if ($TestRoot -and (Test-Path -Path $TestRoot -PathType Container)) {
        $searchRoots.Add((Get-Item -Path $TestRoot).FullName)
    }
    foreach ($rootPattern in @($SkillsRoot | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
        foreach ($resolvedRoot in (Get-Item -Path $rootPattern -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })) {
            $searchRoots.Add($resolvedRoot.FullName)
        }
    }

    $allDiscoveredTests = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    $allDiscoveredHelpers = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
    $knownHelperSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($rootDir in ($searchRoots | Sort-Object -Unique)) {
        $found = Get-ChildItem -LiteralPath $rootDir -Filter '*.Tests.ps1' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $relPath = [System.IO.Path]::GetRelativePath($rootDir, $_.FullName)
                $relPath -notmatch $excludedSubtreePattern
            }
        foreach ($testFile in $found) {
            $allDiscoveredTests.Add($testFile)
        }

        $foundHelpers = Get-ChildItem -LiteralPath $rootDir -Filter '*.psm1' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $relPath = [System.IO.Path]::GetRelativePath($rootDir, $_.FullName)
                $relPath -notmatch $excludedSubtreePattern
            }
        foreach ($helperFile in $foundHelpers) {
            $allDiscoveredHelpers.Add($helperFile)
            $null = $knownHelperSet.Add([System.IO.Path]::GetFullPath($helperFile.FullName))
        }
    }

    # Build a reverse-import index from discovered test helper modules to direct consumers.
    $consumersByHelper = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[string]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if ($knownHelperSet.Count -gt 0) {
        $inspectableFiles = [System.Collections.Generic.List[System.IO.FileInfo]]::new()
        foreach ($f in $allDiscoveredTests) { $inspectableFiles.Add($f) }
        foreach ($f in $allDiscoveredHelpers) { $inspectableFiles.Add($f) }

        foreach ($consumer in $inspectableFiles) {
            $consumerFull = [System.IO.Path]::GetFullPath($consumer.FullName)
            foreach ($helperPath in @(Get-ReferencedHelperModulePaths -FilePath $consumerFull -KnownHelpers $knownHelperSet)) {
                if (-not $consumersByHelper.ContainsKey($helperPath)) {
                    $consumersByHelper[$helperPath] = [System.Collections.Generic.List[string]]::new()
                }
                if (-not $consumersByHelper[$helperPath].Contains($consumerFull)) {
                    $consumersByHelper[$helperPath].Add($consumerFull)
                }
            }
        }
    }

    # Map changed source files to test files
    $testPaths = @()
    $maxHelperDepth = 4
    foreach ($file in $changedFiles) {
        # Include directly changed test files unless inside an excluded tree
        if ($file -like '*.Tests.ps1') {
            if ($file -match $excludedSubtreePattern) {
                continue
            }
            $fullPath = Join-Path (Get-Location) $file
            if (Test-Path -LiteralPath $fullPath) {
                $testPaths += $fullPath
            }
            continue
        }

        # Resolve direct and transitive test consumers for changed test helper modules.
        if ($file.EndsWith('.psm1', [System.StringComparison]::OrdinalIgnoreCase)) {
            $helperFullPath = $null
            $candidateFullPath = [System.IO.Path]::GetFullPath((Join-Path (Get-Location) $file))
            if ($knownHelperSet.Contains($candidateFullPath)) {
                $helperFullPath = $candidateFullPath
            }
            else {
                $changedLeaf = [System.IO.Path]::GetFileName($file)
                $matchingHelpers = @($allDiscoveredHelpers | Where-Object {
                        $_.Name.Equals($changedLeaf, [System.StringComparison]::OrdinalIgnoreCase)
                    })
                if ($matchingHelpers.Count -eq 1) {
                    $helperFullPath = [System.IO.Path]::GetFullPath($matchingHelpers[0].FullName)
                }
            }

            if ($helperFullPath -and $consumersByHelper.ContainsKey($helperFullPath)) {
                $visited = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $null = $visited.Add($helperFullPath)
                $queue = [System.Collections.Generic.Queue[pscustomobject]]::new()
                $queue.Enqueue([pscustomobject]@{ Path = $helperFullPath; Depth = 0 })

                while ($queue.Count -gt 0) {
                    $current = $queue.Dequeue()
                    if ($current.Depth -ge $maxHelperDepth) { continue }
                    if (-not $consumersByHelper.ContainsKey($current.Path)) { continue }

                    foreach ($consumerPath in $consumersByHelper[$current.Path]) {
                        if (-not $visited.Add($consumerPath)) { continue }
                        if ($consumerPath.EndsWith('.Tests.ps1', [System.StringComparison]::OrdinalIgnoreCase)) {
                            $testPaths += $consumerPath
                        }
                        elseif ($consumerPath.EndsWith('.psm1', [System.StringComparison]::OrdinalIgnoreCase)) {
                            $queue.Enqueue([pscustomobject]@{ Path = $consumerPath; Depth = ($current.Depth + 1) })
                        }
                    }
                }
            }
        }

        # Map source file to test files by literal stem (exact or split suffix)
        $fileName = [System.IO.Path]::GetFileNameWithoutExtension($file)
        $testFileName = "$fileName.Tests.ps1"
        $splitPrefix = "$fileName."
        $testSuffix = '.Tests.ps1'

        foreach ($candidate in $allDiscoveredTests) {
            $isExact = $candidate.Name.Equals($testFileName, [System.StringComparison]::OrdinalIgnoreCase)
            $isSplit = $candidate.Name.StartsWith($splitPrefix, [System.StringComparison]::OrdinalIgnoreCase) -and
                $candidate.Name.EndsWith($testSuffix, [System.StringComparison]::OrdinalIgnoreCase) -and
                $candidate.Name.Length -gt ($splitPrefix.Length + $testSuffix.Length)
            if ($isExact -or $isSplit) {
                $testPaths += $candidate.FullName
            }
        }
    }

    # Deduplicate and sort deterministically
    $testPaths = @($testPaths | Sort-Object -Unique)

    if ($testPaths.Count -eq 0) {
        Write-Host "No matching test files for changed PowerShell files"
    }
    else {
        Write-Host "Found $($testPaths.Count) test file(s) to run:"
        $testPaths | ForEach-Object { Write-Host "  - $_" }
    }

    return [PSCustomObject]@{
        HasChanges   = ($testPaths.Count -gt 0)
        TestPaths    = $testPaths
        ChangedFiles = $changedFiles
    }
}

#endregion

# Script guard: only execute CI output when run directly, not when dot-sourced
if ($MyInvocation.InvocationName -ne '.') {
    if (-not $BaseBranch) {
        throw 'BaseBranch parameter is required when running directly.'
    }
    $result = Get-ChangedTestFilesCore -BaseBranch $BaseBranch -FileFilter $FileFilter -SkillsRoot $SkillsRoot -TestRoot $TestRoot

    # Write CI environment variables using injection-safe helpers
    Set-CIEnv -Name 'HAS_CHANGES' -Value ([string]$result.HasChanges)
    Set-CIEnv -Name 'TEST_PATHS' -Value ($result.TestPaths -join ';')
}
