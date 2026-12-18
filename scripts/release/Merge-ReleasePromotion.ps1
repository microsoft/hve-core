#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Reconciles source-owned files during a release promotion merge.

.DESCRIPTION
    Merges a selected source commit into a release promotion branch. Conflicts
    in exact release-owned files are resolved by release ownership. Conflicts
    in focused plugin manifests are accepted only when the promotion branch
    changed their version fields and the selected source catalog owns the
    resulting manifest membership.

.PARAMETER RepoRoot
    Root directory of the repository.

.PARAMETER SourceRef
    Git reference or commit to merge.

.PARAMETER MergeKind
    Selects base-branch or selected-source ownership rules.

.PARAMETER TargetConfig
    Channel release-please configuration path.

.PARAMETER TargetManifest
    Channel release-please manifest path.

.PARAMETER ExpectedHeadSha
    Optional commit the promotion head must still occupy before merging.

.OUTPUTS
    [pscustomobject] Merge status and reconciled focused manifest paths.

.EXAMPLE
    ./Merge-ReleasePromotion.ps1 -RepoRoot . `
        -SourceRef refs/remotes/origin/release/prerelease -MergeKind Base `
        -TargetConfig release-please-prerelease-config.json `
        -TargetManifest .release-please-prerelease-manifest.json
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$RepoRoot,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$SourceRef,

    [Parameter(Mandatory = $false)]
    [ValidateSet('Base', 'Source')]
    [string]$MergeKind = 'Source',

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetConfig,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$TargetManifest,

    [Parameter(Mandatory = $false)]
    [string]$ExpectedHeadSha = ''
)

$ErrorActionPreference = 'Stop'

function Invoke-GitCommand {
    <#
    .SYNOPSIS
        Runs git without routing output through a shell.

    .PARAMETER RepoRoot
        Repository passed to git with the -C option.

    .PARAMETER Argument
        Exact argument list passed to git.

    .OUTPUTS
        [pscustomobject] Exit code and complete standard output and error.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Argument
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'git'
    $startInfo.UseShellExecute = $false
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $startInfo.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)
    foreach ($item in @('-C', $RepoRoot) + @($Argument)) {
        [void]$startInfo.ArgumentList.Add($item)
    }

    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) {
            throw "Failed to start git in $RepoRoot"
        }
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        $errorTask = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            Output   = $outputTask.GetAwaiter().GetResult()
            Error    = $errorTask.GetAwaiter().GetResult()
        }
    }
    finally {
        $process.Dispose()
    }
}

function Get-GitCommandOutput {
    <#
    .SYNOPSIS
        Runs a git command and requires a successful exit.

    .PARAMETER RepoRoot
        Repository passed to git with the -C option.

    .PARAMETER Argument
        Exact argument list passed to git.

    .OUTPUTS
        [string] Complete standard output.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Argument
    )

    $result = Invoke-GitCommand -RepoRoot $RepoRoot -Argument $Argument
    if ($result.ExitCode -ne 0) {
        $detail = @($result.Error.TrimEnd(), $result.Output.TrimEnd()) |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        $suffix = if ($detail.Count -gt 0) {
            [Environment]::NewLine + ($detail -join [Environment]::NewLine)
        }
        else {
            ''
        }
        throw "git $($Argument -join ' ') failed with exit code $($result.ExitCode)$suffix"
    }
    return $result.Output
}

function Get-NulDelimitedValue {
    <#
    .SYNOPSIS
        Splits git NUL-delimited output without changing path text.

    .PARAMETER Content
        Raw command output.

    .OUTPUTS
        [string[]] Non-empty NUL-delimited values.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content
    )

    if ([string]::IsNullOrEmpty($Content)) {
        return , [string[]]@()
    }
    return , [string[]]@($Content.Split(
            [char]0,
            [System.StringSplitOptions]::RemoveEmptyEntries
        ))
}

function Get-OrdinalSortedString {
    <#
    .SYNOPSIS
        Returns strings in ordinal sorted order.

    .PARAMETER Value
        Strings to sort.

    .OUTPUTS
        [string[]] Ordinal-sorted strings.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Value
    )

    $sorted = [string[]]@($Value)
    [array]::Sort($sorted, [System.StringComparer]::Ordinal)
    return , $sorted
}

function ConvertFrom-StrictJson {
    <#
    .SYNOPSIS
        Parses strict JSON into PowerShell values.

    .PARAMETER Content
        Raw JSON content.

    .OUTPUTS
        [object] Parsed JSON value.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [string]$Content
    )

    $options = [System.Text.Json.JsonDocumentOptions]::new()
    $options.AllowTrailingCommas = $false
    $options.CommentHandling = [System.Text.Json.JsonCommentHandling]::Disallow
    $document = $null
    try {
        $document = [System.Text.Json.JsonDocument]::Parse($Content, $options)
    }
    finally {
        if ($null -ne $document) {
            $document.Dispose()
        }
    }

    $json = ConvertFrom-Json `
        -InputObject $Content `
        -AsHashtable `
        -NoEnumerate `
        -ErrorAction Stop
    return , $json
}

function Get-OrdinalDictionaryMember {
    <#
    .SYNOPSIS
        Reads one dictionary member with an ordinal exact key.

    .PARAMETER Dictionary
        Dictionary to inspect.

    .PARAMETER Name
        Exact key to find.

    .OUTPUTS
        [pscustomobject] Found flag and member value.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Dictionary,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Name
    )

    foreach ($key in $Dictionary.Keys) {
        if ($key -is [string] -and
            [string]::Equals($key, $Name, [System.StringComparison]::Ordinal)) {
            return [pscustomobject]@{
                Found = $true
                Value = $Dictionary[$key]
            }
        }
    }
    return [pscustomobject]@{
        Found = $false
        Value = $null
    }
}

function Test-JsonValueEqual {
    <#
    .SYNOPSIS
        Compares parsed JSON values recursively with strict type semantics.

    .PARAMETER Left
        First parsed JSON value.

    .PARAMETER Right
        Second parsed JSON value.

    .PARAMETER IgnoreTopLevelVersion
        Whether an exact top-level version member is omitted from comparison.

    .OUTPUTS
        [bool] True when the values are strictly equal.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [object]$Left,

        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [object]$Right,

        [Parameter(Mandatory = $false)]
        [bool]$IgnoreTopLevelVersion = $false
    )

    if ($null -eq $Left -or $null -eq $Right) {
        return ($null -eq $Left -and $null -eq $Right)
    }
    if ($Left.GetType() -ne $Right.GetType()) {
        return $false
    }

    if ($Left -is [System.Collections.IDictionary]) {
        $leftEntries = [System.Collections.Generic.Dictionary[string, object]]::new(
            [System.StringComparer]::Ordinal)
        foreach ($key in $Left.Keys) {
            if ($key -isnot [string]) {
                return $false
            }
            if ($IgnoreTopLevelVersion -and
                [string]::Equals($key, 'version', [System.StringComparison]::Ordinal)) {
                continue
            }
            $leftEntries[$key] = $Left[$key]
        }

        $rightEntries = [System.Collections.Generic.Dictionary[string, object]]::new(
            [System.StringComparer]::Ordinal)
        foreach ($key in $Right.Keys) {
            if ($key -isnot [string]) {
                return $false
            }
            if ($IgnoreTopLevelVersion -and
                [string]::Equals($key, 'version', [System.StringComparison]::Ordinal)) {
                continue
            }
            $rightEntries[$key] = $Right[$key]
        }

        if ($leftEntries.Count -ne $rightEntries.Count) {
            return $false
        }
        foreach ($key in $leftEntries.Keys) {
            $rightValue = $null
            if (-not $rightEntries.TryGetValue($key, [ref]$rightValue)) {
                return $false
            }
            if (-not (Test-JsonValueEqual -Left $leftEntries[$key] -Right $rightValue)) {
                return $false
            }
        }
        return $true
    }

    if ($Left -is [System.Collections.IList] -and $Left -isnot [string]) {
        if ($Left.Count -ne $Right.Count) {
            return $false
        }
        for ($index = 0; $index -lt $Left.Count; $index++) {
            if (-not (Test-JsonValueEqual -Left $Left[$index] -Right $Right[$index])) {
                return $false
            }
        }
        return $true
    }

    if ($Left -is [string]) {
        return [string]::Equals($Left, $Right, [System.StringComparison]::Ordinal)
    }
    return [object]::Equals($Left, $Right)
}

function Test-JsonEqualWithoutVersion {
    <#
    .SYNOPSIS
        Compares versioned JSON objects while ignoring only their top-level version.

    .PARAMETER BaselineContent
        Baseline JSON content.

    .PARAMETER CandidateContent
        Candidate JSON content.

    .OUTPUTS
        [bool] True for valid objects that differ only at top-level version.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [string]$BaselineContent,

        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [string]$CandidateContent
    )

    try {
        $baseline = ConvertFrom-StrictJson -Content $BaselineContent
        $candidate = ConvertFrom-StrictJson -Content $CandidateContent
        if ($baseline -isnot [System.Collections.IDictionary] -or
            $candidate -isnot [System.Collections.IDictionary]) {
            return $false
        }

        # Main carries a <next-release>-dev version; release branches carry MAJOR.MINOR.PATCH.
        $versionPattern = '^\d+\.\d+\.\d+(?:-dev)?\z'
        $baselineVersion = Get-OrdinalDictionaryMember -Dictionary $baseline -Name 'version'
        $candidateVersion = Get-OrdinalDictionaryMember -Dictionary $candidate -Name 'version'
        if (-not $baselineVersion.Found -or -not $candidateVersion.Found -or
            $baselineVersion.Value -isnot [string] -or
            $candidateVersion.Value -isnot [string] -or
            $baselineVersion.Value -cnotmatch $versionPattern -or
            $candidateVersion.Value -cnotmatch $versionPattern) {
            return $false
        }

        return Test-JsonValueEqual `
            -Left $baseline `
            -Right $candidate `
            -IgnoreTopLevelVersion $true
    }
    catch {
        return $false
    }
}

