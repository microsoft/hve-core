#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Decides whether an OSV-Scanner lockfile scan clears the repository for dependency installs.
.DESCRIPTION
    Reads the JSON document written by `osv-scanner scan source --format json` and the
    scanner's exit code. The run fails when:

      * the scanner exited with a code other than 0 (clean) or 1 (findings),
      * the result file is missing, empty, not JSON, or has no results array,
      * any advisory identifier or alias starts with MAL- (a malicious package), or
      * exit code 1 reports findings but the document lists no advisories.

    Malicious-package decisions come from the JSON. Ordinary vulnerabilities pass,
    because their existing owners track them.
.PARAMETER ResultPath
    Path to the JSON document written by OSV-Scanner. Defaults to 'logs/osv-results.json'.
.PARAMETER ScannerExitCode
    Exit code returned by the OSV-Scanner process. Defaults to -1, which fails the gate
    so that a missing value never passes.
.EXAMPLE
    ./scripts/security/Test-OsvLockfileGate.ps1 -ResultPath logs/osv-results.json -ScannerExitCode 1
.NOTES
    Invoked by the osv-lockfile-gate job in .github/workflows/pr-validation.yml.
.LINK
    https://github.com/microsoft/hve-core
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$ResultPath = 'logs/osv-results.json',

    [Parameter(Mandatory = $false)]
    [int]$ScannerExitCode = -1
)

$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force

#region Functions

function New-OsvLockfileGateVerdict {
    <#
    .SYNOPSIS
        Creates the verdict object returned by Test-OsvLockfileGate.
    .PARAMETER Passed
        Whether the scan clears the lockfiles.
    .PARAMETER Reason
        Human-readable explanation of the verdict.
    .PARAMETER MalwareIdentifiers
        Unique MAL- identifiers found in the document.
    .PARAMETER AdvisoryCount
        Number of advisory identifiers found in the document.
    .OUTPUTS
        [pscustomobject] with Passed, Reason, MalwareIdentifiers, and AdvisoryCount properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Passed = $false,

        [Parameter(Mandatory = $true)]
        [string]$Reason,

        [Parameter(Mandatory = $false)]
        [string[]]$MalwareIdentifiers = @(),

        [Parameter(Mandatory = $false)]
        [int]$AdvisoryCount = 0
    )

    return [pscustomobject]@{
        Passed             = $Passed
        Reason             = $Reason
        MalwareIdentifiers = $MalwareIdentifiers
        AdvisoryCount      = $AdvisoryCount
    }
}

function Add-OsvIdentifierEntry {
    <#
    .SYNOPSIS
        Collects advisory identifiers from a parsed OSV-Scanner JSON node.
    .DESCRIPTION
        Records each `id` string and each string in an `aliases` or `ids` array. Every
        entry keeps the source path and package of the enclosing result.
    .PARAMETER Node
        Parsed JSON value: a dictionary, an array, or a scalar.
    .PARAMETER Entries
        List that receives the collected entries.
    .PARAMETER Source
        Source path inherited from the enclosing result.
    .PARAMETER Package
        Package name and version inherited from the enclosing package.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [object]$Node,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[pscustomobject]]$Entries,

        [Parameter(Mandatory = $false)]
        [string]$Source = '',

        [Parameter(Mandatory = $false)]
        [string]$Package = ''
    )

    if ($Node -is [System.Collections.IDictionary]) {
        if ($Node['source'] -is [System.Collections.IDictionary] -and $Node['source']['path']) {
            $Source = [string]$Node['source']['path']
        }
        if ($Node['package'] -is [System.Collections.IDictionary] -and $Node['package']['name']) {
            $Package = '{0}@{1}' -f $Node['package']['name'], $Node['package']['version']
        }

        foreach ($key in @($Node.Keys)) {
            $value = $Node[$key]
            if ($key -ceq 'id' -and $value -is [string]) {
                $Entries.Add([pscustomobject]@{ Kind = 'id'; Identifier = $value; Source = $Source; Package = $Package })
            }
            elseif ($key -cin @('aliases', 'ids') -and $value -is [System.Collections.IEnumerable] -and $value -isnot [string]) {
                foreach ($item in $value) {
                    if ($item -is [string]) {
                        $Entries.Add([pscustomobject]@{ Kind = $key; Identifier = $item; Source = $Source; Package = $Package })
                    }
                }
            }
            else {
                Add-OsvIdentifierEntry -Node $value -Entries $Entries -Source $Source -Package $Package
            }
        }
    }
    elseif ($Node -is [System.Collections.IEnumerable] -and $Node -isnot [string]) {
        foreach ($item in $Node) {
            Add-OsvIdentifierEntry -Node $item -Entries $Entries -Source $Source -Package $Package
        }
    }
}

