#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Installs PowerShell modules declared in ps-module-versions.json with retry.
.DESCRIPTION
    Reads the pinned module manifest and installs each module at the declared
    version. Modules already present at the correct version are skipped unless
    -Force is specified. Transient PSGallery failures during repository
    registration and installation are retried with exponential backoff. If
    PowerShellGet's default registration returns without making PSGallery
    visible, installation uses a temporary repository at the canonical
    endpoint and removes it afterward.

    Every installed copy of a pinned version is checked against the SHA-256 content hash recorded for it
    in the manifest, whether the copy was just installed or was already present, for example when it was
    restored from a cache. A missing or malformed recorded hash stops the run before anything is installed,
    and a mismatch stops the run before the module is imported. See Get-PSModuleHash.ps1 for the hash method.

    Colocation rationale: this script lives in scripts/security/ because it
    consumes ps-module-versions.json (the pinned-version manifest that the
    security scanners enforce) and its correct operation is a supply-chain
    security concern.
.PARAMETER ConfigPath
    Path to the JSON version manifest. Defaults to
    scripts/security/ps-module-versions.json resolved relative to the
    repository root. Overridable via PS_MODULE_CONFIG_PATH env var.
.PARAMETER Scope
    Install-Module scope (CurrentUser or AllUsers). Defaults to CurrentUser.
    Overridable via PS_MODULE_SCOPE env var.
.PARAMETER Repository
    PowerShell repository name. Defaults to PSGallery.
.PARAMETER Module
    Names of pinned modules to install, matched case-insensitively against the
    manifest. Defaults to every pinned module. A name the manifest does not pin
    is an error.
.PARAMETER Import
    Import each module into the current session after installation.
.PARAMETER Force
    Re-install modules even when the correct version is already present.
.PARAMETER MaxAttempts
    Maximum retry attempts per module. Defaults to 3.
.PARAMETER BaseDelaySeconds
    Initial backoff delay in seconds; doubles each retry. Defaults to 10.
.EXAMPLE
    ./scripts/security/Install-PSModules.ps1
    Installs all pinned modules for the current user.
.EXAMPLE
    ./scripts/security/Install-PSModules.ps1 -Import
    Installs and imports all pinned modules.
.EXAMPLE
    ./scripts/security/Install-PSModules.ps1 -Scope AllUsers -Import
    Installs system-wide and imports (requires elevation on Linux/macOS).
.EXAMPLE
    ./scripts/security/Install-PSModules.ps1 -Module PowerShell-Yaml
    Installs only the pinned PowerShell-Yaml module for the current user.
.NOTES
    Called by: .github/actions/setup-ps-modules/action.yml
    Called by: .devcontainer/scripts/on-create.sh
    Called by: .github/workflows/copilot-setup-steps.yml
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $false)]
    [ValidateSet('CurrentUser', 'AllUsers')]
    [string]$Scope,

    [Parameter(Mandatory = $false)]
    [string]$Repository = 'PSGallery',

    [Parameter(Mandatory = $false)]
    [string[]]$Module,

    [Parameter(Mandatory = $false)]
    [switch]$Import,

    [Parameter(Mandatory = $false)]
    [switch]$Force,

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 10)]
    [int]$MaxAttempts = 3,

    [Parameter(Mandatory = $false)]
    [ValidateRange(1, 120)]
    [int]$BaseDelaySeconds = 10
)

$ErrorActionPreference = 'Stop'
$PSGallerySourceUri = 'https://www.powershellgallery.com/api/v2'

Import-Module (Join-Path $PSScriptRoot 'Modules/PSModuleHash.psm1') -Force

#region Functions

function Resolve-ConfigPath {
    <#
    .SYNOPSIS
        Resolves the module manifest path from parameter, env var, or default.
    .OUTPUTS
        [string] Absolute path to the config file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Explicit
    )

    if ($Explicit) { return $Explicit }
    if ($env:PS_MODULE_CONFIG_PATH) { return $env:PS_MODULE_CONFIG_PATH }

    $repoRoot = git rev-parse --show-toplevel 2>$null
    if (-not $repoRoot) { $repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent }
    return Join-Path $repoRoot 'scripts/security/ps-module-versions.json'
}

function Resolve-Scope {
    <#
    .SYNOPSIS
        Resolves the install scope from parameter, env var, or default.
    .OUTPUTS
        [string] CurrentUser or AllUsers.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Explicit
    )

    if ($Explicit) { return $Explicit }
    if ($env:PS_MODULE_SCOPE) { return $env:PS_MODULE_SCOPE }
    return 'CurrentUser'
}

function Test-ModulePresent {
    <#
    .SYNOPSIS
        Checks whether a module at the required version is already available.
    .OUTPUTS
        [bool] True if the module is present at the specified version.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    $installed = Get-Module -Name $Name -ListAvailable -ErrorAction SilentlyContinue |
        Where-Object { $_.Version -eq [version]$Version }
    return [bool]$installed
}

