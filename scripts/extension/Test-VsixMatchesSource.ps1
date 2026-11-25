#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Verifies that a packaged HVE Core VSIX matches its source commit.
.DESCRIPTION
    Compares every file in the VSIX extension/ payload with the file at the same
    repository path in the git tree of the source commit, byte for byte. Files that
    packaging generates or rewrites are listed in vsix-source-exclusions.json and are
    checked by their rule instead:

    * prepared: bytes equal the file Prepare-Extension.ps1 writes for the source commit.
    * rendered: bytes equal the Markdown that vsce renders from the prepared README or
      the tracked changelog, which captures relative-link rewriting.
    * copied: bytes equal a named tracked file.
    * manifest: the VSIX manifest identity, engine, and asset paths describe the package.
    * content-types: the content-type map declares exactly the packaged extensions.

    Any other difference, a payload file absent from the source commit, an unlisted
    root-level file, or a listed file missing from the VSIX fails the check. The
    working tree must be the clean source commit, because prepared and rendered files
    are regenerated from it. Run it on a checkout whose tracked bytes equal the
    committed blobs, as the release workflow does on Linux. A checkout that converts
    line endings packages different bytes and fails the comparison.
.PARAMETER VsixPath
    Packaged VSIX to verify.
.PARAMETER SourceCommit
    Full 40-character commit SHA that the VSIX was packaged from.
.PARAMETER RepoRoot
    Repository root. Defaults to the repository that contains this script.
.PARAMETER ExclusionsPath
    Exclusion list. Defaults to scripts/extension/vsix-source-exclusions.json.
.PARAMETER VsceCommand
    vsce executable that renders Markdown for rendered rules. Defaults to vsce on PATH.
.EXAMPLE
    ./scripts/extension/Test-VsixMatchesSource.ps1 -VsixPath ./extension/hve-core-3.2.2.vsix -SourceCommit (git rev-parse HEAD)
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$VsixPath = '',

    [Parameter(Mandatory = $false)]
    [string]$SourceCommit = '',

    [Parameter(Mandatory = $false)]
    [string]$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path,

    [Parameter(Mandatory = $false)]
    [string]$ExclusionsPath = (Join-Path $PSScriptRoot 'vsix-source-exclusions.json'),

    [Parameter(Mandatory = $false)]
    [string]$VsceCommand = 'vsce'
)

$ErrorActionPreference = 'Stop'

# Prepare-Extension.ps1 and ArtifactHelpers.psm1 import CIHelpers with -Force, which drops its
# functions from this scope. Dot-sourcing Prepare first and importing CIHelpers last keeps them.
. (Join-Path $PSScriptRoot 'Prepare-Extension.ps1')
Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force

function Read-GitBatchLine {
    <#
    .SYNOPSIS
    Reads one newline-terminated response header from git cat-file --batch.
    .PARAMETER Stream
    Standard output stream of the cat-file process.
    .OUTPUTS
    [string] Header text without the newline.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.Stream]$Stream
    )

    $bytes = [System.Collections.Generic.List[byte]]::new()
    while ($true) {
        $value = $Stream.ReadByte()
        if ($value -lt 0) { throw 'git cat-file ended before a response header' }
        if ($value -eq 10) { break }
        $bytes.Add([byte]$value)
    }
    return [System.Text.Encoding]::UTF8.GetString($bytes.ToArray())
}

function Read-GitBatchContent {
    <#
    .SYNOPSIS
    Reads one object body and its trailing newline from git cat-file --batch.
    .PARAMETER Stream
    Standard output stream of the cat-file process.
    .PARAMETER Length
    Object size declared by the response header.
    .OUTPUTS
    [byte[]] Object bytes.
    #>
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory = $true)]
        [System.IO.Stream]$Stream,

        [Parameter(Mandatory = $true)]
        [int64]$Length
    )

    $content = [byte[]]::new([int]$Length)
    $offset = 0
    while ($offset -lt $content.Length) {
        $read = $Stream.Read($content, $offset, $content.Length - $offset)
        if ($read -le 0) { throw 'git cat-file ended inside an object' }
        $offset += $read
    }
    if ($Stream.ReadByte() -ne 10) { throw 'git cat-file object is not newline terminated' }
    return , $content
}

