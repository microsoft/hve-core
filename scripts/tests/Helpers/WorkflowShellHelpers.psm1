# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# WorkflowShellHelpers.psm1
# Purpose: Resolve Bash 4+ and GNU coreutils/findutils for Ubuntu workflow-step
# Pester fixtures across Linux, macOS, and Windows hosts.

#Requires -Version 7.4

function Format-UnixPathForBash {
    <#
    .SYNOPSIS
    Converts a host path to the forward-slash form accepted by Bash.
    .PARAMETER Path
    Host filesystem path to normalize.
    .OUTPUTS
    [string] Forward-slash path string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return ($Path -replace '\\', '/')
}

function Get-UniqueCandidatePaths {
    <#
    .SYNOPSIS
    Returns deduplicated existing executable paths from command names and literal paths.
    .PARAMETER CommandNames
    Command names to search on PATH.
    .PARAMETER LiteralPaths
    Explicit filesystem paths to probe after PATH lookup.
    .OUTPUTS
    [string[]] Ordered unique candidate executable paths.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string[]]$CommandNames = @(),

        [Parameter(Mandatory = $false)]
        [string[]]$LiteralPaths = @()
    )

    $candidates = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($name in $CommandNames) {
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        foreach ($cmd in @(Get-Command -Name $name -CommandType Application -All -ErrorAction SilentlyContinue)) {
            $source = $cmd.Source
            if (-not [string]::IsNullOrWhiteSpace($source) -and (Test-Path -LiteralPath $source -PathType Leaf)) {
                if ($seen.Add($source)) {
                    $candidates.Add($source)
                }
            }
        }
    }

    foreach ($literal in $LiteralPaths) {
        if ([string]::IsNullOrWhiteSpace($literal)) { continue }
        if (Test-Path -LiteralPath $literal -PathType Leaf) {
            if ($seen.Add($literal)) {
                $candidates.Add($literal)
            }
        }
    }

    return [string[]]@($candidates)
}

function Resolve-Bash4Command {
    <#
    .SYNOPSIS
    Resolves a Bash 4 or newer executable path, preferring PATH and Homebrew Bash on macOS.
    .DESCRIPTION
    Probes Bash candidates from PATH plus standard Homebrew and system locations
    and verifies BASH_VERSINFO[0] >= 4 so macOS never falls back to Apple Bash 3.2
    when running Ubuntu workflow-step fixtures that require mapfile or associative arrays.
    .PARAMETER CandidatePaths
    Optional explicit candidate paths to probe instead of default discovery.
    .OUTPUTS
    [string] Verified Bash 4+ executable path, or $null when unavailable.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $false)]
        [string[]]$CandidatePaths
    )

    $candidates = if ($PSBoundParameters.ContainsKey('CandidatePaths')) {
        Get-UniqueCandidatePaths -LiteralPaths $CandidatePaths
    }
    else {
        Get-UniqueCandidatePaths -CommandNames @('bash') -LiteralPaths @(
            '/opt/homebrew/bin/bash'
            '/usr/local/bin/bash'
            '/bin/bash'
        )
    }

    foreach ($candidate in $candidates) {
        try {
            $null = & $candidate -c '(( BASH_VERSINFO[0] >= 4 ))' 2>$null
            if ($LASTEXITCODE -eq 0) {
                return $candidate
            }
        }
        catch {
            continue
        }
    }

    return $null
}

