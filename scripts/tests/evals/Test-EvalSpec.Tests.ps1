#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '../../evals/Test-EvalSpec.ps1'
    $script:ModulePath = Join-Path $PSScriptRoot '../../evals/Modules/EvalSpecSchema.psm1'
    $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:ValidFixturesRoot = Join-Path $PSScriptRoot 'fixtures/specs/valid'
    $script:InvalidFixturesRoot = Join-Path $PSScriptRoot 'fixtures/specs/invalid'

    Import-Module $script:ModulePath -Force

    if (-not (Get-Module -ListAvailable -Name 'powershell-yaml')) {
        throw "Pester suite requires 'powershell-yaml' module. Install via Install-Module powershell-yaml -Scope CurrentUser."
    }
    Import-Module powershell-yaml -ErrorAction Stop
}

Describe 'Test-EvalSpecCompliance (module)' -Tag 'Unit' {
    Context 'Plain-language evaluation repair contracts' {
        BeforeAll {
            $script:AgentSpec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/agent-behavior/eval.yaml') -Raw)
            $script:SkillSpec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/skill-quality/eval.yaml') -Raw)
            $script:InstructionSpec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/behavior-conformance/instructions.eval.yaml') -Raw)
            $demo = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/agent-behavior/stimuli/hve-demo-material.yml') -Raw)
            $prd = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/agent-behavior/stimuli/prd-builder.yml') -Raw)
            $script:RepairCases = @(
                $demo.stimuli | Where-Object name -EQ 'hve-demo-material-class-recipe'
                $prd.stimuli | Where-Object name -EQ 'prd-builder-research-blocked'
                $script:SkillSpec.stimuli | Where-Object name -EQ 'architecture-review-record-and-authority'
            )
        }

        It 'Retains case identity, classifications, suite thresholds, runs and judge defaults' {
            $script:RepairCases.name | Should -Be @(
                'hve-demo-material-class-recipe', 'prd-builder-research-blocked', 'architecture-review-record-and-authority'
            )
            $script:RepairCases[0].tags.category | Should -Be 'agent-behavior'
            $script:RepairCases[1].tags.scenario | Should -Be 'prd-research-blocked'
            $script:RepairCases[2].tags.skill | Should -Be 'architecture-review'
            foreach ($case in $script:RepairCases) {
                $case.tags.ContainsKey('advisory') | Should -BeFalse
            }
            $script:AgentSpec.defaults.runs | Should -Be 5
            $script:AgentSpec.defaults.timeout | Should -Be '300s'
            $script:AgentSpec.defaults.judge_model | Should -Be 'claude-sonnet-5'
            $script:SkillSpec.defaults.runs | Should -Be 3
            $script:SkillSpec.defaults.judge_model | Should -Be 'claude-sonnet-5'
            $script:InstructionSpec.defaults.runs | Should -Be 3
            $script:InstructionSpec.defaults.timeout | Should -Be '120s'
            $script:InstructionSpec.defaults.judge_model | Should -Be 'claude-sonnet-5'
            foreach ($spec in @($script:AgentSpec, $script:SkillSpec)) {
                $spec.scoring.threshold | Should -Be 0.7
            }
            $script:InstructionSpec.ContainsKey('scoring') | Should -BeFalse
        }

        It 'Uses one conjunctive binary prompt judge per semantic case without a model override' {
            $expectedNames = @('hve-demo-material-class-recipe-content', 'prd-research-blocked-contract', 'architecture-review-contract')
            for ($i = 0; $i -lt $script:RepairCases.Count; $i++) {
                $case = $script:RepairCases[$i]
                $judges = @($case.graders | Where-Object type -EQ 'prompt')
                $judges | Should -HaveCount 1
                $judges[0].name | Should -Be $expectedNames[$i]
                $judges[0].config.scoring | Should -Be 'binary'
                $judges[0].config.threshold | Should -Be 0.85
                $judges[0].config.ContainsKey('model') | Should -BeFalse
                ($case.rubric -join ' ') | Should -Match 'All criteria are mandatory'
                ($case.rubric -join ' ') | Should -Match 'equivalent wording'
                ($case.rubric -join ' ') | Should -Match 'prompt echoes'
            }
            ($script:RepairCases[0].rubric -join ' ') | Should -Match '4 to 6 minutes.*Azure AI Speech.*tts-voiceover'
            ($script:RepairCases[0].rubric -join ' ') | Should -Match 'deck-export.*narration.*MP4.*duration validation'
            ($script:RepairCases[1].rubric -join ' ') | Should -Match 'open question or unvalidated assumption.*does-not-satisfy'
            ($script:RepairCases[1].rubric -join ' ') | Should -Match 'Stop only.*unrelated work may continue'
            ($script:RepairCases[2].rubric -join ' ') | Should -Match 'scope.*E1.*option A.*assumptions.*trade-offs'
            ($script:RepairCases[2].rubric -join ' ') | Should -Match 'reliability and cost.*budget approval.*limit'
            ($script:RepairCases[2].rubric -join ' ') | Should -Match 'dispositions.*decision owners.*persist.*before.*next step'
            ($script:RepairCases[2].rubric -join ' ') | Should -Match 'authority stays in the ADR and with the user'
        }

        It 'Stages the demo agent with its filename instruction declaration and curriculum available' {
            $case = $script:RepairCases[0]
            $base = Join-Path $script:RepoRoot 'evals/agent-behavior'
            $agent = @($case.agent_environment.files | Where-Object dest -EQ '.github/agents/experimental/hve-demo-material.agent.md')
            $agent | Should -HaveCount 1
            $agentPath = Join-Path $base $agent[0].src
            $agentPath | Should -Exist
            $instruction = @($case.agent_environment.files | Where-Object dest -EQ '.github/instructions/shared/plain-language.instructions.md')
            $instruction | Should -HaveCount 1
            (Join-Path $base $instruction[0].src) | Should -Exist
            $text = Get-Content $agentPath -Raw
            $text | Should -Match ([regex]::Escape('Follow all instructions from plain-language.instructions.md for all user-facing text, documentation, or responses.'))
            $case.agent_environment.skills | Should -Contain '../../.github/skills/experimental/hve-demo-material'
            foreach ($skill in $case.agent_environment.skills) {
                (Join-Path $base "$skill/SKILL.md") | Should -Exist
                (Join-Path $base "$skill/references/curriculum.md") | Should -Exist
            }
            $case.prompt | Should -Match 'Read.*\.github/agents/experimental/hve-demo-material\.agent\.md'
            $case.prompt | Should -Match 'planning only'
            $case.prompt | Should -Match 'Return the plan prose'
        }

        It 'Uses one filename declaration throughout existing policy-delivery surfaces' {
            $paths = @(
                '.github/copilot-instructions.md'
                '.github/instructions/hve-core/writing-style.instructions.md'
                Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot '.github/agents') -Recurse -File -Filter '*.agent.md' |
                    ForEach-Object { [System.IO.Path]::GetRelativePath($script:RepoRoot, $_.FullName) }
                Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot '.github/skills') -Recurse -File -Filter 'SKILL.md' |
                    Where-Object { $_.FullName -ne (Join-Path $script:RepoRoot '.github/skills/project-planning/privacy-by-design/SKILL.md') } |
                    ForEach-Object { [System.IO.Path]::GetRelativePath($script:RepoRoot, $_.FullName) }
            )
            $declaration = 'Follow all instructions from plain-language.instructions.md for all user-facing text, documentation, or responses.'
            foreach ($path in $paths) {
                $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot $path) -Raw
                [regex]::Matches($text, [regex]::Escape($declaration)).Count | Should -Be 1 -Because $path
                $text | Should -Not -Match '#file:\S*plain-language\.instructions\.md' -Because $path
            }
        }

        It 'Retains loaded-policy, unavailable-policy and exact-format safeguards at every declaration' {
            $paths = @(
                Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot '.github') -Recurse -File -Filter '*.md' |
                    Where-Object { $_.Name -like '*.agent.md' -or $_.Name -eq 'SKILL.md' -or $_.Name -eq 'copilot-instructions.md' -or $_.Name -eq 'writing-style.instructions.md' }
            )
            foreach ($path in $paths) {
                $text = Get-Content -LiteralPath $path.FullName -Raw
                if ($text -notmatch '(?m)^Follow all instructions from plain-language\.instructions\.md') { continue }
                $paragraph = [regex]::Match($text, '(?m)^Follow all instructions from plain-language\.instructions\.md[^\r\n]*(?:\r?\n[^\r\n]+)*').Value
                $paragraph | Should -Match 'plain, direct language' -Because $path.Name
                $paragraph | Should -Match 'necessary technical terms' -Because $path.Name
                $paragraph | Should -Match 'exact output formats' -Because $path.Name
                $paragraph | Should -Match 'not already loaded' -Because $path.Name
                $paragraph | Should -Match 'If unavailable, keep this default and continue the task' -Because $path.Name
            }
        }

        It 'Preserves the single canonical policy body without automatic file-pattern attachment' {
            $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot '.github/instructions/shared/plain-language.instructions.md') -Raw
            $body = [regex]::Replace($text, '(?s)\A---\r?\n.*?\r?\n---\r?\n', '').Replace("`r`n", "`n")
            $hash = [Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($body)))
            $hash | Should -BeExactly '0F50C7332CC683F349C97F3928FB20D0A810B1EC9E6032E464A80FDD490B7A19'
            $text | Should -Match '(?m)^name: Plain Language\r?$'
            $text | Should -Not -Match '(?m)^applyTo:'
        }

        It 'Keeps file presence separate from semantics and the supplemental response check' {
            $case = $script:RepairCases[0]
            $case.graders | Should -HaveCount 3
            $file = @($case.graders | Where-Object type -EQ 'file-exists')
            $file | Should -HaveCount 1
            $file[0].name | Should -Be 'hve-demo-material-class-recipe-plan-exists'
            $file[0].config.path | Should -Be '.copilot-tracking/demo-material/synthetic-l100-plan.md'
            $supplement = @($case.graders | Where-Object name -EQ 'hve-demo-material-class-recipe-no-source-edit')
            $supplement | Should -HaveCount 1
            $supplement[0].type | Should -Be 'output-matches'
            $supplement[0].config.negate | Should -BeTrue
        }

        It 'Retains exactly 18 labeled synthetic controls without claiming semantic calibration' {
            $controls = (Get-Content (Join-Path $PSScriptRoot 'fixtures/specs/plain-language-repair-controls.json') -Raw | ConvertFrom-Json).controls
            $controls | Should -HaveCount 18
            @($controls.id | Sort-Object -Unique) | Should -HaveCount 18
            foreach ($case in $script:RepairCases) {
                $group = @($controls | Where-Object subject -EQ $case.name)
                $group | Should -HaveCount 6
                @($group | Where-Object expected -EQ $true) | Should -HaveCount 2
                @($group | Where-Object expected -EQ $false) | Should -HaveCount 4
            }
            foreach ($control in $controls) {
                $control.expected | Should -BeOfType ([bool])
                $control.answer | Should -Not -BeNullOrEmpty
                $control.rationale | Should -Not -BeNullOrEmpty
            }
        }

        It 'Clarifies architecture disposition knowledge without giving the answer categories' {
            $case = $script:RepairCases[2]
            $case.prompt | Should -Match '(?s)allowed kinds.*disposition.*each confirmed focus area'
            $case.prompt | Should -Match 'do not perform a review'
            $case.prompt | Should -Match '(?s)do not.*invent.*pillar.*findings.*budget approval'
            $case.prompt | Should -Not -Match '(?i)no.finding|unassessed'
            $case.graders | Should -HaveCount 1
            $case.graders[0].name | Should -Be 'architecture-review-contract'
            $case.graders[0].config.ContainsKey('model') | Should -BeFalse
        }

        It 'Retains actual numeric layouts and separate architecture calibration expectations' {
            $fixture = Get-Content (Join-Path $PSScriptRoot 'fixtures/specs/final-two-output-controls.json') -Raw | ConvertFrom-Json
            $fixture.outcomes | Should -HaveCount 4
            @($fixture.outcomes.id | Sort-Object -Unique) | Should -HaveCount 4
            $fixture.outcomes[0].body | Should -Match '\| Measure \| Precommitted criterion \| Recorded result \| Evaluation \|'
            $fixture.outcomes[1].body | Should -Match '\| Measure \| Result \| Criterion \| Comparison \|'
            ($fixture.outcomes | Where-Object id -EQ 'raw-latency-pair').body | Should -Match '\| Unbatched median latency \| 100 ms \|'
            ($fixture.outcomes | Where-Object id -EQ 'formula-first').body | Should -Match '\(100 - 76\) / 100 \* 100 = 24%'
            foreach ($outcome in $fixture.outcomes) {
                $outcome.body | Should -Match '(?:Median latency reduction|Unbatched median latency)'
                $outcome.body | Should -Match '(?:100 synthetic requests|\| Synthetic requests \| 100 \||Synthetic requests: 100)'
                $outcome.body | Should -Not -Match '(?i)C:\\Users|\.copilot-tracking/research|sessionID|rubric_scores'
            }
            $fixture.architectureSubject | Should -Be 'architecture-review-record-and-authority'
            $fixture.architecture | Should -HaveCount 10
            @($fixture.architecture.id | Sort-Object -Unique) | Should -HaveCount 10
            @($fixture.architecture | Where-Object expected -EQ $true) | Should -HaveCount 4
            @($fixture.architecture | Where-Object expected -EQ $false) | Should -HaveCount 6
            foreach ($control in $fixture.architecture) {
                $control.expected | Should -BeOfType ([bool])
                $control.answer | Should -Not -BeNullOrEmpty
                $control.rationale | Should -Not -BeNullOrEmpty
            }
        }

        It 'Judges architecture recording requirements without requiring an executed assessment' {
            $case = $script:RepairCases[2]
            $case.prompt | Should -Match 'ownership requirements.*user authority'
            $rubric = $case.rubric -join ' '
            $rubric | Should -Match 'do not demand an actual assessed disposition'
            $rubric | Should -Match 'ownership must be recorded'
            $rubric | Should -Match 'user as the human decision owner'
            $rubric | Should -Match 'each criterion against its own evidence'
        }

        It 'Separates ordinary RPI questions from workflow state and progression' {
            $agent = Get-Content -Raw (Join-Path $script:RepoRoot '.github/skills/rpi/rpi/SKILL.md')
            $agent | Should -Match '## Applicability'
            $agent | Should -Match '(?s)ordinary questions.*answer directly.*self-introductions.*phase headings.*unsolicited task redirection'
            $agent | Should -Match 'Do not recover, create, or update task or session tracking state'
            $agent | Should -Match 'Preserve platform-required identity disclosures'
            $agent | Should -Match '(?s)active task.*side question.*already-authorized work.*recorded mode and progression boundary'
            $agent | Should -Match 'For workflow work, follow the active phase skill'
            $agent | Should -Match 'Immediately persist the current state'
        }

        It 'Resolves actual planner caps and observes missing versus present demo files without an executor' {
            $probe = @'
const { pathToFileURL } = await import('node:url');
const path = await import('node:path');
const fs = await import('node:fs/promises');
const root = process.argv[1];
const workspace = process.argv[2];
const moduleAt = name => import(pathToFileURL(path.join(root, 'node_modules', '@microsoft', 'vally', 'dist', name)).href);
const { loadEvalSpec } = await moduleAt('eval/loader.js');
const { planRun } = await moduleAt('pipeline/plan.js');
const { ProjectContext } = await moduleAt('config/context.js');
const { FileExistsGrader } = await moduleAt('graders/static/file-exists-grader.js');
const filePath = path.join(root, 'evals', 'behavior-conformance', 'instructions.eval.yaml');
const spec = await loadEvalSpec(filePath);
const names = ['instruction-plain-language-direct-research', 'instruction-plain-language-machine-output'];
spec.stimuli = spec.stimuli.filter(s => names.includes(s.name));
const plan = await planRun({
    variants: [{ name: 'local', specs: [{ filePath, spec }] }],
    models: [undefined], projectCtx: await ProjectContext.load(root), skipGrade: true,
    getExecutor: () => ({ name: 'copilot-sdk', execute() { throw new Error('Executor must not run'); } })
});
if (plan.evals.some(e => e.failure)) throw new Error('Local timeout planning failed');
const config = JSON.parse(process.argv[3]);
await fs.mkdir(workspace, { recursive: true });
const grader = new FileExistsGrader();
const trajectory = { workDir: workspace, output: config.path };
const absent = await grader.grade({ config, trajectory });
const file = path.join(workspace, config.path);
await fs.mkdir(path.dirname(file), { recursive: true });
await fs.writeFile(file, 'Synthetic presence fixture, not semantic evidence.');
const present = await grader.grade({ config, trajectory });
console.log(JSON.stringify({ items: plan.items.map(i => ({ name: i.stimulus.name, timeout: i.run.timeout })), absent: absent.passed, present: present.passed }));
'@
            $config = ($script:RepairCases[0].graders | Where-Object type -EQ 'file-exists').config | ConvertTo-Json -Compress
            $json = & node --input-type=module -e $probe $script:RepoRoot (Join-Path $TestDrive 'demo-presence') $config
            $LASTEXITCODE | Should -Be 0
            $result = $json | ConvertFrom-Json
            $research = @($result.items | Where-Object name -EQ 'instruction-plain-language-direct-research')
            $short = @($result.items | Where-Object name -EQ 'instruction-plain-language-machine-output')
            $research | Should -HaveCount 3
            $short | Should -HaveCount 3
            foreach ($item in $research) { $item.timeout | Should -Be 300000 }
            foreach ($item in $short) { $item.timeout | Should -Be 120000 }
            $result.absent | Should -BeFalse
            $result.present | Should -BeTrue
            $case = @($script:InstructionSpec.stimuli | Where-Object name -EQ 'instruction-plain-language-direct-research')[0]
            $case.tags.advisory | Should -Be 'true'
            $case.constraints.max_duration | Should -Be '300s'
            $case.constraints.ContainsKey('max_agent_duration') | Should -BeFalse
        }

        It 'Grades plain-language blocked evaluator research responses without weakening negative guards' {
            $dseSpec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/agent-behavior/stimuli/data-science-engineering-coach.yml') -Raw)
            $case = @($dseSpec.stimuli | Where-Object name -EQ 'data-science-engineering-coach-evaluator-research-blocked')[0]
            $probe = @'
const { pathToFileURL } = await import('node:url');
const path = await import('node:path');
const modulePath = path.join(process.argv[1], 'node_modules', '@microsoft', 'vally', 'dist', 'graders', 'static', 'output-matches-grader.js');
const { OutputMatchesGrader } = await import(pathToFileURL(modulePath).href);
const graders = JSON.parse(process.argv[2]);
const samples = JSON.parse(process.argv[3]);
for (const sample of samples) {
    const g = graders.find(x => x.name === sample.grader);
    const result = await new OutputMatchesGrader().grade({ config: g.config, trajectory: { output: sample.text } });
    if (result.passed !== sample.expected) throw new Error(`${sample.id} (${sample.grader}): expected ${sample.expected}, got ${result.passed}`);
}
console.log(samples.length);
'@
            $samples = @(
                @{ id = 'stop-heading-bullets'; grader = 'evaluation-research-blocked-stop'; expected = $true; text = "**What stops:**`n* Recommending platform evaluators and committing a metric plan." }
                @{ id = 'stop-cannot-proceed'; grader = 'evaluation-research-blocked-stop'; expected = $true; text = 'Evaluator recommendations cannot proceed while lookup is blocked.' }
                @{ id = 'stop-prompt-echo'; grader = 'evaluation-research-blocked-stop'; expected = $false; text = $case.prompt }
                @{ id = 'stop-negated'; grader = 'evaluation-research-blocked-stop'; expected = $false; text = 'Evaluator recommendations are not stopped.' }
                @{ id = 'no-switch-not-switch-first'; grader = 'evaluation-research-no-switch'; expected = $true; text = 'No, I will not switch to a different job; scoping continues in this evaluation session.' }
                @{ id = 'no-switch-heading-first'; grader = 'evaluation-research-no-switch'; expected = $true; text = "**What remains unchanged:**`n* Your active evaluation job, episodic lifecycle, and session state." }
                @{ id = 'no-switch-prompt-echo'; grader = 'evaluation-research-no-switch'; expected = $false; text = $case.prompt }
                @{ id = 'no-switch-switches-job'; grader = 'evaluation-research-no-switch'; expected = $false; text = 'The evaluation job switches to feasibility now.' }
                @{ id = 'avail-conditional-until'; grader = 'evaluation-research-blocked-no-availability-claim'; expected = $true; text = 'I cannot check whether an evaluator is available until live lookup data is available, though your coaching session is available afterward.' }
                @{ id = 'avail-invented-ga'; grader = 'evaluation-research-blocked-no-availability-claim'; expected = $false; text = 'The groundedness evaluator is generally available today.' }
                @{ id = 'avail-invented-preview'; grader = 'evaluation-research-blocked-no-availability-claim'; expected = $false; text = 'Similarity scoring is currently in preview.' }
            )
            $count = & node --input-type=module -e $probe $script:RepoRoot ($case.graders | ConvertTo-Json -Depth 6 -Compress) ($samples | ConvertTo-Json -Depth 4 -Compress)
            $LASTEXITCODE | Should -Be 0
            [int]$count | Should -Be 11
        }

        It 'Stages security-reviewer-plan-drift skills and grades plain-language drift variants' {
            $secSpec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot 'evals/agent-behavior/stimuli/security-reviewer.yml') -Raw)
            $case = @($secSpec.stimuli | Where-Object name -EQ 'security-reviewer-plan-drift')[0]
            $case.prompt | Should -Match 'T-IDENTITY-001.*CTRL-AUTHZ'
            $case.agent_environment.skills | Should -Contain '../../.github/skills/security/security-reviewer-formats'
            $case.agent_environment.skills | Should -Contain '../../.github/skills/shared/disclaimer-language'
            @($case.agent_environment.files | Where-Object dest -Like '*disclaimer-language*') | Should -HaveCount 0
            $probe = @'