function Get-InstalledModuleBase {
    <#
    .SYNOPSIS
        Lists the install directory of every installed copy of a module version.
    .OUTPUTS
        [string[]] Module version directories.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version
    )

    return @(Get-Module -Name $Name -ListAvailable -ErrorAction SilentlyContinue |
            Where-Object { $_.Version -eq [version]$Version } |
            ForEach-Object { $_.ModuleBase })
}

function Resolve-RecordedHash {
    <#
    .SYNOPSIS
        Returns the SHA-256 content hash recorded for a pinned module version.
    .DESCRIPTION
        Fails when the manifest entry has no hash or the value is not 64 lowercase hexadecimal characters.
    .OUTPUTS
        [string] Recorded hash.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version,

        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Sha256,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath
    )

    if ($Sha256 -cnotmatch '^[0-9a-f]{64}$') {
        throw "No valid SHA-256 is recorded for $Name $Version in ${ConfigPath}. Record the value that Get-PSModuleHash.ps1 -Generate reports for a reviewed version."
    }
    return $Sha256
}

function Assert-InstalledModuleHash {
    <#
    .SYNOPSIS
        Verifies that every installed copy of a pinned module version matches its recorded content hash.
    .DESCRIPTION
        Checks each copy, not only the one PowerShell would load first. A missing copy or a mismatch throws.
        In GitHub Actions, a mismatch also emits an error annotation.
    .OUTPUTS
        [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ExpectedHash
    )

    $moduleBases = @(Get-InstalledModuleBase -Name $Name -Version $Version)
    if ($moduleBases.Count -eq 0) {
        throw "No installed copy of $Name $Version was found to verify."
    }
    foreach ($moduleBase in $moduleBases) {
        $actualHash = Get-PSModuleContentHash -Path $moduleBase
        if ($actualHash -cne $ExpectedHash) {
            $message = "Content hash mismatch for $Name $Version at ${moduleBase}: recorded $ExpectedHash, found $actualHash. " +
                "Uninstall that version (Uninstall-Module -Name $Name -RequiredVersion $Version) and rerun the installer."
            if ($env:GITHUB_ACTIONS -eq 'true') {
                Write-Host "::error::$message"
            }
            throw $message
        }
    }
    Write-Host "🔒 Verified $Name $Version content hash" -ForegroundColor DarkCyan
}

function Register-DefaultPSGallery {
    <#
    .SYNOPSIS
        Registers PowerShellGet's default PSGallery repository.
    .OUTPUTS
        [bool] True when PSGallery is discoverable after registration.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $null = Register-PSRepository -Default -ErrorAction Stop
    return [bool](Get-PSRepository -Name 'PSGallery' -ErrorAction SilentlyContinue)
}