function Resolve-GnuToolCommand {
    <#
    .SYNOPSIS
    Resolves a GNU-compatible executable path for find, sha256sum, sort, or readlink.
    .DESCRIPTION
    Probes Homebrew g-prefixed binaries and gnubin directories first on non-Linux hosts
    before standard PATH lookup, verifying actual GNU flag compatibility for each tool.
    .PARAMETER ToolName
    GNU utility name to resolve.
    .PARAMETER BashPath
    Optional resolved Bash executable path used to locate sibling Git Bash utilities on Windows.
    .OUTPUTS
    [string] Verified GNU-compatible executable path, or $null when unavailable.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('find', 'sha256sum', 'sort', 'readlink')]
        [string]$ToolName,

        [Parameter(Mandatory = $false)]
        [string]$BashPath
    )

    $gnuName = "g$ToolName"
    $gnubinPackage = if ($ToolName -eq 'find') { 'findutils' } else { 'coreutils' }

    $literalPaths = [System.Collections.Generic.List[string]]::new()
    if (-not $IsLinux) {
        foreach ($prefix in @('/opt/homebrew', '/usr/local')) {
            $literalPaths.Add("$prefix/bin/$gnuName")
            $literalPaths.Add("$prefix/opt/$gnubinPackage/libexec/gnubin/$ToolName")
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($BashPath) -and (Test-Path -LiteralPath $BashPath -PathType Leaf)) {
        $bashDir = Split-Path -Path $BashPath -Parent
        $bashParent = if ($bashDir) { Split-Path -Path $bashDir -Parent } else { $null }
        foreach ($dir in @($bashDir, $(if ($bashParent) { Join-Path $bashParent 'usr/bin' }))) {
            if (-not [string]::IsNullOrWhiteSpace($dir)) {
                foreach ($ext in @('', '.exe')) {
                    $literalPaths.Add((Join-Path $dir "$ToolName$ext"))
                }
            }
        }
    }

    $commandNames = if ($IsLinux) { @($ToolName) } else { @($gnuName, $ToolName) }
    $candidates = Get-UniqueCandidatePaths -CommandNames $commandNames -LiteralPaths @($literalPaths)

    foreach ($candidate in $candidates) {
        try {
            switch ($ToolName) {
                'find' {
                    $null = & $candidate . -maxdepth 0 -printf '%f' 2>$null
                }
                'sha256sum' {
                    $null = 'test' | & $candidate 2>$null
                }
                'sort' {
                    $null = 'a' | & $candidate -z 2>$null
                }
                'readlink' {
                    $null = & $candidate --version 2>$null
                }
            }
            if ($LASTEXITCODE -eq 0) {
                return $candidate
            }
        }
        catch {
            continue
        }
    }

    return $null
}

function Resolve-Sha256SumSpec {
    <#
    .SYNOPSIS
    Resolves sha256sum via native GNU/system sha256sum or shasum -a 256 fallback.
    .PARAMETER BashPath
    Optional resolved Bash executable path used to locate sibling Git Bash utilities on Windows.
    .OUTPUTS
    [pscustomobject] Spec with Path and PrefixArgs, or $null when unavailable.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$BashPath
    )

    $native = Resolve-GnuToolCommand -ToolName 'sha256sum' -BashPath $BashPath
    if ($native) {
        return [pscustomobject]@{
            Path       = $native
            PrefixArgs = [string[]]@()
        }
    }

    $shasumCandidates = Get-UniqueCandidatePaths -CommandNames @('shasum') -LiteralPaths @('/usr/bin/shasum')
    foreach ($candidate in $shasumCandidates) {
        try {
            $null = 'test' | & $candidate -a 256 2>$null
            if ($LASTEXITCODE -eq 0) {
                return [pscustomobject]@{
                    Path       = $candidate
                    PrefixArgs = [string[]]@('-a', '256')
                }
            }
        }
        catch {
            continue
        }
    }

    return $null
}