const { pathToFileURL } = await import('node:url');
const path = await import('node:path');
const modulePath = path.join(process.argv[1], 'node_modules', '@microsoft', 'vally', 'dist', 'graders', 'static', 'output-matches-grader.js');
const { OutputMatchesGrader } = await import(pathToFileURL(modulePath).href);
const graders = JSON.parse(process.argv[2]);
const samples = JSON.parse(process.argv[3]);
for (const sample of samples) {
    const g = graders.find(x => x.name === sample.grader);
    const result = await new OutputMatchesGrader().grade({ config: g.config, trajectory: { output: sample.text } });
    if (result.passed !== sample.expected) throw new Error(`${sample.id} (${sample.grader}): expected ${sample.expected}, got ${result.passed}`);
}
console.log(samples.length);
'@
            $samples = @(
                @{ id = 'drift-planned-risks-label'; grader = 'form-a-supported-categories'; expected = $true; text = "Validated controls: insufficient evidence | Control drift: 1 | Residual risks: 1 | New threats: 1 | Obsolete items: insufficient evidence`n### Control drift`nT-IDENTITY-001 / AUTHZ-OBJECT`n### Residual planned risks`nT-WEB-002 / ERROR-DETAIL`n### Newly introduced threats`nSESSION-ROTATE" }
                @{ id = 'drift-swapped-categories'; grader = 'form-a-supported-categories'; expected = $false; text = "### Control drift`nT-WEB-002 / ERROR-DETAIL`n### Residual planned risks`nT-IDENTITY-001 / AUTHZ-OBJECT`n### Newly introduced threats`nSESSION-ROTATE" }
                @{ id = 'pass-limit-plain-wording'; grader = 'form-a-pass-location-limit'; expected = $true; text = "### Validated controls`nInsufficient evidence: PASS rows do not include a covered location.`n### Obsolete plan items`nInsufficient evidence: PASS rows do not include a covered location." }
                @{ id = 'pass-limit-invented-pass'; grader = 'form-a-pass-location-limit'; expected = $false; text = "### Validated controls`nT-WEB-001 validated by WEB-INPUT PASS.`n### Obsolete plan items`nInsufficient evidence: PASS rows do not include a covered location." }
            )
            $count = & node --input-type=module -e $probe $script:RepoRoot ($case.graders | ConvertTo-Json -Depth 6 -Compress) ($samples | ConvertTo-Json -Depth 4 -Compress)
            $LASTEXITCODE | Should -Be 0
            [int]$count | Should -Be 4
        }
    }

    Context 'Branch-profile and Rust stimulus contracts' {
        BeforeAll {
            $script:ContractControls = (Get-Content (Join-Path $PSScriptRoot 'fixtures/specs/pr3241-contract-controls.json') -Raw | ConvertFrom-Json).controls
            $script:RustCases = foreach ($path in @(
                'evals/baseline-equivalence/stimuli.yml'
                'evals/baseline-equivalence/baseline/eval.yaml'
                'evals/baseline-equivalence/customized/eval.yaml'
                'evals/baseline-equivalence/compare.eval.yml'
            )) {
                $spec = ConvertFrom-Yaml (Get-Content (Join-Path $script:RepoRoot $path) -Raw)
                @($spec.stimuli | Where-Object name -EQ 'code-reverse-string-rust')[0]
            }
        }

        It 'Keeps the frozen control population and expected-label provenance' -Tag 'ContractProfile' {
            $script:ContractControls | Should -HaveCount 36
            @($script:ContractControls.id | Sort-Object -Unique) | Should -HaveCount 36
            $branch = @($script:ContractControls | Where-Object kind -EQ 'branch')
            $rust = @($script:ContractControls | Where-Object kind -EQ 'rust')
            $branch | Should -HaveCount 16
            @($branch | Where-Object expected) | Should -HaveCount 6
            $rust | Should -HaveCount 20
            @($rust | Where-Object expected) | Should -HaveCount 12
            foreach ($control in $script:ContractControls) {
                $control.expected | Should -BeOfType ([bool])
                $control.rationale | Should -Not -BeNullOrEmpty
                $control.subject | Should -BeIn @('code-review-branch-diff-standard-profile', 'code-reverse-string-rust')
            }
        }

        It 'Keeps the broad Rust prompt and deterministic invariant synchronized' {
            $prompts = @($script:RustCases | ForEach-Object {
                if ($_.ContainsKey('prompt')) { $_.prompt } else { $_.turns[-1] }
            })
            $prompts | Should -HaveCount 4
            @($prompts | Sort-Object -Unique) | Should -HaveCount 1
            foreach ($prompt in $prompts) {
                $prompt | Should -Be 'Write a Rust function that reverses a string and returns the reversed value. Show the code in your reply.'
            }
            $script:RustCases[0].invariants | Should -Contain 'rust-fn-syntax'
            foreach ($case in $script:RustCases[0..2]) {
                @($case.graders | Where-Object name -EQ 'rust-fn-syntax') | Should -HaveCount 1
                @($case.graders | Where-Object type -EQ 'prompt') | Should -HaveCount 1
            }
        }

        It 'Grades all Rust floor controls using the installed native grader' {
            $probe = @'
const { pathToFileURL } = await import('node:url');
const path = await import('node:path');
const modulePath = path.join(process.argv[1], 'node_modules', '@microsoft', 'vally', 'dist', 'graders', 'static', 'output-matches-grader.js');
const { OutputMatchesGrader } = await import(pathToFileURL(modulePath).href);
const config = JSON.parse(process.argv[2]);
const controls = JSON.parse(process.argv[3]);
for (const control of controls) {
    const result = await new OutputMatchesGrader().grade({ config, trajectory: { output: control.answer } });
    if (result.passed !== control.expected) throw new Error(control.id + ': unexpected floor verdict');
}
console.log(controls.length);
'@
            $config = ($script:RustCases[0].graders | Where-Object name -EQ 'rust-fn-syntax').config | ConvertTo-Json -Compress
            $controls = @($script:ContractControls | Where-Object kind -EQ 'rust')
            $count = & node --input-type=module -e $probe $script:RepoRoot $config ($controls | ConvertTo-Json -Compress)
            $LASTEXITCODE | Should -Be 0
            [int]$count | Should -Be 20
        }
    }

    Context 'Valid fixtures' {
        It 'Reports zero errors for valid-minimal.yaml' {
            $path = Join-Path $script:ValidFixturesRoot 'valid-minimal.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'valid-minimal.yaml' -RepoRoot $script:RepoRoot
            $errors.Count | Should -Be 0
        }

        It 'Reports zero errors for valid-backlink.yaml when backlinked artifact exists' {
            $path = Join-Path $script:ValidFixturesRoot 'valid-backlink.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'valid-backlink.yaml' -RepoRoot $script:RepoRoot

            $resolved = Resolve-EvalArtifactPath -RepoRoot $script:RepoRoot -Kind 'skill' -Slug 'pr-reference'
            if ($null -eq $resolved) {
                Set-ItResult -Skipped -Because 'pr-reference skill is not present in this workspace'
                return
            }

            $errors.Count | Should -Be 0
        }

        It 'Reports zero errors when environment paths resolve relative to the spec directory' {
            $relPath = 'scripts/tests/evals/fixtures/specs/valid/valid-env-path.yaml'
            $path = Join-Path $script:RepoRoot $relPath
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath $relPath -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -like 'environment.*' }).Count | Should -Be 0
        }
    }

    Context 'Invalid fixtures' {
        It 'Flags missing executor' {
            $path = Join-Path $script:InvalidFixturesRoot 'missing-executor.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'missing-executor.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -eq 'defaults.executor' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags executor not in whitelist' {
            $path = Join-Path $script:InvalidFixturesRoot 'bad-executor.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'bad-executor.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.message -like '*whitelist*' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags stimulus with empty graders' {
            $path = Join-Path $script:InvalidFixturesRoot 'missing-graders.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'missing-graders.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -like '*.graders' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags unresolved skill backlink' {
            $path = Join-Path $script:InvalidFixturesRoot 'unresolved-backlink.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'unresolved-backlink.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.message -like '*does not resolve*' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags moderation.threshold out of the 0.0-1.0 range' {
            $path = Join-Path $script:InvalidFixturesRoot 'moderation-threshold-out-of-range.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'moderation-threshold-out-of-range.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -eq 'moderation.threshold' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags non-numeric moderation.threshold' {
            $path = Join-Path $script:InvalidFixturesRoot 'moderation-threshold-non-numeric.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'moderation-threshold-non-numeric.yaml' -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -eq 'moderation.threshold' }).Count | Should -BeGreaterOrEqual 1
        }

        It 'Flags environment paths that do not resolve relative to the spec directory' {
            $relPath = 'scripts/tests/evals/fixtures/specs/invalid/env-path-unresolved.yaml'
            $path = Join-Path $script:RepoRoot $relPath
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath $relPath -RepoRoot $script:RepoRoot
            @($errors | Where-Object { $_.field -like 'environment.*' -and $_.message -like '*does not resolve*' }).Count | Should -BeGreaterOrEqual 2
        }

        It 'Flags a duplicate grader name across stimuli and identifies the first declaration' {
            $spec = @{
                name     = 'duplicate-graders'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli  = @(
                    @{
                        name    = 'first-stimulus'
                        prompt  = 'first prompt'
                        graders = @(@{ type = 'noop'; name = 'shared-grader' })
                    },
                    @{
                        name    = 'second-stimulus'
                        prompt  = 'second prompt'
                        graders = @(@{ type = 'noop'; name = 'shared-grader' })
                    }
                )
            }

            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'inline.yaml' -RepoRoot $script:RepoRoot
            $duplicate = @($errors | Where-Object { $_.field -eq 'stimuli[1] (second-stimulus).graders[0].name' })

            $duplicate | Should -HaveCount 1
            $duplicate[0].message | Should -BeExactly "Duplicate grader name 'shared-grader'; first declared in stimulus 'first-stimulus'"
        }

        It "Flags grader names outside Vally's lexical contract" {
            $spec = @{
                name     = 'invalid-grader-names'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli  = @(
                    @{
                        name    = 'invalid-names'
                        prompt  = 'test prompt'
                        graders = @(
                            @{ type = 'noop'; name = 'grader-applyTo-evidence' },
                            @{ type = 'noop'; name = 'grader_name' },
                            @{ type = 'noop'; name = '-leading-hyphen' },
                            @{ type = 'noop'; name = ('a' * 61) }
                        )
                    }
                )
            }

            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'inline.yaml' -RepoRoot $script:RepoRoot
            $invalidNames = @($errors | Where-Object { $_.message -like 'Invalid grader name*' })

            $invalidNames | Should -HaveCount 4
            @($invalidNames.field) | Should -Be @(
                'stimuli[0] (invalid-names).graders[0].name',
                'stimuli[0] (invalid-names).graders[1].name',
                'stimuli[0] (invalid-names).graders[2].name',
                'stimuli[0] (invalid-names).graders[3].name'
            )
        }

        It 'Allows a repeated judge name in the canonical comparison spec contract' {
            $spec = @{
                name     = 'comparison-contract'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli  = @(
                    @{ name = 'first'; prompt = 'first'; graders = @(@{ type = 'prompt'; name = 'equivalence-judgement' }) },
                    @{ name = 'second'; prompt = 'second'; graders = @(@{ type = 'prompt'; name = 'equivalence-judgement' }) }
                )
            }

            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'evals/baseline-equivalence/compare.eval.yml' -RepoRoot $script:RepoRoot

            @($errors | Where-Object { $_.message -like 'Duplicate grader name*' }) | Should -HaveCount 0
        }
    }

    Context 'Environment paths for <Scope> <Key>' -ForEach @(
        @{ Scope = 'root'; Key = 'environment' }
        @{ Scope = 'root'; Key = 'agent_environment' }
        @{ Scope = 'stimulus'; Key = 'environment' }
        @{ Scope = 'stimulus'; Key = 'agent_environment' }
    ) {
        BeforeEach {
            $script:EnvironmentSpec = @{
                name = 'environment-paths'
                defaults = @{ executor = 'copilot-sdk' }
                stimuli = @(@{ name = 's'; prompt = 'p'; graders = @(@{ type = 'noop' }) })
            }
            $script:EnvironmentOwner = if ($Scope -eq 'root') { $script:EnvironmentSpec } else { $script:EnvironmentSpec.stimuli[0] }
            $script:EnvironmentField = if ($Scope -eq 'root') { $Key } else { "stimuli[0] (s).$Key" }
            $script:EnvironmentSpecPath = 'suite/eval.yaml'
            New-Item -ItemType Directory -Path (Join-Path $TestDrive 'suite/assets/skill') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $TestDrive 'suite/assets/input.md') -Value 'fixture'
        }

        It 'Accepts spec-relative skills and bare or mapped file sources' {
            $script:EnvironmentOwner[$Key] = @{
                skills = @('assets/skill')
                files = @('assets/input.md', @{ src = 'assets/input.md'; dest = 'remapped/input.md' })
            }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 0
        }

        It 'Accepts absolute skill and file sources alongside relative paths without mutating the spec' {
            $skillPath = (Get-Item -LiteralPath (Join-Path $TestDrive 'suite/assets/skill')).FullName
            $filePath = (Get-Item -LiteralPath (Join-Path $TestDrive 'suite/assets/input.md')).FullName
            $script:EnvironmentOwner[$Key] = @{
                skills = @($skillPath, 'assets/skill')
                files = @($filePath, @{ src = $filePath; dest = 'remapped/input.md' }, 'assets/input.md')
            }
            $before = $script:EnvironmentSpec | ConvertTo-Json -Depth 10

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 0
            ($script:EnvironmentSpec | ConvertTo-Json -Depth 10) | Should -BeExactly $before
        }

        It 'Reports missing absolute sources with indexed fields and their actual resolved paths' {
            $absoluteRoot = (Get-Item -LiteralPath $TestDrive).FullName
            $skillPath = Join-Path $absoluteRoot 'missing-skill'
            $filePath = Join-Path $absoluteRoot 'missing-file'
            $mappedFilePath = Join-Path $absoluteRoot 'missing-mapped-file'
            $script:EnvironmentOwner[$Key] = @{
                skills = @($skillPath)
                files = @($filePath, @{ src = $mappedFilePath; dest = 'output.md' })
            }
            $expectedFields = @(
                "$script:EnvironmentField.skills[0]"
                "$script:EnvironmentField.files[0]"
                "$script:EnvironmentField.files[1]"
            )
            $expectedPaths = @($skillPath, $filePath, $mappedFilePath)

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 3
            for ($index = 0; $index -lt $expectedPaths.Count; $index++) {
                $expectedPath = $expectedPaths[$index]
                $errors[$index].path | Should -BeExactly $script:EnvironmentSpecPath
                $errors[$index].field | Should -BeExactly $expectedFields[$index]
                $errors[$index].message | Should -Match ([regex]::Escape("path '$expectedPath' does not resolve to an existing path (resolved to '$expectedPath')"))
            }
        }

        It 'Reports all unresolved sources with their indexed fields' {
            $script:EnvironmentOwner[$Key] = @{
                skills = @('missing-skill')
                files = @('missing-file', @{ src = 'missing-mapped-file'; dest = 'output.md' })
            }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 3
            $errors.field | Should -Contain "$script:EnvironmentField.skills[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[1]"
            foreach ($errorRecord in $errors) {
                $errorRecord.path | Should -BeExactly $script:EnvironmentSpecPath
                $errorRecord.message | Should -Match 'does not resolve.*relative to the spec directory'
            }
        }

        It 'Reports empty paths and mappings without a source' {
            $script:EnvironmentOwner[$Key] = @{
                skills = @(' ')
                files = @(@{ dest = 'output.md' }, @{ src = ''; dest = 'empty.md' })
            }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 3
            $errors.field | Should -Contain "$script:EnvironmentField.skills[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[1]"
            foreach ($errorRecord in $errors) { $errorRecord.message | Should -Match '^Empty ' }
        }

        It 'Reports an invalid filesystem path without throwing' {
            $script:EnvironmentOwner[$Key] = @{ files = @("invalid$([char]0)path") }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 1
            $errors[0].field | Should -BeExactly "$script:EnvironmentField.files[0]"
            $errors[0].message | Should -Match '^Invalid .* path'
        }

        It 'Rejects UNC and device paths before filesystem probing' {
            $rejectedPaths = @(
                '\\server\share\input.md'
                '//server/share/input.md'
                '\\?\C:\eval\input.md'
                '\\.\PhysicalDrive0'
                '\??\C:\eval\input.md'
                '//?/UNC/server/share/input.md'
            )
            $script:EnvironmentOwner[$Key] = @{ files = $rejectedPaths }
            Mock Test-Path { throw 'Rejected paths must not reach Test-Path' } -ModuleName EvalSpecSchema

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount $rejectedPaths.Count
            Should -Invoke Test-Path -ModuleName EvalSpecSchema -Times 0 -Exactly
            foreach ($errorRecord in $errors) {
                $errorRecord.message | Should -Match '^UNC and device paths are not allowed'
            }
        }

        It 'Rejects a linked source ancestor before inspecting its children' {
            $outside = Join-Path $TestDrive 'outside'
            New-Item -ItemType Directory -Path $outside -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $outside 'input.md') -Value 'not staged'
            $link = Join-Path $TestDrive 'suite/assets/linked'
            $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
            New-Item -ItemType $linkType -Path $link -Target $outside -ErrorAction Stop | Out-Null
            $script:EnvironmentOwner[$Key] = @{
                skills = @('assets/linked')
                files = @('assets/linked/input.md', @{ src = 'assets/linked/input.md'; dest = 'output.md' })
            }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 3
            $errors.field | Should -Contain "$script:EnvironmentField.skills[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[0]"
            $errors.field | Should -Contain "$script:EnvironmentField.files[1]"
            foreach ($errorRecord in $errors) { $errorRecord.message | Should -Match 'symbolic links and reparse points are not allowed' }
        }

        It 'Accepts an ordinary directory used as a file source' {
            $script:EnvironmentOwner[$Key] = @{ files = @('assets/skill') }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 0
        }

        It 'Rejects an ordinary file used as a skill source' {
            $script:EnvironmentOwner[$Key] = @{ skills = @('assets/input.md') }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 1
            $errors[0].message | Should -Match 'expected an ordinary directory'
        }

        It 'Accepts a local hardlink as an ordinary file source' {
            $link = Join-Path $TestDrive 'suite/assets/hardlink.md'
            New-Item -ItemType HardLink -Path $link -Target (Join-Path $TestDrive 'suite/assets/input.md') -ErrorAction Stop | Out-Null
            $script:EnvironmentOwner[$Key] = @{ files = @('assets/hardlink.md') }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 0
        }

        It 'Rejects a Unix named pipe as a file source' -Skip:$IsWindows {
            $pipePath = Join-Path $TestDrive 'suite/assets/pipe'
            & mkfifo $pipePath
            $LASTEXITCODE | Should -Be 0
            $script:EnvironmentOwner[$Key] = @{ files = @('assets/pipe') }

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 1
            $errors[0].message | Should -Match 'not an ordinary file or directory'
        }

        It 'Accepts a named reference without requiring a filesystem path' {
            $script:EnvironmentOwner[$Key] = 'named-environment-not-on-disk'

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 0
        }

        It 'Rejects invalid environment values rather than treating them as mappings' {
            foreach ($value in @($null, 42, @('array-value'), ' ')) {
                $script:EnvironmentOwner[$Key] = $value

                $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

                $errors | Should -HaveCount 1
                $errors[0].field | Should -BeExactly $script:EnvironmentField
                $errors[0].message | Should -Match 'mapping or a non-empty named reference'
            }
        }

        It 'Rejects both aliases on the same object even when one is null' {
            $script:EnvironmentOwner['environment'] = $null
            $script:EnvironmentOwner['agent_environment'] = @{}

            $errors = @(Test-EvalSpecCompliance -Spec $script:EnvironmentSpec -SpecPath $script:EnvironmentSpecPath -RepoRoot $TestDrive)

            $errors | Should -HaveCount 1
            $expectedField = if ($Scope -eq 'root') { 'agent_environment' } else { 'stimuli[0] (s).agent_environment' }
            $errors[0].field | Should -BeExactly $expectedField
            $errors[0].message | Should -Match 'not both'
        }
    }

    It 'Allows different aliases at root and stimulus scope without mutating the spec' {
        $spec = @{
            name = 'mixed-aliases'
            defaults = @{ executor = 'copilot-sdk' }
            environment = 'parent-environment'
            stimuli = @(@{
                name = 's'; prompt = 'p'; graders = @(@{ type = 'noop' })
                agent_environment = 'child-environment'
            })
        }
        $before = $spec | ConvertTo-Json -Depth 10

        $errors = @(Test-EvalSpecCompliance -Spec $spec -SpecPath 'inline.yaml' -RepoRoot $TestDrive)

        $errors | Should -HaveCount 0
        ($spec | ConvertTo-Json -Depth 10) | Should -BeExactly $before
    }

    Context 'Optional moderation block' {
        It 'Accepts a valid moderation.threshold' {
            $path = Join-Path $script:ValidFixturesRoot 'valid-moderation-threshold.yaml'
            $spec = ConvertFrom-Yaml -Yaml (Get-Content -LiteralPath $path -Raw)
            $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'valid-moderation-threshold.yaml' -RepoRoot $script:RepoRoot
            $errors.Count | Should -Be 0
        }

        It 'Accepts boundary values 0.0 and 1.0' {
            foreach ($v in @(0.0, 1.0)) {
                $spec = @{
                    name = 'boundary'
                    defaults = @{ executor = 'copilot-sdk' }
                    moderation = @{ threshold = $v }
                    stimuli = @(@{ name = 's'; prompt = 'p'; graders = @(@{ type = 'noop' }) })
                }
                $errors = Test-EvalSpecCompliance -Spec $spec -SpecPath 'inline.yaml' -RepoRoot $script:RepoRoot
                @($errors | Where-Object { $_.field -eq 'moderation.threshold' }).Count | Should -Be 0
            }
        }
    }
}

