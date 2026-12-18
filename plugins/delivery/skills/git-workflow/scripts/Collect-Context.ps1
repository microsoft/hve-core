#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Collects local branch context for a pull request.
.DESCRIPTION
    Reports branch, divergence, commits, changed files, diff statistics, worktree state, and pull
    request templates without fetching or changing git state.
.PARAMETER Base
    Base branch or ref. Use auto to resolve the local remote default branch.
.EXAMPLE
    ./Collect-Context.ps1 -Base origin/main
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateNotNullOrEmpty()]
    [string]$Base = 'auto'
)

$ErrorActionPreference = 'Stop'

#region Functions

function Invoke-GitText {
    <#
    .SYNOPSIS
        Runs git and returns its text output.
    .PARAMETER ArgumentList
        Arguments passed to git.
    .PARAMETER AllowFailure
        Returns an empty string instead of throwing when git exits unsuccessfully.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$ArgumentList,

        [Parameter(Mandatory = $false)]
        [switch]$AllowFailure
    )

    $PrevLazyFetch = $env:GIT_NO_LAZY_FETCH
    $env:GIT_NO_LAZY_FETCH = '1'
    try {
        $Output = (& git @ArgumentList 2>$null) -join [Environment]::NewLine
        if ($LASTEXITCODE -ne 0) {
            if ($AllowFailure) {
                return ''
            }
            throw "Git command failed: git $($ArgumentList -join ' ')"
        }
        return $Output.TrimEnd()
    }
    finally {
        $env:GIT_NO_LAZY_FETCH = $PrevLazyFetch
    }
}

function Test-GitRef {
    <#
    .SYNOPSIS
        Tests whether a local git commit ref exists.
    .PARAMETER Ref
        Ref to verify.
    .OUTPUTS
        System.Boolean
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Ref
    )

    & git rev-parse --verify "$Ref`^{commit}" *> $null
    return $LASTEXITCODE -eq 0
}

function Resolve-DefaultBase {
    <#
    .SYNOPSIS
        Resolves the local remote default branch.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $SymbolicRef = Invoke-GitText -ArgumentList @(
        'symbolic-ref', '--quiet', 'refs/remotes/origin/HEAD'
    ) -AllowFailure
    if ($SymbolicRef) {
        return $SymbolicRef -replace '^refs/remotes/', ''
    }
    if (Test-GitRef -Ref 'origin/main') {
        return 'origin/main'
    }
    if (Test-GitRef -Ref 'main') {
        return 'main'
    }
    throw 'Unable to resolve the remote default branch. Pass -Base REF.'
}

function Resolve-BaseRef {
    <#
    .SYNOPSIS
        Resolves a requested base to a local git ref.
    .PARAMETER RequestedRef
        Branch name or git ref requested by the caller.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RequestedRef
    )

    $Candidates = @($RequestedRef)
    if ($RequestedRef -notmatch '[/\\]' -and $RequestedRef -notlike 'refs/*') {
        $Candidates = @("origin/$RequestedRef", $RequestedRef)
    }
    foreach ($Candidate in $Candidates) {
        if (Test-GitRef -Ref $Candidate) {
            return $Candidate
        }
    }
    throw "Base ref '$RequestedRef' is unavailable locally. Fetch it or pass another ref."
}

function Get-PullRequestBaseName {
    <#
    .SYNOPSIS
        Converts a local remote-tracking ref to a pull request base branch name.
    .PARAMETER BaseRef
        Resolved local base ref.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$BaseRef
    )

    return $BaseRef -replace '^refs/remotes/', '' -replace '^origin/', ''
}

function Test-IsReparsePoint {
    <#
    .SYNOPSIS
        Tests whether a filesystem entry is a symbolic link or reparse point.
    .PARAMETER Item
        Filesystem entry to inspect.
    .OUTPUTS
        System.Boolean
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.FileSystemInfo]$Item
    )

    if ($null -ne $Item.LinkTarget) {
        return $true
    }
    if ([int]$Item.Attributes -eq -1) {
        return $true
    }
    return $Item.Attributes.HasFlag([System.IO.FileAttributes]::ReparsePoint)
}

