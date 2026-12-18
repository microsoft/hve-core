#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# Discovery-time capability probe: the Bash parity fixtures execute the real
# component-copy.sh, which requires Bash 4+ (associative arrays) and jq. On
# Windows `bash` may resolve to the WSL launcher in System32, and macOS ships
# Bash 3.2 at /bin/bash while Homebrew installs Bash 5 under /opt/homebrew/bin.
$script:BashExecutable = $null
$script:BashCandidates = [System.Collections.Generic.List[string]]::new()
foreach ($cmd in @(Get-Command bash -CommandType Application -All -ErrorAction SilentlyContinue)) {
    if ($IsWindows -and $cmd.Source -eq (Join-Path $env:SystemRoot 'System32/bash.exe')) {
        continue
    }
    if (-not $script:BashCandidates.Contains($cmd.Source)) {
        $script:BashCandidates.Add($cmd.Source)
    }
}
if (-not $IsWindows) {
    foreach ($candidate in @('/opt/homebrew/bin/bash', '/usr/local/bin/bash', '/bin/bash')) {
        if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and -not $script:BashCandidates.Contains($candidate)) {
            $script:BashCandidates.Add($candidate)
        }
    }
}
foreach ($candidate in $script:BashCandidates) {
    $ver = (& $candidate -c 'echo ${BASH_VERSINFO[0]}' 2>$null | Out-String).Trim()
    if ($ver -match '^\d+$' -and [int]$ver -ge 4) {
        $script:BashExecutable = $candidate
        break
    }
}
$script:BashAvailable = ($null -ne $script:BashExecutable) -and [bool](Get-Command jq -ErrorAction SilentlyContinue)