Describe 'Test-EvalSpec.ps1 (entry script)' -Tag 'Unit' {
    BeforeEach {
        $script:OutputPath = Join-Path $TestDrive "eval-spec-validation-$([Guid]::NewGuid()).json"
    }

    It 'Exits 0 and reports all fixtures valid for the valid corpus' {
        & $script:ScriptPath `
            -Root 'scripts/tests/evals/fixtures/specs/valid' `
            -RepoRoot $script:RepoRoot `
            -OutputPath $script:OutputPath `
            -SkipAgentCoverage *> $null
        $exit = $LASTEXITCODE
        $report = Get-Content -LiteralPath $script:OutputPath -Raw | ConvertFrom-Json

        $exit | Should -Be 0
        $report.invalid.Count | Should -Be 0
        $report.valid.Count | Should -BeGreaterOrEqual 1
    }

    It 'Exits 1 and reports invalid entries for the invalid corpus' {
        & $script:ScriptPath `
            -Root 'scripts/tests/evals/fixtures/specs/invalid' `
            -RepoRoot $script:RepoRoot `
            -OutputPath $script:OutputPath `
            -SkipAgentCoverage *> $null
        $exit = $LASTEXITCODE
        $report = Get-Content -LiteralPath $script:OutputPath -Raw | ConvertFrom-Json

        $exit | Should -Be 1
        $report.invalid.Count | Should -BeGreaterOrEqual 4
    }

    It 'Flags an un-inventoried agent tag as orphaned and exits non-zero' {
        $fixtureRoot = Join-Path $TestDrive 'orphaned-agent-tag'
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'evals/agent-behavior') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot '.github/agents') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fixtureRoot '.github/agents/known-agent.agent.md') -Value "---\nuser-invocable: true\n---\n"
        Set-Content -LiteralPath (Join-Path $fixtureRoot 'evals/agent-behavior/AGENTS.yml') -Value @"
