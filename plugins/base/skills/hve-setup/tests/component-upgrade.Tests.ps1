#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

$script:BashCommand = Get-Command bash -ErrorAction SilentlyContinue
if ($IsWindows -and $script:BashCommand -and
    $script:BashCommand.Source -eq (Join-Path $env:SystemRoot 'System32/bash.exe')) {
    $script:BashCommand = $null
}
$script:BashMajorVersion = if ($script:BashCommand) {
    $version = (& $script:BashCommand.Source -c 'echo ${BASH_VERSINFO[0]}' 2>$null | Out-String).Trim()
    if ($version -match '^\d+$') { [int]$version } else { 0 }
}
else { 0 }
$script:BashAvailable = ($script:BashMajorVersion -ge 4) -and [bool](Get-Command jq -ErrorAction SilentlyContinue)

BeforeAll {
    $script:PowerShellScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/component-copy.ps1')).Path
    $script:BashScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/component-copy.sh')).Path
    $script:UpgradeDetectorBash = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/upgrade-detection.sh')).Path
    $script:FixtureCounter = 0

    function script:Get-TextSha256 {
        param([string]$Value)

        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($Value)
        return [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($bytes)).ToLowerInvariant()
    }

    function script:Set-FixtureFile {
        param(
            [string]$Root,
            [string]$Relative,
            [string]$Content
        )

        $full = Join-Path $Root $Relative
        New-Item -ItemType Directory -Path (Split-Path -Parent $full) -Force | Out-Null
        Set-Content -LiteralPath $full -Value $Content -NoNewline
    }

    function script:New-UpgradeFixture {
        $script:FixtureCounter++
        $root = Join-Path $TestDrive "upgrade-component-$($script:FixtureCounter)"
        $source = Join-Path $root 'source'
        $target = Join-Path $root 'target'
        New-Item -ItemType Directory -Path $source, $target -Force | Out-Null

        $components = [ordered]@{
            Addition     = 'agents/core/addition.md'
            Replacement  = 'agents/core/replacement.md'
            Unchanged    = 'agents/core/unchanged.md'
            UserModified = 'agents/core/user-modified.md'
            Ejected      = 'agents/core/ejected.md'
            Missing      = 'agents/core/missing.md'
            Unowned      = 'agents/core/unowned.md'
            Created      = 'agents/core/a-created.md'
            Replaced     = 'agents/core/b-replaced.md'
            Blocked      = 'agents/core/z-blocked.md'
            Retired      = 'agents/core/retired.md'
            RetiredUser  = 'agents/core/retired-user.md'
            RetiredEject = 'agents/core/retired-ejected.md'
            RetiredMiss  = 'agents/core/retired-missing.md'
            Moved        = 'skills/experimental/caveman'
        }
        $sourcePaths = [ordered]@{
            $components.Addition     = 'plugins/base/agents/core/addition.agent.md'
            $components.Replacement  = 'plugins/base/agents/core/replacement.agent.md'
            $components.Unchanged    = 'plugins/base/agents/core/unchanged.agent.md'
            $components.UserModified = 'plugins/base/agents/core/user-modified.agent.md'
            $components.Ejected      = 'plugins/base/agents/core/ejected.agent.md'
            $components.Missing      = 'plugins/base/agents/core/missing.agent.md'
            $components.Unowned      = 'plugins/base/agents/core/unowned.agent.md'
            $components.Created      = 'plugins/base/agents/core/a-created.agent.md'
            $components.Replaced     = 'plugins/base/agents/core/b-replaced.agent.md'
            $components.Blocked      = 'plugins/base/agents/core/z-blocked.agent.md'
        }
        $targetPaths = [ordered]@{}
        foreach ($component in $sourcePaths.Keys) {
            $targetPaths[$component] = $sourcePaths[$component] -replace '^plugins/base/', '.github/'
        }
        $sourceContent = @{}
        foreach ($component in $sourcePaths.Keys) {
            $sourceContent[$component] = "# desired $component"
            Set-FixtureFile -Root $source -Relative $sourcePaths[$component] -Content $sourceContent[$component]
        }

        $plugin = [ordered]@{
            name       = 'hve-core'
            version    = '3.2.2'
            agents     = @($sourcePaths.Values)
            commands   = @()
            rules      = @()
            skills     = @()
        }
        $plugin | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $source 'plugin.json') -NoNewline
        $optIn = [ordered]@{
            name     = 'hve-experimentation'
            version  = '3.2.2'
            agents   = @()
            commands = @()
            rules    = @()
            skills   = @('skills/caveman')
        }
        $optInPath = Join-Path $source 'plugins/experimentation/plugin.json'
        New-Item -ItemType Directory -Path (Split-Path -Parent $optInPath) -Force | Out-Null
        $optIn | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $optInPath -NoNewline
        Set-Content -LiteralPath (Join-Path $source 'package.json') -Value '{ "version": "3.2.2" }' -NoNewline

        return [pscustomobject]@{
            Root            = $root
            Source          = $source
            Target          = $target
            Components      = $components
            SourcePaths     = $targetPaths
            SourceContent   = $sourceContent
            Desired         = @(
                $components.Addition
                $components.Replacement
                $components.Unchanged
                $components.UserModified
                $components.Ejected
                $components.Missing
                $components.Unowned
            )
            RetiredPath     = '.github/agents/core/retired.agent.md'
            RetiredUserPath = '.github/agents/core/retired-user.agent.md'
            RetiredEjectPath = '.github/agents/core/retired-ejected.agent.md'
            RetiredMissPath = '.github/agents/core/retired-missing.agent.md'
            MovedPath       = '.github/skills/experimental/caveman/SKILL.md'
        }
    }

    function script:New-Entry {
        param(
            [string]$Component,
            [string]$Content,
            [string]$Kind = 'agent',
            [string]$Status = 'managed',
            [string]$Version = '3.2.2'
        )

        $entry = [ordered]@{
            component = $Component
            kind      = $Kind
            maturity  = 'stable'
            version   = $Version
            sha256    = Get-TextSha256 -Value $Content
            status    = $Status
        }
        if ($Status -eq 'ejected') {
            $entry['ejectedAt'] = '2026-01-01T00:00:00Z'
        }
        return $entry
    }

    function script:New-LayoutMigrationFixture {
        $fixture = New-UpgradeFixture
        $desiredFiles = @{
            'plugins/base/agents/rpi-agent.agent.md' = '# desired agent'
            'plugins/base/instructions/copilot-tracking.instructions.md' = '# desired instruction'
            'plugins/base/skills/rpi/SKILL.md' = '# desired skill'
            'plugins/base/skills/rpi/references/notes.md' = '# desired notes'
        }
        foreach ($relative in $desiredFiles.Keys) {
            Set-FixtureFile -Root $fixture.Source -Relative $relative -Content $desiredFiles[$relative]
        }
        $plugin = [ordered]@{
            name = 'hve-core'
            version = '3.2.2'
            agents = @('plugins/base/agents/rpi-agent.agent.md')
            commands = @()
            rules = @('plugins/base/instructions/copilot-tracking.instructions.md')
            skills = @('plugins/base/skills/rpi')
        }
        $plugin | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Source 'plugin.json') -NoNewline

        $legacy = [ordered]@{
            '.github/agents/hve-core/rpi-agent.agent.md' = [ordered]@{
                Component = 'agents/hve-core/rpi-agent.md'
                Kind = 'agent'
                Original = '# original agent'
                Live = '# original agent'
            }
            '.github/instructions/hve-core/copilot-tracking.instructions.md' = [ordered]@{
                Component = 'rules/hve-core/copilot-tracking.instructions.md'
                Kind = 'instruction'
                Original = '# original instruction'
                Live = '# user instruction'
            }
            '.github/skills/rpi/rpi/SKILL.md' = [ordered]@{
                Component = 'skills/rpi/rpi'
                Kind = 'skill'
                Original = '# original skill'
                Live = '# original skill'
            }
            '.github/skills/rpi/rpi/references/notes.md' = [ordered]@{
                Component = 'skills/rpi/rpi'
                Kind = 'skill'
                Original = '# original notes'
                Live = '# user notes'
            }
        }
        $files = [ordered]@{}
        foreach ($path in $legacy.Keys) {
            $item = $legacy[$path]
            Set-FixtureFile -Root $fixture.Target -Relative $path -Content $item.Live
            $files[$path] = New-Entry `
                -Component $item.Component -Content $item.Original -Kind $item.Kind
        }
        $manifest = [ordered]@{
            schemaVersion = 2
            source = 'microsoft/hve-core'
            version = '3.2.2'
            installed = '2026-01-01T00:00:00Z'
            selection = [ordered]@{
                profile = 'custom'
                components = @($legacy.Values | ForEach-Object { $_.Component } | Sort-Object -Unique)
            }
            files = $files
        }
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline
        $fixture | Add-Member -NotePropertyName LegacyPaths -NotePropertyValue $legacy -PassThru
    }

    function script:Assert-LayoutMigrationResult {
        param([pscustomobject]$Fixture)

        $expected = @{
            '.github/agents/rpi-agent.agent.md' = '# desired agent'
            '.github/instructions/copilot-tracking.instructions.md' = '# user instruction'
            '.github/skills/rpi/SKILL.md' = '# desired skill'
            '.github/skills/rpi/references/notes.md' = '# user notes'
        }
        foreach ($legacyPath in $Fixture.LegacyPaths.Keys) {
            Test-Path -LiteralPath (Join-Path $Fixture.Target $legacyPath) |
                Should -BeFalse
        }
        foreach ($targetPath in $expected.Keys) {
            Get-Content -LiteralPath (Join-Path $Fixture.Target $targetPath) -Raw |
                Should -BeExactly $expected[$targetPath]
        }

        $manifest = Get-UpgradeManifest -Fixture $Fixture
        @($manifest.files.Keys | Sort-Object) | Should -Be @($expected.Keys | Sort-Object)
        $manifest.files['.github/agents/rpi-agent.agent.md'].component |
            Should -BeExactly 'agents/rpi-agent.md'
        $manifest.files['.github/instructions/copilot-tracking.instructions.md'].component |
            Should -BeExactly 'rules/copilot-tracking.instructions.md'
        $manifest.files['.github/skills/rpi/SKILL.md'].component |
            Should -BeExactly 'skills/rpi'
        $manifest.files['.github/skills/rpi/references/notes.md'].sha256 |
            Should -Be (Get-TextSha256 -Value '# original notes')
        @($manifest.selection.components | Sort-Object) | Should -Be @(
            'agents/rpi-agent.md'
            'rules/copilot-tracking.instructions.md'
            'skills/rpi'
        )
    }

    function script:Add-RetiredLegacySkillFile {
        param([pscustomobject]$Fixture)

        $path = '.github/skills/rpi/rpi/references/obsolete.md'
        Set-FixtureFile -Root $Fixture.Target -Relative $path -Content '# obsolete'
        $manifest = Get-UpgradeManifest -Fixture $Fixture
        $manifest.files[$path] = New-Entry `
            -Component 'skills/rpi/rpi' -Content '# obsolete' -Kind 'skill'
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $Fixture.Target '.hve-tracking.json') -NoNewline
        return $path
    }

    function script:New-BlockedLegacySkillFixture {
        $fixture = New-LayoutMigrationFixture
        $activePath = '.github/skills/rpi/rpi/SKILL.md'
        $flatPath = '.github/skills/rpi/SKILL.md'
        $obsoletePath = '.github/skills/rpi/rpi/references/obsolete.md'
        $legacyNotes = '.github/skills/rpi/rpi/references/notes.md'
        Remove-Item -LiteralPath (Join-Path $fixture.Source 'plugins/base/skills/rpi/references/notes.md') `
            -Force
        Remove-Item -LiteralPath (Join-Path $fixture.Target $legacyNotes) `
            -Force -ErrorAction SilentlyContinue
        Set-FixtureFile -Root $fixture.Target -Relative $flatPath -Content '# unowned flat'
        Set-FixtureFile -Root $fixture.Target -Relative $obsoletePath -Content '# obsolete'

        $manifest = Get-UpgradeManifest -Fixture $fixture
        $manifest.files = [ordered]@{
            $activePath = $manifest.files[$activePath]
            $obsoletePath = New-Entry `
                -Component 'skills/rpi/rpi' -Content '# obsolete' -Kind 'skill'
        }
        $manifest.selection.components = @('skills/rpi/rpi')
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline

        return [pscustomobject]@{
            Fixture      = $fixture
            ActivePath   = $activePath
            FlatPath     = $flatPath
            ObsoletePath = $obsoletePath
        }
    }

    function script:Initialize-EmptyUpgradeManifest {
        param([pscustomobject]$Fixture)

        $manifest = [ordered]@{
            schemaVersion = 2
            source        = 'microsoft/hve-core'
            version       = '3.2.2'
            installed     = '2026-01-01T00:00:00Z'
            selection     = [ordered]@{
                profile    = 'custom'
                components = @()
            }
            files         = [ordered]@{}
        }
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $Fixture.Target '.hve-tracking.json') -NoNewline
    }

    function script:New-BashCommandWrapper {
        param(
            [pscustomobject]$Fixture,
            [string]$Name,
            [string[]]$Body
        )

        $bin = Join-Path $Fixture.Root 'test-bin'
        New-Item -ItemType Directory -Path $bin -Force | Out-Null
        $wrapper = Join-Path $bin $Name
        @('#!/usr/bin/env bash') + @($Body) |
            Set-Content -LiteralPath $wrapper
        & bash -c 'chmod +x "$1"' _ $wrapper
        $LASTEXITCODE | Should -Be 0
        return $bin
    }

    function script:Initialize-UpgradeState {
        param([pscustomobject]$Fixture)

        $c = $Fixture.Components
        $p = $Fixture.SourcePaths
        $files = [ordered]@{}

        Set-FixtureFile -Root $Fixture.Target -Relative $p[$c.Replacement] -Content '# old replacement'
        $files[$p[$c.Replacement]] = New-Entry -Component $c.Replacement -Content '# old replacement'

        Set-FixtureFile -Root $Fixture.Target -Relative $p[$c.Unchanged] -Content $Fixture.SourceContent[$c.Unchanged]
        $files[$p[$c.Unchanged]] = New-Entry -Component $c.Unchanged -Content $Fixture.SourceContent[$c.Unchanged]

        Set-FixtureFile -Root $Fixture.Target -Relative $p[$c.UserModified] -Content '# user edit'
        $files[$p[$c.UserModified]] = New-Entry -Component $c.UserModified -Content '# installer original'

        Set-FixtureFile -Root $Fixture.Target -Relative $p[$c.Ejected] -Content '# user owned'
        $files[$p[$c.Ejected]] = New-Entry -Component $c.Ejected -Content '# prior managed' -Status 'ejected'

        $files[$p[$c.Missing]] = New-Entry -Component $c.Missing -Content '# missing original'

        Set-FixtureFile -Root $Fixture.Target -Relative $p[$c.Unowned] -Content '# unowned collision'

        Set-FixtureFile -Root $Fixture.Target -Relative $Fixture.RetiredPath -Content '# retired stable'
        $files[$Fixture.RetiredPath] = New-Entry -Component $c.Retired -Content '# retired stable'

        Set-FixtureFile -Root $Fixture.Target -Relative $Fixture.RetiredUserPath -Content '# retired user edit'
        $files[$Fixture.RetiredUserPath] = New-Entry -Component $c.RetiredUser -Content '# retired original'

        Set-FixtureFile -Root $Fixture.Target -Relative $Fixture.RetiredEjectPath -Content '# retired user owned'
        $files[$Fixture.RetiredEjectPath] = New-Entry -Component $c.RetiredEject -Content '# retired managed' -Status 'ejected'

        $files[$Fixture.RetiredMissPath] = New-Entry -Component $c.RetiredMiss -Content '# retired missing'

        Set-FixtureFile -Root $Fixture.Target -Relative $Fixture.MovedPath -Content '# moved and stable'
        $files[$Fixture.MovedPath] = New-Entry -Component $c.Moved -Kind 'skill' -Content '# moved and stable'

        $manifest = [ordered]@{
            schemaVersion = 2
            source        = 'microsoft/hve-core'
            version       = '3.2.2'
            installed     = '2026-01-01T00:00:00Z'
            selection     = [ordered]@{
                profile    = 'custom'
                components = @($files.Values | ForEach-Object { $_.component } | Sort-Object -Unique)
            }
            files         = $files
        }
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $Fixture.Target '.hve-tracking.json') -NoNewline
    }

    function script:Get-UpgradeManifest {
        param([pscustomobject]$Fixture)
        return Get-Content -LiteralPath (Join-Path $Fixture.Target '.hve-tracking.json') -Raw | ConvertFrom-Json -AsHashtable
    }

    function script:Get-TargetSnapshot {
        param([pscustomobject]$Fixture)

        $base = (Resolve-Path -LiteralPath $Fixture.Target).Path
        return @(
            Get-ChildItem -LiteralPath $Fixture.Target -Recurse -Force |
                ForEach-Object {
                    $relative = ($_.FullName.Substring($base.Length) -replace '\\', '/').TrimStart('/')
                    if ($_.Attributes -band [System.IO.FileAttributes]::Directory) {
                        "D|$relative"
                    }
                    else {
                        "F|$relative|$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)"
                    }
                } |
                Sort-Object
        )
    }

    function script:Invoke-PowerShellUpgrade {
        param(
            [pscustomobject]$Fixture,
            [string[]]$Component = $Fixture.Desired,
            [switch]$KeepExisting,
            [string[]]$Collisions = @(),
            [switch]$PreviewUpgrade,
            [switch]$PreserveModified,
            [string[]]$AcceptModified = @(),
            [switch]$RetireUnchanged,
            [string[]]$RetirePath = @(),
            [string]$QuarantineDir = ''
        )

        $arguments = @{
            HveCoreBasePath = $Fixture.Source
            TargetRoot      = $Fixture.Target
            SelectionName   = 'custom'
            Component       = $Component
        }
        if ($KeepExisting) { $arguments['KeepExisting'] = $true }
        if ($Collisions.Count -gt 0) { $arguments['Collisions'] = $Collisions }
        if ($PreviewUpgrade) { $arguments['PreviewUpgrade'] = $true }
        if ($PreserveModified) { $arguments['PreserveModified'] = $true }
        if ($AcceptModified.Count -gt 0) { $arguments['AcceptModified'] = $AcceptModified }
        if ($RetireUnchanged) { $arguments['RetireUnchanged'] = $true }
        if ($RetirePath.Count -gt 0) { $arguments['RetirePath'] = $RetirePath }
        if ($QuarantineDir) { $arguments['QuarantineDir'] = $QuarantineDir }
        return (& $script:PowerShellScript @arguments 6>&1 | Out-String)
    }

    function script:Invoke-BashUpgrade {
        param(
            [pscustomobject]$Fixture,
            [string[]]$Component = $Fixture.Desired,
            [hashtable]$Environment = @{}
        )

        $keys = @(
            'REPORT_ONLY',
            'PREVIEW_UPGRADE',
            'KEEP_EXISTING',
            'COLLISIONS_FILE',
            'PRESERVE_MODIFIED',
            'ACCEPT_MODIFIED_FILE',
            'RETIRE_UNCHANGED',
            'RETIRE_PATHS_FILE',
            'QUARANTINE_DIR'
        ) + @($Environment.Keys)
        $keys = @($keys | Select-Object -Unique)
        $saved = @{}
        foreach ($key in $keys) {
            $saved[$key] = [System.Environment]::GetEnvironmentVariable($key)
            if ($Environment.ContainsKey($key)) {
                [System.Environment]::SetEnvironmentVariable($key, [string]$Environment[$key])
            }
            else {
                [System.Environment]::SetEnvironmentVariable($key, $null)
            }
        }
        try {
            return (& bash $script:BashScript $Fixture.Source $Fixture.Target 'custom' @Component 2>&1 | Out-String)
        }
        finally {
            foreach ($key in $keys) {
                [System.Environment]::SetEnvironmentVariable($key, $saved[$key])
            }
        }
    }
}

Describe 'component upgrade parameter and source contract' -Tag 'Unit' {
    It 'Adds upgrade switches without changing the established copy parameters' {
        $command = Get-Command -Name $script:PowerShellScript
        foreach ($name in @(
                'HveCoreBasePath', 'TargetRoot', 'SelectionName', 'Component',
                'ReportOnly', 'KeepExisting', 'Collisions', 'PreviewUpgrade',
                'PreserveModified', 'AcceptModified', 'RetireUnchanged',
                'RetirePath', 'QuarantineDir')) {
            $command.Parameters.Keys | Should -Contain $name
        }
        $command.Parameters.Keys | Should -Not -Contain 'PackageName'
    }

    It 'Excludes untracked skill files from a git source checkout' {
        $fixture = New-UpgradeFixture
        $component = 'skills/core/tracked'
        $sourceRelative = 'plugins/base/skills/core/tracked'
        Set-FixtureFile -Root $fixture.Source -Relative "$sourceRelative/SKILL.md" -Content '# tracked'
        Set-FixtureFile -Root $fixture.Source -Relative "$sourceRelative/stray.md" -Content '# stray'
        $manifest = Get-Content -LiteralPath (Join-Path $fixture.Source 'plugin.json') -Raw | ConvertFrom-Json
        $manifest.skills = @($sourceRelative)
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $fixture.Source 'plugin.json') -NoNewline
        Push-Location $fixture.Source
        try {
            & git init -q
            & git config user.email hve-tests@example.invalid
            & git config user.name 'HVE Tests'
            & git add package.json plugin.json "$sourceRelative/SKILL.md"
            & git commit -qm fixture
        }
        finally {
            Pop-Location
        }

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @($component) | Out-Null

        Test-Path -LiteralPath (Join-Path $fixture.Target '.github/skills/core/tracked/stray.md') | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files.Keys | Should -Not -Contain '.github/skills/core/tracked/stray.md'
    }

    It 'Rejects an opt-in component as an explicit root selection' {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture

        { Invoke-PowerShellUpgrade -Fixture $fixture -Component @($fixture.Components.Moved) } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'
        Get-Content -LiteralPath (Join-Path $fixture.Target $fixture.MovedPath) -Raw |
            Should -Be '# moved and stable'
    }

    It 'Migrates legacy tracked destinations with PowerShell without overwriting modifications' {
        $fixture = New-LayoutMigrationFixture

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @(
            'agents/rpi-agent.md'
            'rules/copilot-tracking.instructions.md'
            'skills/rpi'
        ) | Out-Null

        Assert-LayoutMigrationResult -Fixture $fixture
    }

    It 'Migrates legacy tracked destinations with Bash without overwriting modifications' -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture

        Invoke-BashUpgrade -Fixture $fixture -Component @(
            'agents/rpi-agent.md'
            'rules/copilot-tracking.instructions.md'
            'skills/rpi'
        ) | Out-Null

        Assert-LayoutMigrationResult -Fixture $fixture
    }

    It 'Preserves both legacy and canonical files when a migration path collides' {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        Set-FixtureFile -Root $fixture.Target -Relative $canonicalPath -Content '# user collision'

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @('agents/rpi-agent.md') |
            Should -Match 'Skipped layout collision'

        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -BeExactly '# original agent'
        Get-Content -LiteralPath (Join-Path $fixture.Target $canonicalPath) -Raw |
            Should -BeExactly '# user collision'
        (Get-UpgradeManifest -Fixture $fixture).files.Keys |
            Should -Contain $legacyPath
        (Get-UpgradeManifest -Fixture $fixture).files.Keys |
            Should -Not -Contain $canonicalPath
    }

    It 'Preserves colliding migration paths with Bash' -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        Set-FixtureFile -Root $fixture.Target -Relative $canonicalPath -Content '# user collision'

        Invoke-BashUpgrade -Fixture $fixture -Component @('agents/rpi-agent.md') |
            Should -Match 'Skipped layout collision'

        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -BeExactly '# original agent'
        Get-Content -LiteralPath (Join-Path $fixture.Target $canonicalPath) -Raw |
            Should -BeExactly '# user collision'
        (Get-UpgradeManifest -Fixture $fixture).files.Keys |
            Should -Contain $legacyPath
        (Get-UpgradeManifest -Fixture $fixture).files.Keys |
            Should -Not -Contain $canonicalPath
    }

    It 'Rolls legacy files back when a later PowerShell copy fails' {
        $fixture = New-LayoutMigrationFixture
        Set-FixtureFile -Root $fixture.Source `
            -Relative 'plugins/base/agents/blocked.agent.md' -Content '# blocked'
        $manifestPath = Join-Path $fixture.Source 'plugin.json'
        $plugin = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $plugin.agents += 'plugins/base/agents/blocked.agent.md'
        $plugin | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath $manifestPath -NoNewline
        New-Item -ItemType Directory `
            -Path (Join-Path $fixture.Target '.github/agents/blocked.agent.md') `
            -Force | Out-Null
        $snapshot = Get-TargetSnapshot -Fixture $fixture

        { Invoke-PowerShellUpgrade -Fixture $fixture -Component @(
                'agents/blocked.md'
                'agents/rpi-agent.md'
                'rules/copilot-tracking.instructions.md'
                'skills/rpi'
            ) -AcceptModified @('.github/agents/blocked.agent.md') } | Should -Throw

        Get-TargetSnapshot -Fixture $fixture | Should -Be $snapshot
    }

    It 'Rolls legacy files back when a later Bash copy fails' -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        Set-FixtureFile -Root $fixture.Source `
            -Relative 'plugins/base/agents/blocked.agent.md' -Content '# blocked'
        $manifestPath = Join-Path $fixture.Source 'plugin.json'
        $plugin = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $plugin.agents += 'plugins/base/agents/blocked.agent.md'
        $plugin | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath $manifestPath -NoNewline
        New-Item -ItemType Directory `
            -Path (Join-Path $fixture.Target '.github/agents/blocked.agent.md') `
            -Force | Out-Null
        $acceptFile = Join-Path $fixture.Root 'accept-blocked.txt'
        Set-Content -LiteralPath $acceptFile -Value '.github/agents/blocked.agent.md' -NoNewline
        $snapshot = Get-TargetSnapshot -Fixture $fixture

        $output = Invoke-BashUpgrade -Fixture $fixture -Component @(
            'agents/blocked.md'
            'agents/rpi-agent.md'
            'rules/copilot-tracking.instructions.md'
            'skills/rpi'
        ) -Environment @{
            ACCEPT_MODIFIED_FILE = $acceptFile
        }
        $LASTEXITCODE | Should -Not -Be 0 -Because $output

        Get-TargetSnapshot -Fixture $fixture | Should -Be $snapshot
    }

    It 'Keeps a legacy component at its original path and key with PowerShell' {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        $component = 'agents/rpi-agent.md'

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture -Component @($component) `
            -PreviewUpgrade -KeepExisting -Collisions @($component)
        $preview | Should -Not -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))"
        $preview | Should -Match '(?m)^SUMMARY_LAYOUT_MIGRATIONS=0$'

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @($component) `
            -KeepExisting -Collisions @($component) | Out-Null
        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -Be '# original agent'
        Test-Path -LiteralPath (Join-Path $fixture.Target $canonicalPath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].component |
            Should -Be 'agents/hve-core/rpi-agent.md'
    }

    It 'Keeps a legacy component at its original path and key with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        $component = 'agents/rpi-agent.md'
        $collisions = Join-Path $fixture.Root 'collisions.txt'
        Set-Content -LiteralPath $collisions -Value $component -NoNewline

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @($component) -Environment @{
            PREVIEW_UPGRADE = 'true'
            KEEP_EXISTING = 'true'
            COLLISIONS_FILE = $collisions
        }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Not -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))"
        $preview | Should -Match '(?m)^SUMMARY_LAYOUT_MIGRATIONS=0$'

        Invoke-BashUpgrade -Fixture $fixture -Component @($component) -Environment @{
            KEEP_EXISTING = 'true'
            COLLISIONS_FILE = $collisions
        } | Out-Null
        $LASTEXITCODE | Should -Be 0
        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -Be '# original agent'
        Test-Path -LiteralPath (Join-Path $fixture.Target $canonicalPath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].component |
            Should -Be 'agents/hve-core/rpi-agent.md'
    }

    It 'Keeps a legacy skill alias without authorizing an unowned flat file with PowerShell' {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/skills/rpi/rpi/SKILL.md'
        $canonicalPath = '.github/skills/rpi/SKILL.md'
        Set-FixtureFile -Root $fixture.Target -Relative $canonicalPath -Content '# unowned flat'
        $manifest = Get-UpgradeManifest -Fixture $fixture
        $manifest.files = [ordered]@{
            $legacyPath = $manifest.files[$legacyPath]
        }
        $manifest.selection.components = @('skills/rpi/rpi')
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline
        $legacyBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $legacyPath))
        $flatBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $canonicalPath))

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -PreviewUpgrade -KeepExisting -Collisions @('skills/rpi/rpi')
        $preview | Should -Not -Match 'DELTA=layout_migration'

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -KeepExisting -Collisions @('skills/rpi/rpi') | Out-Null

        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $legacyPath)) |
            Should -Be $legacyBytes
        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $canonicalPath)) |
            Should -Be $flatBytes
        @((Get-UpgradeManifest -Fixture $fixture).files.Keys) | Should -Be @($legacyPath)
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].component |
            Should -Be 'skills/rpi/rpi'
    }

    It 'Keeps a legacy skill alias without authorizing an unowned flat file with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/skills/rpi/rpi/SKILL.md'
        $canonicalPath = '.github/skills/rpi/SKILL.md'
        Set-FixtureFile -Root $fixture.Target -Relative $canonicalPath -Content '# unowned flat'
        $manifest = Get-UpgradeManifest -Fixture $fixture
        $manifest.files = [ordered]@{
            $legacyPath = $manifest.files[$legacyPath]
        }
        $manifest.selection.components = @('skills/rpi/rpi')
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline
        $legacyBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $legacyPath))
        $flatBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $canonicalPath))
        $collisions = Join-Path $fixture.Root 'legacy-collisions.txt'
        Set-Content -LiteralPath $collisions -Value 'skills/rpi/rpi' -NoNewline

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') -Environment @{
            PREVIEW_UPGRADE = 'true'
            KEEP_EXISTING = 'true'
            COLLISIONS_FILE = $collisions
        }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Not -Match 'DELTA=layout_migration'

        Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') -Environment @{
            KEEP_EXISTING = 'true'
            COLLISIONS_FILE = $collisions
        } | Out-Null
        $LASTEXITCODE | Should -Be 0

        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $legacyPath)) |
            Should -Be $legacyBytes
        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $canonicalPath)) |
            Should -Be $flatBytes
        @((Get-UpgradeManifest -Fixture $fixture).files.Keys) | Should -Be @($legacyPath)
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].component |
            Should -Be 'skills/rpi/rpi'
    }

    It 'Keeps an ejected legacy component at its original path and key with PowerShell' {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        $component = 'agents/rpi-agent.md'
        $manifest = Get-UpgradeManifest -Fixture $fixture
        $manifest.files[$legacyPath].status = 'ejected'
        $manifest.files[$legacyPath].ejectedAt = '2026-01-01T00:00:00Z'
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture -Component @($component) -PreviewUpgrade
        $preview | Should -Match "DELTA=ejected\|PATH=$([regex]::Escape($legacyPath))"
        $preview | Should -Not -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))"
        Invoke-PowerShellUpgrade -Fixture $fixture -Component @($component) | Out-Null

        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -Be '# original agent'
        Test-Path -LiteralPath (Join-Path $fixture.Target $canonicalPath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].status | Should -Be 'ejected'
    }

    It 'Keeps an ejected legacy component at its original path and key with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        $component = 'agents/rpi-agent.md'
        $manifest = Get-UpgradeManifest -Fixture $fixture
        $manifest.files[$legacyPath].status = 'ejected'
        $manifest.files[$legacyPath].ejectedAt = '2026-01-01T00:00:00Z'
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @($component) `
            -Environment @{ PREVIEW_UPGRADE = 'true' }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Match "DELTA=ejected\|PATH=$([regex]::Escape($legacyPath))"
        $preview | Should -Not -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))"
        Invoke-BashUpgrade -Fixture $fixture -Component @($component) | Out-Null
        $LASTEXITCODE | Should -Be 0

        Get-Content -LiteralPath (Join-Path $fixture.Target $legacyPath) -Raw |
            Should -Be '# original agent'
        Test-Path -LiteralPath (Join-Path $fixture.Target $canonicalPath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$legacyPath].status | Should -Be 'ejected'
    }

    It 'Reports and applies an unchanged same-version legacy move with PowerShell' {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        Set-FixtureFile -Root $fixture.Source `
            -Relative 'plugins/base/agents/rpi-agent.agent.md' -Content '# original agent'

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture `
            -Component @('agents/rpi-agent.md') -PreviewUpgrade
        $preview | Should -Match '(?m)^VERSION_CHANGED=false$'
        $preview | Should -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))\|PATH=$([regex]::Escape($canonicalPath))"
        $preview | Should -Match '(?m)^UPGRADE_HAS_CHANGES=true$'
        $preview | Should -Match '(?m)^SUMMARY_LAYOUT_MIGRATIONS=1$'

        Invoke-PowerShellUpgrade -Fixture $fixture -Component @('agents/rpi-agent.md') | Out-Null
        Test-Path -LiteralPath (Join-Path $fixture.Target $legacyPath) | Should -BeFalse
        Get-Content -LiteralPath (Join-Path $fixture.Target $canonicalPath) -Raw |
            Should -Be '# original agent'
        (Get-UpgradeManifest -Fixture $fixture).files.Keys | Should -Contain $canonicalPath
    }

    It 'Reports and applies an unchanged same-version legacy move with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $legacyPath = '.github/agents/hve-core/rpi-agent.agent.md'
        $canonicalPath = '.github/agents/rpi-agent.agent.md'
        Set-FixtureFile -Root $fixture.Source `
            -Relative 'plugins/base/agents/rpi-agent.agent.md' -Content '# original agent'

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @('agents/rpi-agent.md') `
            -Environment @{ PREVIEW_UPGRADE = 'true' }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Match '(?m)^VERSION_CHANGED=false$'
        $preview | Should -Match "DELTA=layout_migration\|FROM=$([regex]::Escape($legacyPath))\|PATH=$([regex]::Escape($canonicalPath))"
        $preview | Should -Match '(?m)^UPGRADE_HAS_CHANGES=true$'
        $preview | Should -Match '(?m)^SUMMARY_LAYOUT_MIGRATIONS=1$'

        Invoke-BashUpgrade -Fixture $fixture -Component @('agents/rpi-agent.md') | Out-Null
        $LASTEXITCODE | Should -Be 0
        Test-Path -LiteralPath (Join-Path $fixture.Target $legacyPath) | Should -BeFalse
        Get-Content -LiteralPath (Join-Path $fixture.Target $canonicalPath) -Raw |
            Should -Be '# original agent'
        (Get-UpgradeManifest -Fixture $fixture).files.Keys | Should -Contain $canonicalPath
    }

    It 'Retains a retired file inside a surviving legacy skill with PowerShell' {
        $fixture = New-LayoutMigrationFixture
        $obsoletePath = Add-RetiredLegacySkillFile -Fixture $fixture
        $flatObsoletePath = '.github/skills/rpi/references/obsolete.md'

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture `
            -Component @('skills/rpi') -PreviewUpgrade
        $preview | Should -Match "DELTA=retired_unchanged\|PATH=$([regex]::Escape($obsoletePath))"
        $preview | Should -Not -Match "layout_migration.*$([regex]::Escape($obsoletePath))"
        Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') | Out-Null

        Get-Content -LiteralPath (Join-Path $fixture.Target $obsoletePath) -Raw | Should -Be '# obsolete'
        Test-Path -LiteralPath (Join-Path $fixture.Target $flatObsoletePath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$obsoletePath].component |
            Should -Be 'skills/rpi/rpi'
    }

    It 'Retains a retired file inside a surviving legacy skill with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-LayoutMigrationFixture
        $obsoletePath = Add-RetiredLegacySkillFile -Fixture $fixture
        $flatObsoletePath = '.github/skills/rpi/references/obsolete.md'

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -Environment @{ PREVIEW_UPGRADE = 'true' }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Match "DELTA=retired_unchanged\|PATH=$([regex]::Escape($obsoletePath))"
        $preview | Should -Not -Match "layout_migration.*$([regex]::Escape($obsoletePath))"
        Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') | Out-Null
        $LASTEXITCODE | Should -Be 0

        Get-Content -LiteralPath (Join-Path $fixture.Target $obsoletePath) -Raw | Should -Be '# obsolete'
        Test-Path -LiteralPath (Join-Path $fixture.Target $flatObsoletePath) | Should -BeFalse
        (Get-UpgradeManifest -Fixture $fixture).files[$obsoletePath].component |
            Should -Be 'skills/rpi/rpi'
    }

    It 'Preserves Windows drive and UNC common ancestor roots' -Skip:(-not $IsWindows) {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile(
            $script:PowerShellScript,
            [ref]$tokens,
            [ref]$errors
        )
        $definition = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                $node.Name -eq 'Get-CommonAncestor'
            }, $true)

        $drive = & ([scriptblock]::Create(@"
$($definition.Extent.Text)
Get-CommonAncestor -Left 'C:\Users\alice' -Right 'c:\users\alice\quarantine'
"@))
        $unc = & ([scriptblock]::Create(@"
$($definition.Extent.Text)
Get-CommonAncestor -Left '\\server\share\Users\alice' -Right '\\SERVER\SHARE\users\alice\quarantine'
"@))

        $drive | Should -Be 'C:\Users\alice'
        $unc | Should -Be '\\server\share\Users\alice'
    }
}

Describe 'component upgrade preview' -Tag 'Unit' {
    BeforeEach {
        $script:fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $script:fixture
    }

    It 'Detects all same-version file deltas and supplemental opt-in moves' {
        $output = Invoke-PowerShellUpgrade -Fixture $script:fixture -PreviewUpgrade

        $output | Should -Match 'DELTA=addition\|PATH=\.github/agents/core/addition\.agent\.md'
        $output | Should -Match 'DELTA=replacement\|PATH=\.github/agents/core/replacement\.agent\.md'
        $output | Should -Match 'DELTA=unchanged\|PATH=\.github/agents/core/unchanged\.agent\.md'
        $output | Should -Match 'DELTA=user_modified\|PATH=\.github/agents/core/user-modified\.agent\.md\|.*SCOPE=desired'
        $output | Should -Match 'DELTA=ejected\|PATH=\.github/agents/core/ejected\.agent\.md\|.*SCOPE=desired'
        $output | Should -Match 'DELTA=missing\|PATH=\.github/agents/core/missing\.agent\.md\|.*SCOPE=desired'
        $output | Should -Match 'DELTA=unowned_collision\|PATH=\.github/agents/core/unowned\.agent\.md'
        $output | Should -Match 'DELTA=retired_unchanged\|PATH=\.github/agents/core/retired\.agent\.md'
        $output | Should -Match 'DELTA=user_modified\|PATH=\.github/agents/core/retired-user\.agent\.md\|.*SCOPE=retired'
        $output | Should -Match 'DELTA=ejected\|PATH=\.github/agents/core/retired-ejected\.agent\.md\|.*SCOPE=retired'
        $output | Should -Match 'DELTA=missing\|PATH=\.github/agents/core/retired-missing\.agent\.md\|.*SCOPE=retired'
        $output | Should -Match 'DELTA=retired_unchanged\|PATH=\.github/skills/experimental/caveman/SKILL\.md\|.*OPT_IN=hve-experimentation'
        $output | Should -Match '(?m)^INSTALLED_VERSION=3\.2\.2$'
        $output | Should -Match '(?m)^SOURCE_VERSION=3\.2\.2$'
        $output | Should -Match '(?m)^VERSION_CHANGED=false$'
        $output | Should -Match '(?m)^UPGRADE_HAS_CHANGES=true$'
        $output | Should -Match '(?m)^SUMMARY_ADDITIONS=1$'
        $output | Should -Match '(?m)^SUMMARY_REPLACEMENTS=1$'
        $output | Should -Match '(?m)^SUMMARY_UNCHANGED=1$'
        $output | Should -Match '(?m)^SUMMARY_RETIRED_UNCHANGED=2$'
        $output | Should -Match '(?m)^SUMMARY_USER_MODIFIED=2$'
        $output | Should -Match '(?m)^SUMMARY_EJECTED=2$'
        $output | Should -Match '(?m)^SUMMARY_MISSING=2$'
        $output | Should -Match '(?m)^SUMMARY_UNOWNED_COLLISIONS=1$'
        $output | Should -Match '(?m)^SUMMARY_MOVED_TO_OPT_IN=1$'
    }

    It 'Writes zero files in preview mode including when cleanup is requested' {
        $before = Get-TargetSnapshot -Fixture $script:fixture

        Invoke-PowerShellUpgrade -Fixture $script:fixture -PreviewUpgrade -RetireUnchanged `
            -RetirePath @($script:fixture.RetiredPath) -QuarantineDir 'reviewed' | Out-Null

        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $before
        Test-Path -LiteralPath (Join-Path $script:fixture.Target 'reviewed') | Should -BeFalse
    }

    It 'Reports a clean same-version install as no work' {
        $clean = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $clean
        $cleanSource = $clean.SourceContent[$clean.Components.Replacement]
        Set-FixtureFile -Root $clean.Target -Relative $clean.SourcePaths[$clean.Components.Replacement] -Content $cleanSource
        $manifest = Get-UpgradeManifest -Fixture $clean
        $manifest.files[$clean.SourcePaths[$clean.Components.Replacement]] = New-Entry `
            -Component $clean.Components.Replacement -Content $cleanSource
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $clean.Target '.hve-tracking.json') -NoNewline

        $output = Invoke-PowerShellUpgrade -Fixture $clean -PreviewUpgrade `
            -Component @($clean.Components.Replacement, $clean.Components.Unchanged)

        $output | Should -Match '(?m)^UPGRADE_HAS_CHANGES=true$' -Because 'retired records remain eligible for reviewed cleanup'
        $output | Should -Not -Match 'DELTA=(addition|replacement|unowned_collision)'
    }

    It 'Does not report file changes for a version-only update with identical desired bytes' {
        $clean = New-UpgradeFixture
        $component = $clean.Components.Unchanged
        $path = $clean.SourcePaths[$component]
        $content = $clean.SourceContent[$component]
        Set-FixtureFile -Root $clean.Target -Relative $path -Content $content
        $manifest = [ordered]@{
            schemaVersion = 2
            source        = 'microsoft/hve-core'
            version       = '3.2.1'
            installed     = '2026-01-01T00:00:00Z'
            selection     = @{ profile = 'custom'; components = @($component) }
            files         = @{
                $path = New-Entry -Component $component -Content $content -Version '3.2.1'
            }
        }
        $manifest | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $clean.Target '.hve-tracking.json') -NoNewline

        $output = Invoke-PowerShellUpgrade -Fixture $clean -Component @($component) -PreviewUpgrade

        $output | Should -Match 'DELTA=unchanged'
        $output | Should -Match '(?m)^VERSION_CHANGED=true$'
        $output | Should -Match '(?m)^UPGRADE_HAS_CHANGES=false$'
    }

    It 'Enforces the schema gate in preview mode before writing' {
        $legacy = Join-Path $script:fixture.Target '.hve-tracking.json'
        @{ source = 'microsoft/hve-core'; version = '3.2.2'; package = 'hve-core'; files = @{} } |
            ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $legacy -NoNewline
        $before = [System.IO.File]::ReadAllBytes($legacy)

        { Invoke-PowerShellUpgrade -Fixture $script:fixture -PreviewUpgrade } |
            Should -Throw -ExpectedMessage '*clean reinstall*'
        [System.IO.File]::ReadAllBytes($legacy) | Should -Be $before
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/agents/core/addition.agent.md') |
            Should -BeFalse
    }
}

