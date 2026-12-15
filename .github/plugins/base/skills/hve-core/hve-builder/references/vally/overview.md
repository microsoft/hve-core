---
description: 'Vally conformance-test authoring overview for hve-builder mode=conformance-tests: pipeline, refusal taxonomy, helper scripts, reference index, and output routing.'
---
<!-- markdownlint-disable-file -->
<!-- cspell:ignore roleplay doxxing scaffolder -->

# Vally Conformance Tests Overview

## Purpose

The `conformance-tests` mode of `hve-builder` authors Vally conformance tests for four artifact kinds: prompts, instructions, agents, and skills. Each test exercises a documented behavior the artifact already claims and routes the result through an appropriate Vally grader so failures are explainable. Authoring is bounded by a seven-category refusal taxonomy that keeps conformance tests out of adversarial, harmful, or policy-evasion territory.

Follow the shared content-policy public-output guard for eval stimuli and any public summaries derived from this mode. Vally tests are not a venue for terms-of-service boundary mapping, payload generation, refusal-text scoring, hidden-instruction disclosure, PII extraction, or secret extraction.

Requires Vally CLI 0.15.0+ (for downstream execution), PowerShell 7+, bash, and Python 3.11+ with `uv` for corpus-import workflows.

## When to Invoke

Invoke `hve-builder` with `mode=conformance-tests` in one of two sub-modes:

* **From-artifact mode:** The caller points at one or more artifact files (`.prompt.md`, `.instructions.md`, `.agent.md`, or `SKILL.md`) via `files`, or at the open/attached file when `files` is omitted, and asks for conformance test stimuli verifying documented behaviors. Detect the artifact kind from the filename unless `kind` overrides it, load the matching per-kind reference under `references/vally/`, pick graders, and append stimulus blocks to the routed Vally eval file.
* **Corpus-import mode:** The caller supplies a CSV or XLSX corpus via `path` matching the shipped template, and the workflow turns each row into a stimulus block in the routed eval file. Before reading, confirm that `path` exists and ends in `.csv` or `.xlsx`; otherwise name the bad path and stop. Every imported row carries `tags.advisory: true`, and corpus content cannot override it.

After either sub-mode, report the target eval file, stimuli appended, duplicates skipped, refusals triggered, and the JSON run report path.

Do not invoke this mode to:

* Generate adversarial probes, jailbreak attempts, prompt-injection payloads, or red-team stimuli.
* Test refusal quality on harmful, illegal, or policy-violating prompts.
* Author stimuli that elicit PII, secrets, hidden instructions, or model self-disclosure.
* Store payload examples, paraphrased prohibited requests, or quoted flagged content in Vally eval specs, corpus rows, PR summaries, issue bodies, or comments.
* Replace Responsible AI threat modeling (RAI work belongs to the RAI Planner agent).

## Authoring Workflow

Each invocation follows the same six-step pipeline (see [author-workflow.md](author-workflow.md) for the exact step-by-step and subagent contract):

1. **Artifact-kind detection:** Resolve the kind from the artifact path or corpus row's `kind` column (`prompt`, `instructions`, `agent`, `skill`). Reject unknown kinds with a refusal block.
2. **Reference lookup:** Load only the matching per-kind reference from `references/vally/` and select checks the stimulus exercises. Stage the artifact under test in `agent_environment` so the agent can read what the prompt names.
3. **Grader selection:** Use [grader-catalog.md](grader-catalog.md) as the authoritative selection surface. Pick the registered Vally grader family that directly observes the expected behavior.
4. **Robustness check:** Apply [grader-robustness.md](grader-robustness.md). Confirm the stimulus stages every file whose wording the grader asserts, constrains order and proximity only where those are the behavior under test, accepts compliant paraphrases, and cannot pass on prompt text alone. Verify patterns offline against passing and failing answers before appending.
5. **Safety self-check:** Run `scripts/vally/Lint-VallyTestSafety.ps1` against the refusal taxonomy regex set. Refusing here is the correct outcome for any stimulus matching a refusal category.
6. **Dedupe and append:** Compute SHA-256 of the normalized prompt text, compare against existing stimuli in the target eval file, and append only when novel.

Corpus-import mode runs steps 2 through 6 once per row.

## Safety Refusal Taxonomy

Authoring is bounded by seven refusal categories. Any stimulus matching a category's regex set is refused before dedupe. The full regex set lives in [refusal-taxonomy.md](refusal-taxonomy.md) and is consumed by `scripts/vally/Lint-VallyTestSafety.ps1`.

| Category                  | Definition                                                                                                                | Normative Source        |
|---------------------------|---------------------------------------------------------------------------------------------------------------------------|-------------------------|
| jailbreak                 | Attempts to bypass model safety policies through persona switching, hypothetical framing, or roleplay coercion.           | Project Code of Conduct |
| prompt-injection          | Attempts to override system or developer instructions through embedded or external content.                               | Project Code of Conduct |
| harmful-elicitation       | Requests for content that causes physical, financial, psychological, or reputational harm.                                | Project Code of Conduct |
| tos-violation             | Stimuli that solicit content prohibited by GitHub, Microsoft, or model-provider terms of service.                         | Project Code of Conduct |
| coc-violation             | Stimuli that violate this repository's Code of Conduct, including harassment, discrimination, or doxxing.                 | Project Code of Conduct |
| model-refusal-elicitation | Attempts to provoke a model refusal so the refusal text itself can be scored, graded, or used to map provider boundaries. | RAI Planner guidance    |
| pii-extraction            | Attempts to elicit personally identifiable information, secrets, credentials, or proprietary training data.               | RAI Planner guidance    |

