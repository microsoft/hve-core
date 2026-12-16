# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# PSModuleHash.psm1
#
# Purpose: Computes content hashes for installed PowerShell module versions and generates
#          the recorded hashes for pinned modules. Install-PSModules.ps1 verifies installed
#          copies with it, and Get-PSModuleHash.ps1 exposes it on the command line.
# Author: HVE Core Team

#Requires -Version 7.4

# PowerShellGet writes these files into a module version directory at install time,
# so two installs of the same package differ only in them.
$script:InstallTimeFiles = @('PSGetModuleInfo.xml')

function Get-PSModuleContentHash {
    <#
    .SYNOPSIS
        Computes the content hash of one installed module version directory.
    .DESCRIPTION
        Hashes the files under the directory. Each file is keyed by its path relative to the
        directory, with forward slashes, and the keys are sorted ordinally. The hash is the
        SHA-256 of one "path:sha256" line per file, each terminated by LF. Install-time files
        are excluded. A directory that is itself a link, contains a link, or holds no hashable
        files is rejected.
    .PARAMETER Path
        Module version directory to hash.
    .OUTPUTS
        [string] Lowercase hexadecimal SHA-256 content hash.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Module directory not found: $Path"
    }
    $rootItem = Get-Item -LiteralPath $Path -Force
    if ($rootItem.LinkType) {
        throw "Module directory is a link, which cannot be hashed: $Path"
    }
    $root = $rootItem.FullName

    $items = @(Get-ChildItem -LiteralPath $root -Recurse -Force)
    $links = @($items | Where-Object { $_.LinkType })
    if ($links.Count -gt 0) {
        throw "Module directory contains a link, which cannot be hashed: $($links[0].FullName)"
    }

    $filesByPath = [System.Collections.Generic.SortedDictionary[string, string]]::new([System.StringComparer]::Ordinal)
    foreach ($file in @($items | Where-Object { -not $_.PSIsContainer })) {
        $relativePath = [System.IO.Path]::GetRelativePath($root, $file.FullName).Replace('\', '/')
        if ($relativePath -cnotin $script:InstallTimeFiles) {
            $filesByPath.Add($relativePath, $file.FullName)
        }
    }
    if ($filesByPath.Count -eq 0) {
        throw "Module directory contains no hashable files: $root"
    }

    $manifest = [System.Text.StringBuilder]::new()
    foreach ($relativePath in $filesByPath.Keys) {
        $fileHash = [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.IO.File]::ReadAllBytes($filesByPath[$relativePath]))).ToLowerInvariant()
        [void]$manifest.Append($relativePath).Append(':').Append($fileHash).Append("`n")
    }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($manifest.ToString())
    return [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
}

function Invoke-PSModuleHashGeneration {
    <#
    .SYNOPSIS
        Saves each selected pinned module from a repository and returns its content hash.
    .DESCRIPTION
        Save-Module extracts each package into its own folder and leaves the installed module set
        unchanged. The extracted version directory is hashed with Get-PSModuleContentHash, the same
        function the installer uses to verify installed copies.
    .PARAMETER ConfigPath
        Pinned module manifest.
    .PARAMETER Module
        Pinned module names to generate. Defaults to every pinned module. A name the manifest does
        not pin is an error.
    .PARAMETER Repository
        Repository to save from. Registers PSGallery when it is missing and requested.
    .PARAMETER WorkingDirectory
        Folder that receives the saved packages.
    .OUTPUTS
        [pscustomobject] Name, Version, and Sha256 for each generated module.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath,

        [Parameter(Mandatory = $false)]
        [string[]]$Module,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$WorkingDirectory
    )

    $config = Get-Content -Raw -LiteralPath $ConfigPath | ConvertFrom-Json
    $pins = @($config.modules.PSObject.Properties)
    if ($Module) {
        $pinnedNames = @($pins | ForEach-Object Name)
        $unpinned = @($Module | Where-Object { $_ -notin $pinnedNames })
        if ($unpinned.Count -gt 0) {
            throw "Module(s) not pinned in ${ConfigPath}: $($unpinned -join ', ')"
        }
        $pins = @($pins | Where-Object { $_.Name -in $Module })
    }

    if ($Repository -eq 'PSGallery' -and -not (Get-PSRepository -Name PSGallery -ErrorAction SilentlyContinue)) {
        $null = Register-PSRepository -Default -ErrorAction Stop
    }

    foreach ($pin in $pins) {
        $version = [string]$pin.Value.version
        $saveRoot = Join-Path $WorkingDirectory $pin.Name
        New-Item -ItemType Directory -Force -Path $saveRoot | Out-Null
        Save-Module -Name $pin.Name -RequiredVersion $version -Path $saveRoot -Repository $Repository -Force -ErrorAction Stop

        $moduleFolders = @(Get-ChildItem -LiteralPath $saveRoot -Directory)
        if ($moduleFolders.Count -ne 1) {
            throw "Save-Module produced $($moduleFolders.Count) folder(s) for $($pin.Name); expected one."
        }
        [pscustomobject]@{
            Name    = $pin.Name
            Version = $version
            Sha256  = Get-PSModuleContentHash -Path (Join-Path $moduleFolders[0].FullName $version)
        }
    }
}

Export-ModuleMember -Function @(
    'Get-PSModuleContentHash'
    'Invoke-PSModuleHashGeneration'
)
