# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
# TtsVoiceoverHelpers.psm1
# Purpose: Shared helper functions for tts-voiceover skill PowerShell wrappers.
#Requires -Version 7.4

function Test-UvAvailability {
    <#
    .SYNOPSIS
        Verifies uv is available on PATH.
    .OUTPUTS
        [string] The resolved uv command path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $resolved = Get-Command 'uv' -ErrorAction SilentlyContinue
    if ($resolved) {
        return $resolved.Source
    }
    throw 'uv is required but was not found on PATH. Install a checksum-verified release: winget install --id astral-sh.uv -e, brew install uv, or an archive from https://github.com/astral-sh/uv/releases checked against its .sha256 file.'
}

function Initialize-PythonEnvironment {
    <#
    .SYNOPSIS
        Syncs the Python virtual environment and dependencies via uv.
    .PARAMETER SkillRoot
        Root directory of the skill containing pyproject.toml.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SkillRoot
    )

    Write-Host 'Syncing Python environment via uv...'
    & uv sync --locked --project "$SkillRoot"
    if ($LASTEXITCODE -ne 0) {
        throw 'Failed to sync Python environment via uv.'
    }
    Write-Host 'Environment synchronized.'
}

function Get-VenvPythonPath {
    <#
    .SYNOPSIS
        Returns the path to the venv Python executable.
    .PARAMETER VenvDir
        Path to the .venv directory.
    .OUTPUTS
        [string] Absolute path to the venv python binary.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$VenvDir
    )

    if ($IsWindows) {
        return Join-Path $VenvDir 'Scripts/python.exe'
    }
    return Join-Path $VenvDir 'bin/python'
}

Export-ModuleMember -Function @(
    'Test-UvAvailability'
    'Initialize-PythonEnvironment'
    'Get-VenvPythonPath'
)
