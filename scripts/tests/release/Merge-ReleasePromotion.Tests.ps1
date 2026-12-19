#Requires -Version 7.4
#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:RepositorySha = (& git -C $script:RepositoryRoot rev-parse HEAD).Trim()
    $script:MergeScript = Join-Path $script:RepositoryRoot 'scripts/release/Merge-ReleasePromotion.ps1'
    $script:SetVersionScript = Join-Path $script:RepositoryRoot 'scripts/release/Set-RepositoryVersion.ps1'
    $script:SyncScript = Join-Path $script:RepositoryRoot 'scripts/plugins/Sync-PluginManifest.ps1'
    $script:ParityScript = Join-Path $script:RepositoryRoot 'scripts/release/Assert-ReleasePromotionParity.ps1'

    . $script:MergeScript `
        -RepoRoot $script:RepositoryRoot `
        -SourceRef HEAD `
        -TargetConfig 'release-please-config.json' `
        -TargetManifest '.release-please-manifest.json'
    . $script:SetVersionScript -Version '0.0.0' -RepoRoot $script:RepositoryRoot
    . $script:SyncScript -RepoRoot $script:RepositoryRoot
    . $script:ParityScript `
        -RepoRoot $script:RepositoryRoot `
        -SourceSha $script:RepositorySha `
        -TargetConfig 'release-please-config.json' `
        -TargetManifest '.release-please-manifest.json' `
        -TargetVersion '3.2.2'

    Mock Write-Host {}

    function Invoke-FixtureGit {
        <#
        .SYNOPSIS
            Runs git in one fixture repository and returns its output.

        .DESCRIPTION
            Fails the fixture setup immediately when git reports an error.

        .PARAMETER Root
            Fixture repository root.

        .PARAMETER Argument
            Exact git argument list.

        .OUTPUTS
            [string] Combined standard output.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Root,

            [Parameter(Mandatory = $true)]
            [AllowEmptyCollection()]
            [string[]]$Argument
        )

        $output = & git -C $Root @Argument 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Fixture git $($Argument -join ' ') failed with exit code $LASTEXITCODE`: $(
                $output -join [Environment]::NewLine
            )"
        }
        return ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    }

    function Write-FixtureJson {
        <#
        .SYNOPSIS
            Writes one fixture JSON document.

        .DESCRIPTION
            Creates parent directories and emits deterministic UTF-8 JSON.

        .PARAMETER Root
            Fixture repository root.

        .PARAMETER Path
            Repository-relative path.

        .PARAMETER Value
            JSON-compatible value.

        .OUTPUTS
            None.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Root,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [object]$Value
        )

        $fullPath = Join-Path $Root $Path
        New-Item -ItemType Directory -Path (Split-Path $fullPath -Parent) -Force | Out-Null
        $json = ($Value | ConvertTo-Json -Depth 20) + "`n"
        Set-Content -LiteralPath $fullPath -Value $json -Encoding utf8NoBOM -NoNewline
    }

    function Get-FixtureFocusedDefinition {
        <#
        .SYNOPSIS
            Builds one focused plugin definition for the fixture.

        .DESCRIPTION
            Uses the requested membership generation to distinguish a rename
            with high or low content similarity.

        .PARAMETER Id
            Focused plugin source identifier.

        .PARAMETER Version
            Manifest version.

        .PARAMETER Consolidated
            Select post-consolidation metadata.

        .PARAMETER LowSimilarity
            Make the sdlc to delivery rename dissimilar.

        .PARAMETER Layout
            Focused plugin directory layout to write.

        .OUTPUTS
            [System.Collections.Specialized.OrderedDictionary] Definition.
        #>
        [CmdletBinding()]
        [OutputType([System.Collections.Specialized.OrderedDictionary])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Id,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Version,

            [Parameter(Mandatory = $false)]
            [switch]$Consolidated,

            [Parameter(Mandatory = $false)]
            [switch]$LowSimilarity
        )

        $description = switch ($Id) {
            'base' {
                if ($Consolidated) { 'Base plugin selected source' } else { 'Base plugin previous source' }
            }
            'sdlc' {
                if ($LowSimilarity) {
                    'Old delivery plugin ' + ('shared historical content ' * 1800)
                }
                else {
                    'Delivery plugin with shared behavior'
                }
            }
            'delivery' {
                if ($LowSimilarity) { 'Delivery plugin replacement' } else { 'Delivery plugin with shared behavior' }
            }
            'project-planning' { 'Retired project planning plugin' }
            'sdlc-azure-devops' { 'Retired Azure DevOps plugin' }
            'sdlc-git' { 'Retired Git plugin' }
            'sdlc-security' { 'Retired security plugin' }
            'planning' { 'Planning plugin' }
            'trust-and-safety' { 'Trust and safety plugin' }
            'experimentation' { 'Experimentation plugin' }
            default { "Focused plugin $Id" }
        }
        return [ordered]@{
            name        = "hve-$Id"
            description = $description
            version     = $Version
        }
    }

    function Set-FixtureFocusedSet {
        <#
        .SYNOPSIS
            Replaces fixture focused manifests and catalog ownership.

        .DESCRIPTION
            Writes exact focused manifest locators and removes every prior focused
            owner so consolidation membership is represented accurately.

        .PARAMETER Root
            Fixture repository root.

        .PARAMETER Id
            Focused plugin source identifiers in catalog order.

        .PARAMETER Version
            Manifest and catalog version.

        .PARAMETER Consolidated
            Select post-consolidation metadata.

        .PARAMETER LowSimilarity
            Make the delivery manifest replacement dissimilar.

        .OUTPUTS
            None.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Root,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string[]]$Id,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Version,

            [Parameter(Mandatory = $false)]
            [switch]$Consolidated,

            [Parameter(Mandatory = $false)]
            [switch]$LowSimilarity,

            [Parameter(Mandatory = $false)]
            [ValidateSet('Plugins', 'LegacyPlugins')]
            [string]$Layout = 'Plugins'
        )

        foreach ($pluginsRoot in @(
                (Join-Path $Root 'plugins')
                (Join-Path $Root '.github/plugins')
            )) {
            if (Test-Path -LiteralPath $pluginsRoot) {
                Remove-Item -LiteralPath $pluginsRoot -Recurse -Force
            }
        }
        $relativeRoot = if ($Layout -ceq 'LegacyPlugins') { '.github/plugins' } else { 'plugins' }

        $plugins = [System.Collections.Generic.List[System.Collections.IDictionary]]::new()
        $plugins.Add([ordered]@{
                name        = 'hve-core'
                source      = '.'
                description = 'Fixture root plugin'
                version     = $Version
            })
        foreach ($sourceId in $Id) {
            $definition = Get-FixtureFocusedDefinition `
                -Id $sourceId `
                -Version $Version `
                -Consolidated:$Consolidated `
                -LowSimilarity:$LowSimilarity
            Write-FixtureJson `
                -Root $Root `
                -Path "$relativeRoot/$sourceId/plugin.json" `
                -Value $definition
            if ($Consolidated -and $sourceId -ceq 'delivery' -and -not $LowSimilarity) {
                $manifestPath = Join-Path $Root "$relativeRoot/$sourceId/plugin.json"
                $manifestContent = Get-Content -LiteralPath $manifestPath -Raw
                Set-Content -LiteralPath $manifestPath `
                    -Value $manifestContent.Replace('"version":', '"version" :') `
                    -Encoding utf8NoBOM `
                    -NoNewline
            }
            $plugins.Add([ordered]@{
                    name        = $definition.name
                    source      = "./$relativeRoot/$sourceId"
                    description = $definition.description
                    version     = $Version
                })
        }
        $catalog = [ordered]@{
            name     = 'hve-core'
            metadata = [ordered]@{
                description = 'Fixture catalog'
                version     = $Version
            }
            owner    = [ordered]@{ name = 'Microsoft' }
            plugins  = @($plugins)
        }
        Write-FixtureJson `
            -Root $Root `
            -Path '.github/plugin/marketplace.json' `
            -Value $catalog
    }

    function Initialize-FixtureRepository {
        <#
        .SYNOPSIS
            Creates a real git repository reproducing plugin consolidation.

        .DESCRIPTION
            Commits the previous source, a version-only promotion head, and a
            divergent selected source with plugin membership changes.

        .PARAMETER Root
            New fixture repository path.

        .PARAMETER TargetConfig
            Channel release-please configuration path.

        .PARAMETER TargetManifest
            Channel release-please manifest path.

        .PARAMETER LowSimilarity
            Prevent Git from detecting the sdlc to delivery rename.

        .PARAMETER LegacyPreviousLayout
            Keep the promotion history on the retired .github/plugins layout.

        .OUTPUTS
            [pscustomobject] Commit identifiers and channel paths.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Root,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$TargetConfig,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$TargetManifest,

            [Parameter(Mandatory = $false)]
            [switch]$LowSimilarity,

            [Parameter(Mandatory = $false)]
            [switch]$LegacyPreviousLayout
        )

        New-Item -ItemType Directory -Path $Root -Force | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('init', '--quiet', '--initial-branch', 'main') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('config', 'user.name', 'Promotion Test') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('config', 'user.email', 'promotion@example.invalid') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('config', 'commit.gpgsign', 'false') | Out-Null

        Write-FixtureJson -Root $Root -Path 'package.json' -Value ([ordered]@{
                name    = 'fixture'
                version = '3.2.2'
                private = $true
            })
        Write-FixtureJson -Root $Root -Path 'package-lock.json' -Value ([ordered]@{
                name            = 'fixture'
                version         = '3.2.2'
                lockfileVersion = 3
                packages        = [ordered]@{
                    '' = [ordered]@{
                        name    = 'fixture'
                        version = '3.2.2'
                    }
                }
            })
        Write-FixtureJson -Root $Root -Path 'extension/templates/package.template.json' -Value ([ordered]@{
                name    = 'fixture'
                version = '3.2.2'
            })
        Write-FixtureJson -Root $Root -Path 'plugin.json' -Value ([ordered]@{
                name        = 'hve-core'
                description = 'Fixture root plugin'
                version     = '3.2.2'
                agents      = @()
                commands    = @()
                rules       = @()
                skills      = @()
            })
        Write-FixtureJson -Root $Root -Path $TargetConfig -Value ([ordered]@{
                packages = [ordered]@{
                    '.' = [ordered]@{
                        'bootstrap-sha' = '0000000000000000000000000000000000000000'
                        'release-as'    = '3.3.101'
                    }
                }
            })
        Write-FixtureJson -Root $Root -Path $TargetManifest -Value ([ordered]@{
                '.' = '3.3.101'
            })
        $rootFiles = [ordered]@{
            'CHANGELOG.md' = "# Fixture changelog`n"
            'README.md'    = "# Fixture repository`n"
            'LICENSE'      = "MIT`n"
        }
        foreach ($file in $rootFiles.GetEnumerator()) {
            $fullPath = Join-Path $Root $file.Key
            Set-Content -LiteralPath $fullPath -Value $file.Value -Encoding utf8NoBOM -NoNewline
        }

        $previousIds = @(
            'base'
            'sdlc'
            'project-planning'
            'sdlc-azure-devops'
            'sdlc-git'
            'sdlc-security'
            'experimentation'
        )
        Set-FixtureFocusedSet `
            -Root $Root `
            -Id $previousIds `
            -Version '3.2.2' `
            -LowSimilarity:$LowSimilarity `
            -Layout $(if ($LegacyPreviousLayout) { 'LegacyPlugins' } else { 'Plugins' })
        Invoke-FixtureGit -Root $Root -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('commit', '--quiet', '-m', 'previous source') | Out-Null
        $previousSha = (Invoke-FixtureGit -Root $Root -Argument @('rev-parse', 'HEAD')).Trim()

        Invoke-FixtureGit -Root $Root -Argument @('checkout', '--quiet', '-b', 'promotion') | Out-Null
        Set-RepositoryVersion -RepoRoot $Root -Version '3.3.101' | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('commit', '--quiet', '-m', 'normalize promotion version') | Out-Null
        $promotionSha = (Invoke-FixtureGit -Root $Root -Argument @('rev-parse', 'HEAD')).Trim()

        Invoke-FixtureGit -Root $Root -Argument @(
            'checkout'
            '--quiet'
            '-b'
            'source'
            $previousSha
        ) | Out-Null
        $sourceIds = @(
            'base'
            'delivery'
            'planning'
            'trust-and-safety'
            'experimentation'
        )
        Set-FixtureFocusedSet `
            -Root $Root `
            -Id $sourceIds `
            -Version '3.2.2' `
            -Consolidated `
            -LowSimilarity:$LowSimilarity
        Invoke-FixtureGit -Root $Root -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $Root -Argument @('commit', '--quiet', '-m', 'consolidate focused plugins') | Out-Null
        $sourceSha = (Invoke-FixtureGit -Root $Root -Argument @('rev-parse', 'HEAD')).Trim()
        $renameSummary = Invoke-FixtureGit -Root $Root -Argument @(
            'diff'
            '--summary'
            '-M'
            $previousSha
            $sourceSha
            '--'
            '.github/plugins'
            'plugins'
        )

        Invoke-FixtureGit -Root $Root -Argument @('checkout', '--quiet', 'promotion') | Out-Null
        return [pscustomobject]@{
            RepoRoot       = $Root
            PreviousSha    = $previousSha
            PromotionSha   = $promotionSha
            SourceSha      = $sourceSha
            TargetConfig   = $TargetConfig
            TargetManifest = $TargetManifest
            TargetVersion  = '3.3.101'
            PreviousIds    = $previousIds
            SourceIds      = $sourceIds
            RenameDetected = $renameSummary -cmatch 'rename .*sdlc.*=>.*delivery'
        }
    }

    function Set-FixtureManifestDescription {
        <#
        .SYNOPSIS
            Changes a focused fixture manifest description.

        .DESCRIPTION
            Preserves other fields for a single-purpose conflict setup.

        .PARAMETER Root
            Fixture repository root.

        .PARAMETER Path
            Focused manifest path.

        .PARAMETER Description
            Replacement description.

        .OUTPUTS
            None.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Root,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$Description
        )

        $fullPath = Join-Path $Root $Path
        $manifest = Get-Content -LiteralPath $fullPath -Raw |
            ConvertFrom-Json -AsHashtable -NoEnumerate
        $manifest['description'] = $Description
        Write-FixtureJson -Root $Root -Path $Path -Value $manifest
    }

    function Complete-FixturePromotion {
        <#
        .SYNOPSIS
            Runs the source merge and production normalization sequence.

        .DESCRIPTION
            Restores selected-source shared files, writes the target version,
            synchronizes plugin manifests, checks synchronization, and verifies
            promotion parity.

        .PARAMETER Fixture
            Fixture metadata.

        .OUTPUTS
            [pscustomobject] Merge and parity results.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [pscustomobject]$Fixture
        )

        $expectedHead = (Invoke-FixtureGit `
                -Root $Fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        $merge = Invoke-ReleasePromotionMerge `
            -RepoRoot $Fixture.RepoRoot `
            -SourceRef $Fixture.SourceSha `
            -MergeKind Source `
            -TargetConfig $Fixture.TargetConfig `
            -TargetManifest $Fixture.TargetManifest `
            -ExpectedHeadSha $expectedHead
        Invoke-FixtureGit -Root $Fixture.RepoRoot -Argument @(
            'checkout'
            $Fixture.SourceSha
            '--'
            'package.json'
            'package-lock.json'
            'extension/templates/package.template.json'
            'plugin.json'
            '.github/plugin/marketplace.json'
        ) | Out-Null
        Set-RepositoryVersion `
            -RepoRoot $Fixture.RepoRoot `
            -Version $Fixture.TargetVersion | Out-Null
        $sync = Invoke-PluginManifestSync -RepoRoot $Fixture.RepoRoot
        if ($sync.Violations.Count -gt 0) {
            throw "Fixture plugin sync failed: $($sync.Violations -join ', ')"
        }
        $check = Invoke-PluginManifestSync -RepoRoot $Fixture.RepoRoot -Check
        if ($check.Violations.Count -gt 0) {
            throw "Fixture plugin check failed: $($check.Violations -join ', ')"
        }
        $parity = Assert-ReleasePromotionParity `
            -RepoRoot $Fixture.RepoRoot `
            -SourceSha $Fixture.SourceSha `
            -TargetConfig $Fixture.TargetConfig `
            -TargetManifest $Fixture.TargetManifest `
            -TargetVersion $Fixture.TargetVersion
        return [pscustomobject]@{ Merge = $merge; Parity = $parity }
    }

    function Assert-FixtureMergeAborted {
        <#
        .SYNOPSIS
            Verifies a rejected fixture merge leaves no merge state or changes.

        .DESCRIPTION
            Captures the current head and requires the throwing merge to preserve
            the clean pre-merge repository.

        .PARAMETER Fixture
            Fixture metadata.

        .PARAMETER ExpectedError
            Wildcard expected in the thrown error.

        .OUTPUTS
            None.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [pscustomobject]$Fixture,

            [Parameter(Mandatory = $true)]
            [ValidateNotNullOrEmpty()]
            [string]$ExpectedError
        )

        $head = (Invoke-FixtureGit `
                -Root $Fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        {
            Invoke-ReleasePromotionMerge `
                -RepoRoot $Fixture.RepoRoot `
                -SourceRef $Fixture.SourceSha `
                -MergeKind Source `
                -TargetConfig $Fixture.TargetConfig `
                -TargetManifest $Fixture.TargetManifest `
                -ExpectedHeadSha $head
        } | Should -Throw $ExpectedError
        (Invoke-FixtureGit `
                -Root $Fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim() | Should -BeExactly $head
        & git -C $fixture.RepoRoot rev-parse -q --verify MERGE_HEAD 2>$null | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        [string](Invoke-FixtureGit `
                -Root $Fixture.RepoRoot `
                -Argument @('status', '--porcelain')) | Should -BeNullOrEmpty
    }
}

