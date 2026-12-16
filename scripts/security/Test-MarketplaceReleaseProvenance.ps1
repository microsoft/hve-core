#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# Test-MarketplaceReleaseProvenance.ps1
#
# Purpose: Compare the Marketplace versions of the hve-core extension with published
#          GitHub releases, and verify the attestation of each new package.
# Author: HVE Core Team

#Requires -Version 7.4

<#
.SYNOPSIS
    Checks each Marketplace version of the hve-core extension against releases and attestations.

.DESCRIPTION
    Lists the versions that the public VS Code Marketplace gallery reports for the extension.
    A version on the historical allowlist is pinned to its Marketplace-recorded VSIX SHA-256 and is
    not verified again. Every other version must pass these checks, in order:

      release-match     a published canonical release exists (v<version> for Stable, or
                        prerelease-v<version> for PreRelease) with the hve-core-<version>.vsix asset
                        and the matching channel
      package-digest    the downloaded package hashes to the value the Marketplace records
      content-match     when the package bytes differ from the release asset, both packages hold the
                        same entries with the same names, sizes and SHA-256 values
      attestation       the release asset has a build-provenance attestation from an accepted signer
                        digest, bound to the release tag

    The Marketplace re-packages uploads, so package bytes rarely equal the release asset. The
    attestation is then verified on the release asset, and the Marketplace package must match it
    entry by entry. Verified versions go into a state file, so policy-unchanged packages are
    attested once. Versions whose gallery metadata omits a digest are downloaded and hashed before
    that cache entry is reused.

    Writes report.json to the report directory. On a mismatch it also writes issue-body.md.
    Exit codes: 0 when every version is accounted for, 2 on a mismatch, 1 on an error. A failed
    query or lookup is an error and never reports a mismatch.

.PARAMETER Repository
    Repository that publishes the releases, in owner/name form.

.PARAMETER ExtensionId
    Marketplace identifier in publisher.name form.

.PARAMETER AllowlistPath
    Historical version allowlist with pinned package digests and reasons.

.PARAMETER AcceptedSignersPath
    Accepted signer workflow paths and digests for attestation checks.

.PARAMETER StatePath
    JSON file of verified versions, restored and saved by the workflow cache.

.PARAMETER ReportDirectory
    Directory for report.json, issue-body.md and temporary package downloads.

.PARAMETER RunUrl
    Link to the workflow run, included in the issue body.

.PARAMETER SimulateUnknownVersion
    Optional MAJOR.MINOR.PATCH version added to the listing with no release, to exercise the
    failure path. It only adds an entry, so it cannot hide a real version.

.EXAMPLE
    ./scripts/security/Test-MarketplaceReleaseProvenance.ps1

.EXAMPLE
    ./scripts/security/Test-MarketplaceReleaseProvenance.ps1 -SimulateUnknownVersion 99.0.0

.NOTES
    Requires the gh CLI with GH_TOKEN for read access to releases and attestations.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidatePattern('^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$')]
    [string]$Repository = 'microsoft/hve-core',

    [Parameter(Mandatory = $false)]
    [ValidatePattern('^[a-z0-9-]+\.[a-z0-9-]+$')]
    [string]$ExtensionId = 'ise-hve-essentials.hve-core',

    [Parameter(Mandatory = $false)]
    [string]$AllowlistPath = (Join-Path $PSScriptRoot 'marketplace-version-allowlist.json'),

    [Parameter(Mandatory = $false)]
    [string]$AcceptedSignersPath = (Join-Path $PSScriptRoot 'accepted-signers.json'),

    [Parameter(Mandatory = $false)]
    [string]$StatePath = (Join-Path $PSScriptRoot '../../logs/marketplace-release-watch-state.json'),

    [Parameter(Mandatory = $false)]
    [string]$ReportDirectory = (Join-Path $PSScriptRoot '../../logs/marketplace-release-watch'),

    [Parameter(Mandatory = $false)]
    [string]$RunUrl = '',

    [Parameter(Mandatory = $false)]
    [string]$SimulateUnknownVersion = ''
)

$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.IO.Compression.FileSystem

$script:GalleryEndpoint = 'https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery'
$script:GalleryPackageUrlFormat = 'https://marketplace.visualstudio.com/_apis/public/gallery/publishers/{0}/vsextensions/{1}/{2}/vspackage'
# IncludeVersions (1), IncludeFiles (2), IncludeVersionProperties (16) and IncludeAssetUri (128).
$script:GalleryFlags = 147
$script:VersionPattern = '^\d+\.\d+\.\d+$'
$script:Sha256Pattern = '^[0-9a-f]{64}$'
$script:CommitPattern = '^[0-9a-f]{40}$'
$script:SignerWorkflowPattern = '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/\.github/workflows/[A-Za-z0-9._-]+\.ya?ml$'
$script:OperationalAttestationErrorPattern = '\bHTTP\s+(?!404\b)\d{3}\b|TUF|failed to initialize|initialization|network|transport|connection|TLS|rate[ _-]?limit|timed? out|timeout|context deadline'
$script:MissingAttestationPattern = '(?:\bHTTP\s+404\b|\b404\s+Not\s+Found\b|No attestations? (?:found|processing results)|no attestations? were verified)'
$script:AttestationMismatchPattern = 'verifying with issuer|Sigstore verification failed|Policy verification failed|expected (?:SourceRepositoryOwnerURI|SourceRepositoryURI|Issuer|BuildSignerDigest|SourceRepositoryDigest|SourceRepositoryRef) to be .+ got .+'
$script:IssueTitle = 'Marketplace verification mismatch'
$script:CheckLabels = @{
    'release-match'    = 'Matching GitHub release'
    'package-digest'   = 'Marketplace digest record'
    'content-match'    = 'Contents match the attested release'
    'attestation'      = 'Attestation verification'
    'allowlist-digest' = 'Allowlisted package digest'
    'verified-digest'  = 'Verified package digest'
}

#region Functions

function Get-PackageSha256 {
    <#
    .SYNOPSIS
        Returns the lowercase SHA-256 digest of a file.
    .OUTPUTS
        [string]
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function Get-TextSha256 {
    <#
    .SYNOPSIS
        Returns the lowercase SHA-256 digest of exact UTF-8 text.
    .OUTPUTS
        [string]
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Text
    )

    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Text)
    $sha256 = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return [System.Convert]::ToHexString($sha256).ToLowerInvariant()
}