BeforeAll {
    $script:PowerShellScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/component-copy.ps1')).Path
    $script:BashScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/component-copy.sh')).Path
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../../..')).Path
    $script:FixtureCounter = 0

    $script:BashExecutable = $null
    $bashCandidates = [System.Collections.Generic.List[string]]::new()
    foreach ($cmd in @(Get-Command bash -CommandType Application -All -ErrorAction SilentlyContinue)) {
        if ($IsWindows -and $cmd.Source -eq (Join-Path $env:SystemRoot 'System32/bash.exe')) {
            continue
        }
        if (-not $bashCandidates.Contains($cmd.Source)) {
            $bashCandidates.Add($cmd.Source)
        }
    }
    if (-not $IsWindows) {
        foreach ($candidate in @('/opt/homebrew/bin/bash', '/usr/local/bin/bash', '/bin/bash')) {
            if ((Test-Path -LiteralPath $candidate -PathType Leaf) -and -not $bashCandidates.Contains($candidate)) {
                $bashCandidates.Add($candidate)
            }
        }
    }
    foreach ($candidate in $bashCandidates) {
        $ver = (& $candidate -c 'echo ${BASH_VERSINFO[0]}' 2>$null | Out-String).Trim()
        if ($ver -match '^\d+$' -and [int]$ver -ge 4) {
            $script:BashExecutable = $candidate
            break
        }
    }

    function script:New-ComponentCopyFixture {
        param([string]$Version = '3.3.106')

        $script:FixtureCounter++
        $root = Join-Path $TestDrive "component-copy-$($script:FixtureCounter)"
        $source = Join-Path $root 'source'
        $target = Join-Path $root 'target'
        $topic = 'plugins/base'
        $skill = "$topic/skills/rpi"

        $sourceFiles = @{
            "$topic/agents/rpi-agent.agent.md"                          = '# RPI Agent'
            "$topic/agents/rpi-planner.agent.md"                        = '# RPI Planner'
            'plugins/base/agents/not-declared.agent.md'                 = '# Not the declared source'
            "$topic/agents/pptx.agent.md"                              = '# PPTX'
            "$topic/prompts/rpi.prompt.md"                             = '# RPI Prompt'
            "$topic/instructions/copilot-tracking.instructions.md"     = '# Tracking'
            "$skill/SKILL.md"                                           = '# RPI Plan Skill'
            "$skill/references/notes.md"                                = '# Notes'
            "$skill/.venv/lib/site.py"                                  = 'sentinel_venv'
            "$skill/.VENV/lib/upper.py"                                 = 'sentinel_upper_venv'
            "$skill/tests/test_plan.py"                                 = 'sentinel_tests'
            "$skill/.PyTest_Cache/result.txt"                           = 'sentinel_upper_cache'
            "$skill/.git/config"                                        = 'sentinel_git'
            "$skill/.env"                                               = 'sentinel_env'
            "$skill/.env.local"                                         = 'sentinel_env_local'
            "$skill/.DS_Store"                                          = 'sentinel_ds_store'
            "$skill/Thumbs.db"                                          = 'sentinel_thumbs_db'
            '.github/hooks/shared/telemetry.json'                       = '{}'
        }
        foreach ($relative in $sourceFiles.Keys) {
            $full = Join-Path $source $relative
            New-Item -ItemType Directory -Path (Split-Path $full -Parent) -Force | Out-Null
            Set-Content -LiteralPath $full -Value $sourceFiles[$relative] -NoNewline
        }

        $symlinkAvailable = $true
        try {
            New-Item -ItemType SymbolicLink `
                -Path (Join-Path $source "$skill/linked-notes.md") `
                -Target (Join-Path $source "$skill/references/notes.md") `
                -ErrorAction Stop | Out-Null
            New-Item -ItemType SymbolicLink `
                -Path (Join-Path $source "$skill/linked-references") `
                -Target (Join-Path $source "$skill/references") `
                -ErrorAction Stop | Out-Null
        }
        catch {
            $symlinkAvailable = $false
        }

        $manifest = [ordered]@{
            name     = 'hve-core'
            version  = $Version
            agents   = @(
                "$topic/agents/rpi-agent.agent.md"
                "$topic/agents/rpi-planner.agent.md"
                "$topic/agents/pptx.agent.md"
            )
            commands = @("$topic/prompts/rpi.prompt.md")
            rules    = @("$topic/instructions/copilot-tracking.instructions.md")
            skills   = @($skill)
        }
        $pluginManifestPath = Join-Path $source 'plugin.json'
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $pluginManifestPath -NoNewline

        Set-Content -LiteralPath (Join-Path $source 'package.json') -Value "{ `"version`": `"$Version`" }" -NoNewline
        New-Item -ItemType Directory -Path $target -Force | Out-Null

        return [pscustomobject]@{
            Root = $root; Source = $source; Target = $target
            SkillSource = Join-Path $source $skill
            SymlinkAvailable = $symlinkAvailable
        }
    }

    function script:Invoke-ComponentCopy {
        param(
            [pscustomobject]$Fixture,
            [string[]]$Component,
            [string]$SelectionName = 'custom',
            [switch]$ReportOnly,
            [switch]$KeepExisting,
            [string[]]$Collisions = @()
        )

        $arguments = @{
            HveCoreBasePath = $Fixture.Source
            TargetRoot      = $Fixture.Target
            SelectionName   = $SelectionName
            Component       = $Component
        }
        if ($ReportOnly) { $arguments['ReportOnly'] = $true }
        if ($KeepExisting) { $arguments['KeepExisting'] = $true }
        if ($Collisions.Count -gt 0) { $arguments['Collisions'] = $Collisions }

        return (& $script:PowerShellScript @arguments 6>&1 | Out-String)
    }

    function script:Invoke-BashComponentCopy {
        param(
            [pscustomobject]$Fixture,
            [string[]]$Component,
            [string]$SelectionName = 'custom',
            [hashtable]$Environment = @{}
        )

        $saved = @{}
        foreach ($key in $Environment.Keys) {
            $saved[$key] = [System.Environment]::GetEnvironmentVariable($key)
            [System.Environment]::SetEnvironmentVariable($key, $Environment[$key])
        }
        try {
            $output = & $script:BashExecutable $script:BashScript $Fixture.Source $Fixture.Target $SelectionName @Component 2>&1 | Out-String
        }
        finally {
            foreach ($key in $Environment.Keys) { [System.Environment]::SetEnvironmentVariable($key, $saved[$key]) }
        }
        return $output
    }

    function script:Get-TrackingManifest {
        param([pscustomobject]$Fixture)
        return Get-Content -LiteralPath (Join-Path $Fixture.Target '.hve-tracking.json') -Raw | ConvertFrom-Json -AsHashtable
    }

    function script:Get-TargetFile {
        param([pscustomobject]$Fixture)
        $base = (Resolve-Path -LiteralPath $Fixture.Target).Path
        return @(Get-ChildItem -LiteralPath $Fixture.Target -Recurse -File -Force |
                ForEach-Object { ($_.FullName.Substring($base.Length) -replace '\\', '/').TrimStart('/') } |
                Sort-Object)
    }

    function script:Get-ProductionComponentSelection {
        $manifest = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'plugin.json') -Raw |
            ConvertFrom-Json
        $components = [System.Collections.Generic.List[string]]::new()
        foreach ($field in @('agents', 'commands', 'rules', 'skills')) {
            foreach ($source in @($manifest.$field)) {
                $relative = [regex]::Replace(
                    [string]$source,
                    '^plugins/[^/]+/' + [regex]::Escape(
                        $(switch ($field) {
                            'agents' { 'agents/' }
                            'commands' { 'prompts/' }
                            'rules' { 'instructions/' }
                            'skills' { 'skills/' }
                        })
                    ),
                    ''
                )
                switch ($field) {
                    'agents' { $relative = $relative -replace '\.agent\.md$', '.md' }
                    'commands' { $relative = $relative -replace '\.prompt\.md$', '.md' }
                }
                $components.Add("$field/$relative")
            }
        }
        return [string[]]@($components | Sort-Object -Unique)
    }

    function script:Get-ExpectedProductionTargetFiles {
        $manifest = Get-Content -LiteralPath (Join-Path $script:RepoRoot 'plugin.json') -Raw |
            ConvertFrom-Json
        $excludedSkillPath = '(^|/)(tests|\.venv|\.hypothesis|node_modules|__pycache__|\.ruff_cache|\.pytest_cache|\.git)(/|$)|(^|/)\.env(\..+)?$|(^|/)(\.DS_Store|Thumbs\.db)$|\.pyc$'
        $fieldMap = @{
            agents   = @{ SourceDir = 'agents/'; TargetRoot = '.github/agents' }
            commands = @{ SourceDir = 'prompts/'; TargetRoot = '.github/prompts' }
            rules    = @{ SourceDir = 'instructions/'; TargetRoot = '.github/instructions' }
            skills   = @{ SourceDir = 'skills/'; TargetRoot = '.github/skills' }
        }
        $expected = [System.Collections.Generic.List[string]]::new()
        foreach ($field in @('agents', 'commands', 'rules', 'skills')) {
            $spec = $fieldMap[$field]
            foreach ($source in @($manifest.$field)) {
                $sourceRelative = [string]$source
                $relative = [regex]::Replace($sourceRelative, '^plugins/[^/]+/' + [regex]::Escape($spec.SourceDir), '')
                $targetRelative = "$($spec.TargetRoot)/$relative"
                if ($field -eq 'skills') {
                    $sourceFull = Join-Path $script:RepoRoot $sourceRelative
                    $trackedOutput = & git -C $script:RepoRoot ls-files -z -- $sourceRelative 2>$null
                    $trackedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    foreach ($entry in (($trackedOutput -join '') -split "`0")) {
                        if (-not [string]::IsNullOrEmpty($entry)) {
                            [void]$trackedSet.Add($entry.Replace('\', '/'))
                        }
                    }
                    foreach ($item in @(Get-ChildItem -LiteralPath $sourceFull -Recurse -File -Force |
                            Where-Object { -not ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) })) {
                        $itemRelative = $item.FullName.Substring($script:RepoRoot.Length).Replace('\', '/').TrimStart('/')
                        if ($trackedSet.Count -gt 0 -and -not $trackedSet.Contains($itemRelative)) {
                            continue
                        }
                        $withinSkill = $item.FullName.Substring($sourceFull.Length).Replace('\', '/').TrimStart('/')
                        $targetFile = "$targetRelative/$withinSkill"
                        if ($targetFile -match $excludedSkillPath) {
                            continue
                        }
                        $expected.Add($targetFile)
                    }
                }
                else {
                    $expected.Add($targetRelative)
                }
            }
        }
        return [string[]]@($expected | Sort-Object -Unique)
    }
}

Describe 'component-copy parameter contract' -Tag 'Unit' {
    BeforeAll {
        $script:command = Get-Command -Name $script:PowerShellScript
        $script:powerShellSource = Get-Content -LiteralPath $script:PowerShellScript -Raw
        $script:bashSource = Get-Content -LiteralPath $script:BashScript -Raw
    }

    It 'Declares the mandatory selection and target parameters' {
        foreach ($name in @('HveCoreBasePath', 'TargetRoot', 'SelectionName', 'Component')) {
            $script:command.Parameters.Keys | Should -Contain $name
            $attributes = @($script:command.Parameters[$name].Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] })
            @($attributes | Where-Object { $_.Mandatory }).Count | Should -Be 1 -Because "$name identifies what is copied and where"
        }
    }

    It 'Declares no package identity parameter' {
        $script:command.Parameters.Keys | Should -Not -Contain 'PackageName'
        $script:powerShellSource | Should -Not -Match '(?i)PackageName'
        $script:bashSource | Should -Not -Match 'package_name'
        $script:bashSource | Should -Match '<selection_name> <component\.\.\.>'
    }

    It 'Resolves membership from the plugin manifest in the PowerShell implementation' {
        $script:powerShellSource | Should -Match "Join-Path \`$sourceRoot 'plugin\.json'"
        $script:powerShellSource | Should -Not -Match '\.github/plugin\.json'
        $script:powerShellSource | Should -Not -Match '(?i)marketplace'
        $script:powerShellSource | Should -Match '\$SelectionName'
        $script:powerShellSource | Should -Match "schemaVersion = \`$schemaVersion"
    }

    It 'Resolves membership from the plugin manifest in the Bash implementation' {
        $script:bashSource | Should -Match '\$source_root/plugin\.json'
        $script:bashSource | Should -Not -Match '\.github/plugin\.json'
        $script:bashSource | Should -Not -Match '(?i)marketplace'
        $script:bashSource | Should -Match 'selection_name'
        $script:bashSource | Should -Match 'schemaVersion: \$schema'
    }
}