Describe 'Test-JsonEqualWithoutVersion' -Tag 'Unit' {
    It 'Ignores only the exact top-level version' {
        $baseline = @'
{
  "name": "fixture",
  "version": "1.2.3",
  "nested": { "enabled": true, "value": null },
  "items": [1, "two", false]
}
'@
        $candidate = @'
{
  "items": [1, "two", false],
  "version": "9.8.7",
  "nested": { "value": null, "enabled": true },
  "name": "fixture"
}
'@

        Test-JsonEqualWithoutVersion `
            -BaselineContent $baseline `
            -CandidateContent $candidate | Should -BeTrue
    }

    It 'Accepts a main -dev version against a release version in either direction' -ForEach @(
        @{ Baseline = '{"version":"4.1.0-dev","name":"fixture"}'; Candidate = '{"version":"4.1.0","name":"fixture"}' }
        @{ Baseline = '{"version":"4.0.0","name":"fixture"}'; Candidate = '{"version":"4.1.0-dev","name":"fixture"}' }
    ) {
        Test-JsonEqualWithoutVersion `
            -BaselineContent $Baseline `
            -CandidateContent $Candidate | Should -BeTrue
    }

    It 'Rejects prerelease suffixes other than -dev' -ForEach @(
        @{ Candidate = '{"version":"4.1.0-dev.3","name":"fixture"}' }
        @{ Candidate = '{"version":"4.1.0-beta","name":"fixture"}' }
        @{ Candidate = '{"version":"4.1.0-DEV","name":"fixture"}' }
    ) {
        Test-JsonEqualWithoutVersion `
            -BaselineContent '{"version":"4.0.0","name":"fixture"}' `
            -CandidateContent $Candidate | Should -BeFalse
    }

    It 'Rejects malformed, non-object, missing, and invalid versions' -ForEach @(
        @{ Baseline = '{'; Candidate = '{}' }
        @{ Baseline = '[]'; Candidate = '[]' }
        @{ Baseline = '{"name":"fixture"}'; Candidate = '{"name":"fixture","version":"1.0.0"}' }
        @{ Baseline = '{"version":"1.0"}'; Candidate = '{"version":"1.0.0"}' }
        @{ Baseline = '{"version":1}'; Candidate = '{"version":"1.0.0"}' }
        @{
            Baseline = '{"version":"1.0.0","name":"fixture"}'
            Candidate = '{"ver\u00adsion":"1.0.1","name":"fixture"}'
        }
        @{
            Baseline = '{"version":"1.0.0","name":"fixture"}'
            Candidate = '{"version":"1.0.1","name":"fixture",}'
        }
        @{
            Baseline = '{"version":"1.0.0","name":"fixture"}'
            Candidate = '{"version":"1.0.1","name":"fixture"/* comment */}'
        }
    ) {
        Test-JsonEqualWithoutVersion `
            -BaselineContent $Baseline `
            -CandidateContent $Candidate | Should -BeFalse
    }

    It 'Rejects non-version value changes' -ForEach @(
        @{ Candidate = '{"version":"1.0.1","name":"Fixture"}' }
        @{ Candidate = '{"version":"1.0.1","name":"fixture","items":[2,1]}' }
        @{ Candidate = '{"version":"1.0.1","name":"fixture","items":[1.0,2]}' }
        @{ Candidate = '{"version":"1.0.1","name":"fixture","extra":null}' }
    ) {
        $baseline = '{"version":"1.0.0","name":"fixture","items":[1,2]}'
        Test-JsonEqualWithoutVersion `
            -BaselineContent $baseline `
            -CandidateContent $Candidate | Should -BeFalse
    }
}

