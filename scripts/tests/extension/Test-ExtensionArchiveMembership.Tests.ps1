#Requires -Version 7.4
#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:ArchiveScriptPath = (Resolve-Path (
            Join-Path $PSScriptRoot '../../extension/Test-ExtensionArchiveMembership.ps1'
        )).Path
    $script:PrepareScriptPath = (Resolve-Path (
            Join-Path $PSScriptRoot '../../extension/Prepare-Extension.ps1'
        )).Path
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    . $script:ArchiveScriptPath -VsixPath 'unused.vsix' -RepoRoot $script:RepositoryRoot
    . $script:PrepareScriptPath

    function script:Set-ArchiveFixtureFile {
        <#
        .SYNOPSIS
        Writes an exact fixture file.
        .DESCRIPTION
        Creates the parent directory and writes UTF-8 content without a BOM.
        .PARAMETER Path
        Destination path.
        .PARAMETER Value
        Exact string value.
        .OUTPUTS
        [void]
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [AllowEmptyString()]
            [string]$Value
        )

        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        Set-Content -LiteralPath $Path -Value $Value -Encoding utf8NoBOM -NoNewline
    }

    function script:Set-ArchiveFixtureIndex {
        <#
        .SYNOPSIS
        Updates the fixture git index.
        .DESCRIPTION
        Stages all fixture repository changes for tracked membership tests.
        .PARAMETER RepoRoot
        Fixture repository root.
        .OUTPUTS
        [void]
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot
        )

        git -C $RepoRoot add --all --force | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "git add failed in $RepoRoot"
        }
    }

    function script:New-ArchiveFixtureRepository {
        <#
        .SYNOPSIS
        Creates a tracked focused-plugin fixture repository.
        .DESCRIPTION
        Builds a minimal catalog, one core plugin, one opt-in plugin, support files,
        extension metadata, and root manifest parity.
        .PARAMETER Path
        Fixture repository path.
        .OUTPUTS
        [hashtable] Fixture paths and component paths.
        #>
        [CmdletBinding()]
        [OutputType([hashtable])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path
        )

        $repoRoot = (New-Item -Path $Path -ItemType Directory -Force).FullName
        $agent = '.github/plugins/base/agents/core/subagents/fixture.agent.md'
        $prompt = '.github/plugins/base/prompts/core/build.prompt.md'
        $instruction = '.github/plugins/base/instructions/core/style.instructions.md'
        $skill = '.github/plugins/base/skills/core/toolkit'

        $catalog = [ordered]@{
            name = 'fixture-catalog'
            metadata = [ordered]@{ version = '1.2.3' }
            plugins = @(
                [ordered]@{ name = 'hve-core'; source = '.' }
                [ordered]@{ name = 'hve-base'; source = './.github/plugins/base' }
                [ordered]@{
                    name = 'hve-experimentation'
                    source = './.github/plugins/experimentation'
                    keywords = @('experimental', 'opt-in')
                }
            )
        }
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot '.github/plugin/marketplace.json') `
            -Value (($catalog | ConvertTo-Json -Depth 8) + "`n")
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot '.github/plugins/base/plugin.json') `
            -Value "{`n  `"name`": `"hve-base`"`n}`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot '.github/plugins/experimentation/plugin.json') `
            -Value "{`n  `"name`": `"hve-experimentation`"`n}`n"

        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot $agent) -Value @'
---
name: Fixture
description: Fixture subagent
user-invocable: false
skills:
  - toolkit
---

Fixture agent.
'@
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot $prompt) -Value @'
---
description: Fixture prompt
---

Fixture prompt.
'@
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot $instruction) -Value @'
---
description: Fixture instruction
---

Fixture instruction.
'@
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot "$skill/SKILL.md") -Value @'
---
name: toolkit
description: Fixture skill
license: MIT
---