Describe 'component upgrade preservation and cleanup' -Tag 'Unit' {
    BeforeEach {
        $script:fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $script:fixture
    }

    It 'Keeps retired files and tracking entries without cleanup' {
        $beforeRetired = Get-Content -LiteralPath (Join-Path $script:fixture.Target $script:fixture.RetiredPath) -Raw
        Invoke-PowerShellUpgrade -Fixture $script:fixture | Out-Null

        Get-Content -LiteralPath (Join-Path $script:fixture.Target $script:fixture.RetiredPath) -Raw |
            Should -Be $beforeRetired
        (Get-UpgradeManifest -Fixture $script:fixture).files.ContainsKey($script:fixture.RetiredPath) |
            Should -BeTrue
    }

    It 'Preserves desired modified and ejected files and never enables opt-in content' {
        $userPath = $script:fixture.SourcePaths[$script:fixture.Components.UserModified]
        $ejectedPath = $script:fixture.SourcePaths[$script:fixture.Components.Ejected]
        $unownedPath = $script:fixture.SourcePaths[$script:fixture.Components.Unowned]
        $output = Invoke-PowerShellUpgrade -Fixture $script:fixture -PreserveModified

        $output | Should -Match "Skipped modified: $([regex]::Escape($userPath))"
        $output | Should -Match "Skipped ejected: $([regex]::Escape($ejectedPath))"
        $output | Should -Match "Skipped unowned collision: $([regex]::Escape($unownedPath))"
        Get-Content -LiteralPath (Join-Path $script:fixture.Target $userPath) -Raw | Should -Be '# user edit'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target $ejectedPath) -Raw | Should -Be '# user owned'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target $unownedPath) -Raw |
            Should -Be '# unowned collision'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target $script:fixture.MovedPath) -Raw |
            Should -Be '# moved and stable'
        (Get-UpgradeManifest -Fixture $script:fixture).files.Keys |
            Should -Not -Contain $unownedPath
        @((Get-UpgradeManifest -Fixture $script:fixture).selection.components) |
            Should -Contain $script:fixture.Components.Moved
    }

    It 'Overwrites a tracked modification only when explicitly accepted' {
        $path = $script:fixture.SourcePaths[$script:fixture.Components.UserModified]

        Invoke-PowerShellUpgrade -Fixture $script:fixture -PreserveModified -AcceptModified @($path) | Out-Null

        Get-Content -LiteralPath (Join-Path $script:fixture.Target $path) -Raw |
            Should -Be $script:fixture.SourceContent[$script:fixture.Components.UserModified]
    }

    It 'Declines empty reviewed cleanup without writing' {
        $component = @($script:fixture.Components.Unchanged)
        $manifestBefore = Get-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json') -Raw
        $snapshotBefore = Get-TargetSnapshot -Fixture $script:fixture

        $output = Invoke-PowerShellUpgrade -Fixture $script:fixture -Component $component -RetireUnchanged

        $output | Should -Match 'No retired files selected for cleanup'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json') -Raw |
            Should -Be $manifestBefore
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshotBefore
    }

    It 'Refuses retired paths unless cleanup is explicitly enabled' {
        $snapshot = Get-TargetSnapshot -Fixture $script:fixture

        { Invoke-PowerShellUpgrade -Fixture $script:fixture -RetirePath @($script:fixture.RetiredPath) } |
            Should -Throw -ExpectedMessage '*requires RetireUnchanged*'
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshot
    }

    It 'Quarantines only the reviewed unchanged retired file and leaves other records intact' {
        $otherRetired = $script:fixture.MovedPath
        $quarantine = Join-Path $script:fixture.Target 'reviewed-quarantine'

        $output = Invoke-PowerShellUpgrade -Fixture $script:fixture `
            -Component @($script:fixture.Components.Unchanged) `
            -RetireUnchanged -RetirePath @($script:fixture.RetiredPath) `
            -QuarantineDir $quarantine

        $output | Should -Match 'QUARANTINE_DIR='
        $output | Should -Match 'Quarantined'
        Test-Path -LiteralPath (Join-Path $script:fixture.Target $script:fixture.RetiredPath) | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $quarantine $script:fixture.RetiredPath) | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $quarantine 'quarantine-manifest.json') | Should -BeTrue
        $manifest = Get-UpgradeManifest -Fixture $script:fixture
        $manifest.files.ContainsKey($script:fixture.RetiredPath) | Should -BeFalse
        $manifest.files.ContainsKey($otherRetired) | Should -BeTrue
        $quarantineManifest = Get-Content -LiteralPath (Join-Path $quarantine 'quarantine-manifest.json') -Raw |
            ConvertFrom-Json
        $quarantineManifest.sourceVersion | Should -Be '3.2.2'
        @($quarantineManifest.files.originalPath) | Should -Be @($script:fixture.RetiredPath)
        @($quarantineManifest.files.sha256) | Should -Be @(Get-TextSha256 -Value '# retired stable')
    }

    It 'Refuses modified, ejected, unowned, active, and missing retirement paths before writing' -ForEach @(
        @{ Case = 'modified'; Select = 'RetiredUserPath'; Error = '*modified*' }
        @{ Case = 'ejected'; Select = 'RetiredEjectPath'; Error = '*not managed*' }
        @{ Case = 'active'; Select = 'Active'; Error = '*still desired*' }
        @{ Case = 'missing'; Select = 'RetiredMissPath'; Error = '*regular file*' }
        @{ Case = 'unowned'; Select = 'Unowned'; Error = '*not tracked*' }
    ) {
        $path = switch ($Select) {
            'Active' { $script:fixture.SourcePaths[$script:fixture.Components.Unchanged] }
            'Unowned' { '.github/agents/core/not-tracked.agent.md' }
            default { $script:fixture.$Select }
        }
        $snapshot = Get-TargetSnapshot -Fixture $script:fixture

        { Invoke-PowerShellUpgrade -Fixture $script:fixture `
                -Component @($script:fixture.Components.Unchanged) `
                -RetireUnchanged -RetirePath @($path) } |
            Should -Throw -ExpectedMessage $Error
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshot
    }

    It 'Refuses an active mapped legacy path while quarantining an obsolete sibling with PowerShell' {
        $case = New-BlockedLegacySkillFixture
        $fixture = $case.Fixture
        $before = Get-TargetSnapshot -Fixture $fixture
        $activeBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.ActivePath))
        $flatBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.FlatPath))

        $preview = Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -PreviewUpgrade
        $preview | Should -Match `
            "DELTA=unowned_collision\|PATH=$([regex]::Escape($case.FlatPath))"
        $preview | Should -Match `
            "DELTA=retired_unchanged\|PATH=$([regex]::Escape($case.ObsoletePath))"

        { Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
                -PreviewUpgrade `
                -RetireUnchanged `
                -RetirePath @($case.ActivePath, $case.ObsoletePath) } |
            Should -Throw -ExpectedMessage '*still active*'
        { Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
                -RetireUnchanged `
                -RetirePath @($case.ActivePath, $case.ObsoletePath) } |
            Should -Throw -ExpectedMessage '*still active*'
        Get-TargetSnapshot -Fixture $fixture | Should -Be $before

        $quarantine = Join-Path $fixture.Target 'reviewed'
        Invoke-PowerShellUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -RetireUnchanged -RetirePath @($case.ObsoletePath) `
            -QuarantineDir $quarantine | Out-Null

        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.ActivePath)) |
            Should -Be $activeBytes
        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.FlatPath)) |
            Should -Be $flatBytes
        Test-Path -LiteralPath (Join-Path $fixture.Target $case.ObsoletePath) | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $quarantine $case.ObsoletePath) | Should -BeTrue
        @((Get-UpgradeManifest -Fixture $fixture).files.Keys) | Should -Be @($case.ActivePath)
    }

    It 'Refuses an active mapped legacy path while quarantining an obsolete sibling with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $case = New-BlockedLegacySkillFixture
        $fixture = $case.Fixture
        $before = Get-TargetSnapshot -Fixture $fixture
        $activeBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.ActivePath))
        $flatBytes = [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.FlatPath))
        $retireFile = Join-Path $fixture.Root 'retire-mixed.txt'
        Set-Content -LiteralPath $retireFile `
            -Value (@($case.ActivePath, $case.ObsoletePath) -join "`n") -NoNewline

        $preview = Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -Environment @{ PREVIEW_UPGRADE = 'true' }
        $LASTEXITCODE | Should -Be 0 -Because $preview
        $preview | Should -Match `
            "DELTA=unowned_collision\|PATH=$([regex]::Escape($case.FlatPath))"
        $preview | Should -Match `
            "DELTA=retired_unchanged\|PATH=$([regex]::Escape($case.ObsoletePath))"

        $blockedPreview = Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -Environment @{
                PREVIEW_UPGRADE = 'true'
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $retireFile
            }
        $LASTEXITCODE | Should -Not -Be 0
        $blockedPreview | Should -Match 'still active'
        $blocked = Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -Environment @{
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $retireFile
            }
        $LASTEXITCODE | Should -Not -Be 0
        $blocked | Should -Match 'still active'
        Get-TargetSnapshot -Fixture $fixture | Should -Be $before

        Set-Content -LiteralPath $retireFile -Value $case.ObsoletePath -NoNewline
        $quarantine = Join-Path $fixture.Target 'reviewed'
        Invoke-BashUpgrade -Fixture $fixture -Component @('skills/rpi') `
            -Environment @{
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $retireFile
                QUARANTINE_DIR = $quarantine
            } | Out-Null
        $LASTEXITCODE | Should -Be 0

        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.ActivePath)) |
            Should -Be $activeBytes
        [System.IO.File]::ReadAllBytes((Join-Path $fixture.Target $case.FlatPath)) |
            Should -Be $flatBytes
        Test-Path -LiteralPath (Join-Path $fixture.Target $case.ObsoletePath) | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $quarantine $case.ObsoletePath) | Should -BeTrue
        @((Get-UpgradeManifest -Fixture $fixture).files.Keys) | Should -Be @($case.ActivePath)
    }

    It 'Refuses a linked retired file without changing the target' {
        $outside = Join-Path $script:fixture.Root 'outside.txt'
        Set-Content -LiteralPath $outside -Value '# outside' -NoNewline
        $retired = Join-Path $script:fixture.Target $script:fixture.RetiredPath
        Remove-Item -LiteralPath $retired -Force
        try {
            New-Item -ItemType SymbolicLink -Path $retired -Target $outside -ErrorAction Stop | Out-Null
        }
        catch {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }
        $snapshot = Get-TargetSnapshot -Fixture $script:fixture

        { Invoke-PowerShellUpgrade -Fixture $script:fixture `
                -Component @($script:fixture.Components.Unchanged) `
                -RetireUnchanged -RetirePath @($script:fixture.RetiredPath) } |
            Should -Throw -ExpectedMessage '*resolves through a link*'
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshot
        Get-Content -LiteralPath $outside -Raw | Should -Be '# outside'
    }

    It 'Refuses an absolutely addressed linked quarantine directory before any write' {
        $outside = Join-Path $script:fixture.Root 'quarantine-outside'
        New-Item -ItemType Directory -Path $outside -Force | Out-Null
        $link = Join-Path $script:fixture.Target 'linked-quarantine'
        try {
            New-Item -ItemType SymbolicLink -Path $link -Target $outside -ErrorAction Stop | Out-Null
        }
        catch {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }
        $snapshot = Get-TargetSnapshot -Fixture $script:fixture

        { Invoke-PowerShellUpgrade -Fixture $script:fixture `
                -Component @($script:fixture.Components.Unchanged) `
                -RetireUnchanged -RetirePath @($script:fixture.RetiredPath) `
                -QuarantineDir $link } |
            Should -Throw -ExpectedMessage '*resolves through a link*'
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshot
    }

    It 'Preserves pre-existing empty quarantine subdirectories after success' {
        $quarantine = Join-Path $script:fixture.Target 'reviewed-quarantine'
        $empty = Join-Path $quarantine 'pre-existing-empty'
        New-Item -ItemType Directory -Path $empty -Force | Out-Null

        Invoke-PowerShellUpgrade -Fixture $script:fixture `
            -Component @($script:fixture.Components.Unchanged) `
            -RetireUnchanged -RetirePath @($script:fixture.RetiredPath) `
            -QuarantineDir $quarantine | Out-Null

        Test-Path -LiteralPath $empty -PathType Container | Should -BeTrue
        @(Get-ChildItem -LiteralPath $empty -Force) | Should -BeNullOrEmpty
    }

    It 'Refuses quarantine destinations inside .github discovery' {
        $snapshot = Get-TargetSnapshot -Fixture $script:fixture

        { Invoke-PowerShellUpgrade -Fixture $script:fixture `
                -Component @($script:fixture.Components.Unchanged) `
                -RetireUnchanged -RetirePath @($script:fixture.RetiredPath) `
                -QuarantineDir '.github/quarantine' } |
            Should -Throw -ExpectedMessage '*must not be inside .github*'
        Get-TargetSnapshot -Fixture $script:fixture | Should -Be $snapshot
    }
}

