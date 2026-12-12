#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# The end-to-end cases package a fixture with the real vsce, which exists after the root npm ci.
$script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$script:VscePath = Join-Path $script:RepositoryRoot 'node_modules/.bin/vsce'
$script:SkipVsceTests = $IsWindows -or -not (Test-Path -LiteralPath $script:VscePath -PathType Leaf)

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    . (Join-Path $script:RepositoryRoot 'scripts/extension/Test-VsixMatchesSource.ps1')

    function ConvertTo-TestBytes {
        <#
        .SYNOPSIS
        Encodes fixture text as UTF-8 bytes.
        .PARAMETER Text
        Fixture text.
        .OUTPUTS
        [byte[]] UTF-8 bytes.
        #>
        [CmdletBinding()]
        [OutputType([byte[]])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowEmptyString()]
            [string]$Text
        )

        return , [System.Text.Encoding]::UTF8.GetBytes($Text)
    }

    function New-TestEntry {
        <#
        .SYNOPSIS
        Creates a packaged file entry.
        .PARAMETER Name
        Archive entry name.
        .PARAMETER Bytes
        Entry bytes.
        .OUTPUTS
        [pscustomobject] Entry with Name and Bytes.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Name,

            [Parameter(Mandatory = $true)]
            [AllowEmptyCollection()]
            [byte[]]$Bytes
        )

        return [pscustomobject]@{ Name = $Name; Bytes = $Bytes }
    }

    function New-TestRule {
        <#
        .SYNOPSIS
        Creates a validated exclusion rule object.
        .PARAMETER Path
        Packaged path.
        .PARAMETER Rule
        Rule name.
        .PARAMETER Origin
        Rendered-rule origin.
        .PARAMETER Source
        Rule source.
        .OUTPUTS
        [pscustomobject] Rule with the fields Read-VsixSourceExclusions produces.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [string]$Rule,

            [Parameter(Mandatory = $false)]
            [string]$Origin = '',

            [Parameter(Mandatory = $false)]
            [string]$Source = ''
        )

        return [pscustomobject]@{ Path = $Path; Rule = $Rule; Origin = $Origin; Source = $Source; Reason = 'fixture' }
    }

    function New-TestByteMap {
        <#
        .SYNOPSIS
        Builds the ordinal byte dictionary that the comparison consumes.
        .PARAMETER Pairs
        Path to bytes pairs.
        .OUTPUTS
        [System.Collections.Generic.Dictionary[string, object]] Path to bytes map.
        #>
        [CmdletBinding()]
        [OutputType([System.Collections.Generic.Dictionary[string, object]])]
        param(
            [Parameter(Mandatory = $true)]
            [System.Collections.IDictionary]$Pairs
        )

        $map = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
        foreach ($key in $Pairs.Keys) { $map[$key] = $Pairs[$key] }
        return , $map
    }

    function New-CompliantPackage {
        <#
        .SYNOPSIS
        Builds an in-memory package in which every file satisfies its rule.
        .DESCRIPTION
        Each test changes one part of this package to produce a single defect.
        .OUTPUTS
        [hashtable] Entries, Exclusions, SourceBytes, and ExpectedBytes.
        #>
        [CmdletBinding()]
        [OutputType([hashtable])]
        param()

        $packageJson = ConvertTo-TestBytes -Text '{"name":"hve-core","version":"1.0.0","publisher":"fixture-publisher","engines":{"vscode":"^1.106.1"}}'
        $manifest = ConvertTo-TestBytes -Text @'
<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id="hve-core" Version="1.0.0" Publisher="fixture-publisher" />
    <Properties>
      <Property Id="Microsoft.VisualStudio.Code.Engine" Value="^1.106.1" />
    </Properties>
    <License>extension/LICENSE.txt</License>
    <Icon>extension/icon.png</Icon>
  </Metadata>
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
    <Asset Type="Microsoft.VisualStudio.Services.Content.Details" Path="extension/readme.md" Addressable="true" />
    <Asset Type="Microsoft.VisualStudio.Services.Content.Changelog" Path="extension/changelog.md" Addressable="true" />
  </Assets>
</PackageManifest>
'@
        $contentTypes = ConvertTo-TestBytes -Text @'
<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json"/><Default Extension=".md" ContentType="text/markdown"/><Default Extension=".png" ContentType="image/png"/><Default Extension=".txt" ContentType="text/plain"/><Default Extension=".vsixmanifest" ContentType="text/xml"/></Types>
'@
        $agent = ConvertTo-TestBytes -Text "alpha agent`n"
        $readme = ConvertTo-TestBytes -Text "# Rendered README`n"
        $changelog = ConvertTo-TestBytes -Text "# Rendered changelog`n"
        $license = ConvertTo-TestBytes -Text "MIT License`n"
        $icon = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

        return @{
            Entries       = @(
                New-TestEntry -Name 'extension/package.json' -Bytes $packageJson
                New-TestEntry -Name 'extension/.github/agents/core/alpha.agent.md' -Bytes $agent
                New-TestEntry -Name 'extension/readme.md' -Bytes $readme
                New-TestEntry -Name 'extension/changelog.md' -Bytes $changelog
                New-TestEntry -Name 'extension/LICENSE.txt' -Bytes $license
                New-TestEntry -Name 'extension/icon.png' -Bytes $icon
                New-TestEntry -Name 'extension.vsixmanifest' -Bytes $manifest
                New-TestEntry -Name '[Content_Types].xml' -Bytes $contentTypes
            )
            Exclusions    = @(
                New-TestRule -Path 'extension/package.json' -Rule 'prepared' -Source 'package.json'
                New-TestRule -Path 'extension/readme.md' -Rule 'rendered' -Origin 'prepared' -Source 'README.md'
                New-TestRule -Path 'extension/changelog.md' -Rule 'rendered' -Origin 'tracked' -Source 'CHANGELOG.md'
                New-TestRule -Path 'extension/LICENSE.txt' -Rule 'copied' -Source 'extension/LICENSE'
                New-TestRule -Path 'extension/icon.png' -Rule 'copied' -Source 'extension/icon.png'
                New-TestRule -Path 'extension.vsixmanifest' -Rule 'manifest'
                New-TestRule -Path '[Content_Types].xml' -Rule 'content-types'
            )
            SourceBytes   = New-TestByteMap -Pairs @{
                '.github/agents/core/alpha.agent.md' = $agent
                'extension/LICENSE'                  = $license
                'extension/icon.png'                 = $icon
            }
            ExpectedBytes = New-TestByteMap -Pairs @{
                'extension/package.json' = $packageJson
                'extension/readme.md'    = $readme
                'extension/changelog.md' = $changelog
            }
        }
    }

    function Invoke-PackageComparison {
        <#
        .SYNOPSIS
        Runs the pure comparison over a fixture package.
        .PARAMETER Package
        Package fixture from New-CompliantPackage.
        .OUTPUTS
        [pscustomobject] Comparison result.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Package
        )

        return Test-VsixPackageAgainstSource -Entries $Package.Entries -Exclusions $Package.Exclusions `
            -SourceBytes $Package.SourceBytes -ExpectedBytes $Package.ExpectedBytes
    }

    function Set-TestEntryBytes {
        <#
        .SYNOPSIS
        Replaces one entry's bytes in a fixture package.
        .PARAMETER Package
        Package fixture to modify.
        .PARAMETER Name
        Entry name.
        .PARAMETER Text
        Replacement text.
        .OUTPUTS
        [void]
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Package,

            [Parameter(Mandatory = $true)]
            [string]$Name,

            [Parameter(Mandatory = $true)]
            [AllowEmptyString()]
            [string]$Text
        )

        $Package.Entries = @($Package.Entries | ForEach-Object {
                if ($_.Name -ceq $Name) { New-TestEntry -Name $Name -Bytes (ConvertTo-TestBytes -Text $Text) } else { $_ }
            })
    }

    function Get-TestGitRepository {
        <#
        .SYNOPSIS
        Creates a committed git repository with CRLF and binary content.
        .PARAMETER Path
        Repository directory.
        .OUTPUTS
        [pscustomobject] Repository path and commit SHA.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path
        )

        New-Item -ItemType Directory -Path $Path -Force | Out-Null
        git -C $Path init --quiet --initial-branch=main | Out-Null
        git -C $Path config core.autocrlf false
        New-Item -ItemType Directory -Path (Join-Path $Path 'nested') -Force | Out-Null
        [System.IO.File]::WriteAllBytes((Join-Path $Path 'crlf.txt'), [byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A))
        [System.IO.File]::WriteAllBytes((Join-Path $Path 'binary.bin'), [byte[]](0..255))
        [System.IO.File]::WriteAllBytes((Join-Path $Path 'nested/leaf.md'), (ConvertTo-TestBytes -Text "leaf`n"))
        git -C $Path add --all
        git -C $Path -c core.autocrlf=false -c commit.gpgsign=false -c user.name=fixture -c user.email=fixture@example.invalid commit --quiet -m source
        return [pscustomobject]@{ Path = $Path; Commit = (git -C $Path rev-parse HEAD).Trim() }
    }

    function Write-TestVsix {
        <#
        .SYNOPSIS
        Writes a VSIX archive holding exactly the given entries.
        .PARAMETER Path
        Destination archive.
        .PARAMETER Entries
        Entries with Name and Bytes.
        .OUTPUTS
        [void]
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [AllowEmptyCollection()]
            [object[]]$Entries
        )

        if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force }
        $archive = [System.IO.Compression.ZipFile]::Open($Path, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($entry in $Entries) {
                $zipEntry = $archive.CreateEntry($entry.Name)
                $stream = $zipEntry.Open()
                try {
                    $stream.Write($entry.Bytes, 0, $entry.Bytes.Length)
                }
                finally {
                    $stream.Dispose()
                }
            }
        }
        finally {
            $archive.Dispose()
        }
    }
}

