#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:ModulePath = Join-Path $PSScriptRoot '../../evals/Modules/StimulusIndex.psm1'
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:EvalsRoot = Join-Path $script:RepoRoot 'evals'

    Import-Module $script:ModulePath -Force

    if (-not (Get-Module -ListAvailable -Name 'powershell-yaml')) {
        throw "Pester suite requires 'powershell-yaml' module. Install via Install-Module -Name PowerShell-Yaml -RequiredVersion 0.4.7 -Scope CurrentUser."
    }
    Import-Module powershell-yaml -ErrorAction Stop

    # The repository ships no prompt files, so prompt-kind indexing runs against a synthetic eval root.
    function New-SyntheticPromptEvalRoot {
        param([Parameter(Mandatory)][string]$Path)

        $specDir = Join-Path $Path 'behavior-conformance'
        New-Item -ItemType Directory -Path $specDir -Force | Out-Null
        $spec = @'
name: synthetic-prompts
stimuli:
  - name: prompt-sample-a-conformance
    prompt: Exercise the sample-a prompt.
    tags:
      prompt: sample-a
      advisory: "true"
  - name: prompt-sample-b-conformance
    prompt: Exercise the sample-b prompt.
    tags:
      prompt: sample-b
      advisory: "true"
'@
        Set-Content -LiteralPath (Join-Path $specDir 'prompts.eval.yaml') -Value $spec -Encoding utf8
        return $Path
    }
}