function Read-VersionAllowlist {
    <#
    .SYNOPSIS
        Reads the historical version allowlist and validates each pinned entry.
    .OUTPUTS
        [System.Collections.Generic.Dictionary[string, object]] Entries keyed by version.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $document = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
    $allowlist = [System.Collections.Generic.Dictionary[string, object]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($entry in @($document.versions)) {
        $version = [string]$entry.version
        if ($version -cnotmatch $script:VersionPattern) {
            throw "Allowlist version '$version' must be MAJOR.MINOR.PATCH."
        }
        if ([string]$entry.vsixSha256 -cnotmatch $script:Sha256Pattern) {
            throw "Allowlist version $version must pin a lowercase 64-character vsixSha256."
        }
        if ([string]::IsNullOrWhiteSpace([string]$entry.reason)) {
            throw "Allowlist version $version must state a reason."
        }
        if ($allowlist.ContainsKey($version)) {
            throw "Allowlist version $version is listed more than once."
        }
        $allowlist[$version] = [pscustomobject]@{
            Version    = $version
            VsixSha256 = [string]$entry.vsixSha256
            Reason     = [string]$entry.reason
        }
    }
    return $allowlist
}

function Read-AcceptedSigner {
    <#
    .SYNOPSIS
        Reads the accepted signer list and validates each signer workflow and digest.
    .OUTPUTS
        [pscustomobject[]] Entries with SignerWorkflow and Digests.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $document = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Json
    $signers = [System.Collections.Generic.List[object]]::new()
    foreach ($signer in @($document.signers)) {
        $workflow = [string]$signer.signerWorkflow
        if ($workflow -cnotmatch $script:SignerWorkflowPattern) {
            throw "Accepted signer '$workflow' must be OWNER/REPO/.github/workflows/<file>.yml."
        }
        $digests = @($signer.digests | ForEach-Object { [string]$_ })
        if ($digests.Count -eq 0) {
            throw "Accepted signer $workflow lists no digests."
        }
        foreach ($digest in $digests) {
            if ($digest -cnotmatch $script:CommitPattern) {
                throw "Accepted signer $workflow has a digest that is not a lowercase 40-character commit."
            }
        }
        $profileProperty = $signer.PSObject.Properties['profile']
        $signerProfile = if ($null -eq $profileProperty) { 'push' } else { [string]$profileProperty.Value }
        if ($signerProfile -cne 'push' -and $signerProfile -cne 'recovery') {
            throw "Accepted signer $workflow has profile '$signerProfile'; expected push or recovery."
        }
        $signers.Add([pscustomobject]@{ SignerWorkflow = $workflow; Digests = $digests; Profile = $signerProfile })
    }
    if ($signers.Count -eq 0) {
        throw 'Accepted signer list is empty.'
    }
    return , $signers.ToArray()
}

function Read-WatchState {
    <#
    .SYNOPSIS
        Reads the verified-version state. An unreadable or unknown state is ignored, so its packages are checked again.
    .OUTPUTS
        [System.Collections.Generic.Dictionary[string, object]] Verified records keyed by version.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $state = [System.Collections.Generic.Dictionary[string, object]]::new(
        [System.StringComparer]::Ordinal
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return $state
    }
    try {
        $document = Get-Content -Raw -LiteralPath $Path |
            ConvertFrom-Json -AsHashtable -NoEnumerate
    }
    catch {
        Write-Warning "Ignoring unreadable verification state: $($_.Exception.Message)"
        return $state
    }
    if ($document -isnot [System.Collections.IDictionary]) {
        Write-Warning 'Ignoring verification state whose root JSON value is not an object.'
        return $state
    }
    $schemaVersion = $document['schemaVersion']
    $isIntegerSchema = $schemaVersion -is [int] -or $schemaVersion -is [long]
    if (-not $isIntegerSchema -or [long]$schemaVersion -ne 1 -or
        $document['verified'] -isnot [System.Collections.IDictionary]) {
        Write-Warning 'Ignoring verification state with an unsupported schema or verified map.'
        return $state
    }

    foreach ($entry in $document['verified'].GetEnumerator()) {
        $version = [string]$entry.Key
        $record = $entry.Value
        $isValid = $false
        if ($version -cmatch $script:VersionPattern -and
            $record -is [System.Collections.IDictionary]) {
            $channel = [string]$record['channel']
            $releaseTag = [string]$record['releaseTag']
            $expectedTag = if ($channel -ceq 'Stable') {
                "v$version"
            }
            elseif ($channel -ceq 'PreRelease') {
                "prerelease-v$version"
            }
            else {
                ''
            }
            $verifiedAt = [DateTimeOffset]::MinValue
            $parsedVerifiedAt = [DateTimeOffset]::TryParse(
                [string]$record['verifiedAt'],
                [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::RoundtripKind,
                [ref]$verifiedAt
            )
            $directHashConsistent = (
                [string]$record['method'] -cne 'direct' -or
                [string]::Equals(
                    [string]$record['marketplaceSha256'],
                    [string]$record['releaseAssetSha256'],
                    [System.StringComparison]::Ordinal
                )
            )
            $isValid = (
                $expectedTag -and
                $releaseTag -ceq $expectedTag -and
                [string]$record['marketplaceSha256'] -cmatch $script:Sha256Pattern -and
                [string]$record['releaseAssetSha256'] -cmatch $script:Sha256Pattern -and
                [string]$record['method'] -cin @('direct', 'content-equivalent') -and
                $directHashConsistent -and
                [string]$record['signerWorkflow'] -cmatch $script:SignerWorkflowPattern -and
                [string]$record['signerDigest'] -cmatch $script:CommitPattern -and
                [string]$record['policySha256'] -cmatch $script:Sha256Pattern -and
                [string]$record['verificationKey'] -cmatch $script:Sha256Pattern -and
                $parsedVerifiedAt
            )
        }
        if (-not $isValid) {
            Write-Warning "Ignoring invalid verification state record for '$version'."
            continue
        }
        $state[$version] = $record
    }
    return $state
}

function Write-WatchState {
    <#
    .SYNOPSIS
        Writes the verified-version state file.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Collections.IDictionary]$Verified
    )

    $json = [ordered]@{ schemaVersion = 1; verified = $Verified } |
        ConvertTo-Json -Depth 6
    Write-WatchTextAtomically -Path $Path -Content $json
}

function Write-WatchTextAtomically {
    <#
    .SYNOPSIS
        Writes one complete text file through a temporary sibling and atomic rename.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content
    )

    $directory = Split-Path -Parent $Path
    New-Item -ItemType Directory -Force -Path $directory | Out-Null
    $temporary = Join-Path $directory (".$(Split-Path -Leaf $Path).$([guid]::NewGuid().ToString('N')).tmp")
    try {
        Set-Content -LiteralPath $temporary -Value $Content -Encoding utf8NoBOM -NoNewline
        Move-Item -LiteralPath $temporary -Destination $Path -Force
    }
    finally {
        Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue
    }
}

