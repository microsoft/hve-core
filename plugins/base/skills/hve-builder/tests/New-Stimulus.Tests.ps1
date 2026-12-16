#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Describe 'New-Stimulus' -Tag 'Unit' {
    BeforeAll {
        $script:scriptPath = Join-Path $PSScriptRoot '../scripts/vally/New-Stimulus.ps1'
        $script:bashScriptPath = Join-Path $PSScriptRoot '../scripts/vally/new-stimulus.sh'
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../../../..')).Path
        $script:testRoot = Join-Path $PSScriptRoot ".new-stimulus-$([guid]::NewGuid().ToString('N'))"
        $script:skillArtifact = 'plugins/base/skills/hve-builder/SKILL.md'
        $script:agentArtifact = 'plugins/delivery/agents/evidence-collector.agent.md'
        New-Item -ItemType Directory -Path $script:testRoot -Force | Out-Null
        Import-Module powershell-yaml -ErrorAction Stop
        Get-Command bash -ErrorAction Stop | Out-Null

        function Invoke-StimulusScaffolder {
            param(
                [Parameter(Mandatory)]
                [ValidateSet('PowerShell', 'Bash')]
                [string]$Implementation,

                [Parameter(Mandatory)]
                [string]$ArtifactPath,

                [Parameter(Mandatory)]
                [ValidateSet('prompt', 'instructions', 'agent', 'skill')]
                [string]$Kind,

                [Parameter()]
                [string]$PromptText = 'Exercise the artifact.',

                [Parameter()]
                [string]$OutputPath,

                [Parameter()]
                [string]$TargetSpecPath,

                [Parameter()]
                [string]$GraderType,

                [Parameter()]
                [string[]]$Tags = @(),

                [Parameter()]
                [switch]$AdvisoryGrader,

                [Parameter()]
                [string]$ExpectedPath,

                [Parameter()]
                [AllowEmptyString()]
                [string]$ExpectedValue,

                [Parameter()]
                [switch]$OmitDefaultExpectation
            )

            $effectiveValue = if ($PSBoundParameters.ContainsKey('ExpectedValue')) {
                $ExpectedValue
            }
            elseif (-not $OmitDefaultExpectation.IsPresent -and ([string]::IsNullOrWhiteSpace($GraderType) -or $GraderType -in @('output-matches', 'output-not-matches', 'output-contains', 'output-not-contains', 'diff-contains', 'diff-not-contains', 'file-matches', 'file-not-matches', 'regex', 'contains', 'containsall', 'equals'))) {
                'concrete-expected-value'
            }
            else {
                $null
            }
            $effectivePath = if (-not [string]::IsNullOrWhiteSpace($ExpectedPath)) {
                $ExpectedPath
            }
            elseif (-not $OmitDefaultExpectation.IsPresent -and $GraderType -in @('file-exists', 'file-not-exists', 'file-matches', 'file-not-matches')) {
                'out/report.md'
            }
            else {
                $null
            }

            if ($Implementation -eq 'PowerShell') {
                $parameters = @{
                    ArtifactPath = $ArtifactPath
                    Kind = $Kind
                    PromptText = $PromptText
                }
                if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
                    $parameters.OutputPath = $OutputPath
                }
                if (-not [string]::IsNullOrWhiteSpace($TargetSpecPath)) {
                    $parameters.TargetSpecPath = $TargetSpecPath
                }
                if (-not [string]::IsNullOrWhiteSpace($GraderType)) {
                    $parameters.GraderType = $GraderType
                }
                if ($Tags.Count -gt 0) {
                    $parameters.Tags = $Tags
                }
                if ($AdvisoryGrader.IsPresent) {
                    $parameters.AdvisoryGrader = $true
                }
                if ($null -ne $effectivePath) {
                    $parameters.ExpectedPath = $effectivePath
                }
                if ($null -ne $effectiveValue) {
                    $parameters.ExpectedValue = $effectiveValue
                }
                $output = & $script:scriptPath @parameters 2>&1 | Out-String
            }
            else {
                $arguments = @(
                    $script:bashScriptPath
                    '--artifact-path'
                    $ArtifactPath
                    '--kind'
                    $Kind
                    '--prompt-text'
                    $PromptText
                )
                if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
                    $arguments += @('--output-path', $OutputPath)
                }
                if (-not [string]::IsNullOrWhiteSpace($TargetSpecPath)) {
                    $arguments += @('--target-spec-path', $TargetSpecPath)
                }
                if (-not [string]::IsNullOrWhiteSpace($GraderType)) {
                    $arguments += @('--grader-type', $GraderType)
                }
                foreach ($tag in $Tags) {
                    $arguments += @('--tag', $tag)
                }
                if ($AdvisoryGrader.IsPresent) {
                    $arguments += '--advisory-grader'
                }
                if ($null -ne $effectivePath) {
                    $arguments += @('--expected-path', $effectivePath)
                }
                if ($null -ne $effectiveValue) {
                    $arguments += @('--expected-value', $effectiveValue)
                }
                $output = & bash @arguments 2>&1 | Out-String
                if ($LASTEXITCODE -ne 0) {
                    throw $output.Trim()
                }
            }
            $output.TrimEnd()
        }

        function ConvertFrom-StimulusBlock {
            param([Parameter(Mandatory)][string]$Block)

            $document = ConvertFrom-Yaml -Yaml "stimuli:`n$Block"
            @($document.stimuli)[0]
        }

        function Get-TestPromptHash {
            param([Parameter(Mandatory)][string]$Prompt)

            $normalized = $Prompt.Normalize(
                [Text.NormalizationForm]::FormC
            ).ToLowerInvariant()
            $normalized = ($normalized -replace '\s+', ' ').Trim()
            $bytes = [Text.Encoding]::UTF8.GetBytes($normalized)
            $sha = [Security.Cryptography.SHA256]::Create()
            try {
                ($sha.ComputeHash($bytes) |
                    ForEach-Object { $_.ToString('x2') }) -join ''
            }
            finally {
                $sha.Dispose()
            }
        }
    }

    AfterAll {
        if (Test-Path -LiteralPath $script:testRoot) {
            Remove-Item -LiteralPath $script:testRoot -Recurse -Force
        }
    }

    Context 'Parameter and path validation' {
        It 'Has a mandatory <Name> parameter' -ForEach @(
            @{ Name = 'ArtifactPath' }
            @{ Name = 'Kind' }
            @{ Name = 'PromptText' }
        ) {
            $parameter = (Get-Command $script:scriptPath).Parameters[$Name]
            $attributes = $parameter.Attributes |
                Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
            $parameter | Should -Not -BeNullOrEmpty
            $attributes.Mandatory | Should -BeTrue
        }

        It 'Rejects an invalid kind before creating output' {
            $outFile = Join-Path $script:testRoot 'invalid-kind.eval.yaml'
            {
                Invoke-StimulusScaffolder -Implementation PowerShell `
                    -ArtifactPath $script:skillArtifact -Kind invalid `
                    -OutputPath $outFile
            } | Should -Throw
            Test-Path -LiteralPath $outFile | Should -BeFalse
        }

        It 'Rejects <Case> <PathKind> paths in <Implementation> without writing' -ForEach @(
            @{ Implementation = 'PowerShell'; Case = 'rooted'; PathKind = 'artifact'; BadPath = '/repo/x.md' }
            @{ Implementation = 'Bash'; Case = 'rooted'; PathKind = 'artifact'; BadPath = '/repo/x.md' }
            @{ Implementation = 'PowerShell'; Case = 'drive-rooted'; PathKind = 'artifact'; BadPath = 'C:\repo\x.md' }
            @{ Implementation = 'Bash'; Case = 'drive-rooted'; PathKind = 'artifact'; BadPath = 'C:\repo\x.md' }
            @{ Implementation = 'PowerShell'; Case = 'traversal'; PathKind = 'artifact'; BadPath = 'a/../x.md' }
            @{ Implementation = 'Bash'; Case = 'traversal'; PathKind = 'artifact'; BadPath = 'a/../x.md' }
            @{ Implementation = 'PowerShell'; Case = 'multi-line'; PathKind = 'artifact'; BadPath = "a`nb.md" }
            @{ Implementation = 'Bash'; Case = 'multi-line'; PathKind = 'artifact'; BadPath = "a`nb.md" }
            @{ Implementation = 'PowerShell'; Case = 'rooted'; PathKind = 'target'; BadPath = '/evals/x.yaml' }
            @{ Implementation = 'Bash'; Case = 'rooted'; PathKind = 'target'; BadPath = '/evals/x.yaml' }
            @{ Implementation = 'PowerShell'; Case = 'traversal'; PathKind = 'target'; BadPath = 'evals/../x.yaml' }
            @{ Implementation = 'Bash'; Case = 'traversal'; PathKind = 'target'; BadPath = 'evals/../x.yaml' }
            @{ Implementation = 'PowerShell'; Case = 'multi-line'; PathKind = 'target'; BadPath = "evals`nx.yaml" }
            @{ Implementation = 'Bash'; Case = 'multi-line'; PathKind = 'target'; BadPath = "evals`nx.yaml" }
        ) {
            $outFile = Join-Path $script:testRoot "invalid-$([guid]::NewGuid().ToString('N')).yaml"
            $parameters = @{
                Implementation = $Implementation
                ArtifactPath = $script:skillArtifact
                Kind = 'skill'
                OutputPath = $outFile
            }
            if ($PathKind -eq 'artifact') {
                $parameters.ArtifactPath = $BadPath
            }
            else {
                $parameters.TargetSpecPath = $BadPath
            }
            { Invoke-StimulusScaffolder @parameters } | Should -Throw
            Test-Path -LiteralPath $outFile | Should -BeFalse
        }
    }

    Context 'Schema and normalization' {
        It 'Uses the Vally 0.23.0 stimulus shape in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText 'Exercise hve-builder.' -Tags @('shape=knowledge', 'owner=hve-base')
            $stimulus = ConvertFrom-StimulusBlock -Block $block

            $block | Should -Match '(?m)^# sha256:[0-9a-f]{64}\r?\n  - name:'
            $stimulus.name | Should -Match '^hve-builder-conformance-[0-9a-f]{8}$'
            $stimulus.agent_environment.skills | Should -Be @('../../plugins/base/skills/hve-builder')
            $stimulus.agent_environment.files | Should -BeNullOrEmpty
            $stimulus.tags.category | Should -BeExactly 'behavior-conformance'
            $stimulus.tags.kind | Should -BeExactly 'skill'
            $stimulus.tags.target_artifact | Should -BeExactly $script:skillArtifact
            $stimulus.tags.advisory | Should -BeExactly 'true'
            $stimulus.tags.prompt_sha256 | Should -BeOfType [string]
            $stimulus.tags.shape | Should -BeExactly 'knowledge'
            $stimulus.tags.owner | Should -BeExactly 'hve-base'
            @($stimulus.tags.Values) | ForEach-Object { $_ | Should -BeOfType [string] }
            @($stimulus.graders).Count | Should -Be 1
            $stimulus.graders[0].name | Should -Match '^[a-z0-9][a-z0-9-]*$'
            $stimulus.graders[0].name.Length | Should -BeLessOrEqual 60
            $stimulus.graders[0].name | Should -Not -Be $stimulus.graders[0].type
        }

        It 'Stages file artifacts at repository destinations in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:agentArtifact -Kind agent `
                -TargetSpecPath 'evals/specs/suite.eval.yaml'
            $stimulus = ConvertFrom-StimulusBlock -Block $block

            $stimulus.agent_environment.files[0].src |
                Should -BeExactly '../../plugins/delivery/agents/evidence-collector.agent.md'
            $stimulus.agent_environment.files[0].dest |
                Should -BeExactly $script:agentArtifact
        }

        It 'Derives the in-repo owner in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -TargetSpecPath 'evals/specs/hve-base.eval.yaml'
            $stimulus = ConvertFrom-StimulusBlock -Block $block
            $stimulus.tags.category | Should -BeExactly 'behavior-conformance'
            $stimulus.tags.owner | Should -BeExactly 'hve-base'
        }

        It 'Computes <Case> spec-relative paths in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Case = 'evals specs'; Spec = 'evals/specs/suite.eval.yaml'; Expected = '../../plugins/base/skills/hve-builder' }
            @{ Implementation = 'Bash'; Case = 'evals specs'; Spec = 'evals/specs/suite.eval.yaml'; Expected = '../../plugins/base/skills/hve-builder' }
            @{ Implementation = 'PowerShell'; Case = 'evals'; Spec = 'evals/suite.eval.yaml'; Expected = '../plugins/base/skills/hve-builder' }
            @{ Implementation = 'Bash'; Case = 'evals'; Spec = 'evals/suite.eval.yaml'; Expected = '../plugins/base/skills/hve-builder' }
            @{ Implementation = 'PowerShell'; Case = 'root'; Spec = 'suite.eval.yaml'; Expected = 'plugins/base/skills/hve-builder' }
            @{ Implementation = 'Bash'; Case = 'root'; Spec = 'suite.eval.yaml'; Expected = 'plugins/base/skills/hve-builder' }
            @{ Implementation = 'PowerShell'; Case = 'nested'; Spec = 'a/b/c/suite.eval.yaml'; Expected = '../../../plugins/base/skills/hve-builder' }
            @{ Implementation = 'Bash'; Case = 'nested'; Spec = 'a/b/c/suite.eval.yaml'; Expected = '../../../plugins/base/skills/hve-builder' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -TargetSpecPath $Spec
            (ConvertFrom-StimulusBlock -Block $block).agent_environment.skills[0] |
                Should -BeExactly $Expected
        }

        It 'Normalizes NFC case and whitespace for <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $composedPrompt = "  CAF$([char]0xE9)`nTest  "
            $composed = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText $composedPrompt
            $decomposed = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText "cafe$([char]0x301)   test"
            $composedStimulus = ConvertFrom-StimulusBlock -Block $composed
            $composedStimulus.prompt | Should -BeExactly $composedPrompt
            $composedStimulus.tags.prompt_sha256 |
                Should -BeExactly (Get-TestPromptHash -Prompt $composedStimulus.prompt)
            $composedHash = [Regex]::Match($composed, 'prompt_sha256: "([0-9a-f]{64})"').Groups[1].Value
            $decomposedHash = [Regex]::Match($decomposed, 'prompt_sha256: "([0-9a-f]{64})"').Groups[1].Value
            $composedHash | Should -Not -BeNullOrEmpty
            $composedHash | Should -BeExactly $decomposedHash

            $trailingPrompt = "Round trip trailing newlines.`n`n"
            $trailing = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText $trailingPrompt
            $trailingStimulus = ConvertFrom-StimulusBlock -Block $trailing
            $trailingStimulus.prompt | Should -BeExactly $trailingPrompt
            $trailingStimulus.tags.prompt_sha256 |
                Should -BeExactly (Get-TestPromptHash -Prompt $trailingStimulus.prompt)
        }

        It 'Matches the Python NFC digest across implementations' {
            $prompt = "caf$([char]0xE9)"
            $powerShellBlock = Invoke-StimulusScaffolder -Implementation PowerShell `
                -ArtifactPath $script:skillArtifact -Kind skill -PromptText $prompt
            $bashBlock = Invoke-StimulusScaffolder -Implementation Bash `
                -ArtifactPath $script:skillArtifact -Kind skill -PromptText $prompt
            $pythonHash = $prompt | & python3 -c 'import hashlib,re,sys,unicodedata;t=unicodedata.normalize("NFC",sys.stdin.read()).lower();t=re.sub(r"\s+"," ",t).strip();print(hashlib.sha256(t.encode()).hexdigest())'
            $pythonHash = $pythonHash.Trim()
            [Regex]::Match($powerShellBlock, '# sha256:([0-9a-f]{64})').Groups[1].Value |
                Should -BeExactly $pythonHash
            [Regex]::Match($bashBlock, '# sha256:([0-9a-f]{64})').Groups[1].Value |
                Should -BeExactly $pythonHash
        }
    }

    Context 'Tags and graders' {
        It 'Rejects protected and malformed tags without touching output in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Tag = 'advisory=false' }
            @{ Implementation = 'Bash'; Tag = 'advisory=false' }
            @{ Implementation = 'PowerShell'; Tag = 'bad-tag' }
            @{ Implementation = 'Bash'; Tag = 'bad-tag' }
            @{ Implementation = 'PowerShell'; Tag = 'Bad=value' }
            @{ Implementation = 'Bash'; Tag = 'Bad=value' }
        ) {
            $outFile = Join-Path $script:testRoot "tag-$([guid]::NewGuid().ToString('N')).yaml"
            $sentinel = "sentinel:$([Environment]::NewLine)"
            Set-Content -LiteralPath $outFile -Value $sentinel -NoNewline
            {
                Invoke-StimulusScaffolder -Implementation $Implementation `
                    -ArtifactPath $script:skillArtifact -Kind skill `
                    -OutputPath $outFile -Tags @($Tag)
            } | Should -Throw
            Get-Content -LiteralPath $outFile -Raw | Should -BeExactly $sentinel
        }

        It 'Emits valid <Type> config in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'Bash'; Type = 'completed'; Marker = 'type: completed' }
            @{ Implementation = 'PowerShell'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'Bash'; Type = 'diff-empty'; Marker = 'type: diff-empty' }
            @{ Implementation = 'PowerShell'; Type = 'skill-invocation'; Marker = 'required: ["hve-builder"]' }
            @{ Implementation = 'Bash'; Type = 'skill-invocation'; Marker = 'required: ["hve-builder"]' }
            @{ Implementation = 'PowerShell'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'Bash'; Type = 'tool-calls'; Marker = 'required: ["view"]' }
            @{ Implementation = 'PowerShell'; Type = 'output-contains'; Marker = 'substring: "concrete-expected-value"' }
            @{ Implementation = 'Bash'; Type = 'output-contains'; Marker = 'substring: "concrete-expected-value"' }
            @{ Implementation = 'PowerShell'; Type = 'output-matches'; Marker = 'pattern: "concrete-expected-value"' }
            @{ Implementation = 'Bash'; Type = 'output-matches'; Marker = 'pattern: "concrete-expected-value"' }
            @{ Implementation = 'PowerShell'; Type = 'prompt'; Marker = 'scoring: scale_1_5' }
            @{ Implementation = 'Bash'; Type = 'prompt'; Marker = 'scoring: scale_1_5' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill -GraderType $Type
            $block | Should -Match ([Regex]::Escape($Marker))
            if ($Type -in @('completed', 'diff-empty')) {
                $block | Should -Not -Match '(?m)^\s+config:'
            }
        }

        It 'Rejects missing concrete expectations for <Type> in <Implementation>' -ForEach @(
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
                Invoke-StimulusScaffolder -Implementation $Implementation `
                    -ArtifactPath $script:skillArtifact -Kind skill `
                    -GraderType $Type -OmitDefaultExpectation
            } | Should -Throw
        }

        It 'Normalizes aliases and casing <InputType> to <ExpectedType> consistently in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; InputType = 'regex'; ExpectedType = 'output-matches' }
            @{ Implementation = 'Bash'; InputType = 'regex'; ExpectedType = 'output-matches' }
            @{ Implementation = 'PowerShell'; InputType = 'contains'; ExpectedType = 'output-contains' }
            @{ Implementation = 'Bash'; InputType = 'contains'; ExpectedType = 'output-contains' }
            @{ Implementation = 'PowerShell'; InputType = 'ERROR-COUNT'; ExpectedType = 'error-count' }
            @{ Implementation = 'Bash'; InputType = 'ERROR-COUNT'; ExpectedType = 'error-count' }
            @{ Implementation = 'PowerShell'; InputType = 'semantic_similarity'; ExpectedType = 'prompt' }
            @{ Implementation = 'Bash'; InputType = 'semantic_similarity'; ExpectedType = 'prompt' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -GraderType $InputType -ExpectedValue ' ok '
            $grader = (ConvertFrom-StimulusBlock -Block $block).graders[0]
            $grader.type | Should -BeExactly $ExpectedType
            if ($ExpectedType -eq 'output-contains') {
                $grader.config.substring | Should -BeExactly ' ok '
            }
        }

        It 'Marks an advisory grader in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill -AdvisoryGrader
            (ConvertFrom-StimulusBlock -Block $block).graders[0].must_pass |
                Should -BeFalse
        }

        It 'Emits expanded deterministic grader <Type> with concrete values in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; Type = 'error-count' }
            @{ Implementation = 'Bash'; Type = 'error-count' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-contains' }
            @{ Implementation = 'Bash'; Type = 'output-not-contains' }
            @{ Implementation = 'PowerShell'; Type = 'output-not-matches' }
            @{ Implementation = 'Bash'; Type = 'output-not-matches' }
            @{ Implementation = 'PowerShell'; Type = 'file-exists' }
            @{ Implementation = 'Bash'; Type = 'file-exists' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-exists' }
            @{ Implementation = 'Bash'; Type = 'file-not-exists' }
            @{ Implementation = 'PowerShell'; Type = 'file-matches' }
            @{ Implementation = 'Bash'; Type = 'file-matches' }
            @{ Implementation = 'PowerShell'; Type = 'file-not-matches' }
            @{ Implementation = 'Bash'; Type = 'file-not-matches' }
            @{ Implementation = 'PowerShell'; Type = 'diff-contains' }
            @{ Implementation = 'Bash'; Type = 'diff-contains' }
            @{ Implementation = 'PowerShell'; Type = 'diff-not-contains' }
            @{ Implementation = 'Bash'; Type = 'diff-not-contains' }
        ) {
            $block = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -GraderType $Type `
                -ExpectedPath 'out/report "1".md' `
                -ExpectedValue 'marker: "checked"'
            $grader = (ConvertFrom-StimulusBlock -Block $block).graders[0]
            $grader.type | Should -BeExactly $Type
            switch ($Type) {
                'error-count' { $grader.config.max | Should -Be 0 }
                'output-not-contains' { $grader.config.substring | Should -BeExactly 'marker: "checked"' }
                'output-not-matches' { $grader.config.pattern | Should -BeExactly 'marker: "checked"' }
                'file-exists' { $grader.config.path | Should -BeExactly 'out/report "1".md' }
                'file-not-exists' { $grader.config.path | Should -BeExactly 'out/report "1".md' }
                'file-matches' {
                    $grader.config.path | Should -BeExactly 'out/report "1".md'
                    $grader.config.pattern | Should -BeExactly 'marker: "checked"'
                }
                'file-not-matches' {
                    $grader.config.path | Should -BeExactly 'out/report "1".md'
                    $grader.config.pattern | Should -BeExactly 'marker: "checked"'
                }
                'diff-contains' { $grader.config.value | Should -BeExactly 'marker: "checked"' }
                'diff-not-contains' { $grader.config.value | Should -BeExactly 'marker: "checked"' }
            }
        }
    }

    Context 'Append and dedupe' {
        It 'Creates a complete eval spec in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $outFile = Join-Path $script:testRoot "$Implementation.eval.yaml"
            $message = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText "$Implementation header" -OutputPath $outFile
            $message | Should -Match 'Appended stimulus'
            $content = Get-Content -LiteralPath $outFile -Raw
            $content | Should -Match "(?m)^name: $($Implementation.ToLowerInvariant())$"
            $content | Should -Match '(?m)^type: capability$'
            $content | Should -Match '(?m)^  executor: copilot-sdk$'
            $content | Should -Match '(?m)^  runs: 1$'
            $content | Should -Match '(?m)^  timeout: 90s$'
            $content | Should -Match '(?m)^stimuli:$'
            (ConvertFrom-Yaml -Yaml $content).stimuli.Count | Should -Be 1
        }

        It 'Skips duplicate comment hashes without writing in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $outFile = Join-Path $script:testRoot "$Implementation-duplicate-comment.yaml"
            $null = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText 'duplicate comment' -OutputPath $outFile
            $before = Get-Content -LiteralPath $outFile -Raw
            $message = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText 'duplicate comment' -OutputPath $outFile
            $message | Should -Match '^Skipped duplicate stimulus'
            Get-Content -LiteralPath $outFile -Raw | Should -BeExactly $before
        }

        It 'Skips duplicate prompt tag hashes without writing in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $outFile = Join-Path $script:testRoot "$Implementation-duplicate-tag.yaml"
            $null = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText 'duplicate tag' -OutputPath $outFile
            $content = Get-Content -LiteralPath $outFile -Raw
            $content = [Regex]::Replace($content, '(?m)^# sha256:[0-9a-f]{64}\r?\n', '')
            Set-Content -LiteralPath $outFile -Value $content -NoNewline
            $before = Get-Content -LiteralPath $outFile -Raw
            $message = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText 'duplicate tag' -OutputPath $outFile
            $message | Should -Match '^Skipped duplicate stimulus'
            Get-Content -LiteralPath $outFile -Raw | Should -BeExactly $before
        }

        It 'Skips the existing unmarked base prompt on the first attempt in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $sourceSpec = Join-Path $script:repoRoot 'evals/specs/hve-base.eval.yaml'
            $outFile = Join-Path $script:testRoot "$Implementation-existing-prompt.eval.yaml"
            Copy-Item -LiteralPath $sourceSpec -Destination $outFile
            $before = Get-Content -LiteralPath $outFile -Raw
            $stimulus = @((ConvertFrom-Yaml -Yaml $before).stimuli) |
                Where-Object name -eq 'base-code-review-positive'

            $message = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText $stimulus.prompt -OutputPath $outFile `
                -TargetSpecPath 'evals/specs/hve-base.eval.yaml'

            $message | Should -Match '^Skipped duplicate stimulus'
            Get-Content -LiteralPath $outFile -Raw | Should -BeExactly $before
        }

        It 'Skips an existing multi-turn user prompt on the first attempt in <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell' }
            @{ Implementation = 'Bash' }
        ) {
            $sourceSpec = Join-Path $script:repoRoot 'evals/specs/investigation.eval.yaml'
            $outFile = Join-Path $script:testRoot "$Implementation-existing-turn.eval.yaml"
            Copy-Item -LiteralPath $sourceSpec -Destination $outFile
            $before = Get-Content -LiteralPath $outFile -Raw
            $stimulus = @((ConvertFrom-Yaml -Yaml $before).stimuli) |
                Where-Object name -eq 'investigation-mcp-decline'
            $prompt = @($stimulus.turns)[1]

            $message = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText $prompt -OutputPath $outFile `
                -TargetSpecPath 'evals/specs/investigation.eval.yaml'

            $message | Should -Match '^Skipped duplicate stimulus'
            Get-Content -LiteralPath $outFile -Raw | Should -BeExactly $before
        }
    }

    Context 'Generated YAML structure' {
        It 'Produces a valid <GraderType> schema from <Implementation>' -ForEach @(
            @{ Implementation = 'PowerShell'; GraderType = 'completed' }
            @{ Implementation = 'Bash'; GraderType = 'completed' }
            @{ Implementation = 'PowerShell'; GraderType = 'diff-empty' }
            @{ Implementation = 'Bash'; GraderType = 'diff-empty' }
            @{ Implementation = 'PowerShell'; GraderType = 'skill-invocation' }
            @{ Implementation = 'Bash'; GraderType = 'skill-invocation' }
            @{ Implementation = 'PowerShell'; GraderType = 'tool-calls' }
            @{ Implementation = 'Bash'; GraderType = 'tool-calls' }
            @{ Implementation = 'PowerShell'; GraderType = 'output-contains' }
            @{ Implementation = 'Bash'; GraderType = 'output-contains' }
            @{ Implementation = 'PowerShell'; GraderType = 'output-matches' }
            @{ Implementation = 'Bash'; GraderType = 'output-matches' }
            @{ Implementation = 'PowerShell'; GraderType = 'prompt' }
            @{ Implementation = 'Bash'; GraderType = 'prompt' }
        ) {
            $fileName = "new-stimulus-$Implementation-$GraderType.eval.yaml"
            $outFile = Join-Path $script:testRoot $fileName
            $targetSpec = "evals/generated/$fileName"
            $null = Invoke-StimulusScaffolder -Implementation $Implementation `
                -ArtifactPath $script:skillArtifact -Kind skill `
                -PromptText "Validate $Implementation output." `
                -TargetSpecPath $targetSpec -OutputPath $outFile `
                -Tags @('owner=hve-builder') -GraderType $GraderType
            $document = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $outFile -Raw)

            $document.name |
                Should -BeExactly "new-stimulus-$($Implementation.ToLowerInvariant())-$GraderType"
            $document.type | Should -BeExactly 'capability'
            $document.defaults.executor | Should -BeExactly 'copilot-sdk'
            $document.defaults.runs | Should -Be 1
            $document.defaults.timeout | Should -BeExactly '90s'
            @($document.stimuli).Count | Should -Be 1

            $stimulus = @($document.stimuli)[0]
            $stimulus.prompt |
                Should -BeExactly "Validate $Implementation output."
            $stimulus.tags.prompt_sha256 |
                Should -BeExactly (Get-TestPromptHash -Prompt $stimulus.prompt)
            $stimulus.agent_environment.skills |
                Should -Be @('../../plugins/base/skills/hve-builder')
            $stimulus.tags.category | Should -BeExactly 'behavior-conformance'
            $stimulus.tags.kind | Should -BeExactly 'skill'
            $stimulus.tags.target_artifact | Should -BeExactly $script:skillArtifact
            $stimulus.tags.advisory | Should -BeExactly 'true'
            $stimulus.tags.prompt_sha256 | Should -Match '^[0-9a-f]{64}$'
            $stimulus.tags.owner | Should -BeExactly 'hve-builder'
            @($stimulus.graders).Count | Should -Be 1
            $grader = @($stimulus.graders)[0]
            $grader.type | Should -BeExactly $GraderType
            $grader.name | Should -Match '^[a-z0-9][a-z0-9-]*$'

            switch ($GraderType) {
                'completed' {
                    $grader.config | Should -BeNullOrEmpty
                }
                'diff-empty' {
                    $grader.config | Should -BeNullOrEmpty
                }
                'skill-invocation' {
                    $grader.config.required | Should -Be @('hve-builder')
                }
                'tool-calls' {
                    $grader.config.required | Should -Be @('view')
                }
                'output-contains' {
                    $grader.config.substring | Should -BeExactly 'concrete-expected-value'
                }
                'output-matches' {
                    $grader.config.pattern |
                        Should -BeExactly 'concrete-expected-value'
                }
                'prompt' {
                    $grader.config.scoring | Should -BeExactly 'scale_1_5'
                    $grader.config.threshold | Should -Be 0.85
                    $grader.config.prompt | Should -Match '1 to 5'
                    $grader.config.prompt | Should -Not -Match 'Score 0'
                    $stimulus.rubric |
                        Should -Be @('The response satisfies the selected contract.')
                }
            }
            if ($GraderType -ne 'prompt') {
                $stimulus.rubric | Should -BeNullOrEmpty
            }
        }
    }
}