Describe 'Get-StimulusBacklink' -Tag 'Unit' {
    It 'Returns empty array when stimulus is $null' {
        ,(Get-StimulusBacklink -Stimulus $null) | Should -BeOfType [System.Array]
        (Get-StimulusBacklink -Stimulus $null).Count | Should -Be 0
    }

    It 'Returns empty array when stimulus has no tags' {
        $stim = @{ name = 'no-tags'; prompt = 'hi' }
        (Get-StimulusBacklink -Stimulus $stim).Count | Should -Be 0
    }

    It 'Extracts a prompt backlink from tags.prompt' {
        $stim = @{ name = 'p1'; tags = @{ prompt = 'sample-prompt'; advisory = $true } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 1
        $links[0].kind | Should -Be 'prompt'
        $links[0].slug | Should -Be 'sample-prompt'
    }

    It 'Extracts multiple backlinks when several supported kinds are present' {
        $stim = @{ tags = @{ skill = 'pr-reference'; agent = 'sample-agent'; prompt = 'sample-prompt'; instruction = 'csharp' } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 4
        ($links | ForEach-Object { $_.kind }) | Sort-Object | Should -Be @('agent', 'instruction', 'prompt', 'skill')
    }

    It 'Trims whitespace from slugs and ignores empty slugs' {
        $stim = @{ tags = @{ prompt = '  sample-prompt  '; agent = '' } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 1
        $links[0].slug | Should -Be 'sample-prompt'
    }

    It 'Expands a YAML list tag into one record per slug' {
        # A parsed YAML list cast with [string] joins its elements with a space, which
        # produced the compound slug 'code-review rpi-agent'. That value reached agent
        # arguments and output paths, so a real stimulus resolved to a nonexistent agent.
        $stim = @{ tags = @{ agent = @('code-review', 'rpi-agent') } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 2
        ($links | ForEach-Object { $_.slug }) | Sort-Object | Should -Be @('code-review', 'rpi-agent')
        foreach ($link in $links) { $link.slug | Should -Not -Match '\s' }
    }

    It 'Treats a single-element list like a scalar' {
        $stim = @{ tags = @{ agent = @('rpi-agent') } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 1
        $links[0].slug | Should -Be 'rpi-agent'
    }

    It 'Trims and drops empty entries within a list tag' {
        $stim = @{ tags = @{ agent = @('  rpi-agent  ', '', '   ') } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 1
        $links[0].slug | Should -Be 'rpi-agent'
    }

    It 'Expands the largest corpus backlink list without producing a compound slug' {
        # The largest real tag in the baseline-equivalence corpus.
        $stim = @{ tags = @{ agent = @('backlog-manager', 'brd-builder', 'issue-triage', 'prd-builder', 'rpi-agent') } }
        $links = Get-StimulusBacklink -Stimulus $stim
        $links.Count | Should -Be 5
        ($links | Where-Object { $_.slug -match '\s' }) | Should -BeNullOrEmpty
    }
}

Describe 'New-StimulusIndex' -Tag 'Unit' {
    It 'Returns an empty index when EvalRoot does not exist' {
        $missing = Join-Path $script:RepoRoot ('does-not-exist-' + [Guid]::NewGuid())
        $index = New-StimulusIndex -EvalRoot $missing
        $index.specsScanned | Should -Be 0
        $index.coverage.Keys.Count | Should -Be 0
    }

    It 'Indexes prompt backlinks from a prompt conformance spec' {
        $evalRoot = New-SyntheticPromptEvalRoot -Path (Join-Path $TestDrive 'prompt-index')
        $index = New-StimulusIndex -EvalRoot $evalRoot
        $index.specsScanned | Should -Be 1

        $promptKeys = @($index.coverage.Keys | Where-Object { $_ -like 'prompt:*' })
        $promptKeys.Count | Should -Be 2

        $key = 'prompt:sample-a'
        $index.coverage.ContainsKey($key) | Should -BeTrue
        $index.coverage[$key] -join ';' | Should -Match 'behavior-conformance/prompts\.eval\.yaml'
    }

    It 'Indexes instruction backlinks from the behavior-conformance suite' {
        $index = New-StimulusIndex -EvalRoot $script:EvalsRoot

        $instructionKeys = $index.coverage.Keys | Where-Object { $_ -like 'instruction:*' }
        $instructionKeys.Count | Should -BeGreaterOrEqual 30

        $key = 'instruction:powershell'
        $index.coverage.ContainsKey($key) | Should -BeTrue
        $index.coverage[$key] -join ';' | Should -Match 'behavior-conformance/instructions\.eval\.yaml'
    }

    It 'Indexes skill backlinks from the behavior-conformance suite' {
        $index = New-StimulusIndex -EvalRoot $script:EvalsRoot

        $skillKeys = $index.coverage.Keys | Where-Object { $_ -like 'skill:*' }
        $skillKeys.Count | Should -BeGreaterOrEqual 20

        $key = 'skill:python-foundational'
        $index.coverage.ContainsKey($key) | Should -BeTrue
        $index.coverage[$key] -join ';' | Should -Match 'behavior-conformance/skill-behavior\.eval\.yaml'
    }

    It 'Excludes agent-behavior source partials while retaining generated spec coverage' {
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
        try {
            $stimuliDir = Join-Path $tempRoot 'agent-behavior/stimuli'
            New-Item -ItemType Directory -Path $stimuliDir -Force | Out-Null
            $stimulus = @{
                name = 'sample-agent-behavior'
                prompt = 'Exercise the sample agent.'
                tags = @{ agent = 'sample-agent' }
                graders = @(@{ type = 'output-matches'; config = @{ pattern = 'sample' } })
            }
            @{ stimuli = @($stimulus) } | ConvertTo-Yaml | Set-Content -LiteralPath (Join-Path $stimuliDir 'sample-agent.yml') -Encoding utf8
            @{
                name = 'agent-behavior'
                type = 'capability'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli = @($stimulus)
            } | ConvertTo-Yaml | Set-Content -LiteralPath (Join-Path $tempRoot 'agent-behavior/eval.yaml') -Encoding utf8

            $index = New-StimulusIndex -EvalRoot $tempRoot

            $index.specsScanned | Should -Be 1
            $index.coverage['agent:sample-agent'] | Should -Be @('agent-behavior/eval.yaml')
        }
        finally {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'Continues past unparseable spec files and records them under errors' {
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString())
        try {
            New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $tempRoot 'broken.yaml') -Value "stimuli:\n  - not: [valid"
            $index = New-StimulusIndex -EvalRoot $tempRoot
            $index.specsScanned | Should -Be 1
            $index.errors.Count | Should -BeGreaterOrEqual 1
        }
        finally {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Describe 'Test-StimulusCoverage' -Tag 'Unit' {
    BeforeAll {
        $script:Index = New-StimulusIndex -EvalRoot $script:EvalsRoot
    }

    It 'Returns covering spec paths for a known prompt backlink' {
        $evalRoot = New-SyntheticPromptEvalRoot -Path (Join-Path $TestDrive 'prompt-coverage')
        $promptIndex = New-StimulusIndex -EvalRoot $evalRoot
        $paths = Test-StimulusCoverage -Index $promptIndex -Kind 'prompt' -ArtifactId 'sample-a'
        $paths.Count | Should -BeGreaterOrEqual 1
        ($paths -join ';') | Should -Match 'behavior-conformance/prompts\.eval\.yaml'
    }

    It 'Returns covering spec paths for a known instruction backlink' {
        $paths = Test-StimulusCoverage -Index $script:Index -Kind 'instruction' -ArtifactId 'powershell'
        $paths.Count | Should -BeGreaterOrEqual 1
        ($paths -join ';') | Should -Match 'behavior-conformance/instructions\.eval\.yaml'
    }

    It 'Returns an empty array for an unknown artifact' {
        $paths = Test-StimulusCoverage -Index $script:Index -Kind 'prompt' -ArtifactId 'definitely-not-a-prompt-xyz'
        $paths.Count | Should -Be 0
    }
}

Describe 'Advisory spec detection (Invoke-VallyEvals integration)' -Tag 'Unit' {
    BeforeAll {
        $script:DispatcherPath = Join-Path $script:RepoRoot 'scripts/evals/Invoke-VallyEvals.ps1'
        $script:AdvisorySpec = Join-Path $script:RepoRoot 'evals/behavior-conformance/skill-behavior.eval.yaml'

        # Load the dispatcher with parameter binding suppressed so its functions
        # become available without running the dispatch logic.
        $dispatcherScript = Get-Command $script:DispatcherPath -ErrorAction Stop
        $advisoryFn = $dispatcherScript.ScriptBlock.Ast.FindAll(
            { param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Test-SpecIsAdvisory' },
            $true
        ) | Select-Object -First 1

        if ($null -eq $advisoryFn) {
            throw "Test-SpecIsAdvisory function not found in dispatcher script."
        }

        $script:AdvisoryScriptBlock = [scriptblock]::Create($advisoryFn.Extent.Text)
        . $script:AdvisoryScriptBlock
    }

    It 'Identifies the skill behavior conformance spec as advisory' {
        Test-SpecIsAdvisory -SpecPath $script:AdvisorySpec | Should -BeTrue
    }

    It 'Returns $false for an authoritative spec without tags.advisory' {
        $tempPath = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString() + '.yaml')
        try {
            $spec = @{
                name = 'auth'
                type = 'capability'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli = @(@{ name = 's1'; prompt = 'hi'; graders = @(@{ type = 'exact-match'; value = 'hi' }) })
            }
            ($spec | ConvertTo-Yaml) | Set-Content -LiteralPath $tempPath -Encoding utf8
            Test-SpecIsAdvisory -SpecPath $tempPath | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }

    It 'Returns $false when only some stimuli carry tags.advisory' {
        $tempPath = Join-Path ([System.IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString() + '.yaml')
        try {
            $spec = @{
                name = 'mixed'
                type = 'capability'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli = @(
                    @{ name = 's1'; prompt = 'a'; graders = @(@{ type = 'exact-match'; value = 'a' }); tags = @{ advisory = $true } },
                    @{ name = 's2'; prompt = 'b'; graders = @(@{ type = 'exact-match'; value = 'b' }) }
                )
            }
            ($spec | ConvertTo-Yaml) | Set-Content -LiteralPath $tempPath -Encoding utf8
            Test-SpecIsAdvisory -SpecPath $tempPath | Should -BeFalse
        }
        finally {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}
