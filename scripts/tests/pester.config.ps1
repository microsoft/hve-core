#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# pester.config.ps1
#
# Purpose: Pester 6.x configuration for HVE-Core PowerShell testing
# Author: HVE Core Team
#

[CmdletBinding()]
param(
    [Parameter()]
    [switch]$CI,

    [Parameter()]
    [switch]$CodeCoverage,

    [Parameter()]
    [string[]]$TestPath = @("$PSScriptRoot"),

    [Parameter()]
    [Alias('IncludeTag')]
    [string[]]$Tag,

    [Parameter()]
    [string[]]$ExcludeTag = @('Integration', 'Slow')
)

# Dynamically discover owned skill Pester test files recursively under
# .github/skills/ and plugins/*/skills/ when using the default TestPath,
# excluding dependency, cache, and fixture trees.
$excludedSkillSubtreePattern = '(?i)(^|[/\\])(node_modules|\.venv|\.pytest_cache|\.ruff_cache|__pycache__|fixtures)([/\\]|$)'

if (-not $PSBoundParameters.ContainsKey('TestPath')) {
    $scriptRoot = Split-Path $PSScriptRoot -Parent
    $repoRoot = Split-Path $scriptRoot -Parent
    $discoveredSkillTests = [System.Collections.Generic.List[string]]::new()
    foreach ($skillsPath in (Get-Item -Path (Join-Path $repoRoot '.github/skills'), (Join-Path $repoRoot 'plugins/*/skills') -ErrorAction SilentlyContinue)) {
        $skillTests = Get-ChildItem -LiteralPath $skillsPath.FullName -Filter '*.Tests.ps1' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $relPath = [System.IO.Path]::GetRelativePath($skillsPath.FullName, $_.FullName)
                $relPath -notmatch $excludedSkillSubtreePattern
            } |
            Select-Object -ExpandProperty FullName
        foreach ($testFile in $skillTests) {
            $discoveredSkillTests.Add($testFile)
        }
    }
    if ($discoveredSkillTests.Count -gt 0) {
        $TestPath = @($TestPath) + @($discoveredSkillTests | Sort-Object -Unique)
    }
}

$configuration = New-PesterConfiguration

# Run configuration
$configuration.Run.Path = @($TestPath)
$configuration.Run.Exit = $CI.IsPresent
$configuration.Run.PassThru = $true
$configuration.Run.TestExtension = '.Tests.ps1'

# Filter configuration
# When -ExcludeTag is omitted, the default @('Integration','Slow') applies.
# Passing -ExcludeTag (including @()) replaces the default rather than appending.
if ($Tag) {
    $configuration.Filter.Tag = $Tag
}
$configuration.Filter.ExcludeTag = $ExcludeTag

# Output configuration
$configuration.Output.Verbosity = if ($CI.IsPresent) { 'Normal' } else { 'Detailed' }
$configuration.Output.CIFormat = if ($CI.IsPresent) { 'GithubActions' } else { 'Auto' }
$configuration.Output.CILogLevel = 'Error'

# Test result configuration (NUnit XML for CI artifact upload)
$configuration.TestResult.Enabled = $CI.IsPresent
$configuration.TestResult.OutputFormat = 'NUnitXml'
$configuration.TestResult.OutputPath = Join-Path $PSScriptRoot '../../logs/pester-results.xml'
$configuration.TestResult.TestSuiteName = 'HVE-Core-PowerShell-Tests'

# Code coverage configuration
if ($CodeCoverage.IsPresent) {
    $configuration.CodeCoverage.Enabled = $true
    $configuration.CodeCoverage.OutputFormat = 'JaCoCo'
    $configuration.CodeCoverage.OutputPath = Join-Path $PSScriptRoot '../../logs/coverage.xml'

    # Resolve coverage paths explicitly - Join-Path with wildcards returns literal paths without file system expansion in Pester configuration
    $scriptRoot = Split-Path $PSScriptRoot -Parent
    $coverageDirs = @('ci', 'linting', 'security', 'lib', 'extension', 'plugins', 'docs', 'tests')

    # Exclude test files and test-only helper/mock/fixture modules under scripts/tests/.
    $coveragePaths = $coverageDirs | ForEach-Object {
        Get-ChildItem -Path (Join-Path $scriptRoot $_) -Include '*.ps1', '*.psm1' -Recurse -File -ErrorAction SilentlyContinue
    } | Where-Object {
        $_.FullName -notmatch '\.Tests\.ps1$' -and
        $_.FullName -notmatch '[\\/]tests[\\/].*\.psm1$'
    } | Select-Object -ExpandProperty FullName

    # Resolve skill script coverage paths recursively from repo root, excluding
    # dependency, cache, and fixture trees to mirror test discovery above.
    $repoRoot = Split-Path $scriptRoot -Parent
    $skillCoveragePaths = [System.Collections.Generic.List[string]]::new()
    foreach ($skillsPath in (Get-Item -Path (Join-Path $repoRoot '.github/skills'), (Join-Path $repoRoot 'plugins/*/skills') -ErrorAction SilentlyContinue)) {
        $skillScripts = Get-ChildItem -LiteralPath $skillsPath.FullName -Include '*.ps1', '*.psm1' -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $relPath = [System.IO.Path]::GetRelativePath($skillsPath.FullName, $_.FullName)
                $_.FullName -notmatch '\.Tests\.ps1$' -and $relPath -notmatch $excludedSkillSubtreePattern
            } |
            Select-Object -ExpandProperty FullName
        foreach ($scriptFile in $skillScripts) {
            $skillCoveragePaths.Add($scriptFile)
        }
    }
    if ($skillCoveragePaths.Count -gt 0) {
        $coveragePaths = @($coveragePaths) + @($skillCoveragePaths | Sort-Object -Unique)
    }

    if ($coveragePaths.Count -gt 0) {
        $configuration.CodeCoverage.Path = $coveragePaths
    }

    $configuration.CodeCoverage.ExcludeTests = $true
    $configuration.CodeCoverage.CoveragePercentTarget = 80
}

# Should configuration
$configuration.Should.ErrorAction = 'Stop'

return $configuration
