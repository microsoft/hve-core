# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Copies selected HVE-Core components into a target repository.
.DESCRIPTION
    Maps plugin manifest source paths to conventional .github destinations,
    compares desired membership and SHA-256 digests, previews upgrades, and
    updates the schema version 2 .hve-tracking.json manifest transactionally.
.PARAMETER HveCoreBasePath
    Root path of the local HVE-Core clone used as the copy source.
.PARAMETER TargetRoot
    Root of the repository that receives the copied components.
.PARAMETER SelectionName
    Profile name that produced the selection, or 'custom'.
.PARAMETER Component
    Component paths such as skills/rpi or rules/copilot-tracking.instructions.md.
.PARAMETER ReportOnly
    Reports component maturity and collisions without writing.
.PARAMETER PreviewUpgrade
    Reports deterministic file deltas and summary counts without writing.
.PARAMETER KeepExisting
    Leaves components listed in Collisions untouched.
.PARAMETER Collisions
    Component paths that already exist in the target and may conflict.
.PARAMETER PreserveModified
    Leaves tracked modified files untouched. Upgrade runs preserve them by default.
.PARAMETER AcceptModified
    Target-relative tracked modifications or unowned collisions that may be overwritten.
.PARAMETER RetireUnchanged
    Allows explicitly listed retired managed files to be quarantined.
.PARAMETER RetirePath
    Reviewed target-relative retired paths to quarantine.
.PARAMETER QuarantineDir
    Quarantine destination. Defaults to .hve-quarantine/<utc-timestamp> under TargetRoot.
.EXAMPLE
    ./scripts/component-copy.ps1 -HveCoreBasePath ../hve-core -TargetRoot . -SelectionName starter -Component @('skills/rpi', 'rules/copilot-tracking.instructions.md')
.OUTPUTS
    Copy, preview, quarantine, and manifest status lines.
.NOTES
    Preview lines for retired opt-in components keep their normal state category
    and append OPT_IN=hve-experimentation. SUMMARY_MOVED_TO_OPT_IN is supplemental.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$HveCoreBasePath,

    [Parameter(Mandatory)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$TargetRoot,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$SelectionName,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string[]]$Component,

    [Parameter()]
    [switch]$ReportOnly,

    [Parameter()]
    [switch]$PreviewUpgrade,

    [Parameter()]
    [switch]$KeepExisting,

    [Parameter()]
    [string[]]$Collisions = @(),

    [Parameter()]
    [switch]$PreserveModified,

    [Parameter()]
    [string[]]$AcceptModified = @(),

    [Parameter()]
    [switch]$RetireUnchanged,

    [Parameter()]
    [string[]]$RetirePath = @(),

    [Parameter()]
    [string]$QuarantineDir = ''
)

$ErrorActionPreference = 'Stop'

function ConvertTo-OrdinalOrder {
    param([string[]]$Value)

    $sorted = [string[]]@($Value)
    [array]::Sort($sorted, [System.StringComparer]::Ordinal)
    return , $sorted
}

function Test-OrdinalStringArrayEqual {
    param(
        [string[]]$Left,
        [string[]]$Right
    )

    if ($Left.Count -ne $Right.Count) { return $false }
    for ($index = 0; $index -lt $Left.Count; $index++) {
        if ($Left[$index] -cne $Right[$index]) { return $false }
    }
    return $true
}

