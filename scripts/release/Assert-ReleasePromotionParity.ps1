#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Verifies the normalized release promotion working tree.

.DESCRIPTION
    Checks that a promotion working tree contains no untracked files, has exact
    source-owned focused manifest membership, and differs from the selected
    source only in exact release-owned files and normalized version fields.

.PARAMETER RepoRoot
    Root directory of the repository.

.PARAMETER SourceSha
    Selected source commit that owns plugin membership and manifest content.

.PARAMETER TargetConfig
    Channel release-please configuration path.

.PARAMETER TargetManifest
    Channel release-please manifest path.

.PARAMETER TargetVersion
    Version required across shared files and focused manifests.

.OUTPUTS
    [pscustomobject] Selected source, target version, and focused manifest count.

.EXAMPLE
    ./Assert-ReleasePromotionParity.ps1 -RepoRoot . `
        -SourceSha 0123456789012345678901234567890123456789 `
        -TargetConfig release-please-config.json `
        -TargetManifest .release-please-manifest.json `
        -TargetVersion 3.4.0
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$RepoRoot,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[0-9a-f]{40}\z')]
    [string]$SourceSha,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetConfig,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetManifest,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^\d+\.\d+\.\d+\z')]
    [string]$TargetVersion
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'Merge-ReleasePromotion.ps1') `
    -RepoRoot $RepoRoot `
    -SourceRef $SourceSha `
    -MergeKind Source `
    -TargetConfig $TargetConfig `
    -TargetManifest $TargetManifest

function Get-ReleasePromotionJson {
    <#
    .SYNOPSIS
        Reads one required repository JSON object.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER Path
        Repository-relative JSON path.

    .OUTPUTS
        [System.Collections.IDictionary] Parsed JSON object.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $fullPath = Join-Path $RepoRoot $Path
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        throw "Release promotion JSON file is missing: $Path"
    }
    $json = Get-Content -LiteralPath $fullPath -Raw -ErrorAction Stop |
        ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
    if ($json -isnot [System.Collections.IDictionary]) {
        throw "Release promotion JSON must be an object: $Path"
    }
    return $json
}

function Assert-ReleasePromotionVersion {
    <#
    .SYNOPSIS
        Requires one parsed version field to equal the target version.

    .PARAMETER Path
        Repository-relative path used in an error.

    .PARAMETER Member
        JSON member name used in an error.

    .PARAMETER Actual
        Parsed field value.

    .PARAMETER Expected
        Required version.

    .OUTPUTS
        None.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Member,

        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [object]$Actual,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Expected
    )

    if ($Actual -isnot [string] -or $Actual -cne $Expected) {
        throw "$Path $Member is '$Actual' but expected '$Expected'"
    }
}

function Get-WorkingFocusedManifestPaths {
    <#
    .SYNOPSIS
        Lists exact focused manifests present in the working tree and index.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .OUTPUTS
        [pscustomobject] Tracked and on-disk focused manifest path arrays.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $trackedOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'ls-files'
        '-z'
        '--'
        '.github/plugins'
        'plugins'
    )
    [string[]]$trackedEntries = Get-NulDelimitedValue -Content $trackedOutput
    $tracked = @(
        $trackedEntries |
            Where-Object { $_ -cmatch '^(?:plugins/[^/]+|\.github/plugins/[^/]+)/plugin\.json$' }
    )
    foreach ($path in $tracked) {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $path) -PathType Leaf)) {
            throw "Tracked focused manifest is missing from the working tree: $path"
        }
    }

    $disk = [System.Collections.Generic.List[string]]::new()
    foreach ($root in @(
            [pscustomobject]@{ Relative = 'plugins'; Full = (Join-Path $RepoRoot 'plugins') }
            [pscustomobject]@{ Relative = '.github/plugins'; Full = (Join-Path $RepoRoot '.github/plugins') }
        )) {
        if (Test-Path -LiteralPath $root.Full -PathType Container) {
            foreach ($directory in (Get-ChildItem -LiteralPath $root.Full -Directory -Force)) {
                $manifest = Join-Path $directory.FullName 'plugin.json'
                if (Test-Path -LiteralPath $manifest -PathType Leaf) {
                    $disk.Add("$($root.Relative)/$($directory.Name)/plugin.json")
                }
            }
        }
    }

    return [pscustomobject]@{
        Tracked = Get-OrdinalSortedString -Value ([string[]]$tracked)
        Disk    = Get-OrdinalSortedString -Value ([string[]]@($disk))
    }
}

function Assert-ReleasePromotionParity {
    <#
    .SYNOPSIS
        Verifies the normalized release promotion working tree.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER SourceSha
        Selected source commit that owns plugin membership and content.

    .PARAMETER TargetConfig
        Channel release-please configuration path.

    .PARAMETER TargetManifest
        Channel release-please manifest path.

    .PARAMETER TargetVersion
        Required normalized version.

    .OUTPUTS
        [pscustomobject] Verification summary.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[0-9a-f]{40}\z')]
        [string]$SourceSha,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetConfig,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetManifest,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^\d+\.\d+\.\d+\z')]
        [string]$TargetVersion
    )

    $resolvedSourceSha = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'rev-parse'
            '--verify'
            "${SourceSha}^{commit}"
        )).Trim()
    if ($resolvedSourceSha -cne $SourceSha) {
        throw "Selected source $SourceSha did not resolve to itself"
    }

    $untrackedOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'ls-files'
        '--others'
        '--exclude-standard'
        '-z'
    )
    [string[]]$untrackedPaths = Get-NulDelimitedValue -Content $untrackedOutput
    $untracked = Get-OrdinalSortedString -Value $untrackedPaths
    if ($untracked.Count -gt 0) {
        throw "Release promotion working tree has untracked files: $($untracked -join ', ')"
    }

    $sourceCatalogContent = Get-GitBlobContent `
        -RepoRoot $RepoRoot `
        -Object "${SourceSha}:.github/plugin/marketplace.json"
    [string[]]$sourceCatalogFocused = Get-CatalogFocusedManifestPaths `
        -CatalogJsonContent $sourceCatalogContent
    $workingFocused = Get-WorkingFocusedManifestPaths -RepoRoot $RepoRoot
    Assert-StringSetEqual `
        -Actual $workingFocused.Tracked `
        -Expected $sourceCatalogFocused `
        -Description 'Working-tree tracked focused manifests and selected source catalog'
    Assert-StringSetEqual `
        -Actual $workingFocused.Disk `
        -Expected $sourceCatalogFocused `
        -Description 'Working-tree focused manifests and selected source catalog'

    $releaseOwnedFiles = [string[]]@(Get-ReleaseOwnedFiles `
            -TargetConfig $TargetConfig `
            -TargetManifest $TargetManifest)
    $allowedSet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal)
    foreach ($path in $releaseOwnedFiles) {
        [void]$allowedSet.Add($path)
    }
    foreach ($path in $sourceCatalogFocused) {
        [void]$allowedSet.Add($path)
    }
    $diffOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'diff'
        '--name-only'
        '-z'
        $SourceSha
    )
    [string[]]$diffPaths = Get-NulDelimitedValue -Content $diffOutput
    $unexpected = Get-OrdinalSortedString -Value ([string[]]@(
            $diffPaths |
                Where-Object { -not $allowedSet.Contains($_) }
        ))
    if ($unexpected.Count -gt 0) {
        throw "Release promotion differs outside exact owned paths: $($unexpected -join ', ')"
    }

    foreach ($path in $sourceCatalogFocused) {
        $sourceEntry = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'ls-tree'
                $SourceSha
                '--'
                $path
            )).Trim()
        if ($sourceEntry -notmatch '^(?<Mode>[0-7]{6}) blob [0-9a-f]{40}\t' +
            [regex]::Escape($path) + '$') {
            throw "Selected source focused manifest has no exact Git tree entry: $path"
        }
        $sourceMode = $Matches['Mode']
        $indexEntry = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'ls-files'
                '--stage'
                '--'
                $path
            )).Trim()
        if ($indexEntry -notmatch '^(?<Mode>[0-7]{6}) [0-9a-f]{40} 0\t' +
            [regex]::Escape($path) + '$') {
            throw "Working index focused manifest has no exact stage-0 entry: $path"
        }
        $indexMode = $Matches['Mode']
        if ($indexMode -cne $sourceMode) {
            throw "Focused manifest index mode differs from selected source ($sourceMode -> $indexMode): $path"
        }
        $workingDiff = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'diff'
                '--raw'
                '--no-abbrev'
                $SourceSha
                '--'
                $path
            )).Trim()
        if ($workingDiff -and
            ($workingDiff -notmatch '^:' + $sourceMode +
                ' (?<WorkingMode>[0-7]{6}) ')) {
            throw "Focused manifest working-tree diff has no parseable modes: $path"
        }
        if ($workingDiff -and $Matches['WorkingMode'] -cne $sourceMode) {
            throw "Focused manifest working-tree mode differs from selected source ($sourceMode -> $(
                $Matches['WorkingMode']
            )): $path"
        }
        $sourceContent = Get-GitBlobContent `
            -RepoRoot $RepoRoot `
            -Object "${SourceSha}:$path"
        $workingPath = Join-Path $RepoRoot $path
        $workingContent = Get-Content -LiteralPath $workingPath -Raw -ErrorAction Stop
        if (-not (Test-JsonEqualWithoutVersion `
                    -BaselineContent $sourceContent `
                    -CandidateContent $workingContent)) {
            throw "Focused manifest differs from selected source beyond top-level version: $path"
        }
        $manifest = $workingContent |
            ConvertFrom-Json -AsHashtable -NoEnumerate -ErrorAction Stop
        $versionMember = Get-OrdinalDictionaryMember -Dictionary $manifest -Name 'version'
        Assert-ReleasePromotionVersion `
            -Path $path `
            -Member 'version' `
            -Actual $(if ($versionMember.Found) { $versionMember.Value } else { $null }) `
            -Expected $TargetVersion
    }

    $package = Get-ReleasePromotionJson -RepoRoot $RepoRoot -Path 'package.json'
    $packageVersion = Get-OrdinalDictionaryMember -Dictionary $package -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path 'package.json' `
        -Member 'version' `
        -Actual $packageVersion.Value `
        -Expected $TargetVersion

    $lock = Get-ReleasePromotionJson -RepoRoot $RepoRoot -Path 'package-lock.json'
    $lockVersion = Get-OrdinalDictionaryMember -Dictionary $lock -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path 'package-lock.json' `
        -Member 'version' `
        -Actual $lockVersion.Value `
        -Expected $TargetVersion
    $packagesMember = Get-OrdinalDictionaryMember -Dictionary $lock -Name 'packages'
    if (-not $packagesMember.Found -or
        $packagesMember.Value -isnot [System.Collections.IDictionary]) {
        throw 'package-lock.json packages must be an object'
    }
    $rootPackageMember = Get-OrdinalDictionaryMember `
        -Dictionary $packagesMember.Value `
        -Name ''
    if (-not $rootPackageMember.Found -or
        $rootPackageMember.Value -isnot [System.Collections.IDictionary]) {
        throw 'package-lock.json packages[""] must be an object'
    }
    $rootPackageVersion = Get-OrdinalDictionaryMember `
        -Dictionary $rootPackageMember.Value `
        -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path 'package-lock.json' `
        -Member 'packages[""].version' `
        -Actual $rootPackageVersion.Value `
        -Expected $TargetVersion

    $extension = Get-ReleasePromotionJson `
        -RepoRoot $RepoRoot `
        -Path 'extension/templates/package.template.json'
    $extensionVersion = Get-OrdinalDictionaryMember -Dictionary $extension -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path 'extension/templates/package.template.json' `
        -Member 'version' `
        -Actual $extensionVersion.Value `
        -Expected $TargetVersion

    $plugin = Get-ReleasePromotionJson -RepoRoot $RepoRoot -Path 'plugin.json'
    $pluginVersion = Get-OrdinalDictionaryMember -Dictionary $plugin -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path 'plugin.json' `
        -Member 'version' `
        -Actual $pluginVersion.Value `
        -Expected $TargetVersion

    $catalog = Get-ReleasePromotionJson `
        -RepoRoot $RepoRoot `
        -Path '.github/plugin/marketplace.json'
    $metadataMember = Get-OrdinalDictionaryMember -Dictionary $catalog -Name 'metadata'
    if (-not $metadataMember.Found -or
        $metadataMember.Value -isnot [System.Collections.IDictionary]) {
        throw '.github/plugin/marketplace.json metadata must be an object'
    }
    $catalogMetadataVersion = Get-OrdinalDictionaryMember `
        -Dictionary $metadataMember.Value `
        -Name 'version'
    Assert-ReleasePromotionVersion `
        -Path '.github/plugin/marketplace.json' `
        -Member 'metadata.version' `
        -Actual $catalogMetadataVersion.Value `
        -Expected $TargetVersion
    $pluginsMember = Get-OrdinalDictionaryMember -Dictionary $catalog -Name 'plugins'
    if (-not $pluginsMember.Found -or $pluginsMember.Value -isnot [array] -or
        $pluginsMember.Value.Count -eq 0) {
        throw '.github/plugin/marketplace.json plugins must be a non-empty array'
    }
    for ($index = 0; $index -lt $pluginsMember.Value.Count; $index++) {
        $entry = $pluginsMember.Value[$index]
        if ($entry -isnot [System.Collections.IDictionary]) {
            throw ".github/plugin/marketplace.json plugins[$index] must be an object"
        }
        $entryVersion = Get-OrdinalDictionaryMember -Dictionary $entry -Name 'version'
        Assert-ReleasePromotionVersion `
            -Path '.github/plugin/marketplace.json' `
            -Member "plugins[$index].version" `
            -Actual $entryVersion.Value `
            -Expected $TargetVersion
    }

    return [pscustomobject]@{
        SourceSha              = $SourceSha
        TargetVersion          = $TargetVersion
        FocusedManifestCount   = $sourceCatalogFocused.Count
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        Assert-ReleasePromotionParity `
            -RepoRoot $RepoRoot `
            -SourceSha $SourceSha `
            -TargetConfig $TargetConfig `
            -TargetManifest $TargetManifest `
            -TargetVersion $TargetVersion | Out-Null
        Write-Host 'Release promotion parity verified.' -ForegroundColor Green
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Assert-ReleasePromotionParity failed: $($_.Exception.Message)"
        exit 1
    }
}