function Get-CatalogFocusedManifestPaths {
    <#
    .SYNOPSIS
        Resolves focused plugin manifest paths from marketplace JSON.

    .PARAMETER CatalogJsonContent
        Marketplace catalog JSON content.

    .PARAMETER AllowLegacy
        Accept legacy .github/plugins source locators during a layout transition.

    .OUTPUTS
        [string[]] Ordinal-sorted focused plugin manifest paths.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [string]$CatalogJsonContent,

        [Parameter(Mandatory = $false)]
        [switch]$AllowLegacy
    )

    $catalog = ConvertFrom-StrictJson -Content $CatalogJsonContent
    if ($catalog -isnot [System.Collections.IDictionary]) {
        throw 'Marketplace catalog must be a JSON object'
    }
    $pluginsMember = Get-OrdinalDictionaryMember -Dictionary $catalog -Name 'plugins'
    if (-not $pluginsMember.Found -or $pluginsMember.Value -isnot [array] -or
        $pluginsMember.Value.Count -eq 0) {
        throw 'Marketplace catalog plugins must be a non-empty array'
    }

    $sourceSet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal)
    $manifests = [System.Collections.Generic.List[string]]::new()
    foreach ($plugin in $pluginsMember.Value) {
        if ($plugin -isnot [System.Collections.IDictionary]) {
            throw 'Marketplace catalog plugins entries must be objects'
        }
        $sourceMember = Get-OrdinalDictionaryMember -Dictionary $plugin -Name 'source'
        if (-not $sourceMember.Found -or $sourceMember.Value -isnot [string] -or
            [string]::IsNullOrWhiteSpace($sourceMember.Value)) {
            throw 'Marketplace catalog plugin source must be a non-empty string'
        }

        $source = [string]$sourceMember.Value
        if ($source.Contains('\') -or
            [System.IO.Path]::IsPathRooted($source) -or
            $source -cmatch '^[A-Za-z]:' -or
            $source -cmatch '(^|/)\.\.(/|$)') {
            throw "Marketplace catalog plugin source escapes or is absolute: $source"
        }

        $normalized = (($source -creplace '^(?:\./)+', '').TrimEnd('/'))
        if (-not $sourceSet.Add($normalized)) {
            throw "Marketplace catalog has duplicate plugin source: $normalized"
        }
        if ($normalized -ceq '.') {
            continue
        }
        $validSource = $normalized -cmatch '^plugins/[^/]+$' -or
            ($AllowLegacy -and $normalized -cmatch '^\.github/plugins/[^/]+$')
        if (-not $validSource) {
            throw "Marketplace catalog plugin source is outside the focused owner set: $source"
        }
        $manifests.Add("$normalized/plugin.json")
    }

    return Get-OrdinalSortedString -Value ([string[]]@($manifests))
}

