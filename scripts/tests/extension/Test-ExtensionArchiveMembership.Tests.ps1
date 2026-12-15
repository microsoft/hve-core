#Requires -Version 7.4
#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

$script:RepositoryRootForVsce = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$script:RealVscePath = Join-Path $script:RepositoryRootForVsce 'node_modules/.bin/vsce'
$script:SkipRealVsceTests = $IsWindows -or
    -not (Test-Path -LiteralPath $script:RealVscePath -PathType Leaf)

BeforeAll {
    $script:ArchiveScriptPath = (Resolve-Path (
            Join-Path $PSScriptRoot '../../extension/Test-ExtensionArchiveMembership.ps1'
        )).Path
    $script:PrepareScriptPath = (Resolve-Path (
            Join-Path $PSScriptRoot '../../extension/Prepare-Extension.ps1'
        )).Path
    $script:PackageScriptPath = (Resolve-Path (
            Join-Path $PSScriptRoot '../../extension/Package-Extension.ps1'
        )).Path
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    . $script:ArchiveScriptPath -VsixPath 'unused.vsix' -RepoRoot $script:RepositoryRoot
    . $script:PrepareScriptPath
    . $script:PackageScriptPath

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

    function script:New-ArchiveFixtureCommit {
        <#
        .SYNOPSIS
        Commits the fixture repository and returns its full source SHA.
        .PARAMETER RepoRoot
        Fixture repository root.
        .OUTPUTS
        [string] Commit SHA.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot
        )

        git -C $RepoRoot config core.autocrlf false | Out-Null
        Set-ArchiveFixtureIndex -RepoRoot $RepoRoot
        git -C $RepoRoot -c core.autocrlf=false -c commit.gpgsign=false `
            -c user.name=fixture -c user.email=fixture@example.invalid `
            commit --quiet -m fixture | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "git commit failed in $RepoRoot"
        }
        return [string]((& git -C $RepoRoot rev-parse HEAD).Trim())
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
        $agent = 'plugins/base/agents/fixture.agent.md'
        $prompt = 'plugins/base/prompts/build.prompt.md'
        $instruction = 'plugins/base/instructions/style.instructions.md'
        $skill = 'plugins/base/skills/toolkit'

        $catalog = [ordered]@{
            name = 'fixture-catalog'
            metadata = [ordered]@{ version = '1.2.3' }
            plugins = @(
                [ordered]@{ name = 'hve-core'; source = '.' }
                [ordered]@{ name = 'hve-base'; source = './plugins/base' }
                [ordered]@{
                    name = 'hve-experimentation'
                    source = './plugins/experimentation'
                    keywords = @('experimental', 'opt-in')
                }
            )
        }
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot '.github/plugin/marketplace.json') `
            -Value (($catalog | ConvertTo-Json -Depth 8) + "`n")
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'plugins/base/plugin.json') `
            -Value "{`n  `"name`": `"hve-base`"`n}`n"
        Set-ArchiveFixtureFile -Path (Join-Path $repoRoot 'plugins/experimentation/plugin.json') `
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

    function script:New-ArchiveFixtureVsce {
        <#
        .SYNOPSIS
        Creates a native fake vsce that reports the repository's pinned version.
        .OUTPUTS
        [string] Executable path.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [string]$Version
        )

        if ($IsWindows) {
            $content = @(
                '@echo off'
                'if "%~1"=="--version" ('
                "  echo $Version"
                '  exit /b 0'
                ')'
                'exit /b 1'
                ''
            ) -join "`r`n"
        }
        else {
            $content = @(
                '#!/bin/sh'
                'if [ "$1" = "--version" ]; then'
                "  echo $Version"
                '  exit 0'
                'fi'
                'exit 1'
                ''
            ) -join "`n"
        }
        $parent = Split-Path -Parent $Path
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        [System.IO.File]::WriteAllText(
            $Path,
            $content,
            [System.Text.UTF8Encoding]::new($false)
        )
        if (-not $IsWindows) {
            chmod +x $Path
        }
        return (Resolve-Path -LiteralPath $Path).Path
    }

    function script:Invoke-ArchiveVerifierProcess {
        <#
        .SYNOPSIS
        Runs the archive verifier as a real PowerShell process.
        .OUTPUTS
        [pscustomobject] Exit code and combined output.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$VsixPath,

            [Parameter(Mandatory = $true)]
            [string]$RepoRoot,

            [Parameter(Mandatory = $true)]
            [string]$ExpectedCommitSha,

            [Parameter(Mandatory = $true)]
            [string]$VscePath,

            [Parameter(Mandatory = $false)]
            [string]$CompareVsixPath = ''
        )

        $pwsh = (Get-Command pwsh -CommandType Application -ErrorAction Stop |
                Select-Object -First 1).Source
        $arguments = @(
            '-NoLogo'
            '-NoProfile'
            '-File'
            $script:ArchiveScriptPath
            '-VsixPath'
            $VsixPath
            '-RepoRoot'
            $RepoRoot
            '-ExpectedCommitSha'
            $ExpectedCommitSha
            '-ReleaseMode'
            '-VscePath'
            $VscePath
        )
        if ($CompareVsixPath) {
            $arguments += @('-CompareVsixPath', $CompareVsixPath)
        }
        $output = & $pwsh @arguments 2>&1
        return [pscustomobject]@{
            ExitCode = $LASTEXITCODE
            Output = [string]::Join([Environment]::NewLine, [string[]]@($output))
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
        .PARAMETER ReleaseMetadata
        Uses release-compatible manifest identity, engine, assets, and content types.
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
            [string]$ReadmeContent = "# Fixture Core`n`nSafe fixture README.`n",

            [Parameter(Mandatory = $false)]
            [switch]$ReleaseMetadata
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
        $engineXml = if ($ReleaseMetadata) {
            '<Property Id="Microsoft.VisualStudio.Code.Engine" Value="^1.106.1" />'
        }
        else {
            ''
        }
        $identityId = if ($ReleaseMetadata) { 'hve-core' } else { 'fixture.hve-core' }
        $manifestAssets = if ($ReleaseMetadata) {
            @'
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
    <Asset Type="Microsoft.VisualStudio.Services.Content.Details" Path="extension/readme.md" Addressable="true" />
    <Asset Type="Microsoft.VisualStudio.Services.Content.Changelog" Path="extension/changelog.md" Addressable="true" />
'@
        }
        else {
            ''
        }
        $licenseXml = if ($ReleaseMetadata) {
            '<License>extension/LICENSE.txt</License>'
        }
        else {
            ''
        }
        $iconXml = if ($ReleaseMetadata) {
            '<Icon>extension/icon.png</Icon>'
        }
        else {
            ''
        }
        $installationXml = if ($ReleaseMetadata) {
            '<Installation><InstallationTarget Id="Microsoft.VisualStudio.Code" Version="^1.106.1" /></Installation>'
        }
        else {
            '<Installation />'
        }
        $vsixManifest = @"
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Id="$identityId" Version="$Version" Publisher="fixture-publisher" />
    <Description xml:space="preserve">$escapedManifestDescription</Description>
    <Properties>$engineXml</Properties>
    $licenseXml
    $iconXml
  </Metadata>
  <Properties>$preReleaseXml</Properties>
  $installationXml
  <Dependencies />
  <Assets>$manifestAssets</Assets>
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
        $contentTypes = if ($ReleaseMetadata) {
            @'
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension=".json" ContentType="application/json" /><Default Extension=".md" ContentType="text/markdown" /><Default Extension=".png" ContentType="image/png" /><Default Extension=".ps1" ContentType="text/plain" /><Default Extension=".psm1" ContentType="text/plain" /><Default Extension=".txt" ContentType="text/plain" /><Default Extension=".vsixmanifest" ContentType="text/xml" /></Types>
'@
        }
        else {
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types" />'
        }
        $entries = [ordered]@{
            '[Content_Types].xml' = $contentTypes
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
            $manifestPath = Join-Path $script:RepositoryRoot "plugins/$owner/plugin.json"
            $manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding utf8 |
                ConvertFrom-Json
            $sourceRoot = "plugins/$owner"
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

    It 'Binds release membership and generated metadata to the clean source commit' {
        $commitSha = New-ArchiveFixtureCommit -RepoRoot $script:ArchiveFixture.RepoRoot
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'release.vsix') `
            -UseVsceMetadataNames -ReleaseMetadata -IncludeChangelog
        $hashes = [ordered]@{}
        $archive = [System.IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($entry in $archive.Entries) {
                if ($entry.FullName -cin @(
                        'extension/package.json',
                        'extension/readme.md',
                        'extension/changelog.md'
                    )) {
                    $hashes[$entry.FullName] = Get-ZipEntrySha256 -Entry $entry
                }
            }
        }
        finally {
            $archive.Dispose()
        }
        Mock Get-VerifiedVscePath { 'verified-vsce' }
        Mock Get-GeneratedExtensionHashes {
            [pscustomobject]@{
                Package = $hashes['extension/package.json']
                Readme = $hashes['extension/readme.md']
                Changelog = $hashes['extension/changelog.md']
            }
        }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot -ExpectedCommitSha $commitSha `
            -ReleaseMode -VerifyGenerated -RequireChangelog -VscePath 'verified-vsce'

        $result.IsValid | Should -BeTrue
        $result.Findings | Should -HaveCount 0
    }

    It 'Rejects ReleaseMode without an expected commit SHA' {
        {
            Test-ExtensionArchiveMembership `
                -VsixPath (Join-Path $script:ArchiveFixture.RepoRoot 'unused.vsix') `
                -RepoRoot $script:ArchiveFixture.RepoRoot `
                -ReleaseMode
        } | Should -Throw 'ReleaseMode requires a non-empty ExpectedCommitSha'
        {
            Compare-ExtensionChannelArchives `
                -StableVsixPath (Join-Path $script:ArchiveFixture.RepoRoot 'stable.vsix') `
                -PreReleaseVsixPath (Join-Path $script:ArchiveFixture.RepoRoot 'prerelease.vsix') `
                -RepoRoot $script:ArchiveFixture.RepoRoot `
                -ReleaseMode
        } | Should -Throw 'ReleaseMode requires a non-empty ExpectedCommitSha'
    }

    It 'Compares a present changelog during SHA-bound verification without RequireChangelog' {
        $commitSha = New-ArchiveFixtureCommit -RepoRoot $script:ArchiveFixture.RepoRoot
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'tampered-changelog.vsix') `
            -UseVsceMetadataNames -ReleaseMetadata -IncludeChangelog `
            -EntryOverrides @{ 'extension/changelog.md' = '# Tampered changelog' }
        $hashes = [ordered]@{}
        $archive = [System.IO.Compression.ZipFile]::OpenRead($path)
        try {
            foreach ($entry in $archive.Entries) {
                if ($entry.FullName -cin @(
                        'extension/package.json',
                        'extension/readme.md'
                    )) {
                    $hashes[$entry.FullName] = Get-ZipEntrySha256 -Entry $entry
                }
            }
        }
        finally {
            $archive.Dispose()
        }
        Mock Get-VerifiedVscePath { 'verified-vsce' }
        Mock Get-GeneratedExtensionHashes {
            [pscustomobject]@{
                Package = $hashes['extension/package.json']
                Readme = $hashes['extension/readme.md']
                Changelog = '0' * 64
            }
        }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot `
            -ExpectedCommitSha $commitSha -VscePath 'verified-vsce'

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain 'Archived changelog differs from freshly rendered vsce output'
        Should -Invoke Get-GeneratedExtensionHashes -Times 1 -Exactly -ParameterFilter {
            $IncludeChangelog
        }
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

    It 'Rejects malformed VSIX manifest XML' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'bad-manifest-xml.vsix') `
            -EntryOverrides @{ 'extension.vsixmanifest' = '<PackageManifest><Metadata>' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Where-Object { $_ -match 'VSIX manifest XML is invalid' } |
            Should -Not -BeNullOrEmpty
    }

    It 'Rejects malformed content-types XML in release mode' {
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'bad-content-types.vsix') `
            -EntryOverrides @{ '[Content_Types].xml' = '<Types>' }
        $commitSha = New-ArchiveFixtureCommit -RepoRoot $script:ArchiveFixture.RepoRoot
        Mock Get-VerifiedVscePath { 'verified-vsce' }
        Mock Get-GeneratedExtensionHashes {
            [pscustomobject]@{ Package = '0' * 64; Readme = '0' * 64; Changelog = '' }
        }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot `
            -ExpectedCommitSha $commitSha -ReleaseMode -VerifyGenerated `
            -VscePath 'verified-vsce'

        $result.IsValid | Should -BeFalse
        $result.Findings | Where-Object { $_ -match '\[Content_Types\]\.xml is not well-formed XML' } |
            Should -Not -BeNullOrEmpty
    }

    It 'Rejects an extra core skill file allowed by the real broad inclusion rule' {
        $extra = 'plugins/base/skills/toolkit/deliberate-extra.txt'
        $ignoreRules = Get-Content -LiteralPath (
            Join-Path $script:RepositoryRoot 'extension/templates/vsix.vscodeignore'
        )
        $ignoreRules | Should -Contain '!plugins/*/skills/**'
        $extra | Should -BeLike 'plugins/*/skills/*'

        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'extra-core.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'not tracked' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot
        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [unexpected extra file]: $extra"
    }

    It 'Rejects an experimentation skill allowed by the real broad inclusion rule' {
        $extra = 'plugins/experimentation/skills/probe/SKILL.md'
        $ignoreRules = Get-Content -LiteralPath (
            Join-Path $script:RepositoryRoot 'extension/templates/vsix.vscodeignore'
        )
        $ignoreRules | Should -Contain '!plugins/*/skills/**'
        $extra | Should -BeLike 'plugins/*/skills/*'

        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'extra-opt-in.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'not core' }

        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot
        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [experimentation]: $extra"
    }

    It 'Rejects a tests file in an archive' {
        $extra = 'plugins/base/skills/toolkit/tests/leak.ps1'
        $path = New-ArchiveFixtureVsix -Fixture $script:ArchiveFixture `
            -Path (Join-Path $script:ArchiveFixture.RepoRoot 'tests.vsix') `
            -ExtraEntries @{ "extension/$extra" = 'test' }
        $result = Test-ExtensionArchiveMembership -VsixPath $path `
            -RepoRoot $script:ArchiveFixture.RepoRoot

        $result.IsValid | Should -BeFalse
        $result.Findings | Should -Contain "Unexpected archive entry [tests]: $extra"
    }

    It 'Rejects a canvas extension file in an archive' {
        $extra = 'plugins/base/extensions/rpi-workflow/extension.mjs'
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

Describe 'Release container metadata' -Tag 'Unit' {
    BeforeAll {
        $script:ReleasePackage = @{
            name = 'hve-core'
            version = '1.2.3'
            publisher = 'fixture-publisher'
            engines = @{ vscode = '^1.106.1' }
        }
        $script:ReleaseEntries = @(
            '[Content_Types].xml'
            'extension.vsixmanifest'
            'extension/package.json'
            'extension/icon.png'
            'extension/readme.md'
            'extension/LICENSE.txt'
            'extension/changelog.md'
        )
        $script:SelectedReleaseMetadata = @{
            Readme = 'extension/readme.md'
            License = 'extension/LICENSE.txt'
            Changelog = 'extension/changelog.md'
        }
        $script:ReleaseManifestText = @'
<PackageManifest>
  <Metadata>
    <Identity Id="hve-core" Version="1.2.3" Publisher="fixture-publisher" />
    <Properties><Property Id="Microsoft.VisualStudio.Code.Engine" Value="^1.106.1" /></Properties>
    <License>extension/LICENSE.txt</License>
    <Icon>extension/icon.png</Icon>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code" Version="^1.106.1" /></Installation>
  <Assets>
    <Asset Path="extension/package.json" />
    <Asset Path="extension/readme.md" />
    <Asset Path="extension/changelog.md" />
  </Assets>
</PackageManifest>
'@
    }

    It 'Rejects release manifest identity and engine drift' {
        $document = [System.Xml.XmlDocument]::new()
        $manifest = $script:ReleaseManifestText `
            -replace 'Id="hve-core"', 'Id="other"' `
            -replace 'Value="\^1\.106\.1"', 'Value="^1.0.0"'
        $document.LoadXml($manifest)

        $findings = @(Get-ReleaseManifestFindings -Document $document `
                -Package $script:ReleasePackage -EntryNames $script:ReleaseEntries `
                -SelectedMetadataEntries $script:SelectedReleaseMetadata)

        $findings | Should -Contain "VSIX manifest Identity Id 'other' does not match package.json 'hve-core'"
        $findings | Where-Object { $_ -match 'VSIX manifest engine' } |
            Should -Not -BeNullOrEmpty
    }

    It 'Rejects a VSIX manifest with the wrong XML root' {
        $document = [System.Xml.XmlDocument]::new()
        $manifest = $script:ReleaseManifestText `
            -replace '<PackageManifest>', '<WrongRoot>' `
            -replace '</PackageManifest>', '</WrongRoot>'
        $document.LoadXml($manifest)

        $findings = @(Get-ReleaseManifestFindings -Document $document `
                -Package $script:ReleasePackage -EntryNames $script:ReleaseEntries `
                -SelectedMetadataEntries $script:SelectedReleaseMetadata)

        $findings | Should -Contain "VSIX manifest root 'WrongRoot' must be PackageManifest"
    }

    It 'Rejects a missing engine property even when InstallationTarget includes a version' {
        $document = [System.Xml.XmlDocument]::new()
        $manifest = $script:ReleaseManifestText `
            -replace '<Property Id="Microsoft\.VisualStudio\.Code\.Engine"[^>]+/>', '' `
            -replace 'Version="\^1\.106\.1"', 'Version="^1.106.10"'
        $document.LoadXml($manifest)

        $findings = @(Get-ReleaseManifestFindings -Document $document `
                -Package $script:ReleasePackage -EntryNames $script:ReleaseEntries `
                -SelectedMetadataEntries $script:SelectedReleaseMetadata)

        $findings | Where-Object {
            $_ -match 'exactly one Microsoft\.VisualStudio\.Code\.Engine property'
        } | Should -Not -BeNullOrEmpty
    }

    It 'Rejects a substring engine version match' {
        $document = [System.Xml.XmlDocument]::new()
        $manifest = $script:ReleaseManifestText `
            -replace 'Value="\^1\.106\.1"', 'Value="^1.106.10"'
        $document.LoadXml($manifest)

        $findings = @(Get-ReleaseManifestFindings -Document $document `
                -Package $script:ReleasePackage -EntryNames $script:ReleaseEntries `
                -SelectedMetadataEntries $script:SelectedReleaseMetadata)

        $findings |
            Should -Contain "VSIX manifest engine '^1.106.10' does not match '^1.106.1'"
    }

    It 'Rejects release manifest references absent from the archive' {
        $document = [System.Xml.XmlDocument]::new()
        $manifest = $script:ReleaseManifestText `
            -replace 'extension/readme\.md', 'extension/other.md'
        $document.LoadXml($manifest)

        $findings = @(Get-ReleaseManifestFindings -Document $document `
                -Package $script:ReleasePackage -EntryNames $script:ReleaseEntries `
                -SelectedMetadataEntries $script:SelectedReleaseMetadata)

        $findings | Should -Contain "VSIX manifest references 'extension/other.md', which is not packaged"
        $findings | Should -Contain "VSIX manifest does not reference 'extension/readme.md'"
    }

    It 'Rejects content types that omit or invent packaged extensions' {
        $xml = @'
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension=".json" ContentType="application/json" />
  <Default Extension=".png" ContentType="image/png" />
  <Default Extension=".txt" ContentType="text/plain" />
  <Default Extension=".vsixmanifest" ContentType="text/xml" />
  <Default Extension=".exe" ContentType="application/octet-stream" />
</Types>
'@

        $findings = @(Get-ReleaseContentTypesFindings -XmlText $xml `
                -EntryNames $script:ReleaseEntries)

        $findings | Should -Contain "[Content_Types].xml has no Default for packaged extension '.md'"
        $findings |
            Should -Contain "[Content_Types].xml declares Default '.exe', which no packaged file uses"
    }

    It 'Rejects duplicate content types and Override entries' {
        $xml = @'
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension=".md" ContentType="text/markdown" />
  <Default Extension="md" ContentType="text/markdown" />
  <Override PartName="/extension/package.json" ContentType="text/plain" />
</Types>
'@

        $findings = @(Get-ReleaseContentTypesFindings -XmlText $xml `
                -EntryNames $script:ReleaseEntries)

        $findings | Should -Contain "[Content_Types].xml repeats Default '.md'"
        $findings |
            Should -Contain '[Content_Types].xml declares Override entries, which packaging does not produce'
    }
}

Describe 'Committed extension source binding' -Tag 'Unit' {
    BeforeEach {
        $script:SourceFixture = New-ArchiveFixtureRepository `
            -Path (Join-Path $TestDrive "source-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Hashes committed CRLF and binary blobs without working-tree normalization' {
        $crlf = [byte[]](0x61, 0x0D, 0x0A, 0x62, 0x0D, 0x0A)
        $binary = [byte[]](0..255)
        [System.IO.File]::WriteAllBytes(
            (Join-Path $script:SourceFixture.RepoRoot 'crlf.txt'),
            $crlf
        )
        [System.IO.File]::WriteAllBytes(
            (Join-Path $script:SourceFixture.RepoRoot 'binary.bin'),
            $binary
        )
        $commitSha = New-ArchiveFixtureCommit `
            -RepoRoot $script:SourceFixture.RepoRoot
        [System.IO.File]::WriteAllBytes(
            (Join-Path $script:SourceFixture.RepoRoot 'crlf.txt'),
            [System.Text.Encoding]::UTF8.GetBytes("a`nb`n")
        )

        Get-GitBlobSha256 -RepoRoot $script:SourceFixture.RepoRoot `
            -CommitSha $commitSha -Path 'crlf.txt' |
            Should -BeExactly (
                [System.Convert]::ToHexString(
                    [System.Security.Cryptography.SHA256]::HashData($crlf)
                ).ToLowerInvariant()
            )
        Get-GitBlobSha256 -RepoRoot $script:SourceFixture.RepoRoot `
            -CommitSha $commitSha -Path 'binary.bin' |
            Should -BeExactly (
                [System.Convert]::ToHexString(
                    [System.Security.Cryptography.SHA256]::HashData($binary)
                ).ToLowerInvariant()
            )
    }

    It 'Rejects a wrong source commit' {
        $commitSha = New-ArchiveFixtureCommit `
            -RepoRoot $script:SourceFixture.RepoRoot
        $wrongSha = '0' * 40

        {
            Assert-ExtensionSourceCommit -RepoRoot $script:SourceFixture.RepoRoot `
                -ExpectedCommitSha $wrongSha
        } | Should -Throw "Working tree HEAD $commitSha is not the expected commit $wrongSha"
    }

    It 'Rejects tracked changes and allows untracked generated output' {
        $commitSha = New-ArchiveFixtureCommit `
            -RepoRoot $script:SourceFixture.RepoRoot
        Set-Content -LiteralPath (
            Join-Path $script:SourceFixture.RepoRoot 'generated.vsix'
        ) -Value 'generated' -Encoding utf8NoBOM

        {
            Assert-ExtensionSourceCommit -RepoRoot $script:SourceFixture.RepoRoot `
                -ExpectedCommitSha $commitSha
        } | Should -Not -Throw

        Add-Content -LiteralPath (
            Join-Path $script:SourceFixture.RepoRoot $script:SourceFixture.Agent
        ) -Value 'tracked edit'
        {
            Assert-ExtensionSourceCommit -RepoRoot $script:SourceFixture.RepoRoot `
                -ExpectedCommitSha $commitSha
        } | Should -Throw 'Tracked files differ from the expected commit:*'
    }
}

Describe 'Get-VerifiedVscePath' -Tag 'Unit' {
    BeforeEach {
        $publisherPackage = Get-Content -LiteralPath (
            Join-Path $script:RepositoryRoot 'scripts/extension/marketplace-publisher/package.json'
        ) -Raw -Encoding utf8 | ConvertFrom-Json
        $script:ExpectedVsceVersion = [string]$publisherPackage.dependencies.'@vscode/vsce'
        $fileName = if ($IsWindows) { 'vsce.cmd' } else { 'vsce' }
        $script:FakeVerifiedVsce = Join-Path (
            New-Item -Path (Join-Path $TestDrive "verified-vsce-$([guid]::NewGuid().ToString('N'))") `
                -ItemType Directory -Force
        ).FullName $fileName
        New-ArchiveFixtureVsce `
            -Path $script:FakeVerifiedVsce `
            -Version $script:ExpectedVsceVersion | Out-Null
    }

    It 'Resolves an explicit relative path against the repository after Push-Location' {
        $relativePath = [System.IO.Path]::GetRelativePath(
            $script:RepositoryRoot,
            $script:FakeVerifiedVsce
        )
        $elsewhere = (New-Item -Path (
                Join-Path $TestDrive "verified-elsewhere-$([guid]::NewGuid().ToString('N'))"
            ) -ItemType Directory -Force).FullName

        Push-Location -LiteralPath $elsewhere
        try {
            $resolved = Get-VerifiedVscePath `
                -RepoRoot $script:RepositoryRoot `
                -VscePath $relativePath
        }
        finally {
            Pop-Location
        }

        $resolved | Should -BeExactly (Resolve-Path -LiteralPath $script:FakeVerifiedVsce).Path
    }

    It 'Ignores a stale native exit code when vsce version succeeds' {
        if ($IsWindows) {
            & cmd /d /c 'exit 1'
        }
        else {
            & /bin/sh -c 'exit 1'
        }
        $LASTEXITCODE | Should -Be 1

        $resolved = Get-VerifiedVscePath `
            -RepoRoot $script:RepositoryRoot `
            -VscePath $script:FakeVerifiedVsce

        $resolved | Should -BeExactly (Resolve-Path -LiteralPath $script:FakeVerifiedVsce).Path
    }
}

Describe 'Generated extension metadata with pinned vsce' `
    -Tag 'Unit' -Skip:$script:SkipRealVsceTests {
    It 'Resolves relative repository, work, and vsce paths before rendering' {
        $fixture = New-ArchiveFixtureRepository `
            -Path (Join-Path $TestDrive "render-relative-$([guid]::NewGuid().ToString('N'))")
        foreach ($template in @(
                'extension/templates/package.template.json'
                'extension/templates/README.template.md'
            )) {
            $destination = Join-Path $fixture.RepoRoot $template
            $parent = Split-Path -Parent $destination
            if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
                [void](New-Item -ItemType Directory -Path $parent -Force)
            }
            Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot $template) `
                -Destination $destination
        }
        New-ArchiveFixtureCommit -RepoRoot $fixture.RepoRoot | Out-Null
        @(git -C $fixture.RepoRoot status --porcelain) | Should -BeNullOrEmpty

        $workDirectory = "logs/archive-render-$([guid]::NewGuid().ToString('N'))"
        $verifiedVscePath = Get-VerifiedVscePath -RepoRoot $script:RepositoryRoot
        $relativeVscePath = [System.IO.Path]::GetRelativePath(
            $fixture.RepoRoot,
            $verifiedVscePath
        )
        Push-Location -LiteralPath $fixture.RepoRoot
        try {
            $hashes = Get-GeneratedExtensionHashes -RepoRoot . `
                -WorkDirectory $workDirectory -VscePath $relativeVscePath

            $hashes.Package | Should -Match '^[0-9a-f]{64}$'
            $hashes.Readme | Should -Match '^[0-9a-f]{64}$'
            Test-Path -LiteralPath (
                Join-Path $fixture.RepoRoot $workDirectory 'rendered.vsix'
            ) -PathType Leaf | Should -BeTrue
        }
        finally {
            Pop-Location
        }
    }

    It 'Renders README and changelog bytes through the repository-pinned vsce' {
        $workDirectory = Join-Path $script:RepositoryRoot (
            "logs/archive-render-$([guid]::NewGuid().ToString('N'))"
        )
        try {
            $verifiedVsce = Get-VerifiedVscePath -RepoRoot $script:RepositoryRoot `
                -VscePath $script:RealVscePath
            $hashes = Get-GeneratedExtensionHashes -RepoRoot $script:RepositoryRoot `
                -WorkDirectory $workDirectory -VscePath $verifiedVsce -IncludeChangelog

            $hashes.Package | Should -Match '^[0-9a-f]{64}$'
            $hashes.Readme | Should -Match '^[0-9a-f]{64}$'
            $hashes.Changelog | Should -Match '^[0-9a-f]{64}$'
            $renderedPath = Join-Path $workDirectory 'rendered.vsix'
            $archive = [System.IO.Compression.ZipFile]::OpenRead($renderedPath)
            try {
                $readmeEntry = $archive.GetEntry('extension/readme.md')
                $changelogEntry = $archive.GetEntry('extension/changelog.md')
                $readmeEntry | Should -Not -BeNullOrEmpty
                $changelogEntry | Should -Not -BeNullOrEmpty
                (Get-ZipEntrySha256 -Entry $readmeEntry) |
                    Should -BeExactly $hashes.Readme
                (Get-ZipEntrySha256 -Entry $changelogEntry) |
                    Should -BeExactly $hashes.Changelog
            }
            finally {
                $archive.Dispose()
            }
        }
        finally {
            Remove-Item -LiteralPath $workDirectory -Recurse -Force `
                -ErrorAction SilentlyContinue
        }
    }
}

Describe 'Real two-channel extension packaging' -Tag 'Unit' `
    -Skip:$script:SkipRealVsceTests {
    It 'Prepares, packages, and rejects generated-byte drift for Stable and PreRelease' {
        $worktree = Join-Path $TestDrive "real-packaging-$([guid]::NewGuid().ToString('N'))"
        $artifacts = Join-Path $TestDrive "real-packaging-artifacts-$([guid]::NewGuid().ToString('N'))"
        $realVscePath = (Resolve-Path -LiteralPath (
                Join-Path $script:RepositoryRoot 'node_modules/.bin/vsce'
            )).Path
        $commitSha = (& git -C $script:RepositoryRoot rev-parse HEAD).Trim()
        $addOutput = & git -C $script:RepositoryRoot worktree add `
            --detach --quiet $worktree $commitSha 2>&1
        $addExitCode = $LASTEXITCODE
        if ($addExitCode -ne 0) {
            throw "git worktree add failed with exit code ${addExitCode}: $($addOutput -join ' ')"
        }
        try {
            New-Item -Path $artifacts -ItemType Directory -Force | Out-Null
            $extensionDirectory = Join-Path $worktree 'extension'
            $prepared = Invoke-PrepareExtension `
                -ExtensionDirectory $extensionDirectory `
                -RepoRoot $worktree
            $prepared.Success | Should -BeTrue -Because $prepared.ErrorMessage

            $stable = Invoke-PackageExtension `
                -ExtensionDirectory $extensionDirectory `
                -RepoRoot $worktree `
                -ChangelogPath (Join-Path $worktree 'CHANGELOG.md') `
                -VscePath $realVscePath
            $stable.Success | Should -BeTrue -Because $stable.ErrorMessage
            $stablePath = Join-Path $artifacts 'stable.vsix'
            Copy-Item -LiteralPath $stable.OutputPath -Destination $stablePath -Force

            $preRelease = Invoke-PackageExtension `
                -ExtensionDirectory $extensionDirectory `
                -RepoRoot $worktree `
                -ChangelogPath (Join-Path $worktree 'CHANGELOG.md') `
                -PreRelease `
                -VscePath $realVscePath
            $preRelease.Success | Should -BeTrue -Because $preRelease.ErrorMessage
            $preReleasePath = Join-Path $artifacts 'prerelease.vsix'
            Copy-Item -LiteralPath $preRelease.OutputPath `
                -Destination $preReleasePath -Force

            foreach ($path in @($stablePath, $preReleasePath)) {
                $archive = [System.IO.Compression.ZipFile]::OpenRead($path)
                try {
                    $readme = $archive.GetEntry('extension/readme.md')
                    $readme | Should -Not -BeNullOrEmpty
                    (Get-ZipEntryText -Entry $readme) | Should -Match (
                        [regex]::Escape(
                            '[`hve-experimentation`](https://github.com/microsoft/hve-core/blob/main/docs/plugins/hve-experimentation.md)'
                        )
                    )
                }
                finally {
                    $archive.Dispose()
                }
            }

            $paired = Invoke-ArchiveVerifierProcess `
                -VsixPath $stablePath `
                -CompareVsixPath $preReleasePath `
                -RepoRoot $worktree `
                -ExpectedCommitSha $commitSha `
                -VscePath $realVscePath
            $paired.ExitCode | Should -Be 0 -Because $paired.Output

            $tamperedPath = Join-Path $artifacts 'tampered.vsix'
            Copy-Item -LiteralPath $stablePath -Destination $tamperedPath -Force
            $tamperedArchive = [System.IO.Compression.ZipFile]::Open(
                $tamperedPath,
                [System.IO.Compression.ZipArchiveMode]::Update
            )
            try {
                $readme = $tamperedArchive.GetEntry('extension/readme.md')
                $readmeText = Get-ZipEntryText -Entry $readme
                $readme.Delete()
                Add-ArchiveZipEntry `
                    -Archive $tamperedArchive `
                    -FullName 'extension/readme.md' `
                    -Bytes ([System.Text.UTF8Encoding]::new($false).GetBytes(
                            $readmeText + "`nGenerated-byte tamper.`n"
                        ))
            }
            finally {
                $tamperedArchive.Dispose()
            }

            $rejected = Invoke-ArchiveVerifierProcess `
                -VsixPath $tamperedPath `
                -RepoRoot $worktree `
                -ExpectedCommitSha $commitSha `
                -VscePath $realVscePath
            $rejected.ExitCode | Should -Not -Be 0
            $tamperedResult = Test-ExtensionArchiveMembership `
                -VsixPath $tamperedPath `
                -RepoRoot $worktree `
                -ExpectedCommitSha $commitSha `
                -VscePath $realVscePath
            $tamperedResult.IsValid | Should -BeFalse
            ($tamperedResult.Findings -join "`n") |
                Should -Match 'Archived README differs from freshly rendered vsce output'
        }
        finally {
            if (Test-Path -LiteralPath $artifacts) {
                Remove-Item -LiteralPath $artifacts -Recurse -Force
            }
            if (Test-Path -LiteralPath $worktree) {
                & git -C $script:RepositoryRoot worktree remove --force $worktree 2>$null |
                    Out-Null
                if (Test-Path -LiteralPath $worktree) {
                    Remove-Item -LiteralPath $worktree -Recurse -Force
                }
            }
        }
    }
}

Describe 'Get-ExpectedExtensionMembership fixture invariants' -Tag 'Unit' {
    BeforeEach {
        $script:InvariantFixture = New-ArchiveFixtureRepository `
            -Path (Join-Path $TestDrive "invariant-$([guid]::NewGuid().ToString('N'))")
    }

    It 'Rejects an unregistered focused plugin owner' {
        Set-ArchiveFixtureFile -Path (
            Join-Path $script:InvariantFixture.RepoRoot 'plugins/rogue/plugin.json'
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
            source = './plugins/secondary'
        }
        Set-ArchiveFixtureFile -Path $script:InvariantFixture.CatalogPath `
            -Value (($catalog | ConvertTo-Json -Depth 8) + "`n")
        Set-ArchiveFixtureFile -Path (
            Join-Path $script:InvariantFixture.RepoRoot 'plugins/secondary/plugin.json'
        ) -Value '{"name":"hve-secondary"}'
        $secondAgent = 'plugins/secondary/agents/fixture.agent.md'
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