Describe 'component upgrade rollback and idempotence' -Tag 'Unit' {
    It 'Restores created files, overwritten files, and the manifest after a real copy failure' {
        $fixture = New-UpgradeFixture
        $manifest = [ordered]@{
            schemaVersion = 2
            source = 'microsoft/hve-core'
            version = '3.2.2'
            installed = '2026-01-01T00:00:00Z'
            selection = @{ profile = 'custom'; components = @($fixture.Components.Replaced) }
            files = [ordered]@{}
        }
        Set-FixtureFile -Root $fixture.Target `
            -Relative $fixture.SourcePaths[$fixture.Components.Replaced] -Content '# old replacement'
        $manifest.files[$fixture.SourcePaths[$fixture.Components.Replaced]] = New-Entry `
            -Component $fixture.Components.Replaced -Content '# old replacement'
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline
        New-Item -ItemType Directory -Path (Join-Path $fixture.Target $fixture.SourcePaths[$fixture.Components.Blocked]) -Force |
            Out-Null
        $snapshot = Get-TargetSnapshot -Fixture $fixture

        $failure = $null
        try {
            Invoke-PowerShellUpgrade -Fixture $fixture -Component @(
                $fixture.Components.Created,
                $fixture.Components.Replaced,
                $fixture.Components.Blocked
            ) -AcceptModified @($fixture.SourcePaths[$fixture.Components.Blocked])
        }
        catch {
            $failure = $_
        }
        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -Match 'not a regular file'
        $failure.Exception.Message | Should -Not -Match 'Rollback also failed'

        Get-TargetSnapshot -Fixture $fixture | Should -Be $snapshot
        Get-Content -LiteralPath (Join-Path $fixture.Target $fixture.SourcePaths[$fixture.Components.Replaced]) -Raw |
            Should -Be '# old replacement'
    }

    It 'Does not roll back a competing file created before a PowerShell write' {
        $fixture = New-UpgradeFixture
        Initialize-EmptyUpgradeManifest -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Created]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $targetParent = Split-Path -Parent $targetPath
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $manifestBefore = [System.IO.File]::ReadAllBytes($manifestPath)
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes('competing writer')
        $realNewItem = Get-Command -Name New-Item -CommandType Cmdlet
        $env:HVE_TEST_COLLISION_PARENT = [System.IO.Path]::GetFullPath($targetParent)
        $env:HVE_TEST_COLLISION_PATH = [System.IO.Path]::GetFullPath($targetPath)
        Mock New-Item {
            & $realNewItem @PesterBoundParameters
            $createdPath = [System.IO.Path]::GetFullPath([string]$Path)
            if ($createdPath -ceq $env:HVE_TEST_COLLISION_PARENT) {
                [System.IO.File]::WriteAllBytes($env:HVE_TEST_COLLISION_PATH, $winnerBytes)
            }
        }

        $failure = $null
        try {
            Invoke-PowerShellUpgrade -Fixture $fixture -Component @($fixture.Components.Created)
        }
        catch {
            $failure = $_
        }

        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -Not -Match 'Rollback also failed'
        [System.IO.File]::ReadAllBytes($targetPath) | Should -Be $winnerBytes
        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $manifestBefore
        Remove-Item Env:HVE_TEST_COLLISION_PARENT -ErrorAction SilentlyContinue
        Remove-Item Env:HVE_TEST_COLLISION_PATH -ErrorAction SilentlyContinue
    }

    It 'Does not roll back a competing file created before a Bash write' `
        -Skip:(-not $script:BashAvailable -or $IsWindows) {
        $fixture = New-UpgradeFixture
        Initialize-EmptyUpgradeManifest -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Created]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $targetParent = Split-Path -Parent $targetPath
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $manifestBefore = [System.IO.File]::ReadAllBytes($manifestPath)
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes('competing writer')
        $realMkdir = (& bash -c 'command -v mkdir' | Out-String).Trim()
        $bin = New-BashCommandWrapper -Fixture $fixture -Name 'mkdir' -Body @(
            '"$HVE_TEST_REAL_MKDIR" "$@"'
            'status=$?'
            'for argument in "$@"; do'
            '  if [[ "$argument" == "$HVE_TEST_COLLISION_PARENT" &&'
            '      ! -e "$HVE_TEST_COLLISION_PATH" ]]; then'
            '    printf %s "$HVE_TEST_COLLISION_CONTENT" >"$HVE_TEST_COLLISION_PATH"'
            '  fi'
            'done'
            'exit "$status"'
        )

        $output = Invoke-BashUpgrade -Fixture $fixture -Component @($fixture.Components.Created) `
            -Environment @{
                PATH = "$bin$([System.IO.Path]::PathSeparator)$env:PATH"
                HVE_TEST_REAL_MKDIR = $realMkdir
                HVE_TEST_COLLISION_PARENT = $targetParent
                HVE_TEST_COLLISION_PATH = $targetPath
                HVE_TEST_COLLISION_CONTENT = 'competing writer'
            }
        $LASTEXITCODE | Should -Not -Be 0 -Because $output
        [System.IO.File]::ReadAllBytes($targetPath) | Should -Be $winnerBytes
        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $manifestBefore
    }

    It 'Preserves a competing PowerShell tracking update during a failing transaction' {
        $fixture = New-UpgradeFixture
        Initialize-EmptyUpgradeManifest -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Created]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $targetParent = Split-Path -Parent $targetPath
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $winnerText = '{"schemaVersion":2,"source":"winner","version":"9","selection":{"profile":"winner","components":[]},"files":{}}'
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes($winnerText)
        $realNewItem = Get-Command -Name New-Item -CommandType Cmdlet
        $env:HVE_TEST_COLLISION_PARENT = [System.IO.Path]::GetFullPath($targetParent)
        $env:HVE_TEST_WINNING_MANIFEST = [System.IO.Path]::GetFullPath($manifestPath)
        Mock New-Item {
            & $realNewItem @PesterBoundParameters
            $createdPath = [System.IO.Path]::GetFullPath([string]$Path)
            if ($createdPath -ceq $env:HVE_TEST_COLLISION_PARENT) {
                [System.IO.File]::WriteAllBytes($env:HVE_TEST_WINNING_MANIFEST, $winnerBytes)
            }
        }

        { Invoke-PowerShellUpgrade -Fixture $fixture `
                -Component @($fixture.Components.Created) } |
            Should -Throw -ExpectedMessage '*changed after transaction planning*'

        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $winnerBytes
        Test-Path -LiteralPath $targetPath | Should -BeFalse
        Remove-Item Env:HVE_TEST_COLLISION_PARENT -ErrorAction SilentlyContinue
        Remove-Item Env:HVE_TEST_WINNING_MANIFEST -ErrorAction SilentlyContinue
    }

    It 'Preserves a competing Bash tracking update during a failing transaction' `
        -Skip:(-not $script:BashAvailable -or $IsWindows) {
        $fixture = New-UpgradeFixture
        Initialize-EmptyUpgradeManifest -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Created]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $targetParent = Split-Path -Parent $targetPath
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $winnerText = '{"schemaVersion":2,"source":"winner","version":"9","selection":{"profile":"winner","components":[]},"files":{}}'
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes($winnerText)
        $realMkdir = (& bash -c 'command -v mkdir' | Out-String).Trim()
        $bin = New-BashCommandWrapper -Fixture $fixture -Name 'mkdir' -Body @(
            '"$HVE_TEST_REAL_MKDIR" "$@"'
            'status=$?'
            'for argument in "$@"; do'
            '  if [[ "$argument" == "$HVE_TEST_COLLISION_PARENT" &&'
            '      ! -e "$HVE_TEST_WINNING_MARKER" ]]; then'
            '    printf %s "$HVE_TEST_WINNING_MANIFEST_CONTENT" >"$HVE_TEST_WINNING_MANIFEST"'
            '    : >"$HVE_TEST_WINNING_MARKER"'
            '  fi'
            'done'
            'exit "$status"'
        )
        $winnerMarker = Join-Path $fixture.Root 'winning-manifest-written'

        $output = Invoke-BashUpgrade -Fixture $fixture -Component @($fixture.Components.Created) `
            -Environment @{
                PATH = "$bin$([System.IO.Path]::PathSeparator)$env:PATH"
                HVE_TEST_REAL_MKDIR = $realMkdir
                HVE_TEST_COLLISION_PARENT = $targetParent
                HVE_TEST_WINNING_MANIFEST = $manifestPath
                HVE_TEST_WINNING_MANIFEST_CONTENT = $winnerText
                HVE_TEST_WINNING_MARKER = $winnerMarker
            }
        $LASTEXITCODE | Should -Not -Be 0 -Because $output
        $output | Should -Match 'changed after transaction planning'
        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $winnerBytes
        Test-Path -LiteralPath $targetPath | Should -BeFalse
    }

    It 'Preserves a tracked target changed before a PowerShell replacement' {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Replacement]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $manifestBefore = [System.IO.File]::ReadAllBytes($manifestPath)
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes('competing replacement')
        $realCopyItem = Get-Command -Name Copy-Item -CommandType Cmdlet
        $env:HVE_TEST_TARGET_PATH = [System.IO.Path]::GetFullPath($targetPath)
        Mock Copy-Item {
            & $realCopyItem @PesterBoundParameters
            $sourceFull = [System.IO.Path]::GetFullPath([string]$LiteralPath)
            $destinationFull = [System.IO.Path]::GetFullPath([string]$Destination)
            if ($sourceFull -ceq $env:HVE_TEST_TARGET_PATH -and
                $destinationFull -match '[\\/]file-\d+$') {
                [System.IO.File]::WriteAllBytes(
                    $env:HVE_TEST_TARGET_PATH,
                    [System.Text.UTF8Encoding]::new($false).GetBytes('competing replacement')
                )
            }
        }

        { Invoke-PowerShellUpgrade -Fixture $fixture `
                -Component @($fixture.Components.Replacement) } |
            Should -Throw -ExpectedMessage '*changed before the write*'

        [System.IO.File]::ReadAllBytes($targetPath) | Should -Be $winnerBytes
        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $manifestBefore
        Remove-Item Env:HVE_TEST_TARGET_PATH -ErrorAction SilentlyContinue
    }

    It 'Preserves a tracked target changed before a Bash replacement' `
        -Skip:(-not $script:BashAvailable -or $IsWindows) {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $targetRelative = $fixture.SourcePaths[$fixture.Components.Replacement]
        $targetPath = Join-Path $fixture.Target $targetRelative
        $manifestPath = Join-Path $fixture.Target '.hve-tracking.json'
        $manifestBefore = [System.IO.File]::ReadAllBytes($manifestPath)
        $winnerBytes = [System.Text.UTF8Encoding]::new($false).GetBytes('competing replacement')
        $realCp = (& bash -c 'command -v cp' | Out-String).Trim()
        $bin = New-BashCommandWrapper -Fixture $fixture -Name 'cp' -Body @(
            '"$HVE_TEST_REAL_CP" "$@"'
            'status=$?'
            'source="${@: -2:1}"'
            'destination="${@: -1}"'
            'if [[ "$status" -eq 0 &&'
            '      "$source" == "$HVE_TEST_TARGET_PATH" &&'
            '      "$destination" =~ /file-[0-9]+$ ]]; then'
            '  printf %s "$HVE_TEST_WINNING_CONTENT" >"$HVE_TEST_TARGET_PATH"'
            'fi'
            'exit "$status"'
        )

        $output = Invoke-BashUpgrade -Fixture $fixture `
            -Component @($fixture.Components.Replacement) `
            -Environment @{
                PATH = "$bin$([System.IO.Path]::PathSeparator)$env:PATH"
                HVE_TEST_REAL_CP = $realCp
                HVE_TEST_TARGET_PATH = $targetPath
                HVE_TEST_WINNING_CONTENT = 'competing replacement'
            }
        $LASTEXITCODE | Should -Not -Be 0 -Because $output
        $output | Should -Match 'changed before the write'
        [System.IO.File]::ReadAllBytes($targetPath) | Should -Be $winnerBytes
        [System.IO.File]::ReadAllBytes($manifestPath) | Should -Be $manifestBefore
    }

    It 'Restores a quarantined file when a later quarantine destination fails' {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $quarantine = Join-Path $fixture.Target 'rollback-quarantine'
        New-Item -ItemType Directory -Path (Join-Path $quarantine '.github/skills/experimental') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $quarantine '.github/skills/experimental/caveman') -Value 'obstruction' -NoNewline
        $snapshot = Get-TargetSnapshot -Fixture $fixture

        { Invoke-PowerShellUpgrade -Fixture $fixture `
                -Component @($fixture.Components.Unchanged) `
                -RetireUnchanged `
                -RetirePath @($fixture.RetiredPath, $fixture.MovedPath) `
                -QuarantineDir $quarantine } | Should -Throw

        Get-TargetSnapshot -Fixture $fixture | Should -Be $snapshot
        Test-Path -LiteralPath (Join-Path $fixture.Target $fixture.RetiredPath) | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $fixture.Target $fixture.MovedPath) | Should -BeTrue
    }

    It 'Preserves a recovery manifest created by a second writer after retirement' {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $quarantine = Join-Path $fixture.Target 'second-writer-quarantine'
        $recoveryManifest = Join-Path $quarantine 'quarantine-manifest.json'
        $trackingManifest = Join-Path $fixture.Target '.hve-tracking.json'
        $trackingBefore = [System.IO.File]::ReadAllBytes($trackingManifest)
        $secondWriterBytes = [System.Text.UTF8Encoding]::new($false).GetBytes('second writer manifest')

        $env:HVE_TEST_SECOND_WRITER_RETIRED = [System.IO.Path]::GetFullPath(
            (Join-Path $quarantine $fixture.RetiredPath)
        )
        $env:HVE_TEST_SECOND_WRITER_MANIFEST = [System.IO.Path]::GetFullPath($recoveryManifest)
        Mock Move-Item {
            [System.IO.File]::Move([string]$LiteralPath, [string]$Destination)
            $destinationFull = [System.IO.Path]::GetFullPath([string]$Destination)
            if ($destinationFull -ceq $env:HVE_TEST_SECOND_WRITER_RETIRED) {
                [System.IO.File]::WriteAllBytes(
                    $env:HVE_TEST_SECOND_WRITER_MANIFEST,
                    [System.Text.UTF8Encoding]::new($false).GetBytes('second writer manifest')
                )
            }
        }

        $failure = $null
        try {
            Invoke-PowerShellUpgrade -Fixture $fixture `
                -Component @($fixture.Components.Unchanged) `
                -RetireUnchanged -RetirePath @($fixture.RetiredPath) `
                -QuarantineDir $quarantine
        }
        catch {
            $failure = $_
        }

        $failure | Should -Not -BeNullOrEmpty
        $failure.Exception.Message | Should -Not -Match 'Rollback also failed'
        [System.IO.File]::ReadAllBytes($recoveryManifest) | Should -Be $secondWriterBytes
        [System.IO.File]::ReadAllBytes($trackingManifest) | Should -Be $trackingBefore
        Test-Path -LiteralPath (Join-Path $fixture.Target $fixture.RetiredPath) | Should -BeTrue
        Remove-Item Env:HVE_TEST_SECOND_WRITER_RETIRED -ErrorAction SilentlyContinue
        Remove-Item Env:HVE_TEST_SECOND_WRITER_MANIFEST -ErrorAction SilentlyContinue
    }

    It 'Preserves a Bash recovery manifest created by a second writer after retirement' `
        -Skip:(-not $script:BashAvailable -or $IsWindows) {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $quarantine = Join-Path $fixture.Target 'second-writer-quarantine'
        $retiredDestination = [System.IO.Path]::GetFullPath(
            (Join-Path $quarantine $fixture.RetiredPath)
        )
        $recoveryManifest = Join-Path $quarantine 'quarantine-manifest.json'
        $trackingManifest = Join-Path $fixture.Target '.hve-tracking.json'
        $trackingBefore = [System.IO.File]::ReadAllBytes($trackingManifest)
        $secondWriterBytes = [System.Text.UTF8Encoding]::new($false).GetBytes(
            'second writer manifest'
        )
        $realMv = (& bash -c 'command -v mv' | Out-String).Trim()
        $bin = New-BashCommandWrapper -Fixture $fixture -Name 'mv' -Body @(
            '"$HVE_TEST_REAL_MV" "$@"'
            'status=$?'
            'destination="${@: -1}"'
            'if [[ "$status" -eq 0 &&'
            '      "$destination" == "$HVE_TEST_SECOND_WRITER_RETIRED" ]]; then'
            '  printf %s "$HVE_TEST_SECOND_WRITER_CONTENT" >"$HVE_TEST_SECOND_WRITER_MANIFEST"'
            'fi'
            'exit "$status"'
        )
        $retirePaths = Join-Path $fixture.Root 'retire-recovery-race.txt'
        Set-Content -LiteralPath $retirePaths -Value $fixture.RetiredPath -NoNewline

        $output = Invoke-BashUpgrade -Fixture $fixture `
            -Component @($fixture.Components.Unchanged) `
            -Environment @{
                PATH = "$bin$([System.IO.Path]::PathSeparator)$env:PATH"
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $retirePaths
                QUARANTINE_DIR = $quarantine
                HVE_TEST_REAL_MV = $realMv
                HVE_TEST_SECOND_WRITER_RETIRED = $retiredDestination
                HVE_TEST_SECOND_WRITER_MANIFEST = $recoveryManifest
                HVE_TEST_SECOND_WRITER_CONTENT = 'second writer manifest'
            }
        $LASTEXITCODE | Should -Not -Be 0 -Because $output
        [System.IO.File]::ReadAllBytes($recoveryManifest) | Should -Be $secondWriterBytes
        [System.IO.File]::ReadAllBytes($trackingManifest) | Should -Be $trackingBefore
        Test-Path -LiteralPath (Join-Path $fixture.Target $fixture.RetiredPath) | Should -BeTrue
    }

    It 'Makes a completed clean upgrade a no-op on the second run' {
        $fixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $fixture
        $components = @(
            $fixture.Components.Addition
            $fixture.Components.Replacement
            $fixture.Components.Unchanged
        )
        Invoke-PowerShellUpgrade -Fixture $fixture -Component $components | Out-Null
        $snapshot = Get-TargetSnapshot -Fixture $fixture

        $output = Invoke-PowerShellUpgrade -Fixture $fixture -Component $components

        $output | Should -Match 'Already up to date \(no changes\)'
        Get-TargetSnapshot -Fixture $fixture | Should -Be $snapshot
    }
}

Describe 'component upgrade PowerShell and Bash parity' -Tag 'Unit' -Skip:(-not $script:BashAvailable) {
    BeforeEach {
        $script:powerShellFixture = New-UpgradeFixture
        $script:bashFixture = New-UpgradeFixture
        Initialize-UpgradeState -Fixture $script:powerShellFixture
        Initialize-UpgradeState -Fixture $script:bashFixture
    }

    It 'Produces byte-identical preview output' {
        $powerShellOutput = (Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -PreviewUpgrade).Trim()
        $bashOutput = (Invoke-BashUpgrade -Fixture $script:bashFixture `
                -Environment @{ PREVIEW_UPGRADE = 'true' }).Trim()
        $LASTEXITCODE | Should -Be 0

        $bashOutput | Should -Be $powerShellOutput
    }

    It 'Performs the same same-version preservation and replacement upgrade' {
        Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -PreserveModified | Out-Null
        Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Environment @{ PRESERVE_MODIFIED = 'true' } | Out-Null
        $LASTEXITCODE | Should -Be 0

        foreach ($relative in @(
                $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Addition],
                $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Replacement],
                $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.UserModified],
                $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Ejected],
                $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Unowned],
                $script:powerShellFixture.RetiredPath,
                $script:powerShellFixture.MovedPath)) {
            Get-Content -LiteralPath (Join-Path $script:bashFixture.Target $relative) -Raw |
                Should -Be (Get-Content -LiteralPath (Join-Path $script:powerShellFixture.Target $relative) -Raw)
        }
        $unownedPath = $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Unowned]
        Get-Content -LiteralPath (Join-Path $script:powerShellFixture.Target $unownedPath) -Raw |
            Should -Be '# unowned collision'
        Get-Content -LiteralPath (Join-Path $script:bashFixture.Target $unownedPath) -Raw |
            Should -Be '# unowned collision'
        (Get-UpgradeManifest -Fixture $script:powerShellFixture).files.Keys |
            Should -Not -Contain $unownedPath
        (Get-UpgradeManifest -Fixture $script:bashFixture).files.Keys |
            Should -Not -Contain $unownedPath
    }

    It 'Overwrites unowned collisions only when explicitly accepted in both shells' {
        $path = $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Unowned]
        $acceptFile = Join-Path $script:bashFixture.Root 'accept-unowned.txt'
        Set-Content -LiteralPath $acceptFile -Value $path -NoNewline

        Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -PreserveModified `
            -AcceptModified @($path) -Component @($script:powerShellFixture.Components.Unowned) |
            Out-Null
        Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Component @($script:bashFixture.Components.Unowned) `
            -Environment @{
                PRESERVE_MODIFIED = 'true'
                ACCEPT_MODIFIED_FILE = $acceptFile
            } | Out-Null
        $LASTEXITCODE | Should -Be 0

        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Get-Content -LiteralPath (Join-Path $fixture.Target $path) -Raw |
                Should -Be $fixture.SourceContent[$fixture.Components.Unowned]
            (Get-UpgradeManifest -Fixture $fixture).files.Keys | Should -Contain $path
        }
    }

    It 'Accepts every modified path listed in the Bash review file' {
        $replacementPath = $script:powerShellFixture.SourcePaths[
            $script:powerShellFixture.Components.Replacement
        ]
        $modifiedPath = $script:powerShellFixture.SourcePaths[
            $script:powerShellFixture.Components.UserModified
        ]
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Set-FixtureFile -Root $fixture.Target `
                -Relative $fixture.SourcePaths[$fixture.Components.Replacement] `
                -Content '# local replacement'
            Set-FixtureFile -Root $fixture.Target `
                -Relative $fixture.SourcePaths[$fixture.Components.UserModified] `
                -Content '# local modification'
        }
        $acceptFile = Join-Path $script:bashFixture.Root 'accept-modified.txt'
        Set-Content -LiteralPath $acceptFile -Value (@($replacementPath, $modifiedPath) -join "`n") `
            -NoNewline

        Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -PreserveModified `
            -AcceptModified @($replacementPath, $modifiedPath) `
            -Component @(
                $script:powerShellFixture.Components.Replacement,
                $script:powerShellFixture.Components.UserModified
            ) | Out-Null
        Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Component @(
                $script:bashFixture.Components.Replacement,
                $script:bashFixture.Components.UserModified
            ) `
            -Environment @{
                PRESERVE_MODIFIED = 'true'
                ACCEPT_MODIFIED_FILE = $acceptFile
            } | Out-Null
        $LASTEXITCODE | Should -Be 0

        foreach ($path in @($replacementPath, $modifiedPath)) {
            $component = (Get-UpgradeManifest -Fixture $script:powerShellFixture).files[$path].component
            $expected = $script:powerShellFixture.SourceContent[$component]
            Get-Content -LiteralPath (Join-Path $script:powerShellFixture.Target $path) -Raw |
                Should -Be $expected
            Get-Content -LiteralPath (Join-Path $script:bashFixture.Target $path) -Raw |
                Should -Be $expected
        }
    }

    It 'Rejects a missing Bash modified-path review file before writing' {
        $snapshot = Get-TargetSnapshot -Fixture $script:bashFixture
        $missing = Join-Path $script:bashFixture.Root 'missing-accept.txt'

        $output = Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Environment @{ ACCEPT_MODIFIED_FILE = $missing }
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'Accepted modified path list not found'
        Get-TargetSnapshot -Fixture $script:bashFixture | Should -Be $snapshot
    }

    It 'Rejects unclean absolute Bash quarantine paths' -ForEach @(
        @{ Case = 'current segment'; Path = '/.' }
        @{ Case = 'parent segment'; Path = '/..' }
        @{ Case = 'trailing separator'; Path = '/tmp/hve-quarantine/' }
    ) {
        $pathsFile = Join-Path $script:bashFixture.Root "retire-$Case.txt"
        Set-Content -LiteralPath $pathsFile -Value $script:bashFixture.RetiredPath -NoNewline
        $snapshot = Get-TargetSnapshot -Fixture $script:bashFixture

        $output = Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Component @($script:bashFixture.Components.Unchanged) `
            -Environment @{
                PREVIEW_UPGRADE = 'true'
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $pathsFile
                QUARANTINE_DIR = $Path
            }
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'not a clean absolute path'
        Get-TargetSnapshot -Fixture $script:bashFixture | Should -Be $snapshot
    }

    It 'Quarantines the same reviewed path' {
        $pathsFile = Join-Path $script:bashFixture.Root 'retire.txt'
        Set-Content -LiteralPath $pathsFile -Value $script:bashFixture.RetiredPath -NoNewline

        Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture `
            -Component @($script:powerShellFixture.Components.Unchanged) `
            -RetireUnchanged -RetirePath @($script:powerShellFixture.RetiredPath) `
            -QuarantineDir 'reviewed' | Out-Null
        Invoke-BashUpgrade -Fixture $script:bashFixture `
            -Component @($script:bashFixture.Components.Unchanged) `
            -Environment @{
                RETIRE_UNCHANGED = 'true'
                RETIRE_PATHS_FILE = $pathsFile
                QUARANTINE_DIR = 'reviewed'
            } | Out-Null
        $LASTEXITCODE | Should -Be 0

        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Test-Path -LiteralPath (Join-Path $fixture.Target $fixture.RetiredPath) | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $fixture.Target "reviewed/$($fixture.RetiredPath)") | Should -BeTrue
        }
    }

    It 'Preserves identical state after rollback and second-run no-op' {
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            $manifest = Get-UpgradeManifest -Fixture $fixture
            $manifest.files = [ordered]@{}
            Set-FixtureFile -Root $fixture.Target `
                -Relative $fixture.SourcePaths[$fixture.Components.Replaced] -Content '# old replacement'
            $manifest.files[$fixture.SourcePaths[$fixture.Components.Replaced]] = New-Entry `
                -Component $fixture.Components.Replaced -Content '# old replacement'
            $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline
            Remove-Item -LiteralPath (Join-Path $fixture.Target $fixture.SourcePaths[$fixture.Components.Created]) `
                -Force -ErrorAction SilentlyContinue
            New-Item -ItemType Directory -Path (Join-Path $fixture.Target $fixture.SourcePaths[$fixture.Components.Blocked]) `
                -Force | Out-Null
        }
        $powerShellSnapshot = Get-TargetSnapshot -Fixture $script:powerShellFixture
        $bashSnapshot = Get-TargetSnapshot -Fixture $script:bashFixture
        $blockedPath = $script:bashFixture.SourcePaths[$script:bashFixture.Components.Blocked]
        $acceptFile = Join-Path $script:bashFixture.Root 'accept-blocked.txt'
        Set-Content -LiteralPath $acceptFile -Value $blockedPath -NoNewline

        { Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -Component @(
                $script:powerShellFixture.Components.Created,
                $script:powerShellFixture.Components.Replaced,
                $script:powerShellFixture.Components.Blocked
                ) -AcceptModified @(
                    $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Blocked]
                ) } | Should -Throw
        Invoke-BashUpgrade -Fixture $script:bashFixture -Component @(
            $script:bashFixture.Components.Created,
            $script:bashFixture.Components.Replaced,
            $script:bashFixture.Components.Blocked
        ) -Environment @{ ACCEPT_MODIFIED_FILE = $acceptFile } | Out-Null
        $LASTEXITCODE | Should -Not -Be 0
        Get-TargetSnapshot -Fixture $script:powerShellFixture | Should -Be $powerShellSnapshot
        Get-TargetSnapshot -Fixture $script:bashFixture | Should -Be $bashSnapshot

        Remove-Item -LiteralPath (Join-Path $script:powerShellFixture.Target $script:powerShellFixture.SourcePaths[$script:powerShellFixture.Components.Blocked]) `
            -Recurse -Force
        Remove-Item -LiteralPath (Join-Path $script:bashFixture.Target $script:bashFixture.SourcePaths[$script:bashFixture.Components.Blocked]) `
            -Recurse -Force
        Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -Component @(
            $script:powerShellFixture.Components.Created,
            $script:powerShellFixture.Components.Replaced
        ) | Out-Null
        Invoke-BashUpgrade -Fixture $script:bashFixture -Component @(
            $script:bashFixture.Components.Created,
            $script:bashFixture.Components.Replaced
        ) | Out-Null
        $powerShellOutput = (Invoke-PowerShellUpgrade -Fixture $script:powerShellFixture -Component @(
                $script:powerShellFixture.Components.Created,
                $script:powerShellFixture.Components.Replaced
            )).Trim()
        $bashOutput = (Invoke-BashUpgrade -Fixture $script:bashFixture -Component @(
                $script:bashFixture.Components.Created,
                $script:bashFixture.Components.Replaced
            )).Trim()
        $bashOutput | Should -Be $powerShellOutput
    }
}