function Get-TreeFocusedManifestPaths {
    <#
    .SYNOPSIS
        Lists exact focused plugin manifests at one commit.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER CommitSha
        Commit to inspect.

    .OUTPUTS
        [string[]] Ordinal-sorted focused plugin manifest paths.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$CommitSha
    )

    $output = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'ls-tree'
        '-r'
        '--name-only'
        '-z'
        $CommitSha
        '--'
        '.github/plugins'
        'plugins'
    )
    [string[]]$treeEntries = Get-NulDelimitedValue -Content $output
    $paths = @(
        $treeEntries |
            Where-Object { $_ -cmatch '^(?:plugins/[^/]+|\.github/plugins/[^/]+)/plugin\.json$' }
    )
    return Get-OrdinalSortedString -Value ([string[]]$paths)
}

function Test-GitObjectPath {
    <#
    .SYNOPSIS
        Tests whether one path exists in a commit.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER CommitSha
        Commit to inspect.

    .PARAMETER Path
        Repository-relative path.

    .OUTPUTS
        [bool] True when the path resolves in the commit.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$CommitSha,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $result = Invoke-GitCommand -RepoRoot $RepoRoot -Argument @(
        'cat-file'
        '-e'
        "${CommitSha}:$Path"
    )
    if ($result.ExitCode -notin @(0, 1, 128)) {
        throw "git cat-file -e failed with exit code $($result.ExitCode)"
    }
    return $result.ExitCode -eq 0
}

function Get-GitBlobContent {
    <#
    .SYNOPSIS
        Reads one Git blob or commit path as exact text.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER Object
        Blob SHA or commit-path expression.

    .OUTPUTS
        [string] Exact blob content.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Object
    )

    return Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'cat-file'
        'blob'
        $Object
    )
}