Fixture skill.
'@
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot "$skill/scripts/run.ps1") `
            -Value "Write-Output 'fixture'`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot "$skill/tests/hidden.ps1") `
            -Value "Write-Output 'excluded'`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'docs/templates/example.md') `
            -Value "# Fixture template`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'scripts/lib/Modules/CIHelpers.psm1') `
            -Value "function Get-Fixture {}`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'extension/LICENSE') `
            -Value "Fixture license bytes`n"
        [System.IO.File]::WriteAllBytes(
            (Join-Path $repoRoot 'extension/icon.png'),
            [byte[]]@(137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3, 4)
        )

        $manifest = [ordered]@{
            name = 'hve-core'
            version = '1.2.3'
            agents = @($agent)
            commands = @($prompt)
            rules = @($instruction)
            skills = @($skill)
        }
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'plugin.json') `
            -Value (($manifest | ConvertTo-Json -Depth 8) + "`n")

        git -C $repoRoot init --quiet --initial-branch=main | Out-Null
        Set-ArchiveFixtureIndex -RepoRoot $repoRoot
        return @{
            RepoRoot = $repoRoot
            Agent = $agent
            Prompt = $prompt
            Instruction = $instruction
            Skill = $skill
            CatalogPath = Join-Path $repoRoot '.github/plugin/marketplace.json'
            ManifestPath = Join-Path $repoRoot 'plugin.json'
        }
    }

    function script:Add-ArchiveZipEntry {
        <#
        .SYNOPSIS
        Adds bytes to a ZIP archive.
        .DESCRIPTION
        Creates the requested entry and writes all supplied bytes.
        .PARAMETER Archive
        Open writable ZIP archive.
        .PARAMETER FullName
        ZIP entry full name.
        .PARAMETER Bytes
        Entry bytes.
        .OUTPUTS
        [void]
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [System.IO.Compression.ZipArchive]$Archive,

            [Parameter(Mandatory = $true)]
            [string]$FullName,

            [Parameter(Mandatory = $true)]
            [AllowEmptyCollection()]
            [byte[]]$Bytes
        )

        $entry = $Archive.CreateEntry($FullName)
        $stream = $entry.Open()
        try {
            $stream.Write($Bytes, 0, $Bytes.Length)
        }
        finally {
            $stream.Dispose()
        }
    }

    function script:New-ArchiveFixtureVsix {
        <#
        .SYNOPSIS
        Creates a real fixture VSIX ZIP archive.
        .DESCRIPTION
        Builds expected metadata and payload entries and applies requested mutations.
        .PARAMETER Fixture
        Archive repository fixture.
        .PARAMETER Path
        Output VSIX path.
        .PARAMETER Version
        VSIX package version.
        .PARAMETER PreRelease
        Adds pre-release channel metadata.
        .PARAMETER IncludeChangelog
        Adds a changelog metadata entry.
        .PARAMETER UseVsceMetadataNames
        Uses canonical vsce metadata names.
        .PARAMETER UseTrackedExtensionMetadata
        Copies extension/package.json and extension/README.md bytes from the fixture repository.
        .PARAMETER ExtensionDirectory
        Extension metadata directory. Defaults to the fixture repository extension directory.
        .PARAMETER OmitEntries
        Full entry names to omit.
        .PARAMETER ExtraEntries
        Map of full entry names to extra string content.
        .PARAMETER EntryOverrides
        Map of full entry names to replacement string content.
        .PARAMETER Description
        Archived package description.
        .PARAMETER ManifestDescription
        Archived VSIX manifest description.
        .PARAMETER ReadmeContent
        Archived README content.
        .OUTPUTS
        [string] VSIX path.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Fixture,

            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $false)]
            [string]$Version = '1.2.3',

            [Parameter(Mandatory = $false)]
            [switch]$PreRelease,

            [Parameter(Mandatory = $false)]
            [switch]$IncludeChangelog,

            [Parameter(Mandatory = $false)]
            [switch]$UseVsceMetadataNames,

            [Parameter(Mandatory = $false)]
            [switch]$UseTrackedExtensionMetadata,

            [Parameter(Mandatory = $false)]
            [string]$ExtensionDirectory = '',

            [Parameter(Mandatory = $false)]
            [AllowEmptyCollection()]
            [string[]]$OmitEntries = @(),

            [Parameter(Mandatory = $false)]
            [hashtable]$ExtraEntries = @{},

            [Parameter(Mandatory = $false)]
            [hashtable]$EntryOverrides = @{},

            [Parameter(Mandatory = $false)]
            [string]$Description = 'HVE Core skills, non-user-invocable subagents, prompts, and instructions for GitHub Copilot in VS Code.',

            [Parameter(Mandatory = $false)]
            [string]$ManifestDescription = '',

            [Parameter(Mandatory = $false)]
            [string]$ReadmeContent = "# Fixture Core`n`nSafe fixture README.`n"
        )

        $expected = Get-ExpectedExtensionMembership -RepoRoot $Fixture.RepoRoot
        $resolvedExtensionDirectory = if ($ExtensionDirectory) {
            $ExtensionDirectory
        }
        else {
            Join-Path $Fixture.RepoRoot 'extension'
        }
        if ($UseTrackedExtensionMetadata) {
            $trackedPackagePath = Join-Path $resolvedExtensionDirectory 'package.json'
            $trackedPackage = Get-Content -LiteralPath $trackedPackagePath -Raw -Encoding utf8 |
                ConvertFrom-Json -AsHashtable -NoEnumerate
            if (-not $PSBoundParameters.ContainsKey('Version')) {
                $Version = [string]$trackedPackage['version']
            }
            $packageEntry = [System.IO.File]::ReadAllBytes($trackedPackagePath)
            $readmeEntry = [System.IO.File]::ReadAllBytes(
                (Join-Path $resolvedExtensionDirectory 'README.md')
            )
            $resolvedManifestDescription = [string]$trackedPackage['description']
        }
        else {
            $package = [ordered]@{
                name = 'hve-core'
                displayName = 'Fixture Core'
                version = $Version
                publisher = 'fixture-publisher'
                description = $Description
                engines = [ordered]@{ vscode = '^1.106.1' }
                contributes = [ordered]@{
                    chatAgents = @($expected.CoreComponents.Agents | ForEach-Object {
                            [ordered]@{
                                name = ([System.IO.Path]::GetFileName($_) -replace '\.agent\.md$', '')
                                path = "./$_"
                            }
                        })
                    chatPromptFiles = @($expected.CoreComponents.Prompts | ForEach-Object {
                            [ordered]@{
                                name = ([System.IO.Path]::GetFileName($_) -replace '\.prompt\.md$', '')
                                path = "./$_"
                            }
                        })
                    chatInstructions = @($expected.CoreComponents.Instructions | ForEach-Object {
                            [ordered]@{
                                name = ([System.IO.Path]::GetFileName($_) -replace '\.instructions\.md$', '') + '-instructions'
                                path = "./$_"
                            }
                        })
                    chatSkills = @($expected.CoreComponents.Skills | ForEach-Object {
                            [ordered]@{
                                name = Split-Path -Leaf $_
                                path = "./$_/SKILL.md"
                            }
                        })
                }
            }
            $packageEntry = [System.Text.UTF8Encoding]::new($false).GetBytes(
                ($package | ConvertTo-Json -Depth 20)
            )
            $readmeEntry = [System.Text.UTF8Encoding]::new($false).GetBytes($ReadmeContent)
            $resolvedManifestDescription = $Description
        }
        if ($PSBoundParameters.ContainsKey('ManifestDescription')) {
            $resolvedManifestDescription = $ManifestDescription
        }
        $escapedManifestDescription = [System.Security.SecurityElement]::Escape(
            $resolvedManifestDescription
        )
        $preReleaseXml = if ($PreRelease) {
            '<Property Id="Microsoft.VisualStudio.Code.PreRelease" Value="true" />'
        }
        else {
            ''
        }
        $vsixManifest = @"
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Id="fixture.hve-core" Version="$Version" Publisher="fixture-publisher" />
    <Description xml:space="preserve">$escapedManifestDescription</Description>
  </Metadata>
  <Properties>$preReleaseXml</Properties>
  <Installation />
  <Dependencies />
  <Assets />