Describe 'Get-CatalogFocusedManifestPaths' -Tag 'Unit' {
    It 'Returns exact normalized focused manifests in ordinal order and skips root' {
        $catalog = @'
{
  "plugins": [
    { "source": "." },
    { "source": "./plugins/zeta" },
    { "source": "plugins/alpha/" }
  ]
}
'@

        [string[]]$paths = Get-CatalogFocusedManifestPaths `
            -CatalogJsonContent $catalog
        $paths | Should -Be @(
            'plugins/alpha/plugin.json'
            'plugins/zeta/plugin.json'
        )
    }

    It 'Returns legacy focused manifests only when explicitly allowed' {
        $catalog = '{"plugins":[{"source":"."},{"source":"./.github/plugins/legacy"}]}'

        { Get-CatalogFocusedManifestPaths -CatalogJsonContent $catalog } |
            Should -Throw
        @(Get-CatalogFocusedManifestPaths -CatalogJsonContent $catalog -AllowLegacy) |
            Should -Be @('.github/plugins/legacy/plugin.json')
    }

    It 'Returns an empty array for a root-only catalog' {
        $paths = Get-CatalogFocusedManifestPaths `
            -CatalogJsonContent '{"plugins":[{"source":"."}]}'
        @($paths) | Should -HaveCount 0
    }

    It 'Rejects invalid plugin locator shapes and paths' -ForEach @(
        @{ Catalog = '{"plugins":[]}' }
        @{ Catalog = '{"plugins":[42]}' }
        @{ Catalog = '{"plugins":[{"source":""}]}' }
        @{ Catalog = '{"plugins":[{"source":"../outside"}]}' }
        @{ Catalog = '{"plugins":[{"source":"/absolute"}]}' }
        @{ Catalog = '{"plugins":[{"source":"plugins\\base"}]}' }
        @{ Catalog = '{"plugins":[{"source":"plugins/base"},{"source":"./plugins/base"}]}' }
        @{ Catalog = '{"plugins":[{"source":".github/plugins/base"}]}' }
    ) {
        { Get-CatalogFocusedManifestPaths -CatalogJsonContent $Catalog } |
            Should -Throw
    }
}

