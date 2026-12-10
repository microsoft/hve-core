#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Describe 'Select-Grader' -Tag 'Unit' {
    BeforeAll {
        $script:scriptPath = Join-Path $PSScriptRoot '../scripts/Select-Grader.ps1'
        $script:bashScriptPath = Join-Path $PSScriptRoot '../scripts/select-grader.sh'
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../../../../..')).Path
        $script:schemaModulePath = Join-Path $script:repoRoot 'scripts/evals/Modules/EvalSpecSchema.psm1'
        Import-Module powershell-yaml -ErrorAction Stop
        Import-Module $script:schemaModulePath -Force
        Get-Command bash -ErrorAction Stop | Out-Null

        function Invoke-GraderSelector {
            param(
                [Parameter(Mandatory)][string]$Implementation,
                [Parameter(Mandatory)][string]$Check,
                [Parameter(Mandatory)][string]$Type,
                [string]$PowerShellPath = $script:scriptPath,
                [string]$BashPath = $script:bashScriptPath,
                [switch]$AutoDetect
            )

            if ($Implementation -eq 'PowerShell') {
                if ($AutoDetect) {
                    return (& $PowerShellPath -Kind agent -Check $Check | Out-String).TrimEnd()
                }
                return (& $PowerShellPath -Kind agent -Check $Check -GraderType $Type | Out-String).TrimEnd()
            }

            $arguments = @('--kind', 'agent', '--check', $Check)
            if (-not $AutoDetect) { $arguments += @('--grader-type', $Type) }
            $output = & bash $BashPath @arguments 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) { throw $output.Trim() }
            return $output.TrimEnd()
        }
    }

    Context 'Parameter validation' {
        It 'Has a mandatory <Name> parameter' -ForEach @(
            @{ Name = 'Kind' }
            @{ Name = 'Check' }
        ) {
            $param = (Get-Command $script:scriptPath).Parameters[$Name]
            $param | Should -Not -BeNullOrEmpty
            $attr = $param.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
            $attr.Mandatory | Should -BeTrue
        }

        It 'Rejects an invalid Kind value' {
            { & $script:scriptPath -Kind 'invalid' -Check 'x' } | Should -Throw
        }
    }

    Context 'Explicit grader type override' {
        It 'Emits and validates a <Type> grader block identically in PowerShell and bash' -ForEach @(
            @{ Type = 'diff-empty'; Keys = @() }
            @{ Type = 'diff-contains'; Keys = @('value') }
            @{ Type = 'diff-not-contains'; Keys = @('value') }
            @{ Type = 'tool-calls'; Keys = @('required') }
            @{ Type = 'skill-invocation'; Keys = @('required') }
            @{ Type = 'file-exists'; Keys = @('path') }
            @{ Type = 'file-not-exists'; Keys = @('path') }
            @{ Type = 'file-matches'; Keys = @('path', 'pattern') }
            @{ Type = 'file-not-matches'; Keys = @('path', 'pattern') }
            @{ Type = 'run-command'; Keys = @('command') }
            @{ Type = 'completed'; Keys = @() }
            @{ Type = 'loop-outcome'; Keys = @('max_acceptable_retries') }
            @{ Type = 'max-repeat'; Keys = @('max') }
            @{ Type = 'error-count'; Keys = @('max') }
            @{ Type = 'output-contains'; Keys = @('substring') }
            @{ Type = 'output-not-contains'; Keys = @('substring') }
            @{ Type = 'output-matches'; Keys = @('pattern') }
            @{ Type = 'output-not-matches'; Keys = @('pattern') }
            @{ Type = 'prompt'; Keys = @('prompt', 'scoring', 'threshold', 'evidence', 'evidence_read_budget') }
            @{ Type = 'panel'; Keys = @('models', 'aggregation', 'criteria', 'overall_threshold', 'evidence', 'evidence_read_budget') }
        ) {
            $powerShellBlock = Invoke-GraderSelector -Implementation PowerShell -Check "parity-$Type" -Type $Type
            $bashBlock = Invoke-GraderSelector -Implementation Bash -Check "parity-$Type" -Type $Type
            $document = ConvertFrom-Yaml -Yaml "graders:`n$powerShellBlock"
            $grader = @($document.graders)[0]
            $spec = @{
                name = 'grader-selector-contract'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli = @(@{ name = 'grader-selector-case'; prompt = 'exercise'; graders = @($grader) })
            }

            $powerShellBlock | Should -BeExactly $bashBlock
            $grader.type | Should -Be $Type
            $grader.name | Should -Be "parity-$Type"
            foreach ($key in $Keys) {
                $grader.config.Contains($key) | Should -BeTrue
            }
            @(Test-EvalSpecCompliance -Spec $spec -SpecPath 'inline.yaml' -RepoRoot $script:repoRoot).Count |
                Should -Be 0

        }
    }

    Context 'Instructions kind reference special-case' {
        It 'Resolves the instructions reference without a trailing plural' {
            { & $script:scriptPath -Kind instructions -Check 'some-check' -GraderType output-matches } |
                Should -Not -Throw
            $block = & $script:scriptPath -Kind instructions -Check 'some-check' -GraderType output-matches | Out-String
            $block | Should -Match 'name: some-check'
        }
    }

    Context 'Grader auto-detection from the per-kind reference' {
        It 'Resolves a recommended grader for a documented check heading' {
            $block = & $script:scriptPath -Kind prompt -Check 'Required Frontmatter Fields' | Out-String

            $block | Should -Match 'name: Required Frontmatter Fields'
            $block | Should -Match 'type: (prompt|output-contains|output-matches)'
        }

        It 'Throws when the check is not found in the reference' {
            { & $script:scriptPath -Kind prompt -Check 'this-heading-does-not-exist-xyz' } |
                Should -Throw -ExpectedMessage '*not found*'
        }

        It 'Detects the longest explicit <Type> token identically in both helpers' -ForEach @(
            @{ Type = 'file-matches' }
            @{ Type = 'file-not-matches' }
            @{ Type = 'diff-contains' }
            @{ Type = 'diff-not-contains' }
            @{ Type = 'panel' }
        ) {
            $root = Join-Path $TestDrive "auto-$Type"
            $scripts = Join-Path $root 'scripts'
            $references = Join-Path $root 'references'
            New-Item -ItemType Directory -Path $scripts, $references -Force | Out-Null
            $powerShellPath = Join-Path $scripts 'Select-Grader.ps1'
            $bashPath = Join-Path $scripts 'select-grader.sh'
            Copy-Item -LiteralPath $script:scriptPath -Destination $powerShellPath
            Copy-Item -LiteralPath $script:bashScriptPath -Destination $bashPath
            Set-Content -LiteralPath (Join-Path $references 'agents.md') -Value @"
# Agent

## Auto contract

Use $Type to observe the expected footprint.
"@

            $powerShellBlock = Invoke-GraderSelector -Implementation PowerShell `
                -Check 'Auto contract' -Type $Type -PowerShellPath $powerShellPath -BashPath $bashPath -AutoDetect
            $bashBlock = Invoke-GraderSelector -Implementation Bash `
                -Check 'Auto contract' -Type $Type -PowerShellPath $powerShellPath -BashPath $bashPath -AutoDetect

            $powerShellBlock | Should -BeExactly $bashBlock
            $powerShellBlock | Should -Match "type: $Type"
        }
    }
}