Describe 'component upgrade Bash syntax' -Tag 'Unit' {
    It 'Passes bash syntax checks for copy and upgrade detection scripts' {
        & bash -n $script:BashScript
        $LASTEXITCODE | Should -Be 0
        & bash -n $script:UpgradeDetectorBash
        $LASTEXITCODE | Should -Be 0
    }

    It 'Walks external quarantine paths across the filesystem root without hanging' `
        -Skip:(-not $script:BashAvailable) {
        $source = Get-Content -LiteralPath $script:BashScript -Raw
        $start = $source.IndexOf('assert_absolute_path_without_link() {', [System.StringComparison]::Ordinal)
        $end = $source.IndexOf('is_quarantine_inside_github() {', $start, [System.StringComparison]::Ordinal)
        $definition = $source.Substring($start, $end - $start)
        $probe = Join-Path $TestDrive 'cross-root-path-probe.sh'
        @(
            '#!/usr/bin/env bash'
            'set -u'
            'fail() { echo "$1" >&2; exit 1; }'
            $definition
            '('
            '  assert_absolute_path_without_link "/mnt/archive" "/home/project" "quarantine"'
            '  echo complete'
            ') &'
            'probe_pid=$!'
            'for ((attempt = 0; attempt < 100; attempt++)); do'
            '  if ! kill -0 "$probe_pid" 2>/dev/null; then'
            '    wait "$probe_pid"'
            '    exit $?'
            '  fi'
            '  sleep 0.02'
            'done'
            'kill "$probe_pid" 2>/dev/null'
            'wait "$probe_pid" 2>/dev/null || true'
            'echo "timed out" >&2'
            'exit 124'
        ) -join "`n" | Set-Content -LiteralPath $probe -NoNewline

        $output = (& bash $probe 2>&1 | Out-String)
        $LASTEXITCODE | Should -Be 0 -Because $output
        $output | Should -Match 'complete'
        $output | Should -Not -Match 'timed out'
    }
}