function Resolve-CanonicalPath {
    <#
    .SYNOPSIS
        Resolves symbolic links along a path to a canonical filesystem path.
    .PARAMETER Path
        Filesystem path to canonicalize.
    .PARAMETER Depth
        Internal recursion guard for chained link targets.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory = $false)]
        [int]$Depth = 0
    )

    $FullPath = [System.IO.Path]::GetFullPath($Path)
    $Root = [System.IO.Path]::GetPathRoot($FullPath)
    $Remainder = $FullPath.Substring($Root.Length)
    $Segments = $Remainder.Split(
        [char[]]@('/', '\'),
        [System.StringSplitOptions]::RemoveEmptyEntries
    )
    $Current = $Root

    foreach ($Segment in $Segments) {
        $Candidate = [System.IO.Path]::Combine($Current, $Segment)
        $Target = $null
        try {
            if ([System.IO.Directory]::Exists($Candidate)) {
                $Target = [System.IO.Directory]::ResolveLinkTarget($Candidate, $true)
            }
            elseif ([System.IO.File]::Exists($Candidate)) {
                $Target = [System.IO.File]::ResolveLinkTarget($Candidate, $true)
            }
        }
        catch {
            $Target = $null
        }
        if ($null -ne $Target) {
            $Resolved = [System.IO.Path]::GetFullPath($Target.FullName)
            if (-not $IsWindows -and $Resolved.StartsWith('//')) {
                $Resolved = '/' + $Resolved.TrimStart('/')
            }
            if ($Depth -lt 8) {
                $Current = Resolve-CanonicalPath -Path $Resolved -Depth ($Depth + 1)
            }
            else {
                $Current = $Resolved
            }
        }
        else {
            $Current = $Candidate
        }
    }

    if ($Current.Length -gt $Root.Length) {
        $Current = $Current.TrimEnd('/', '\')
    }
    return $Current
}

function Test-IsContainedPath {
    <#
    .SYNOPSIS
        Tests whether a canonical path stays within a canonical repository root.
    .PARAMETER CanonicalRoot
        Canonical repository root path.
    .PARAMETER CanonicalPath
        Canonical candidate path.
    .OUTPUTS
        System.Boolean
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$CanonicalRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$CanonicalPath
    )

    $Comparison = if ($IsWindows) {
        [System.StringComparison]::OrdinalIgnoreCase
    }
    else {
        [System.StringComparison]::Ordinal
    }
    $Separator = [System.IO.Path]::DirectorySeparatorChar
    $Prefix = if ($CanonicalRoot.EndsWith($Separator)) {
        $CanonicalRoot
    }
    else {
        "$CanonicalRoot$Separator"
    }
    return $CanonicalPath.Equals($CanonicalRoot, $Comparison) -or
        $CanonicalPath.StartsWith($Prefix, $Comparison)
}

function Get-PullRequestTemplate {
    <#
    .SYNOPSIS
        Finds pull request templates in supported repository locations.
    .PARAMETER RepoRoot
        Absolute repository root.
    .OUTPUTS
        System.String[]
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $CanonicalRoot = Resolve-CanonicalPath -Path $RepoRoot
    $Results = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::Ordinal)
    $RootInfo = [System.IO.DirectoryInfo]::new($RepoRoot)
    $ScanTargets = [System.Collections.Generic.List[hashtable]]::new()
    $null = $ScanTargets.Add(@{ Info = $RootInfo; RelPrefix = '' })

    foreach ($RootEntry in $RootInfo.EnumerateDirectories()) {
        if (Test-IsReparsePoint -Item $RootEntry) {
            continue
        }
        if ($RootEntry.Name.Equals('.github', [System.StringComparison]::OrdinalIgnoreCase) -or
            $RootEntry.Name.Equals('docs', [System.StringComparison]::OrdinalIgnoreCase)) {
            $CanonicalSubdir = Resolve-CanonicalPath -Path $RootEntry.FullName
            if (Test-IsContainedPath -CanonicalRoot $CanonicalRoot -CanonicalPath $CanonicalSubdir) {
                $null = $ScanTargets.Add(@{ Info = $RootEntry; RelPrefix = "$($RootEntry.Name)/" })
            }
        }
    }

    foreach ($Target in $ScanTargets) {
        $ScanInfo = $Target.Info
        $RelPrefix = $Target.RelPrefix

        foreach ($Entry in $ScanInfo.EnumerateFileSystemInfos()) {
            if (Test-IsReparsePoint -Item $Entry) {
                continue
            }
            if ($Entry -is [System.IO.FileInfo] -and
                $Entry.Exists -and
                $Entry.Name.Equals('pull_request_template.md', [System.StringComparison]::OrdinalIgnoreCase)) {
                $CanonicalEntry = Resolve-CanonicalPath -Path $Entry.FullName
                if (Test-IsContainedPath -CanonicalRoot $CanonicalRoot -CanonicalPath $CanonicalEntry) {
                    $null = $Results.Add("$RelPrefix$($Entry.Name)")
                }
                continue
            }
            if ($Entry -is [System.IO.DirectoryInfo] -and
                $Entry.Exists -and
                $Entry.Name.Equals('pull_request_template', [System.StringComparison]::OrdinalIgnoreCase)) {
                $CanonicalTemplateDir = Resolve-CanonicalPath -Path $Entry.FullName
                if (-not (Test-IsContainedPath -CanonicalRoot $CanonicalRoot -CanonicalPath $CanonicalTemplateDir)) {
                    continue
                }
                foreach ($Child in $Entry.EnumerateFileSystemInfos()) {
                    if (Test-IsReparsePoint -Item $Child) {
                        continue
                    }
                    if ($Child -isnot [System.IO.FileInfo] -or -not $Child.Exists) {
                        continue
                    }
                    if ($Child.Name.StartsWith('.')) {
                        continue
                    }
                    if (-not $Child.Name.EndsWith('.md', [System.StringComparison]::OrdinalIgnoreCase)) {
                        continue
                    }
                    $CanonicalChild = Resolve-CanonicalPath -Path $Child.FullName
                    if (Test-IsContainedPath -CanonicalRoot $CanonicalRoot -CanonicalPath $CanonicalChild) {
                        $null = $Results.Add("$RelPrefix$($Entry.Name)/$($Child.Name)")
                    }
                }
            }
        }
    }

    return [string[]]$Results
}