function Get-WatchPolicyFingerprint {
    <#
    .SYNOPSIS
        Fingerprints the signer set and allowlist state applicable to one version.
    .OUTPUTS
        [string] Lowercase SHA-256 policy digest.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidatePattern('^\d+\.\d+\.\d+$')]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Allowlist,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$AcceptedSigners
    )

    $signerRows = @()
    foreach ($signer in $AcceptedSigners) {
        $digests = @([string[]]@($signer.Digests) | Sort-Object -CaseSensitive)
        $row = "$([string]$signer.SignerWorkflow)|$($digests -join ',')"
        if ((Get-SignerProfile -Signer $signer) -ceq 'recovery') {
            $row += '|recovery'
        }
        $signerRows += $row
    }
    $allowlistState = if ($Allowlist.ContainsKey($Version)) {
        $entry = $Allowlist[$Version]
        "listed|$([string]$entry.VsixSha256)|$([string]$entry.Reason)"
    }
    else {
        'unlisted'
    }
    $canonical = @(
        'marketplace-watch-policy-v1'
        'signers'
        @($signerRows | Sort-Object -CaseSensitive)
        'allowlist'
        $allowlistState
    ) -join "`n"
    return Get-TextSha256 -Text $canonical
}

function Get-WatchVerificationKey {
    <#
    .SYNOPSIS
        Builds the cache key for a fully verified package identity and policy.
    .OUTPUTS
        [string] Lowercase SHA-256 verification key.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Stable', 'PreRelease')]
        [string]$Channel,

        [Parameter(Mandatory = $true)]
        [string]$ReleaseTag,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[0-9a-f]{64}$')]
        [string]$MarketplaceSha256,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[0-9a-f]{64}$')]
        [string]$PolicySha256
    )

    $canonical = @(
        'marketplace-watch-verification-v1'
        "version=$Version"
        "channel=$Channel"
        "releaseTag=$ReleaseTag"
        "marketplaceSha256=$MarketplaceSha256"
        "policySha256=$PolicySha256"
    ) -join "`n"
    return Get-TextSha256 -Text $canonical
}