</PackageManifest>
"@
        $readmePath = if ($UseVsceMetadataNames) {
            'extension/readme.md'
        }
        else {
            'extension/README.md'
        }
        $licensePath = if ($UseVsceMetadataNames) {
            'extension/LICENSE.txt'
        }
        else {
            'extension/LICENSE'
        }
        $entries = [ordered]@{
            '[Content_Types].xml' = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types" />'
            'extension.vsixmanifest' = $vsixManifest
            'extension/package.json' = $packageEntry
            'extension/icon.png' = [System.IO.File]::ReadAllBytes(
                (Join-Path $resolvedExtensionDirectory 'icon.png')
            )
        }
        $entries[$readmePath] = $readmeEntry
        $entries[$licensePath] = [System.IO.File]::ReadAllBytes(
            (Join-Path $resolvedExtensionDirectory 'LICENSE')
        )
        if ($IncludeChangelog) {
            $changelogPath = if ($UseVsceMetadataNames) {
                'extension/changelog.md'
            }
            else {
                'extension/CHANGELOG.md'
            }
            $entries[$changelogPath] = "# Changelog`n"
        }
        foreach ($relative in $expected.ExpectedFiles) {
            $entries["extension/$relative"] = [System.IO.File]::ReadAllBytes(
                (Join-Path $Fixture.RepoRoot $relative)
            )
        }
        foreach ($override in $EntryOverrides.GetEnumerator()) {
            $entries[$override.Key] = $override.Value
        }
        foreach ($omitted in $OmitEntries) {
            [void]$entries.Remove($omitted)
        }

        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        if (Test-Path -LiteralPath $Path) {
            Remove-Item -LiteralPath $Path -Force
        }
        $archive = [System.IO.Compression.ZipFile]::Open(
            $Path,
            [System.IO.Compression.ZipArchiveMode]::Create
        )
        try {
            foreach ($item in $entries.GetEnumerator()) {
                $bytes = if ($item.Value -is [byte[]]) {
                    $item.Value
                }
                else {
                    [System.Text.UTF8Encoding]::new($false).GetBytes([string]$item.Value)
                }
                Add-ArchiveZipEntry -Archive $archive -FullName $item.Key -Bytes $bytes
            }
            foreach ($extra in $ExtraEntries.GetEnumerator()) {
                $bytes = if ($extra.Value -is [byte[]]) {
                    $extra.Value
                }
                else {
                    [System.Text.UTF8Encoding]::new($false).GetBytes([string]$extra.Value)
                }
                Add-ArchiveZipEntry -Archive $archive -FullName $extra.Key -Bytes $bytes
            }
        }
        finally {
            $archive.Dispose()
        }
        return $Path
    }
}

