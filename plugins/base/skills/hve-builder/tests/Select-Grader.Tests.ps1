#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Describe 'Select-Grader' -Tag 'Unit' {
    BeforeAll {
        $script:scriptPath = Join-Path $PSScriptRoot '../scripts/vally/Select-Grader.ps1'
        $script:bashScriptPath = Join-Path $PSScriptRoot '../scripts/vally/select-grader.sh'
        Import-Module powershell-yaml -ErrorAction Stop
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
                [switch]$Advisory,

                [Parameter()]
                [string]$TargetSkill,

                [Parameter()]
                [switch]$Disallowed,

                [Parameter()]
                [string]$ExpectedPath,

                [Parameter()]
                [AllowEmptyString()]
                [string]$ExpectedValue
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
                if (-not [string]::IsNullOrWhiteSpace($TargetSkill)) {
                    $parameters.TargetSkill = $TargetSkill
                }
                if ($Disallowed.IsPresent) {
                    $parameters.Disallowed = $true
                }
                if (-not [string]::IsNullOrWhiteSpace($ExpectedPath)) {
                    $parameters.ExpectedPath = $ExpectedPath
                }
                if ($PSBoundParameters.ContainsKey('ExpectedValue')) {
                    $parameters.ExpectedValue = $ExpectedValue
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
            if (-not [string]::IsNullOrWhiteSpace($TargetSkill)) {
                $arguments += @('--target-skill', $TargetSkill)
            }
            if ($Disallowed.IsPresent) {
                $arguments += '--disallowed'
            }
            if (-not [string]::IsNullOrWhiteSpace($ExpectedPath)) {
                $arguments += @('--expected-path', $ExpectedPath)
            }
            if ($PSBoundParameters.ContainsKey('ExpectedValue')) {
                $arguments += @('--expected-value', $ExpectedValue)
            }
            $output = & bash @arguments 2>&1 | Out-String
            if ($LASTEXITCODE -ne 0) {
                throw $output.Trim()
            }
            $output.TrimEnd()
        }

        function ConvertFrom-GraderBlock {
            param([Parameter(Mandatory)][string]$Block)

            $document = ConvertFrom-Yaml -Yaml "graders:`n$Block"
            @($document.graders)[0]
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
        It 'Emits a valid <Type> block with concrete inputs in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'Bash'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'PowerShell'; Type = 'error-count'; Marker = 'max: 0' }
            @{ Implementation = 'Bash'; Type = 'error-count'; Marker = 'max: 0' }
            @{ Implementation = 'PowerShell'; Type = 'skill-invocation'; Marker = 'required: ["code-review"]' }
            @{ Implementation = 'Bash'; Type = 'skill-invocation'; Marker = 'required: ["code-review"]' }
            @{ Implementation = 'PowerShell'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'Bash'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'PowerShell'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'Bash'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'PowerShell'; Type = 'diff-contains'; Marker = 'value: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'diff-contains'; Marker = 'value: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'diff-not-contains'; Marker = 'value: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'diff-not-contains'; Marker = 'value: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'file-exists'; Marker = 'path: "out/report.md"' }
            @{ Implementation = 'Bash'; Type = 'file-exists'; Marker = 'path: "out/report.md"' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-exists'; Marker = 'path: "out/report.md"' }
            @{ Implementation = 'Bash'; Type = 'file-not-exists'; Marker = 'path: "out/report.md"' }
            @{ Implementation = 'PowerShell'; Type = 'file-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'file-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'file-not-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'output-contains'; Marker = 'substring: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'output-contains'; Marker = 'substring: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-contains'; Marker = 'substring: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'output-not-contains'; Marker = 'substring: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'output-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'output-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'Bash'; Type = 'output-not-matches'; Marker = 'pattern: "expected-marker"' }
            @{ Implementation = 'PowerShell'; Type = 'prompt'; Marker = 'threshold: 0.85' }
            @{ Implementation = 'Bash'; Type = 'prompt'; Marker = 'threshold: 0.85' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check 'check name' -GraderType $Type `
                -TargetSkill 'code-review' -ExpectedPath 'out/report.md' `
                -ExpectedValue 'expected-marker'
            $block | Should -Match ([Regex]::Escape($Marker))
            $block | Should -Match 'name: check-name'
            if ($Type -eq 'prompt') {
                $block | Should -Match '1 to 5'
                $block | Should -Not -Match 'Score 0'
                $block | Should -Match 'evidence:'
            }
            if ($Type -in @('completed', 'diff-empty')) {
                $block | Should -Not -Match '(?m)^\s+config:'
            }
        }

        It 'Rejects missing concrete expectations for <Type> in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Type = 'skill-invocation' }
            @{ Implementation = 'Bash'; Type = 'skill-invocation' }
            @{ Implementation = 'PowerShell'; Type = 'output-contains' }
            @{ Implementation = 'Bash'; Type = 'output-contains' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-contains' }
            @{ Implementation = 'Bash'; Type = 'output-not-contains' }
            @{ Implementation = 'PowerShell'; Type = 'output-matches' }
            @{ Implementation = 'Bash'; Type = 'output-matches' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-matches' }
            @{ Implementation = 'Bash'; Type = 'output-not-matches' }
            @{ Implementation = 'PowerShell'; Type = 'diff-contains' }
            @{ Implementation = 'Bash'; Type = 'diff-contains' }
            @{ Implementation = 'PowerShell'; Type = 'diff-not-contains' }
            @{ Implementation = 'Bash'; Type = 'diff-not-contains' }
            @{ Implementation = 'PowerShell'; Type = 'file-exists' }
            @{ Implementation = 'Bash'; Type = 'file-exists' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-exists' }
            @{ Implementation = 'Bash'; Type = 'file-not-exists' }
            @{ Implementation = 'PowerShell'; Type = 'file-matches' }
            @{ Implementation = 'Bash'; Type = 'file-matches' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-matches' }
            @{ Implementation = 'Bash'; Type = 'file-not-matches' }
        ) {
            {
                Invoke-GraderSelector -Implementation $Implementation `
                    -Kind skill -Check 'check name' -GraderType $Type
            } | Should -Throw
        }

        It 'Rejects run-command in automatic selector for <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            {
                Invoke-GraderSelector -Implementation $Implementation `
                    -Kind skill -Check 'Natural Positive Trigger' `
                    -GraderType 'run-command'
            } | Should -Throw
        }

        It 'Normalizes alias <Alias> to <Expected> in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Alias = 'regex'; Expected = 'output-matches' }
            @{ Implementation = 'Bash'; Alias = 'regex'; Expected = 'output-matches' }
            @{ Implementation = 'PowerShell'; Alias = 'contains'; Expected = 'output-contains' }
            @{ Implementation = 'Bash'; Alias = 'contains'; Expected = 'output-contains' }
            @{ Implementation = 'PowerShell'; Alias = 'semantic_similarity'; Expected = 'prompt' }
            @{ Implementation = 'Bash'; Alias = 'semantic_similarity'; Expected = 'prompt' }
            @{ Implementation = 'PowerShell'; Alias = 'ERROR-COUNT'; Expected = 'error-count' }
            @{ Implementation = 'Bash'; Alias = 'ERROR-COUNT'; Expected = 'error-count' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check alias-check -GraderType $Alias `
                -ExpectedValue 'concrete-value'
            $block | Should -Match "type: $Expected"
        }
    }

    Context 'Deterministic check mapping' {
        It 'Resolves all 9 literal skills.md headings with accurate route polarity and scope in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Check = 'Natural Positive Trigger'; Expected = 'skill-invocation'; Route = 'positive' }
            @{ Implementation = 'Bash'; Check = 'Natural Positive Trigger'; Expected = 'skill-invocation'; Route = 'positive' }
            @{ Implementation = 'PowerShell'; Check = 'Near-Miss Negative Route'; Expected = 'skill-invocation'; Route = 'negative' }
            @{ Implementation = 'Bash'; Check = 'Near-Miss Negative Route'; Expected = 'skill-invocation'; Route = 'negative' }
            @{ Implementation = 'PowerShell'; Check = 'Manual Slash Activation (`disable-model-invocation: true`)'; Expected = 'skill-invocation'; Route = 'positive' }
            @{ Implementation = 'Bash'; Check = 'Manual Slash Activation (`disable-model-invocation: true`)'; Expected = 'skill-invocation'; Route = 'positive' }
            @{ Implementation = 'PowerShell'; Check = 'Required Frontmatter Fields and Directory Match'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'Required Frontmatter Fields and Directory Match'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'PowerShell'; Check = 'Relative Path Portability'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'Relative Path Portability'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'PowerShell'; Check = 'Progressive Disclosure Structure'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'Progressive Disclosure Structure'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'PowerShell'; Check = 'Read-Only Mode Discipline'; Expected = 'diff-empty'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'Read-Only Mode Discipline'; Expected = 'diff-empty'; Route = '' }
            @{ Implementation = 'PowerShell'; Check = 'Script Parity for Cross-Platform Helpers'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'Script Parity for Cross-Platform Helpers'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'PowerShell'; Check = 'H1 Purpose Alignment'; Expected = 'output-matches'; Route = '' }
            @{ Implementation = 'Bash'; Check = 'H1 Purpose Alignment'; Expected = 'output-matches'; Route = '' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind skill -Check $Check -TargetSkill 'code-review' `
                -ExpectedValue '(?i)frontmatter'
            $grader = ConvertFrom-GraderBlock -Block $block
            $grader.type | Should -BeExactly $Expected
            if ($Route -eq 'positive') {
                $grader.scope | Should -BeExactly 'parent'
                $grader.turn | Should -Be 0
                @($grader.config.required) | Should -Be @('code-review')
                $grader.config.Contains('disallowed') | Should -BeFalse
            }
            elseif ($Route -eq 'negative') {
                $grader.Contains('scope') | Should -BeFalse
                $grader.Contains('turn') | Should -BeFalse
                @($grader.config.disallowed) | Should -Be @('code-review')
                $grader.config.Contains('required') | Should -BeFalse
            }
        }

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
                -Kind $Kind -Check $Check -ExpectedValue '(?i)concrete'
            $block | Should -Match "type: $Expected"
        }

        It 'Resolves check ids case-insensitively in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-GraderSelector -Implementation $Implementation `
                -Kind prompt -Check 'REQUIRED-FRONTMATTER-FIELDS' -ExpectedValue '(?i)frontmatter'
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
                -Kind prompt -Check 'Required Frontmatter Fields' -Advisory `
                -ExpectedValue '(?i)frontmatter'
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

        It 'Unifies check identifier collision handling and separates TargetSkill across PowerShell and Bash' {
            $psCollision = Invoke-GraderSelector -Implementation PowerShell `
                -Kind skill -Check 'completed' -GraderType 'skill-invocation' `
                -TargetSkill 'code-review'
            $bashCollision = Invoke-GraderSelector -Implementation Bash `
                -Kind skill -Check 'completed' -GraderType 'skill-invocation' `
                -TargetSkill 'code-review'
            $psCollision | Should -Match 'name: completed-check'
            $psCollision | Should -Match 'scope: parent'
            $psCollision | Should -Match 'turn: 0'
            $psCollision | Should -Match ([Regex]::Escape('required: ["code-review"]'))
            $bashCollision.Replace("`r`n", "`n") |
                Should -BeExactly $psCollision.Replace("`r`n", "`n")

            $psNegative = Invoke-GraderSelector -Implementation PowerShell `
                -Kind skill -Check 'Near-Miss Negative Route' -TargetSkill 'code-review'
            $bashNegative = Invoke-GraderSelector -Implementation Bash `
                -Kind skill -Check 'Near-Miss Negative Route' -TargetSkill 'code-review'
            $psNegative | Should -Match 'name: near-miss-negative-route'
            $psNegative | Should -Match ([Regex]::Escape('disallowed: ["code-review"]'))
            $psNegative | Should -Not -Match 'scope:'
            $psNegative | Should -Not -Match 'turn:'
            $bashNegative.Replace("`r`n", "`n") |
                Should -BeExactly $psNegative.Replace("`r`n", "`n")
        }

        It 'Quotes concrete ExpectedPath and ExpectedValue across PowerShell and Bash' {
            $psFile = Invoke-GraderSelector -Implementation PowerShell `
                -Kind skill -Check 'Read-Only Mode Discipline' -GraderType 'file-matches' `
                -ExpectedPath 'reports/out "quoted":1.json' -ExpectedValue ' status: "ok" '
            $bashFile = Invoke-GraderSelector -Implementation Bash `
                -Kind skill -Check 'Read-Only Mode Discipline' -GraderType 'file-matches' `
                -ExpectedPath 'reports/out "quoted":1.json' -ExpectedValue ' status: "ok" '
            $bashFile.Replace("`r`n", "`n") |
                Should -BeExactly $psFile.Replace("`r`n", "`n")
        }

        It 'Fails cleanly in select-grader.sh when python3 serializer is unavailable' {
            $emptyBin = Join-Path ([System.IO.Path]::GetTempPath()) "empty-bin-$([guid]::NewGuid().ToString('N'))"
            New-Item -ItemType Directory -Path $emptyBin -Force | Out-Null
            try {
                foreach ($tool in @('bash', 'tr', 'sed', 'printf')) {
                    $cmd = Get-Command $tool -ErrorAction SilentlyContinue
                    if ($cmd -and $cmd.Source -and (Test-Path -LiteralPath $cmd.Source)) {
                        $dest = Join-Path $emptyBin $tool
                        if (-not (Test-Path -LiteralPath $dest)) {
                            ln -s $cmd.Source $dest
                        }
                    }
                }
                $previousPath = $env:PATH
                try {
                    $env:PATH = $emptyBin
                    $output = & (Join-Path $emptyBin 'bash') $script:bashScriptPath `
                        --kind skill --check 'Natural Positive Trigger' `
                        --target-skill code-review 2>&1 | Out-String
                    $LASTEXITCODE | Should -Not -Be 0
                    $output | Should -Not -Match 'required: \[\]'
                }
                finally {
                    $env:PATH = $previousPath
                }
            }
            finally {
                Remove-Item -LiteralPath $emptyBin -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
}