function Get-PullRequestContext {
    <#
    .SYNOPSIS
        Collects and prints local pull request context.
    .PARAMETER Base
        Requested base branch or ref.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Base
    )

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'Git is required but was not found on PATH.'
    }

    $RepoRoot = Invoke-GitText -ArgumentList @('rev-parse', '--show-toplevel')
    $HeadBranch = Invoke-GitText -ArgumentList @('branch', '--show-current')
    if (-not $HeadBranch) {
        throw 'A named branch must be checked out.'
    }
    $RequestedBase = if ($Base -eq 'auto') { Resolve-DefaultBase } else { $Base }
    $BaseRef = Resolve-BaseRef -RequestedRef $RequestedBase
    $MergeBase = Invoke-GitText -ArgumentList @('merge-base', 'HEAD', $BaseRef)
    if (-not $MergeBase) {
        throw "No merge base exists between HEAD and '$BaseRef'."
    }

    $Divergence = (Invoke-GitText -ArgumentList @(
        'rev-list', '--left-right', '--count', "$BaseRef...HEAD"
    )) -split '\s+'
    $BehindCount = [int]$Divergence[0]
    $AheadCount = [int]$Divergence[1]
    $UpstreamRef = Invoke-GitText -ArgumentList @(
        'rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{upstream}'
    ) -AllowFailure
    $UpstreamAheadCount = 'unknown'
    $UpstreamBehindCount = 'unknown'
    $PushState = 'missing'
    if ($UpstreamRef) {
        $UpstreamDivergence = (Invoke-GitText -ArgumentList @(
            'rev-list', '--left-right', '--count', "$UpstreamRef...HEAD"
        )) -split '\s+'
        $UpstreamBehindCount = [int]$UpstreamDivergence[0]
        $UpstreamAheadCount = [int]$UpstreamDivergence[1]
        $PushState = if ($UpstreamBehindCount -gt 0 -and $UpstreamAheadCount -gt 0) {
            'diverged'
        }
        elseif ($UpstreamBehindCount -gt 0) {
            'behind'
        }
        elseif ($UpstreamAheadCount -gt 0) {
            'ahead'
        }
        else {
            'current'
        }
    }
    $BranchNeedsPush = (
        $PushState -eq 'ahead' -or ($PushState -eq 'missing' -and $AheadCount -gt 0)
    ).ToString().ToLowerInvariant()

    @(
        'PR_CONTEXT_V1'
        "repository_root: $RepoRoot"
        "head_branch: $HeadBranch"
        "base_ref: $BaseRef"
        "base_branch: $(Get-PullRequestBaseName -BaseRef $BaseRef)"
        "merge_base: $MergeBase"
        "ahead_count: $AheadCount"
        "behind_count: $BehindCount"
        "upstream_ref: $(if ($UpstreamRef) { $UpstreamRef } else { 'none' })"
        "upstream_ahead_count: $UpstreamAheadCount"
        "upstream_behind_count: $UpstreamBehindCount"
        "push_state: $PushState"
        "branch_needs_push: $BranchNeedsPush"
        ''
        '[commits]'
        Invoke-GitText -ArgumentList @('log', '--format=%h%x09%s', "$MergeBase..HEAD")
        ''
        '[changed_files]'
        Invoke-GitText -ArgumentList @('diff', '--name-status', '-M', "$MergeBase..HEAD")
        ''
        '[diff_stat]'
        Invoke-GitText -ArgumentList @('diff', '--stat', "$MergeBase..HEAD")
        ''
        '[worktree]'
        Invoke-GitText -ArgumentList @('--no-optional-locks', 'status', '--short')
        ''
        '[templates]'
        Get-PullRequestTemplate -RepoRoot $RepoRoot
    ) -join [Environment]::NewLine
}

#endregion Functions

#region Main Execution

if ($MyInvocation.InvocationName -ne '.') {
    try {
        Get-PullRequestContext -Base $Base
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Collect-Context failed: $($_.Exception.Message)"
        exit 1
    }
}

#endregion Main Execution