function Get-ReleaseOwnedFiles {
    <#
    .SYNOPSIS
        Returns the exact release-owned path set for one channel.

    .PARAMETER TargetConfig
        Channel release-please configuration path.

    .PARAMETER TargetManifest
        Channel release-please manifest path.

    .OUTPUTS
        [string[]] Exact release-owned paths.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetConfig,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetManifest
    )

    return [string[]]@(
        'CHANGELOG.md'
        $TargetConfig
        $TargetManifest
        'package.json'
        'package-lock.json'
        'extension/templates/package.template.json'
        'plugin.json'
        '.github/plugin/marketplace.json'
    )
}

function Test-GitAncestor {
    <#
    .SYNOPSIS
        Tests whether one commit is an ancestor of another.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER AncestorSha
        Candidate ancestor commit.

    .PARAMETER DescendantSha
        Candidate descendant commit.

    .OUTPUTS
        [bool] True when the ancestry relation holds.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$AncestorSha,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DescendantSha
    )

    $result = Invoke-GitCommand -RepoRoot $RepoRoot -Argument @(
        'merge-base'
        '--is-ancestor'
        $AncestorSha
        $DescendantSha
    )
    if ($result.ExitCode -eq 0) {
        return $true
    }
    if ($result.ExitCode -eq 1) {
        return $false
    }
    throw "git merge-base --is-ancestor failed with exit code $($result.ExitCode): $($result.Error.TrimEnd())"
}

function Assert-StringSetEqual {
    <#
    .SYNOPSIS
        Requires two path sets to have exactly the same ordinal members.

    .PARAMETER Actual
        Actual members.

    .PARAMETER Expected
        Expected members.

    .PARAMETER Description
        Context included in a mismatch error.

    .OUTPUTS
        None.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Actual,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Expected,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Description
    )

    $actualSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$Actual, [System.StringComparer]::Ordinal)
    $expectedSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$Expected, [System.StringComparer]::Ordinal)
    $unexpected = Get-OrdinalSortedString -Value ([string[]]@(
            $Actual | Where-Object { -not $expectedSet.Contains($_) }
        ))
    $missing = Get-OrdinalSortedString -Value ([string[]]@(
            $Expected | Where-Object { -not $actualSet.Contains($_) }
        ))
    if ($unexpected.Count -gt 0 -or $missing.Count -gt 0) {
        $details = [System.Collections.Generic.List[string]]::new()
        if ($unexpected.Count -gt 0) {
            $details.Add("unexpected: $($unexpected -join ', ')")
        }
        if ($missing.Count -gt 0) {
            $details.Add("missing: $($missing -join ', ')")
        }
        throw "$Description set mismatch ($($details -join ' '))"
    }
}

function Get-UnmergedStageEntry {
    <#
    .SYNOPSIS
        Reads unmerged index entries grouped by path and stage.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .OUTPUTS
        [pscustomobject] Path map of stage entries.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $output = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'ls-files'
        '-u'
        '-z'
    )
    $byPath = [System.Collections.Generic.Dictionary[string, System.Collections.IDictionary]]::new(
        [System.StringComparer]::Ordinal)
    [string[]]$records = Get-NulDelimitedValue -Content $output
    foreach ($record in $records) {
        if ($record -notmatch '(?s)^(?<Mode>[0-7]{6}) (?<Sha>[0-9a-f]{40}) (?<Stage>[123])\t(?<Path>.*)$') {
            throw "Unexpected git ls-files unmerged record: $record"
        }
        $path = $Matches['Path']
        $stages = $null
        if (-not $byPath.TryGetValue($path, [ref]$stages)) {
            $stages = @{}
            $byPath[$path] = $stages
        }
        $stage = [int]$Matches['Stage']
        $stages[$stage] = [ordered]@{
            Mode = $Matches['Mode']
            Sha  = $Matches['Sha']
            Path = $path
        }
    }
    return [pscustomobject]@{ ByPath = $byPath }
}

function Resolve-ReleaseOwnedConflict {
    <#
    .SYNOPSIS
        Resolves one exact release-owned conflict from an existing commit.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER Path
        Exact release-owned path.

    .PARAMETER PreferredSha
        Commit preferred for the path when it exists.

    .PARAMETER FallbackSha
        Current-head commit used when the preferred commit lacks the path.

    .OUTPUTS
        None.
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$PreferredSha,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$FallbackSha
    )

    if (Test-GitObjectPath -RepoRoot $RepoRoot -CommitSha $PreferredSha -Path $Path) {
        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'checkout'
                $PreferredSha
                '--'
                $Path
            ))
        return
    }
    if (Test-GitObjectPath -RepoRoot $RepoRoot -CommitSha $FallbackSha -Path $Path) {
        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'checkout'
                '--ours'
                '--'
                $Path
            ))
        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'add'
                '--'
                $Path
            ))
        return
    }
    [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'rm'
            '-f'
            '--'
            $Path
        ))
}