Describe 'component-copy path mapping' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture }

    It 'Copies the declared topic files into their canonical target roots' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @(
            'agents/rpi-planner.md'
            'commands/rpi.md'
            'rules/copilot-tracking.instructions.md'
        ) | Out-Null

        Get-TargetFile -Fixture $script:fixture | Should -Be @(
            '.github/agents/rpi-planner.agent.md'
            '.github/instructions/copilot-tracking.instructions.md'
            '.github/prompts/rpi.prompt.md'
            '.hve-tracking.json'
        )
        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.github/agents/rpi-planner.agent.md') -Raw |
            Should -Be '# RPI Planner'
    }

    It 'Copies source content verbatim' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.github/agents/rpi-agent.agent.md') -Raw |
            Should -Be '# RPI Agent'
    }

    It 'Copies a skill as a complete directory' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null

        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/SKILL.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/references/notes.md') | Should -BeTrue
    }

    It 'Excludes local environment, test, VCS, secret-prone, and OS artifact paths from a skill copy' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null

        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.venv') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.VENV') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/tests') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.PyTest_Cache') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.git') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.env') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.env.local') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/.DS_Store') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/Thumbs.db') | Should -BeFalse

        $trackedPaths = @((Get-TrackingManifest -Fixture $script:fixture).files.Keys)
        @($trackedPaths | Where-Object { $_ -match '/(\.git|\.env(?:\..+)?|\.DS_Store|Thumbs\.db)(/|$)' }) |
            Should -BeNullOrEmpty
    }

    It 'Copies and tracks a skill filename containing a newline through the Bash implementation' -Skip:($IsWindows -or -not $script:BashAvailable) {
        $relative = ".github/skills/rpi/line`nbreak.md"
        $sourceFile = Join-Path $script:fixture.SkillSource "line`nbreak.md"
        Set-Content -LiteralPath $sourceFile -Value '# Newline name' -NoNewline

        Invoke-BashComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null

        $LASTEXITCODE | Should -Be 0
        Test-Path -LiteralPath (Join-Path $script:fixture.Target $relative) | Should -BeTrue
        (Get-TrackingManifest -Fixture $script:fixture).files.Keys | Should -Contain $relative
    }

    It 'Omits file symlinks and does not traverse directory symlinks' {
        if (-not $script:fixture.SymlinkAvailable) { Set-ItResult -Skipped -Because 'symbolic links are unavailable'; return }

        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null

        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/linked-notes.md') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/skills/rpi/linked-references') | Should -BeFalse
        @((Get-TrackingManifest -Fixture $script:fixture).files.Keys | Where-Object { $_ -match 'linked-' }) | Should -BeNullOrEmpty
    }

    It 'Copies a repeated component once' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi', 'skills/rpi/') | Out-Null

        @((Get-TrackingManifest -Fixture $script:fixture).selection.components) | Should -Be @('skills/rpi')
    }

    It 'Overwrites an existing managed file' {
        $existing = Join-Path $script:fixture.Target '.github/agents/rpi-agent.agent.md'
        New-Item -ItemType Directory -Path (Split-Path $existing -Parent) -Force | Out-Null
        Set-Content -LiteralPath $existing -Value '# Local edit' -NoNewline

        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        Get-Content -LiteralPath $existing -Raw | Should -Be '# RPI Agent'
    }
}

Describe 'component-copy tracking manifest' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture -Version '3.3.106' }

    It 'Writes exactly the version 2 manifest keys' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') -SelectionName 'starter' | Out-Null

        $manifest = Get-TrackingManifest -Fixture $script:fixture
        @($manifest.Keys | Sort-Object) | Should -Be @('files', 'installed', 'schemaVersion', 'selection', 'source', 'version')
        $manifest.schemaVersion | Should -Be 2
        $manifest.Keys | Should -Not -Contain 'package'
    }

    It 'Records the source repository, version, and ISO 8601 install timestamp' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        $manifest = Get-TrackingManifest -Fixture $script:fixture
        $manifest.source | Should -Be 'microsoft/hve-core'
        $manifest.version | Should -Be '3.3.106'
        [System.DateTimeOffset]::TryParse([string]$manifest.installed, [ref]([System.DateTimeOffset]::MinValue)) | Should -BeTrue
    }

    It 'Records the selection profile and component paths' {
        Invoke-ComponentCopy -Fixture $script:fixture -SelectionName 'starter' -Component @('skills/rpi', 'agents/rpi-agent.md') | Out-Null

        $selection = (Get-TrackingManifest -Fixture $script:fixture).selection
        @($selection.Keys) | Should -Be @('profile', 'components')
        $selection.profile | Should -Be 'starter'
        @($selection.components) | Should -Be @('agents/rpi-agent.md', 'skills/rpi')
    }

    It 'Persists no package identity' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json') -Raw |
            Should -Not -Match '"package"'
    }

    It 'Records component, kind, maturity, version, hash, and status for each file' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/pptx.md') | Out-Null

        $entry = (Get-TrackingManifest -Fixture $script:fixture).files['.github/agents/pptx.agent.md']
        @($entry.Keys | Sort-Object) | Should -Be @('component', 'kind', 'maturity', 'sha256', 'status', 'version')
        $entry.component | Should -Be 'agents/pptx.md'
        $entry.kind | Should -Be 'agent'
        $entry.maturity | Should -Be 'stable'
        $entry.version | Should -Be '3.3.106'
        $entry.status | Should -Be 'managed'
        $entry.sha256 | Should -Be (Get-FileHash -LiteralPath (Join-Path $script:fixture.Target '.github/agents/pptx.agent.md') -Algorithm SHA256).Hash.ToLower()
    }

    It 'Records the schema-default maturity the manifest does not declare' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        (Get-TrackingManifest -Fixture $script:fixture).files['.github/agents/rpi-agent.agent.md'].maturity | Should -Be 'stable'
    }

    It 'Keys every skill file to its owning skill component' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null

        $files = (Get-TrackingManifest -Fixture $script:fixture).files
        $trackedKeys = [string[]]@($files.Keys)
        [array]::Sort($trackedKeys, [System.StringComparer]::Ordinal)
        $trackedKeys | Should -Be @(
            '.github/skills/rpi/SKILL.md'
            '.github/skills/rpi/references/notes.md'
        )
        foreach ($key in $files.Keys) {
            $files[$key].component | Should -Be 'skills/rpi'
            $files[$key].kind | Should -Be 'skill'
        }
    }

    It 'Persists no absolute target root' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json') -Raw |
            Should -Not -Match ([regex]::Escape((Resolve-Path -LiteralPath $script:fixture.Target).Path))
    }
}

