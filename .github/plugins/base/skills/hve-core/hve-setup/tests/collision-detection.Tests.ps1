#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# Discovery-time capability probe: the Bash parity fixtures execute the real
# collision-detection.sh, which delegates to component-copy.sh and requires
# Bash 4+ (associative arrays) and jq. macOS ships Bash 3.2 at /bin/bash.
$script:BashCommand = Get-Command bash -ErrorAction SilentlyContinue
if ($IsWindows -and $script:BashCommand -and
    $script:BashCommand.Source -eq (Join-Path $env:SystemRoot 'System32/bash.exe')) {
    $script:BashCommand = $null
}
$script:BashMajorVersion = if ($script:BashCommand) {
    $ver = (& $script:BashCommand.Source -c 'echo ${BASH_VERSINFO[0]}' 2>$null | Out-String).Trim()
    if ($ver -match '^\d+$') { [int]$ver } else { 0 }
} else { 0 }
$script:BashAvailable = ($script:BashMajorVersion -ge 4) -and [bool](Get-Command jq -ErrorAction SilentlyContinue)

BeforeAll {
    $script:PowerShellScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/collision-detection.ps1')).Path
    $script:BashScript = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/collision-detection.sh')).Path
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../../../../..')).Path
    $script:FixtureCounter = 0

    # Real plugin manifest members used as the detection input.
    $script:Components = @('agents/reporting/subagents/outlook-drafter.md', 'skills/rpi/rpi')

    function script:New-CollisionFixture {
        param([string[]]$ExistingTarget = @())

        $script:FixtureCounter++
        $target = Join-Path $TestDrive "collision-$($script:FixtureCounter)"
        New-Item -ItemType Directory -Path $target -Force | Out-Null

        foreach ($relative in $ExistingTarget) {
            $full = Join-Path $target $relative
            if ($relative.EndsWith('/')) {
                New-Item -ItemType Directory -Path $full -Force | Out-Null
                continue
            }
            New-Item -ItemType Directory -Path (Split-Path $full -Parent) -Force | Out-Null
            Set-Content -LiteralPath $full -Value '# Local' -NoNewline
        }
        return $target
    }

    function script:Get-KeyValue {
        param([string]$Output, [string]$Key)

        $match = [regex]::Match($Output, "(?m)^$([regex]::Escape($Key))=(.*)$")
        if (-not $match.Success) { return @() }
        return @($match.Groups[1].Value.Trim() -split ',' | Where-Object { $_ })
    }
}

Describe 'collision-detection parameter contract' -Tag 'Unit' {
    BeforeAll {
        $script:command = Get-Command -Name $script:PowerShellScript
        $script:powerShellSource = Get-Content -LiteralPath $script:PowerShellScript -Raw
        $script:bashSource = Get-Content -LiteralPath $script:BashScript -Raw
    }

    It 'Declares the source, target, and component parameters' {
        foreach ($name in @('HveCoreBasePath', 'TargetRoot', 'Component')) {
            $script:command.Parameters.Keys | Should -Contain $name
            $attributes = @($script:command.Parameters[$name].Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] })
            @($attributes | Where-Object { $_.Mandatory }).Count | Should -Be 1
        }
    }

    It 'Declares no package identity in either implementation' {
        $script:command.Parameters.Keys | Should -Not -Contain 'PackageName'
        $script:powerShellSource | Should -Not -Match '(?i)PackageName'
        $script:bashSource | Should -Not -Match 'package_name'
        $script:bashSource | Should -Match '<target_root> <component\.\.\.>'
    }

    It 'Delegates to component-copy report mode in both implementations' {
        $script:powerShellSource | Should -Match 'component-copy\.ps1'
        $script:powerShellSource | Should -Match '-ReportOnly'
        $script:bashSource | Should -Match 'component-copy\.sh'
        $script:bashSource | Should -Match 'REPORT_ONLY=true'
    }
}