function ConvertFrom-MarketplaceGalleryResponse {
    <#
    .SYNOPSIS
        Extracts the extension identity and version records from an extensionquery response.
    .DESCRIPTION
        Tolerates extra fields and missing optional properties. Fails when the response does not
        identify the expected extension, reports a truncated version list, or lists no valid versions.
    .OUTPUTS
        [pscustomobject] with Publisher, Name and Versions.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Response,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[a-z0-9-]+\.[a-z0-9-]+$')]
        [string]$ExtensionId
    )

    $expectedPublisher, $expectedName = $ExtensionId -split '\.', 2
    $result = @($Response.results) | Select-Object -First 1
    $extension = @($result.extensions) | Select-Object -First 1
    if ($null -eq $extension) {
        throw 'Marketplace response contains no extension record.'
    }

    $publisherName = [string]$extension.publisher.publisherName
    $extensionName = [string]$extension.extensionName
    if (-not $publisherName -and -not $extensionName) {
        throw 'Marketplace response does not identify the extension.'
    }
    if ($extensionName -and $extensionName -ine $expectedName) {
        throw "Marketplace response is for '$extensionName', not '$expectedName'."
    }
    if ($publisherName -and $publisherName -ine $expectedPublisher) {
        throw "Marketplace response is published by '$publisherName', not '$expectedPublisher'."
    }
    if ($extension.versionsTruncated -eq $true) {
        throw 'Marketplace version list is truncated; refusing a partial comparison.'
    }

    $records = [System.Collections.Generic.List[object]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($item in @($extension.versions)) {
        $version = [string]$item.version
        if ($version -cnotmatch $script:VersionPattern) {
            throw "Marketplace version '$version' must be MAJOR.MINOR.PATCH."
        }
        if (-not $seen.Add($version)) {
            throw "Marketplace lists version $version more than once."
        }

        $properties = [System.Collections.Generic.Dictionary[string, string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($property in @($item.properties)) {
            if ($property.key) {
                $properties[[string]$property.key] = [string]$property.value
            }
        }
        $digest = [string]$properties['Microsoft.VisualStudio.Services.VsixSha256']
        if ($digest -and $digest -cnotmatch '(?i)^[0-9a-f]{64}$') {
            throw "Marketplace version $version has a malformed VsixSha256 property."
        }
        $records.Add([pscustomobject]@{
                Version      = $version
                IsPreRelease = ($properties['Microsoft.VisualStudio.Code.PreRelease'] -eq 'true')
                LastUpdated  = [string]$item.lastUpdated
                VsixSha256   = $digest.ToLowerInvariant()
                Simulated    = $false
            })
    }
    if ($records.Count -eq 0) {
        throw 'Marketplace lists no versions for the extension.'
    }

    return [pscustomobject]@{
        Publisher = $expectedPublisher
        Name      = $expectedName
        Versions  = $records.ToArray()
    }
}

function Invoke-MarketplaceGalleryQuery {
    <#
    .SYNOPSIS
        Queries the public Marketplace gallery for an extension's versions.
    .DESCRIPTION
        The gallery is public and needs no credentials. Transient HTTP failures are retried.
    .OUTPUTS
        [object] Parsed extensionquery response.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[a-z0-9-]+\.[a-z0-9-]+$')]
        [string]$ExtensionId
    )

    $body = @{
        filters    = @(
            @{
                criteria   = @(@{ filterType = 7; value = $ExtensionId })
                pageNumber = 1
                pageSize   = 100
                sortBy     = 0
                sortOrder  = 0
            }
        )
        assetTypes = @()
        flags      = $script:GalleryFlags
    } | ConvertTo-Json -Depth 10

    return Invoke-RestMethod -Method Post -Uri $script:GalleryEndpoint `
        -Headers @{ Accept = 'application/json;api-version=3.0-preview.1' } `
        -ContentType 'application/json' -Body $body `
        -MaximumRetryCount 3 -RetryIntervalSec 5
}

function Get-GitHubReleaseIndex {
    <#
    .SYNOPSIS
        Lists the repository's releases with gh and indexes them by tag name.
    .OUTPUTS
        [System.Collections.Generic.Dictionary[string, object]] Release summaries keyed by tag name.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$')]
        [string]$Repository
    )

    $output = & gh api --paginate --slurp "repos/$Repository/releases?per_page=100" 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Release listing failed: $($output | Out-String)"
    }
    $json = (@($output) | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) -join "`n"
    # --slurp returns one array per page; flattening keeps the release list whatever the page count.
    $releases = @(ConvertFrom-Json -InputObject $json | ForEach-Object { $_ })

    $index = [System.Collections.Generic.Dictionary[string, object]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($release in $releases) {
        $tag = [string]$release.tag_name
        if (-not $tag) {
            throw 'A GitHub release has no tag name.'
        }
        if ($index.ContainsKey($tag)) {
            throw "Tag $tag belongs to more than one release."
        }
        $assetNames = [System.Collections.Generic.List[string]]::new()
        $assetDigests = [System.Collections.Generic.Dictionary[string, string]]::new(
            [System.StringComparer]::Ordinal
        )
        $assetSet = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($asset in @($release.assets)) {
            $assetName = [string]$asset.name
            if ([string]::IsNullOrEmpty($assetName)) {
                throw "Release $tag has an asset with no name."
            }
            if (-not $assetSet.Add($assetName)) {
                throw "Release $tag lists asset $assetName more than once."
            }
            $assetNames.Add($assetName)

            $digestProperty = $asset.PSObject.Properties['digest']
            if ($null -ne $digestProperty -and $null -ne $digestProperty.Value) {
                $digest = [string]$digestProperty.Value
                $digestMatch = [System.Text.RegularExpressions.Regex]::Match(
                    $digest,
                    '\Asha256:([0-9a-f]{64})\z',
                    [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor
                        [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
                )
                if (-not $digestMatch.Success) {
                    throw "Release $tag asset $assetName has an invalid digest."
                }
                $assetDigests[$assetName] = $digestMatch.Groups[1].Value.ToLowerInvariant()
            }
        }
        $index[$tag] = [pscustomobject]@{
            TagName    = $tag
            Draft      = [bool]$release.draft
            Prerelease = [bool]$release.prerelease
            AssetNames = [string[]]@($assetNames)
            AssetSet   = $assetSet
            AssetDigests = $assetDigests
        }
    }
    return $index
}

function Resolve-ReleaseForVersion {
    <#
    .SYNOPSIS
        Finds the canonical published release for a Marketplace version.
    .DESCRIPTION
        Stable versions map to v<version> and PreRelease versions to prerelease-v<version>. Legacy
        hve-core-v tags are not matched here; their versions belong on the allowlist instead.
    .OUTPUTS
        [pscustomobject] with Matched, Tag, AssetName and Reason.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Version,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$ReleaseIndex
    )

    $tag = if ($Version.IsPreRelease) { "prerelease-v$($Version.Version)" } else { "v$($Version.Version)" }
    $assetName = "hve-core-$($Version.Version).vsix"
    $result = [pscustomobject]@{
        Matched = $false
        Tag = $tag
        AssetName = $assetName
        AssetSha256 = ''
        Reason = ''
    }

    if (-not $ReleaseIndex.ContainsKey($tag)) {
        $legacyTag = "hve-core-v$($Version.Version)"
        $result.Reason = "no GitHub release named $tag"
        if ($ReleaseIndex.ContainsKey($legacyTag)) {
            $result.Reason = "no GitHub release named $tag; only the legacy tag $legacyTag exists"
        }
        return $result
    }
    $release = $ReleaseIndex[$tag]
    if ($release.Draft) {
        $result.Reason = "release $tag is still a draft"
        return $result
    }
    if ($release.Prerelease -ne $Version.IsPreRelease) {
        $result.Reason = "release $tag channel differs from the Marketplace channel"
        return $result
    }
    $assetSet = $release.AssetSet
    if ($null -eq $assetSet) {
        $assetSet = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($releaseAssetName in @($release.AssetNames)) {
            [void]$assetSet.Add([string]$releaseAssetName)
        }
    }
    if (-not $assetSet.Contains($assetName)) {
        $result.Reason = "release $tag has no $assetName asset"
        return $result
    }
    if ($release.AssetDigests -is [System.Collections.IDictionary]) {
        foreach ($assetDigestEntry in $release.AssetDigests.GetEnumerator()) {
            if ([string]::Equals(
                    [string]$assetDigestEntry.Key,
                    $assetName,
                    [System.StringComparison]::Ordinal
                )) {
                $result.AssetSha256 = [string]$assetDigestEntry.Value
                break
            }
        }
    }

    $result.Matched = $true
    return $result
}

function Save-MarketplacePackage {
    <#
    .SYNOPSIS
        Downloads the VSIX package that the Marketplace serves for one version.
    .OUTPUTS
        [string] Path of the downloaded package.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[a-z0-9-]+\.[a-z0-9-]+$')]
        [string]$ExtensionId,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^\d+\.\d+\.\d+$')]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $publisher, $name = $ExtensionId -split '\.', 2
    $url = $script:GalleryPackageUrlFormat -f $publisher, $name, $Version
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    Invoke-WebRequest -Uri $url -OutFile $Path -MaximumRetryCount 3 -RetryIntervalSec 5 | Out-Null
    return $Path
}

function Save-MarketplacePackageDigest {
    <#
    .SYNOPSIS
        Downloads a Marketplace package and returns its SHA-256 digest.
    .DESCRIPTION
        Retries once when a nonempty Marketplace record does not match the downloaded bytes.
    .OUTPUTS
        [pscustomobject] Path and Sha256.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ExtensionId,

        [Parameter(Mandatory = $true)]
        [string]$Version,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$ExpectedSha256 = ''
    )

    $attempts = if ($ExpectedSha256) { 2 } else { 1 }
    $sha256 = ''
    for ($attempt = 1; $attempt -le $attempts; $attempt++) {
        $sha256 = Get-PackageSha256 -Path (
            Save-MarketplacePackage -ExtensionId $ExtensionId -Version $Version -Path $Path
        )
        if (-not $ExpectedSha256 -or $sha256 -ceq $ExpectedSha256) {
            break
        }
    }
    return [pscustomobject]@{ Path = $Path; Sha256 = $sha256 }
}

function Save-ReleaseAsset {
    <#
    .SYNOPSIS
        Downloads one VSIX asset from a GitHub release with gh.
    .OUTPUTS
        [string] Path of the downloaded asset.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$Tag,

        [Parameter(Mandatory = $true)]
        [string]$AssetName,

        [Parameter(Mandatory = $true)]
        [string]$Directory
    )

    New-Item -ItemType Directory -Force -Path $Directory | Out-Null
    $output = & gh release download $Tag --repo $Repository --pattern $AssetName --dir $Directory --clobber 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Downloading $AssetName from $Tag failed: $($output | Out-String)"
    }
    $path = Join-Path $Directory $AssetName
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Release asset $AssetName was not downloaded."
    }
    return $path
}