Describe 'Source comparison of packaged files' -Tag 'Unit' {
    It 'Accepts a package in which every file satisfies its rule' {
        $result = Invoke-PackageComparison -Package (New-CompliantPackage)

        $result.Passed | Should -BeTrue
        $result.Failures | Should -HaveCount 0
        $result.Compared | Should -Be 1
        $result.Excluded | Should -Be 7
    }

    It 'Fails a payload file whose bytes differ from the source commit' {
        $package = New-CompliantPackage
        $package.Entries = @($package.Entries | ForEach-Object {
                if ($_.Name -ceq 'extension/.github/agents/core/alpha.agent.md') {
                    New-TestEntry -Name $_.Name -Bytes (ConvertTo-TestBytes -Text "alpha agent tampered`n")
                }
                else { $_ }
            })

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/.github/agents/core/alpha.agent.md' differs from '.github/agents/core/alpha.agent.md' in the source commit")
    }

    It 'Fails a payload file that the source commit does not contain' {
        $package = New-CompliantPackage
        $package.Entries += New-TestEntry -Name 'extension/.github/agents/core/extra.agent.md' -Bytes (ConvertTo-TestBytes -Text "extra`n")

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/.github/agents/core/extra.agent.md' has no file at '.github/agents/core/extra.agent.md' in the source commit")
    }

    It 'Fails an unlisted root-level file' {
        $package = New-CompliantPackage
        $package.Entries += New-TestEntry -Name 'payload.js' -Bytes (ConvertTo-TestBytes -Text "module.exports = 1`n")

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Contain "Unlisted root-level file 'payload.js' is not in the exclusion list"
    }

    It 'Fails a listed file that the VSIX omits' {
        $package = New-CompliantPackage
        $package.Entries = @($package.Entries | Where-Object { $_.Name -cne 'extension/icon.png' })

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Contain "Listed file 'extension/icon.png' is missing from the VSIX"
    }

    It 'Fails an archive entry whose name escapes the payload' {
        $package = New-CompliantPackage
        $package.Entries += New-TestEntry -Name 'extension/../escape.js' -Bytes (ConvertTo-TestBytes -Text "x`n")

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -HaveCount 1
        $result.Failures[0] | Should -Match "^Unsafe entry name 'extension/../escape.js': the name has an empty or relative segment$"
    }

    It 'Fails a duplicate entry name regardless of letter case' {
        $package = New-CompliantPackage
        $package.Entries += New-TestEntry -Name 'extension/READ' -Bytes (ConvertTo-TestBytes -Text "a`n")
        $package.Entries += New-TestEntry -Name 'extension/read' -Bytes (ConvertTo-TestBytes -Text "a`n")

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Contain "Duplicate entry name 'extension/read'"
    }

    It 'Rejects a backslash-separated entry name without comparing it' {
        $problem = Get-VsixEntryNameProblem -Name 'extension\payload.js'
        $problem | Should -BeExactly 'the name is absolute or uses a platform separator'
    }

    It 'Compares payload names case-sensitively against the source commit' {
        $package = New-CompliantPackage
        $package.Entries = @($package.Entries | Where-Object { $_.Name -cne 'extension/.github/agents/core/alpha.agent.md' })
        $package.Entries += New-TestEntry -Name 'extension/.GITHUB/agents/core/alpha.agent.md' -Bytes (ConvertTo-TestBytes -Text "alpha agent`n")

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/.GITHUB/agents/core/alpha.agent.md' has no file at '.GITHUB/agents/core/alpha.agent.md' in the source commit")
    }
}