Describe 'component-copy preflight rejection' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture }

    It 'Rejects a traversal component path before any write' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/../../etc/passwd') } |
            Should -Throw -ExpectedMessage '*relative path segments*'

        Get-TargetFile -Fixture $script:fixture | Should -BeNullOrEmpty
    }

    It 'Rejects an absolute component path' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('/etc/passwd') } |
            Should -Throw -ExpectedMessage '*relative to the package root*'
    }

    It 'Rejects a backslash component path' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents\hve-core\rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*forward slashes*'
    }

    It 'Rejects a component outside the four installable kinds' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('hooks/shared/telemetry.json') } |
            Should -Throw -ExpectedMessage '*agents, commands, rules, skills*'
    }

    It 'Rejects a partial skill selection' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi/SKILL.md') } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'

        Get-TargetFile -Fixture $script:fixture | Should -BeNullOrEmpty
    }

    It 'Rejects a component that the plugin manifest does not declare' {
        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/absent.md') } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'
    }

    It 'Rejects a declared component whose source is missing' {
        Remove-Item -LiteralPath (Join-Path $script:fixture.Source 'plugins/base/agents/rpi-agent.agent.md') -Force

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*has no source file*'

        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json') | Should -BeFalse
    }

    It 'Rejects a target root that does not exist' {
        { & $script:PowerShellScript -HveCoreBasePath $script:fixture.Source -TargetRoot (Join-Path $script:fixture.Root 'absent') `
            -SelectionName 'custom' -Component @('agents/rpi-agent.md') } | Should -Throw -ExpectedMessage '*TargetRoot*'
    }

    It 'Rejects a source without a plugin manifest' {
        Remove-Item -LiteralPath (Join-Path $script:fixture.Source 'plugin.json') -Force

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*Plugin manifest not found*'
    }

    It 'Rejects a plugin manifest that declares no installable component' {
        '{ "name": "hve-core", "version": "1.0.0" }' |
            Set-Content -LiteralPath (Join-Path $script:fixture.Source 'plugin.json') -NoNewline

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*declares no installable components*'
    }

    It 'Rejects installable manifest entries outside plugins' {
        $manifestPath = Join-Path $script:fixture.Source 'plugin.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $manifest.agents = @('agents/rpi-agent.agent.md')
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -NoNewline

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage "*must start with 'plugins/<plugin>/'*"
    }

    It 'Rejects installable manifest entries outside plugins in the Bash implementation' -Skip:(-not $script:BashAvailable) {
        $bashFixture = New-ComponentCopyFixture
        $manifestPath = Join-Path $bashFixture.Source 'plugin.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $manifest.agents = @('agents/rpi-agent.agent.md')
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -NoNewline

        $bashOutput = Invoke-BashComponentCopy -Fixture $bashFixture -Component @('agents/rpi-agent.md')

        $LASTEXITCODE | Should -Not -Be 0
        $bashOutput | Should -Match "must start with 'plugins/<plugin>/'"
    }

    It 'Rejects <Case> before writing any selected component' -ForEach @(
        @{ Case = 'a relative segment in the topic prefix'; Declaration = 'plugins/../agents/other.agent.md'; ErrorText = 'Unsafe plugin manifest path' }
        @{ Case = 'another relative segment in a declaration'; Declaration = 'plugins/base/agents/../agents/rpi-agent.agent.md'; ErrorText = 'Unsafe plugin manifest path' }
    ) {
        $manifestPath = Join-Path $script:fixture.Source 'plugin.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $manifest.agents += $Declaration
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath

        { Invoke-ComponentCopy -Fixture $script:fixture -Component 'agents/rpi-agent.md' } |
            Should -Throw -ExpectedMessage "*$ErrorText*"
        Get-TargetFile -Fixture $script:fixture | Should -BeNullOrEmpty
    }
}

Describe 'component-copy manifest schema gate' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture }

    It 'Rejects a version 1 manifest with clean-reinstall guidance before any write' {
        $legacy = @{ source = 'microsoft/hve-core'; version = '3.3.100'; package = 'hve-core'; files = @{} }
        $legacy | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json')

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*clean reinstall*'

        Test-Path -LiteralPath (Join-Path $script:fixture.Target '.github/agents') | Should -BeFalse
    }

    It 'Rejects an unsupported future schema version' {
        @{ schemaVersion = 3; files = @{} } | ConvertTo-Json -Depth 10 |
            Set-Content -LiteralPath (Join-Path $script:fixture.Target '.hve-tracking.json')

        { Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage "*schemaVersion '3'*"
    }
}

Describe 'component-copy collision retention and eject' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture }

    It 'Leaves a retained collision component untouched' {
        $existing = Join-Path $script:fixture.Target '.github/skills/rpi/SKILL.md'
        New-Item -ItemType Directory -Path (Split-Path $existing -Parent) -Force | Out-Null
        Set-Content -LiteralPath $existing -Value '# Local skill' -NoNewline

        $output = Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi', 'agents/rpi-agent.md') `
            -KeepExisting -Collisions @('skills/rpi')

        Get-Content -LiteralPath $existing -Raw | Should -Be '# Local skill'
        $output | Should -Match 'Kept existing: skills/rpi'
        @((Get-TrackingManifest -Fixture $script:fixture).files.Keys) | Should -Be @('.github/agents/rpi-agent.agent.md')
    }

    It 'Preserves an ejected entry and leaves its file untouched' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null
        $manifestPath = Join-Path $script:fixture.Target '.hve-tracking.json'
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
        $manifest.files['.github/agents/rpi-agent.agent.md'].status = 'ejected'
        $manifest.files['.github/agents/rpi-agent.agent.md'].ejectedAt = '2026-08-02T00:00:00Z'
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath
        Set-Content -LiteralPath (Join-Path $script:fixture.Target '.github/agents/rpi-agent.agent.md') -Value '# User owned' -NoNewline

        $output = Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md')

        $output | Should -Match 'Skipped ejected: \.github/agents/rpi-agent\.agent\.md'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target '.github/agents/rpi-agent.agent.md') -Raw | Should -Be '# User owned'
        $entry = (Get-TrackingManifest -Fixture $script:fixture).files['.github/agents/rpi-agent.agent.md']
        $entry.status | Should -Be 'ejected'
        Get-Content -LiteralPath $manifestPath -Raw | Should -Match '"ejectedAt": "2026-08-02T00:00:00Z"'
    }

    It 'Preserves omitted managed records across a narrower selection' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md', 'skills/rpi') | Out-Null
        $before = Get-TrackingManifest -Fixture $script:fixture

        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null
        $after = Get-TrackingManifest -Fixture $script:fixture

        @($after.files.Keys | Sort-Object) | Should -Be @($before.files.Keys | Sort-Object)
        @($after.selection.components) | Should -Be @('agents/rpi-agent.md', 'skills/rpi')
        $after.files['.github/skills/rpi/SKILL.md'].status | Should -Be 'managed'
    }

    It 'Preserves an omitted ejected record and never overwrites it after re-inclusion' {
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md', 'skills/rpi') | Out-Null
        $manifestPath = Join-Path $script:fixture.Target '.hve-tracking.json'
        $manifest = Get-TrackingManifest -Fixture $script:fixture
        $agentPath = '.github/agents/rpi-agent.agent.md'
        $manifest.files[$agentPath].status = 'ejected'
        $manifest.files[$agentPath].ejectedAt = '2026-08-03T00:00:00Z'
        $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath
        Set-Content -LiteralPath (Join-Path $script:fixture.Target $agentPath) -Value '# User owned' -NoNewline

        Invoke-ComponentCopy -Fixture $script:fixture -Component @('skills/rpi') | Out-Null
        Invoke-ComponentCopy -Fixture $script:fixture -Component @('agents/rpi-agent.md') | Out-Null

        $after = Get-TrackingManifest -Fixture $script:fixture
        $after.files[$agentPath].status | Should -Be 'ejected'
        Get-Content -LiteralPath $manifestPath -Raw | Should -Match '"ejectedAt": "2026-08-03T00:00:00Z"'
        Get-Content -LiteralPath (Join-Path $script:fixture.Target $agentPath) -Raw | Should -Be '# User owned'
        @($after.selection.components) | Should -Be @('agents/rpi-agent.md', 'skills/rpi')
    }
}

Describe 'component-copy report-only preflight' -Tag 'Unit' {
    BeforeEach { $script:fixture = New-ComponentCopyFixture }

    It 'Reports canonical maturity for every component without writing' {
        $output = Invoke-ComponentCopy -Fixture $script:fixture -ReportOnly -Component @('agents/pptx.md', 'skills/rpi')

        $output | Should -Match 'COMPONENT=agents/pptx\.md\|KIND=agent\|MATURITY=stable\|TARGET=\.github/agents/pptx\.agent\.md\|EXISTS=false'
        $output | Should -Match 'COMPONENT=skills/rpi\|KIND=skill\|MATURITY=stable\|TARGET=\.github/skills/rpi\|EXISTS=false'
        $output | Should -Match 'COLLISIONS_DETECTED=false'
        Get-TargetFile -Fixture $script:fixture | Should -BeNullOrEmpty
    }

    It 'Reports a file collision on the full target path' {
        $existing = Join-Path $script:fixture.Target '.github/agents/rpi-agent.agent.md'
        New-Item -ItemType Directory -Path (Split-Path $existing -Parent) -Force | Out-Null
        Set-Content -LiteralPath $existing -Value '# Local' -NoNewline

        $output = Invoke-ComponentCopy -Fixture $script:fixture -ReportOnly -Component @('agents/rpi-agent.md')

        $output | Should -Match 'COLLISIONS_DETECTED=true'
        $output | Should -Match 'COLLISION_COMPONENTS=agents/rpi-agent\.md'
        $output | Should -Match 'COLLISION_TARGETS=\.github/agents/rpi-agent\.agent\.md'
    }

    It 'Reports a skill collision on the target directory' {
        New-Item -ItemType Directory -Path (Join-Path $script:fixture.Target '.github/skills/rpi') -Force | Out-Null

        $output = Invoke-ComponentCopy -Fixture $script:fixture -ReportOnly -Component @('skills/rpi')

        $output | Should -Match 'COLLISION_COMPONENTS=skills/rpi'
        $output | Should -Match 'COLLISION_TARGETS=\.github/skills/rpi'
    }
}

