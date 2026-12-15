#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Describe 'Select-Grader' -Tag 'Unit' {
    BeforeAll {
        $script:scriptPath = Join-Path $PSScriptRoot '../scripts/vally/Select-Grader.ps1'
        $script:bashScriptPath = Join-Path $PSScriptRoot '../scripts/vally/select-grader.sh'
        Get-Command bash -ErrorAction Stop | Out-Null

        function Invoke-GraderSelector {
            param(
                [Parameter(Mandatory)]
                [ValidateSet('PowerShell', 'Bash')]
                [string]$Implementation,

                [Parameter(Mandatory)]
                [string]$Kind,

                [Parameter(Mandatory)]
                [string]$Check,

                [Parameter()]
                [string]$GraderType,

                [Parameter()]
                [switch]$Advisory
            )

            if ($Implementation -eq 'PowerShell') {
                $parameters = @{
                    Kind = $Kind
                    Check = $Check
                }
                if (-not [string]::IsNullOrWhiteSpace($GraderType)) {
                    $parameters.GraderType = $GraderType
                }
                if ($Advisory.IsPresent) {
                    $parameters.Advisory = $true
                }
                return (& $script:scriptPath @parameters 2>&1 | Out-String).TrimEnd()
            }

            $arguments = @($script:bashScriptPath, '--kind', $Kind, '--check', $Check)
            if (-not [string]::IsNullOrWhiteSpace($GraderType)) {
                $arguments += @('--grader-type', $GraderType)
            }
            if ($Advisory.IsPresent) {
                $arguments += '--advisory'
            }
            $output = & bash @arguments 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                throw $output.Trim()
            }
            $output.TrimEnd()
        }
    }

    Context 'Parameter validation' {
        It 'Has a mandatory <Name> parameter' -ForEach @(
            @{ Name = 'Kind' }
            @{ Name = 'Check' }
        ) {
            $parameter = (Get-Command $script:scriptPath).Parameters[$Name]
            $attributes = $parameter.Attributes |
                Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
            $parameter | Should -Not -BeNullOrEmpty
            $attributes.Mandatory | Should -BeTrue
        }

        It 'Rejects invalid kinds and unsupported explicit grader types' {
            {
                Invoke-GraderSelector -Implementation PowerShell `
                    -Kind invalid -Check required-frontmatter-fields `
                    -GraderType output-matches
            } | Should -Throw
            {
                Invoke-GraderSelector -Implementation Bash `
                    -Kind prompt -Check required-frontmatter-fields `
                    -GraderType unsupported
            } | Should -Throw
        }
    }

    Context 'Explicit grader selection' {
        It 'Emits a valid <Type> block in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'Bash'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'PowerShell'; Type = 'skill-invocation'; Marker = 'required: ["check-name"]' }
            @{ Implementation = 'Bash'; Type = 'skill-invocation'; Marker = 'required: ["check-name"]' }
            @{ Implementation = 'PowerShell'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'Bash'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'PowerShell'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'Bash'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'PowerShell'; Type = 'output-contains'; Marker = 'substring:' }
            @{ Implementation = 'Bash'; Type = 'output-contains'; Marker = 'substring:' }
            @{ Implementation = 'PowerShell'; Type = 'output-matches'; Marker = 'pattern:' }
            @{ Implementation = 'Bash'; Type = 'output-matches'; Marker = 'pattern:' }
            @{ Implementation = 'PowerShell'; Type = 'prompt'; Marker = 'threshold: 0.85' }
            @{ Implementation = 'Bash'; Type = 'prompt'; Marker = 'threshold: 0.85' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check 'check name' -GraderType $Type
            $block | Should -Match ([Regex]::Escape($Marker))
            $block | Should -Match 'name: check-name'
            if ($Type -eq 'prompt') {
                $block | Should -Match '1 to 5'
                $block | Should -Not -Match 'Score 0'
            }
            if ($Type -in @('completed', 'diff-empty')) {
                $block | Should -Not -Match '(?m)^\s+config:'
            }
        }

        It 'Normalizes alias <Alias> to <Expected> in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Alias = 'regex'; Expected = 'output-matches' }
            @{ Implementation = 'Bash'; Alias = 'regex'; Expected = 'output-matches' }
            @{ Implementation = 'PowerShell'; Alias = 'contains'; Expected = 'output-contains' }
            @{ Implementation = 'Bash'; Alias = 'contains'; Expected = 'output-contains' }
            @{ Implementation = 'PowerShell'; Alias = 'semantic_similarity'; Expected = 'prompt' }
            @{ Implementation = 'Bash'; Alias = 'semantic_similarity'; Expected = 'prompt' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check alias-check -GraderType $Alias
            $block | Should -Match "type: $Expected"
        }
    }

    Context 'Deterministic check mapping' {
        It 'Resolves documented <Kind> checks by title in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Kind = 'prompt'; Check = 'Required Frontmatter Fields'; Expected = 'output-matches' }
            @{ Implementation = 'Bash'; Kind = 'prompt'; Check = 'Required Frontmatter Fields'; Expected = 'output-matches' }
            @{ Implementation = 'PowerShell'; Kind = 'instructions'; Check = 'ApplyTo Glob Validity'; Expected = 'prompt' }
            @{ Implementation = 'Bash'; Kind = 'instructions'; Check = 'ApplyTo Glob Validity'; Expected = 'prompt' }
            @{ Implementation = 'PowerShell'; Kind = 'agent'; Check = 'Tool Restrictions Format'; Expected = 'prompt' }
            @{ Implementation = 'Bash'; Kind = 'agent'; Check = 'Tool Restrictions Format'; Expected = 'prompt' }
            @{ Implementation = 'PowerShell'; Kind = 'skill'; Check = 'Troubleshooting Section'; Expected = 'output-matches' }
            @{ Implementation = 'Bash'; Kind = 'skill'; Check = 'Troubleshooting Section'; Expected = 'output-matches' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind $Kind -Check $Check
            $block | Should -Match "type: $Expected"
        }

        It 'Resolves check ids case-insensitively in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check 'REQUIRED-FRONTMATTER-FIELDS'
            $block | Should -Match 'type: output-matches'
            $block | Should -Match 'name: required-frontmatter-fields'
        }

        It 'Rejects unknown checks when no grader type is supplied in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            {
                Invoke-GraderSelector -Implementation $Implementation `
                    -Kind prompt -Check 'unknown check xyz'
            } | Should -Throw -ExpectedMessage '*not found*'
        }
    }

    Context 'Names and advisory state' {
        It 'Slugifies names and enforces the length cap in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $check = ('Very Long Check Name ' * 8).Trim()
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check $check -GraderType completed
            $name = [Regex]::Match($block, '(?m)^\s+name: (.+)$').Groups[1].Value
            $name | Should -Match '^[a-z0-9][a-z0-9-]*$'
            $name.Length | Should -BeLessOrEqual 60
        }

        It 'Avoids a grader type name collision in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check completed -GraderType completed
            $block | Should -Match 'name: completed-check'
        }

        It 'Emits must_pass false when advisory in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check 'Required Frontmatter Fields' -Advisory
            $block | Should -Match '(?m)^\s+must_pass: false$'
        }

        It 'Keeps PowerShell and Bash output byte-equivalent' {
            $powerShell = Invoke-GraderSelector -Implementation PowerShell `
                -Kind agent -Check 'Tool Restrictions Format' -Advisory
            $bash = Invoke-GraderSelector -Implementation Bash `
                -Kind agent -Check 'Tool Restrictions Format' -Advisory
            $bash.Replace("`r`n", "`n") |
                Should -BeExactly $powerShell.Replace("`r`n", "`n")
        }
    }
}