Describe 'Rule-checked files' -Tag 'Unit' {
    It 'Fails a prepared file that differs from regeneration' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name 'extension/package.json' -Text '{"name":"tampered"}'

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Contain "'extension/package.json' differs from its prepared source 'package.json'"
    }

    It 'Fails a rendered README that differs from the vsce rendering' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name 'extension/readme.md' -Text "# Rendered README`nTampered`n"

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/readme.md' differs from its rendered source 'README.md'")
    }

    It 'Fails a rendered file that no vsce output produced' {
        $package = New-CompliantPackage
        $package.ExpectedBytes.Remove('extension/changelog.md')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("No expected bytes were produced for 'extension/changelog.md'")
    }

    It 'Fails a copied license that differs from the tracked extension-root license' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name 'extension/LICENSE.txt' -Text "Other license`n"

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/LICENSE.txt' differs from source 'extension/LICENSE'")
    }

    It 'Fails a copied file whose tracked source is absent' {
        $package = New-CompliantPackage
        $package.SourceBytes.Remove('extension/LICENSE')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("Source 'extension/LICENSE' for 'extension/LICENSE.txt' is absent from the source commit")
    }
}

Describe 'Container manifest and content types' -Tag 'Unit' {
    It 'Fails a manifest whose identity version differs from package.json' {
        $package = New-CompliantPackage
        $manifest = [System.Text.Encoding]::UTF8.GetString(($package.Entries | Where-Object Name -ceq 'extension.vsixmanifest').Bytes)
        Set-TestEntryBytes -Package $package -Name 'extension.vsixmanifest' -Text ($manifest -replace 'Version="1.0.0"', 'Version="9.9.9"')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("extension.vsixmanifest Identity Version '9.9.9' does not match package.json '1.0.0'")
    }

    It 'Fails a manifest whose engine differs from engines.vscode' {
        $package = New-CompliantPackage
        $manifest = [System.Text.Encoding]::UTF8.GetString(($package.Entries | Where-Object Name -ceq 'extension.vsixmanifest').Bytes)
        Set-TestEntryBytes -Package $package -Name 'extension.vsixmanifest' -Text ($manifest -replace 'Value="\^1.106.1"', 'Value="^1.0.0"')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("extension.vsixmanifest engine does not match package.json engines.vscode '^1.106.1'")
    }

    It 'Fails a manifest that references a file the package does not contain' {
        $package = New-CompliantPackage
        $manifest = [System.Text.Encoding]::UTF8.GetString(($package.Entries | Where-Object Name -ceq 'extension.vsixmanifest').Bytes)
        Set-TestEntryBytes -Package $package -Name 'extension.vsixmanifest' -Text ($manifest -replace 'extension/changelog.md', 'extension/other.md')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("extension.vsixmanifest references 'extension/other.md', which is not packaged")
    }

    It 'Fails a manifest that is not well-formed XML' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name 'extension.vsixmanifest' -Text '<PackageManifest><Metadata>'

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures[0] | Should -Match '^extension\.vsixmanifest is not well-formed XML: '
    }

    It 'Rejects a manifest that declares a DTD' {
        $package = New-CompliantPackage
        $dtd = @'
<?xml version="1.0"?>
<!DOCTYPE PackageManifest [<!ENTITY expansion "value">]>
<PackageManifest><Metadata><Identity Id="&expansion;" /></Metadata></PackageManifest>
'@
        Set-TestEntryBytes -Package $package -Name 'extension.vsixmanifest' -Text $dtd

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures[0] | Should -Match '^extension\.vsixmanifest is not well-formed XML: '
    }

    It 'Fails content types that omit a packaged extension' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name '[Content_Types].xml' -Text '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json"/><Default Extension=".md" ContentType="text/markdown"/><Default Extension=".txt" ContentType="text/plain"/><Default Extension=".vsixmanifest" ContentType="text/xml"/></Types>'

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("[Content_Types].xml has no Default for packaged extension '.png'")
    }

    It 'Fails content types that declare an extension no packaged file uses' {
        $package = New-CompliantPackage
        Set-TestEntryBytes -Package $package -Name '[Content_Types].xml' -Text '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json"/><Default Extension=".md" ContentType="text/markdown"/><Default Extension=".png" ContentType="image/png"/><Default Extension=".txt" ContentType="text/plain"/><Default Extension=".vsixmanifest" ContentType="text/xml"/><Default Extension=".exe" ContentType="application/octet-stream"/></Types>'

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("[Content_Types].xml declares Default '.exe', which no packaged file uses")
    }

    It 'Fails content types that declare an override' {
        $package = New-CompliantPackage
        $contentTypes = [System.Text.Encoding]::UTF8.GetString(($package.Entries | Where-Object Name -ceq '[Content_Types].xml').Bytes)
        Set-TestEntryBytes -Package $package -Name '[Content_Types].xml' -Text ($contentTypes -replace '</Types>', '<Override PartName="/extension/package.json" ContentType="text/plain"/></Types>')

        $result = Invoke-PackageComparison -Package $package

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @('[Content_Types].xml declares Override entries, which packaging does not produce')
    }

    It 'Treats dotfiles as having no extension, as vsce does' -ForEach @(
        @{ Name = 'extension/.github/skills/x/.npmrc'; Expected = '' }
        @{ Name = 'extension/readme.md'; Expected = '.md' }
        @{ Name = 'extension/archive.tar.gz'; Expected = '.gz' }
        @{ Name = 'extension/LICENSE'; Expected = '' }
    ) {
        Get-VsixFileExtension -Name $Name | Should -BeExactly $Expected
    }
}