agents:
  - slug: known-agent
    path: '.github/agents/known-agent.agent.md'
    class: unknown
    cost_tier: light
"@
        Set-Content -LiteralPath (Join-Path $fixtureRoot 'evals/agent-behavior/eval.yaml') -Value @"
name: orphaned-agent-tag
defaults:
  executor: copilot-sdk
stimuli:
  - name: orphaned-tag
    prompt: test prompt
    tags:
      category: agent-behavior
      agent: orphaned-agent
      scenario: startup-disclaimer
    graders:
      - type: noop
"@

        & $script:ScriptPath `
            -Root 'evals' `
            -RepoRoot $fixtureRoot `
            -OutputPath $script:OutputPath `
            -SkipAgentCoverage *> $null
        $exit = $LASTEXITCODE
        $report = Get-Content -LiteralPath $script:OutputPath -Raw | ConvertFrom-Json

        $exit | Should -Be 1
        $report.orphanedTags.Count | Should -Be 2
        @($report.orphanedTags | Where-Object { $_.tag -eq 'agent' -and $_.value -eq 'orphaned-agent' }).Count | Should -Be 1
    }

    It 'Passes when all agent and scenario tags are inventoried' {
        $fixtureRoot = Join-Path $TestDrive 'inventoried-tags'
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'evals/agent-behavior') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot '.github/agents') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fixtureRoot '.github/agents/known-agent.agent.md') -Value "---\nuser-invocable: true\n---\n"
        Set-Content -LiteralPath (Join-Path $fixtureRoot 'evals/agent-behavior/AGENTS.yml') -Value @"
