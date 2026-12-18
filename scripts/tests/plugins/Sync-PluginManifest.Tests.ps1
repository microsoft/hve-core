#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../plugins/Sync-PluginManifest.ps1')
    Mock Write-Host {}

    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path

    function New-SkillFile {
        param(
            [string]$Path,
            [string]$Name,
            [string]$License
        )

        New-Item -ItemType Directory -Path (Split-Path $Path -Parent) -Force | Out-Null
        $frontmatter = @('---', "name: $Name", "description: $Name skill.")
        if ($License) {
            $frontmatter += "license: $License"
        }
        $frontmatter += @('metadata:', '  license: MIT', '---', '', "# $Name")
        Set-Content -LiteralPath $Path -Value ($frontmatter -join "`n") -Encoding UTF8
    }

    function New-PluginFixture {
        <#
        .SYNOPSIS
            Builds a git-tracked fixture repository with an optional focused manifest.
        #>
        param(
            [string]$Root,
            [string]$Version = '1.2.3',
            [switch]$WithFocusedPlugin
        )

        $plugins = Join-Path $Root 'plugins'
        foreach ($relative in @(
                'alpha/agents/one.agent.md',
                'alpha/agents/two.agent.md',
                'alpha/prompts/one.prompt.md',
                'beta/instructions/one.instructions.md',
                'alpha/agents/notes.md'
            )) {
            $path = Join-Path $plugins $relative
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value "content for $relative" -Encoding UTF8
        }

        New-SkillFile -Path (Join-Path $plugins 'alpha/skills/open-skill/SKILL.md') -Name 'open-skill' -License 'MIT'
        New-SkillFile -Path (Join-Path $plugins 'alpha/skills/unlicensed-skill/SKILL.md') -Name 'unlicensed-skill'
        New-SkillFile -Path (Join-Path $plugins 'beta/skills/noncommercial-skill/SKILL.md') -Name 'noncommercial-skill' -License 'CC-BY-NC-SA-4.0'

        $github = Join-Path $Root '.github'
        foreach ($relative in @(
                'agents/root-only.agent.md',
                'prompts/root-only.prompt.md',
                'instructions/root-only.instructions.md'
            )) {
            $path = Join-Path $github $relative
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value "content for $relative" -Encoding UTF8
        }
        New-SkillFile -Path (Join-Path $github 'skills/root-only/SKILL.md') -Name 'root-only' -License 'MIT'

        Set-Content -LiteralPath (Join-Path $Root 'package.json') `
            -Value ("{`n  `"name`": `"fixture`",`n  `"version`": `"$Version`"`n}`n") -Encoding UTF8
        Set-Content -LiteralPath (Join-Path $Root 'README.md') -Value "# Fixture`n" -Encoding UTF8 -NoNewline
        Set-Content -LiteralPath (Join-Path $Root 'LICENSE') -Value "MIT`n" -Encoding UTF8 -NoNewline

        $manifest = [ordered]@{
            name        = 'hve-core'
            description = 'Fixture plugin'
            version     = $Version
            author      = [ordered]@{ name = 'Microsoft'; url = 'https://www.microsoft.com' }
            homepage    = 'https://github.com/microsoft/hve-core'
            repository  = 'https://github.com/microsoft/hve-core'
            license     = 'MIT'
            keywords    = @('hve', 'agents')
            agents      = @()
            commands    = @()
            rules       = @()
            skills      = @()
        }
        Set-Content -LiteralPath (Join-Path $Root 'plugin.json') `
            -Value (ConvertTo-PluginManifestJson -Manifest $manifest) -Encoding UTF8 -NoNewline

        $catalogPath = Join-Path $github 'plugin/marketplace.json'
        New-Item -ItemType Directory -Path (Split-Path $catalogPath -Parent) -Force | Out-Null
        $catalog = [ordered]@{
            name     = 'hve-core'
            metadata = [ordered]@{ description = 'HVE Core'; version = $Version }
            owner    = [ordered]@{ name = 'Microsoft' }
            plugins  = @(
                [ordered]@{
                    name        = 'hve-core'
                    source      = '.'
                    description = 'Fixture plugin'
                    version     = $Version
                    author      = [ordered]@{ name = 'Microsoft'; url = 'https://www.microsoft.com' }
                    homepage    = 'https://github.com/microsoft/hve-core'
                    repository  = 'https://github.com/microsoft/hve-core'
                    license     = 'MIT'
                    keywords    = @('hve', 'agents')
                }
            )
        }
        if ($WithFocusedPlugin) {
            $metadata = [ordered]@{ name = 'focus'; description = 'Focused plugin'; version = $Version }
            $source = 'plugins/alpha'
            Set-Content -LiteralPath (Join-Path $Root $source 'plugin.json') `
                -Value (ConvertTo-PluginManifestJson -Manifest ($metadata + @{ agents = @('agents/one.agent.md') })) -NoNewline
            $catalog.plugins = @($metadata + @{ source = "./$source" }) + $catalog.plugins
        }
        Set-Content -LiteralPath $catalogPath -Value (($catalog | ConvertTo-Json -Depth 10) + "`n") -Encoding UTF8 -NoNewline

        & git -C $Root init --quiet --initial-branch main
        & git -C $Root add --all
        return $Root
    }

    function Set-FixtureManifest {
        <#
        .SYNOPSIS
            Rewrites the fixture manifest from a transform of its current content.
        #>
        param(
            [string]$Root,
            [scriptblock]$Transform
        )

        $path = Join-Path $Root 'plugin.json'
        $manifest = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
        $manifest = & $Transform $manifest
        Set-Content -LiteralPath $path -Value (ConvertTo-PluginManifestJson -Manifest $manifest) -Encoding UTF8 -NoNewline
    }

    function Set-FixtureCatalog {
        <#
        .SYNOPSIS
            Rewrites the fixture catalog from a transform of its current content.
        #>
        param(
            [string]$Root,
            [scriptblock]$Transform
        )

        $path = Join-Path $Root '.github/plugin/marketplace.json'
        $catalog = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
        $catalog = & $Transform $catalog
        Set-Content -LiteralPath $path -Value (($catalog | ConvertTo-Json -Depth 10) + "`n") -Encoding UTF8 -NoNewline
    }
}

Describe 'Get-SkillLicense' -Tag 'Unit' {
    BeforeAll {
        $script:SkillRoot = Join-Path $TestDrive 'licenses'
    }

    It 'Reads the top-level license and ignores nested metadata' {
        $path = Join-Path $script:SkillRoot 'top/SKILL.md'
        New-SkillFile -Path $path -Name 'top' -License 'CC-BY-NC-SA-4.0'
        Get-SkillLicense -Path $path | Should -BeExactly 'CC-BY-NC-SA-4.0'
    }

    It 'Returns an empty string when no top-level license is declared' {
        $path = Join-Path $script:SkillRoot 'none/SKILL.md'
        New-SkillFile -Path $path -Name 'none'
        Get-SkillLicense -Path $path | Should -BeExactly ''
    }

    It 'Returns an empty string when the file has no frontmatter' {
        $path = Join-Path $script:SkillRoot 'bare/SKILL.md'
        New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
        Set-Content -LiteralPath $path -Value "# bare`nlicense: CC-BY-NC-SA-4.0" -Encoding UTF8
        Get-SkillLicense -Path $path | Should -BeExactly ''
    }
}