Describe 'component-copy production manifest selection' -Tag 'Unit' {
    BeforeAll {
        # A real subset of root plugin.json membership, so the production
        # manifest itself gates the selection rather than a test-local recipe.
        $script:ProductionSelection = @(
            'agents/outlook-drafter.md'
            'rules/hve-builder.instructions.md'
            'skills/hve-builder'
            'skills/rpi'
        )
        $script:ProductionTarget = Join-Path $TestDrive 'production-selection'
        New-Item -ItemType Directory -Path $script:ProductionTarget -Force | Out-Null
    }

    It 'Copies the selected components into the canonical target layout' {
        & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $script:ProductionTarget `
            -SelectionName 'starter' -Component $script:ProductionSelection 6>&1 | Out-Null

        Test-Path -LiteralPath (Join-Path $script:ProductionTarget '.github/agents/outlook-drafter.agent.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:ProductionTarget '.github/skills/hve-builder/SKILL.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:ProductionTarget '.github/instructions/hve-builder.instructions.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:ProductionTarget '.github/skills/rpi/SKILL.md') | Should -BeTrue
    }

    It 'Tracks every selected component without a package field' {
        $manifest = Get-Content -LiteralPath (Join-Path $script:ProductionTarget '.hve-tracking.json') -Raw | ConvertFrom-Json -AsHashtable

        $manifest.schemaVersion | Should -Be 2
        $manifest.selection.Keys | Should -Not -Contain 'package'
        $manifest.selection.profile | Should -Be 'starter'
        @($manifest.selection.components | Sort-Object) | Should -Be @($script:ProductionSelection | Sort-Object)
    }

    It 'Rejects a real component that the production manifest excludes' {
        $rejectTarget = Join-Path $TestDrive 'production-reject'
        New-Item -ItemType Directory -Path $rejectTarget -Force | Out-Null

        { & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $rejectTarget `
                -SelectionName 'custom' -Component @('skills/caveman') } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'

        @(Get-ChildItem -LiteralPath $rejectTarget -Recurse -File -Force) | Should -BeNullOrEmpty
    }

    It 'Copies the same selection with Bash against the live manifest' -Skip:(-not $script:BashAvailable) {
        $bashTarget = Join-Path $TestDrive 'production-selection-bash'
        New-Item -ItemType Directory -Path $bashTarget -Force | Out-Null

        Invoke-BashComponentCopy -Fixture ([pscustomobject]@{ Source = $script:RepoRoot; Target = $bashTarget }) `
            -SelectionName 'starter' -Component $script:ProductionSelection | Out-Null
        $LASTEXITCODE | Should -Be 0

        Test-Path -LiteralPath (Join-Path $bashTarget '.github/skills/hve-builder/SKILL.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $bashTarget '.github/instructions/hve-builder.instructions.md') | Should -BeTrue

        $manifest = Get-Content -LiteralPath (Join-Path $bashTarget '.hve-tracking.json') -Raw | ConvertFrom-Json -AsHashtable
        $manifest.schemaVersion | Should -Be 2
        $manifest.selection.Keys | Should -Not -Contain 'package'
        @($manifest.selection.components | Sort-Object) |
            Should -Be @($script:ProductionSelection | Sort-Object) -Because 'Bash must install exactly the selected components regardless of emitted order'
    }

    It 'Streams Bash tracking manifests larger than Linux 128 KiB ARG_MAX via jq --slurpfile' `
        -Skip:(-not $script:BashAvailable) {
        $fixture = New-ComponentCopyFixture -Version '3.3.106'
        $preservedEntries = [ordered]@{}
        $segment = 'a' * 150
        $longPrefix = '.github/skills/preexisting/' + ((1..22 | ForEach-Object { $segment }) -join '/')
        $preservedCount = 40
        $fakeSha = '0' * 64
        for ($i = 1; $i -le $preservedCount; $i++) {
            $pathKey = "$longPrefix/entry-$('{0:D4}' -f $i).md"
            $preservedEntries[$pathKey] = [ordered]@{
                component = 'skills/preexisting'
                kind      = 'skill'
                maturity  = 'stable'
                version   = '3.3.106'
                sha256    = $fakeSha
                status    = 'managed'
            }
        }
        $seedManifest = [ordered]@{
            schemaVersion = 2
            source        = 'microsoft/hve-core'
            version       = '3.3.106'
            installed     = '2026-12-15T00:00:00Z'
            selection     = [ordered]@{
                profile    = 'custom'
                components = @('skills/preexisting')
            }
            files         = $preservedEntries
        }
        $seedManifest | ConvertTo-Json -Depth 10 -Compress |
            Set-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -NoNewline

        $output = Invoke-BashComponentCopy -Fixture $fixture -SelectionName 'argmax' -Component @('agents/rpi-agent.md')
        $LASTEXITCODE | Should -Be 0 -Because $output

        $manifest = Get-TrackingManifest -Fixture $fixture
        @($manifest.files.Keys) | Should -HaveCount ($preservedCount + 1)
        $manifest.files.ContainsKey('.github/agents/rpi-agent.agent.md') | Should -BeTrue
        $serializedBytes = [System.Text.Encoding]::UTF8.GetByteCount(($manifest.files | ConvertTo-Json -Depth 6 -Compress))
        $serializedBytes | Should -BeGreaterThan 131072 -Because 'serialized files map must exceed Linux 128 KiB single-argument limit'

        $manifestBefore = Get-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -Raw
        $replayOutput = Invoke-BashComponentCopy -Fixture $fixture -SelectionName 'argmax' -Component @('agents/rpi-agent.md')
        $LASTEXITCODE | Should -Be 0 -Because $replayOutput
        $replayOutput | Should -Match 'Already up to date \(no changes\)'
        Get-Content -LiteralPath (Join-Path $fixture.Target '.hve-tracking.json') -Raw |
            Should -BeExactly $manifestBefore
    }
}