Describe 'collision-detection component reporting' -Tag 'Unit' {
    It 'Reports canonical maturity and target for every selected component' {
        $target = New-CollisionFixture
        $output = & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String

        $output | Should -Match 'COMPONENT=agents/reporting/subagents/outlook-drafter\.md\|KIND=agent\|MATURITY=stable\|TARGET=\.github/agents/reporting/subagents/outlook-drafter\.agent\.md\|EXISTS=false'
        $output | Should -Match 'COMPONENT=skills/rpi/rpi\|KIND=skill\|MATURITY=stable\|TARGET=\.github/skills/rpi/rpi\|EXISTS=false'
        $output | Should -Match 'COLLISIONS_DETECTED=false'
    }

    It 'Reports the schema-default maturity for a formerly experimental component' {
        $target = New-CollisionFixture
        $output = & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component @('skills/hve-core/hve-builder') 6>&1 | Out-String

        $output | Should -Match 'MATURITY=stable'
        $output | Should -Not -Match 'MATURITY=experimental'
        @(Get-ChildItem -LiteralPath $target -Recurse -File -Force) | Should -BeNullOrEmpty
    }

    It 'Reports a file collision on the full target path' {
        $target = New-CollisionFixture -ExistingTarget @('.github/agents/reporting/subagents/outlook-drafter.agent.md')
        $output = & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String

        $output | Should -Match 'COLLISIONS_DETECTED=true'
        Get-KeyValue -Output $output -Key 'COLLISION_COMPONENTS' | Should -Be @('agents/reporting/subagents/outlook-drafter.md')
        Get-KeyValue -Output $output -Key 'COLLISION_TARGETS' | Should -Be @('.github/agents/reporting/subagents/outlook-drafter.agent.md')
    }

    It 'Reports a skill collision on the target directory' {
        $target = New-CollisionFixture -ExistingTarget @('.github/skills/rpi/rpi/')
        $output = & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String

        Get-KeyValue -Output $output -Key 'COLLISION_COMPONENTS' | Should -Be @('skills/rpi/rpi')
        Get-KeyValue -Output $output -Key 'COLLISION_TARGETS' | Should -Be @('.github/skills/rpi/rpi')
    }

    It 'Reports an unrelated existing agent as no collision' {
        $target = New-CollisionFixture -ExistingTarget @('.github/agents/hve-core/unrelated.agent.md')
        $output = & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String

        $output | Should -Match 'COLLISIONS_DETECTED=false'
    }

    It 'Rejects a component the plugin manifest does not declare' {
        $target = New-CollisionFixture
        { & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component @('agents/hve-core/absent.md') } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'
    }

    It 'Rejects a real component the plugin manifest excludes' {
        $target = New-CollisionFixture
        { & $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component @('skills/experimental/caveman') } |
            Should -Throw -ExpectedMessage '*not declared in the plugin manifest*'
        @(Get-ChildItem -LiteralPath $target -Recurse -File -Force) | Should -BeNullOrEmpty
    }
}

Describe 'collision-detection PowerShell and Bash parity' -Tag 'Unit' -Skip:(-not $script:BashAvailable) {
    It 'Produces identical output without collisions' {
        $target = New-CollisionFixture
        $powerShellOutput = (& $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String).Trim()
        $bashOutput = (& bash $script:BashScript $script:RepoRoot $target @script:Components 2>&1 | Out-String).Trim()

        $bashOutput | Should -Be $powerShellOutput
    }

    It 'Produces identical output with file and skill collisions' {
        $target = New-CollisionFixture -ExistingTarget @('.github/agents/reporting/subagents/outlook-drafter.agent.md', '.github/skills/rpi/rpi/')
        $powerShellOutput = (& $script:PowerShellScript -HveCoreBasePath $script:RepoRoot -TargetRoot $target -Component $script:Components 6>&1 | Out-String).Trim()
        $bashOutput = (& bash $script:BashScript $script:RepoRoot $target @script:Components 2>&1 | Out-String).Trim()

        $bashOutput | Should -Be $powerShellOutput
        $bashOutput | Should -Match 'COLLISIONS_DETECTED=true'
    }

    It 'Exits non-zero for a component the plugin manifest does not declare' {
        $target = New-CollisionFixture
        & bash $script:BashScript $script:RepoRoot $target 'agents/hve-core/absent.md' 2>&1 | Out-Null

        $LASTEXITCODE | Should -Not -Be 0
    }
}