function Invoke-ReleasePromotionMerge {
    <#
    .SYNOPSIS
        Merges and verifies one release promotion source.

    .DESCRIPTION
        Applies strict source ownership to focused manifest conflicts. A
        rejected merge is aborted before the error is returned.

    .PARAMETER RepoRoot
        Root directory of the repository.

    .PARAMETER SourceRef
        Git reference or commit to merge.

    .PARAMETER MergeKind
        Selects base-branch or selected-source ownership rules.

    .PARAMETER TargetConfig
        Channel release-please configuration path.

    .PARAMETER TargetManifest
        Channel release-please manifest path.

    .PARAMETER ExpectedHeadSha
        Optional commit the promotion head must still occupy before merging.

    .OUTPUTS
        [pscustomobject] Merge status and reconciled focused manifest paths.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SourceRef,

        [Parameter(Mandatory = $false)]
        [ValidateSet('Base', 'Source')]
        [string]$MergeKind = 'Source',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetConfig,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$TargetManifest,

        [Parameter(Mandatory = $false)]
        [string]$ExpectedHeadSha = ''
    )

    $currentHeadSha = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'rev-parse'
            '--verify'
            'HEAD'
        )).Trim()
    if ($currentHeadSha -cnotmatch '^[0-9a-f]{40}$') {
        throw "HEAD did not resolve to one lowercase 40-character commit id: $currentHeadSha"
    }
    if (-not [string]::IsNullOrEmpty($ExpectedHeadSha) -and
        $ExpectedHeadSha -cne $currentHeadSha) {
        throw "Promotion head moved: expected $ExpectedHeadSha but HEAD is $currentHeadSha"
    }

    $refSha = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'rev-parse'
            '--verify'
            "${SourceRef}^{commit}"
        )).Trim()
    if ($refSha -cnotmatch '^[0-9a-f]{40}$') {
        throw "Source reference did not resolve to one lowercase 40-character commit id: $SourceRef"
    }

    if (Test-GitAncestor -RepoRoot $RepoRoot -AncestorSha $refSha -DescendantSha $currentHeadSha) {
        return [pscustomobject]@{
            Merged               = $false
            AlreadyUpToDate      = $true
            PreviousSourceSha    = $refSha
            ReconciledManifests  = @()
            RemovedManifests     = @()
        }
    }

    if (Test-GitAncestor -RepoRoot $RepoRoot -AncestorSha $currentHeadSha -DescendantSha $refSha) {
        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'merge'
                '--no-edit'
                $refSha
            ))
        return [pscustomobject]@{
            Merged               = $true
            AlreadyUpToDate      = $false
            PreviousSourceSha    = $currentHeadSha
            ReconciledManifests  = @()
            RemovedManifests     = @()
        }
    }

    $mergeBaseOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
        'merge-base'
        '--all'
        $currentHeadSha
        $refSha
    )
    $mergeBases = @(
        $mergeBaseOutput -split "`n" |
            ForEach-Object { $_.TrimEnd("`r") } |
            Where-Object { $_ }
    )
    if ($mergeBases.Count -ne 1 -or $mergeBases[0] -cnotmatch '^[0-9a-f]{40}$') {
        throw 'Promotion histories are ambiguous or unrelated because merge-base did not return exactly one commit'
    }
    $previousSourceSha = $mergeBases[0]

    $mergeResult = Invoke-GitCommand -RepoRoot $RepoRoot -Argument @(
        'merge'
        '--no-edit'
        $refSha
    )
    if ($mergeResult.ExitCode -eq 0) {
        return [pscustomobject]@{
            Merged               = $true
            AlreadyUpToDate      = $false
            PreviousSourceSha    = $previousSourceSha
            ReconciledManifests  = @()
            RemovedManifests     = @()
        }
    }

    $mergeHead = Invoke-GitCommand -RepoRoot $RepoRoot -Argument @(
        'rev-parse'
        '-q'
        '--verify'
        'MERGE_HEAD'
    )
    if ($mergeHead.ExitCode -ne 0) {
        $detail = @($mergeResult.Error.TrimEnd(), $mergeResult.Output.TrimEnd()) |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        throw "git merge failed without entering merge state$(
            if ($detail.Count -gt 0) {
                [Environment]::NewLine + ($detail -join [Environment]::NewLine)
            }
        )"
    }

    try {
        $unmergedOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'diff'
            '--name-only'
            '--diff-filter=U'
            '-z'
        )
        [string[]]$unmergedPaths = Get-NulDelimitedValue -Content $unmergedOutput
        $releaseOwnedFiles = [string[]]@(Get-ReleaseOwnedFiles `
                -TargetConfig $TargetConfig `
                -TargetManifest $TargetManifest)
        $releaseOwnedSet = [System.Collections.Generic.HashSet[string]]::new(
            $releaseOwnedFiles, [System.StringComparer]::Ordinal)
        $releaseConflicts = [System.Collections.Generic.List[string]]::new()
        $focusedConflicts = [System.Collections.Generic.List[string]]::new()
        $unexpectedConflicts = [System.Collections.Generic.List[string]]::new()
        foreach ($path in $unmergedPaths) {
            if ($releaseOwnedSet.Contains($path)) {
                $releaseConflicts.Add($path)
            }
            elseif ($path -cmatch '^(?:plugins/[^/]+|\.github/plugins/[^/]+)/plugin\.json$') {
                $focusedConflicts.Add($path)
            }
            else {
                $unexpectedConflicts.Add($path)
            }
        }
        if ($unexpectedConflicts.Count -gt 0) {
            $unexpected = Get-OrdinalSortedString -Value ([string[]]@($unexpectedConflicts))
            throw "Merge conflicts outside exact release-owned and focused manifest paths: $($unexpected -join ', ')"
        }

        $stageState = Get-UnmergedStageEntry -RepoRoot $RepoRoot
        $reconciledManifests = [System.Collections.Generic.List[string]]::new()
        $removedManifests = [System.Collections.Generic.List[string]]::new()

        if ($MergeKind -eq 'Base') {
            foreach ($path in $focusedConflicts) {
                $stages = $null
                if (-not $stageState.ByPath.TryGetValue($path, [ref]$stages)) {
                    throw "Focused manifest base conflict has no unmerged stage entries: $path"
                }
                $incomingPath = ''
                if (Test-GitObjectPath `
                        -RepoRoot $RepoRoot `
                        -CommitSha $refSha `
                        -Path $path) {
                    $incomingPath = $path
                }
                elseif ($path.StartsWith('plugins/', [System.StringComparison]::Ordinal)) {
                    $legacyPath = ".github/$path"
                    if (Test-GitObjectPath `
                                -RepoRoot $RepoRoot `
                                -CommitSha $refSha `
                                -Path $legacyPath) {
                        $incomingPath = $legacyPath
                    }
                }

                if (-not $incomingPath -and $stages.Contains(3)) {
                    $matchingIncomingPaths = [System.Collections.Generic.List[string]]::new()
                    [string[]]$incomingFocusedPaths = Get-TreeFocusedManifestPaths `
                        -RepoRoot $RepoRoot `
                        -CommitSha $refSha
                    foreach ($candidatePath in $incomingFocusedPaths) {
                        $candidateSha = (Get-GitCommandOutput `
                                    -RepoRoot $RepoRoot `
                                    -Argument @(
                                        'rev-parse'
                                        '--verify'
                                        "${refSha}:$candidatePath"
                                    )).Trim()
                        if ([string]::Equals(
                                    $stages[3].Sha,
                                    $candidateSha,
                                    [System.StringComparison]::Ordinal
                                )) {
                                $matchingIncomingPaths.Add($candidatePath)
                        }
                    }
                    if ($matchingIncomingPaths.Count -ne 1) {
                        throw "Focused manifest stage 3 resolves to $(
                                $matchingIncomingPaths.Count
                        ) incoming base manifests: $path"
                    }
                    $incomingPath = $matchingIncomingPaths[0]
                }

                if (-not $incomingPath) {
                    if (-not $stages.Contains(1) -or -not $stages.Contains(2)) {
                        throw "Focused manifest base deletion lacks stage 1 or stage 2: $path"
                    }
                    $baseContent = Get-GitBlobContent -RepoRoot $RepoRoot -Object $stages[1].Sha
                    $oursContent = Get-GitBlobContent -RepoRoot $RepoRoot -Object $stages[2].Sha
                    if (-not (Test-JsonEqualWithoutVersion `
                                -BaselineContent $baseContent `
                                -CandidateContent $oursContent)) {
                        throw "Promotion head changed retired focused manifest content beyond version: $path"
                    }
                    [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                            'rm'
                            '-f'
                            '--'
                            $path
                        ))
                }
                else {
                    if (-not $stages.Contains(1) -or -not $stages.Contains(3)) {
                        throw "Focused manifest base conflict lacks stage 1 or stage 3: $path"
                    }
                    $incomingBlobSha = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                            'rev-parse'
                            '--verify'
                            "${refSha}:$incomingPath"
                        )).Trim()
                    if ($stages[3].Sha -cne $incomingBlobSha) {
                        throw "Focused manifest stage 3 does not match incoming base path $incomingPath`: $path"
                    }
                    $baseContent = Get-GitBlobContent -RepoRoot $RepoRoot -Object $stages[1].Sha
                    $theirsContent = Get-GitBlobContent -RepoRoot $RepoRoot -Object $stages[3].Sha
                    if (-not (Test-JsonEqualWithoutVersion `
                                -BaselineContent $baseContent `
                                -CandidateContent $theirsContent)) {
                        throw "Focused manifest has a base-branch content conflict: $path"
                    }

                    if (Test-GitObjectPath `
                            -RepoRoot $RepoRoot `
                            -CommitSha $currentHeadSha `
                            -Path $path) {
                        if (-not $stages.Contains(2)) {
                            throw "Focused manifest base conflict lacks stage 2: $path"
                        }
                        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                                'checkout'
                                '--ours'
                                '--'
                                $path
                            ))
                        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                                'add'
                                '--'
                                $path
                            ))
                    }
                    else {
                        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                                'rm'
                                '-f'
                                '--'
                                $path
                            ))
                    }
                }
            }
            foreach ($path in $releaseConflicts) {
                Resolve-ReleaseOwnedConflict `
                    -RepoRoot $RepoRoot `
                    -Path $path `
                    -PreferredSha $refSha `
                    -FallbackSha $currentHeadSha
            }
        }
        else {
            $previousCatalogPath = '.github/plugin/marketplace.json'
            $previousCatalogContent = Get-GitBlobContent `
                -RepoRoot $RepoRoot `
                -Object "${previousSourceSha}:$previousCatalogPath"
            $sourceCatalogContent = Get-GitBlobContent `
                -RepoRoot $RepoRoot `
                -Object "${refSha}:$previousCatalogPath"
            [string[]]$previousCatalogFocused = Get-CatalogFocusedManifestPaths `
                -CatalogJsonContent $previousCatalogContent `
                -AllowLegacy
            [string[]]$sourceCatalogFocused = Get-CatalogFocusedManifestPaths `
                -CatalogJsonContent $sourceCatalogContent
            [string[]]$previousTreeFocused = Get-TreeFocusedManifestPaths `
                -RepoRoot $RepoRoot `
                -CommitSha $previousSourceSha
            [string[]]$headTreeFocused = Get-TreeFocusedManifestPaths `
                -RepoRoot $RepoRoot `
                -CommitSha $currentHeadSha
            [string[]]$sourceTreeFocused = Get-TreeFocusedManifestPaths `
                -RepoRoot $RepoRoot `
                -CommitSha $refSha

            Assert-StringSetEqual `
                -Actual $sourceTreeFocused `
                -Expected $sourceCatalogFocused `
                -Description 'Selected source focused tree and catalog'
            Assert-StringSetEqual `
                -Actual $previousTreeFocused `
                -Expected $previousCatalogFocused `
                -Description 'Previous source focused tree and catalog'
            Assert-StringSetEqual `
                -Actual $headTreeFocused `
                -Expected $previousTreeFocused `
                -Description 'Promotion head and previous source focused trees'

            foreach ($path in $previousTreeFocused) {
                $previousContent = Get-GitBlobContent `
                    -RepoRoot $RepoRoot `
                    -Object "${previousSourceSha}:$path"
                $headContent = Get-GitBlobContent `
                    -RepoRoot $RepoRoot `
                    -Object "${currentHeadSha}:$path"
                if (-not (Test-JsonEqualWithoutVersion `
                            -BaselineContent $previousContent `
                            -CandidateContent $headContent)) {
                    throw "Promotion head changed focused manifest content beyond version: $path"
                }
            }

            $allowedSet = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            foreach ($path in $releaseOwnedFiles) {
                [void]$allowedSet.Add($path)
            }
            foreach ($path in $previousTreeFocused) {
                [void]$allowedSet.Add($path)
            }
            $headDiffOutput = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'diff'
                '--name-only'
                '-z'
                $previousSourceSha
                $currentHeadSha
            )
            [string[]]$headDiffPaths = Get-NulDelimitedValue -Content $headDiffOutput
            $unauthorized = @(
                $headDiffPaths |
                    Where-Object { -not $allowedSet.Contains($_) }
            )
            if ($unauthorized.Count -gt 0) {
                $paths = Get-OrdinalSortedString -Value ([string[]]$unauthorized)
                throw "Promotion head contains unauthorized edits or moved history: $($paths -join ', ')"
            }

            $sourceTreeSet = [System.Collections.Generic.HashSet[string]]::new(
                $sourceTreeFocused, [System.StringComparer]::Ordinal)
            $previousTreeSet = [System.Collections.Generic.HashSet[string]]::new(
                $previousTreeFocused, [System.StringComparer]::Ordinal)
            $previousCatalogSet = [System.Collections.Generic.HashSet[string]]::new(
                $previousCatalogFocused, [System.StringComparer]::Ordinal)
            $sourceCatalogSet = [System.Collections.Generic.HashSet[string]]::new(
                $sourceCatalogFocused, [System.StringComparer]::Ordinal)

            foreach ($path in $focusedConflicts) {
                $stages = $null
                if (-not $stageState.ByPath.TryGetValue($path, [ref]$stages)) {
                    throw "Focused manifest conflict has no unmerged stage entries: $path"
                }
                if ($sourceTreeSet.Contains($path)) {
                    if (-not $sourceCatalogSet.Contains($path) -or
                        -not $stages.Contains(3)) {
                        throw "Selected source does not own active focused manifest conflict: $path"
                    }
                    $sourceBlobSha = (Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                            'rev-parse'
                            '--verify'
                            "${refSha}:$path"
                        )).Trim()
                    if ($stages[3].Sha -cne $sourceBlobSha) {
                        throw "Stage 3 does not match the selected source for focused manifest: $path"
                    }

                    if ($stages.Contains(1) -and $stages.Contains(2)) {
                        $baseContent = Get-GitBlobContent `
                            -RepoRoot $RepoRoot `
                            -Object $stages[1].Sha
                        $oursContent = Get-GitBlobContent `
                            -RepoRoot $RepoRoot `
                            -Object $stages[2].Sha
                        if (-not (Test-JsonEqualWithoutVersion `
                                    -BaselineContent $baseContent `
                                    -CandidateContent $oursContent)) {
                            throw "Promotion head changed conflicted focused manifest content beyond version: $path"
                        }
                    }
                    elseif (-not $stages.Contains(1) -and $stages.Contains(2)) {
                        throw "Selected source and promotion head added the same focused manifest: $path"
                    }

                    [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                            'checkout'
                            $refSha
                            '--'
                            $path
                        ))
                    $reconciledManifests.Add($path)
                }
                else {
                    if (-not $previousTreeSet.Contains($path) -or
                        -not $previousCatalogSet.Contains($path) -or
                        $sourceCatalogSet.Contains($path) -or
                        (Test-GitObjectPath `
                            -RepoRoot $RepoRoot `
                            -CommitSha $refSha `
                            -Path $path)) {
                        throw "Focused manifest retirement is not source-owned: $path"
                    }
                    $previousContent = Get-GitBlobContent `
                        -RepoRoot $RepoRoot `
                        -Object "${previousSourceSha}:$path"
                    $headContent = Get-GitBlobContent `
                        -RepoRoot $RepoRoot `
                        -Object "${currentHeadSha}:$path"
                    if (-not (Test-JsonEqualWithoutVersion `
                                -BaselineContent $previousContent `
                                -CandidateContent $headContent)) {
                        throw "Promotion head changed retired focused manifest content beyond version: $path"
                    }
                    [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                            'rm'
                            '-f'
                            '--'
                            $path
                        ))
                    $removedManifests.Add($path)
                }
            }

            $retiredFocused = [string[]]@(
                $previousTreeFocused |
                    Where-Object { -not $sourceTreeSet.Contains($_) }
            )
            foreach ($path in $retiredFocused) {
                if ($sourceCatalogSet.Contains($path)) {
                    throw "Retired focused manifest remains in the selected source catalog: $path"
                }
                if ((Test-Path -LiteralPath (Join-Path $RepoRoot $path)) -or
                    -not [string]::IsNullOrEmpty((Get-GitCommandOutput `
                                -RepoRoot $RepoRoot `
                                -Argument @('ls-files', '-z', '--', $path)))) {
                    throw "Retired focused manifest remains after source reconciliation: $path"
                }
            }

            foreach ($path in $releaseConflicts) {
                Resolve-ReleaseOwnedConflict `
                    -RepoRoot $RepoRoot `
                    -Path $path `
                    -PreferredSha $refSha `
                    -FallbackSha $currentHeadSha
            }
        }

        $remainingUnmerged = Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
            'diff'
            '--name-only'
            '--diff-filter=U'
        )
        if (-not [string]::IsNullOrEmpty($remainingUnmerged.Trim())) {
            throw "Unmerged paths remain after release promotion reconciliation: $($remainingUnmerged.Trim())"
        }
        [void](Get-GitCommandOutput -RepoRoot $RepoRoot -Argument @(
                'commit'
                '--no-edit'
            ))

        return [pscustomobject]@{
            Merged               = $true
            AlreadyUpToDate      = $false
            PreviousSourceSha    = $previousSourceSha
            ReconciledManifests  = Get-OrdinalSortedString `
                -Value ([string[]]@($reconciledManifests))
            RemovedManifests     = Get-OrdinalSortedString `
                -Value ([string[]]@($removedManifests))
        }
    }
    catch {
        $originalError = $_
        $abortResult = Invoke-GitCommand -RepoRoot $RepoRoot -Argument @(
            'merge'
            '--abort'
        )
        if ($abortResult.ExitCode -ne 0) {
            throw "Release promotion reconciliation failed and git merge --abort failed: $(
                $originalError.Exception.Message
            ) $($abortResult.Error.TrimEnd())"
        }
        throw $originalError
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $result = Invoke-ReleasePromotionMerge `
            -RepoRoot $RepoRoot `
            -SourceRef $SourceRef `
            -MergeKind $MergeKind `
            -TargetConfig $TargetConfig `
            -TargetManifest $TargetManifest `
            -ExpectedHeadSha $ExpectedHeadSha
        if ($result.AlreadyUpToDate) {
            Write-Host "Selected source $SourceRef is already merged." -ForegroundColor Green
        }
        else {
            Write-Host "Selected source $SourceRef merged." -ForegroundColor Green
        }
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Merge-ReleasePromotion failed: $($_.Exception.Message)"
        exit 1
    }
}