function Get-PackageEntryIndex {
    <#
    .SYNOPSIS
        Maps each entry of a VSIX (zip) package to its size and SHA-256 value.
    .OUTPUTS
        [System.Collections.Generic.Dictionary[string, string]] Entry identities.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, string]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $index = [System.Collections.Generic.Dictionary[string, string]]::new(
        [System.StringComparer]::Ordinal
    )
    $zip = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $Path).ProviderPath)
    try {
        foreach ($entry in $zip.Entries) {
            $stream = $entry.Open()
            try {
                $sha256 = [System.Security.Cryptography.SHA256]::Create()
                try {
                    $hash = [System.Convert]::ToHexString(
                        $sha256.ComputeHash($stream)
                    ).ToLowerInvariant()
                }
                finally {
                    $sha256.Dispose()
                }
            }
            finally {
                $stream.Dispose()
            }
            $value = "$($entry.Length):$hash"
            if ($index.ContainsKey($entry.FullName)) {
                throw "VSIX archive '$Path' contains duplicate entry '$($entry.FullName)'."
            }
            $index[$entry.FullName] = $value
        }
    }
    finally {
        $zip.Dispose()
    }
    return $index
}

function Compare-PackageContent {
    <#
    .SYNOPSIS
        Lists the entries whose names, sizes or SHA-256 values differ between two VSIX packages.
    .DESCRIPTION
        Container metadata such as entry timestamps and compression is ignored.
    .OUTPUTS
        [string[]] Difference descriptions; empty when the entries match.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ReferencePath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$CandidatePath
    )

    $reference = Get-PackageEntryIndex -Path $ReferencePath
    $candidate = Get-PackageEntryIndex -Path $CandidatePath
    $differences = [System.Collections.Generic.List[string]]::new()
    $names = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($name in @($reference.Keys + $candidate.Keys)) {
        [void]$names.Add([string]$name)
    }
    $orderedNames = [string[]]@($names)
    [array]::Sort($orderedNames, [System.StringComparer]::Ordinal)
    foreach ($name in $orderedNames) {
        if (-not $candidate.ContainsKey($name)) {
            $differences.Add("only in attested release: $name")
        }
        elseif (-not $reference.ContainsKey($name)) {
            $differences.Add("only in Marketplace package: $name")
        }
        elseif ($reference[$name] -cne $candidate[$name]) {
            $differences.Add("content differs: $name")
        }
    }
    return $differences.ToArray()
}

function Get-SignerProfile {
    <#
    .SYNOPSIS
        Returns an accepted signer's provenance profile; entries without one are push signers.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Signer
    )

    $property = $Signer.PSObject.Properties['Profile']
    if ($null -eq $property -or [string]::IsNullOrEmpty([string]$property.Value)) {
        return 'push'
    }
    return [string]$property.Value
}

function Test-RecoveryTagBinding {
    <#
    .SYNOPSIS
        Confirms a verified recovery statement is a main dispatch whose only resolved dependency is the release tag.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$VerificationOutput,

        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$SourceRef
    )

    try {
        $stdout = @($VerificationOutput | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $results = @(($stdout | Out-String) | ConvertFrom-Json -Depth 30)
    }
    catch {
        return $false
    }
    if ($results.Count -ne 1) {
        return $false
    }
    $definition = $results[0].verificationResult.statement.predicate.buildDefinition
    $dependencies = @($definition.resolvedDependencies)
    return (
        [string]$definition.internalParameters.github.event_name -ceq 'workflow_dispatch' -and
        [string]$definition.externalParameters.workflow.ref -ceq 'refs/heads/main' -and
        $dependencies.Count -eq 1 -and
        [string]$dependencies[0].uri -ceq "git+https://github.com/$Repository@$SourceRef" -and
        [string]$dependencies[0].digest.gitCommit -cmatch $script:CommitPattern
    )
}