Describe 'component-copy full production manifest integration' -Tag 'Integration' {
    BeforeAll {
        $script:FullProductionSelection = @(Get-ProductionComponentSelection)
        $script:ExpectedProductionFiles = @(Get-ExpectedProductionTargetFiles)
    }

    It 'Copies and idempotently replays the full production manifest with PowerShell' {
        $target = Join-Path $TestDrive 'production-all-powershell'
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        $fixture = [pscustomobject]@{ Source = $script:RepoRoot; Target = $target }

        $script:FullProductionSelection.Count | Should -BeGreaterThan 0
        $script:ExpectedProductionFiles.Count | Should -BeGreaterThan 0
        Invoke-ComponentCopy -Fixture $fixture -SelectionName 'all' -Component $script:FullProductionSelection | Out-Null
        $manifest = Get-TrackingManifest -Fixture $fixture
        @($manifest.files.Keys | Sort-Object) | Should -Be $script:ExpectedProductionFiles
        @($manifest.selection.components | Sort-Object) | Should -Be $script:FullProductionSelection

        $manifestBefore = Get-Content -LiteralPath (Join-Path $target '.hve-tracking.json') -Raw
        $output = Invoke-ComponentCopy -Fixture $fixture -SelectionName 'all' -Component $script:FullProductionSelection
        $output | Should -Match 'Already up to date \(no changes\)'
        Get-Content -LiteralPath (Join-Path $target '.hve-tracking.json') -Raw |
            Should -BeExactly $manifestBefore
    }

    It 'Copies and idempotently replays the full production manifest with Bash' `
        -Skip:(-not $script:BashAvailable) {
        $target = Join-Path $TestDrive 'production-all-bash'
        New-Item -ItemType Directory -Path $target -Force | Out-Null
        $fixture = [pscustomobject]@{ Source = $script:RepoRoot; Target = $target }

        Invoke-BashComponentCopy -Fixture $fixture -SelectionName 'all' -Component $script:FullProductionSelection | Out-Null
        $LASTEXITCODE | Should -Be 0
        $manifest = Get-TrackingManifest -Fixture $fixture
        @($manifest.files.Keys | Sort-Object) | Should -Be $script:ExpectedProductionFiles
        @($manifest.selection.components | Sort-Object) | Should -Be $script:FullProductionSelection

        $manifestBefore = Get-Content -LiteralPath (Join-Path $target '.hve-tracking.json') -Raw
        $output = Invoke-BashComponentCopy -Fixture $fixture -SelectionName 'all' -Component $script:FullProductionSelection
        $LASTEXITCODE | Should -Be 0 -Because $output
        $output | Should -Match 'Already up to date \(no changes\)'
        Get-Content -LiteralPath (Join-Path $target '.hve-tracking.json') -Raw |
            Should -BeExactly $manifestBefore
    }
}

Describe 'component-copy PowerShell and Bash parity' -Tag 'Unit' -Skip:(-not $script:BashAvailable) {
    BeforeEach {
        $script:powerShellFixture = New-ComponentCopyFixture -Version '3.3.106'
        $script:bashFixture = New-ComponentCopyFixture -Version '3.3.106'
        $script:AllComponents = @(
            'agents/pptx.md'
            'agents/rpi-planner.md'
            'commands/rpi.md'
            'rules/copilot-tracking.instructions.md'
            'skills/rpi'
        )
    }

    It 'Copies the same files with the same content' {
        Invoke-ComponentCopy -Fixture $script:powerShellFixture -SelectionName 'starter' -Component $script:AllComponents | Out-Null
        Invoke-BashComponentCopy -Fixture $script:bashFixture -SelectionName 'starter' -Component $script:AllComponents | Out-Null

        $powerShellFiles = Get-TargetFile -Fixture $script:powerShellFixture
        Get-TargetFile -Fixture $script:bashFixture | Should -Be $powerShellFiles

        foreach ($relative in ($powerShellFiles | Where-Object { $_ -ne '.hve-tracking.json' })) {
            Get-Content -LiteralPath (Join-Path $script:bashFixture.Target $relative) -Raw |
                Should -Be (Get-Content -LiteralPath (Join-Path $script:powerShellFixture.Target $relative) -Raw) -Because "'$relative' must not depend on the interpreter"
        }
    }

    It 'Writes equivalent manifests' {
        Invoke-ComponentCopy -Fixture $script:powerShellFixture -SelectionName 'starter' -Component $script:AllComponents | Out-Null
        Invoke-BashComponentCopy -Fixture $script:bashFixture -SelectionName 'starter' -Component $script:AllComponents | Out-Null

        $powerShellManifest = Get-TrackingManifest -Fixture $script:powerShellFixture
        $bashManifest = Get-TrackingManifest -Fixture $script:bashFixture

        @($bashManifest.Keys | Sort-Object) | Should -Be @($powerShellManifest.Keys | Sort-Object)
        $bashManifest.schemaVersion | Should -Be $powerShellManifest.schemaVersion
        $bashManifest.source | Should -Be $powerShellManifest.source
        $bashManifest.version | Should -Be $powerShellManifest.version
        @($bashManifest.selection.Keys) | Should -Be @($powerShellManifest.selection.Keys)
        $bashManifest.selection.profile | Should -Be $powerShellManifest.selection.profile
        @($bashManifest.selection.components) | Should -Be @($powerShellManifest.selection.components)
        @($bashManifest.files.Keys | Sort-Object) | Should -Be @($powerShellManifest.files.Keys | Sort-Object)

        foreach ($key in $powerShellManifest.files.Keys) {
            foreach ($field in @('component', 'kind', 'maturity', 'version', 'sha256', 'status')) {
                $bashManifest.files[$key][$field] | Should -Be $powerShellManifest.files[$key][$field] -Because "'$key' field '$field' must match"
            }
        }
        [System.DateTimeOffset]::TryParse([string]$bashManifest.installed, [ref]([System.DateTimeOffset]::MinValue)) | Should -BeTrue
    }

    It 'Produces identical copy output' {
        $powerShellOutput = (Invoke-ComponentCopy -Fixture $script:powerShellFixture -SelectionName 'starter' -Component $script:AllComponents).Trim()
        $bashOutput = (Invoke-BashComponentCopy -Fixture $script:bashFixture -SelectionName 'starter' -Component $script:AllComponents).Trim()

        $bashOutput | Should -Be $powerShellOutput
    }

    It 'Accepts adjacent dots inside a valid filename in both implementations' {
        $sourceRelative = 'plugins/base/agents/foo..bar.agent.md'
        $manifestRelative = 'plugins/base/agents/foo..bar.agent.md'
        $component = 'agents/foo..bar.md'
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Set-Content -LiteralPath (Join-Path $fixture.Source $sourceRelative) -Value '# Adjacent dots' -NoNewline
            $manifestPath = Join-Path $fixture.Source 'plugin.json'
            $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
            $manifest.agents = @($manifest.agents) + $manifestRelative
            $manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $manifestPath -NoNewline
        }

        $powerShellOutput = (Invoke-ComponentCopy -Fixture $script:powerShellFixture -Component @($component)).Trim()
        $bashOutput = (Invoke-BashComponentCopy -Fixture $script:bashFixture -Component @($component)).Trim()

        $LASTEXITCODE | Should -Be 0
        $bashOutput | Should -Be $powerShellOutput
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Test-Path -LiteralPath (Join-Path $fixture.Target '.github/agents/foo..bar.agent.md') |
                Should -BeTrue
        }
    }

    It 'Produces identical report-only output' {
        New-Item -ItemType Directory -Path (Join-Path $script:powerShellFixture.Target '.github/skills/rpi') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $script:bashFixture.Target '.github/skills/rpi') -Force | Out-Null

        $powerShellOutput = (Invoke-ComponentCopy -Fixture $script:powerShellFixture -ReportOnly -Component $script:AllComponents).Trim()
        $bashOutput = (Invoke-BashComponentCopy -Fixture $script:bashFixture -Component $script:AllComponents -Environment @{ REPORT_ONLY = 'true' }).Trim()

        $bashOutput | Should -Be $powerShellOutput
        $powerShellOutput | Should -Match 'COLLISIONS_DETECTED=true'
    }

    It 'Retains the same components under KEEP_EXISTING' {
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            $existing = Join-Path $fixture.Target '.github/skills/rpi/SKILL.md'
            New-Item -ItemType Directory -Path (Split-Path $existing -Parent) -Force | Out-Null
            Set-Content -LiteralPath $existing -Value '# Local skill' -NoNewline
        }
        $collisionsFile = Join-Path $script:bashFixture.Root 'collisions.txt'
        Set-Content -LiteralPath $collisionsFile -Value 'skills/rpi'

        Invoke-ComponentCopy -Fixture $script:powerShellFixture -Component $script:AllComponents -KeepExisting -Collisions @('skills/rpi') | Out-Null
        Invoke-BashComponentCopy -Fixture $script:bashFixture -Component $script:AllComponents -Environment @{ KEEP_EXISTING = 'true'; COLLISIONS_FILE = $collisionsFile } | Out-Null

        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Get-Content -LiteralPath (Join-Path $fixture.Target '.github/skills/rpi/SKILL.md') -Raw | Should -Be '# Local skill'
            @((Get-TrackingManifest -Fixture $fixture).files.Keys) | Should -Not -Contain '.github/skills/rpi/SKILL.md'
        }
    }

    It 'Preserves identical tracking across broad and narrow reruns' {
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            if ($fixture -eq $script:powerShellFixture) {
                Invoke-ComponentCopy -Fixture $fixture -Component $script:AllComponents | Out-Null
                Invoke-ComponentCopy -Fixture $fixture -Component @('agents/rpi-planner.md') | Out-Null
            }
            else {
                Invoke-BashComponentCopy -Fixture $fixture -Component $script:AllComponents | Out-Null
                $LASTEXITCODE | Should -Be 0
                $narrowOutput = Invoke-BashComponentCopy `
                    -Fixture $fixture -Component @('agents/rpi-planner.md')
                $LASTEXITCODE | Should -Be 0 -Because $narrowOutput
            }
        }

        $powerShellManifest = Get-TrackingManifest -Fixture $script:powerShellFixture
        $bashManifest = Get-TrackingManifest -Fixture $script:bashFixture
        @($powerShellManifest.files.Keys | Sort-Object) | Should -Be @($bashManifest.files.Keys | Sort-Object)
        @($powerShellManifest.selection.components) | Should -Be @($bashManifest.selection.components)
        @($powerShellManifest.selection.components) | Should -Be $script:AllComponents
    }

    It 'Exits non-zero and writes nothing for a component outside manifest membership' {
        Invoke-BashComponentCopy -Fixture $script:bashFixture -Component @('agents/absent.md') | Out-Null
        $LASTEXITCODE | Should -Not -Be 0

        Test-Path -LiteralPath (Join-Path $script:bashFixture.Target '.hve-tracking.json') | Should -BeFalse
    }

    It 'Exits non-zero for an unsupported manifest schema version' {
        $legacy = @{ source = 'microsoft/hve-core'; version = '3.3.100'; package = 'hve-core'; files = @{} }
        $legacy | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:bashFixture.Target '.hve-tracking.json')

        $output = Invoke-BashComponentCopy -Fixture $script:bashFixture -Component @('agents/rpi-agent.md')
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'clean reinstall'
        Test-Path -LiteralPath (Join-Path $script:bashFixture.Target '.github/agents') | Should -BeFalse
    }

    It 'Exits non-zero in both implementations when the plugin manifest is absent' {
        foreach ($fixture in @($script:powerShellFixture, $script:bashFixture)) {
            Remove-Item -LiteralPath (Join-Path $fixture.Source 'plugin.json') -Force
        }

        { Invoke-ComponentCopy -Fixture $script:powerShellFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*Plugin manifest not found*'
        $bashOutput = Invoke-BashComponentCopy -Fixture $script:bashFixture -Component @('agents/rpi-agent.md')
        $LASTEXITCODE | Should -Not -Be 0
        $bashOutput | Should -Match 'Plugin manifest not found'
    }
}