Describe 'Exclusion list validation' -Tag 'Unit' {
    BeforeAll {
        $script:ExclusionDirectory = Join-Path $TestDrive 'exclusions'
        New-Item -ItemType Directory -Path $script:ExclusionDirectory -Force | Out-Null

        function Write-ExclusionFile {
            <#
            .SYNOPSIS
            Writes an exclusion list for one validation case.
            .PARAMETER Name
            File name within the fixture directory.
            .PARAMETER Files
            Exclusion entries.
            .OUTPUTS
            [string] Written path.
            #>
            [CmdletBinding()]
            [OutputType([string])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$Name,

                [Parameter(Mandatory = $true)]
                [AllowEmptyCollection()]
                [object[]]$Files
            )

            $path = Join-Path $script:ExclusionDirectory $Name
            $document = [ordered]@{ schemaVersion = 1; files = $Files }
            [System.IO.File]::WriteAllText($path, ($document | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))
            return $path
        }
    }

    It 'Reads the committed exclusion list with one named rule per packaged file' {
        $rules = @(Read-VsixSourceExclusions -Path (Join-Path $script:RepositoryRoot 'scripts/extension/vsix-source-exclusions.json'))

        @($rules.Path) | Should -Be @(
            'extension/package.json'
            'extension/readme.md'
            'extension/changelog.md'
            'extension/LICENSE.txt'
            'extension/icon.png'
            'extension.vsixmanifest'
            '[Content_Types].xml'
        )
        @($rules | Where-Object { [string]::IsNullOrWhiteSpace($_.Reason) }) | Should -HaveCount 0
    }

    It 'Rejects an unknown rule' {
        $path = Write-ExclusionFile -Name 'unknown-rule.json' -Files @(@{ path = 'extension/x.md'; rule = 'skip'; reason = 'r' })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension/x.md' has unknown rule 'skip'"
    }

    It 'Rejects a copied rule without a repository source' {
        $path = Write-ExclusionFile -Name 'copied-no-source.json' -Files @(@{ path = 'extension/LICENSE.txt'; rule = 'copied'; reason = 'r' })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension/LICENSE.txt' has an invalid path, origin, or source for rule 'copied'"
    }

    It 'Rejects a copied rule whose source escapes the repository' {
        $path = Write-ExclusionFile -Name 'copied-escape.json' -Files @(@{ path = 'extension/LICENSE.txt'; rule = 'copied'; source = '../LICENSE'; reason = 'r' })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension/LICENSE.txt' has an invalid path, origin, or source for rule 'copied'"
    }

    It 'Rejects a rendered rule whose origin and source disagree' {
        $path = Write-ExclusionFile -Name 'rendered-mismatch.json' -Files @(@{
                path = 'extension/readme.md'; rule = 'rendered'; origin = 'tracked'; source = 'CHANGELOG.md'; reason = 'r'
            })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension/readme.md' has an invalid path, origin, or source for rule 'rendered'"
    }

    It 'Rejects a manifest rule that names a payload path' {
        $path = Write-ExclusionFile -Name 'manifest-path.json' -Files @(@{ path = 'extension/extension.vsixmanifest'; rule = 'manifest'; reason = 'r' })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension/extension.vsixmanifest' has an invalid path, origin, or source for rule 'manifest'"
    }

    It 'Rejects an exclusion without a reason' {
        $path = Write-ExclusionFile -Name 'no-reason.json' -Files @(@{ path = 'extension.vsixmanifest'; rule = 'manifest' })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension.vsixmanifest' needs a reason"
    }

    It 'Rejects an exclusion with an unknown field' {
        $path = Write-ExclusionFile -Name 'unknown-field.json' -Files @(@{ path = 'extension.vsixmanifest'; rule = 'manifest'; reason = 'r'; skip = $true })
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension.vsixmanifest' has unknown field 'skip'"
    }

    It 'Rejects a path listed twice' {
        $path = Write-ExclusionFile -Name 'duplicate.json' -Files @(
            @{ path = 'extension.vsixmanifest'; rule = 'manifest'; reason = 'r' }
            @{ path = 'extension.vsixmanifest'; rule = 'manifest'; reason = 'r' }
        )
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion 'extension.vsixmanifest' is listed more than once"
    }

    It 'Rejects an exclusion list with no files' {
        $path = Write-ExclusionFile -Name 'empty.json' -Files @()
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Exclusion list has no files: $path"
    }

    It 'Rejects an unsupported schema version' {
        $path = Join-Path $script:ExclusionDirectory 'schema.json'
        [System.IO.File]::WriteAllText($path, '{"schemaVersion":2,"files":[]}', [System.Text.UTF8Encoding]::new($false))
        { Read-VsixSourceExclusions -Path $path } | Should -Throw "Unsupported exclusion list schema version in $path"
    }
}

