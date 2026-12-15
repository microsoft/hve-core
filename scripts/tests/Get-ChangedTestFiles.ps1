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
    foreach ($rootDir in ($searchRoots | Sort-Object -Unique)) {
        $found = Get-ChildItem -LiteralPath $rootDir -Filter '*.Tests.ps1' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $relPath = [System.IO.Path]::GetRelativePath($rootDir, $_.FullName)
                $relPath -notmatch $excludedSubtreePattern
            }
        foreach ($testFile in $found) {
            $allDiscoveredTests.Add($testFile)
        }
    }

    # Map changed source files to test files
    $testPaths = @()
    foreach ($file in $changedFiles) {
        # Include directly changed test files unless inside an excluded tree
        if ($file -like '*.Tests.ps1') {
            if ($file -match $excludedSubtreePattern) {
                continue
            }
            $fullPath = Join-Path (Get-Location) $file
            if (Test-Path $fullPath) {
                $testPaths += $fullPath
            }
            continue
        }

        # Map source file to test files by name convention (exact or split suffix)
        $fileName = [System.IO.Path]::GetFileNameWithoutExtension($file)
        $testFileName = "$fileName.Tests.ps1"
        $splitTestPattern = "$fileName.*.Tests.ps1"

        foreach ($candidate in $allDiscoveredTests) {
            if ($candidate.Name -eq $testFileName -or $candidate.Name -like $splitTestPattern) {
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