Describe 'component-copy destination containment' -Tag 'Unit' {
    BeforeEach {
        $script:containmentFixture = New-ComponentCopyFixture
        $script:outsideRoot = Join-Path $script:containmentFixture.Root 'outside'
        New-Item -ItemType Directory -Path $script:outsideRoot -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:outsideRoot 'bystander.txt') -Value 'original' -NoNewline
    }

    It 'Refuses a component whose destination parent is a symbolic link' {
        if (-not $script:containmentFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $linkPath = Join-Path $script:containmentFixture.Target '.github/skills'
        New-Item -ItemType Directory -Path (Split-Path $linkPath -Parent) -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path $linkPath -Target $script:outsideRoot -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:containmentFixture -Component @('skills/rpi') } |
            Should -Throw -ExpectedMessage '*resolves through a link*'

        # The escape is what matters, not only the exception: nothing may land
        # outside the target root.
        @(Get-ChildItem -LiteralPath $script:outsideRoot -File).Name | Should -Be @('bystander.txt')
    }

    It 'Refuses a component whose destination parent is a directory junction' {
        $junctionPath = Join-Path $script:containmentFixture.Target '.github/skills'
        New-Item -ItemType Directory -Path (Split-Path $junctionPath -Parent) -Force | Out-Null

        # New-Item -ItemType Junction reports success on non-Windows hosts while
        # creating nothing, so the junction is confirmed to exist and to carry
        # the ReparsePoint attribute before the case is treated as applicable.
        $junctionCreated = $false
        try {
            New-Item -ItemType Junction -Path $junctionPath -Target $script:outsideRoot -ErrorAction Stop | Out-Null
            if (Test-Path -LiteralPath $junctionPath) {
                $entry = Get-Item -LiteralPath $junctionPath -Force
                $junctionCreated = [bool]($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint)
            }
        }
        catch {
            $junctionCreated = $false
        }

        if (-not $junctionCreated) {
            Set-ItResult -Skipped -Because 'directory junctions are unavailable on this platform'
            return
        }

        { Invoke-ComponentCopy -Fixture $script:containmentFixture -Component @('skills/rpi') } |
            Should -Throw -ExpectedMessage '*resolves through a link*'

        @(Get-ChildItem -LiteralPath $script:outsideRoot -File).Name | Should -Be @('bystander.txt')
    }

    It 'Installs normally when no destination ancestor is a link' {
        Invoke-ComponentCopy -Fixture $script:containmentFixture -Component @('skills/rpi') | Out-Null

        Test-Path -LiteralPath (Join-Path $script:containmentFixture.Target '.github/skills/rpi/SKILL.md') |
            Should -BeTrue
    }

    It 'Refuses a link planted between the preflight check and the write' {
        if (-not $script:containmentFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        # Preflight passes because the path is clean, then the parent is
        # replaced by a link before the copy. The write-site re-verification is
        # the only thing standing between that race and an escaped write.
        $agentsDir = Join-Path $script:containmentFixture.Target '.github/agents'
        New-Item -ItemType Directory -Path $agentsDir -Force | Out-Null
        Invoke-ComponentCopy -Fixture $script:containmentFixture -Component @('agents/rpi-agent.md') | Out-Null

        Remove-Item -LiteralPath $agentsDir -Recurse -Force
        New-Item -ItemType SymbolicLink -Path $agentsDir -Target $script:outsideRoot -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:containmentFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*resolves through a link*'

        @(Get-ChildItem -LiteralPath $script:outsideRoot -File).Name | Should -Be @('bystander.txt')
    }
}