function Read-GitBlobs {
    <#
    .SYNOPSIS
    Reads committed file bytes exactly as the object database stores them.
    .DESCRIPTION
    Runs one git cat-file --batch process in lockstep with its requests, so checkout
    filters such as line-ending conversion never change the compared bytes.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER Commit
    Commit whose tree supplies the files.
    .PARAMETER Path
    Repository-relative file paths.
    .OUTPUTS
    [System.Collections.Generic.Dictionary[string, object]] Path to file bytes. A path that is not a blob in the commit maps to $null.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$Commit,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Path
    )

    $blobs = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    if ($Path.Count -eq 0) { return , $blobs }

    $startInfo = [System.Diagnostics.ProcessStartInfo]::new('git')
    foreach ($argument in @('-C', $RepoRoot, 'cat-file', '--batch')) {
        [void]$startInfo.ArgumentList.Add($argument)
    }
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardInputEncoding = [System.Text.UTF8Encoding]::new($false)
    $startInfo.UseShellExecute = $false

    $process = [System.Diagnostics.Process]::Start($startInfo)
    try {
        $errorText = $process.StandardError.ReadToEndAsync()
        $process.StandardInput.AutoFlush = $true
        $stream = $process.StandardOutput.BaseStream
        foreach ($item in $Path) {
            $process.StandardInput.Write("${Commit}:${item}`n")
            $fields = (Read-GitBatchLine -Stream $stream) -split ' '
            if ($fields[-1] -in @('missing', 'ambiguous')) {
                $blobs[$item] = $null
                continue
            }
            $content = Read-GitBatchContent -Stream $stream -Length ([int64]$fields[2])
            if ($fields[1] -eq 'blob') {
                $blobs[$item] = $content
            }
            else {
                $blobs[$item] = $null
            }
        }
        $process.StandardInput.Close()
        $process.WaitForExit()
        if ($process.ExitCode -ne 0) {
            throw "git cat-file failed: $($errorText.Result.Trim())"
        }
    }
    finally {
        $process.Dispose()
    }
    return , $blobs
}

function Assert-SourceWorkingTree {
    <#
    .SYNOPSIS
    Confirms that the repository is the clean source commit.
    .DESCRIPTION
    Prepared and rendered files are regenerated from the working tree, so HEAD must be
    the source commit and no tracked file may differ from it. Untracked generated output
    is allowed.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER SourceCommit
    Commit that the VSIX was packaged from.
    .OUTPUTS
    [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$SourceCommit
    )

    $head = @(git -C $RepoRoot rev-parse --verify --quiet 'HEAD^{commit}')
    if ($LASTEXITCODE -ne 0 -or $head.Count -eq 0) { throw "Repository HEAD is not a commit: $RepoRoot" }
    if ($head[0] -cne $SourceCommit) {
        throw "Working tree HEAD $($head[0]) is not the source commit $SourceCommit"
    }
    $changes = @(git -C $RepoRoot status --porcelain --untracked-files=no)
    if ($LASTEXITCODE -ne 0) { throw "git status failed in $RepoRoot" }
    if ($changes.Count -gt 0) {
        throw "Tracked files differ from the source commit: $($changes[0].Trim())"
    }
}

#endregion Git source

#region VSIX entries

function Get-VsixEntryNameProblem {
    <#
    .SYNOPSIS
    Reports why an archive entry name is unsafe to map onto a repository path.
    .PARAMETER Name
    Archive entry name.
    .OUTPUTS
    [string] Problem description, or $null when the name is a safe relative path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Name
    )

    if ([string]::IsNullOrEmpty($Name)) { return 'the name is empty' }
    if ($Name.StartsWith('/', [System.StringComparison]::Ordinal) -or $Name.Contains('\') -or $Name.Contains(':')) {
        return 'the name is absolute or uses a platform separator'
    }
    if ($Name -match '[\x00-\x1f]') { return 'the name contains a control character' }
    foreach ($segment in ($Name -split '/')) {
        if ($segment -eq '' -or $segment -eq '.' -or $segment -eq '..') {
            return 'the name has an empty or relative segment'
        }
    }
    return $null
}