Describe 'Test-NoncommercialLicense' -Tag 'Unit' {
    It 'Classifies <License> as noncommercial=<Expected>' -ForEach @(
        @{ License = 'CC-BY-NC-SA-4.0'; Expected = $true }
        @{ License = 'CC BY-NC 4.0'; Expected = $true }
        @{ License = 'NonCommercial'; Expected = $true }
        @{ License = 'CC-BY-4.0'; Expected = $false }
        @{ License = 'CC-BY-SA-4.0'; Expected = $false }
        @{ License = 'Apache-2.0 AND CC-BY-4.0'; Expected = $false }
        @{ License = 'MIT'; Expected = $false }
        @{ License = 'mixed'; Expected = $false }
        @{ License = ''; Expected = $false }
    ) {
        Test-NoncommercialLicense -License $License | Should -Be $Expected
    }
}

Describe 'Get-TrackedPluginFile' -Tag 'Unit' {
    BeforeAll {
        $script:TrackedRoot = New-PluginFixture -Root (Join-Path $TestDrive 'tracked')
        $untracked = Join-Path $script:TrackedRoot 'plugins/alpha/agents/untracked.agent.md'
        Set-Content -LiteralPath $untracked -Value 'untracked' -Encoding UTF8
        $script:Tracked = Get-TrackedPluginFile -RepoRoot $script:TrackedRoot
    }

    It 'Returns repository-relative plugin paths' {
        $script:Tracked | Should -Contain 'plugins/alpha/agents/one.agent.md'
        $script:Tracked | Should -Not -Contain '.github/agents/root-only.agent.md'
    }

    It 'Excludes untracked files' {
        $script:Tracked | Should -Not -Contain 'plugins/alpha/agents/untracked.agent.md'
    }
}

Describe 'Get-PluginComponentSet' -Tag 'Unit' {
    BeforeAll {
        $script:ClassifyRoot = New-PluginFixture -Root (Join-Path $TestDrive 'classify')
        $script:Components = Get-PluginComponentSet -RepoRoot $script:ClassifyRoot
    }

    It 'Includes flat package-scoped agents' {
        $script:Components.agents | Should -Be @(
            'plugins/alpha/agents/one.agent.md',
            'plugins/alpha/agents/two.agent.md'
        )
    }

    It 'Includes package-scoped prompts as commands' {
        $script:Components.commands | Should -Be @('plugins/alpha/prompts/one.prompt.md')
    }

    It 'Includes package-scoped instructions as rules' {
        $script:Components.rules | Should -Be @('plugins/beta/instructions/one.instructions.md')
    }

    It 'Includes skill roots whose license permits distribution' {
        $script:Components.skills | Should -Be @(
            'plugins/alpha/skills/open-skill',
            'plugins/alpha/skills/unlicensed-skill'
        )
    }

    It 'Excludes skills carrying a noncommercial license' {
        $script:Components.skills | Should -Not -Contain 'plugins/beta/skills/noncommercial-skill'
    }

    It 'Excludes repository-root <Kind> artifacts' -ForEach @(
        @{ Kind = 'agent'; Path = '.github/agents/root-only.agent.md'; Set = 'agents' }
        @{ Kind = 'prompt'; Path = '.github/prompts/root-only.prompt.md'; Set = 'commands' }
        @{ Kind = 'instruction'; Path = '.github/instructions/root-only.instructions.md'; Set = 'rules' }
        @{ Kind = 'skill'; Path = '.github/skills/root-only'; Set = 'skills' }
    ) {
        $script:Components[$Set] | Should -Not -Contain $Path
    }

    It 'Ignores files that match no component convention' {
        @($script:Components.Values | ForEach-Object { $_ }) | Should -Not -Contain 'plugins/alpha/agents/notes.md'
    }

    It 'Orders <Set> ordinally without duplicates' -ForEach @(
        @{ Set = 'agents' }
        @{ Set = 'commands' }
        @{ Set = 'rules' }
        @{ Set = 'skills' }
    ) {
        $paths = @($script:Components[$Set])
        $sorted = [System.Collections.Generic.List[string]]::new([string[]]$paths)
        $sorted.Sort([System.StringComparer]::Ordinal)
        $paths | Should -Be @($sorted)
        @($paths | Select-Object -Unique).Count | Should -Be $paths.Count
    }
}

Describe 'New-PluginManifest' -Tag 'Unit' {
    BeforeAll {
        $script:ManifestRoot = New-PluginFixture -Root (Join-Path $TestDrive 'manifest') -Version '4.5.6'
        $script:Manifest = New-PluginManifest `
            -RepoRoot $script:ManifestRoot `
            -Component (Get-PluginComponentSet -RepoRoot $script:ManifestRoot) `
            -Version (Get-RepositoryVersion -RepoRoot $script:ManifestRoot)
    }

    It 'Takes the version from the root package manifest' {
        $script:Manifest.version | Should -BeExactly '4.5.6'
    }

    It 'Preserves committed manifest metadata' {
        $script:Manifest.name | Should -BeExactly 'hve-core'
        $script:Manifest.description | Should -BeExactly 'Fixture plugin'
        $script:Manifest.license | Should -BeExactly 'MIT'
    }

    It 'Emits no hooks field' {
        $script:Manifest.Contains('hooks') | Should -BeFalse
    }

    It 'Orders manifest keys deterministically' {
        @($script:Manifest.Keys) | Should -Be @(
            'name', 'description', 'version', 'author', 'homepage',
            'repository', 'license', 'keywords',
            'agents', 'commands', 'rules', 'skills'
        )
    }

    It 'Serializes with LF endings and a single trailing newline' {
        $json = ConvertTo-PluginManifestJson -Manifest $script:Manifest
        $json | Should -Not -Match "`r"
        $json.EndsWith("}`n") | Should -BeTrue
    }
}

Describe 'Get-PluginMetadataViolations' -Tag 'Unit' {
    It 'Accepts tracked non-empty regular root metadata' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'metadata-valid')
        Get-PluginMetadataViolations -RepoRoot $root | Should -HaveCount 0
    }

    It 'Rejects missing root metadata' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'metadata-missing')
        Remove-Item -LiteralPath (Join-Path $root 'README.md') -Force
        (Get-PluginMetadataViolations -RepoRoot $root) -join "`n" |
            Should -Match 'missing or not a regular file: README\.md'
    }

    It 'Rejects untracked root metadata' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'metadata-untracked')
        Set-Content -LiteralPath (Join-Path $root 'NOTICE') -Value 'notice' -Encoding UTF8
        $original = $script:RequiredPluginMetadata
        try {
            $script:RequiredPluginMetadata = @('NOTICE')
            (Get-PluginMetadataViolations -RepoRoot $root) -join "`n" |
                Should -Match 'not tracked: NOTICE'
        }
        finally {
            $script:RequiredPluginMetadata = $original
        }
    }

    It 'Rejects empty root metadata' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'metadata-empty')
        Set-Content -LiteralPath (Join-Path $root 'LICENSE') -Value '' -Encoding UTF8 -NoNewline
        (Get-PluginMetadataViolations -RepoRoot $root) -join "`n" |
            Should -Match 'empty: LICENSE'
    }

    It 'Rejects symbolic-link root metadata by git mode' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'metadata-symlink')
        $targetPath = Join-Path $root 'license-target.txt'
        Set-Content -LiteralPath $targetPath -Value 'MIT' -Encoding UTF8 -NoNewline
        Remove-Item -LiteralPath (Join-Path $root 'LICENSE') -Force
        New-Item -ItemType SymbolicLink -Path (Join-Path $root 'LICENSE') -Target $targetPath | Out-Null
        & git -C $root add --all

        (Get-PluginMetadataViolations -RepoRoot $root) -join "`n" |
            Should -Match 'not a tracked regular file: LICENSE \(mode 120000\)'
    }
}