function ConvertTo-InstallerTimestamp {
    param($Value)

    if ($Value -is [datetime]) {
        return ([datetime]$Value).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    if ($Value -is [datetimeoffset]) {
        return ([datetimeoffset]$Value).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    return [string]$Value
}

function Test-IsLinkPath {
    param([string]$Path)

    $entry = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($entry -and ($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        return $true
    }

    $info = [System.IO.FileInfo]::new($Path)
    return ($info.PSObject.Properties.Name -contains 'LinkTarget') -and ($null -ne $info.LinkTarget)
}

function Test-PathWithinBase {
    param(
        [string]$Base,
        [string]$Path
    )

    $separator = [System.IO.Path]::DirectorySeparatorChar
    $normalizedBase = $Base.TrimEnd($separator) + $separator
    $normalizedPath = $Path + $separator
    return $normalizedPath.StartsWith($normalizedBase, [System.StringComparison]::Ordinal)
}

function Assert-RelativePath {
    param(
        [Parameter(Mandatory)][string]$RelativePath,
        [Parameter(Mandatory)][string]$Origin
    )

    if ($RelativePath -match '\\') {
        throw "$Origin '$RelativePath' must use forward slashes."
    }
    if ($RelativePath -match '^/' -or $RelativePath -match '^[A-Za-z]:') {
        throw "$Origin '$RelativePath' must be relative."
    }
    foreach ($segment in ($RelativePath -split '/')) {
        if ([string]::IsNullOrEmpty($segment)) {
            throw "$Origin '$RelativePath' must not contain empty path segments."
        }
        if ($segment -eq '.' -or $segment -eq '..') {
            throw "$Origin '$RelativePath' must not contain relative path segments."
        }
    }
}

function Assert-WithinTargetRoot {
    param(
        [Parameter(Mandatory)][string]$Base,
        [Parameter(Mandatory)][string]$RelativePath,
        [Parameter(Mandatory)][string]$Component
    )

    Assert-RelativePath -RelativePath $RelativePath -Origin 'Target path'
    $full = [System.IO.Path]::GetFullPath((Join-Path $Base $RelativePath))
    if (-not (Test-PathWithinBase -Base $Base -Path $full)) {
        throw "Component '$Component' resolves outside the target root."
    }

    $current = $Base
    foreach ($segment in ($RelativePath -split '/')) {
        $current = Join-Path $current $segment
        if (Test-IsLinkPath -Path $current) {
            throw "Component '$Component' resolves through a link at '$current', which may write outside the target root."
        }
        if (-not (Test-Path -LiteralPath $current)) {
            break
        }
    }

    return $full
}

function Assert-SourceWithoutLink {
    param(
        [Parameter(Mandatory)][string]$Base,
        [Parameter(Mandatory)][string]$RelativePath,
        [Parameter(Mandatory)][string]$Component
    )

    Assert-RelativePath -RelativePath $RelativePath -Origin 'Source path'
    $current = $Base
    foreach ($segment in ($RelativePath -split '/')) {
        $current = Join-Path $current $segment
        if (Test-IsLinkPath -Path $current) {
            throw "Component '$Component' source resolves through a link at '$current', which may read outside the HVE-Core source."
        }
        if (-not (Test-Path -LiteralPath $current)) {
            break
        }
    }
}

function Assert-ManifestNotLink {
    param([Parameter(Mandatory)][string]$Path)

    if (Test-IsLinkPath -Path $Path) {
        throw "Tracking manifest '$Path' is a link, which may redirect writes outside the target root."
    }
}

function Get-TrackedGitPaths {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$PathSpec
    )

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = 'git'
    $startInfo.ArgumentList.Add('-C')
    $startInfo.ArgumentList.Add($Repository)
    $startInfo.ArgumentList.Add('ls-files')
    $startInfo.ArgumentList.Add('-z')
    $startInfo.ArgumentList.Add('--')
    $startInfo.ArgumentList.Add($PathSpec)
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.UseShellExecute = $false
    $process = [System.Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    [void]$process.Start()
    $output = $process.StandardOutput.ReadToEnd()
    [void]$process.StandardError.ReadToEnd()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) {
        throw "Unable to enumerate tracked source files under '$PathSpec'."
    }
    return [string[]]@($output -split "`0" | Where-Object { $_ })
}

function Test-GitWorkTree {
    param([string]$Repository)

    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        return $false
    }
    $inside = & git -C $Repository rev-parse --is-inside-work-tree 2>$null
    return $LASTEXITCODE -eq 0 -and $inside -eq 'true'
}

function Get-Sha256 {
    param([string]$Path)

    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

function New-PlannedCopyAction {
    param(
        [Parameter(Mandatory)][hashtable]$Desired,
        [Parameter(Mandatory)][bool]$ExpectedAbsent,
        [string]$ExpectedTargetSha256 = ''
    )

    $action = @{}
    foreach ($key in $Desired.Keys) {
        $action[$key] = $Desired[$key]
    }
    $action['ExpectedAbsent'] = $ExpectedAbsent
    $action['ExpectedTargetSha256'] = $ExpectedTargetSha256
    return $action
}

function Get-CommonAncestor {
    param(
        [string]$Left,
        [string]$Right
    )

    $leftFull = [System.IO.Path]::GetFullPath($Left)
    $rightFull = [System.IO.Path]::GetFullPath($Right)
    $leftRoot = [System.IO.Path]::GetPathRoot($leftFull)
    $rightRoot = [System.IO.Path]::GetPathRoot($rightFull)
    $comparison = if ($IsWindows) {
        [System.StringComparison]::OrdinalIgnoreCase
    }
    else {
        [System.StringComparison]::Ordinal
    }
    if (-not $leftRoot.Equals($rightRoot, $comparison)) {
        return $leftRoot
    }

    $trimCharacters = [char[]]@(
        [System.IO.Path]::DirectorySeparatorChar
        [System.IO.Path]::AltDirectorySeparatorChar
    )
    $leftRemainder = $leftFull.Substring($leftRoot.Length).TrimEnd($trimCharacters)
    $rightRemainder = $rightFull.Substring($rightRoot.Length).TrimEnd($trimCharacters)
    $leftParts = @($leftRemainder -split '[\\/]' | Where-Object { $_ })
    $rightParts = @($rightRemainder -split '[\\/]' | Where-Object { $_ })
    $count = [Math]::Min($leftParts.Count, $rightParts.Count)
    $matched = 0
    while ($matched -lt $count -and
        $leftParts[$matched].Equals($rightParts[$matched], $comparison)) {
        $matched++
    }
    if ($matched -eq 0) {
        return $leftRoot
    }
    $joined = [string]::Join(
        [System.IO.Path]::DirectorySeparatorChar,
        $leftParts[0..($matched - 1)]
    )
    return [System.IO.Path]::Combine($leftRoot, $joined)
}

function Assert-AbsolutePathWithoutLink {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Anchor,
        [Parameter(Mandatory)][string]$Component
    )

    $full = [System.IO.Path]::GetFullPath($Path)
    $anchorRoot = [System.IO.Path]::GetPathRoot($Anchor)
    $pathRoot = [System.IO.Path]::GetPathRoot($full)
    $comparison = if ($IsWindows) {
        [System.StringComparison]::OrdinalIgnoreCase
    }
    else {
        [System.StringComparison]::Ordinal
    }
    $common = if (-not $anchorRoot.Equals($pathRoot, $comparison)) {
        $pathRoot
    }
    else {
        Get-CommonAncestor -Left $Anchor -Right $full
    }
    $relative = if ($full.Length -gt $common.Length) {
        $full.Substring($common.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    }
    else {
        ''
    }
    $current = $common
    foreach ($segment in ($relative -split '[\\/]')) {
        if ([string]::IsNullOrEmpty($segment)) { continue }
        $current = Join-Path $current $segment
        if (Test-IsLinkPath -Path $current) {
            throw "Component '$Component' resolves through a link at '$current', which may write outside the approved root."
        }
        if (-not (Test-Path -LiteralPath $current)) {
            break
        }
    }
}

function Test-IsQuarantineInsideGithub {
    param(
        [string]$Path,
        [string]$TargetBase
    )

    $normalized = $Path.Replace('\', '/').TrimEnd('/')
    $githubRoot = (Join-Path $TargetBase '.github').Replace('\', '/').TrimEnd('/')
    if ($normalized -ceq $githubRoot -or $normalized.StartsWith("$githubRoot/", [System.StringComparison]::Ordinal)) {
        return $true
    }
    if (Test-PathWithinBase -Base $TargetBase -Path $Path) {
        return $false
    }
    return "/$normalized/" -like '*/.github/*'
}

function Resolve-QuarantineRoot {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$RequestedPath,
        [Parameter(Mandatory)][string]$TargetBase,
        [Parameter(Mandatory)][string]$TimestampName
    )

    if ([string]::IsNullOrWhiteSpace($RequestedPath)) {
        $relative = ".hve-quarantine/$TimestampName"
        $full = Assert-WithinTargetRoot -Base $TargetBase -RelativePath $relative -Component 'quarantine'
    }
    elseif ([System.IO.Path]::IsPathRooted($RequestedPath) -or $RequestedPath -match '^[A-Za-z]:[\\/]') {
        $full = [System.IO.Path]::GetFullPath($RequestedPath)
        Assert-AbsolutePathWithoutLink -Path $full -Anchor $TargetBase -Component 'quarantine'
    }
    else {
        Assert-RelativePath -RelativePath $RequestedPath -Origin 'Quarantine path'
        $full = Assert-WithinTargetRoot -Base $TargetBase -RelativePath $RequestedPath -Component 'quarantine'
    }

    if (Test-IsQuarantineInsideGithub -Path $full -TargetBase $TargetBase) {
        throw "Quarantine path '$full' must not be inside .github."
    }
    if ([IO.Path]::GetPathRoot($full) -eq $full) {
        throw "Quarantine path '$full' must not be a filesystem root."
    }
    if ((Test-Path -LiteralPath $full) -and -not (Test-Path -LiteralPath $full -PathType Container)) {
        throw "Quarantine path '$full' is not a directory."
    }
    return $full
}

function Add-MissingDirectories {
    param([string]$ParentPath)

    $missing = [System.Collections.Generic.List[string]]::new()
    $current = $ParentPath
    while (-not (Test-Path -LiteralPath $current)) {
        $missing.Add($current)
        $parent = Split-Path -Parent $current
        if ([string]::IsNullOrEmpty($parent) -or $parent -eq $current) { break }
        $current = $parent
    }
    return [string[]]$missing.ToArray()
}

function Remove-EmptyPathParents {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string]$TargetBase
    )

    $relative = $FilePath.Replace('\', '/')
    if (-not $relative.StartsWith('.github/', [System.StringComparison]::Ordinal)) { return }
    $segments = @($relative -split '/')
    if ($segments.Count -lt 3) { return }
    $stop = Join-Path $TargetBase (Join-Path '.github' $segments[1])
    $current = Split-Path -Parent (Join-Path $TargetBase $relative)
    while ($current -and $current -ne $stop -and (Test-PathWithinBase -Base $stop -Path $current)) {
        if (@(Get-ChildItem -LiteralPath $current -Force -ErrorAction SilentlyContinue).Count -ne 0) {
            break
        }
        Remove-Item -LiteralPath $current -Force
        $current = Split-Path -Parent $current
    }
}

$schemaVersion = 2
$excludedSkillPath = '(^|/)(tests|\.venv|\.hypothesis|node_modules|__pycache__|\.ruff_cache|\.pytest_cache|\.git)(/|$)|(^|/)\.env(\..+)?$|(^|/)(\.DS_Store|Thumbs\.db)$|\.pyc$'
$fieldMap = [ordered]@{
    agents   = @{ Kind = 'agent'; Root = '.github/agents'; PackageSuffix = '.md'; SourceSuffix = '.agent.md' }
    commands = @{ Kind = 'prompt'; Root = '.github/prompts'; PackageSuffix = '.md'; SourceSuffix = '.prompt.md' }
    rules    = @{ Kind = 'instruction'; Root = '.github/instructions'; PackageSuffix = '.instructions.md'; SourceSuffix = '.instructions.md' }
    skills   = @{ Kind = 'skill'; Root = '.github/skills'; PackageSuffix = ''; SourceSuffix = '' }
}

function ConvertTo-PackageComponentPath {
    param(
        [Parameter(Mandatory)][string]$Field,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ManifestPath
    )

    if (-not $ManifestPath.StartsWith('plugins/', [System.StringComparison]::Ordinal)) {
        throw "Plugin manifest path '$ManifestPath' must start with 'plugins/<plugin>/'."
    }
    if ($ManifestPath -match '\\|\p{C}|/(?:\.{1,2})?(?:/|$)') {
        throw "Unsafe plugin manifest path '$ManifestPath'."
    }
    Assert-RelativePath -RelativePath $ManifestPath -Origin 'Plugin manifest path'
    $descriptor = $fieldMap[$Field]
    $targetPath = $ManifestPath -creplace '^plugins/[a-z0-9][a-z0-9-]*/', '.github/'
    $prefix = "$($descriptor.Root)/"
    if (-not $targetPath.StartsWith($prefix, [System.StringComparison]::Ordinal) -or
        -not $targetPath.EndsWith($descriptor.SourceSuffix, [System.StringComparison]::Ordinal)) {
        throw "Invalid source path '$ManifestPath' for plugin manifest field '$Field'."
    }
    $relative = $targetPath.Substring($prefix.Length, $targetPath.Length - $prefix.Length - $descriptor.SourceSuffix.Length)
    return "$Field/$relative$($descriptor.PackageSuffix)"
}

function ConvertTo-OptInComponentPath {
    param(
        [Parameter(Mandatory)][string]$Field,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ManifestPath
    )

    if ($ManifestPath.StartsWith('plugins/', [System.StringComparison]::Ordinal)) {
        return ConvertTo-PackageComponentPath -Field $Field -ManifestPath $ManifestPath
    }
    Assert-RelativePath -RelativePath $ManifestPath -Origin 'Opt-in manifest path'
    if ($ManifestPath -match '\p{C}' -or -not $ManifestPath.StartsWith("$Field/", [System.StringComparison]::Ordinal)) {
        throw "Unsafe opt-in manifest path '$ManifestPath'."
    }
    return $ManifestPath.TrimEnd('/')
}

function ConvertTo-FlatComponentPath {
    param([Parameter(Mandatory)][string]$ComponentPath)

    $segments = @($ComponentPath -split '/')
    if ($segments.Count -lt 2 -or -not $fieldMap.Contains($segments[0])) {
        return $null
    }
    return "$($segments[0])/$($segments[-1])"
}

function Get-ComponentTargetPath {
    param([Parameter(Mandatory)][string]$ComponentPath)

    $segments = @($ComponentPath -split '/')
    $field = $segments[0]
    $descriptor = $fieldMap[$field]
    $relative = $ComponentPath.Substring($field.Length + 1)
    if ($descriptor.PackageSuffix) {
        if (-not $relative.EndsWith($descriptor.PackageSuffix, [System.StringComparison]::Ordinal)) {
            return $null
        }
        $relative = "$($relative.Substring(0, $relative.Length - $descriptor.PackageSuffix.Length))$($descriptor.SourceSuffix)"
    }
    return "$($descriptor.Root)/$relative"
}

function Get-MigratedTrackingPath {
    param(
        [Parameter(Mandatory)][string]$TrackedPath,
        [Parameter(Mandatory)][string]$LegacyComponent,
        [Parameter(Mandatory)][string]$CanonicalComponent
    )

    $segments = @($LegacyComponent -split '/')
    if ($segments.Count -lt 2) { return $null }
    $field = $segments[0]
    $descriptor = $fieldMap[$field]
    if ($descriptor.Kind -ne 'skill') {
        return Get-ComponentTargetPath -ComponentPath $CanonicalComponent
    }

    $legacyRoot = "$($descriptor.Root)/$($LegacyComponent.Substring($field.Length + 1))"
    if (-not $TrackedPath.StartsWith("$legacyRoot/", [System.StringComparison]::Ordinal)) {
        return $null
    }
    $withinSkill = $TrackedPath.Substring($legacyRoot.Length + 1)
    $canonicalRoot = Get-ComponentTargetPath -ComponentPath $CanonicalComponent
    return "$canonicalRoot/$withinSkill"
}

$sourceRoot = (Resolve-Path -LiteralPath $HveCoreBasePath).Path
$targetBase = (Resolve-Path -LiteralPath $TargetRoot).Path
$manifestPath = Join-Path $targetBase '.hve-tracking.json'
Assert-ManifestNotLink -Path $manifestPath
if ((Test-Path -LiteralPath $manifestPath) -and -not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Tracking manifest '$manifestPath' must be a regular file."
}

$pluginManifestPath = Join-Path $sourceRoot 'plugin.json'
if (-not (Test-Path -LiteralPath $pluginManifestPath -PathType Leaf)) {
    throw "Plugin manifest not found: $pluginManifestPath"
}
Assert-SourceWithoutLink -Base $sourceRoot -RelativePath 'plugin.json' -Component 'plugin manifest'
$pluginManifest = Get-Content -LiteralPath $pluginManifestPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
$sources = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
foreach ($field in $fieldMap.Keys) {
    foreach ($declaredPath in @($pluginManifest[$field])) {
        if ([string]::IsNullOrWhiteSpace([string]$declaredPath)) { continue }
        $componentPath = ConvertTo-PackageComponentPath -Field $field -ManifestPath ([string]$declaredPath)
        if ($sources.ContainsKey($componentPath) -and $sources[$componentPath] -cne [string]$declaredPath) {
            throw "Component '$componentPath' has multiple source paths in the plugin manifest."
        }
        $sources[$componentPath] = [string]$declaredPath
    }
}
if ($sources.Count -eq 0) {
    throw "Plugin manifest '$pluginManifestPath' declares no installable components."
}

$optInComponents = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$optInManifestRelative = 'plugins/experimentation/plugin.json'
$optInManifestPath = Join-Path $sourceRoot $optInManifestRelative
if ((Test-Path -LiteralPath $optInManifestPath) -or (Test-IsLinkPath -Path $optInManifestPath)) {
    Assert-SourceWithoutLink -Base $sourceRoot -RelativePath $optInManifestRelative -Component 'opt-in manifest'
    if (Test-Path -LiteralPath $optInManifestPath -PathType Leaf) {
        $optInManifest = Get-Content -LiteralPath $optInManifestPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
        foreach ($field in $fieldMap.Keys) {
            foreach ($declaredPath in @($optInManifest[$field])) {
                if ([string]::IsNullOrWhiteSpace([string]$declaredPath)) { continue }
                [void]$optInComponents.Add((ConvertTo-OptInComponentPath -Field $field -ManifestPath ([string]$declaredPath)))
            }
        }
    }
}

$packageJsonRelative = 'package.json'
$packageJsonPath = Join-Path $sourceRoot $packageJsonRelative
if (-not (Test-Path -LiteralPath $packageJsonPath -PathType Leaf)) {
    throw "Source package file not found: $packageJsonPath"
}
Assert-SourceWithoutLink -Base $sourceRoot -RelativePath $packageJsonRelative -Component 'source version'
$version = (Get-Content -LiteralPath $packageJsonPath -Raw -Encoding utf8 | ConvertFrom-Json).version

$rawExistingFiles = [ordered]@{}
$existingManifest = $null
$existingManifestExists = Test-Path -LiteralPath $manifestPath -PathType Leaf
$manifestBaselineSha256 = if ($existingManifestExists) { Get-Sha256 -Path $manifestPath } else { $null }
if ($existingManifestExists) {
    $existingManifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
    $existingVersion = if ($existingManifest.Contains('schemaVersion')) { $existingManifest['schemaVersion'] } else { 'missing' }
    if ($existingVersion -ne $schemaVersion) {
        throw "Unsupported .hve-tracking.json schemaVersion '$existingVersion' (expected $schemaVersion). Delete .hve-tracking.json and re-run the installer for a clean reinstall."
    }
    if ($existingManifest['files'] -is [System.Collections.IDictionary]) {
        foreach ($key in (ConvertTo-OrdinalOrder -Value @($existingManifest['files'].Keys))) {
            $entry = $existingManifest['files'][$key]
            $status = [string]$entry['status']
            if ($status -notin @('managed', 'ejected')) {
                throw "Tracking manifest entry '$key' has unsupported status '$status'."
            }
            Assert-RelativePath -RelativePath ([string]$key) -Origin 'Tracked path'
            Assert-WithinTargetRoot -Base $targetBase -RelativePath ([string]$key) -Component ([string]$entry['component']) | Out-Null
            $preserved = [ordered]@{
                component = [string]$entry['component']
                kind      = [string]$entry['kind']
                maturity  = [string]$entry['maturity']
                version   = [string]$entry['version']
                sha256    = [string]$entry['sha256']
                status    = $status
            }
            if ($entry.Contains('ejectedAt')) {
                $preserved['ejectedAt'] = ConvertTo-InstallerTimestamp -Value $entry['ejectedAt']
            }
            $rawExistingFiles[[string]$key] = $preserved
        }
    }
}

if ($RetirePath.Count -gt 0 -and -not $RetireUnchanged) {
    throw 'RetirePath requires RetireUnchanged. No cleanup was performed.'
}

$gitWorkTree = Test-GitWorkTree -Repository $sourceRoot
$plan = [System.Collections.Generic.List[hashtable]]::new()
$desiredFiles = @{}
$seenComponents = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$seenTargets = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)

foreach ($raw in $Component) {
    $candidate = ([string]$raw).Trim()
    if ([string]::IsNullOrWhiteSpace($candidate)) {
        throw 'Component path must be a non-empty string.'
    }
    if ($candidate -match '\p{C}') {
        throw "Component path '$candidate' must not contain control characters."
    }
    if ($candidate -match '\\') {
        throw "Component path '$candidate' must use forward slashes."
    }
    if ($candidate -match '^/' -or $candidate -match '^[A-Za-z]:') {
        throw "Component path '$candidate' must be relative to the package root."
    }
    $normalized = $candidate.TrimEnd('/')
    Assert-RelativePath -RelativePath $normalized -Origin 'Component path'
    $field = ($normalized -split '/', 2)[0]
    if (-not $fieldMap.Contains($field)) {
        throw "Component path '$normalized' must start with one of: $($fieldMap.Keys -join ', ')."
    }
    if (-not $sources.ContainsKey($normalized)) {
        throw "Component '$normalized' is not declared in the plugin manifest."
    }
    if (-not $seenComponents.Add($normalized)) { continue }

    $descriptor = $fieldMap[$field]
    $relative = $normalized.Substring($field.Length + 1)
    if ($descriptor.PackageSuffix) {
        if (-not $relative.EndsWith($descriptor.PackageSuffix, [System.StringComparison]::Ordinal)) {
            throw "Component path '$normalized' must end with '$($descriptor.PackageSuffix)'."
        }
        $relative = "$($relative.Substring(0, $relative.Length - $descriptor.PackageSuffix.Length))$($descriptor.SourceSuffix)"
    }
    $targetRelative = "$($descriptor.Root)/$relative"
    $sourceRelative = $sources[$normalized]
    $sourceFull = Join-Path $sourceRoot $sourceRelative
    Assert-SourceWithoutLink -Base $sourceRoot -RelativePath $sourceRelative -Component $normalized
    Assert-WithinTargetRoot -Base $targetBase -RelativePath $targetRelative -Component $normalized | Out-Null
    if (-not $seenTargets.Add($targetRelative)) {
        throw "Component '$normalized' resolves to duplicate target '$targetRelative'."
    }

    $componentFiles = [System.Collections.Generic.List[string]]::new()
    if ($descriptor.Kind -eq 'skill') {
        if (-not (Test-Path -LiteralPath $sourceFull -PathType Container)) {
            throw "Skill component '$normalized' has no source directory at '$sourceRelative'."
        }
        $tracked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        if ($gitWorkTree) {
            foreach ($trackedPath in (Get-TrackedGitPaths -Repository $sourceRoot -PathSpec $sourceRelative)) {
                [void]$tracked.Add($trackedPath)
            }
        }
        $sourceItems = @(Get-ChildItem -LiteralPath $sourceFull -Recurse -File -Force |
            Where-Object { -not ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) })
        foreach ($sourceItem in $sourceItems) {
            $sourceFileRelative = $sourceItem.FullName.Substring($sourceRoot.Length).Replace('\', '/').TrimStart('/')
            if ($gitWorkTree -and -not $tracked.Contains($sourceFileRelative)) {
                continue
            }
            $withinSkill = $sourceItem.FullName.Substring($sourceFull.Length).Replace('\', '/').TrimStart('/')
            $targetFile = "$targetRelative/$withinSkill"
            if ($targetFile -match $excludedSkillPath) {
                continue
            }
            Assert-SourceWithoutLink -Base $sourceRoot -RelativePath $sourceFileRelative -Component $normalized
            Assert-WithinTargetRoot -Base $targetBase -RelativePath $targetFile -Component $normalized | Out-Null
            $componentFiles.Add($targetFile)
            if ($desiredFiles.ContainsKey($targetFile)) {
                throw "Multiple selected components resolve to target '$targetFile'."
            }
            $desiredFiles[$targetFile] = @{
                Path           = $targetFile
                Component      = $normalized
                Kind           = $descriptor.Kind
                Maturity       = 'stable'
                SourceRelative = $sourceFileRelative
                SourceFull     = $sourceItem.FullName
                Sha256         = Get-Sha256 -Path $sourceItem.FullName
            }
        }
        if ($componentFiles.Count -eq 0) {
            throw "Skill component '$normalized' has no files at '$sourceRelative'."
        }
    }
    else {
        if (-not (Test-Path -LiteralPath $sourceFull -PathType Leaf)) {
            throw "Component '$normalized' has no source file at '$sourceRelative'."
        }
        if ($gitWorkTree) {
            $trackedPath = @(Get-TrackedGitPaths -Repository $sourceRoot -PathSpec $sourceRelative)
            if ($trackedPath -notcontains $sourceRelative) {
                throw "Component '$normalized' has no tracked source file at '$sourceRelative'."
            }
        }
        Assert-WithinTargetRoot -Base $targetBase -RelativePath $targetRelative -Component $normalized | Out-Null
        $componentFiles.Add($targetRelative)
        $desiredFiles[$targetRelative] = @{
            Path           = $targetRelative
            Component      = $normalized
            Kind           = $descriptor.Kind
            Maturity       = 'stable'
            SourceRelative = $sourceRelative
            SourceFull     = $sourceFull
            Sha256         = Get-Sha256 -Path $sourceFull
        }
    }

    $plan.Add(@{
            Component = $normalized
            Kind      = $descriptor.Kind
            Maturity  = 'stable'
            Target    = $targetRelative
            Files     = [string[]](ConvertTo-OrdinalOrder -Value @($componentFiles))
        })
}

$componentOrder = ConvertTo-OrdinalOrder -Value @($plan | ForEach-Object { $_.Component })
$planByComponent = @{}
foreach ($item in $plan) {
    $planByComponent[$item.Component] = $item
}
$desiredPathOrder = ConvertTo-OrdinalOrder -Value @($desiredFiles.Keys)
$desiredPathSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($path in $desiredPathOrder) {
    [void]$desiredPathSet.Add($path)
}

$keptComponents = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
if ($KeepExisting) {
    foreach ($kept in $Collisions) {
        $keptPath = ([string]$kept).Trim()
        $canonicalKeptPath = ConvertTo-FlatComponentPath -ComponentPath $keptPath
        [void]$keptComponents.Add($(if ($canonicalKeptPath) { $canonicalKeptPath } else { $keptPath }))
    }
}

$existingFiles = [ordered]@{}
$desiredExistingPath = @{}
$pathMigration = @{}
$migratedPathSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$blockedMigrationPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$blockedMigrationCollisionPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($legacyPath in (ConvertTo-OrdinalOrder -Value @($rawExistingFiles.Keys))) {
    $entry = $rawExistingFiles[$legacyPath]
    $legacyComponent = [string]$entry['component']
    $canonicalComponent = ConvertTo-FlatComponentPath -ComponentPath $legacyComponent
    $canonicalPath = if ($canonicalComponent -and $sources.ContainsKey($canonicalComponent)) {
        Get-MigratedTrackingPath `
            -TrackedPath $legacyPath `
            -LegacyComponent $legacyComponent `
            -CanonicalComponent $canonicalComponent
    }
    else {
        $null
    }

    if (($sources.ContainsKey($legacyComponent) -or $canonicalPath -eq $legacyPath) -and
        $desiredPathSet.Contains($legacyPath)) {
        $existingFiles[$legacyPath] = $entry
        if (-not $desiredExistingPath.Contains($legacyPath)) {
            $desiredExistingPath[$legacyPath] = $legacyPath
        }
        continue
    }

    if (-not $canonicalPath -or -not $desiredPathSet.Contains($canonicalPath)) {
        $existingFiles[$legacyPath] = $entry
        continue
    }

    $legacyFull = Join-Path $targetBase $legacyPath
    $canonicalFull = Join-Path $targetBase $canonicalPath
    $legacyIsRegular = (Test-Path -LiteralPath $legacyFull -PathType Leaf) -and
        -not (Test-IsLinkPath -Path $legacyFull)
    $legacyExists = (Test-Path -LiteralPath $legacyFull) -or (Test-IsLinkPath -Path $legacyFull)
    $canonicalExists = (Test-Path -LiteralPath $canonicalFull) -or
        (Test-IsLinkPath -Path $canonicalFull)
    $managedEligible = [string]$entry['status'] -eq 'managed' -and
        -not ($canonicalComponent -and $keptComponents.Contains($canonicalComponent))
    $destinationAvailable = -not $rawExistingFiles.Contains($canonicalPath) -and
        -not $existingFiles.Contains($canonicalPath) -and -not $canonicalExists
    $sourceAvailable = (-not $legacyExists) -or $legacyIsRegular
    $canMigrate = $managedEligible -and $destinationAvailable -and $sourceAvailable -and
        -not $desiredExistingPath.Contains($canonicalPath)

    if ($canMigrate) {
        $entry['component'] = $canonicalComponent
        $existingFiles[$canonicalPath] = $entry
        $desiredExistingPath[$canonicalPath] = $canonicalPath
        [void]$migratedPathSet.Add($canonicalPath)
        if ($legacyIsRegular) {
            $pathMigration[$canonicalPath] = @{
                OriginalPath = $legacyPath
                OriginalFull = $legacyFull
                TargetPath = $canonicalPath
                TargetFull = $canonicalFull
                Sha256 = Get-Sha256 -Path $legacyFull
            }
        }
        continue
    }

    $existingFiles[$legacyPath] = $entry
    if (-not $desiredExistingPath.Contains($canonicalPath)) {
        $desiredExistingPath[$canonicalPath] = $legacyPath
        if ($managedEligible) {
            [void]$blockedMigrationPaths.Add($canonicalPath)
            if ($canonicalExists -and -not $rawExistingFiles.Contains($canonicalPath)) {
                [void]$blockedMigrationCollisionPaths.Add($canonicalPath)
            }
        }
    }
}

$existingPathOrder = ConvertTo-OrdinalOrder -Value @($existingFiles.Keys)
$desiredExistingPathSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$mappedActivePathSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($desiredPath in $desiredExistingPath.Keys) {
    $mappedPath = [string]$desiredExistingPath[$desiredPath]
    [void]$desiredExistingPathSet.Add($mappedPath)
    if ($mappedPath -cne [string]$desiredPath) {
        [void]$mappedActivePathSet.Add($mappedPath)
    }
}

$deltas = [System.Collections.Generic.List[hashtable]]::new()
foreach ($path in $desiredPathOrder) {
    $desired = $desiredFiles[$path]
    if ($blockedMigrationCollisionPaths.Contains($path)) {
        $deltas.Add(@{
                Type = 'unowned_collision'
                Path = $path
                Component = $desired.Component
                DesiredPath = $path
            })
        continue
    }
    $trackedPath = if ($desiredExistingPath.Contains($path)) {
        [string]$desiredExistingPath[$path]
    }
    else {
        $path
    }
    $targetPath = if ($pathMigration.ContainsKey($path)) {
        [string]$pathMigration[$path].OriginalFull
    }
    else {
        Join-Path $targetBase $trackedPath
    }
    $hasEntry = $existingFiles.Contains($trackedPath)
    $isFile = Test-Path -LiteralPath $targetPath -PathType Leaf
    $exists = Test-Path -LiteralPath $targetPath
    if (-not $hasEntry) {
        $deltas.Add(@{
                Type = if ($exists) { 'unowned_collision' } else { 'addition' }
                Path = $trackedPath
                Component = $desired.Component
                DesiredPath = $path
            })
        continue
    }

    $entry = $existingFiles[$trackedPath]
    if ($entry['status'] -eq 'ejected') {
        $deltas.Add(@{
                Type = 'ejected'; Path = $trackedPath; Component = [string]$entry['component']
                Scope = 'desired'; DesiredPath = $path
            })
        continue
    }
    if (-not $isFile) {
        $deltas.Add(@{
                Type = 'missing'; Path = $trackedPath; Component = [string]$entry['component']
                Scope = 'desired'; DesiredPath = $path
            })
        continue
    }
    $currentHash = Get-Sha256 -Path $targetPath
    if ($currentHash -ne [string]$entry['sha256']) {
        $deltas.Add(@{
                Type = 'user_modified'; Path = $trackedPath; Component = [string]$entry['component']
                Scope = 'desired'; DesiredPath = $path
            })
    }
    elseif ($currentHash -ne [string]$desired.Sha256) {
        $deltas.Add(@{
                Type = 'replacement'; Path = $trackedPath; Component = [string]$desired.Component
                DesiredPath = $path
            })
    }
    else {
        $deltas.Add(@{
                Type = 'unchanged'; Path = $trackedPath; Component = [string]$desired.Component
                DesiredPath = $path
            })
    }
}

foreach ($path in $existingPathOrder) {
    if ($desiredExistingPathSet.Contains($path)) { continue }
    $entry = $existingFiles[$path]
    $componentPath = [string]$entry['component']
    $targetPath = Join-Path $targetBase $path
    $flatComponentPath = ConvertTo-FlatComponentPath -ComponentPath $componentPath
    $moved = -not $sources.ContainsKey($componentPath) -and
        ($optInComponents.Contains($componentPath) -or
        ($flatComponentPath -and $optInComponents.Contains($flatComponentPath)))
    if ($entry['status'] -eq 'ejected') {
        $deltas.Add(@{ Type = 'ejected'; Path = $path; Component = $componentPath; Scope = 'retired'; OptIn = $moved })
    }
    elseif (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
        $deltas.Add(@{ Type = 'missing'; Path = $path; Component = $componentPath; Scope = 'retired'; OptIn = $moved })
    }
    elseif ((Get-Sha256 -Path $targetPath) -ne [string]$entry['sha256']) {
        $deltas.Add(@{ Type = 'user_modified'; Path = $path; Component = $componentPath; Scope = 'retired'; OptIn = $moved })
    }
    else {
        $deltas.Add(@{ Type = 'retired_unchanged'; Path = $path; Component = $componentPath; OptIn = $moved })
    }
}

$deltaByPath = @{}
foreach ($delta in $deltas) {
    $deltaByPath[$delta.Path] = $delta
}
$orderedDeltas = [System.Collections.Generic.List[hashtable]]::new()
foreach ($deltaPath in (ConvertTo-OrdinalOrder -Value @($deltaByPath.Keys))) {
    $orderedDeltas.Add($deltaByPath[$deltaPath])
}
$deltas = @($orderedDeltas)

$acceptedModified = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($accepted in $AcceptModified) {
    $candidate = [string]$accepted
    if ([string]::IsNullOrWhiteSpace($candidate) -or $candidate -match '\p{C}') {
        throw 'AcceptModified paths must be clean target-relative paths.'
    }
    Assert-RelativePath -RelativePath $candidate -Origin 'AcceptModified path'
    $isUnownedCollision = @($deltas | Where-Object {
            $_.ContainsKey('DesiredPath') -and $_.DesiredPath -ceq $candidate -and
            $_.Type -ceq 'unowned_collision'
        }).Count -gt 0
    if (-not $desiredPathSet.Contains($candidate) -or
        (-not $desiredExistingPath.Contains($candidate) -and -not $isUnownedCollision)) {
        throw "AcceptModified path '$candidate' is not a tracked desired file or an unowned collision."
    }
    [void]$acceptedModified.Add($candidate)
}

if ($PreviewUpgrade) {
    if ($RetirePath.Count -gt 0) {
        $previewQuarantineTimestamp = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
        $previewQuarantineRoot = Resolve-QuarantineRoot `
            -RequestedPath $QuarantineDir -TargetBase $targetBase -TimestampName $previewQuarantineTimestamp
        $previewQuarantineManifest = Join-Path $previewQuarantineRoot 'quarantine-manifest.json'
        Assert-AbsolutePathWithoutLink `
            -Path $previewQuarantineManifest -Anchor $targetBase -Component 'quarantine manifest'
        if ((Test-Path -LiteralPath $previewQuarantineManifest) -or
            (Test-IsLinkPath -Path $previewQuarantineManifest)) {
            throw "Quarantine manifest '$previewQuarantineManifest' already exists."
        }
        $previewRetireSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($rawPath in $RetirePath) {
            $path = [string]$rawPath
            if ([string]::IsNullOrWhiteSpace($path) -or $path -match '\p{C}') {
                throw 'RetirePath entries must be clean target-relative paths.'
            }
            Assert-RelativePath -RelativePath $path -Origin 'RetirePath'
            Assert-WithinTargetRoot -Base $targetBase -RelativePath $path -Component 'retirement' | Out-Null
            if (-not $previewRetireSeen.Add($path)) { continue }
            if (-not $existingFiles.Contains($path)) {
                throw "RetirePath '$path' is not tracked."
            }
            if ($desiredPathSet.Contains($path)) {
                throw "RetirePath '$path' is still desired."
            }
            if ($mappedActivePathSet.Contains($path)) {
                throw "RetirePath '$path' is still active as a mapped component path."
            }
            $entry = $existingFiles[$path]
            if ($entry['status'] -ne 'managed') {
                throw "RetirePath '$path' is not managed and cannot be quarantined."
            }
            $targetPath = Join-Path $targetBase $path
            if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf) -or (Test-IsLinkPath -Path $targetPath)) {
                throw "RetirePath '$path' is not an existing regular file."
            }
            if ((Get-Sha256 -Path $targetPath) -ne [string]$entry['sha256']) {
                throw "RetirePath '$path' was modified after installation and cannot be quarantined."
            }
            $destination = Join-Path $previewQuarantineRoot $path
            Assert-AbsolutePathWithoutLink -Path $destination -Anchor $targetBase -Component 'quarantine destination'
            if ((Test-Path -LiteralPath $destination) -or (Test-IsLinkPath -Path $destination)) {
                throw "Quarantine destination '$destination' already exists."
            }
        }
    }
    foreach ($delta in $deltas) {
        $line = "DELTA=$($delta.Type)|PATH=$($delta.Path)|COMPONENT=$($delta.Component)"
        if ($delta.ContainsKey('Scope')) {
            $line += "|SCOPE=$($delta.Scope)"
        }
        if ($delta.ContainsKey('OptIn') -and $delta.OptIn) {
            $line += '|OPT_IN=hve-experimentation'
        }
        Write-Host $line
    }
    foreach ($migrationPath in (ConvertTo-OrdinalOrder -Value @($pathMigration.Keys))) {
        $migration = $pathMigration[$migrationPath]
        Write-Host (
            "DELTA=layout_migration|FROM=$($migration.OriginalPath)|" +
            "PATH=$migrationPath|COMPONENT=$($desiredFiles[$migrationPath].Component)"
        )
    }

    $countByType = @{}
    foreach ($type in @('addition', 'replacement', 'unchanged', 'retired_unchanged', 'user_modified', 'ejected', 'missing', 'unowned_collision')) {
        $countByType[$type] = @($deltas | Where-Object { $_.Type -eq $type }).Count
    }
    $movedCount = @($deltas | Where-Object { $_.ContainsKey('OptIn') -and $_.OptIn }).Count
    $layoutMigrationCount = $pathMigration.Count
    $installedVersion = if ($existingManifestExists) { [string]$existingManifest['version'] } else { 'none' }
    $versionChanged = [string]$version -cne $installedVersion
    $upgradeChanges = (
        $countByType['addition'] +
        $countByType['replacement'] +
        $countByType['retired_unchanged'] +
        $countByType['user_modified'] +
        $countByType['missing'] +
        $countByType['unowned_collision'] +
        $movedCount +
        $layoutMigrationCount
    ) -gt 0

    Write-Host "INSTALLED_VERSION=$installedVersion"
    Write-Host "SOURCE_VERSION=$version"
    Write-Host "VERSION_CHANGED=$(if ($versionChanged) { 'true' } else { 'false' })"
    Write-Host "UPGRADE_HAS_CHANGES=$(if ($upgradeChanges) { 'true' } else { 'false' })"
    Write-Host "SUMMARY_ADDITIONS=$($countByType['addition'])"
    Write-Host "SUMMARY_REPLACEMENTS=$($countByType['replacement'])"
    Write-Host "SUMMARY_UNCHANGED=$($countByType['unchanged'])"
    Write-Host "SUMMARY_RETIRED_UNCHANGED=$($countByType['retired_unchanged'])"
    Write-Host "SUMMARY_USER_MODIFIED=$($countByType['user_modified'])"
    Write-Host "SUMMARY_EJECTED=$($countByType['ejected'])"
    Write-Host "SUMMARY_MISSING=$($countByType['missing'])"
    Write-Host "SUMMARY_UNOWNED_COLLISIONS=$($countByType['unowned_collision'])"
    Write-Host "SUMMARY_MOVED_TO_OPT_IN=$movedCount"
    Write-Host "SUMMARY_LAYOUT_MIGRATIONS=$layoutMigrationCount"
    return
}

if ($ReportOnly) {
    $collisionComponents = [System.Collections.Generic.List[string]]::new()
    $collisionTargets = [System.Collections.Generic.List[string]]::new()
    foreach ($componentPath in $componentOrder) {
        $item = $planByComponent[$componentPath]
        $exists = Test-Path -LiteralPath (Join-Path $targetBase $item.Target)
        if ($exists) {
            $collisionComponents.Add($item.Component)
            $collisionTargets.Add($item.Target)
        }
        Write-Host "COMPONENT=$($item.Component)|KIND=$($item.Kind)|MATURITY=$($item.Maturity)|TARGET=$($item.Target)|EXISTS=$($exists.ToString().ToLowerInvariant())"
    }
    if ($collisionComponents.Count -gt 0) {
        Write-Host 'COLLISIONS_DETECTED=true'
        Write-Host "COLLISION_COMPONENTS=$($collisionComponents -join ',')"
        Write-Host "COLLISION_TARGETS=$($collisionTargets -join ',')"
    }
    else {
        Write-Host 'COLLISIONS_DETECTED=false'
    }
    return
}

$files = [ordered]@{}
foreach ($path in $existingPathOrder) {
    $files[$path] = $existingFiles[$path]
}

$copyActions = [System.Collections.Generic.List[hashtable]]::new()
$entryUpdates = @{}
$messages = [System.Collections.Generic.List[string]]::new()
$protectModified = $PreserveModified -or $existingManifestExists
$blockedChanges = $false

foreach ($componentPath in $componentOrder) {
    $item = $planByComponent[$componentPath]
    if ($keptComponents.Contains($componentPath)) {
        $messages.Add("⏭️ Kept existing: $componentPath")
        continue
    }

    $copied = $false
    foreach ($path in $item.Files) {
        $desired = $desiredFiles[$path]
        $trackedPath = if ($desiredExistingPath.Contains($path)) {
            [string]$desiredExistingPath[$path]
        }
        else {
            $path
        }
        $targetPath = if ($pathMigration.ContainsKey($path)) {
            [string]$pathMigration[$path].OriginalFull
        }
        else {
            Join-Path $targetBase $trackedPath
        }
        if ($blockedMigrationPaths.Contains($path)) {
            $messages.Add("⚠️ Skipped layout collision: $path")
            $blockedChanges = $true
            continue
        }
        if (-not $existingFiles.Contains($trackedPath)) {
            if ($protectModified -and
                ((Test-Path -LiteralPath $targetPath) -or (Test-IsLinkPath -Path $targetPath)) -and
                -not $acceptedModified.Contains($path)) {
                $messages.Add("⚠️ Skipped unowned collision: $path")
                $blockedChanges = $true
                continue
            }
            $targetExists = (Test-Path -LiteralPath $targetPath) -or (Test-IsLinkPath -Path $targetPath)
            if ($targetExists -and
                (-not (Test-Path -LiteralPath $targetPath -PathType Leaf) -or
                    (Test-IsLinkPath -Path $targetPath))) {
                throw "Target path '$path' is not a regular file."
            }
            $expectedTargetSha256 = if ($targetExists) { Get-Sha256 -Path $targetPath } else { '' }
            $copyActions.Add((New-PlannedCopyAction `
                        -Desired $desired `
                        -ExpectedAbsent (-not $targetExists) `
                        -ExpectedTargetSha256 $expectedTargetSha256))
            $entryUpdates[$path] = [ordered]@{
                component = $desired.Component
                kind      = $desired.Kind
                maturity  = $desired.Maturity
                version   = [string]$version
                sha256    = [string]$desired.Sha256
                status    = 'managed'
            }
            $copied = $true
            continue
        }

        $entry = $existingFiles[$trackedPath]
        if ($entry['status'] -eq 'ejected') {
            $messages.Add("🔒 Skipped ejected: $trackedPath")
            continue
        }
        if (Test-IsLinkPath -Path $targetPath) {
            throw "Target path '$trackedPath' is a link."
        }
        if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
            if ((Test-Path -LiteralPath $targetPath) -or (Test-IsLinkPath -Path $targetPath)) {
                throw "Target path '$trackedPath' is not a regular file."
            }
            $copyActions.Add((New-PlannedCopyAction `
                        -Desired $desired `
                        -ExpectedAbsent $true))
            $entryUpdates[$path] = [ordered]@{
                component = $desired.Component
                kind      = $desired.Kind
                maturity  = $desired.Maturity
                version   = [string]$version
                sha256    = [string]$desired.Sha256
                status    = 'managed'
            }
            $copied = $true
            continue
        }

        $currentHash = Get-Sha256 -Path $targetPath
        if ($currentHash -ne [string]$entry['sha256'] -and
            $protectModified -and -not $acceptedModified.Contains($path)) {
            $messages.Add("⚠️ Skipped modified: $trackedPath")
            $blockedChanges = $true
            continue
        }
        if ($currentHash -ne [string]$entry['sha256'] -or $currentHash -ne [string]$desired.Sha256) {
            $copyActions.Add((New-PlannedCopyAction `
                        -Desired $desired `
                        -ExpectedAbsent $false `
                        -ExpectedTargetSha256 $currentHash))
            $entryUpdates[$path] = [ordered]@{
                component = $desired.Component
                kind      = $desired.Kind
                maturity  = $desired.Maturity
                version   = [string]$version
                sha256    = [string]$desired.Sha256
                status    = 'managed'
            }
            $copied = $true
            continue
        }

        $messages.Add("⏭️ Unchanged: $path")
        $metadataMatches =
            [string]$entry['component'] -ceq [string]$desired.Component -and
            [string]$entry['kind'] -ceq [string]$desired.Kind -and
            [string]$entry['maturity'] -ceq [string]$desired.Maturity -and
            [string]$entry['version'] -ceq [string]$version -and
            [string]$entry['sha256'] -ceq [string]$desired.Sha256 -and
            [string]$entry['status'] -ceq 'managed'
        if (-not $metadataMatches) {
            $entryUpdates[$path] = [ordered]@{
                component = $desired.Component
                kind      = $desired.Kind
                maturity  = $desired.Maturity
                version   = [string]$version
                sha256    = [string]$desired.Sha256
                status    = 'managed'
            }
        }
    }
    if ($copied) {
        $messages.Add("✅ Copied $componentPath → $($item.Target)")
    }
}
foreach ($migrationPath in (ConvertTo-OrdinalOrder -Value @($pathMigration.Keys))) {
    $messages.Add("📦 Migrated $($pathMigration[$migrationPath].OriginalPath) → $migrationPath")
}

$retireActions = [System.Collections.Generic.List[hashtable]]::new()
$quarantineRoot = ''
$quarantineTimestamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
$quarantineTimestampName = (Get-Date).ToUniversalTime().ToString('yyyyMMddTHHmmssZ')
if ($RetireUnchanged -and $RetirePath.Count -eq 0) {
    $messages.Add('⏭️ No retired files selected for cleanup')
}
elseif ($RetirePath.Count -gt 0) {
    $quarantineRoot = Resolve-QuarantineRoot -RequestedPath $QuarantineDir -TargetBase $targetBase -TimestampName $quarantineTimestampName
    $plannedQuarantineManifest = Join-Path $quarantineRoot 'quarantine-manifest.json'
    Assert-AbsolutePathWithoutLink `
        -Path $plannedQuarantineManifest -Anchor $targetBase -Component 'quarantine manifest'
    if ((Test-Path -LiteralPath $plannedQuarantineManifest) -or
        (Test-IsLinkPath -Path $plannedQuarantineManifest)) {
        throw "Quarantine manifest '$plannedQuarantineManifest' already exists."
    }
    $retireSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($rawPath in $RetirePath) {
        $path = [string]$rawPath
        if ([string]::IsNullOrWhiteSpace($path) -or $path -match '\p{C}') {
            throw 'RetirePath entries must be clean target-relative paths.'
        }
        Assert-RelativePath -RelativePath $path -Origin 'RetirePath'
        Assert-WithinTargetRoot -Base $targetBase -RelativePath $path -Component 'retirement' | Out-Null
        if (-not $retireSeen.Add($path)) { continue }
        if (-not $existingFiles.Contains($path)) {
            throw "RetirePath '$path' is not tracked."
        }
        if ($desiredPathSet.Contains($path)) {
            throw "RetirePath '$path' is still desired."
        }
        if ($mappedActivePathSet.Contains($path)) {
            throw "RetirePath '$path' is still active as a mapped component path."
        }
        $entry = $existingFiles[$path]
        if ($entry['status'] -ne 'managed') {
            throw "RetirePath '$path' is not managed and cannot be quarantined."
        }
        $targetPath = Join-Path $targetBase $path
        if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf) -or (Test-IsLinkPath -Path $targetPath)) {
            throw "RetirePath '$path' is not an existing regular file."
        }
        $liveHash = Get-Sha256 -Path $targetPath
        if ($liveHash -ne [string]$entry['sha256']) {
            throw "RetirePath '$path' was modified after installation and cannot be quarantined."
        }
        $destination = Join-Path $quarantineRoot $path
        Assert-AbsolutePathWithoutLink -Path $destination -Anchor $TargetBase -Component 'quarantine destination'
        if ((Test-Path -LiteralPath $destination) -or (Test-IsLinkPath -Path $destination)) {
            throw "Quarantine destination '$destination' already exists."
        }
        $retireActions.Add(@{
                Path        = $path
                Sha256      = $liveHash
                Destination = $destination
            })
    }
}