function Read-VsixEntries {
    <#
    .SYNOPSIS
    Reads every file entry of a VSIX archive into memory.
    .PARAMETER Path
    VSIX file path.
    .OUTPUTS
    [pscustomobject[]] Entries with Name and Bytes properties, in archive order.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $archive = [System.IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entries = [System.Collections.Generic.List[pscustomobject]]::new()
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName.EndsWith('/', [System.StringComparison]::Ordinal)) { continue }
            $stream = $entry.Open()
            try {
                $buffer = [System.IO.MemoryStream]::new()
                try {
                    $stream.CopyTo($buffer)
                    $entries.Add([pscustomobject]@{ Name = $entry.FullName; Bytes = $buffer.ToArray() })
                }
                finally {
                    $buffer.Dispose()
                }
            }
            finally {
                $stream.Dispose()
            }
        }
        return $entries.ToArray()
    }
    finally {
        $archive.Dispose()
    }
}

#endregion VSIX entries

#region Exclusions

function Read-VsixSourceExclusions {
    <#
    .SYNOPSIS
    Reads and validates the exclusion list that names files checked by rule.
    .PARAMETER Path
    Exclusion list path.
    .OUTPUTS
    [pscustomobject[]] Validated rules with Path, Rule, Origin, Source, and Reason properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Exclusion list not found: $Path" }
    $document = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
    if ([int]$document.schemaVersion -ne 1) { throw "Unsupported exclusion list schema version in $Path" }

    if (@($document.files).Count -eq 0) { throw "Exclusion list has no files: $Path" }
    $allowedFields = @('path', 'rule', 'origin', 'source', 'reason')
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    $rules = [System.Collections.Generic.List[pscustomobject]]::new()
    foreach ($item in @($document.files)) {
        $unknown = @($item.PSObject.Properties.Name | Where-Object { $_ -notin $allowedFields })
        if ($unknown.Count -gt 0) { throw "Exclusion '$($item.path)' has unknown field '$($unknown[0])'" }

        $path = [string]$item.path
        $rule = [string]$item.rule
        $origin = [string]$item.origin
        $source = [string]$item.source
        if ([string]::IsNullOrWhiteSpace([string]$item.reason)) { throw "Exclusion '$path' needs a reason" }
        if (-not $seen.Add($path)) { throw "Exclusion '$path' is listed more than once" }

        $valid = switch ($rule) {
            'prepared' { $path -ceq 'extension/package.json' -and -not $origin -and $source -ceq 'package.json' }
            'rendered' {
                ($path -ceq 'extension/readme.md' -and $origin -ceq 'prepared' -and $source -ceq 'README.md') -or
                ($path -ceq 'extension/changelog.md' -and $origin -ceq 'tracked' -and $source -ceq 'CHANGELOG.md')
            }
            'copied' {
                $path -match '^extension/[^/]+$' -and -not $origin -and -not (Get-VsixEntryNameProblem -Name $source)
            }
            'manifest' { $path -ceq 'extension.vsixmanifest' -and -not $origin -and -not $source }
            'content-types' { $path -ceq '[Content_Types].xml' -and -not $origin -and -not $source }
            default { throw "Exclusion '$path' has unknown rule '$rule'" }
        }
        if (-not $valid) { throw "Exclusion '$path' has an invalid path, origin, or source for rule '$rule'" }

        $rules.Add([pscustomobject]@{
                Path   = $path
                Rule   = $rule
                Origin = $origin
                Source = $source
                Reason = [string]$item.reason
            })
    }
    return $rules.ToArray()
}

#endregion Exclusions

#region Container documents