Describe 'Invoke-PluginManifestSync write mode' -Tag 'Unit' {
    BeforeAll {
        $script:WriteRoot = New-PluginFixture -Root (Join-Path $TestDrive 'write')
        $script:WriteResult = Invoke-PluginManifestSync -RepoRoot $script:WriteRoot
        $script:WrittenManifest = Get-Content -LiteralPath (Join-Path $script:WriteRoot 'plugin.json') -Raw | ConvertFrom-Json -AsHashtable
    }

    It 'Reports the manifest as changed' {
        $script:WriteResult.Changed | Should -BeTrue
    }

    It 'Writes the derived component membership' {
        $script:WrittenManifest['agents'] | Should -HaveCount 2
        $script:WrittenManifest['skills'] | Should -HaveCount 2
    }

    It 'Reports no catalog violations' {
        $script:WriteResult.Violations | Should -HaveCount 0
    }

    It 'Makes no change on a second synchronization' {
        $before = (Get-FileHash (Join-Path $script:WriteRoot 'plugin.json') -Algorithm SHA256).Hash
        $second = Invoke-PluginManifestSync -RepoRoot $script:WriteRoot
        $second.Changed | Should -BeFalse
        (Get-FileHash (Join-Path $script:WriteRoot 'plugin.json') -Algorithm SHA256).Hash | Should -BeExactly $before
    }

    It 'Rewrites manifest when a committed component differs only in case' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'case-write')
        $manifestPath = Join-Path $root 'plugin.json'
        $expected = (Invoke-PluginManifestSync -RepoRoot $root).Manifest
        $expectedAgent = $expected['agents'][0]
        $casedAgent = $expectedAgent.ToUpperInvariant()
        Set-FixtureManifest -Root $root -Transform {
            param($m)
            $m['agents'] = @($casedAgent) + @($expected['agents'] | Select-Object -Skip 1)
            $m
        }
        $result = Invoke-PluginManifestSync -RepoRoot $root
        $result.Changed | Should -BeTrue
        $synced = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        (@($synced['agents']) -ccontains $expectedAgent) | Should -BeTrue
        (@($synced['agents']) -ccontains $casedAgent) | Should -BeFalse
    }
}

Describe 'Invoke-PluginManifestSync failure atomicity' -Tag 'Unit' {
    It 'Stops before manifest derivation when required root metadata is invalid' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'invalid-metadata')
        Remove-Item -LiteralPath (Join-Path $root 'README.md') -Force

        $result = Invoke-PluginManifestSync -RepoRoot $root

        $result.Changed | Should -BeFalse
        $result.Violations -join "`n" | Should -Match 'missing or not a regular file: README\.md'
        $result.Manifest | Should -BeNullOrEmpty
    }

    It 'Leaves a drifted manifest unchanged when catalog validation fails' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'atomicity')
        Set-FixtureCatalog -Root $root -Transform {
            param($c) @($c['plugins'])[0]['description'] = 'Drifted description'; $c
        }
        $manifestPath = Join-Path $root 'plugin.json'
        $before = (Get-FileHash $manifestPath -Algorithm SHA256).Hash

        $result = Invoke-PluginManifestSync -RepoRoot $root

        $result.Changed | Should -BeTrue
        $result.Violations -join "`n" | Should -Match "field 'description' does not match"
        (Get-FileHash $manifestPath -Algorithm SHA256).Hash | Should -BeExactly $before
    }

    It 'Rejects a tracked symbolic link before component discovery' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'symlink')
        $targetPath = Join-Path $root 'link-target.txt'
        Set-Content -LiteralPath $targetPath -Value 'plugins/alpha/agents/one.agent.md' -Encoding UTF8 -NoNewline
        $blob = (& git -C $root hash-object -w $targetPath).Trim()
        Remove-Item -LiteralPath $targetPath -Force
        & git -C $root update-index --add --cacheinfo 120000 $blob 'plugins/alpha/agents/link.agent.md'
        $LASTEXITCODE | Should -Be 0

        $result = Invoke-PluginManifestSync -RepoRoot $root

        $result.Violations -join "`n" | Should -Match 'symbolic link: plugins/alpha/agents/link\.agent\.md'
        $result.Manifest['agents'] | Should -Not -Contain 'plugins/alpha/agents/link.agent.md'
    }
}