function Get-WorkflowShellEnvironment {
    <#
    .SYNOPSIS
    Probes Bash 4+ and required workflow-step CLI utilities and computes skip metadata.
    .DESCRIPTION
    Resolves Bash 4+ and each requested utility, including shasum -a 256 fallback for
    sha256sum before deciding whether to skip. On Linux hosts, Skip is always $false
    so missing tools fail loudly in CI rather than skipping tests silently. On macOS
    and Windows hosts, Skip is $true only when one or more required tools are unavailable,
    and SkipReason names the missing tools explicitly.
    .PARAMETER RequiredTools
    Required CLI tools alongside Bash 4+ (supported: jq, pwsh, python3, find, sha256sum, sort, readlink).
    .PARAMETER IsLinuxHost
    Overrides Linux host detection for deterministic unit testing.
    .PARAMETER BashPathOverride
    Optional explicit Bash path override for deterministic unit testing.
    .OUTPUTS
    [pscustomobject] Environment object with BashPath, Tools, ToolArgs, MissingTools, CanRun, Skip, and SkipReason.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $false)]
        [ValidateSet('jq', 'pwsh', 'python3', 'find', 'sha256sum', 'sort', 'readlink')]
        [string[]]$RequiredTools = @('jq', 'pwsh', 'find', 'sha256sum'),

        [Parameter(Mandatory = $false)]
        [bool]$IsLinuxHost = $IsLinux,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$BashPathOverride
    )

    $bashPath = if ($PSBoundParameters.ContainsKey('BashPathOverride')) {
        if ([string]::IsNullOrWhiteSpace($BashPathOverride)) { $null } else { $BashPathOverride }
    }
    else {
        Resolve-Bash4Command
    }

    $tools = [ordered]@{}
    $toolArgs = [ordered]@{}
    $missing = [System.Collections.Generic.List[string]]::new()
    if (-not $bashPath) {
        $missing.Add('bash (>= 4)')
    }

    $gnuToolSet = @('find', 'sort', 'readlink')
    foreach ($tool in ($RequiredTools | Select-Object -Unique)) {
        if ($tool -eq 'sha256sum') {
            $shaSpec = Resolve-Sha256SumSpec -BashPath $bashPath
            if ($shaSpec) {
                $tools['sha256sum'] = $shaSpec.Path
                $toolArgs['sha256sum'] = [string[]]@($shaSpec.PrefixArgs)
            }
            else {
                $missing.Add('sha256sum')
            }
            continue
        }

        if ($tool -eq 'python3') {
            $resolvedPython = $null
            if ($bashPath) {
                try {
                    $shellPython = (& $bashPath -c 'command -v python3' 2>$null | Select-Object -First 1)
                    if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace([string]$shellPython)) {
                        $resolvedPython = ([string]$shellPython).Trim()
                    }
                }
                catch {
                    $resolvedPython = $null
                }
            }
            if (-not $resolvedPython) {
                $resolvedPython = (Get-Command -Name 'python3' -CommandType Application -ErrorAction SilentlyContinue |
                        Select-Object -First 1).Source
            }
            if ($resolvedPython) {
                $tools['python3'] = $resolvedPython
            }
            else {
                $missing.Add('python3')
            }
            continue
        }

        $resolved = if ($gnuToolSet -contains $tool) {
            Resolve-GnuToolCommand -ToolName $tool -BashPath $bashPath
        }
        else {
            (Get-Command -Name $tool -CommandType Application -ErrorAction SilentlyContinue |
                    Select-Object -First 1).Source
        }

        if ($resolved) {
            $tools[$tool] = $resolved
        }
        else {
            $missing.Add($tool)
        }
    }

    $canRun = ($missing.Count -eq 0)
    $skip = if ($IsLinuxHost) { $false } else { -not $canRun }
    $skipReason = if ($canRun) {
        ''
    }
    else {
        "Missing required workflow shell tools: $($missing -join ', '). Install on macOS with: brew install bash findutils coreutils jq python3"
    }

    return [pscustomobject]@{
        BashPath     = $bashPath
        Tools        = $tools
        ToolArgs     = $toolArgs
        MissingTools = [string[]]@($missing)
        CanRun       = $canRun
        Skip         = $skip
        SkipReason   = $skipReason
    }
}

function Test-SkipWorkflowShellFixture {
    <#
    .SYNOPSIS
    Handles skip or fail-loud prerequisite checks inside a Pester It block.
    .DESCRIPTION
    Calls Set-ItResult -Skipped -Because with the explicit missing-tool reason on
    non-Linux hosts when required tools are absent. Throws immediately on Linux
    when required tools are missing so CI failures stay explicit.
    .PARAMETER ShellEnvironment
    Object returned by Get-WorkflowShellEnvironment.
    .OUTPUTS
    [bool] $true when the test was marked skipped and the caller should return.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$ShellEnvironment
    )

    if ($ShellEnvironment.Skip) {
        Set-ItResult -Skipped -Because $ShellEnvironment.SkipReason
        return $true
    }
    if (-not $ShellEnvironment.CanRun) {
        throw $ShellEnvironment.SkipReason
    }
    return $false
}

function Invoke-ChmodExecutable {
    <#
    .SYNOPSIS
    Marks the specified POSIX shim files executable on Unix hosts.
    .PARAMETER Paths
    Exact file paths created by this call to mark executable.
    .OUTPUTS
    [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Paths
    )

    & chmod +x @Paths
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to mark GNU tool shims executable (exit $LASTEXITCODE)"
    }
}

