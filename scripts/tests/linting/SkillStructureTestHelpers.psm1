# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# SkillStructureTestHelpers.psm1
# Purpose: Shared fixture directory builder for Validate-SkillStructure Pester suites.

#Requires -Version 7.4

function New-SkillDirectoryFixture {
    <#
    .SYNOPSIS
    Creates a disposable skill directory fixture with optional frontmatter, scripts, and Python config.
    .PARAMETER BasePath
    Parent directory in which the skill directory is created.
    .PARAMETER SkillName
    Name of the skill subdirectory to create.
    .PARAMETER FrontmatterContent
    Optional SKILL.md content (typically YAML frontmatter plus body).
    .PARAMETER NoSkillMd
    Omit SKILL.md to test missing manifest handling.
    .PARAMETER WithScriptsDir
    Create a scripts/ directory containing a sample shell script.
    .PARAMETER WithEmptyScriptsDir
    Create an empty scripts/ directory.
    .PARAMETER WithUnrecognizedDir
    Create an unrecognized random-dir/ subdirectory.
    .PARAMETER WithPyprojectToml
    Write a valid pyproject.toml and uv.lock (unless -WithoutUvLock is passed).
    .PARAMETER WithoutUvLock
    Omit uv.lock when -WithPyprojectToml is set.
    .PARAMETER WithPythonScripts
    Create scripts/main.py.
    .PARAMETER WithPythonPackageDir
    Optional Python package directory name containing __init__.py.
    .PARAMETER OptionalDirs
    Additional subdirectories to create under the skill directory.
    .OUTPUTS
    [System.IO.DirectoryInfo] DirectoryInfo object for the created skill directory.
    #>
    [CmdletBinding()]
    [OutputType([System.IO.DirectoryInfo])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BasePath,

        [Parameter(Mandatory = $true)]
        [string]$SkillName,

        [Parameter(Mandatory = $false)]
        [string]$FrontmatterContent,

        [Parameter(Mandatory = $false)]
        [switch]$NoSkillMd,

        [Parameter(Mandatory = $false)]
        [switch]$WithScriptsDir,

        [Parameter(Mandatory = $false)]
        [switch]$WithEmptyScriptsDir,

        [Parameter(Mandatory = $false)]
        [switch]$WithUnrecognizedDir,

        [Parameter(Mandatory = $false)]
        [switch]$WithPyprojectToml,

        [Parameter(Mandatory = $false)]
        [switch]$WithoutUvLock,

        [Parameter(Mandatory = $false)]
        [switch]$WithPythonScripts,

        [Parameter(Mandatory = $false)]
        [string]$WithPythonPackageDir,

        [Parameter(Mandatory = $false)]
        [string[]]$OptionalDirs = @()
    )

    $skillDir = Join-Path $BasePath $SkillName
    New-Item -ItemType Directory -Path $skillDir -Force | Out-Null

    if (-not $NoSkillMd) {
        $skillMdPath = Join-Path $skillDir 'SKILL.md'
        if ($FrontmatterContent) {
            Set-Content -Path $skillMdPath -Value $FrontmatterContent
        }
        else {
            Set-Content -Path $skillMdPath -Value '# Test Skill'
        }
    }

    if ($WithScriptsDir) {
        $scriptsDir = Join-Path $skillDir 'scripts'
        New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
        Set-Content -Path (Join-Path $scriptsDir 'test.sh') -Value '#!/bin/bash'
    }

    if ($WithEmptyScriptsDir) {
        New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
    }

    if ($WithUnrecognizedDir) {
        New-Item -ItemType Directory -Path (Join-Path $skillDir 'random-dir') -Force | Out-Null
    }

    if ($WithPyprojectToml) {
        Set-Content -Path (Join-Path $skillDir 'pyproject.toml') -Value @"
[project]
name = "test-python-skill"
version = "0.0.0"
requires-python = ">=3.11"

[dependency-groups]
dev = ["ruff", "pytest"]

[tool.ruff]
line-length = 88
target-version = "py311"

[tool.ruff.lint]
select = ["E", "F", "I", "W"]
"@
        if (-not $WithoutUvLock) {
            Set-Content -Path (Join-Path $skillDir 'uv.lock') -Value 'version = 1'
        }
    }

    if ($WithPythonScripts) {
        $scriptsDir = Join-Path $skillDir 'scripts'
        New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
        Set-Content -Path (Join-Path $scriptsDir 'main.py') -Value '# Python script'
    }

    if ($WithPythonPackageDir) {
        $pkgDir = Join-Path $skillDir $WithPythonPackageDir
        New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null
        Set-Content -Path (Join-Path $pkgDir '__init__.py') -Value '# Package init'
    }

    foreach ($dir in $OptionalDirs) {
        New-Item -ItemType Directory -Path (Join-Path $skillDir $dir) -Force | Out-Null
    }

    return (Get-Item -LiteralPath $skillDir)
}

Export-ModuleMember -Function @(
    'New-SkillDirectoryFixture'
)