Describe 'Invoke-PluginManifestSync check mode' -Tag 'Unit' {
    BeforeAll {
        $script:CheckRoot = New-PluginFixture -Root (Join-Path $TestDrive 'check')
        $script:CheckExpected = (Invoke-PluginManifestSync -RepoRoot $script:CheckRoot).Manifest
        $script:CheckManifestPath = Join-Path $script:CheckRoot 'plugin.json'
        $script:CheckManifestBytes = [System.IO.File]::ReadAllBytes($script:CheckManifestPath)

        function New-CommittedManifest {
            <#
            .SYNOPSIS
                Copies the derived manifest so a drift case can mutate one field.
            #>
            param([hashtable]$Override)

            $committed = [ordered]@{}
            foreach ($key in $script:CheckExpected.Keys) { $committed[$key] = $script:CheckExpected[$key] }
            foreach ($key in $Override.Keys) { $committed[$key] = $Override[$key] }
            return $committed
        }
    }

    It 'Reports no violations for a synchronized manifest' {
        (Invoke-PluginManifestSync -RepoRoot $script:CheckRoot -Check).Violations | Should -HaveCount 0
    }

    It 'Leaves the manifest untouched when drift exists' {
        Set-FixtureManifest -Root $script:CheckRoot -Transform {
            param($m) $m['agents'] = @('plugins/alpha/agents/one.agent.md'); $m
        }
        $before = (Get-FileHash $script:CheckManifestPath -Algorithm SHA256).Hash
        Invoke-PluginManifestSync -RepoRoot $script:CheckRoot -Check | Out-Null
        (Get-FileHash $script:CheckManifestPath -Algorithm SHA256).Hash | Should -BeExactly $before
    }

    It 'Names components missing from the committed manifest' {
        $committed = New-CommittedManifest -Override @{ agents = @('plugins/alpha/agents/one.agent.md') }
        (Compare-PluginManifest -Committed $committed -Expected $script:CheckExpected) -join "`n" |
            Should -Match 'agents missing 1: plugins/alpha/agents/two\.agent\.md'
    }

    It 'Names components the committed manifest adds' {
        $committed = New-CommittedManifest -Override @{ skills = @($script:CheckExpected['skills']) + 'plugins/beta/skills/noncommercial-skill' }
        (Compare-PluginManifest -Committed $committed -Expected $script:CheckExpected) -join "`n" |
            Should -Match 'skills unexpected 1: plugins/beta/skills/noncommercial-skill'
    }

    It 'Detects stale version drift' {
        $committed = New-CommittedManifest -Override @{ version = '9.9.9' }
        (Compare-PluginManifest -Committed $committed -Expected $script:CheckExpected) -join "`n" |
            Should -Match "version differs: committed '9\.9\.9'; expected '1\.2\.3'"
    }

    It 'Names an unsupported committed field rather than reporting drift without detail' {
        $committed = New-CommittedManifest -Override @{ unknown = 'value' }
        (Compare-PluginManifest -Committed $committed -Expected $script:CheckExpected) -join "`n" |
            Should -Match 'unknown is declared but the manifest no longer supports it'
    }

    It 'Reports unsupported raw-only drift explicitly' {
        # Key order is the drift no field-level comparison can describe.
        Set-FixtureManifest -Root $script:CheckRoot -Transform {
            param($m)
            $reordered = [ordered]@{}
            foreach ($key in @($m.Keys) | Sort-Object) { $reordered[$key] = $m[$key] }
            $reordered
        }
        (Invoke-PluginManifestSync -RepoRoot $script:CheckRoot -Check).Violations -join "`n" |
            Should -Match 'no supported drift detail is available'
    }

    It 'Detects drift when a committed component path differs only in case' {
        $expectedAgent = $script:CheckExpected['agents'][0]
        $casedAgent = $expectedAgent.ToUpperInvariant()
        $casedAgents = @($casedAgent) + @($script:CheckExpected['agents'] | Select-Object -Skip 1)
        $committed = New-CommittedManifest -Override @{ agents = $casedAgents }
        $differences = @(Compare-PluginManifest -Committed $committed -Expected $script:CheckExpected)
        $differences -join "`n" | Should -Match "agents missing 1: $([regex]::Escape($expectedAgent))"
        $differences -join "`n" | Should -Match "agents unexpected 1: $([regex]::Escape($casedAgent))"
    }

    It 'Fails check mode when a committed component path differs only in case' {
        $expectedAgent = $script:CheckExpected['agents'][0]
        $casedAgent = $expectedAgent.ToUpperInvariant()
        Set-FixtureManifest -Root $script:CheckRoot -Transform {
            param($m)
            $m['agents'] = @($casedAgent) + @($script:CheckExpected['agents'] | Select-Object -Skip 1)
            $m
        }
        $result = Invoke-PluginManifestSync -RepoRoot $script:CheckRoot -Check
        $result.Changed | Should -BeTrue
        $result.Violations -join "`n" | Should -Match 'plugin.json is out of sync with the derived manifest'
        $result.Violations -join "`n" | Should -Match "agents missing 1: $([regex]::Escape($expectedAgent))"
        $result.Violations -join "`n" | Should -Match "agents unexpected 1: $([regex]::Escape($casedAgent))"
    }

    AfterEach {
        [System.IO.File]::WriteAllBytes($script:CheckManifestPath, $script:CheckManifestBytes)
    }
}

Describe 'Plugin catalog validation' -Tag 'Unit' {
    BeforeAll {
        $script:CatalogRoot = New-PluginFixture -Root (Join-Path $TestDrive 'catalog')
        $script:CatalogManifest = (Invoke-PluginManifestSync -RepoRoot $script:CatalogRoot).Manifest
        $script:CatalogPath = Join-Path $script:CatalogRoot '.github/plugin/marketplace.json'
        $script:CatalogBytes = [System.IO.File]::ReadAllBytes($script:CatalogPath)
    }

    AfterEach {
        [System.IO.File]::WriteAllBytes($script:CatalogPath, $script:CatalogBytes)
    }

    It 'Accepts one relative locator entry' {
        Get-PluginCatalogViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest | Should -HaveCount 0
    }

    It 'Rejects an empty catalog' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) $c.plugins = @(); $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match 'non-empty array'
    }

    It 'Rejects a name that differs from the manifest' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0]['name'] = 'other'; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match "field 'name' does not match"
    }

    It 'Rejects an entry version that differs from the manifest' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0]['version'] = '9.9.9'; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match "field 'version' does not match"
    }

    It 'Rejects catalog metadata that differs from the manifest' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) $c['metadata']['version'] = '9.9.9'; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match 'metadata version'

    }

    It 'Rejects duplicated field <Field> that differs from the manifest' -ForEach @(
        @{ Field = 'description'; Value = 'Different description' }
        @{ Field = 'author'; Value = [ordered]@{ name = 'Other'; url = 'https://example.com' } }
        @{ Field = 'homepage'; Value = 'https://example.com/home' }
        @{ Field = 'repository'; Value = 'https://example.com/repo' }
        @{ Field = 'license'; Value = 'Apache-2.0' }
        @{ Field = 'keywords'; Value = @('different') }
    ) {
        $field = $Field
        $value = $Value
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0][$field] = $value; $c
        }.GetNewClosure()
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match "field '$([regex]::Escape($Field))' does not match"
    }

    It 'Rejects retired package recipe field <Field>' -ForEach @(
        @{ Field = 'agents'; Value = @('plugins/alpha/agents/one.agent.md') }
        @{ Field = 'commands'; Value = @('plugins/alpha/prompts/one.prompt.md') }
        @{ Field = 'rules'; Value = @('plugins/beta/instructions/one.instructions.md') }
        @{ Field = 'skills'; Value = @('plugins/alpha/skills/open-skill') }
        @{ Field = 'extensions'; Value = @('plugins/base/extensions') }
        @{ Field = 'hooks'; Value = 'hooks/shared/telemetry.json' }
        @{ Field = 'x-hve'; Value = @{ displayName = 'HVE Core' } }
    ) {
        $field = $Field
        $value = $Value
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0][$field] = $value; $c
        }.GetNewClosure()
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match "retired package recipe field '$([regex]::Escape($Field))'"
    }

    It 'Rejects an object source locator' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0]['source'] = [ordered]@{ source = 'github'; repo = 'microsoft/hve-core'; path = '.github' }; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match 'must be a relative path string'
    }

    It 'Rejects a source that escapes the repository' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0]['source'] = '../elsewhere'; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match 'escapes the repository'
    }

    It 'Rejects a source without a plugin manifest' {
        Set-FixtureCatalog -Root $script:CatalogRoot -Transform {
            param($c) @($c['plugins'])[0]['source'] = 'missing'; $c
        }
        (Get-PluginCatalogMetadataViolations -RepoRoot $script:CatalogRoot -Manifest $script:CatalogManifest).Violations -join "`n" |
            Should -Match 'has no plugin manifest'
    }

    It 'Reports a declared component that does not exist' {
        $manifest = [ordered]@{}
        foreach ($key in $script:CatalogManifest.Keys) { $manifest[$key] = $script:CatalogManifest[$key] }
        $manifest['agents'] = @('plugins/alpha/agents/absent.agent.md')

        (Get-PluginCatalogViolations -RepoRoot $script:CatalogRoot -Manifest $manifest) -join "`n" |
            Should -Match 'agents path does not exist'
    }

    It 'Reports a declared component that escapes the plugin root' {
        $manifest = [ordered]@{}
        foreach ($key in $script:CatalogManifest.Keys) { $manifest[$key] = $script:CatalogManifest[$key] }
        $manifest['skills'] = @('../outside')

        (Get-PluginCatalogViolations -RepoRoot $script:CatalogRoot -Manifest $manifest) -join "`n" |
            Should -Match 'skills path escapes the plugin root'
    }

    It 'Reports a declared component whose <Scenario> link resolves outside the plugin root' -ForEach @(
        @{ Scenario = 'leaf'; TargetName = 'outside-leaf.agent.md'; TargetIsDirectory = $false; LinkRelative = 'plugins/alpha/agents/outside.agent.md'; Component = 'plugins/alpha/agents/outside.agent.md' }
        @{ Scenario = 'parent'; TargetName = 'outside-parent'; TargetIsDirectory = $true; LinkRelative = 'plugins/gamma/agents'; Component = 'plugins/gamma/agents/nested.agent.md' }
    ) {
        $target = Join-Path $TestDrive $TargetName
        if ($TargetIsDirectory) {
            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $target 'nested.agent.md') -Value 'outside' -Encoding UTF8
        }
        else {
            Set-Content -LiteralPath $target -Value 'outside' -Encoding UTF8
        }
        $linkParent = Split-Path (Join-Path $script:CatalogRoot $LinkRelative) -Parent
        New-Item -ItemType Directory -Path $linkParent -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $script:CatalogRoot $LinkRelative) -Target $target | Out-Null

        $manifest = [ordered]@{}
        foreach ($key in $script:CatalogManifest.Keys) { $manifest[$key] = $script:CatalogManifest[$key] }
        $manifest['agents'] = @($Component)

        (Get-PluginCatalogViolations -RepoRoot $script:CatalogRoot -Manifest $manifest) -join "`n" |
            Should -Match 'agents path resolves outside the plugin root'
    }
}