foreach ($entryPath in (ConvertTo-OrdinalOrder -Value @($entryUpdates.Keys))) {
    $files[$entryPath] = $entryUpdates[$entryPath]
}
foreach ($retire in $retireActions) {
    $files.Remove($retire.Path) | Out-Null
}

$orderedFiles = [ordered]@{}
foreach ($path in (ConvertTo-OrdinalOrder -Value @($files.Keys))) {
    $orderedFiles[$path] = $files[$path]
}
$installedComponentSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
foreach ($entry in $orderedFiles.Values) {
    $componentPath = [string]$entry['component']
    if ($componentPath) {
        [void]$installedComponentSet.Add($componentPath)
    }
}
$installedComponents = ConvertTo-OrdinalOrder -Value @($installedComponentSet)
$existingSelectionComponents = if ($existingManifestExists -and $existingManifest['selection'] -is [System.Collections.IDictionary]) {
    [string[]]@($existingManifest['selection']['components'] | ForEach-Object { [string]$_ })
}
else {
    [string[]]@()
}
$selectionChanged = -not (Test-OrdinalStringArrayEqual `
        -Left ([string[]]$installedComponents) `
        -Right ([string[]](ConvertTo-OrdinalOrder -Value $existingSelectionComponents)))
$profileChanged = -not $existingManifestExists -or [string]$existingManifest['selection']['profile'] -cne $SelectionName
$manifestNeedsWrite = -not $existingManifestExists -or
    [string]$existingManifest['version'] -cne [string]$version -or
    [string]$existingManifest['source'] -cne 'microsoft/hve-core' -or
    $profileChanged -or $selectionChanged -or $entryUpdates.Count -gt 0 -or
    $retireActions.Count -gt 0 -or $migratedPathSet.Count -gt 0