function ConvertFrom-VsixXml {
    <#
    .SYNOPSIS
    Parses VSIX container XML with DTD processing prohibited.
    .PARAMETER Bytes
    XML document bytes.
    .OUTPUTS
    [System.Xml.XmlDocument] Parsed document.
    #>
    [CmdletBinding()]
    [OutputType([System.Xml.XmlDocument])]
    param(
        [Parameter(Mandatory = $true)]
        [byte[]]$Bytes
    )

    $settings = [System.Xml.XmlReaderSettings]::new()
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
    $settings.XmlResolver = $null
    $stream = [System.IO.MemoryStream]::new($Bytes)
    try {
        $reader = [System.Xml.XmlReader]::Create($stream, $settings)
        try {
            $document = [System.Xml.XmlDocument]::new()
            $document.Load($reader)
            return $document
        }
        finally {
            $reader.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}

function Get-VsixManifestFailure {
    <#
    .SYNOPSIS
    Checks the VSIX manifest identity, engine, and asset paths against the packaged payload.
    .PARAMETER ManifestBytes
    extension.vsixmanifest bytes.
    .PARAMETER PackageJson
    Packaged extension/package.json as an object, or $null when it is absent.
    .PARAMETER EntryNames
    Every packaged entry name.
    .OUTPUTS
    [string[]] Failure messages, empty when the manifest matches the package.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [byte[]]$ManifestBytes,

        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [psobject]$PackageJson,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$EntryNames
    )

    try {
        $document = ConvertFrom-VsixXml -Bytes $ManifestBytes
    }
    catch {
        return [string[]]@("extension.vsixmanifest is not well-formed XML: $($_.Exception.Message)")
    }
    if ($null -eq $PackageJson) {
        return [string[]]@('extension.vsixmanifest cannot be checked without a packaged extension/package.json')
    }

    $failures = [System.Collections.Generic.List[string]]::new()
    $metadata = "/*[local-name()='PackageManifest']/*[local-name()='Metadata']"
    $identity = $document.SelectSingleNode("$metadata/*[local-name()='Identity']")
    if ($null -eq $identity) { return [string[]]@('extension.vsixmanifest has no Identity element') }

    $expectedIdentity = [ordered]@{
        Id        = [string]$PackageJson.name
        Version   = [string]$PackageJson.version
        Publisher = [string]$PackageJson.publisher
    }
    foreach ($attribute in $expectedIdentity.Keys) {
        $actual = $identity.GetAttribute($attribute)
        if ($actual -cne $expectedIdentity[$attribute]) {
            $failures.Add("extension.vsixmanifest Identity $attribute '$actual' does not match package.json '$($expectedIdentity[$attribute])'")
        }
    }

    $expectedEngine = [string]$PackageJson.engines.vscode
    $engine = $document.SelectSingleNode("$metadata/*[local-name()='Properties']/*[local-name()='Property'][@Id='Microsoft.VisualStudio.Code.Engine']")
    if ($null -eq $engine -or $engine.GetAttribute('Value') -cne $expectedEngine) {
        $failures.Add("extension.vsixmanifest engine does not match package.json engines.vscode '$expectedEngine'")
    }

    $referenced = [System.Collections.Generic.List[string]]::new()
    foreach ($asset in $document.SelectNodes("//*[local-name()='Asset']")) {
        $referenced.Add($asset.GetAttribute('Path'))
    }
    foreach ($element in @('License', 'Icon')) {
        $node = $document.SelectSingleNode("$metadata/*[local-name()='$element']")
        if ($null -ne $node) { $referenced.Add($node.InnerText) }
    }
    foreach ($path in $referenced) {
        if ($path -cnotin $EntryNames) {
            $failures.Add("extension.vsixmanifest references '$path', which is not packaged")
        }
    }
    return [string[]]$failures.ToArray()
}

function Get-VsixFileExtension {
    <#
    .SYNOPSIS
    Returns the extension that vsce declares for an archive entry, including its dot.
    .DESCRIPTION
    Dotfiles such as .npmrc have no extension, matching the Default entries vsce writes.
    .PARAMETER Name
    Archive entry name.
    .OUTPUTS
    [string] Extension with its leading dot, or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $fileName = $Name.Substring($Name.LastIndexOf('/') + 1)
    $dot = $fileName.LastIndexOf('.')
    if ($dot -le 0) { return '' }
    return $fileName.Substring($dot)
}

function Get-VsixContentTypesFailure {
    <#
    .SYNOPSIS
    Checks that the content-type map declares exactly the packaged extensions.
    .PARAMETER ContentTypesBytes
    [Content_Types].xml bytes.
    .PARAMETER EntryNames
    Every packaged entry name.
    .OUTPUTS
    [string[]] Failure messages, empty when the map is exact.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [byte[]]$ContentTypesBytes,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$EntryNames
    )

    try {
        $document = ConvertFrom-VsixXml -Bytes $ContentTypesBytes
    }
    catch {
        return [string[]]@("[Content_Types].xml is not well-formed XML: $($_.Exception.Message)")
    }

    $failures = [System.Collections.Generic.List[string]]::new()
    $declared = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($default in $document.SelectNodes("/*[local-name()='Types']/*[local-name()='Default']")) {
        $extension = $default.GetAttribute('Extension')
        if (-not $declared.Add($extension)) { $failures.Add("[Content_Types].xml repeats Default '$extension'") }
    }
    if ($document.SelectNodes("/*[local-name()='Types']/*[local-name()='Override']").Count -gt 0) {
        $failures.Add('[Content_Types].xml declares Override entries, which packaging does not produce')
    }

    $packaged = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $EntryNames) {
        if ($name -ceq '[Content_Types].xml') { continue }
        $extension = Get-VsixFileExtension -Name $name
        if ($extension) { [void]$packaged.Add($extension) }
    }
    foreach ($extension in ($packaged | Sort-Object)) {
        if (-not $declared.Contains($extension)) {
            $failures.Add("[Content_Types].xml has no Default for packaged extension '$extension'")
        }
    }
    foreach ($extension in ($declared | Sort-Object)) {
        if (-not $packaged.Contains($extension)) {
            $failures.Add("[Content_Types].xml declares Default '$extension', which no packaged file uses")
        }
    }
    return [string[]]$failures.ToArray()
}