Describe 'Multiple catalog sources' -Tag 'Unit' {
    BeforeAll {
        $script:MultiRoot = New-PluginFixture -Root (Join-Path $TestDrive 'multi') -WithFocusedPlugin
        $script:FocusRoot = Join-Path $script:MultiRoot 'plugins/alpha'
        $script:FocusFile = Join-Path $script:FocusRoot 'plugin.json'
        $script:FocusBytes = [System.IO.File]::ReadAllBytes($script:FocusFile)
        $script:FocusCatalog = Join-Path $script:MultiRoot '.github/plugin/marketplace.json'
        $script:LocatorBytes = [System.IO.File]::ReadAllBytes($script:FocusCatalog)
        $script:MultiSync = Invoke-PluginManifestSync -RepoRoot $script:MultiRoot
        New-Item -ItemType Directory -Path (Join-Path $script:FocusRoot 'agents') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:FocusRoot 'agents/untracked.agent.md') -Value 'not in git'
    }

    AfterEach {
        [System.IO.File]::WriteAllBytes($script:FocusFile, $script:FocusBytes)
        [System.IO.File]::WriteAllBytes($script:FocusCatalog, $script:LocatorBytes)
    }

    It 'Syncs All and the focused manifest with the same tracked components' {
        $script:MultiSync.Changed | Should -BeTrue
        $script:MultiSync.Violations | Should -HaveCount 0
        $script:MultiSync.Manifest.agents | Should -Contain 'plugins/alpha/agents/one.agent.md'
        [System.IO.File]::ReadAllBytes($script:FocusFile) | Should -Not -Be $script:FocusBytes
        $focused = Get-Content -LiteralPath $script:FocusFile -Raw | ConvertFrom-Json -AsHashtable
        $focused.agents | Should -Be @('agents/one.agent.md', 'agents/two.agent.md')
        (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations | Should -HaveCount 0
    }

    It 'Rejects drift in the focused manifest, not just the root' {
        Set-FixtureManifest -Root $script:FocusRoot -Transform { param($m) $m.description = 'Stale'; $m }
        (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations -join "`n" |
            Should -Match "field 'description' does not match the manifest: plugins/alpha/plugin.json"
    }

    It 'Rejects <Case> focused membership' -ForEach @(
        @{ Case = 'untracked'; Paths = @('agents/untracked.agent.md'); Error = 'not a tracked distributable' }
        @{ Case = 'tracked but ineligible'; Paths = @('agents/notes.md'); Error = 'not a tracked distributable' }
        @{ Case = 'escaping'; Paths = @('../elsewhere'); Error = 'escapes the plugin root' }
        @{ Case = 'duplicate'; Paths = @('./agents/one.agent.md', 'agents/one.agent.md'); Error = 'duplicated' }
    ) {
        Set-FixtureManifest -Root $script:FocusRoot -Transform { param($m) $m.agents = $Paths; $m }.GetNewClosure()
        (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations -join "`n" | Should -Match $Error
    }

    It 'Rejects duplicate names and normalized source aliases' {
        Set-FixtureCatalog -Root $script:MultiRoot -Transform {
            param($c) $c.plugins += @{ name = 'FOCUS'; source = 'plugins/./alpha/' }; $c
        }
        $violations = (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations -join "`n"
        $violations | Should -Match 'Duplicate catalog entry name'
        $violations | Should -Match 'Duplicate catalog entry source'
    }

    It 'Requires a locator for the root All plugin' {
        Set-FixtureCatalog -Root $script:MultiRoot -Transform { param($c) $c.plugins = @($c.plugins[0]); $c }
        (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations -join "`n" |
            Should -Match 'missing the root plugin locator'
    }

    It 'Rejects a locator manifest that is not tracked' {
        & git -C $script:MultiRoot rm --cached --quiet -- 'plugins/alpha/plugin.json'
        try {
            (Invoke-PluginManifestSync -RepoRoot $script:MultiRoot -Check).Violations -join "`n" |
                Should -Match 'not a tracked regular file: plugins/alpha/plugin.json'
        }
        finally {
            & git -C $script:MultiRoot add -- 'plugins/alpha/plugin.json'
        }
    }

    It 'Validates a focused plugin declaring an extension container with multiple extensions' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'multi-extensions')
        $pluginRoot = Join-Path $root 'plugins/hve-base'
        foreach ($name in @('rpi-workflow', 'session-log', 'code-review')) {
            $entry = Join-Path $pluginRoot "extensions/$name/extension.mjs"
            New-Item -ItemType Directory -Path (Split-Path $entry -Parent) -Force | Out-Null
            Set-Content -LiteralPath $entry -Value '// fixture' -Encoding UTF8
        }
        $meta = [ordered]@{ name = 'hve-base'; description = 'Base focused plugin'; version = '1.2.3' }
        Set-Content -LiteralPath (Join-Path $pluginRoot 'plugin.json') `
            -Value (ConvertTo-PluginManifestJson -Manifest ($meta + @{ extensions = @('extensions') })) -Encoding UTF8 -NoNewline
        Set-FixtureCatalog -Root $root -Transform {
            param($c) $c.plugins = @($c.plugins) + @($meta + @{ source = './plugins/hve-base' }); $c
        }
        & git -C $root add --all

        $sync = Invoke-PluginManifestSync -RepoRoot $root
        $sync.Violations | Should -HaveCount 0
        $sync.Manifest.extensions | Should -Be @('plugins/hve-base/extensions')
        (Invoke-PluginManifestSync -RepoRoot $root -Check).Violations | Should -HaveCount 0
    }
}

Describe 'Retired hooks support' -Tag 'Unit' {
    It 'Reports a committed hooks declaration as drift rather than preserving it' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'stray-hooks')
        $manifestPath = Join-Path $root 'plugin.json'
        $committed = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        $committed['hooks'] = '.github/hooks/shared/telemetry.json'
        Set-Content -LiteralPath $manifestPath `
            -Value (ConvertTo-PluginManifestJson -Manifest $committed) -Encoding UTF8 -NoNewline

        $result = Invoke-PluginManifestSync -RepoRoot $root -Check

        $result.Violations -join "`n" | Should -Match 'hooks is declared but the manifest no longer supports it'
        $result.Manifest.Contains('hooks') | Should -BeFalse
    }

    It 'Reports any other unsupported committed field as drift' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'stray-field')
        $manifestPath = Join-Path $root 'plugin.json'
        $committed = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        $committed['x-hve'] = @{ displayName = 'HVE Core' }
        Set-Content -LiteralPath $manifestPath `
            -Value (ConvertTo-PluginManifestJson -Manifest $committed) -Encoding UTF8 -NoNewline

        (Invoke-PluginManifestSync -RepoRoot $root -Check).Violations -join "`n" |
            Should -Match 'x-hve is declared but the manifest no longer supports it'
    }

    It 'Drops a committed hooks declaration on write' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'drop-hooks')
        $manifestPath = Join-Path $root 'plugin.json'
        $committed = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        $committed['hooks'] = '.github/hooks/shared/telemetry.json'
        Set-Content -LiteralPath $manifestPath `
            -Value (ConvertTo-PluginManifestJson -Manifest $committed) -Encoding UTF8 -NoNewline

        Invoke-PluginManifestSync -RepoRoot $root | Out-Null

        $written = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        $written.Contains('hooks') | Should -BeFalse
    }
}

Describe 'Extension containers' -Tag 'Unit' {
    BeforeAll {
        function New-ExtensionFixture {
            <#
            .SYNOPSIS
                Builds a plugin fixture with packaged, unpackaged, nested, and untracked extension files.
            #>
            param([string]$Root)

            $root = New-PluginFixture -Root $Root
            $plugins = Join-Path $root 'plugins'
            foreach ($relative in @(
                    'alpha/extensions/session-log/extension.mjs',
                    'alpha/extensions/session-log/lib/nested/extension.mjs',
                    'alpha/extensions/helper/lib.mjs',
                    'beta/extensions/other/extension.mjs'
                )) {
                $path = Join-Path $plugins $relative
                New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
                Set-Content -LiteralPath $path -Value '// fixture' -Encoding UTF8
            }
            $repoOnlyEntry = Join-Path $root '.github/extensions/root-ext/extension.mjs'
            New-Item -ItemType Directory -Path (Split-Path $repoOnlyEntry -Parent) -Force | Out-Null
            Set-Content -LiteralPath $repoOnlyEntry -Value '// repository-only fixture' -Encoding UTF8
            & git -C $root add --all
            $untracked = Join-Path $plugins 'gamma/extensions/untracked/extension.mjs'
            New-Item -ItemType Directory -Path (Split-Path $untracked -Parent) -Force | Out-Null
            Set-Content -LiteralPath $untracked -Value '// untracked' -Encoding UTF8
            return $root
        }

        $script:ExtensionRoot = New-ExtensionFixture -Root (Join-Path $TestDrive 'extensions')
        $script:ExtensionComponents = Get-PluginComponentSet -RepoRoot $script:ExtensionRoot
    }

    It 'Declares one container per package that holds an extension entry file' {
        $script:ExtensionComponents.extensions | Should -Be @('plugins/alpha/extensions', 'plugins/beta/extensions')
    }

    It 'Excludes unpackaged, nested, and untracked entry files' {
        $script:ExtensionComponents.extensions | Should -Not -Contain 'plugins'
        $script:ExtensionComponents.extensions | Should -Not -Contain '.github/extensions/root-ext'
        $script:ExtensionComponents.extensions | Should -Not -Contain 'plugins/gamma/extensions'
        $script:ExtensionComponents.extensions | Should -Not -Contain 'plugins/alpha/extensions/session-log'
    }

    It 'Emits extensions after skills only when containers exist' {
        $manifest = New-PluginManifest -RepoRoot $script:ExtensionRoot -Component $script:ExtensionComponents -Version '1.2.3'
        @($manifest.Keys)[-2..-1] | Should -Be @('skills', 'extensions')

        $empty = [ordered]@{ agents = @(); commands = @(); rules = @(); skills = @(); extensions = @() }
        (New-PluginManifest -RepoRoot $script:ExtensionRoot -Component $empty -Version '1.2.3').Contains('extensions') | Should -BeFalse
    }

    It 'Writes extensions and then passes check mode without further changes' {
        $root = New-ExtensionFixture -Root (Join-Path $TestDrive 'extensions-sync')
        $first = Invoke-PluginManifestSync -RepoRoot $root
        $first.Violations | Should -HaveCount 0
        $first.Changed | Should -BeTrue

        $written = Get-Content -LiteralPath (Join-Path $root 'plugin.json') -Raw | ConvertFrom-Json -AsHashtable
        @($written['extensions']) | Should -Be @('plugins/alpha/extensions', 'plugins/beta/extensions')

        (Invoke-PluginManifestSync -RepoRoot $root -Check).Violations | Should -HaveCount 0
        (Invoke-PluginManifestSync -RepoRoot $root).Changed | Should -BeFalse
    }

    It 'Names extension containers missing from or added to the committed manifest' {
        $expected = [ordered]@{ version = '1.2.3'; agents = @(); commands = @(); rules = @(); skills = @(); extensions = @('plugins/alpha/extensions') }
        $missing = [ordered]@{ version = '1.2.3'; agents = @(); commands = @(); rules = @(); skills = @() }
        (Compare-PluginManifest -Committed $missing -Expected $expected) -join "`n" |
            Should -Match 'extensions missing 1: plugins/alpha/extensions'

        $withoutExtensions = [ordered]@{ version = '1.2.3'; agents = @(); commands = @(); rules = @(); skills = @() }
        $extra = [ordered]@{ version = '1.2.3'; agents = @(); commands = @(); rules = @(); skills = @(); extensions = @('plugins/zeta/extensions') }
        (Compare-PluginManifest -Committed $extra -Expected $withoutExtensions) -join "`n" |
            Should -Match 'extensions unexpected 1: plugins/zeta/extensions'
    }

    It 'Reports no extension drift or coverage calls when neither manifest declares extensions' {
        $root = New-PluginFixture -Root (Join-Path $TestDrive 'extensions-absent')
        $expected = (Invoke-PluginManifestSync -RepoRoot $root).Manifest
        $expected.Contains('extensions') | Should -BeFalse
        (Compare-PluginManifest -Committed $expected -Expected $expected) -join "`n" | Should -Not -Match 'extensions'
        Get-PluginComponentCoverageViolations -RepoRoot $root -SourcePath '.' -Manifest $expected | Should -HaveCount 0
    }

    It 'Reports a declared container without an extension entry file' {
        $root = New-ExtensionFixture -Root (Join-Path $TestDrive 'extensions-empty-container')
        $manifest = (Invoke-PluginManifestSync -RepoRoot $root).Manifest
        $manifest['extensions'] = @('plugins/alpha/extensions/helper')

        Get-PluginComponentCoverageViolations -RepoRoot $root -SourcePath '.' -Manifest $manifest |
            Should -Match 'extensions path holds no extension folder with extension\.mjs: plugins/alpha/extensions/helper'
    }

    It 'Reports a declared container that escapes the plugin root' {
        $root = New-ExtensionFixture -Root (Join-Path $TestDrive 'extensions-escape')
        $manifest = (Invoke-PluginManifestSync -RepoRoot $root).Manifest
        $manifest['extensions'] = @('../outside')

        Get-PluginComponentCoverageViolations -RepoRoot $root -SourcePath '.' -Manifest $manifest |
            Should -Match 'extensions path escapes the plugin root'
    }

    Context 'Packages without a direct entry file' {
        BeforeAll {
            $root = New-PluginFixture -Root (Join-Path $TestDrive 'extensions-isolated')
            $plugins = Join-Path $root 'plugins'
            foreach ($relative in @(
                    'delta/extensions/tool/lib.mjs',
                    'epsilon/extensions/tool/lib/nested/extension.mjs',
                    'zeta/extensions/one/extension.mjs',
                    'zeta/extensions/two/extension.mjs'
                )) {
                $path = Join-Path $plugins $relative
                New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
                Set-Content -LiteralPath $path -Value '// fixture' -Encoding UTF8
            }
            & git -C $root add --all
            $script:IsolatedExtensions = @((Get-PluginComponentSet -RepoRoot $root).extensions)
        }

        It 'Yields no container for a package holding only a non-entry file' {
            $script:IsolatedExtensions | Should -Not -Contain 'plugins/delta/extensions'
        }

        It 'Yields no container for a package holding only a nested entry file' {
            $script:IsolatedExtensions | Should -Not -Contain 'plugins/epsilon/extensions'
        }

        It 'Yields one container for a package holding two extensions' {
            $script:IsolatedExtensions | Should -BeExactly @('plugins/zeta/extensions')
        }
    }
}