Describe 'Committed source reads' -Tag 'Unit' {
    BeforeAll {
        $script:SourceRepository = Get-TestGitRepository -Path (Join-Path $TestDrive 'source')
    }

    It 'Returns committed bytes exactly, including CRLF and binary content' {
        $blobs = Read-GitBlobs -RepoRoot $script:SourceRepository.Path -Commit $script:SourceRepository.Commit -Path @('crlf.txt', 'binary.bin')

        Test-ByteSequenceEqual -Left $blobs['crlf.txt'] -Right ([byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A)) | Should -BeTrue
        Test-ByteSequenceEqual -Left $blobs['binary.bin'] -Right ([byte[]](0..255)) | Should -BeTrue
    }

    It 'Maps a path absent from the commit to null' {
        $blobs = Read-GitBlobs -RepoRoot $script:SourceRepository.Path -Commit $script:SourceRepository.Commit -Path @('missing.txt')

        $blobs.ContainsKey('missing.txt') | Should -BeTrue
        $blobs['missing.txt'] | Should -BeNullOrEmpty
    }

    It 'Maps a directory path to null because only blobs are compared' {
        $blobs = Read-GitBlobs -RepoRoot $script:SourceRepository.Path -Commit $script:SourceRepository.Commit -Path @('nested')

        $blobs['nested'] | Should -BeNullOrEmpty
    }

    It 'Reads nested files and returns an empty map for no paths' {
        $blobs = Read-GitBlobs -RepoRoot $script:SourceRepository.Path -Commit $script:SourceRepository.Commit -Path @('nested/leaf.md')

        [System.Text.Encoding]::UTF8.GetString($blobs['nested/leaf.md']) | Should -BeExactly "leaf`n"
        (Read-GitBlobs -RepoRoot $script:SourceRepository.Path -Commit $script:SourceRepository.Commit -Path @()).Count | Should -Be 0
    }
}