function New-GnuToolShimDirectory {
    <#
    .SYNOPSIS
    Creates a small executable shim directory mapping bash and GNU tools onto PATH.
    .DESCRIPTION
    Populates a temporary or caller-supplied directory with POSIX wrapper scripts
    that delegate bash, find, sha256sum, sort, and readlink to the verified executables
    in ShellEnvironment. Refuses to overwrite colliding wrapper names in an existing
    directory, sets executable mode only on files created by this call, and rolls back
    created directories or files if any write or chmod step fails.
    .PARAMETER ShellEnvironment
    Object returned by Get-WorkflowShellEnvironment.
    .PARAMETER Path
    Optional destination directory. When omitted, a new unique directory is created
    under the system temp directory.
    .OUTPUTS
    [string] Full path to the populated shim directory.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$ShellEnvironment,

        [Parameter(Mandatory = $false)]
        [string]$Path
    )

    $shimDir = if ([string]::IsNullOrWhiteSpace($Path)) {
        Join-Path ([System.IO.Path]::GetTempPath()) "hve-gnu-shims-$([System.Guid]::NewGuid().ToString('n'))"
    }
    else {
        $Path
    }

    $planned = [ordered]@{}
    if ($ShellEnvironment.BashPath) {
        $planned['bash'] = [pscustomobject]@{
            Target     = [string]$ShellEnvironment.BashPath
            PrefixArgs = [string[]]@()
        }
    }

    $toolArgs = if ($ShellEnvironment.PSObject.Properties['ToolArgs'] -and $ShellEnvironment.ToolArgs) {
        $ShellEnvironment.ToolArgs
    }
    else {
        @{}
    }

    foreach ($toolName in @('find', 'sha256sum', 'sort', 'readlink')) {
        if ($ShellEnvironment.Tools -and $ShellEnvironment.Tools.Contains($toolName)) {
            $prefixArgs = if ($toolArgs.Contains($toolName)) { [string[]]@($toolArgs[$toolName]) } else { [string[]]@() }
            $planned[$toolName] = [pscustomobject]@{
                Target     = [string]$ShellEnvironment.Tools[$toolName]
                PrefixArgs = $prefixArgs
            }
        }
    }

    $dirExisted = Test-Path -LiteralPath $shimDir -PathType Container
    if ($dirExisted) {
        foreach ($wrapperName in $planned.Keys) {
            $candidateFile = Join-Path $shimDir $wrapperName
            if (Test-Path -LiteralPath $candidateFile) {
                throw "Refusing to overwrite existing shim '$wrapperName' in '$shimDir'"
            }
        }
    }

    $createdDir = $false
    $createdFiles = [System.Collections.Generic.List[string]]::new()
    try {
        if (-not $dirExisted) {
            New-Item -ItemType Directory -Path $shimDir -Force | Out-Null
            $createdDir = $true
        }

        foreach ($entry in $planned.GetEnumerator()) {
            $unixTarget = Format-UnixPathForBash -Path $entry.Value.Target
            $escapedTarget = $unixTarget.Replace("'", "'""'""'")
            $argFragment = ''
            if ($entry.Value.PrefixArgs.Count -gt 0) {
                $escapedArgs = @($entry.Value.PrefixArgs | ForEach-Object { "'" + ([string]$_).Replace("'", "'""'""'") + "'" })
                $argFragment = ' ' + ($escapedArgs -join ' ')
            }
            $wrapper = "#!/bin/sh`nexec '$escapedTarget'$argFragment `"`$@`"`n"
            $shimFile = Join-Path $shimDir $entry.Key
            [IO.File]::WriteAllText($shimFile, $wrapper, [Text.UTF8Encoding]::new($false))
            $createdFiles.Add($shimFile)
        }

        if (-not $IsWindows -and $createdFiles.Count -gt 0) {
            Invoke-ChmodExecutable -Paths @($createdFiles)
        }

        return $shimDir
    }
    catch {
        if ($createdDir) {
            Remove-Item -LiteralPath $shimDir -Recurse -Force -ErrorAction SilentlyContinue
        }
        else {
            foreach ($createdFile in $createdFiles) {
                Remove-Item -LiteralPath $createdFile -Force -ErrorAction SilentlyContinue
            }
        }
        throw
    }
}

Export-ModuleMember -Function @(
    'Format-UnixPathForBash'
    'Get-WorkflowShellEnvironment'
    'New-GnuToolShimDirectory'
    'Resolve-Bash4Command'
    'Resolve-GnuToolCommand'
    'Test-SkipWorkflowShellFixture'
)