#endregion Container documents

#region Comparison

function Test-ByteSequenceEqual {
    <#
    .SYNOPSIS
    Compares two byte arrays for exact equality.
    .PARAMETER Left
    First byte array.
    .PARAMETER Right
    Second byte array.
    .OUTPUTS
    [bool] True when both arrays hold identical bytes.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [byte[]]$Left,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [byte[]]$Right
    )

    if ($Left.Length -ne $Right.Length) { return $false }
    return [System.Linq.Enumerable]::SequenceEqual($Left, $Right)
}

function Test-VsixPackageAgainstSource {
    <#
    .SYNOPSIS
    Compares packaged entries with committed bytes and rule expectations.
    .DESCRIPTION
    Pure comparison used by Invoke-VsixSourceCheck. It reads neither the repository nor
    the archive, so every rule can be exercised from in-memory bytes.
    .PARAMETER Entries
    Packaged file entries with Name and Bytes properties.
    .PARAMETER Exclusions
    Validated rules from Read-VsixSourceExclusions.
    .PARAMETER SourceBytes
    Repository path to committed bytes. A $null value marks a path absent from the source commit.
    .PARAMETER ExpectedBytes
    Packaged path to the bytes that prepared and rendered rules require.
    .OUTPUTS
    [pscustomobject] Passed, Failures, Compared, and Excluded.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Entries,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Exclusions,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[string, object]]$SourceBytes,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[string, object]]$ExpectedBytes
    )

    $failures = [System.Collections.Generic.List[string]]::new()
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $files = [System.Collections.Generic.List[pscustomobject]]::new()
    foreach ($entry in $Entries) {
        if ($entry.Name.EndsWith('/', [System.StringComparison]::Ordinal)) { continue }
        $problem = Get-VsixEntryNameProblem -Name $entry.Name
        if ($null -ne $problem) {
            $failures.Add("Unsafe entry name '$($entry.Name)': $problem")
            continue
        }
        if (-not $names.Add($entry.Name)) {
            $failures.Add("Duplicate entry name '$($entry.Name)'")
            continue
        }
        $files.Add($entry)
    }
    $fileNames = [string[]]@($files | ForEach-Object { $_.Name })

    $rules = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($rule in $Exclusions) { $rules[$rule.Path] = $rule }
    $byName = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    foreach ($file in $files) { $byName[$file.Name] = $file }

    $payloadPrefix = 'extension/'
    $compared = 0
    $excluded = 0
    foreach ($file in $files) {
        if ($rules.ContainsKey($file.Name)) {
            $excluded++
            $rule = $rules[$file.Name]
            switch ($rule.Rule) {
                { $_ -in @('prepared', 'rendered') } {
                    if (-not $ExpectedBytes.ContainsKey($file.Name)) {
                        $failures.Add("No expected bytes were produced for '$($file.Name)'")
                    }
                    elseif (-not (Test-ByteSequenceEqual -Left $file.Bytes -Right $ExpectedBytes[$file.Name])) {
                        $failures.Add("'$($file.Name)' differs from its $($rule.Rule) source '$($rule.Source)'")
                    }
                }
                'copied' {
                    $sourceFile = $null
                    if ($SourceBytes.ContainsKey($rule.Source)) { $sourceFile = $SourceBytes[$rule.Source] }
                    if ($null -eq $sourceFile) {
                        $failures.Add("Source '$($rule.Source)' for '$($file.Name)' is absent from the source commit")
                    }
                    elseif (-not (Test-ByteSequenceEqual -Left $file.Bytes -Right $sourceFile)) {
                        $failures.Add("'$($file.Name)' differs from source '$($rule.Source)'")
                    }
                }
                'manifest' {
                    $packageJson = $null
                    if ($byName.ContainsKey('extension/package.json')) {
                        try {
                            $text = [System.Text.Encoding]::UTF8.GetString($byName['extension/package.json'].Bytes)
                            $packageJson = $text | ConvertFrom-Json
                        }
                        catch {
                            $packageJson = $null
                        }
                    }
                    foreach ($failure in (Get-VsixManifestFailure -ManifestBytes $file.Bytes -PackageJson $packageJson -EntryNames $fileNames)) {
                        $failures.Add($failure)
                    }
                }
                'content-types' {
                    foreach ($failure in (Get-VsixContentTypesFailure -ContentTypesBytes $file.Bytes -EntryNames $fileNames)) {
                        $failures.Add($failure)
                    }
                }
            }
        }
        elseif ($file.Name.StartsWith($payloadPrefix, [System.StringComparison]::Ordinal)) {
            $compared++
            $relative = $file.Name.Substring($payloadPrefix.Length)
            $sourceFile = $null
            if ($SourceBytes.ContainsKey($relative)) { $sourceFile = $SourceBytes[$relative] }
            if ($null -eq $sourceFile) {
                $failures.Add("'$($file.Name)' has no file at '$relative' in the source commit")
            }
            elseif (-not (Test-ByteSequenceEqual -Left $file.Bytes -Right $sourceFile)) {
                $failures.Add("'$($file.Name)' differs from '$relative' in the source commit")
            }
        }
        else {
            $failures.Add("Unlisted root-level file '$($file.Name)' is not in the exclusion list")
        }
    }

    foreach ($rule in $Exclusions) {
        if (-not $byName.ContainsKey($rule.Path)) {
            $failures.Add("Listed file '$($rule.Path)' is missing from the VSIX")
        }
    }

    return [pscustomobject]@{
        Passed   = ($failures.Count -eq 0)
        Failures = [string[]]$failures.ToArray()
        Compared = $compared
        Excluded = $excluded
    }
}

