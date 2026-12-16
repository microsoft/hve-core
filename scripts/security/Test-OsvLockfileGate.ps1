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
        $options = [System.Text.Json.JsonDocumentOptions]::new()
        $options.AllowTrailingCommas = $false
        $options.CommentHandling = [System.Text.Json.JsonCommentHandling]::Disallow
        $jsonDocument = [System.Text.Json.JsonDocument]::Parse($text, $options)
        $jsonDocument.Dispose()
        $document = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate -ErrorAction Stop
    }
    catch {
        return New-OsvLockfileGateVerdict -Reason "The OSV-Scanner result is not valid JSON: $($_.Exception.Message)"
    }
    if ($document -isnot [System.Collections.IDictionary]) {
        return New-OsvLockfileGateVerdict -Reason 'The OSV-Scanner result root must be a JSON object.'
    }
    if (-not $document.ContainsKey('results') -or $document['results'] -isnot [System.Array]) {
        return New-OsvLockfileGateVerdict -Reason 'The OSV-Scanner result must contain a results array.'
    }

    $entries = [System.Collections.Generic.List[pscustomobject]]::new()
    $referencedIdentifiers = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $advisoryCount = 0

    for ($resultIndex = 0; $resultIndex -lt $document['results'].Count; $resultIndex++) {
        $result = $document['results'][$resultIndex]
        if ($result -isnot [System.Collections.IDictionary]) {
            return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex must be an object."
        }
        if (-not $result.ContainsKey('packages') -or $result['packages'] -isnot [System.Array]) {
            return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex must contain a packages array."
        }

        $sourcePath = if ($result['source'] -is [System.Collections.IDictionary] -and
            $result['source']['path'] -is [string]) {
            $result['source']['path']
        }
        else {
            ''
        }

        for ($packageIndex = 0; $packageIndex -lt $result['packages'].Count; $packageIndex++) {
            $package = $result['packages'][$packageIndex]
            if ($package -isnot [System.Collections.IDictionary]) {
                return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex must be an object."
            }
            if ($package.ContainsKey('vulnerabilities') -and $package['vulnerabilities'] -isnot [System.Array]) {
                return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex vulnerabilities must be an array."
            }
            if ($package.ContainsKey('groups') -and $package['groups'] -isnot [System.Array]) {
                return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex groups must be an array."
            }

            $packageIdentity = $package['package']
            if ($package.ContainsKey('package')) {
                if ($packageIdentity -isnot [System.Collections.IDictionary]) {
                    return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex package identity must be an object."
                }
                foreach ($field in @('name', 'ecosystem', 'purl', 'version')) {
                    if ($packageIdentity.ContainsKey($field) -and $packageIdentity[$field] -isnot [string]) {
                        return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex package identity $field must be a string."
                    }
                }
            }

            $packageName = if ($packageIdentity -is [System.Collections.IDictionary] -and
                $packageIdentity['name'] -is [string]) {
                '{0}@{1}' -f $packageIdentity['name'], $packageIdentity['version']
            }
            else {
                ''
            }

            $vulnerabilities = @(if ($package.ContainsKey('vulnerabilities')) {
                $package['vulnerabilities']
            }
            else {
                @()
            })
            for ($vulnerabilityIndex = 0; $vulnerabilityIndex -lt $vulnerabilities.Count; $vulnerabilityIndex++) {
                $vulnerability = $vulnerabilities[$vulnerabilityIndex]
                if ($vulnerability -isnot [System.Collections.IDictionary]) {
                    return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex vulnerability $vulnerabilityIndex must be an object."
                }
                $identifier = $vulnerability['id']
                if ($identifier -isnot [string] -or [string]::IsNullOrWhiteSpace($identifier)) {
                    return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex vulnerability $vulnerabilityIndex id must be a nonblank string."
                }
                $advisoryCount++
                [void]$referencedIdentifiers.Add($identifier)
                $entries.Add([pscustomobject]@{
                        Identifier = $identifier
                        Source     = $sourcePath
                        Package    = $packageName
                    })

                if ($vulnerability.ContainsKey('aliases') -and $null -ne $vulnerability['aliases']) {
                    $aliases = $vulnerability['aliases']
                    if ($aliases -isnot [System.Array]) {
                        return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex vulnerability $vulnerabilityIndex aliases must be an array of nonblank strings."
                    }
                    for ($aliasIndex = 0; $aliasIndex -lt $aliases.Count; $aliasIndex++) {
                        $alias = $aliases[$aliasIndex]
                        if ($alias -isnot [string] -or [string]::IsNullOrWhiteSpace($alias)) {
                            return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex vulnerability $vulnerabilityIndex alias $aliasIndex must be a nonblank string."
                        }
                        [void]$referencedIdentifiers.Add($alias)
                        $entries.Add([pscustomobject]@{
                                Identifier = $alias
                                Source     = $sourcePath
                                Package    = $packageName
                            })
                    }
                }
            }

            $groups = @(if ($package.ContainsKey('groups')) {
                $package['groups']
            }
            else {
                @()
            })
            for ($groupIndex = 0; $groupIndex -lt $groups.Count; $groupIndex++) {
                $group = $groups[$groupIndex]
                if ($group -isnot [System.Collections.IDictionary] -or
                    -not $group.ContainsKey('ids') -or $group['ids'] -isnot [System.Array]) {
                    return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex group $groupIndex must be an object with an ids array."
                }
                for ($groupIdIndex = 0; $groupIdIndex -lt $group['ids'].Count; $groupIdIndex++) {
                    $groupIdentifier = $group['ids'][$groupIdIndex]
                    if ($groupIdentifier -isnot [string] -or [string]::IsNullOrWhiteSpace($groupIdentifier)) {
                        return New-OsvLockfileGateVerdict -Reason "OSV-Scanner result $resultIndex package $packageIndex group $groupIndex id $groupIdIndex must be a nonblank string."
                    }
                    [void]$referencedIdentifiers.Add($groupIdentifier)
                    $entries.Add([pscustomobject]@{
                            Identifier = $groupIdentifier
                            Source     = $sourcePath
                            Package    = $packageName
                        })
                }
            }
        }
    }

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

    if ($ScannerExitCode -eq 1 -and $advisoryCount -eq 0) {
        return New-OsvLockfileGateVerdict -Reason 'OSV-Scanner reported findings (exit 1) but its result lists no advisories.'
    }
    if ($ScannerExitCode -eq 0 -and $advisoryCount -gt 0) {
        return New-OsvLockfileGateVerdict -Reason 'OSV-Scanner exited 0 indicating a clean scan, but its result lists advisory entries.'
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