Describe 'Full source ownership consolidation' -Tag 'Unit' {
    It 'Reconciles detected rename conflicts on the PreRelease channel' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'prerelease-high') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
        $fixture.RenameDetected | Should -BeTrue

        $result = Complete-FixturePromotion -Fixture $fixture
        $result.Merge.Merged | Should -BeTrue
        $result.Merge.ReconciledManifests |
            Should -Contain 'plugins/delivery/plugin.json'
        foreach ($path in @(
                'plugins/sdlc/plugin.json'
                'plugins/project-planning/plugin.json'
                'plugins/sdlc-azure-devops/plugin.json'
                'plugins/sdlc-git/plugin.json'
                'plugins/sdlc-security/plugin.json'
            )) {
            Test-Path -LiteralPath (Join-Path $fixture.RepoRoot $path) | Should -BeFalse
        }
        foreach ($id in $fixture.SourceIds) {
            $path = "plugins/$id/plugin.json"
            $source = Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
                'show'
                "$($fixture.SourceSha):$path"
            )
            $working = Get-Content -LiteralPath (Join-Path $fixture.RepoRoot $path) -Raw
            Test-JsonEqualWithoutVersion `
                -BaselineContent $source `
                -CandidateContent $working | Should -BeTrue
            (ConvertFrom-Json -InputObject $working).version |
                Should -BeExactly $fixture.TargetVersion
        }
        $result.Parity.FocusedManifestCount | Should -Be $fixture.SourceIds.Count
    }

    It 'Reconciles low similarity modify-delete and add ownership on Stable' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'stable-low') `
            -TargetConfig 'release-please-config.json' `
            -TargetManifest '.release-please-manifest.json' `
            -LowSimilarity
        $fixture.RenameDetected | Should -BeFalse

        $result = Complete-FixturePromotion -Fixture $fixture
        $result.Merge.RemovedManifests |
            Should -Contain 'plugins/sdlc/plugin.json'
        Test-Path -LiteralPath (Join-Path $fixture.RepoRoot 'plugins/delivery/plugin.json') |
            Should -BeTrue
        $result.Parity.SourceSha | Should -BeExactly $fixture.SourceSha
    }

    It 'Removes legacy focused manifests when the selected source uses root plugins' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'legacy-layout-transition') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json' `
            -LowSimilarity `
            -LegacyPreviousLayout

        $result = Complete-FixturePromotion -Fixture $fixture

        $result.Merge.Merged | Should -BeTrue
        foreach ($id in $fixture.PreviousIds) {
            Test-Path -LiteralPath (
                Join-Path $fixture.RepoRoot ".github/plugins/$id/plugin.json"
            ) | Should -BeFalse
        }
        foreach ($id in $fixture.SourceIds) {
            Test-Path -LiteralPath (
                Join-Path $fixture.RepoRoot "plugins/$id/plugin.json"
            ) | Should -BeTrue
        }
        $result.Parity.FocusedManifestCount | Should -Be $fixture.SourceIds.Count
    }

    It 'Refreshes an existing flat promotion across a high-similarity legacy owner rename' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'base-then-source-refresh') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json' `
            -LegacyPreviousLayout
        $fixture.RenameDetected | Should -BeTrue
        $null = Complete-FixturePromotion -Fixture $fixture
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'flat normalized promotion'
        ) | Out-Null

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            '--quiet'
            'main'
        ) | Out-Null
        Set-RepositoryVersion `
            -RepoRoot $fixture.RepoRoot `
            -Version '3.3.102' | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'refresh legacy release base'
        ) | Out-Null
        $baseSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            '--quiet'
            'source'
        ) | Out-Null
        Set-Content -LiteralPath (Join-Path $fixture.RepoRoot 'README.md') `
            -Value '# Refreshed selected source' `
            -Encoding utf8NoBOM
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'refresh selected source'
        ) | Out-Null
        $sourceSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            '--quiet'
            'promotion'
        ) | Out-Null
        $baseHead = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        $baseMerge = Invoke-ReleasePromotionMerge `
            -RepoRoot $fixture.RepoRoot `
            -SourceRef $baseSha `
            -MergeKind Base `
            -TargetConfig $fixture.TargetConfig `
            -TargetManifest $fixture.TargetManifest `
            -ExpectedHeadSha $baseHead

        $baseMerge.Merged | Should -BeTrue
        Test-Path -LiteralPath (
            Join-Path $fixture.RepoRoot 'plugins/base/plugin.json'
        ) | Should -BeTrue
        Test-Path -LiteralPath (
            Join-Path $fixture.RepoRoot '.github/plugins/base/plugin.json'
        ) | Should -BeFalse
        (Get-Content -LiteralPath (
                Join-Path $fixture.RepoRoot 'plugins/base/plugin.json'
            ) -Raw | ConvertFrom-Json).version | Should -BeExactly $fixture.TargetVersion
        Test-Path -LiteralPath (
            Join-Path $fixture.RepoRoot 'plugins/delivery/plugin.json'
        ) | Should -BeTrue
        Test-Path -LiteralPath (
            Join-Path $fixture.RepoRoot '.github/plugins/sdlc/plugin.json'
        ) | Should -BeFalse
        (Get-Content -LiteralPath (
                Join-Path $fixture.RepoRoot 'plugins/delivery/plugin.json'
            ) -Raw | ConvertFrom-Json).version | Should -BeExactly $fixture.TargetVersion

        $sourceHead = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        $sourceMerge = Invoke-ReleasePromotionMerge `
            -RepoRoot $fixture.RepoRoot `
            -SourceRef $sourceSha `
            -MergeKind Source `
            -TargetConfig $fixture.TargetConfig `
            -TargetManifest $fixture.TargetManifest `
            -ExpectedHeadSha $sourceHead
        $sourceMerge.Merged | Should -BeTrue

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            $sourceSha
            '--'
            'package.json'
            'package-lock.json'
            'extension/templates/package.template.json'
            'plugin.json'
            '.github/plugin/marketplace.json'
        ) | Out-Null
        Set-RepositoryVersion `
            -RepoRoot $fixture.RepoRoot `
            -Version $fixture.TargetVersion | Out-Null
        $sync = Invoke-PluginManifestSync -RepoRoot $fixture.RepoRoot
        $sync.Violations | Should -HaveCount 0
        $parity = Assert-ReleasePromotionParity `
            -RepoRoot $fixture.RepoRoot `
            -SourceSha $sourceSha `
            -TargetConfig $fixture.TargetConfig `
            -TargetManifest $fixture.TargetManifest `
            -TargetVersion $fixture.TargetVersion

        $parity.SourceSha | Should -BeExactly $sourceSha
        Get-Content -LiteralPath (
            Join-Path $fixture.RepoRoot 'README.md'
        ) -Raw | Should -Be "# Refreshed selected source`n"
    }

    It 'Rejects non-version content on an incoming high-similarity legacy owner rename' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'base-then-source-content-reject') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json' `
            -LegacyPreviousLayout
        $fixture.RenameDetected | Should -BeTrue
        $null = Complete-FixturePromotion -Fixture $fixture
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'flat normalized promotion'
        ) | Out-Null

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            '--quiet'
            'main'
        ) | Out-Null
        Set-RepositoryVersion `
            -RepoRoot $fixture.RepoRoot `
            -Version '3.3.102' | Out-Null
        Set-FixtureManifestDescription `
            -Root $fixture.RepoRoot `
            -Path '.github/plugins/sdlc/plugin.json' `
            -Description 'Unauthorized incoming content'
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'change legacy owner content'
        ) | Out-Null
        $baseSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'checkout'
            '--quiet'
            'promotion'
        ) | Out-Null
        $baseHead = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        {
            Invoke-ReleasePromotionMerge `
                -RepoRoot $fixture.RepoRoot `
                -SourceRef $baseSha `
                -MergeKind Base `
                -TargetConfig $fixture.TargetConfig `
                -TargetManifest $fixture.TargetManifest `
                -ExpectedHeadSha $baseHead
        } | Should -Throw '*base-branch content conflict*'

        (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim() | Should -BeExactly $baseHead
        [string](Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('status', '--porcelain')) | Should -BeNullOrEmpty
    }
}

Describe 'Focused and non-release conflict rejection' -Tag 'Unit' {
    It 'Rejects a promotion content edit on <Path>' -ForEach @(
        @{ Path = 'plugins/base/plugin.json' }
        @{ Path = 'plugins/project-planning/plugin.json' }
    ) {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive ("content-" + (Split-Path $Path -Parent).Replace('/', '-'))) `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
        Set-FixtureManifestDescription `
            -Root $fixture.RepoRoot `
            -Path $Path `
            -Description 'Promotion-only content'
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'unauthorized focused content'
        ) | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*focused manifest*'
    }

    It 'Rejects a true README conflict outside owned paths' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'non-release-conflict') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
        Set-Content -LiteralPath (Join-Path $fixture.RepoRoot 'README.md') `
            -Value 'Promotion README change' -Encoding utf8NoBOM
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', 'README.md') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'promotion README'
        ) | Out-Null

        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'source') | Out-Null
        Set-Content -LiteralPath (Join-Path $fixture.RepoRoot 'README.md') `
            -Value 'Selected README change' -Encoding utf8NoBOM
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', 'README.md') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'selected README'
        ) | Out-Null
        $fixture.SourceSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'promotion') | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*outside exact release-owned*'
    }
}

Describe 'Source ownership and history rejection' -Tag 'Unit' {
    BeforeEach {
        $script:OwnershipFixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive "ownership-$([guid]::NewGuid())") `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
    }

    It 'Rejects a selected-source manifest with an unknown owner' {
        $fixture = $script:OwnershipFixture
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'source') | Out-Null
        Write-FixtureJson `
            -Root $fixture.RepoRoot `
            -Path 'plugins/rogue/plugin.json' `
            -Value ([ordered]@{
                name        = 'rogue'
                description = 'Unowned plugin'
                version     = '3.2.2'
            })
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'unowned manifest'
        ) | Out-Null
        $fixture.SourceSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'promotion') | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*Selected source focused tree and catalog*'
    }

    It 'Rejects a retired manifest retained by the selected catalog' {
        $fixture = $script:OwnershipFixture
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'source') | Out-Null
        $catalogPath = Join-Path $fixture.RepoRoot '.github/plugin/marketplace.json'
        $catalog = Get-Content -LiteralPath $catalogPath -Raw |
            ConvertFrom-Json -AsHashtable -NoEnumerate
        $definition = Get-FixtureFocusedDefinition `
            -Id 'project-planning' `
            -Version '3.2.2'
        $catalog.plugins = @($catalog.plugins) + @([ordered]@{
                name        = $definition.name
                source      = './plugins/project-planning'
                description = $definition.description
                version     = '3.2.2'
            })
        Write-FixtureJson `
            -Root $fixture.RepoRoot `
            -Path '.github/plugin/marketplace.json' `
            -Value $catalog
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'stale catalog owner'
        ) | Out-Null
        $fixture.SourceSha = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('checkout', '--quiet', 'promotion') | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*Selected source focused tree and catalog*'
    }

    It 'Rejects an extra focused manifest added by the promotion head' {
        $fixture = $script:OwnershipFixture
        Write-FixtureJson `
            -Root $fixture.RepoRoot `
            -Path 'plugins/head-only/plugin.json' `
            -Value ([ordered]@{
                name        = 'head-only'
                description = 'Promotion-only plugin'
                version     = '3.3.101'
            })
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'promotion-only manifest'
        ) | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*Promotion head and previous source focused trees*'
    }

    It 'Rejects an expected head that no longer matches HEAD' {
        $fixture = $script:OwnershipFixture
        $moved = '0000000000000000000000000000000000000000'
        {
            Invoke-ReleasePromotionMerge `
                -RepoRoot $fixture.RepoRoot `
                -SourceRef $fixture.SourceSha `
                -MergeKind Source `
                -TargetConfig $fixture.TargetConfig `
                -TargetManifest $fixture.TargetManifest `
                -ExpectedHeadSha $moved
        } | Should -Throw '*Promotion head moved*'
        [string](Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('status', '--porcelain')) | Should -BeNullOrEmpty
    }

    It 'Rejects an unauthorized non-release commit on the promotion head' {
        $fixture = $script:OwnershipFixture
        Set-Content -LiteralPath (Join-Path $fixture.RepoRoot 'README.md') `
            -Value 'Unauthorized promotion edit' -Encoding utf8NoBOM
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', 'README.md') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'unauthorized non-release edit'
        ) | Out-Null

        Assert-FixtureMergeAborted `
            -Fixture $fixture `
            -ExpectedError '*unauthorized edits or moved history*'
    }
}