Describe 'Source working-tree precondition' -Tag 'Unit' {
    BeforeEach {
        $script:PreconditionRepository = Get-TestGitRepository -Path (Join-Path $TestDrive "precondition-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Accepts a clean working tree at the source commit' {
        { Assert-SourceWorkingTree -RepoRoot $script:PreconditionRepository.Path -SourceCommit $script:PreconditionRepository.Commit } |
            Should -Not -Throw
    }

    It 'Accepts untracked generated files beside the source commit' {
        Set-Content -LiteralPath (Join-Path $script:PreconditionRepository.Path 'generated.json') -Value '{}' -Encoding utf8NoBOM

        { Assert-SourceWorkingTree -RepoRoot $script:PreconditionRepository.Path -SourceCommit $script:PreconditionRepository.Commit } |
            Should -Not -Throw
    }

    It 'Rejects a working tree whose HEAD is not the source commit' {
        $other = '0123456789abcdef0123456789abcdef01234567'

        { Assert-SourceWorkingTree -RepoRoot $script:PreconditionRepository.Path -SourceCommit $other } |
            Should -Throw "Working tree HEAD $($script:PreconditionRepository.Commit) is not the source commit $other"
    }

    It 'Rejects a tracked file that differs from the source commit' {
        Add-Content -LiteralPath (Join-Path $script:PreconditionRepository.Path 'nested/leaf.md') -Value 'edited'

        { Assert-SourceWorkingTree -RepoRoot $script:PreconditionRepository.Path -SourceCommit $script:PreconditionRepository.Commit } |
            Should -Throw 'Tracked files differ from the source commit: M nested/leaf.md'
    }
}

Describe 'Packaged source verification' -Tag 'Integration' -Skip:$script:SkipVsceTests {
    BeforeAll {
        $script:FixtureRoot = Join-Path $TestDrive 'packaging-source'
        $script:VscePath = Join-Path $script:RepositoryRoot 'node_modules/.bin/vsce'
        New-Item -ItemType Directory -Path $script:FixtureRoot -Force | Out-Null
        $script:FixtureRoot = (Resolve-Path -LiteralPath $script:FixtureRoot).Path

        $vsceVersion = [string]((Get-Content -LiteralPath (Join-Path $script:RepositoryRoot 'package.json') -Raw |
                    ConvertFrom-Json).devDependencies.'@vscode/vsce')
        $files = [ordered]@{
            'package.json'                                        = (ConvertTo-Json -InputObject ([ordered]@{
                        name = 'fixture-root'; private = $true; devDependencies = [ordered]@{ '@vscode/vsce' = $vsceVersion }
                    }) -Depth 4) + "`n"
            'plugin.json'                                         = '{"name":"hve-fixture","description":"Fixture description","agents":[".github/agents/core/alpha.agent.md"]}' + "`n"
            '.github/agents/core/alpha.agent.md'                  = "---`nname: alpha`ndescription: Alpha fixture agent`n---`n`nAlpha body.`n"
            'docs/plugins/hve-core.md'                            = "---`ntitle: Fixture`ndescription: Fixture document`n---`n`nSee the [guide](docs/guide.md) and issue #12.`n`n## Included Artifacts`n"
            'docs/guide.md'                                       = "# Guide`n`nFixture guide.`n"
            'docs/templates/example.md'                           = "# Example template`n"
            'CHANGELOG.md'                                        = "# Changelog`n`n## 1.0.0`n`n- Fixed the sample issue #12.`n"
            'extension/templates/README.template.md'              = "# {{DISPLAY_NAME}}`n`n> {{DESCRIPTION}}`n`n{{BODY}}`n`n## Included Artifacts`n`n{{ARTIFACTS}}`n"
            'extension/templates/package.template.json'           = (ConvertTo-Json -InputObject ([ordered]@{
                        name        = 'hve-core'
                        displayName = 'Fixture Core'
                        version     = '1.0.0'
                        description = 'Template description'
                        publisher   = 'fixture-publisher'
                        repository  = [ordered]@{ type = 'git'; url = 'https://github.com/example/fixture.git' }
                        engines     = [ordered]@{ vscode = '^1.106.1' }
                        icon        = 'icon.png'
                        categories  = @('Chat')
                        contributes = [ordered]@{}
                    }) -Depth 6) + "`n"
        }
        foreach ($relative in $files.Keys) {
            $destination = Join-Path $script:FixtureRoot $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            [System.IO.File]::WriteAllText($destination, $files[$relative], [System.Text.UTF8Encoding]::new($false))
        }

        $copies = @{
            'extension/.vscodeignore'                       = 'extension/.vscodeignore'
            'extension/LICENSE'                             = 'extension/LICENSE'
            'extension/icon.png'                            = 'extension/icon.png'
            'scripts/lib/Modules/CIHelpers.psm1'            = 'scripts/lib/Modules/CIHelpers.psm1'
            'scripts/lib/Modules/ArtifactHelpers.psm1'      = 'scripts/lib/Modules/ArtifactHelpers.psm1'
            'scripts/extension/Prepare-Extension.ps1'       = 'scripts/extension/Prepare-Extension.ps1'
            'scripts/extension/Package-Extension.ps1'       = 'scripts/extension/Package-Extension.ps1'
            'scripts/extension/Test-VsixMatchesSource.ps1'  = 'scripts/extension/Test-VsixMatchesSource.ps1'
            'scripts/extension/vsix-source-exclusions.json' = 'scripts/extension/vsix-source-exclusions.json'
        }
        foreach ($relative in $copies.Keys) {
            $destination = Join-Path $script:FixtureRoot $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot $copies[$relative]) -Destination $destination -Force
        }

        git -C $script:FixtureRoot init --quiet --initial-branch=main | Out-Null
        git -C $script:FixtureRoot config core.autocrlf false
        git -C $script:FixtureRoot add --all
        git -C $script:FixtureRoot -c core.autocrlf=false -c commit.gpgsign=false -c user.name=fixture -c user.email=fixture@example.invalid commit --quiet -m source
        $script:SourceCommit = (git -C $script:FixtureRoot rev-parse HEAD).Trim()

        $currentPwsh = (Get-Process -Id $PID).Path
        $pathBefore = $env:PATH
        $env:PATH = (Split-Path -Parent $script:VscePath) + [System.IO.Path]::PathSeparator + $env:PATH
        try {
            & $currentPwsh -NoProfile -File (Join-Path $script:FixtureRoot 'scripts/extension/Prepare-Extension.ps1') | Out-Null
            & $currentPwsh -NoProfile -File (Join-Path $script:FixtureRoot 'scripts/extension/Package-Extension.ps1') `
                -Version '1.0.0' -ChangelogPath (Join-Path $script:FixtureRoot 'CHANGELOG.md') | Out-Null
            $script:PackageExitCode = $LASTEXITCODE
        }
        finally {
            $env:PATH = $pathBefore
        }
        $script:VsixPath = Join-Path $script:FixtureRoot 'extension/hve-core-1.0.0.vsix'
        $script:FixtureExclusions = Join-Path $script:FixtureRoot 'scripts/extension/vsix-source-exclusions.json'
    }

    It 'Packages the fixture with the pinned vsce' {
        $script:PackageExitCode | Should -Be 0
        Test-Path -LiteralPath $script:VsixPath -PathType Leaf | Should -BeTrue
    }

    It 'Accepts the packaged VSIX, including vsce link rewriting in the README and changelog' {
        $result = Invoke-VsixSourceCheck -VsixPath $script:VsixPath -SourceCommit $script:SourceCommit `
            -RepoRoot $script:FixtureRoot -ExclusionsPath $script:FixtureExclusions -VsceCommand $script:VscePath

        $result.Failures | Should -BeNullOrEmpty
        $result.Passed | Should -BeTrue
        $result.Compared | Should -Be 3
        $result.Excluded | Should -Be 7

        $readme = [System.Text.Encoding]::UTF8.GetString(((Read-VsixEntries -Path $script:VsixPath) |
                Where-Object { $_.Name -ceq 'extension/readme.md' }).Bytes)
        $readme | Should -Match 'https://github\.com/example/fixture/blob/HEAD/docs/guide\.md'
    }

    It 'Rejects a VSIX whose staged agent was altered after packaging' {
        $tampered = Join-Path $script:FixtureRoot 'tampered-agent.vsix'
        $entries = @(Read-VsixEntries -Path $script:VsixPath) | ForEach-Object {
            if ($_.Name -ceq 'extension/.github/agents/core/alpha.agent.md') {
                [pscustomobject]@{ Name = $_.Name; Bytes = (ConvertTo-TestBytes -Text "tampered agent`n") }
            }
            else { $_ }
        }
        Write-TestVsix -Path $tampered -Entries $entries

        $result = Invoke-VsixSourceCheck -VsixPath $tampered -SourceCommit $script:SourceCommit `
            -RepoRoot $script:FixtureRoot -ExclusionsPath $script:FixtureExclusions -VsceCommand $script:VscePath

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/.github/agents/core/alpha.agent.md' differs from '.github/agents/core/alpha.agent.md' in the source commit")
    }

    It 'Rejects a VSIX with an unlisted extra payload file' {
        $extra = Join-Path $script:FixtureRoot 'extra-payload.vsix'
        $entries = @(Read-VsixEntries -Path $script:VsixPath)
        $entries += [pscustomobject]@{ Name = 'extension/.github/agents/core/extra.agent.md'; Bytes = (ConvertTo-TestBytes -Text "extra`n") }
        Write-TestVsix -Path $extra -Entries $entries

        $result = Invoke-VsixSourceCheck -VsixPath $extra -SourceCommit $script:SourceCommit `
            -RepoRoot $script:FixtureRoot -ExclusionsPath $script:FixtureExclusions -VsceCommand $script:VscePath

        $result.Passed | Should -BeFalse
        $result.Failures | Should -Be @("'extension/.github/agents/core/extra.agent.md' has no file at '.github/agents/core/extra.agent.md' in the source commit")
    }
}

AfterAll {
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
}