#endregion Comparison

#region Rendering

function Get-VsixExpectedBytes {
    <#
    .SYNOPSIS
    Regenerates prepared files and renders Markdown with vsce for the source commit.
    .DESCRIPTION
    Prepare-Extension.ps1 writes into a scratch directory, never the repository. vsce then
    packages that directory, so the rendered Markdown carries the same link rewriting that
    packaging applies. Its output is the only expectation for the rendered rules.
    .PARAMETER RepoRoot
    Repository root at the source commit.
    .PARAMETER Rules
    Validated exclusion rules.
    .PARAMETER SourceBytes
    Committed bytes for the tracked inputs that rules require.
    .PARAMETER VsceCommand
    vsce executable.
    .PARAMETER WorkDirectory
    Scratch directory.
    .OUTPUTS
    [System.Collections.Generic.Dictionary[string, object]] Packaged path to expected bytes.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Rules,

        [Parameter(Mandatory = $true)]
        [System.Collections.Generic.Dictionary[string, object]]$SourceBytes,

        [Parameter(Mandatory = $true)]
        [string]$VsceCommand,

        [Parameter(Mandatory = $true)]
        [string]$WorkDirectory
    )

    $expected = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    $renderDirectory = Join-Path $WorkDirectory 'render'
    [void](New-Item -ItemType Directory -Path $renderDirectory -Force)
    $prepared = Invoke-PrepareExtension -ExtensionDirectory $renderDirectory -RepoRoot $RepoRoot
    if (-not $prepared.Success) { throw "Prepare-Extension.ps1 failed: $($prepared.ErrorMessage)" }

    foreach ($rule in @($Rules | Where-Object { $_.Rule -eq 'prepared' })) {
        $expected[$rule.Path] = [System.IO.File]::ReadAllBytes((Join-Path $renderDirectory $rule.Source))
    }

    $renderRules = @($Rules | Where-Object { $_.Rule -eq 'rendered' })
    if ($renderRules.Count -eq 0) { return , $expected }

    # vsce needs the icon and license beside the package. Both are the tracked bytes that packaging ships.
    $renderInputs = @{ 'icon.png' = 'extension/icon.png'; 'LICENSE' = 'extension/LICENSE' }
    foreach ($rule in @($renderRules | Where-Object { $_.Origin -eq 'tracked' })) {
        $renderInputs[$rule.Source] = $rule.Source
    }
    foreach ($target in $renderInputs.Keys) {
        $sourcePath = $renderInputs[$target]
        if (-not $SourceBytes.ContainsKey($sourcePath) -or $null -eq $SourceBytes[$sourcePath]) {
            throw "Rendering input '$sourcePath' is absent from the source commit"
        }
        [System.IO.File]::WriteAllBytes((Join-Path $renderDirectory $target), $SourceBytes[$sourcePath])
    }

    $renderedVsix = Join-Path $WorkDirectory 'rendered.vsix'
    Push-Location -LiteralPath $renderDirectory
    try {
        $global:LASTEXITCODE = 0
        $output = & $VsceCommand package --no-dependencies --out $renderedVsix 2>&1
        $exitCode = $LASTEXITCODE
    }
    finally {
        Pop-Location
    }
    if ($exitCode -ne 0) {
        throw "vsce failed to render Markdown with exit code ${exitCode}: $($output -join ' ')"
    }

    $rendered = @(Read-VsixEntries -Path $renderedVsix)
    foreach ($rule in $renderRules) {
        $match = @($rendered | Where-Object { $_.Name -ceq $rule.Path })
        if ($match.Count -ne 1) { throw "vsce did not render '$($rule.Path)'" }
        $expected[$rule.Path] = $match[0].Bytes
    }
    return , $expected
}