Describe 'Repeated source merge replay' -Tag 'Unit' {
    It 'Becomes an idempotent no-op after the normalized promotion commit' {
        $fixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive 'replay') `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
        $null = Complete-FixturePromotion -Fixture $fixture
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @('add', '--all') | Out-Null
        Invoke-FixtureGit -Root $fixture.RepoRoot -Argument @(
            'commit'
            '--quiet'
            '-m'
            'normalized promotion'
        ) | Out-Null
        $head = (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim()

        $replay = Invoke-ReleasePromotionMerge `
            -RepoRoot $fixture.RepoRoot `
            -SourceRef $fixture.SourceSha `
            -MergeKind Source `
            -TargetConfig $fixture.TargetConfig `
            -TargetManifest $fixture.TargetManifest `
            -ExpectedHeadSha $head
        Set-RepositoryVersion `
            -RepoRoot $fixture.RepoRoot `
            -Version $fixture.TargetVersion | Out-Null
        (Invoke-PluginManifestSync -RepoRoot $fixture.RepoRoot).Changed | Should -BeFalse
        Assert-ReleasePromotionParity `
            -RepoRoot $fixture.RepoRoot `
            -SourceSha $fixture.SourceSha `
            -TargetConfig $fixture.TargetConfig `
            -TargetManifest $fixture.TargetManifest `
            -TargetVersion $fixture.TargetVersion | Out-Null

        $replay.AlreadyUpToDate | Should -BeTrue
        (Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('rev-parse', 'HEAD')).Trim() | Should -BeExactly $head
        [string](Invoke-FixtureGit `
                -Root $fixture.RepoRoot `
                -Argument @('status', '--porcelain')) | Should -BeNullOrEmpty
    }
}