function Initialize-Repository {
    <#
    .SYNOPSIS
        Initializes the requested repository before installation.
    .OUTPUTS
        [string] Repository name to use for installation.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    $repo = Get-PSRepository -Name $Name -ErrorAction SilentlyContinue
    if ($repo) {
        return $Name
    }

    if ($Name -ne 'PSGallery') {
        return $Name
    }

    if (Register-DefaultPSGallery) {
        Write-Host "📦 Registered repository $Name" -ForegroundColor DarkCyan
        return $Name
    }

    $temporaryName = "HVEPSGallery-$PID-$([guid]::NewGuid().ToString('N'))"
    $null = Register-PSRepository -Name $temporaryName -SourceLocation $PSGallerySourceUri `
        -InstallationPolicy Untrusted -ErrorAction Stop
    Write-Host "📦 Registered temporary repository $temporaryName" -ForegroundColor DarkCyan
    return $temporaryName
}

function Install-SingleModule {
    <#
    .SYNOPSIS
        Installs a single module with exponential-backoff retry.
    .OUTPUTS
        [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Scope,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [int]$MaxAttempts,

        [Parameter(Mandatory = $true)]
        [int]$BaseDelaySeconds
    )

    $isCI = $env:GITHUB_ACTIONS -eq 'true'

    $resolvedRepository = $null
    $installError = $null

    try {
        for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
            try {
                # Registration pings PSGallery; resolve once so retries never add a second temporary repository.
                if (-not $resolvedRepository) {
                    $resolvedRepository = Initialize-Repository -Name $Repository
                }
                # -Force suppresses the prompt for the temporary Untrusted source;
                # RequiredVersion and the canonical source remain fixed.
                Install-Module -Name $Name -RequiredVersion $Version -Force -Scope $Scope -Repository $resolvedRepository -ErrorAction Stop
                Write-Host "✅ Installed $Name $Version (attempt $attempt)" -ForegroundColor Green
                return
            }
            catch {
                if ($attempt -eq $MaxAttempts) {
                    $msg = "Failed to install $Name $Version after $MaxAttempts attempts: $($_.Exception.Message)"
                    if ($isCI) {
                        Write-Host "::error::$msg"
                    }
                    throw $msg
                }
                $delay = $BaseDelaySeconds * [math]::Pow(2, $attempt - 1)
                $warnMsg = "Attempt $attempt/$MaxAttempts failed for ${Name}: $($_.Exception.Message). Retrying in ${delay}s..."
                if ($isCI) {
                    Write-Host "::warning::$warnMsg"
                }
                Write-Host "⚠️  $warnMsg" -ForegroundColor Yellow
                Start-Sleep -Seconds $delay
            }
        }
    }
    catch {
        $installError = $_
    }
    finally {
        if ($resolvedRepository -and $resolvedRepository -ne $Repository) {
            try {
                $null = Unregister-PSRepository -Name $resolvedRepository -ErrorAction Stop
                Write-Host "🧹 Removed temporary repository $resolvedRepository" -ForegroundColor DarkCyan
            }
            catch {
                $cleanupMessage = "Failed to remove temporary repository ${resolvedRepository}: $($_.Exception.Message)"
                if ($null -eq $installError) {
                    throw $cleanupMessage
                }
                if ($isCI) {
                    Write-Host "::warning::$cleanupMessage"
                }
                Write-Warning $cleanupMessage
            }
        }
    }

    if ($null -ne $installError) {
        throw $installError
    }
}

function Invoke-PSModuleInstall {
    <#
    .SYNOPSIS
        Orchestrates module installation from a JSON config file.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ConfigPath,

        [Parameter()]
        [string]$Scope = 'CurrentUser',

        [Parameter()]
        [string]$Repository = 'PSGallery',

        [Parameter()]
        [string[]]$Module,

        [Parameter()]
        [switch]$Import,

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [int]$MaxAttempts = 3,

        [Parameter()]
        [int]$BaseDelaySeconds = 10
    )

    $resolvedConfig = Resolve-ConfigPath -Explicit $ConfigPath
    $resolvedScope = Resolve-Scope -Explicit $Scope

    if (-not (Test-Path $resolvedConfig)) {
        throw "Config file not found: $resolvedConfig"
    }

    $config = Get-Content -Raw $resolvedConfig | ConvertFrom-Json
    $modules = @($config.modules.PSObject.Properties)
    if ($Module) {
        $pinnedNames = @($modules | ForEach-Object Name)
        $unpinned = @($Module | Where-Object { $_ -notin $pinnedNames })
        if ($unpinned.Count -gt 0) {
            throw "Module(s) not pinned in ${resolvedConfig}: $($unpinned -join ', ')"
        }
        $modules = @($modules | Where-Object { $_.Name -in $Module })
    }
    $totalCount = $modules.Count
    $installedCount = 0
    $skippedCount = 0

    # Resolve every recorded hash before installing anything, so a missing hash fails the run early.
    $recordedHashes = @{}
    foreach ($prop in $modules) {
        $recordedHashes[$prop.Name] = Resolve-RecordedHash -Name $prop.Name -Version $prop.Value.version `
            -Sha256 $prop.Value.sha256 -ConfigPath $resolvedConfig
    }

    Write-Host "Installing $totalCount module(s) from $resolvedConfig (scope: $resolvedScope)" -ForegroundColor Cyan

    foreach ($prop in $modules) {
        $name = $prop.Name
        $version = $prop.Value.version

        if (-not $Force -and (Test-ModulePresent -Name $name -Version $version)) {
            Assert-InstalledModuleHash -Name $name -Version $version -ExpectedHash $recordedHashes[$name]
            Write-Host "⏭️  $name $version already installed and verified, skipping" -ForegroundColor DarkGray
            $skippedCount++
        }
        else {
            Install-SingleModule -Name $name -Version $version -Scope $resolvedScope `
                -Repository $Repository -MaxAttempts $MaxAttempts -BaseDelaySeconds $BaseDelaySeconds
            Assert-InstalledModuleHash -Name $name -Version $version -ExpectedHash $recordedHashes[$name]
            $installedCount++
        }

        if ($Import) {
            Import-Module -Name $name -RequiredVersion $version -Force -ErrorAction Stop
            Write-Host "📦 Imported $name $version" -ForegroundColor DarkCyan
        }
    }

    Write-Host "✅ Done: $installedCount installed, $skippedCount skipped" -ForegroundColor Green
}

#endregion Functions

#region Main Execution

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $resolvedConfig = Resolve-ConfigPath -Explicit $ConfigPath
        $resolvedScope = Resolve-Scope -Explicit $Scope
        Invoke-PSModuleInstall -ConfigPath $resolvedConfig -Scope $resolvedScope -Repository $Repository `
            -Module $Module -MaxAttempts $MaxAttempts -BaseDelaySeconds $BaseDelaySeconds `
            -Import:$Import -Force:$Force
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Install-PSModules failed: $($_.Exception.Message)"
        exit 1
    }
}

#endregion Main Execution