#endregion Rendering

function Invoke-VsixSourceCheck {
    <#
    .SYNOPSIS
    Verifies one packaged VSIX against its source commit.
    .PARAMETER VsixPath
    Packaged VSIX to verify.
    .PARAMETER SourceCommit
    Commit that the VSIX was packaged from.
    .PARAMETER RepoRoot
    Repository root at the source commit.
    .PARAMETER ExclusionsPath
    Exclusion list path.
    .PARAMETER VsceCommand
    vsce executable used for rendered rules.
    .OUTPUTS
    [pscustomobject] Result from Test-VsixPackageAgainstSource.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$VsixPath,

        [Parameter(Mandatory = $true)]
        [string]$SourceCommit,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$ExclusionsPath,

        [Parameter(Mandatory = $true)]
        [string]$VsceCommand
    )

    if (-not (Test-Path -LiteralPath $VsixPath -PathType Leaf)) { throw "VSIX not found: $VsixPath" }
    Assert-SourceWorkingTree -RepoRoot $RepoRoot -SourceCommit $SourceCommit

    $rules = @(Read-VsixSourceExclusions -Path $ExclusionsPath)
    $entries = @(Read-VsixEntries -Path $VsixPath)
    $excludedPaths = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($rule in $rules) { [void]$excludedPaths.Add($rule.Path) }

    $needed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($rule in $rules) {
        if ($rule.Rule -eq 'copied' -or ($rule.Rule -eq 'rendered' -and $rule.Origin -eq 'tracked')) {
            [void]$needed.Add($rule.Source)
        }
    }
    if (@($rules | Where-Object { $_.Rule -eq 'rendered' }).Count -gt 0) {
        [void]$needed.Add('extension/icon.png')
        [void]$needed.Add('extension/LICENSE')
    }
    foreach ($entry in $entries) {
        if ($entry.Name.EndsWith('/', [System.StringComparison]::Ordinal) -or $excludedPaths.Contains($entry.Name)) { continue }
        if (-not $entry.Name.StartsWith('extension/', [System.StringComparison]::Ordinal)) { continue }
        if ($null -ne (Get-VsixEntryNameProblem -Name $entry.Name)) { continue }
        [void]$needed.Add($entry.Name.Substring('extension/'.Length))
    }
    $sourceBytes = Read-GitBlobs -RepoRoot $RepoRoot -Commit $SourceCommit -Path ([string[]]@($needed))

    $expectedBytes = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    $workDirectory = Join-Path ([System.IO.Path]::GetTempPath()) "vsix-source-$([guid]::NewGuid().ToString('N'))"
    try {
        if (@($rules | Where-Object { $_.Rule -in @('prepared', 'rendered') }).Count -gt 0) {
            $expectedBytes = Get-VsixExpectedBytes -RepoRoot $RepoRoot -Rules $rules -SourceBytes $sourceBytes `
                -VsceCommand $VsceCommand -WorkDirectory $workDirectory
        }
        return Test-VsixPackageAgainstSource -Entries $entries -Exclusions $rules `
            -SourceBytes $sourceBytes -ExpectedBytes $expectedBytes
    }
    finally {
        Remove-Item -LiteralPath $workDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        if ([string]::IsNullOrEmpty($VsixPath)) { throw 'VsixPath is required' }
        if ($SourceCommit -cnotmatch '^[0-9a-f]{40}$') {
            throw 'SourceCommit must be a full 40-character lowercase commit SHA'
        }
        $result = Invoke-VsixSourceCheck -VsixPath $VsixPath -SourceCommit $SourceCommit -RepoRoot $RepoRoot `
            -ExclusionsPath $ExclusionsPath -VsceCommand $VsceCommand
        if (-not $result.Passed) {
            foreach ($failure in $result.Failures) {
                Write-CIAnnotation -Message $failure -Level Error
            }
            Write-Error -ErrorAction Continue "Test-VsixMatchesSource found $($result.Failures.Count) difference(s) from $SourceCommit"
            exit 1
        }
        Write-Host "VSIX matches ${SourceCommit}: $($result.Compared) payload files byte for byte, $($result.Excluded) checked by rule" -ForegroundColor Green
        exit 0
    }
    catch {
        Write-CIAnnotation -Message $_.Exception.Message -Level Error
        Write-Error -ErrorAction Continue "Test-VsixMatchesSource failed: $($_.Exception.Message)"
        exit 1
    }
}