Describe 'Assert-ReleasePromotionParity rejection' -Tag 'Unit' {
    BeforeEach {
        $script:ParityFixture = Initialize-FixtureRepository `
            -Root (Join-Path $TestDrive "parity-$([guid]::NewGuid())") `
            -TargetConfig 'release-please-prerelease-config.json' `
            -TargetManifest '.release-please-prerelease-manifest.json'
        $null = Complete-FixturePromotion -Fixture $script:ParityFixture
    }

    It 'Rejects an untracked file' {
        Set-Content -LiteralPath (Join-Path $script:ParityFixture.RepoRoot 'untracked.txt') `
            -Value 'untracked' -Encoding utf8NoBOM
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*untracked files*'
    }

    It 'Rejects a non-release tracked file difference' {
        Set-Content -LiteralPath (Join-Path $script:ParityFixture.RepoRoot 'README.md') `
            -Value 'Changed README' -Encoding utf8NoBOM
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*outside exact owned paths*'
    }

    It 'Rejects a lingering retired manifest' {
        Write-FixtureJson `
            -Root $script:ParityFixture.RepoRoot `
            -Path 'plugins/project-planning/plugin.json' `
            -Value (Get-FixtureFocusedDefinition `
                -Id 'project-planning' `
                -Version $script:ParityFixture.TargetVersion)
        Invoke-FixtureGit -Root $script:ParityFixture.RepoRoot -Argument @('add', '--all') | Out-Null
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*focused manifest*'
    }

    It 'Rejects a stale legacy focused manifest absent from the selected source' {
        Write-FixtureJson `
            -Root $script:ParityFixture.RepoRoot `
            -Path '.github/plugins/base/plugin.json' `
            -Value (Get-FixtureFocusedDefinition `
                -Id 'base' `
                -Version $script:ParityFixture.TargetVersion)
        Invoke-FixtureGit -Root $script:ParityFixture.RepoRoot -Argument @('add', '--all') | Out-Null
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*focused manifest*'
    }

    It 'Rejects a mismatched lockfile root package version' {
        $path = Join-Path $script:ParityFixture.RepoRoot 'package-lock.json'
        $lock = Get-Content -LiteralPath $path -Raw |
            ConvertFrom-Json -AsHashtable -NoEnumerate
        $lock.packages[''].version = '9.9.9'
        Set-Content -LiteralPath $path `
            -Value (($lock | ConvertTo-Json -Depth 20) + "`n") `
            -Encoding utf8NoBOM `
            -NoNewline
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*packages`["`"]`.version*'
    }

    It 'Rejects a focused manifest difference beyond version' {
        Set-FixtureManifestDescription `
            -Root $script:ParityFixture.RepoRoot `
            -Path 'plugins/base/plugin.json' `
            -Description 'Parity drift'
        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*beyond top-level version*'
    }

    It 'Rejects a focused manifest mode change' {
        Invoke-FixtureGit -Root $script:ParityFixture.RepoRoot -Argument @(
            'update-index'
            '--chmod=+x'
            'plugins/base/plugin.json'
        ) | Out-Null

        {
            Assert-ReleasePromotionParity `
                -RepoRoot $script:ParityFixture.RepoRoot `
                -SourceSha $script:ParityFixture.SourceSha `
                -TargetConfig $script:ParityFixture.TargetConfig `
                -TargetManifest $script:ParityFixture.TargetManifest `
                -TargetVersion $script:ParityFixture.TargetVersion
        } | Should -Throw '*Focused manifest index mode differs from selected source*'
    }
}