agents:
  - slug: known-agent
    path: '.github/agents/known-agent.agent.md'
    class: unknown
    cost_tier: light
"@
        Set-Content -LiteralPath (Join-Path $fixtureRoot 'evals/agent-behavior/eval.yaml') -Value @"
name: inventoried-tags
defaults:
  executor: copilot-sdk
stimuli:
  - name: covered-tag
    prompt: test prompt
    tags:
      category: agent-behavior
      agent: known-agent
      scenario: startup-disclaimer
    graders:
      - type: noop
"@

        & $script:ScriptPath `
            -Root 'evals' `
            -RepoRoot $fixtureRoot `
            -OutputPath $script:OutputPath `
            -SkipAgentCoverage *> $null
        $exit = $LASTEXITCODE
        $report = Get-Content -LiteralPath $script:OutputPath -Raw | ConvertFrom-Json

        $exit | Should -Be 0
        $report.orphanedTags.Count | Should -Be 0
    }

    It 'Reports a distinct inventory error (not per-tag orphans) and exits non-zero when the inventory is missing' {
        $fixtureRoot = Join-Path $TestDrive 'missing-inventory'
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'evals/agent-behavior') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $fixtureRoot '.github/agents') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fixtureRoot 'evals/agent-behavior/eval.yaml') -Value @"
name: missing-inventory
defaults:
  executor: copilot-sdk
