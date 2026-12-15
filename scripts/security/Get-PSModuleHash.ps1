#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Computes the content hash of an installed PowerShell module version, or generates recorded hashes for pinned modules.
.DESCRIPTION
    The content hash is the value Install-PSModules.ps1 checks against the sha256 recorded for each
    pinned module in ps-module-versions.json. The hash is computed by Modules/PSModuleHash.psm1:

    1. List every file under the module version directory, except the root-level PSGetModuleInfo.xml,
       which PowerShellGet writes at install time.
    2. Key each file by its path relative to the directory, using forward slashes. Sort the keys ordinally.
    3. For each file in that order, write one "<path>:<sha256 of the file>" line terminated by LF.
    4. The content hash is the SHA-256 of those UTF-8 lines.

    A directory that contains links is rejected, because a link resolves outside the tree and can differ
    between platforms.

    With -Generate, the script saves each pinned module with Save-Module into a clean folder and prints the
    content hash of the extracted version directory. Copy the values into ps-module-versions.json after
    reviewing the version change.
.PARAMETER Path
    Module version directory to hash, such as the ModuleBase of an installed module.
.PARAMETER Generate
    Save the pinned modules from the repository and output their recorded content hashes.
.PARAMETER ConfigPath
    Pinned module manifest read by -Generate. Defaults to ps-module-versions.json beside this script.
.PARAMETER Module
    Pinned module names to generate. Defaults to every pinned module. A name the manifest does not pin is an error.
.PARAMETER Repository
    Repository that -Generate saves from. Defaults to PSGallery.
.PARAMETER WorkingDirectory
    Folder that -Generate saves packages into. Defaults to a new folder in the system temporary directory,
    which is removed afterward.
.EXAMPLE
    ./scripts/security/Get-PSModuleHash.ps1 -Path (Get-Module -Name Pester -ListAvailable | Select-Object -First 1).ModuleBase
    Prints the content hash of the newest installed Pester version.
.EXAMPLE
    ./scripts/security/Get-PSModuleHash.ps1 -Generate -WorkingDirectory logs/psmodule-hash
    Saves every pinned module into the working directory and prints its recorded hash.
.NOTES
    Shares its hash functions with scripts/security/Install-PSModules.ps1 through Modules/PSModuleHash.psm1.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Path,

    [Parameter(Mandatory = $false)]
    [switch]$Generate,

    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [string[]]$Module,

    [Parameter(Mandatory = $false)]
    [string]$Repository = 'PSGallery',

    [Parameter(Mandatory = $false)]
    [string]$WorkingDirectory
)

$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Modules/PSModuleHash.psm1') -Force

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if ($Generate -and $Path) {
            throw 'Specify either -Path or -Generate, not both.'
        }
        if (-not $Generate) {
            if (-not $Path) {
                throw 'Specify -Path <module version directory> or -Generate.'
            }
            Get-PSModuleContentHash -Path $Path
            exit 0
        }

        $resolvedConfig = if ($ConfigPath) { $ConfigPath } else { Join-Path $PSScriptRoot 'ps-module-versions.json' }
        $ownsWorkingDirectory = -not $WorkingDirectory
        $workingPath = if ($WorkingDirectory) {
            $WorkingDirectory
        }
        else {
            Join-Path ([System.IO.Path]::GetTempPath()) "ps-module-hash-$([guid]::NewGuid().ToString('N'))"
        }
        New-Item -ItemType Directory -Force -Path $workingPath | Out-Null
        try {
            Invoke-PSModuleHashGeneration -ConfigPath $resolvedConfig -Module $Module `
                -Repository $Repository -WorkingDirectory $workingPath
        }
        finally {
            if ($ownsWorkingDirectory) {
                Remove-Item -LiteralPath $workingPath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Get-PSModuleHash failed: $($_.Exception.Message)"
        exit 1
    }
}