Describe 'Committed repository manifest' -Tag 'Unit' {
    It 'Ships the same components through each independent topic and All' -Tag 'Marketplace' {
        $catalog = Get-PluginCatalog -RepoRoot $script:RepositoryRoot
        $all = Get-PluginComponentSet -RepoRoot $script:RepositoryRoot
        $rootManifest = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot 'plugin.json') -Raw | ConvertFrom-Json -AsHashtable
        $topics = @($catalog.Entries | Where-Object { $_.Source -ne '.' })
        $topics | Should -HaveCount 5
        foreach ($topic in $topics) {
            $local = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot $topic.ManifestPath) -Raw | ConvertFrom-Json -AsHashtable
            $local.skills.Count | Should -BeGreaterThan 0
            $isOptIn = Test-OptInPlugin -Source $topic.Source -Locator $topic.Locator
            foreach ($kind in $all.Keys) {
                $expected = @($all[$kind] | Where-Object { $_.StartsWith("$($topic.Source)/", [StringComparison]::Ordinal) } |
                    ForEach-Object { $_.Substring($topic.Source.Length + 1) })
                @($local[$kind] | Where-Object { $_ } | Sort-Object) -join "`n" |
                    Should -BeExactly (@($expected | Sort-Object) -join "`n")

                $rootExpected = @($rootManifest[$kind] | Where-Object { $_ -and $_.StartsWith("$($topic.Source)/", [StringComparison]::Ordinal) })
                if ($isOptIn) {
                    $rootExpected | Should -BeNullOrEmpty
                }
                else {
                    @($rootExpected | ForEach-Object { $_.Substring($topic.Source.Length + 1) } | Sort-Object) -join "`n" |
                        Should -BeExactly (@($expected | Sort-Object) -join "`n")
                }
            }
        }
    }

    It 'Passes check mode without drift, catalog violations, or retired hooks' {
        Test-Path -LiteralPath (Join-Path $script:RepositoryRoot '.github/hooks') | Should -BeFalse

        $committed = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot 'plugin.json') -Raw |
            ConvertFrom-Json -AsHashtable
        $committed.Contains('hooks') | Should -BeFalse

        $result = Invoke-PluginManifestSync -RepoRoot $script:RepositoryRoot -Check
        $result.Violations -join "`n" | Should -BeExactly ''
    }

    It 'Includes no tracked skill carrying a noncommercial license in plugin.json' {
        $committed = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot 'plugin.json') -Raw |
            ConvertFrom-Json -AsHashtable
        $committedSkills = @($committed.skills)
        $committedSkills.Count | Should -BeGreaterThan 0

        $noncommercial = @(foreach ($skillDir in $committedSkills) {
                $skillMd = Join-Path $script:RepositoryRoot $skillDir 'SKILL.md'
                $license = Get-SkillLicense -Path $skillMd
                if (Test-NoncommercialLicense -License $license) {
                    "$skillDir ($license)"
                }
            })
        $noncommercial | Should -BeNullOrEmpty
    }
}