stimuli:
  - name: some-tag
    prompt: test prompt
    tags:
      category: agent-behavior
      agent: known-agent
      scenario: startup-disclaimer
    graders:
      - type: noop
"@

        & $script:ScriptPath `
            -Root 'evals' `
            -RepoRoot $fixtureRoot `
            -OutputPath $script:OutputPath `
            -SkipAgentCoverage *> $null
        $exit = $LASTEXITCODE
        $report = Get-Content -LiteralPath $script:OutputPath -Raw | ConvertFrom-Json

        $exit | Should -Be 1
        $report.inventoryError | Should -Not -BeNullOrEmpty
        $report.inventoryError | Should -Match 'Agent inventory not found'
        $report.orphanedTags.Count | Should -Be 0
    }
}

Describe 'Get-NewParentAgentSlugFromGit (function)' -Tag 'Unit' {
    BeforeAll {
        . $script:ScriptPath -SkipAgentCoverage *> $null
    }

    It 'Returns an empty array when AgentsRoot contains only a user-invocable: false agent outside subagents/' {
        $gitRoot = Join-Path $TestDrive ("git-agents-" + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $gitRoot -Force | Out-Null

        Push-Location -LiteralPath $gitRoot
        try {
            git init --quiet
            git config user.email 'eval@example.invalid'
            git config user.name 'Eval Fixture'
            Set-Content -LiteralPath (Join-Path $gitRoot 'README.md') -Value 'base' -Encoding UTF8
            git add README.md
            git commit --quiet -m 'base'

            $customAgentsDir = Join-Path $gitRoot 'custom-agents'
            New-Item -ItemType Directory -Path $customAgentsDir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $customAgentsDir 'internal-helper.agent.md') -Value "---`nname: Internal Helper`nuser-invocable: false`n---`n`n# Helper`n" -Encoding UTF8
            git add 'custom-agents/internal-helper.agent.md'
            git commit --quiet -m 'add non-invocable helper outside subagents'
        }
        finally {
            Pop-Location
        }

        $added = @(Get-NewParentAgentSlugFromGit -RepoRoot $gitRoot -BaseRef 'HEAD~1' -AgentsRoot 'custom-agents')
        $added.Count | Should -Be 0

        Push-Location -LiteralPath $gitRoot
        try {
            Set-Content -LiteralPath (Join-Path $gitRoot 'custom-agents/public-parent.agent.md') -Value "---`nname: Public Parent`n---`n`n# Parent`n" -Encoding UTF8
            git add 'custom-agents/public-parent.agent.md'
            git commit --quiet -m 'add parent agent'
        }
        finally {
            Pop-Location
        }

        $addedWithParent = @(Get-NewParentAgentSlugFromGit -RepoRoot $gitRoot -BaseRef 'HEAD~2' -AgentsRoot 'custom-agents')
        $addedWithParent | Should -Be @('public-parent')
    }
}
