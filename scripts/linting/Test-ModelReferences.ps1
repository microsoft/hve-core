#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

#Requires -Version 7.4

<#
.SYNOPSIS
    Validates model references in agent and prompt files against the model catalog.

.DESCRIPTION
    Scans all .agent.md and .prompt.md files for model frontmatter references and
    validates them against scripts/linting/model-catalog.json. Reports unrecognized
    models and models with retiring status.

.PARAMETER OutputPath
    Path for the JSON results file.

.PARAMETER CatalogPath
    Path to the model catalog JSON file.

.EXAMPLE
    ./Test-ModelReferences.ps1

.EXAMPLE
    ./Test-ModelReferences.ps1 -OutputPath logs/model-validation-results.json
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$OutputPath = 'logs/model-validation-results.json',

    [Parameter(Mandatory = $false)]
    [string]$CatalogPath = 'scripts/linting/model-catalog.json'
)

$ErrorActionPreference = 'Stop'

$gitRoot = git rev-parse --show-toplevel 2>$null
$RepoRoot = if ($gitRoot) { $gitRoot } else { (Join-Path $PSScriptRoot '..' '..' | Resolve-Path).Path }

Import-Module powershell-yaml -ErrorAction Stop

#region Functions

function Get-FrontmatterFromFile {
    <#
    .SYNOPSIS
    Extracts YAML frontmatter from a markdown file.

    .PARAMETER FilePath
    Path to the markdown file.

    .OUTPUTS
    [hashtable] Parsed frontmatter or $null if no frontmatter found.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    $content = Get-Content -Path $FilePath -Raw -ErrorAction Stop
    if ($content -match '(?s)^---\r?\n(.*?)\r?\n---(\r?\n|\z)') {
        $yamlBlock = $Matches[1]
        try {
            return ConvertFrom-Yaml -Yaml $yamlBlock
        }
        catch {
            Write-Warning "Failed to parse YAML in $FilePath : $_"
            return $null
        }
    }
    return $null
}

function Get-ModelReferences {
    <#
    .SYNOPSIS
    Extracts model references from frontmatter.

    .PARAMETER Frontmatter
    Parsed frontmatter hashtable.

    .OUTPUTS
    [string[]] Array of model name strings.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Frontmatter
    )

    $modelValue = $Frontmatter['model']
    if ($null -eq $modelValue) {
        return @()
    }

    if ($modelValue -is [System.Collections.IEnumerable] -and $modelValue -isnot [string]) {
        return @($modelValue | ForEach-Object { $_.ToString() })
    }

    return @($modelValue.ToString())
}

function Test-ModelValueIsArray {
    <#
    .SYNOPSIS
    Determines whether a frontmatter model value is an array rather than a scalar string.

    .PARAMETER Frontmatter
    Parsed frontmatter hashtable.

    .OUTPUTS
    [bool] $true when the model property is declared as an array.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Frontmatter
    )

    $modelValue = $Frontmatter['model']
    if ($null -eq $modelValue) {
        return $false
    }

    return ($modelValue -is [System.Collections.IEnumerable] -and $modelValue -isnot [string])
}

#endregion Functions

#region Main