function Test-PackageAttestation {
    <#
    .SYNOPSIS
        Verifies a package attestation against each accepted signer digest with the gh CLI.
    .DESCRIPTION
        Stops at the first accepted digest that verifies. An explicit missing-attestation or
        verification-policy failure returns Passed = false. Every other non-zero result throws,
        including a result with no output, so the run fails without reporting a mismatch.
    .OUTPUTS
        [pscustomobject] with Passed, SignerWorkflow, SignerDigest and Detail.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$AcceptedSigners,

        [Parameter(Mandatory = $true)]
        [string]$SourceRef
    )

    $verificationError = $false
    $verificationErrorDetail = ''
    $detail = 'no accepted signer digest verified the attestation'
    foreach ($signer in $AcceptedSigners) {
        $isRecovery = (Get-SignerProfile -Signer $signer) -ceq 'recovery'
        foreach ($digest in $signer.Digests) {
            if ($isRecovery) {
                # A recovery build is signed from main; the tag is bound through the signed dependency.
                $output = & gh attestation verify $FilePath --repo $Repository `
                    --signer-workflow $signer.SignerWorkflow --signer-digest $digest `
                    --source-ref 'refs/heads/main' --deny-self-hosted-runners `
                    --predicate-type 'https://slsa.dev/provenance/v1' --format json 2>&1
            }
            else {
                $output = & gh attestation verify $FilePath --repo $Repository `
                    --signer-workflow $signer.SignerWorkflow --signer-digest $digest `
                    --source-ref $SourceRef --deny-self-hosted-runners 2>&1
            }
            if ($LASTEXITCODE -eq 0) {
                if ($isRecovery -and -not (Test-RecoveryTagBinding -VerificationOutput $output -Repository $Repository -SourceRef $SourceRef)) {
                    $detail = 'recovery attestation does not bind the release tag'
                    continue
                }
                return [pscustomobject]@{
                    Passed         = $true
                    SignerWorkflow = $signer.SignerWorkflow
                    SignerDigest   = $digest
                    Detail         = ''
                }
            }
            $text = ($output | Out-String).Trim()
            if ($text -match $script:OperationalAttestationErrorPattern) {
                $verificationError = $true
                if (-not $verificationErrorDetail) {
                    $verificationErrorDetail = if ([string]::IsNullOrWhiteSpace($text)) {
                        'gh attestation verify produced no output.'
                    }
                    else {
                        $text
                    }
                }
            }
            elseif ($text -match $script:MissingAttestationPattern) {
                $detail = 'no attestation exists for this package digest'
            }
            elseif ($text -match $script:AttestationMismatchPattern) {
                $detail = 'attestation does not verify against the accepted signer'
            }
            else {
                $verificationError = $true
                if (-not $verificationErrorDetail) {
                    $verificationErrorDetail = if ([string]::IsNullOrWhiteSpace($text)) {
                        'gh attestation verify produced no output.'
                    }
                    else {
                        $text
                    }
                }
            }
        }
    }
    if ($verificationError) {
        throw "Attestation verification could not be completed: $verificationErrorDetail"
    }
    return [pscustomobject]@{
        Passed         = $false
        SignerWorkflow = ''
        SignerDigest   = ''
        Detail         = $detail
    }
}

function Test-AcceptedSignerPair {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SignerWorkflow,

        [Parameter(Mandatory = $true)]
        [string]$SignerDigest,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$AcceptedSigners
    )

    $comparer = [System.StringComparer]::Ordinal
    foreach ($signer in $AcceptedSigners) {
        if (-not $comparer.Equals([string]$signer.SignerWorkflow, $SignerWorkflow)) {
            continue
        }
        foreach ($digest in @($signer.Digests)) {
            if ($comparer.Equals([string]$digest, $SignerDigest)) {
                return $true
            }
        }
    }
    return $false
}

function Set-VersionMismatch {
    <#
    .SYNOPSIS
        Marks a version outcome as a mismatch on its first failed check.
    .OUTPUTS
        [pscustomobject] The updated outcome.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Outcome,

        [Parameter(Mandatory = $true)]
        [ValidateSet('release-match', 'package-digest', 'content-match', 'attestation', 'allowlist-digest', 'verified-digest')]
        [string]$Check,

        [Parameter(Mandatory = $true)]
        [string]$Detail
    )

    $Outcome.Outcome = 'mismatch'
    $Outcome.FailedCheck = $Check
    $Outcome.Detail = $Detail
    $Outcome.Record = $null
    return $Outcome
}

function Invoke-MarketplaceVersionCheck {
    <#
    .SYNOPSIS
        Checks one Marketplace version and returns its outcome.
    .DESCRIPTION
        A version is allowlisted when its pinned digest matches, previously-verified when the state
        records it with the same digest, verified when every check passes now, and a mismatch on the
        first failed check otherwise.
    .OUTPUTS
        [pscustomobject] with Version, Channel, Outcome, FailedCheck, Detail, Method, ReleaseTag,
        Simulated and Record.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Version,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Allowlist,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$State,

        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$ReleaseIndex,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$AcceptedSigners,

        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$ExtensionId,

        [Parameter(Mandatory = $true)]
        [string]$WorkDirectory
    )

    $channel = if ($Version.IsPreRelease) { 'PreRelease' } else { 'Stable' }
    $outcome = [pscustomobject]@{
        Version     = [string]$Version.Version
        Channel     = $channel
        Outcome     = 'verified'
        FailedCheck = ''
        Detail      = ''
        Method      = ''
        ReleaseTag  = ''
        Simulated   = [bool]$Version.Simulated
        Record      = $null
    }
    $versionNumber = [string]$Version.Version
    $marketplaceDigest = [string]$Version.VsixSha256
    $canonicalTag = if ($Version.IsPreRelease) {
        "prerelease-v$versionNumber"
    }
    else {
        "v$versionNumber"
    }
    $policySha256 = Get-WatchPolicyFingerprint -Version $versionNumber `
        -Allowlist $Allowlist -AcceptedSigners $AcceptedSigners
    $packageDirectory = Join-Path $WorkDirectory $versionNumber
    $marketplacePath = Join-Path $packageDirectory 'marketplace.vsix'
    $package = $null

    if ($Version.Simulated) {
        return Set-VersionMismatch -Outcome $outcome -Check 'release-match' -Detail 'simulated version with no GitHub release (test input)'
    }

    if ($Allowlist.ContainsKey($versionNumber)) {
        [void]$State.Remove($versionNumber)
        $pinned = [string]$Allowlist[$versionNumber].VsixSha256
        $effectiveDigest = $marketplaceDigest
        if (-not $effectiveDigest) {
            $package = Save-MarketplacePackageDigest -ExtensionId $ExtensionId `
                -Version $versionNumber -Path $marketplacePath -ExpectedSha256 $pinned
            $effectiveDigest = $package.Sha256
        }
        if ($effectiveDigest -cne $pinned) {
            $source = if ($marketplaceDigest) { 'Marketplace records' } else { 'downloaded bytes hash to' }
            return Set-VersionMismatch -Outcome $outcome -Check 'allowlist-digest' -Detail "$source '$effectiveDigest' but the allowlist pins '$pinned'"
        }
        $outcome.Outcome = 'allowlisted'
        $outcome.Method = 'pinned'
        return $outcome
    }

    $resolution = Resolve-ReleaseForVersion -Version $Version -ReleaseIndex $ReleaseIndex
    $outcome.ReleaseTag = $resolution.Tag
    if (-not $resolution.Matched) {
        return Set-VersionMismatch -Outcome $outcome -Check 'release-match' -Detail $resolution.Reason
    }

    if ($State.ContainsKey($versionNumber)) {
        $record = $State[$versionNumber]
        $sameChannelAndTag = (
            [string]$record['channel'] -ceq $channel -and
            [string]$record['releaseTag'] -ceq $canonicalTag
        )
        $samePolicy = [string]$record['policySha256'] -ceq $policySha256
        $recorded = [string]$record['marketplaceSha256']
        $acceptedSigner = Test-AcceptedSignerPair `
            -SignerWorkflow ([string]$record['signerWorkflow']) `
            -SignerDigest ([string]$record['signerDigest']) `
            -AcceptedSigners $AcceptedSigners
        $verificationKey = Get-WatchVerificationKey -Version $versionNumber -Channel $channel `
            -ReleaseTag $canonicalTag -MarketplaceSha256 $recorded `
            -PolicySha256 $policySha256
        $validBaseline = $sameChannelAndTag -and $samePolicy -and $acceptedSigner -and
            [string]$record['verificationKey'] -ceq $verificationKey
        $cachedReleaseSha = [string]$record['releaseAssetSha256']
        $releaseDigestUnchanged = (
            -not $resolution.AssetSha256 -or
            [string]::Equals(
                $resolution.AssetSha256,
                $cachedReleaseSha,
                [System.StringComparison]::Ordinal
            )
        )
        $cachedComparisonModes = @(
            [string]$record['comparisonMode']
            [string]$record['matchMode']
            [string]$record['method']
        )
        $cachedIsDirect = $false
        foreach ($cachedMode in $cachedComparisonModes) {
            if ([string]::Equals(
                    $cachedMode,
                    'direct',
                    [System.StringComparison]::OrdinalIgnoreCase
                )) {
                $cachedIsDirect = $true
                break
            }
        }
        $cachedGallerySha = [string]$record['marketplaceSha256']
        if (-not $cachedGallerySha) {
            $cachedGallerySha = [string]$record['gallerySha256']
        }
        if (-not $cachedGallerySha) {
            $cachedGallerySha = [string]$record['sha256']
        }
        $directHashConsistent = (
            -not $cachedIsDirect -or
            (
                $cachedGallerySha -cmatch $script:Sha256Pattern -and
                $cachedReleaseSha -cmatch $script:Sha256Pattern -and
                [string]::Equals(
                    $cachedGallerySha,
                    $cachedReleaseSha,
                    [System.StringComparison]::Ordinal
                )
            )
        )

        if ($validBaseline -and $releaseDigestUnchanged -and $directHashConsistent) {
            $effectiveDigest = $marketplaceDigest
            if (-not $effectiveDigest) {
                $package = Save-MarketplacePackageDigest -ExtensionId $ExtensionId `
                    -Version $versionNumber -Path $marketplacePath -ExpectedSha256 $recorded
                $effectiveDigest = $package.Sha256
            }
            if ($effectiveDigest -cne $recorded) {
                $source = if ($marketplaceDigest) { 'Marketplace records' } else { 'downloaded bytes hash to' }
                return Set-VersionMismatch -Outcome $outcome -Check 'verified-digest' -Detail "$source '$effectiveDigest' but verification recorded '$recorded'"
            }
            if ($effectiveDigest) {
                $outcome.Outcome = 'previously-verified'
                $outcome.Method = [string]$record['method']
                $outcome.ReleaseTag = [string]$record['releaseTag']
                return $outcome
            }
        }
        [void]$State.Remove($versionNumber)
    }

    try {
        if ($null -eq $package) {
            $package = Save-MarketplacePackageDigest -ExtensionId $ExtensionId `
                -Version $versionNumber -Path $marketplacePath -ExpectedSha256 $marketplaceDigest
        }
        $marketplaceSha = [string]$package.Sha256
        if ($marketplaceDigest -and $marketplaceSha -cne $marketplaceDigest) {
            return Set-VersionMismatch -Outcome $outcome -Check 'package-digest' -Detail "downloaded bytes hash to '$marketplaceSha' but the Marketplace records '$marketplaceDigest'"
        }

        $releasePath = Save-ReleaseAsset -Repository $Repository -Tag $resolution.Tag -AssetName $resolution.AssetName -Directory $packageDirectory
        $releaseSha = Get-PackageSha256 -Path $releasePath
        if ($releaseSha -ceq $marketplaceSha) {
            $outcome.Method = 'direct'
            $subjectPath = $marketplacePath
        }
        else {
            $outcome.Method = 'content-equivalent'
            $subjectPath = $releasePath
            $differences = @(Compare-PackageContent -ReferencePath $releasePath -CandidatePath $marketplacePath)
            if ($differences.Count -gt 0) {
                $sample = ($differences | Select-Object -First 3) -join '; '
                return Set-VersionMismatch -Outcome $outcome -Check 'content-match' -Detail "$($differences.Count) entries differ from the attested release, for example: $sample"
            }
        }

        $attestation = Test-PackageAttestation -FilePath $subjectPath -Repository $Repository -AcceptedSigners $AcceptedSigners -SourceRef "refs/tags/$($resolution.Tag)"
        if (-not $attestation.Passed) {
            return Set-VersionMismatch -Outcome $outcome -Check 'attestation' -Detail $attestation.Detail
        }

        $outcome.Outcome = 'verified'
        $verificationKey = Get-WatchVerificationKey -Version $versionNumber -Channel $channel `
            -ReleaseTag $resolution.Tag -MarketplaceSha256 $marketplaceSha `
            -PolicySha256 $policySha256
        $outcome.Record = [ordered]@{
            channel              = $channel
            releaseTag           = $resolution.Tag
            marketplaceSha256    = $marketplaceSha
            releaseAssetSha256   = $releaseSha
            method               = $outcome.Method
            signerWorkflow       = $attestation.SignerWorkflow
            signerDigest         = $attestation.SignerDigest
            policySha256         = $policySha256
            verificationKey      = $verificationKey
            verifiedAt           = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        return $outcome
    }
    finally {
        Remove-Item -LiteralPath $packageDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-MarketplaceReleaseWatch {
    <#
    .SYNOPSIS
        Checks every listed Marketplace version and returns the comparison result.
    .DESCRIPTION
        A simulated version is added to the listing only when it is absent from it, so the test input
        can add a failing version but never replace or hide a listed one.
    .OUTPUTS
        [pscustomobject] with Status, Outcomes, Mismatches and State, where State holds the verified
        records to persist.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$ExtensionId,

        [Parameter(Mandatory = $true)]
        [string]$AllowlistPath,

        [Parameter(Mandatory = $true)]
        [string]$AcceptedSignersPath,

        [Parameter(Mandatory = $true)]
        [string]$StatePath,

        [Parameter(Mandatory = $true)]
        [string]$WorkDirectory,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$SimulateUnknownVersion = ''
    )

    $allowlist = Read-VersionAllowlist -Path $AllowlistPath
    $acceptedSigners = Read-AcceptedSigner -Path $AcceptedSignersPath
    $state = Read-WatchState -Path $StatePath

    $response = Invoke-MarketplaceGalleryQuery -ExtensionId $ExtensionId
    $gallery = ConvertFrom-MarketplaceGalleryResponse -Response $response -ExtensionId $ExtensionId
    $versions = [System.Collections.Generic.List[object]]::new()
    $versions.AddRange([object[]]@($gallery.Versions))

    if ($SimulateUnknownVersion) {
        if ($SimulateUnknownVersion -cnotmatch $script:VersionPattern) {
            throw "Simulated version '$SimulateUnknownVersion' must be MAJOR.MINOR.PATCH."
        }
        $listed = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($version in $versions) {
            [void]$listed.Add([string]$version.Version)
        }
        if ($listed.Contains($SimulateUnknownVersion)) {
            throw "Simulated version $SimulateUnknownVersion is already listed; choose a version that is not on the Marketplace."
        }
        $versions.Add([pscustomobject]@{
                Version      = $SimulateUnknownVersion
                IsPreRelease = $false
                LastUpdated  = ''
                VsixSha256   = ''
                Simulated    = $true
            })
    }

    $releaseIndex = Get-GitHubReleaseIndex -Repository $Repository
    $outcomes = @(foreach ($version in $versions) {
            Invoke-MarketplaceVersionCheck -Version $version -Allowlist $allowlist -State $state `
                -ReleaseIndex $releaseIndex -AcceptedSigners $acceptedSigners `
                -Repository $Repository -ExtensionId $ExtensionId -WorkDirectory $WorkDirectory
        })

    $mismatches = @($outcomes | Where-Object { $_.Outcome -eq 'mismatch' })
    $listedVersions = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($version in $versions) {
        [void]$listedVersions.Add([string]$version.Version)
    }
    $nextState = [System.Collections.Generic.Dictionary[string, object]]::new(
        [System.StringComparer]::Ordinal
    )
    foreach ($key in $state.Keys) {
        if ($listedVersions.Contains([string]$key)) {
            $nextState[$key] = $state[$key]
        }
    }
    foreach ($outcome in @($outcomes | Where-Object { $null -ne $_.Record })) {
        $nextState[$outcome.Version] = $outcome.Record
    }

    $status = 'ok'
    if ($mismatches.Count -gt 0) {
        $status = 'mismatch'
    }
    return [pscustomobject]@{
        Status     = $status
        Outcomes   = $outcomes
        Mismatches = $mismatches
        State      = $nextState
        Drill      = [bool]$SimulateUnknownVersion
    }
}

function ConvertTo-WatchReport {
    <#
    .SYNOPSIS
        Builds the JSON report model from a comparison result.
    .OUTPUTS
        [pscustomobject] Report with status, per-version outcomes and mismatches.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Result,

        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$ExtensionId,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$RunUrl = ''
    )

    return [pscustomobject]@{
        schemaVersion = 1
        status        = $Result.Status
        checkedAt     = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
        repository    = $Repository
        extension     = $ExtensionId
        issueTitle    = $script:IssueTitle
        drill         = [bool]$Result.Drill
        runUrl        = $RunUrl
        versions      = @($Result.Outcomes | ForEach-Object {
                [pscustomobject]@{
                    version     = $_.Version
                    channel     = $_.Channel
                    outcome     = $_.Outcome
                    method      = $_.Method
                    releaseTag  = $_.ReleaseTag
                    failedCheck = $_.FailedCheck
                    detail      = $_.Detail
                }
            })
        mismatches    = @($Result.Mismatches | ForEach-Object {
                [pscustomobject]@{
                    version   = $_.Version
                    check     = $_.FailedCheck
                    label     = $script:CheckLabels[$_.FailedCheck]
                    simulated = [bool]$_.Simulated
                    detail    = $_.Detail
                }
            })
    }
}

function New-MismatchIssueBody {
    <#
    .SYNOPSIS
        Renders the tracking issue body with only the version, the failed check and the run link.
    .OUTPUTS
        [string] Markdown body.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Mismatches,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$RunUrl
    )

    $rows = @(foreach ($mismatch in $Mismatches) {
            $version = [string]$mismatch.version
            if ($mismatch.simulated) {
                $version = "$version (simulated)"
            }
            "| $version | $($mismatch.label) |"
        })
    $lines = @('| Version | Failed check |', '| --- | --- |') + $rows + @('', "Run: $RunUrl")
    return (($lines -join "`n") + "`n")
}

function Write-WatchResultOutputs {
    <#
    .SYNOPSIS
        Persists one completed watch result only after all mismatch delivery inputs are complete.
    .OUTPUTS
        [pscustomobject] The report that was finalized.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Result,

        [Parameter(Mandatory = $true)]
        [string]$StatePath,

        [Parameter(Mandatory = $true)]
        [string]$ReportDirectory,

        [Parameter(Mandatory = $true)]
        [string]$Repository,

        [Parameter(Mandatory = $true)]
        [string]$ExtensionId,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$RunUrl = ''
    )

    New-Item -ItemType Directory -Force -Path $ReportDirectory | Out-Null
    $reportPath = Join-Path $ReportDirectory 'report.json'
    $issueBodyPath = Join-Path $ReportDirectory 'issue-body.md'
    Remove-Item -LiteralPath $reportPath, $issueBodyPath -Force -ErrorAction SilentlyContinue

    $report = ConvertTo-WatchReport -Result $Result -Repository $Repository `
        -ExtensionId $ExtensionId -RunUrl $RunUrl
    $rows = @($Result.Outcomes | ForEach-Object {
            "| $($_.Version) | $($_.Channel) | $($_.Outcome) | $($_.FailedCheck) |"
        })
    Write-CIStepSummary -Content (
        (@('| Version | Channel | Outcome | Failed check |', '| --- | --- | --- | --- |') + $rows) -join "`n"
    )

    if ($Result.Status -eq 'mismatch') {
        $issueBody = New-MismatchIssueBody -Mismatches $report.mismatches -RunUrl $RunUrl
        Write-WatchTextAtomically -Path $issueBodyPath -Content $issueBody
        if (-not (Test-Path -LiteralPath $issueBodyPath -PathType Leaf) -or
            (Get-Item -LiteralPath $issueBodyPath).Length -eq 0) {
            throw 'The mismatch issue body was not written completely.'
        }
    }

    Write-WatchState -Path $StatePath -Verified $Result.State
    $reportJson = $report | ConvertTo-Json -Depth 6
    Write-WatchTextAtomically -Path $reportPath -Content $reportJson
    return $report
}

#endregion Functions

#region Main Execution

if ($MyInvocation.InvocationName -ne '.') {
    Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force

    $StatePath = [System.IO.Path]::GetFullPath($StatePath)
    $ReportDirectory = [System.IO.Path]::GetFullPath($ReportDirectory)
    $AllowlistPath = [System.IO.Path]::GetFullPath($AllowlistPath)
    $AcceptedSignersPath = [System.IO.Path]::GetFullPath($AcceptedSignersPath)
    $reportPath = Join-Path $ReportDirectory 'report.json'
    $issueBodyPath = Join-Path $ReportDirectory 'issue-body.md'
    $workDirectory = Join-Path $ReportDirectory 'work'

    New-Item -ItemType Directory -Force -Path $ReportDirectory | Out-Null
    # A report from an earlier run must never be read as this run's result.
    Remove-Item -LiteralPath $reportPath, $issueBodyPath -Force -ErrorAction SilentlyContinue

    $exitCode = 1
    try {
        $result = Invoke-MarketplaceReleaseWatch -Repository $Repository -ExtensionId $ExtensionId `
            -AllowlistPath $AllowlistPath -AcceptedSignersPath $AcceptedSignersPath `
            -StatePath $StatePath -WorkDirectory $workDirectory -SimulateUnknownVersion $SimulateUnknownVersion

        $report = Write-WatchResultOutputs -Result $result -StatePath $StatePath `
            -ReportDirectory $ReportDirectory -Repository $Repository `
            -ExtensionId $ExtensionId -RunUrl $RunUrl

        if ($result.Status -eq 'mismatch') {
            Write-CIAnnotation -Level 'Error' -Message "$($script:IssueTitle): $($result.Mismatches.Count) version(s) failed a check. See $reportPath"
            $exitCode = 2
        }
        else {
            Write-Host "All $($result.Outcomes.Count) Marketplace versions are accounted for." -ForegroundColor Green
            $exitCode = 0
        }
    }
    catch {
        Write-CIAnnotation -Level 'Error' -Message "Marketplace release watch failed: $($_.Exception.Message)"
        Write-Error -ErrorAction Continue "Test-MarketplaceReleaseProvenance failed: $($_.Exception.Message)"
        $exitCode = 1
    }
    finally {
        Remove-Item -LiteralPath $workDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
    exit $exitCode
}

#endregion Main Execution