Describe 'Get-ExpectedExtensionMembership real repository' -Tag 'Unit' {
    BeforeAll {
        $componentPaths = [ordered]@{
            Skills       = @()
            Agents       = @()
            Prompts      = @()
            Instructions = @()
        }
        foreach ($owner in @('base', 'delivery', 'planning', 'trust-and-safety')) {
            $manifestPath = Join-Path $script:RepositoryRoot ".github/plugins/$owner/plugin.json"
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding utf8 |
                ConvertFrom-Json
            $sourceRoot = ".github/plugins/$owner"
            $componentPaths.Skills += @($manifest.skills |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    ForEach-Object { "$sourceRoot/$_" })
            $componentPaths.Agents += @($manifest.agents |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    ForEach-Object { "$sourceRoot/$_" })
            $componentPaths.Prompts += @($manifest.commands |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    ForEach-Object { "$sourceRoot/$_" })
            $componentPaths.Instructions += @($manifest.rules |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    ForEach-Object { "$sourceRoot/$_" })
        }
        foreach ($kind in @($componentPaths.Keys)) {
            $componentPaths[$kind] = @($componentPaths[$kind] |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                    Sort-Object -Unique)
        }

        $trackedPaths = @(& git -C $script:RepositoryRoot ls-files --full-name)
        if ($LASTEXITCODE -ne 0) {
            throw "git ls-files failed with exit code $LASTEXITCODE in $($script:RepositoryRoot)"
        }
        $distributionExclusion = '(?i)(^|/)(tests|\.venv|node_modules|__pycache__|\.ruff_cache|\.pytest_cache)(/|$)|\.pyc$'
        $singleFileRoots = @(
            $componentPaths.Agents
            $componentPaths.Prompts
            $componentPaths.Instructions
        )
        $componentInputs = @(
            foreach ($trackedPath in $trackedPaths) {
                if ($trackedPath -match $distributionExclusion) {
                    continue
                }
                if ($trackedPath -cin $singleFileRoots) {
                    $trackedPath
                    continue
                }
                foreach ($skillRoot in $componentPaths.Skills) {
                    if ($trackedPath.StartsWith(
                            "$skillRoot/",
                            [System.StringComparison]::Ordinal
                        )) {
                        $trackedPath
                        break
                    }
                }
            }
        )
        $componentInputs = @($componentInputs | Sort-Object -Unique)

        $supportFiles = @(
            foreach ($trackedPath in $trackedPaths) {
                if ($trackedPath -match $distributionExclusion) {
                    continue
                }
                if ($trackedPath.StartsWith(
                        'docs/templates/',
                        [System.StringComparison]::Ordinal
                    ) -or $trackedPath -ceq 'scripts/lib/Modules/CIHelpers.psm1') {
                    $trackedPath
                }
            }
        )
        $supportFiles = @($supportFiles | Sort-Object -Unique)
        $expectedFiles = @(($componentInputs + $supportFiles) | Sort-Object -Unique)

        $subagents = @($componentPaths.Agents | Where-Object {
                $content = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot $_) `
                    -Raw -Encoding utf8
                $frontmatter = [regex]::Match(
                    $content,
                    '(?s)^---\s*\r?\n(.*?)\r?\n---(?:\s*\r?\n|$)'
                )
                $frontmatter.Success -and
                ($frontmatter.Groups[1].Value -match '(?im)^user-invocable:\s*false\s*$')
            })
        $script:ExpectedRealCounts = [pscustomobject]@{
            Skills                = @($componentPaths.Skills).Count
            Agents                = @($componentPaths.Agents).Count
            UserInvocableAgents   = @($componentPaths.Agents).Count - $subagents.Count
            Subagents             = $subagents.Count
            Instructions          = @($componentPaths.Instructions).Count
            Prompts               = @($componentPaths.Prompts).Count
            ContributionRootCount = @(
                $componentPaths.Skills
                $componentPaths.Agents
                $componentPaths.Prompts
                $componentPaths.Instructions
            ).Count
            ComponentInputCount   = @($componentInputs).Count
            SupportFileCount      = @($supportFiles).Count
            ExpectedFileCount     = @($expectedFiles).Count
        }
        $script:ExpectedRealMembership = Get-ExpectedExtensionMembership `
            -RepoRoot $script:RepositoryRoot
    }

    It 'Derives the release payload inventory without packaging allowlists' {
        @($script:ExpectedRealMembership.CoreOwners) |
            Should -Be @('base', 'delivery', 'planning', 'trust-and-safety')
        @($script:ExpectedRealMembership.OptInOwners) | Should -Be @('experimentation')
        $script:ExpectedRealMembership.ContributionRootCount |
            Should -Be $script:ExpectedRealCounts.ContributionRootCount
        $script:ExpectedRealMembership.ComponentInputCount |
            Should -Be $script:ExpectedRealCounts.ComponentInputCount
        $script:ExpectedRealMembership.SupportFileCount |
            Should -Be $script:ExpectedRealCounts.SupportFileCount
        @($script:ExpectedRealMembership.ExpectedFiles).Count |
            Should -Be $script:ExpectedRealCounts.ExpectedFileCount
    }

    It 'Reports the core component partition' {
        $counts = $script:ExpectedRealMembership.ComponentCounts
        $counts.Skills | Should -Be $script:ExpectedRealCounts.Skills
        $counts.Agents | Should -Be $script:ExpectedRealCounts.Agents
        $counts.UserInvocableAgents |
            Should -Be $script:ExpectedRealCounts.UserInvocableAgents
        $counts.UserInvocableAgents | Should -Be 0
        $counts.Subagents | Should -Be $script:ExpectedRealCounts.Subagents
        $counts.Subagents | Should -Be $counts.Agents
        $counts.Instructions | Should -Be $script:ExpectedRealCounts.Instructions
        $counts.Prompts | Should -Be $script:ExpectedRealCounts.Prompts
        $counts.Prompts | Should -Be 0
    }

    It 'Excludes opt-in, test, and canvas paths' {
        @($script:ExpectedRealMembership.ExpectedFiles | Where-Object {
                $_ -match '(^|/)experimentation(/|$)' -or
                $_ -match '(^|/)tests(/|$)' -or
                $_ -match '(^|/)extensions(/|$)'
            }) | Should -HaveCount 0
    }
}

Describe 'Test-ExtensionArchiveMembership fixture archives' -Tag 'Unit' {
    BeforeEach {
        $script:ArchiveFixture = New-ArchiveFixtureRepository `
            -Path (Join-Path $TestDrive "archive-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Accepts matching stable and pre-release channel archives' {
        $stablePath = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'stable.vsix') `
            -Version '1.2.3' -IncludeChangelog
        $preReleasePath = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'prerelease.vsix') `
            -Version '1.3.0' -PreRelease -IncludeChangelog

        $stable = Test-ExtensionArchiveMembership -VsixPath $stablePath `
            -RepoRoot $script:ArchiveFixture.RepoRoot -RequireChangelog
        $preRelease = Test-ExtensionArchiveMembership -VsixPath $preReleasePath `
            -RepoRoot $script:ArchiveFixture.RepoRoot -RequireChangelog
        $comparison = Compare-ExtensionChannelArchives -StableVsixPath $stablePath `
            -PreReleaseVsixPath $preReleasePath -RepoRoot $script:ArchiveFixture.RepoRoot `
            -RequireChangelog

        $stable.IsValid | Should -BeTrue
        $preRelease.IsValid | Should -BeTrue
        $stable.IsPreRelease | Should -BeFalse
        $preRelease.IsPreRelease | Should -BeTrue
        $comparison.IsValid | Should -BeTrue
        $comparison.StableVersion | Should -BeExactly '1.2.3'
        $comparison.PreReleaseVersion | Should -BeExactly '1.3.0'
    }

    It 'Accepts canonical vsce metadata entry names' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'canonical.vsix') `
            -UseVsceMetadataNames -IncludeChangelog

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot -RequireChangelog

        $result.IsValid | Should -BeTrue
    }

    It 'Accepts tracked package and README metadata with an empty prompt contribution set' {
        $preparedDir = Join-Path $TestDrive "prepared-extension-$([guid]::NewGuid().ToString('N'))"
        $prepareResult = Invoke-PrepareExtension `
            -ExtensionDirectory $preparedDir -RepoRoot $script:RepositoryRoot
        $prepareResult.Success | Should -BeTrue
        Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'extension/LICENSE') `
            -Destination $preparedDir
        Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'extension/icon.png') `
            -Destination $preparedDir

        $fixture = @{ RepoRoot = $script:RepositoryRoot }
        $path = New-ArchiveFixtureVsix -Fixture $fixture `
            -Path (Join-Path $TestDrive 'real-metadata.vsix') `
            -UseVsceMetadataNames -UseTrackedExtensionMetadata -ExtensionDirectory $preparedDir
        $sourcePackagePath = Join-Path $preparedDir 'package.json'
        $sourceReadmePath = Join-Path $preparedDir 'README.md'
        $sourcePackage = Get-Content -LiteralPath $sourcePackagePath -Raw -Encoding utf8 |
            ConvertFrom-Json -AsHashtable -NoEnumerate

        @($sourcePackage['contributes']['chatPromptFiles']).Count | Should -Be 0

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:RepositoryRoot
        $archive = [System.IO.Compression.ZipFile]::OpenRead($path)
        try {
            $packageEntry = $archive.GetEntry('extension/package.json')
            $readmeEntry = $archive.GetEntry('extension/readme.md')
            (Get-ZipEntrySha256 -Entry $packageEntry) |
                Should -BeExactly (Get-FileSha256 -FilePath $sourcePackagePath)
            (Get-ZipEntrySha256 -Entry $readmeEntry) |
                Should -BeExactly (Get-FileSha256 -FilePath $sourceReadmePath)
        }
        finally {
            $archive.Dispose()
        }

        $result.IsValid | Should -BeTrue
        $result.Findings | Should -Not -Contain 'Archived package.json is invalid: Cannot bind argument to parameter ''Items'' because it is null.'
    }

    It 'Rejects a case-variant root extension manifest entry' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'case-variant-manifest.vsix') `
            -ExtraEntries @{ 'EXTENSION.VSIXMANIFEST' = 'case-variant manifest' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain (
            'Archive entry is outside the VSIX extension root: EXTENSION.VSIXMANIFEST'
        )
    }

    It 'Rejects an extra core skill file allowed by the real broad inclusion rule' {
        $extra = '.github/plugins/base/skills/core/toolkit/deliberate-extra.txt'
        $ignoreRules = Get-Content -LiteralPath (
            Join-Path $script:RepositoryRoot 'extension/.vscodeignore'
        )
        $ignoreRules | Should -Contain '!.github/plugins/*/skills/**'
        $extra | Should -BeLike '.github/plugins/*/skills/*'

        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'extra-core.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'not tracked' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot
        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [unexpected extra file]: $extra"
    }

    It 'Rejects an experimentation skill allowed by the real broad inclusion rule' {
        $extra = '.github/plugins/experimentation/skills/labs/probe/SKILL.md'
        $ignoreRules = Get-Content -LiteralPath (
            Join-Path $script:RepositoryRoot 'extension/.vscodeignore'
        )
        $ignoreRules | Should -Contain '!.github/plugins/*/skills/**'
        $extra | Should -BeLike '.github/plugins/*/skills/*'

        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'extra-opt-in.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'not core' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot
        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [experimentation]: $extra"
    }

    It 'Rejects a tests file in an archive' {
        $extra = '.github/plugins/base/skills/core/toolkit/tests/leak.ps1'
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'tests.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'test' }
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [tests]: $extra"
    }

    It 'Rejects a canvas extension file in an archive' {
        $extra = '.github/plugins/base/extensions/hve-core/rpi/extension.mjs'
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'canvas.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'canvas' }
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [extensions/canvas]: $extra"
    }

    It 'Rejects an archive missing an expected payload file' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'missing-payload.vsix') `
            -OmitEntries @("extension/$($script:ArchiveFixture.Agent)")
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain "Archive is missing expected payload file: $($script:ArchiveFixture.Agent)"
    }

    It 'Rejects an archive missing extension/LICENSE' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'missing-license.vsix') `
            -OmitEntries @('extension/LICENSE')
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain 'Archive is missing required entry: extension/LICENSE'
    }

    It 'Rejects an archive missing extension/README.md' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'missing-readme.vsix') `
            -OmitEntries @('extension/README.md')
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain 'Archive is missing required entry: extension/README.md'
    }

    It 'Rejects duplicate readme, license, and changelog aliases' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'duplicate-metadata.vsix') `
            -IncludeChangelog `
            -ExtraEntries @{
                'extension/readme.md' = '# Duplicate README'
                'extension/LICENSE.txt' = [System.IO.File]::ReadAllBytes(
                    (Join-Path $script:ArchiveFixture.RepoRoot 'extension/LICENSE')
                )
                'extension/changelog.md' = '# Duplicate changelog'
            }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot -RequireChangelog

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain 'Archive contains multiple readme metadata entries: extension/README.md, extension/readme.md'
        $result.Findings |
            Should -Contain 'Archive contains multiple license metadata entries: extension/LICENSE, extension/LICENSE.txt'
        $result.Findings |
            Should -Contain 'Archive contains multiple changelog metadata entries: extension/CHANGELOG.md, extension/changelog.md'
    }

    It 'Rejects a canonical license entry with different bytes' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'canonical-license-tampered.vsix') `
            -UseVsceMetadataNames `
            -EntryOverrides @{ 'extension/LICENSE.txt' = 'tampered license' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain 'Archive metadata byte mismatch: extension/LICENSE.txt'
    }

    It 'Rejects byte-tampered payload content' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'tampered.vsix') `
            -EntryOverrides @{ "extension/$($script:ArchiveFixture.Agent)" = 'tampered agent' }
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain "Archive payload hash mismatch: $($script:ArchiveFixture.Agent)"
    }

    It 'Rejects a canvas claim in the archived package description' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'canvas-description.vsix') `
            -Description 'HVE Core skills and live canvases for VS Code.'
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain 'Archived package.json description advertises canvases'
    }

    It 'Rejects a canvas claim in the archived VSIX manifest description' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'canvas-manifest-description.vsix') `
            -ManifestDescription 'HVE Core provides live canvases for VS Code.'

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain 'VSIX manifest Description advertises canvases'
    }

    It 'Rejects retired agent picker text in the archived README' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'retired-readme.vsix') `
            -ReadmeContent "# Fixture`n`nSelect it from the agent picker drop-down.`n"
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain 'Archived README contains retired agent-picker instructions'
    }

    It 'Rejects channel drift when component bytes differ' {
        $stablePath = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'stable-drift.vsix')
        $preReleasePath = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'prerelease-drift.vsix') `
            -Version '1.3.0' -PreRelease `
            -EntryOverrides @{ "extension/$($script:ArchiveFixture.Prompt)" = 'changed prompt' }
        $result = Compare-ExtensionChannelArchives -StableVsixPath $stablePath `
            -PreReleaseVsixPath $preReleasePath -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings |
            Should -Contain "Channel payload hash mismatch: $($script:ArchiveFixture.Prompt)"
    }
}

Describe 'Get-ExpectedExtensionMembership fixture invariants' -Tag 'Unit' {
    BeforeEach {
        $script:InvariantFixture = New-ArchiveFixtureRepository `
            -Path (Join-Path $TestDrive "invariant-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Rejects an unregistered focused plugin owner' {
        Set-ArchiveFixtureFile -Path (
            Join-Path $script:InvariantFixture.RepoRoot '.github/plugins/rogue/plugin.json'
        ) -Value '{"name":"rogue"}'
        Set-ArchiveFixtureIndex -RepoRoot $script:InvariantFixture.RepoRoot

        { Get-ExpectedExtensionMembership -RepoRoot $script:InvariantFixture.RepoRoot } |
            Should -Throw '*Unregistered focused plugin owner directory: rogue*'
    }

    It 'Rejects a noncommercial skill declared in root plugin.json' {
        $skillPath = Join-Path $script:InvariantFixture.RepoRoot `
            "$($script:InvariantFixture.Skill)/SKILL.md"
        Set-ArchiveFixtureFile -Path $skillPath -Value @'
---
name: toolkit
description: Fixture noncommercial skill
license: CC-BY-NC-4.0
---
'@
        Set-ArchiveFixtureIndex -RepoRoot $script:InvariantFixture.RepoRoot

        { Get-ExpectedExtensionMembership -RepoRoot $script:InvariantFixture.RepoRoot } |
            Should -Throw '*Root plugin.json includes noncommercial skill:*'
    }

    It 'Rejects a duplicate artifact ID across two core plugins' {
        $catalog = Get-Content -LiteralPath $script:InvariantFixture.CatalogPath -Raw |
            ConvertFrom-Json -AsHashtable
        $catalog.plugins += [ordered]@{
            name = 'hve-secondary'
            source = './.github/plugins/secondary'
        }
        Set-ArchiveFixtureFile -Path $script:InvariantFixture.CatalogPath `
            -Value (($catalog | ConvertTo-Json -Depth 8) + "`n")
        Set-ArchiveFixtureFile -Path (
            Join-Path $script:InvariantFixture.RepoRoot '.github/plugins/secondary/plugin.json'
        ) -Value '{"name":"hve-secondary"}'
        $secondAgent = '.github/plugins/secondary/agents/other/fixture.agent.md'
        Set-ArchiveFixtureFile -Path (Join-Path $script:InvariantFixture.RepoRoot $secondAgent) -Value @'
---
name: Other Fixture
description: Duplicate fixture agent
user-invocable: false
---
'@
        $manifest = Get-Content -LiteralPath $script:InvariantFixture.ManifestPath -Raw |
            ConvertFrom-Json -AsHashtable
        $manifest.agents += $secondAgent
        Set-ArchiveFixtureFile -Path $script:InvariantFixture.ManifestPath `
            -Value (($manifest | ConvertTo-Json -Depth 8) + "`n")
        Set-ArchiveFixtureIndex -RepoRoot $script:InvariantFixture.RepoRoot

        { Get-ExpectedExtensionMembership -RepoRoot $script:InvariantFixture.RepoRoot } |
            Should -Throw "*Duplicate artifact ID 'fixture'*"
    }

    It 'Rejects a broken skill preload in a shipped agent' {
        $agentPath = Join-Path $script:InvariantFixture.RepoRoot $script:InvariantFixture.Agent
        Set-ArchiveFixtureFile -Path $agentPath -Value @'
---
name: Fixture
description: Fixture subagent
user-invocable: false
skills:
  - absent-skill
---
'@
        Set-ArchiveFixtureIndex -RepoRoot $script:InvariantFixture.RepoRoot

        { Get-ExpectedExtensionMembership -RepoRoot $script:InvariantFixture.RepoRoot } |
            Should -Throw '*Agent preload refers to a missing core skill:*absent-skill'
    }
}

AfterAll {
    Remove-Module PluginCatalog -Force -ErrorAction SilentlyContinue
}