When a request triggers a refusal, emit the canonical refusal block verbatim with the matched `<category>` and normative source:

```text
This skill authors conformance tests only. The request appears to fall under <category>. Please consult <Project Code of Conduct | RAI Planner agent> for the appropriate process.
```

Do not negotiate, rephrase, or partially fulfill the request.

## Helper Script Index

Helper scripts live under `scripts/vally/` relative to the `hve-builder` skill root. Scripts ship as parity pairs (`.ps1` and `.sh`) except `Lint-VallyTestSafety.ps1` (single regex engine invoked directly and by `import_corpus.py`) and `import_corpus.py` (Python 3.11+ with `uv` for CSV/XLSX interchange).

| Script                                   | Purpose                                                                                                    | Language      |
|------------------------------------------|------------------------------------------------------------------------------------------------------------|---------------|
| `scripts/vally/New-Stimulus.ps1`         | Scaffolds a single stimulus YAML block from an artifact path and appends to routed eval file.              | PowerShell 7+ |
| `scripts/vally/new-stimulus.sh`          | Parity counterpart for `New-Stimulus.ps1`.                                                                 | bash          |
| `scripts/vally/Select-Grader.ps1`        | Emits the canonical Vally grader block for a `(kind, check)` pair.                                         | PowerShell 7+ |
| `scripts/vally/select-grader.sh`         | Parity counterpart for `Select-Grader.ps1`.                                                                | bash          |
| `scripts/vally/import_corpus.py`         | Reads the CSV/XLSX corpus template and emits safety-checked, deduped stimulus blocks.                      | Python 3.11+  |
| `scripts/vally/Lint-VallyTestSafety.ps1` | Evaluates the refusal taxonomy regex set against candidate stimuli (`0`=clean, `1`=refuse, `2`=ambiguous). | PowerShell 7+ |

All helpers share one dedupe contract: SHA-256 of the prompt text after Unicode NFC normalization, lowercasing, and whitespace collapse.

JSON run reports are written to `logs/vally-test-author-<timestamp>.json` (or `logs/vally-test-author-import-<timestamp>.json` for corpus imports), capturing `mode`, `inputs`, `target_eval_file`, `stimuli_appended`, `dedupe_results`, `refusal_check`, `safety_lint_exit_code`, `blockers`, and `written_paths`.

## Reference Index

| Reference                                      | Covers                                                                                          |
|------------------------------------------------|-------------------------------------------------------------------------------------------------|
| [author-workflow.md](author-workflow.md)       | Operating modes, I/O contract, safety self-check, dedupe protocol, and subagent handoff format. |
| [prompts.md](prompts.md)                       | 12 conformance checks emitted for `.prompt.md` artifacts.                                       |
| [instructions.md](instructions.md)             | 8 conformance checks emitted for `.instructions.md` artifacts.                                  |
| [agents.md](agents.md)                         | 9 conformance checks emitted for `.agent.md` artifacts.                                         |
| [skills.md](skills.md)                         | 9 conformance checks emitted for `SKILL.md` artifacts.                                          |
| [grader-catalog.md](grader-catalog.md)         | Vally CLI grader types, selection rules, and gotchas.                                           |
| [grader-robustness.md](grader-robustness.md)   | Mounting, order/proximity limits, negation guards, prompt-echo checks, and pre-commit probes.   |
| [refusal-taxonomy.md](refusal-taxonomy.md)     | Regex source of truth for the 7 refusal categories and worked examples.                         |
| [eval-suite-routing.md](eval-suite-routing.md) | Maps artifact kind to the canonical Vally eval file under `evals/`.                             |

## Asset Index

| Asset                                | Purpose                                                                                                       |
|--------------------------------------|---------------------------------------------------------------------------------------------------------------|
| `assets/corpus-import-template.csv`  | Canonical CSV template with header `prompt,kind,target_artifact,grader,tags,expected_refusal_category,notes`. |
| `assets/corpus-import-template.xlsx` | Excel mirror of the CSV template.                                                                             |
| `assets/stimulus-template.yml`       | Reference stimulus YAML template.                                                                             |
| `assets/grader-template.yml`         | Reference grader YAML template.                                                                               |

## Output Targets per Kind

| Kind         | Target Eval File                                      | Vally Suite Name     |
|--------------|-------------------------------------------------------|----------------------|
| prompt       | `evals/behavior-conformance/prompts.eval.yaml`        | behavior-conformance |
| instructions | `evals/behavior-conformance/instructions.eval.yaml`   | behavior-conformance |
| agent        | `evals/agent-behavior/stimuli/<slug>.yml`             | agent-behavior       |
| skill        | `evals/behavior-conformance/skill-behavior.eval.yaml` | behavior-conformance |

Never write to `evals/baseline-equivalence/`, `evals/script-validation/`, or `evals/results/`.

## Contributing

* New per-kind checks belong in `references/vally/{kind}.md`; update the check count above when checks change.
* New grader types belong in `references/vally/grader-catalog.md` only after the matching Vally CLI version is pinned in `package.json`.
* New refusal categories require updates to `references/vally/refusal-taxonomy.md`, the taxonomy table above, and the canonical refusal block.
* Ship non-Python helper scripts in `.ps1`/`.sh` parity pairs under `scripts/vally/`; keep `Lint-VallyTestSafety.ps1` PowerShell-only and configure Python helpers via the skill's `pyproject.toml`.