function Test-OsvLockfileGate {
    <#
    .SYNOPSIS
        Decides whether an OSV-Scanner run clears the repository's lockfiles.
    .DESCRIPTION
        Fails closed on any scanner error, on output that cannot be read as a results
        document, and on any MAL- identifier or alias. An exit code of 0 or 1 only shows
        that the scan completed; the malicious-package decision comes from the JSON.
    .PARAMETER ResultPath
        Path to the JSON document written by OSV-Scanner.
    .PARAMETER ScannerExitCode
        Exit code returned by the OSV-Scanner process.
    .OUTPUTS
        [pscustomobject] with Passed, Reason, MalwareIdentifiers, and AdvisoryCount properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ResultPath,

        [Parameter(Mandatory = $true)]
        [int]$ScannerExitCode
    )

    if ($ScannerExitCode -notin 0, 1) {
        return New-OsvLockfileGateVerdict -Reason "OSV-Scanner exited with code $ScannerExitCode. Only 0 (clean) and 1 (findings) mean the scan completed."
    }
    if (-not (Test-Path -LiteralPath $ResultPath -PathType Leaf)) {
        return New-OsvLockfileGateVerdict -Reason 'OSV-Scanner wrote no result file.'
    }

    $text = Get-Content -LiteralPath $ResultPath -Raw
    if ([string]::IsNullOrWhiteSpace($text)) {
        return New-OsvLockfileGateVerdict -Reason 'The OSV-Scanner result file is empty.'
    }

    try {
        $document = $text | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    }
    catch {
        return New-OsvLockfileGateVerdict -Reason "The OSV-Scanner result is not valid JSON: $($_.Exception.Message)"
    }
    if ($document -isnot [System.Collections.IDictionary] -or
        $document['results'] -isnot [System.Collections.IEnumerable] -or
        $document['results'] -is [string]) {
        return New-OsvLockfileGateVerdict -Reason 'The OSV-Scanner result has no results array.'
    }

    $entries = [System.Collections.Generic.List[pscustomobject]]::new()
    Add-OsvIdentifierEntry -Node $document -Entries $entries

    $malware = @($entries | Where-Object { $_.Identifier -like 'MAL-*' })
    if ($malware.Count -gt 0) {
        $details = @($malware | ForEach-Object {
                $location = (@($_.Package, $_.Source) | Where-Object { $_ }) -join ' in '
                "$($_.Identifier) ($location)"
            } | Sort-Object -Unique)
        return New-OsvLockfileGateVerdict `
            -Reason ('Malicious-package advisory found: ' + ($details -join '; ')) `
            -MalwareIdentifiers @($malware.Identifier | Sort-Object -Unique)
    }

    $advisoryCount = @($entries | Where-Object { $_.Kind -eq 'id' }).Count
    if ($ScannerExitCode -eq 1 -and $advisoryCount -eq 0) {
        return New-OsvLockfileGateVerdict -Reason 'OSV-Scanner reported findings (exit 1) but its result lists no advisories.'
    }

    return New-OsvLockfileGateVerdict -Passed $true `
        -Reason "No malicious-package advisories. $advisoryCount advisory entries remain with their existing owners." `
        -AdvisoryCount $advisoryCount
}

#endregion Functions

#region Main Execution

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $verdict = Test-OsvLockfileGate -ResultPath $ResultPath -ScannerExitCode $ScannerExitCode
        if ($verdict.Passed) {
            Write-Host "✅ $($verdict.Reason)" -ForegroundColor Green
            exit 0
        }

        Write-CIAnnotation -Level 'Error' -Message $verdict.Reason
        Write-Host "❌ $($verdict.Reason)" -ForegroundColor Red
        exit 1
    }
    catch {
        Write-CIAnnotation -Level 'Error' -Message "OSV lockfile gate failed: $($_.Exception.Message)"
        exit 1
    }
}

#endregion Main Execution