function Invoke-ModelReferenceValidation {
    <#
    .SYNOPSIS
    Runs model reference validation and returns structured results.

    .PARAMETER CatalogPath
    Path to the model catalog JSON file.

    .PARAMETER ScanPath
    Root path to scan for agent and prompt files.

    .OUTPUTS
    [hashtable] Validation results with counts, file results, warnings, and errors.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$CatalogPath,

        [Parameter(Mandatory = $false)]
        [string]$ScanPath = '.github'
    )

    if (-not (Test-Path -Path $CatalogPath)) {
        throw "Model catalog not found at: $CatalogPath"
    }

    $catalog = Get-Content -Path $CatalogPath -Raw | ConvertFrom-Json
    $validModelNames = [System.Collections.Generic.List[string]]::new()
    $retiringModels = [System.Collections.Generic.List[string]]::new()

    # Provider allowlist — controls which providers are permitted in references.
    # To allow additional providers, add them to providerAllowlist in model-catalog.json.
    $providerAllowlist = @()
    if ($catalog.providerAllowlist) {
        $providerAllowlist = @($catalog.providerAllowlist)
    }
    $providerLookup = @{}
    foreach ($m in $catalog.models) {
        $validModelNames.Add($m.name)
        if ($m.status -eq 'retiring') { $retiringModels.Add($m.name) }
        if ($m.provider) { $providerLookup[$m.name] = $m.provider }

        # Accept Copilot App / CLI model IDs alongside VS Code display names
        if ($m.PSObject.Properties['id'] -and -not [string]::IsNullOrWhiteSpace($m.id)) {
            $validModelNames.Add($m.id)
            if ($m.status -eq 'retiring') { $retiringModels.Add($m.id) }
            if ($m.provider) { $providerLookup[$m.id] = $m.provider }
        }
    }

    # Find all agent and prompt files. A skill may vendor its own runtime
    # dependencies, and those packages can ship their own agent and prompt files;
    # those belong to the dependency rather than to this repository.
    $agentFiles = Get-ChildItem -Path $ScanPath -Recurse -Filter '*.agent.md' -ErrorAction SilentlyContinue
    $promptFiles = Get-ChildItem -Path $ScanPath -Recurse -Filter '*.prompt.md' -ErrorAction SilentlyContinue
    $allFiles = @($agentFiles) + @($promptFiles) |
        Where-Object { $null -ne $_ -and $_.FullName -notmatch '[\\/](node_modules|\.venv)[\\/]' }

    $results = @()
    $warnings = @()
    $errors = @()
    $totalReferences = 0
    $validReferences = 0
    $invalidReferences = 0
    $retiringReferences = 0
    $filesWithModels = 0

    foreach ($file in $allFiles) {
        $relativePath = $file.FullName -replace [regex]::Escape($RepoRoot + [System.IO.Path]::DirectorySeparatorChar), ''
        $relativePath = $relativePath.Replace('\', '/')

        $frontmatter = Get-FrontmatterFromFile -FilePath $file.FullName
        if ($null -eq $frontmatter) {
            continue
        }

        $isArrayModelOnAgent = $file.Name -like '*.agent.md' -and (Test-ModelValueIsArray -Frontmatter $frontmatter)
        $models = Get-ModelReferences -Frontmatter $frontmatter
        if ($models.Count -eq 0 -and -not $isArrayModelOnAgent) {
            continue
        }

        $filesWithModels++
        $fileStatus = 'valid'
        $fileModels = @()

        if ($isArrayModelOnAgent) {
            $fileStatus = 'invalid'
            $errors += @{
                file    = $relativePath
                model   = if ($models.Count -gt 0) { $models -join ', ' } else { '[]' }
                message = 'Array-form model is not supported for agent files; the Copilot CLI requires a single scalar string'
            }
            if ($models.Count -eq 0) {
                # Empty array-form model (`model: []`) has no per-model entries to loop over below,
                # so count it here to keep totals consistent with the reported error.
                $totalReferences++
                $invalidReferences++
            }
        }

        foreach ($modelName in $models) {
            $totalReferences++
            $fileModels += $modelName

            if ($isArrayModelOnAgent) {
                $invalidReferences++
            }
            elseif ($modelName -notin $validModelNames) {
                $invalidReferences++
                $fileStatus = 'invalid'
                $errors += @{
                    file    = $relativePath
                    model   = $modelName
                    message = "Unrecognized model: '$modelName' not found in catalog"
                }
            }
            elseif ($modelName -in $retiringModels) {
                $retiringReferences++
                $validReferences++
                if ($fileStatus -ne 'invalid') { $fileStatus = 'warning' }
                $warnings += @{
                    file    = $relativePath
                    model   = $modelName
                    message = "Model '$modelName' is marked as retiring in the catalog"
                }
            }
            elseif ($providerAllowlist.Count -gt 0 -and $providerLookup.ContainsKey($modelName) -and
                    $providerLookup[$modelName] -notin $providerAllowlist) {
                $invalidReferences++
                $fileStatus = 'invalid'
                $provider = $providerLookup[$modelName]
                $errors += @{
                    file    = $relativePath
                    model   = $modelName
                    message = "Provider '$provider' is not in the allowed providers list ($($providerAllowlist -join ', '))"
                }
            }
            else {
                $validReferences++
            }
        }

        $results += @{
            file   = $relativePath
            models = $fileModels
            status = $fileStatus
        }
    }

    return @{
        timestamp           = (Get-Date -Format 'o')
        catalogLastUpdated  = $catalog.lastUpdated
        totalFiles          = $allFiles.Count
        filesWithModels     = $filesWithModels
        totalReferences     = $totalReferences
        validReferences     = $validReferences
        invalidReferences   = $invalidReferences
        retiringReferences  = $retiringReferences
        results             = $results
        warnings            = $warnings
        errors              = $errors
    }
}

function Write-ModelReferenceOutput {
    <#
    .SYNOPSIS
    Writes validation results to a JSON file and outputs a summary.

    .PARAMETER ValidationResult
    Hashtable from Invoke-ModelReferenceValidation.

    .PARAMETER OutputPath
    Path for the JSON results file.

    .OUTPUTS
    [int] Exit code: 1 if invalid references found, 0 otherwise.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$ValidationResult,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath
    )

    # Ensure output directory exists
    $outputDir = Split-Path -Path $OutputPath -Parent
    if ($outputDir -and -not (Test-Path -Path $outputDir)) {
        New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    }

    $ValidationResult | ConvertTo-Json -Depth 5 | Set-Content -Path $OutputPath -Encoding utf8

    # Summary output
    Write-Host "Model Reference Validation Results:" -ForegroundColor Cyan
    Write-Host "  Total files scanned: $($ValidationResult.totalFiles)"
    Write-Host "  Files with model references: $($ValidationResult.filesWithModels)"
    Write-Host "  Total model references: $($ValidationResult.totalReferences)"
    Write-Host "  Valid references: $($ValidationResult.validReferences)" -ForegroundColor Green
    if ($ValidationResult.retiringReferences -gt 0) {
        Write-Host "  Retiring references: $($ValidationResult.retiringReferences)" -ForegroundColor Yellow
    }
    if ($ValidationResult.invalidReferences -gt 0) {
        Write-Host "  Invalid references: $($ValidationResult.invalidReferences)" -ForegroundColor Red
        foreach ($err in $ValidationResult.errors) {
            Write-Host "    ERROR: $($err.file) - $($err.message)" -ForegroundColor Red
        }
    }
    foreach ($warn in $ValidationResult.warnings) {
        Write-Host "    WARNING: $($warn.file) - $($warn.message)" -ForegroundColor Yellow
    }

    Write-Host "`nResults written to: $OutputPath"

    if ($ValidationResult.invalidReferences -gt 0) {
        return 1
    }
    return 0
}

# Only run main logic when executed directly (not dot-sourced for testing)
if ($MyInvocation.InvocationName -ne '.') {
    # Validate catalog exists
    if (-not (Test-Path -Path $CatalogPath)) {
        Write-Error "Model catalog not found at: $CatalogPath"
        exit 1
    }

    $output = Invoke-ModelReferenceValidation -CatalogPath $CatalogPath
    $exitCode = Write-ModelReferenceOutput -ValidationResult $output -OutputPath $OutputPath
    exit $exitCode
}

#endregion Main