if (-not $manifestNeedsWrite) {
    foreach ($message in $messages) {
        Write-Host $message
    }
    if ($blockedChanges) {
        Write-Host '⏭️ No changes made'
    }
    else {
        Write-Host '✅ Already up to date (no changes)'
    }
    return
}

$rollbackRoot = Join-Path $targetBase ".hve-rollback.$([guid]::NewGuid().ToString('N'))"
$backups = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
$createdFiles = [System.Collections.Generic.List[string]]::new()
$createdDirectories = [System.Collections.Generic.List[string]]::new()
$migratedFiles = [System.Collections.Generic.List[hashtable]]::new()
$movedFiles = [System.Collections.Generic.List[hashtable]]::new()
$manifestBackup = $null
$temporaryManifestPath = $null
$createdRecoveryManifest = $false
$publishedTrackingManifest = $false

try {
    $rollbackRelative = $rollbackRoot.Substring($targetBase.Length).Replace('\', '/').TrimStart('/')
    Assert-WithinTargetRoot -Base $targetBase -RelativePath $rollbackRelative -Component 'rollback staging' | Out-Null
    New-Item -ItemType Directory -Path $rollbackRoot -Force | Out-Null
    $createdDirectories.Add($rollbackRoot)

    if ($existingManifestExists) {
        $manifestBackup = Join-Path $rollbackRoot 'manifest.json'
        Copy-Item -LiteralPath $manifestPath -Destination $manifestBackup -Force
    }

    foreach ($migrationPath in (ConvertTo-OrdinalOrder -Value @($pathMigration.Keys))) {
        $migration = $pathMigration[$migrationPath]
        $original = Assert-WithinTargetRoot `
            -Base $targetBase -RelativePath $migration.OriginalPath -Component 'layout migration'
        $destination = Assert-WithinTargetRoot `
            -Base $targetBase -RelativePath $migration.TargetPath -Component 'layout migration'
        if (-not (Test-Path -LiteralPath $original -PathType Leaf) -or
            (Test-IsLinkPath -Path $original) -or
            (Get-Sha256 -Path $original) -ne [string]$migration.Sha256) {
            throw "Migrated path '$($migration.OriginalPath)' changed before the upgrade."
        }
        if ((Test-Path -LiteralPath $destination) -or (Test-IsLinkPath -Path $destination)) {
            throw "Migration destination '$($migration.TargetPath)' appeared during the upgrade."
        }
        $destinationParent = Split-Path -Parent $destination
        foreach ($directory in (Add-MissingDirectories -ParentPath $destinationParent)) {
            $createdDirectories.Add($directory)
        }
        Assert-WithinTargetRoot `
            -Base $targetBase -RelativePath $migration.TargetPath -Component 'layout migration' |
            Out-Null
        if (-not (Test-Path -LiteralPath $destinationParent -PathType Container)) {
            New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null
        }
        Move-Item -LiteralPath $original -Destination $destination
        $migratedFiles.Add(@{
                Original = $original
                Target = $destination
                OriginalPath = $migration.OriginalPath
                TargetPath = $migration.TargetPath
                Moved = $true
            })
        Remove-EmptyPathParents -FilePath $migration.OriginalPath -TargetBase $targetBase
    }

    $backupIndex = 0
    foreach ($action in $copyActions) {
        $sourcePath = [string]$action.SourceFull
        Assert-SourceWithoutLink -Base $sourceRoot -RelativePath ([string]$action.SourceRelative) -Component ([string]$action.Component)
        $currentSourceHash = Get-Sha256 -Path $sourcePath
        if ($currentSourceHash -ne [string]$action.Sha256) {
            throw "Source file '$($action.SourceRelative)' changed during the upgrade."
        }

        $targetPath = Assert-WithinTargetRoot -Base $targetBase -RelativePath ([string]$action.Path) -Component ([string]$action.Component)
        if ((Test-Path -LiteralPath $targetPath) -and -not (Test-Path -LiteralPath $targetPath -PathType Leaf)) {
            throw "Target path '$($action.Path)' is not a regular file."
        }
        if (Test-IsLinkPath -Path $targetPath) {
            throw "Target path '$($action.Path)' is a link."
        }
        $backupPath = $null
        if ($action.ExpectedAbsent) {
            if ((Test-Path -LiteralPath $targetPath) -or (Test-IsLinkPath -Path $targetPath)) {
                throw "Target path '$($action.Path)' appeared before the write."
            }
        }
        else {
            if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf) -or
                (Test-IsLinkPath -Path $targetPath)) {
                throw "Target path '$($action.Path)' disappeared before the write."
            }
            if ((Get-Sha256 -Path $targetPath) -ne [string]$action.ExpectedTargetSha256) {
                throw "Target path '$($action.Path)' changed before the write."
            }
            $backupIndex++
            $backupPath = Join-Path $rollbackRoot "file-$backupIndex"
            Copy-Item -LiteralPath $targetPath -Destination $backupPath -Force
            if ((Get-Sha256 -Path $backupPath) -ne [string]$action.ExpectedTargetSha256) {
                throw "Target path '$($action.Path)' changed while staging its rollback copy."
            }
        }

        $targetParent = Split-Path -Parent $targetPath
        foreach ($directory in (Add-MissingDirectories -ParentPath $targetParent)) {
            if ($directory -and -not (Test-PathWithinBase -Base $targetBase -Path $directory)) {
                throw "Component '$($action.Component)' resolves outside the target root."
            }
            $createdDirectories.Add($directory)
        }
        Assert-WithinTargetRoot -Base $targetBase -RelativePath ([string]$action.Path) -Component ([string]$action.Component) | Out-Null
        if (-not (Test-Path -LiteralPath $targetParent -PathType Container)) {
            New-Item -ItemType Directory -Path $targetParent -Force | Out-Null
        }
        $targetPath = Assert-WithinTargetRoot -Base $targetBase -RelativePath ([string]$action.Path) -Component ([string]$action.Component)
        if ($action.ExpectedAbsent) {
            $destinationStream = [System.IO.File]::Open(
                $targetPath,
                [System.IO.FileMode]::CreateNew,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::None
            )
            [void]$createdFiles.Add([string]$action.Path)
            try {
                $sourceStream = [System.IO.File]::OpenRead($sourcePath)
                try {
                    $sourceStream.CopyTo($destinationStream)
                }
                finally {
                    $sourceStream.Dispose()
                }
            }
            finally {
                $destinationStream.Dispose()
            }
        }
        else {
            if (-not (Test-Path -LiteralPath $targetPath -PathType Leaf) -or
                (Test-IsLinkPath -Path $targetPath) -or
                (Get-Sha256 -Path $targetPath) -ne [string]$action.ExpectedTargetSha256) {
                throw "Target path '$($action.Path)' changed before the write."
            }
            $backups[[string]$action.Path] = $backupPath
            Copy-Item -LiteralPath $sourcePath -Destination $targetPath -Force
        }
        if ((Get-Sha256 -Path $targetPath) -ne [string]$action.Sha256) {
            throw "Copied file '$($action.Path)' does not match the desired digest."
        }
    }

    foreach ($retirePath in (ConvertTo-OrdinalOrder -Value @($retireActions | ForEach-Object { $_.Path }))) {
        $action = @($retireActions | Where-Object { $_.Path -eq $retirePath })[0]
        $sourcePath = Assert-WithinTargetRoot -Base $targetBase -RelativePath $action.Path -Component 'retirement'
        $entry = $existingFiles[$action.Path]
        if ($entry['status'] -ne 'managed' -or -not (Test-Path -LiteralPath $sourcePath -PathType Leaf) -or (Test-IsLinkPath -Path $sourcePath)) {
            throw "RetirePath '$($action.Path)' is no longer an eligible managed file."
        }
        if ((Get-Sha256 -Path $sourcePath) -ne [string]$entry['sha256']) {
            throw "RetirePath '$($action.Path)' changed before quarantine and the upgrade was rolled back."
        }

        if (-not (Test-Path -LiteralPath $quarantineRoot -PathType Container)) {
            foreach ($directory in (Add-MissingDirectories -ParentPath $quarantineRoot)) {
                $createdDirectories.Add($directory)
            }
            Assert-AbsolutePathWithoutLink -Path $quarantineRoot -Anchor $targetBase -Component 'quarantine'
            New-Item -ItemType Directory -Path $quarantineRoot -Force | Out-Null
        }
        Assert-AbsolutePathWithoutLink -Path $quarantineRoot -Anchor $targetBase -Component 'quarantine'
        $destination = [string]$action.Destination
        Assert-AbsolutePathWithoutLink -Path $destination -Anchor $targetBase -Component 'quarantine destination'
        if ((Test-Path -LiteralPath $destination) -or (Test-IsLinkPath -Path $destination)) {
            throw "Quarantine destination '$destination' appeared during the upgrade."
        }
        $destinationParent = Split-Path -Parent $destination
        foreach ($directory in (Add-MissingDirectories -ParentPath $destinationParent)) {
            $createdDirectories.Add($directory)
        }
        Assert-AbsolutePathWithoutLink -Path $destination -Anchor $targetBase -Component 'quarantine destination'
        if (-not (Test-Path -LiteralPath $destinationParent -PathType Container)) {
            New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null
        }
        Assert-AbsolutePathWithoutLink -Path $destination -Anchor $targetBase -Component 'quarantine destination'
        $sourcePath = Assert-WithinTargetRoot `
            -Base $targetBase -RelativePath $action.Path -Component 'retirement'
        if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf) -or
            (Test-IsLinkPath -Path $sourcePath) -or
            (Get-Sha256 -Path $sourcePath) -ne [string]$entry['sha256']) {
            throw "RetirePath '$($action.Path)' changed before quarantine and the upgrade was rolled back."
        }
        $pair = @{ Original = $sourcePath; Quarantine = $destination; Relative = $action.Path; Moved = $false }
        Move-Item -LiteralPath $sourcePath -Destination $destination
        $pair.Moved = $true
        $movedFiles.Add($pair)
        Remove-EmptyPathParents -FilePath $action.Path -TargetBase $targetBase
    }

    if ($retireActions.Count -gt 0) {
        $movedManifestFiles = [System.Collections.Generic.List[object]]::new()
        foreach ($retirePath in (ConvertTo-OrdinalOrder -Value @($retireActions | ForEach-Object { $_.Path }))) {
            $action = @($retireActions | Where-Object { $_.Path -eq $retirePath })[0]
            $movedManifestFiles.Add([ordered]@{
                    originalPath   = $action.Path
                    quarantinePath = $action.Path
                    sha256         = $action.Sha256
                })
        }
        $movedManifest = [ordered]@{
            timestamp     = $quarantineTimestamp
            sourceVersion = [string]$version
            files         = @($movedManifestFiles)
        }
        $quarantineManifestPath = Join-Path $quarantineRoot 'quarantine-manifest.json'
        Assert-AbsolutePathWithoutLink -Path $quarantineManifestPath -Anchor $targetBase -Component 'quarantine manifest'
        if ((Test-Path -LiteralPath $quarantineManifestPath) -or
            (Test-IsLinkPath -Path $quarantineManifestPath)) {
            throw "Quarantine manifest '$quarantineManifestPath' appeared during the upgrade."
        }
        $recoveryBytes = [System.Text.UTF8Encoding]::new($false).GetBytes(
            ($movedManifest | ConvertTo-Json -Depth 10)
        )
        $recoveryStream = [System.IO.File]::Open(
            $quarantineManifestPath,
            [System.IO.FileMode]::CreateNew,
            [System.IO.FileAccess]::Write,
            [System.IO.FileShare]::None
        )
        $createdRecoveryManifest = $true
        try {
            $recoveryStream.Write($recoveryBytes, 0, $recoveryBytes.Length)
        }
        finally {
            $recoveryStream.Dispose()
        }
    }

    $manifest = [ordered]@{
        schemaVersion = $schemaVersion
        source        = 'microsoft/hve-core'
        version       = [string]$version
        installed     = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        selection     = [ordered]@{
            profile    = $SelectionName
            components = $installedComponents
        }
        files         = $orderedFiles
    }
    Assert-ManifestNotLink -Path $manifestPath
    $temporaryManifestName = ".hve-tracking.json.$([guid]::NewGuid().ToString('N')).tmp"
    $temporaryManifestPath = Join-Path $targetBase $temporaryManifestName
    Assert-WithinTargetRoot `
        -Base $targetBase -RelativePath $temporaryManifestName -Component 'tracking manifest temp' |
        Out-Null
    $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $temporaryManifestPath -Encoding utf8
    Assert-ManifestNotLink -Path $manifestPath
    Assert-WithinTargetRoot -Base $targetBase -RelativePath '.hve-tracking.json' -Component 'tracking manifest' | Out-Null
    if ($existingManifestExists) {
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf) -or
            (Get-Sha256 -Path $manifestPath) -ne $manifestBaselineSha256) {
            throw '.hve-tracking.json changed after transaction planning; refusing to overwrite it.'
        }
    }
    elseif ((Test-Path -LiteralPath $manifestPath) -or (Test-IsLinkPath -Path $manifestPath)) {
        throw '.hve-tracking.json appeared after transaction planning; refusing to overwrite it.'
    }
    Move-Item -LiteralPath $temporaryManifestPath -Destination $manifestPath -Force
    $publishedTrackingManifest = $true
    $temporaryManifestPath = $null
}
catch {
    $originalFailure = $_
    $rollbackFailure = $null
    try {
        $rollbackQuarantineManifest = if ($quarantineRoot) {
            Join-Path $quarantineRoot 'quarantine-manifest.json'
        }
        else {
            $null
        }
        if ($createdRecoveryManifest -and $rollbackQuarantineManifest -and
            (Test-Path -LiteralPath $rollbackQuarantineManifest -PathType Leaf) -and
            -not (Test-IsLinkPath -Path $rollbackQuarantineManifest)) {
            Remove-Item -LiteralPath $rollbackQuarantineManifest -Force
        }
        for ($index = $movedFiles.Count - 1; $index -ge 0; $index--) {
            $pair = $movedFiles[$index]
            if ($pair.Moved -and (Test-Path -LiteralPath $pair.Quarantine -PathType Leaf) -and -not (Test-IsLinkPath -Path $pair.Quarantine)) {
                $parent = Split-Path -Parent $pair.Original
                Assert-AbsolutePathWithoutLink -Path $parent -Anchor $targetBase -Component 'rollback'
                if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                Move-Item -LiteralPath $pair.Quarantine -Destination $pair.Original
            }
        }
        for ($index = $createdFiles.Count - 1; $index -ge 0; $index--) {
            $created = Assert-WithinTargetRoot -Base $targetBase -RelativePath $createdFiles[$index] -Component 'rollback'
            if ((Test-Path -LiteralPath $created -PathType Leaf) -and -not (Test-IsLinkPath -Path $created)) {
                Remove-Item -LiteralPath $created -Force
            }
        }
        foreach ($path in $backups.Keys) {
            $restorePath = Assert-WithinTargetRoot -Base $targetBase -RelativePath $path -Component 'rollback'
            if (Test-IsLinkPath -Path $restorePath) {
                throw "Cannot safely restore '$path' because its path became a link."
            }
            Copy-Item -LiteralPath $backups[$path] -Destination $restorePath -Force
        }
        for ($index = $migratedFiles.Count - 1; $index -ge 0; $index--) {
            $pair = $migratedFiles[$index]
            if ($pair.Moved -and (Test-Path -LiteralPath $pair.Target -PathType Leaf) -and
                -not (Test-IsLinkPath -Path $pair.Target)) {
                $parent = Split-Path -Parent $pair.Original
                Assert-AbsolutePathWithoutLink -Path $parent -Anchor $targetBase -Component 'rollback'
                if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                Move-Item -LiteralPath $pair.Target -Destination $pair.Original
            }
        }
        if ($publishedTrackingManifest) {
            Assert-ManifestNotLink -Path $manifestPath
            if ($existingManifestExists -and $manifestBackup -and (Test-Path -LiteralPath $manifestBackup -PathType Leaf)) {
                Copy-Item -LiteralPath $manifestBackup -Destination $manifestPath -Force
            }
            elseif (-not $existingManifestExists -and (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
                Remove-Item -LiteralPath $manifestPath -Force
            }
        }
        $orderedCreatedDirectories = @($createdDirectories | Where-Object { $_ -ne $rollbackRoot } |
                Sort-Object { $_.Length } -Descending)
        foreach ($directory in $orderedCreatedDirectories) {
            if ((Test-Path -LiteralPath $directory -PathType Container) -and
                @(Get-ChildItem -LiteralPath $directory -Force -ErrorAction SilentlyContinue).Count -eq 0) {
                Remove-Item -LiteralPath $directory -Force
            }
        }
    }
    catch {
        $rollbackFailure = $_
    }

    if ($rollbackFailure) {
        throw "Upgrade failed: $($originalFailure.Exception.Message) Rollback also failed: $($rollbackFailure.Exception.Message)"
    }
    throw
}
finally {
    if ($temporaryManifestPath -and (Test-Path -LiteralPath $temporaryManifestPath)) {
        Remove-Item -LiteralPath $temporaryManifestPath -Force
    }
    if ($rollbackRoot -and (Test-Path -LiteralPath $rollbackRoot)) {
        Remove-Item -LiteralPath $rollbackRoot -Recurse -Force
    }
}

foreach ($message in $messages) {
    Write-Host $message
}
if ($retireActions.Count -gt 0) {
    Write-Host "QUARANTINE_DIR=$quarantineRoot"
    foreach ($path in (ConvertTo-OrdinalOrder -Value @($retireActions | ForEach-Object { $_.Path }))) {
        $action = $retireActions | Where-Object { $_.Path -eq $path } | Select-Object -First 1
        Write-Host "📦 Quarantined $path → $($action.Destination)"
    }
}
Write-Host '✅ Created .hve-tracking.json'