Describe 'Managed focused plugin auto-sync and opt-in exclusion' -Tag 'Unit' {
    BeforeAll {
        . (Join-Path $PSScriptRoot '../../extension/Prepare-Extension.ps1')

        function New-ManagedPluginsFixture {
            param([string]$Root)

            $repo = New-PluginFixture -Root $Root -Version '2.0.0'
            $corePkg = Join-Path $repo 'plugins/sample'
            foreach ($relative in @(
                    'agents/core.agent.md',
                    'instructions/core.instructions.md',
                    'extensions/canvas/extension.mjs'
                )) {
                $path = Join-Path $corePkg $relative
                New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
                Set-Content -LiteralPath $path -Value "content for $relative" -Encoding UTF8
            }
            New-SkillFile -Path (Join-Path $corePkg 'skills/core-skill/SKILL.md') -Name 'core-skill' -License 'MIT'

            $expPkg = Join-Path $repo 'plugins/experimentation'
            $expAgent = Join-Path $expPkg 'agents/lab.agent.md'
            New-Item -ItemType Directory -Path (Split-Path $expAgent -Parent) -Force | Out-Null
            Set-Content -LiteralPath $expAgent -Value 'experimental agent' -Encoding UTF8
            New-SkillFile -Path (Join-Path $expPkg 'skills/lab-skill/SKILL.md') -Name 'lab-skill' -License 'MIT'
            New-SkillFile -Path (Join-Path $expPkg 'skills/nc-skill/SKILL.md') -Name 'nc-skill' -License 'CC-BY-NC-SA-4.0'

            # Seed stale focused manifests to verify auto-sync replaces metadata, version, and components.
            Set-Content -LiteralPath (Join-Path $corePkg 'plugin.json') `
                -Value (ConvertTo-PluginManifestJson -Manifest ([ordered]@{ name = 'hve-sample'; description = 'Old'; version = '0.0.1'; skills = @() })) `
                -Encoding UTF8 -NoNewline
            Set-Content -LiteralPath (Join-Path $expPkg 'plugin.json') `
                -Value (ConvertTo-PluginManifestJson -Manifest ([ordered]@{ name = 'hve-experimentation'; description = 'Old exp'; version = '0.0.1'; skills = @() })) `
                -Encoding UTF8 -NoNewline

            Set-FixtureCatalog -Root $repo -Transform {
                param($c)
                $c['plugins'] = @($c['plugins']) + @(
                    [ordered]@{
                        name        = 'hve-sample'
                        source      = './plugins/sample'
                        description = 'Sample focused plugin'
                        version     = '2.0.0'
                        author      = [ordered]@{ name = 'Microsoft'; url = 'https://www.microsoft.com' }
                        homepage    = 'https://github.com/microsoft/hve-core'
                        repository  = 'https://github.com/microsoft/hve-core'
                        license     = 'MIT'
                        keywords    = @('hve', 'sample')
                    },
                    [ordered]@{
                        name        = 'hve-experimentation'
                        source      = './plugins/experimentation'
                        description = 'Experimental opt-in skills'
                        version     = '2.0.0'
                        author      = [ordered]@{ name = 'Microsoft'; url = 'https://www.microsoft.com' }
                        homepage    = 'https://github.com/microsoft/hve-core'
                        repository  = 'https://github.com/microsoft/hve-core'
                        license     = 'MIT'
                        keywords    = @('hve', 'experimental', 'opt-in')
                    }
                )
                $c
            }

            & git -C $repo add --all
            return $repo
        }
    }

    It 'Auto-syncs focused plugin manifests from marketplace metadata and tracked files' {
        $root = New-ManagedPluginsFixture -Root (Join-Path $TestDrive 'focused-autosync')

        $sync = Invoke-PluginManifestSync -RepoRoot $root
        $sync.Violations | Should -HaveCount 0
        $sync.Changed | Should -BeTrue

        $sampleManifest = Get-Content -LiteralPath (Join-Path $root 'plugins/sample/plugin.json') -Raw | ConvertFrom-Json -AsHashtable
        $sampleManifest['name'] | Should -BeExactly 'hve-sample'
        $sampleManifest['description'] | Should -BeExactly 'Sample focused plugin'
        $sampleManifest['version'] | Should -BeExactly '2.0.0'
        $sampleManifest['agents'] | Should -Be @('agents/core.agent.md')
        $sampleManifest['rules'] | Should -Be @('instructions/core.instructions.md')
        $sampleManifest['skills'] | Should -Be @('skills/core-skill')
        $sampleManifest['extensions'] | Should -Be @('extensions')
        $sampleManifest.Contains('commands') | Should -BeFalse

        # Non-opt-in focused plugin components remain included in root All.
        $sync.Manifest['skills'] | Should -Contain 'plugins/sample/skills/core-skill'

        # Second sync is idempotent and check mode passes.
        (Invoke-PluginManifestSync -RepoRoot $root).Changed | Should -BeFalse
        (Invoke-PluginManifestSync -RepoRoot $root -Check).Violations | Should -HaveCount 0
    }

    It 'Excludes opt-in experimentation plugin from root plugin.json and VSIX components without coverage violations' {
        $root = New-ManagedPluginsFixture -Root (Join-Path $TestDrive 'optin-exclusion')

        $sync = Invoke-PluginManifestSync -RepoRoot $root
        $sync.Violations | Should -HaveCount 0

        # Opt-in plugin has its own focused manifest synced (excluding NC skill).
        $expManifest = Get-Content -LiteralPath (Join-Path $root 'plugins/experimentation/plugin.json') -Raw | ConvertFrom-Json -AsHashtable
        $expManifest['agents'] | Should -Be @('agents/lab.agent.md')
        $expManifest['skills'] | Should -Be @('skills/lab-skill')
        $expManifest['skills'] | Should -Not -Contain 'skills/nc-skill'

        # Opt-in components are absent from root plugin.json and Prepare-Extension output.
        $sync.Manifest['agents'] | Should -Not -Contain 'plugins/experimentation/agents/lab.agent.md'
        $sync.Manifest['skills'] | Should -Not -Contain 'plugins/experimentation/skills/lab-skill'

        $parsedRoot = Get-Content -LiteralPath (Join-Path $root 'plugin.json') -Raw | ConvertFrom-Json
        $extensionItems = @(Get-PluginComponent -Manifest $parsedRoot)
        ($extensionItems.SourcePath -join "`n") | Should -Not -Match 'plugins/experimentation'
        ($extensionItems.SourcePath -join "`n") | Should -Match 'plugins/sample/skills/core-skill'

        # Check mode passes with zero coverage violations.
        (Invoke-PluginManifestSync -RepoRoot $root -Check).Violations | Should -HaveCount 0
    }

    It 'Reports focused manifest drift in check mode when tracked components change' {
        $root = New-ManagedPluginsFixture -Root (Join-Path $TestDrive 'focused-drift')
        Invoke-PluginManifestSync -RepoRoot $root | Out-Null

        New-SkillFile -Path (Join-Path $root 'plugins/sample/skills/added-skill/SKILL.md') -Name 'added-skill' -License 'MIT'
        & git -C $root add --all

        $check = Invoke-PluginManifestSync -RepoRoot $root -Check
        $check.Changed | Should -BeTrue
        ($check.Violations -join "`n") | Should -Match 'plugins/sample/plugin\.json is out of sync with the derived manifest'
        ($check.Violations -join "`n") | Should -Match 'skills missing 1: skills/added-skill'
    }

    It 'Reports a non-object focused manifest as a violation in check mode without throwing' {
        $root = New-ManagedPluginsFixture -Root (Join-Path $TestDrive 'focused-non-object')
        Invoke-PluginManifestSync -RepoRoot $root | Out-Null
        Set-Content -LiteralPath (Join-Path $root 'plugins/sample/plugin.json') -Value "[]`n" -Encoding UTF8 -NoNewline

        $check = Invoke-PluginManifestSync -RepoRoot $root -Check
        $check.Changed | Should -BeTrue
        ($check.Violations -join "`n") | Should -Match 'Plugin manifest must be an object: plugins/sample/plugin\.json'
        ($check.Violations -join "`n") | Should -Match 'plugins/sample/plugin\.json is out of sync with the derived manifest'
    }
}