Describe 'component-copy source and manifest link refusal' -Tag 'Unit' {
    BeforeEach {
        $script:linkFixture = New-ComponentCopyFixture
        $script:linkOutside = Join-Path $script:linkFixture.Root 'outside'
        New-Item -ItemType Directory -Path $script:linkOutside -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:linkOutside 'secret.txt') -Value 'outside-secret' -NoNewline
    }

    It 'Refuses a skill whose source directory is a link, in normal and report-only modes' {
        if (-not $script:linkFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $skillPath = $script:linkFixture.SkillSource
        Remove-Item -LiteralPath $skillPath -Recurse -Force
        Set-Content -LiteralPath (Join-Path $script:linkOutside 'SKILL.md') -Value '# Outside' -NoNewline
        New-Item -ItemType SymbolicLink -Path $skillPath -Target $script:linkOutside -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('skills/rpi') } |
            Should -Throw -ExpectedMessage '*source resolves through a link*'
        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('skills/rpi') -ReportOnly } |
            Should -Throw -ExpectedMessage '*source resolves through a link*'

        Get-TargetFile -Fixture $script:linkFixture | Should -BeNullOrEmpty
    }

    It 'Refuses a component whose source ancestor directory is a link' {
        if (-not $script:linkFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $ancestorPath = Join-Path $script:linkFixture.Source 'plugins/base/agents'
        Remove-Item -LiteralPath $ancestorPath -Recurse -Force
        Set-Content -LiteralPath (Join-Path $script:linkOutside 'rpi-agent.agent.md') -Value '# Outside agent' -NoNewline
        New-Item -ItemType SymbolicLink -Path $ancestorPath -Target $script:linkOutside -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*source resolves through a link*'

        Get-TargetFile -Fixture $script:linkFixture | Should -BeNullOrEmpty
    }

    It 'Refuses a single-file component whose source file is a link' {
        if (-not $script:linkFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $agentPath = Join-Path $script:linkFixture.Source 'plugins/base/agents/rpi-agent.agent.md'
        Remove-Item -LiteralPath $agentPath -Force
        New-Item -ItemType SymbolicLink -Path $agentPath -Target (Join-Path $script:linkOutside 'secret.txt') -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*source resolves through a link*'

        Get-TargetFile -Fixture $script:linkFixture | Should -BeNullOrEmpty
    }

    It 'Refuses a tracking manifest that is a link and leaves its target unchanged' {
        if (-not $script:linkFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $victim = Join-Path $script:linkOutside 'victim.json'
        Set-Content -LiteralPath $victim -Value '{"schemaVersion":2,"files":{}}' -NoNewline
        $before = [System.IO.File]::ReadAllBytes($victim)
        New-Item -ItemType SymbolicLink -Path (Join-Path $script:linkFixture.Target '.hve-tracking.json') -Target $victim -ErrorAction Stop | Out-Null

        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*Tracking manifest*is a link*'

        [System.IO.File]::ReadAllBytes($victim) | Should -Be $before
        Test-Path -LiteralPath (Join-Path $script:linkFixture.Target '.github') | Should -BeFalse

        # A dangling link must be refused too, even where Test-Path reports it as
        # absent; the mock simulates PowerShell releases that behave that way.
        $manifestLink = Join-Path $script:linkFixture.Target '.hve-tracking.json'
        Remove-Item -LiteralPath $manifestLink -Force
        $danglingTarget = Join-Path $script:linkOutside 'dangling-manifest.json'
        New-Item -ItemType SymbolicLink -Path $manifestLink -Target $danglingTarget -ErrorAction Stop | Out-Null
        $realTestPath = Get-Command -Name Test-Path -CommandType Cmdlet
        Mock Test-Path { & $realTestPath @PesterBoundParameters }
        Mock Test-Path { return $false } -ParameterFilter { $LiteralPath -like '*.hve-tracking.json' }

        { Invoke-ComponentCopy -Fixture $script:linkFixture -Component @('agents/rpi-agent.md') } |
            Should -Throw -ExpectedMessage '*Tracking manifest*is a link*'

        [System.IO.File]::Exists($danglingTarget) | Should -BeFalse
        [System.IO.Directory]::Exists((Join-Path $script:linkFixture.Target '.github')) | Should -BeFalse
    }
}

Describe 'component-copy containment parity' -Tag 'Unit' -Skip:(-not $script:BashAvailable) {
    BeforeEach {
        $script:parityFixture = New-ComponentCopyFixture
        $script:parityOutside = Join-Path $script:parityFixture.Root 'outside'
        New-Item -ItemType Directory -Path $script:parityOutside -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:parityOutside 'bystander.txt') -Value 'original' -NoNewline
    }

    It 'Reaches the same refusal verdict in both shells for a symlinked destination parent' {
        if (-not $script:parityFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $linkPath = Join-Path $script:parityFixture.Target '.github/skills'
        New-Item -ItemType Directory -Path (Split-Path $linkPath -Parent) -Force | Out-Null
        New-Item -ItemType SymbolicLink -Path $linkPath -Target $script:parityOutside -ErrorAction Stop | Out-Null

        $powerShellRefused = $false
        try { Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('skills/rpi') | Out-Null }
        catch { $powerShellRefused = $true }

        $bashOutput = Invoke-BashComponentCopy -Fixture $script:parityFixture -Component @('skills/rpi')
        $bashRefused = $LASTEXITCODE -ne 0

        # Behavioural equivalence is the contract; message text is not required
        # to match between the two implementations.
        $bashRefused | Should -Be $powerShellRefused
        $bashOutput | Should -Match 'resolves through a link'
        @(Get-ChildItem -LiteralPath $script:parityOutside -File).Name | Should -Be @('bystander.txt')
    }

    It 'Reaches the same accept verdict in both shells for a clean destination' {
        Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md') | Out-Null
        $powerShellInstalled = Test-Path -LiteralPath (Join-Path $script:parityFixture.Target '.github/agents/rpi-agent.agent.md')

        $bashFixture = New-ComponentCopyFixture
        Invoke-BashComponentCopy -Fixture $bashFixture -Component @('agents/rpi-agent.md') | Out-Null
        $bashInstalled = Test-Path -LiteralPath (Join-Path $bashFixture.Target '.github/agents/rpi-agent.agent.md')

        $bashInstalled | Should -Be $powerShellInstalled
        $powerShellInstalled | Should -BeTrue
    }

    It 'Reaches the same refusal verdict in both shells for a linked source skill directory' {
        if (-not $script:parityFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $skillPath = $script:parityFixture.SkillSource
        Remove-Item -LiteralPath $skillPath -Recurse -Force
        Set-Content -LiteralPath (Join-Path $script:parityOutside 'SKILL.md') -Value '# Outside' -NoNewline
        New-Item -ItemType SymbolicLink -Path $skillPath -Target $script:parityOutside -ErrorAction Stop | Out-Null

        $powerShellRefused = $false
        try { Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('skills/rpi') | Out-Null }
        catch { $powerShellRefused = $true }

        $bashOutput = Invoke-BashComponentCopy -Fixture $script:parityFixture -Component @('skills/rpi')
        $bashRefused = $LASTEXITCODE -ne 0

        $powerShellRefused | Should -BeTrue
        $bashRefused | Should -Be $powerShellRefused
        $bashOutput | Should -Match 'source resolves through a link'
        Get-TargetFile -Fixture $script:parityFixture | Should -BeNullOrEmpty
    }

    It 'Reaches the same refusal verdict in both shells for a linked single-file source' {
        if (-not $script:parityFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $agentPath = Join-Path $script:parityFixture.Source 'plugins/base/agents/rpi-agent.agent.md'
        Remove-Item -LiteralPath $agentPath -Force
        New-Item -ItemType SymbolicLink -Path $agentPath -Target (Join-Path $script:parityOutside 'bystander.txt') -ErrorAction Stop | Out-Null

        $powerShellRefused = $false
        try { Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md') | Out-Null }
        catch { $powerShellRefused = $true }

        $bashOutput = Invoke-BashComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md')
        $bashRefused = $LASTEXITCODE -ne 0

        $powerShellRefused | Should -BeTrue
        $bashRefused | Should -Be $powerShellRefused
        $bashOutput | Should -Match 'source resolves through a link'
        Get-TargetFile -Fixture $script:parityFixture | Should -BeNullOrEmpty
    }

    It 'Reaches the same refusal verdict in both shells for a linked tracking manifest' {
        if (-not $script:parityFixture.SymlinkAvailable) {
            Set-ItResult -Skipped -Because 'symbolic links are unavailable'
            return
        }

        $victim = Join-Path $script:parityOutside 'victim.json'
        Set-Content -LiteralPath $victim -Value '{"schemaVersion":2,"files":{}}' -NoNewline
        $before = [System.IO.File]::ReadAllBytes($victim)
        New-Item -ItemType SymbolicLink -Path (Join-Path $script:parityFixture.Target '.hve-tracking.json') -Target $victim -ErrorAction Stop | Out-Null

        $powerShellRefused = $false
        try { Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md') | Out-Null }
        catch { $powerShellRefused = $true }

        $bashOutput = Invoke-BashComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md')
        $bashRefused = $LASTEXITCODE -ne 0

        $powerShellRefused | Should -BeTrue
        $bashRefused | Should -Be $powerShellRefused
        $bashOutput | Should -Match 'is a link'
        [System.IO.File]::ReadAllBytes($victim) | Should -Be $before

        # Both shells must also refuse a dangling manifest link.
        $manifestLink = Join-Path $script:parityFixture.Target '.hve-tracking.json'
        Remove-Item -LiteralPath $manifestLink -Force
        $danglingTarget = Join-Path $script:parityOutside 'dangling-manifest.json'
        New-Item -ItemType SymbolicLink -Path $manifestLink -Target $danglingTarget -ErrorAction Stop | Out-Null

        $powerShellRefusedDangling = $false
        try { Invoke-ComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md') | Out-Null }
        catch { $powerShellRefusedDangling = $true }

        $bashDanglingOutput = Invoke-BashComponentCopy -Fixture $script:parityFixture -Component @('agents/rpi-agent.md')
        $bashRefusedDangling = $LASTEXITCODE -ne 0

        $powerShellRefusedDangling | Should -BeTrue
        $bashRefusedDangling | Should -Be $powerShellRefusedDangling
        $bashDanglingOutput | Should -Match 'is a link'
        [System.IO.File]::Exists($danglingTarget) | Should -BeFalse
    }
}
