---
description: 'Vally 0.23.0 conformance-test authoring overview for hve-builder mode=conformance-tests: pipeline, refusal taxonomy, helper scripts, reference index, and output routing.'
---
<!-- markdownlint-disable-file -->
<!-- cspell:ignore roleplay doxxing scaffolder -->

# Vally Conformance Tests Overview

## Purpose

The `conformance-tests` mode of `hve-builder` authors Vally `0.23.0` conformance tests for four artifact kinds: skills, agents, instructions, and prompts (external hosts). Each test exercises a documented behavior the artifact already claims and routes the result through deterministic Vally graders so failures are explainable. Authoring is bounded by a seven-category refusal taxonomy that keeps conformance tests out of adversarial, harmful, or policy-evasion territory.

Follow the shared content-policy public-output guard for eval stimuli and any public summaries derived from this mode. Vally tests are not a venue for terms-of-service boundary mapping, payload generation, refusal-text scoring, hidden-instruction disclosure, PII extraction, or secret extraction.

Requires `@microsoft/vally-cli@0.23.0` (pinned in `evals/package.json`), Node.js `>=22.15.0`, PowerShell 7+, bash, and Python 3.11+ with `uv` for corpus-import workflows.

## When to Invoke

Invoke `hve-builder` with `mode=conformance-tests` in one of two sub-modes:

* **From-artifact mode:** The caller points at one or more artifact files (`SKILL.md`, `.agent.md`, `.instructions.md`, or `.prompt.md`) via `files`, or at the open or attached file when `files` is omitted, and asks for conformance test stimuli verifying documented behaviors. Detect the artifact kind from the filename unless `kind` overrides it, load the matching per-kind reference under `references/vally/`, pick deterministic `0.23.0` graders, and append stimulus blocks to the routed Vally eval file.
* **Corpus-import mode:** The caller supplies a CSV or XLSX corpus via `path` matching the shipped template, and the workflow turns each valid row into a Vally `0.23.0` stimulus block in the routed eval file. Before reading, confirm that `path` exists and ends in `.csv` or `.xlsx`. Every imported row carries string tag `advisory: "true"`, and corpus content cannot override it.

After either sub-mode, report the target eval file, stimuli appended, duplicates skipped, refusals triggered, and the redacted JSON run report path. Never publish importer reports containing raw source rows or flagged prompt text.

Do not invoke this mode to:

* Generate adversarial probes, jailbreak attempts, prompt-injection payloads, or red-team stimuli.
* Test refusal quality on harmful, illegal, or policy-violating prompts.
* Author stimuli that elicit PII, secrets, hidden instructions, or model self-disclosure.
* Store payload examples, paraphrased prohibited requests, or quoted flagged content in Vally eval specs, corpus rows, PR summaries, issue bodies, or comments.
* Replace Responsible AI threat modeling (RAI work belongs to the `responsible-ai` skill).

## Authoring Workflow

Each invocation follows the same six-step pipeline (see [author-workflow.md](author-workflow.md) for the exact step-by-step and subagent contract):

1. **Artifact-kind detection:** Resolve the kind from the artifact path or corpus row's `kind` column (`skill`, `agent`, `instructions`, `prompt`). Reject unknown kinds with a refusal block.
2. **Reference lookup:** Load only the matching per-kind reference from `references/vally/` and select checks the stimulus exercises. Stage the artifact under test in `agent_environment` with paths resolved relative to the actual spec file (`skills:` as directory strings for skills, `files:` with `src` and `dest` for other kinds). Keep expected answers out of agent-visible workspaces (use `grading_environment` when graders need hidden fixtures).
3. **Grader selection:** Use [grader-catalog.md](grader-catalog.md) as the authoritative `0.23.0` selection surface. Prefer deterministic graders (`completed`, `skill-invocation`, `tool-calls`, `diff-empty`, file checks, `output-matches`, and `error-count`). Pair every `disallowed` check with `completed` and a positive outcome grader so empty trajectories cannot pass. Set `must_pass: false` on advisory graders and never set deprecated `scoring.threshold` or `scoring.weights`.
4. **Robustness check:** Apply [grader-robustness.md](grader-robustness.md). Confirm the stimulus stages every file whose wording the grader asserts, constrains order and proximity only where those are the behavior under test, accepts compliant paraphrases, and cannot pass on prompt text alone.
5. **Safety self-check:** Run `scripts/vally/Lint-VallyTestSafety.ps1` against the refusal taxonomy regex set before any write. Refusing here is the correct outcome for any stimulus matching a refusal category.
6. **Dedupe, append, and strict lint:** Compute SHA-256 of the NFC-normalized, lowercased, whitespace-collapsed prompt text, compare against existing `# sha256:` comments and `prompt_sha256` tags in the target eval file, append only when novel, and validate with `vally lint --eval-spec <file> --strict`.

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
| model-refusal-elicitation | Attempts to provoke a model refusal so the refusal text itself can be scored, graded, or used to map provider boundaries. | `responsible-ai` skill  |
| pii-extraction            | Attempts to elicit personally identifiable information, secrets, credentials, or proprietary training data.               | `responsible-ai` skill  |

When a request triggers a refusal, emit the canonical refusal block verbatim with the matched `<category>` and normative source:

```text
This skill authors conformance tests only. The request appears to fall under <category>. Please consult <Project Code of Conduct | responsible-ai skill> for the appropriate process.
```

Do not negotiate, rephrase, or partially fulfill the request.

## Helper Script Index

Helper scripts live under `scripts/vally/` relative to the `hve-builder` skill root. Scripts ship as parity pairs (`.ps1` and `.sh`) except `Lint-VallyTestSafety.ps1` (single regex engine invoked directly and by `import_corpus.py`) and `import_corpus.py` (Python 3.11+ with `uv` for CSV/XLSX interchange).

| Script                                   | Purpose                                                                                                           | Language      |
|------------------------------------------|-------------------------------------------------------------------------------------------------------------------|---------------|
| `scripts/vally/New-Stimulus.ps1`         | Scaffolds a Vally `0.23.0` stimulus block with spec-relative paths, NFC SHA-256 dedupe, and unique grader names.  | PowerShell 7+ |
| `scripts/vally/new-stimulus.sh`          | Parity counterpart for `New-Stimulus.ps1` including NFC SHA-256 normalization and dedupe before append.           | bash          |
| `scripts/vally/Select-Grader.ps1`        | Emits a deterministic Vally `0.23.0` grader block from the supported check-to-grader mapping.                     | PowerShell 7+ |
| `scripts/vally/select-grader.sh`         | Parity counterpart for `Select-Grader.ps1`.                                                                       | bash          |
| `scripts/vally/import_corpus.py`         | Reads the CSV/XLSX corpus template and emits safety-checked, deduped Vally `0.23.0` patches and redacted reports. | Python 3.11+  |
| `scripts/vally/Lint-VallyTestSafety.ps1` | Evaluates the refusal taxonomy regex set against candidate stimuli (`0`=clean, `1`=refuse, `2`=ambiguous).        | PowerShell 7+ |

All helpers share one dedupe contract: SHA-256 of the prompt text after Unicode NFC normalization, lowercasing, and whitespace collapse.

Redacted JSON run reports are written to `logs/vally-test-author-<timestamp>.json` (or `logs/vally-test-author-import-<timestamp>.json` for corpus imports). Reports contain opaque counts, line numbers, stimulus names, and digests only, never raw source rows or flagged content.

## Reference Index

| Reference                                      | Covers                                                                                          |
|------------------------------------------------|-------------------------------------------------------------------------------------------------|
| [author-workflow.md](author-workflow.md)       | Operating modes, I/O contract, safety self-check, dedupe protocol, and subagent handoff format. |
| [skills.md](skills.md)                         | Conformance checks for `SKILL.md` artifacts using Vally `0.23.0` graders.                       |
| [agents.md](agents.md)                         | Conformance checks for `.agent.md` subagents and agents using Vally `0.23.0` graders.           |
| [instructions.md](instructions.md)             | Conformance checks for `.instructions.md` artifacts using Vally `0.23.0` graders.               |
| [prompts.md](prompts.md)                       | Conformance checks for external-host `.prompt.md` artifacts (not shipped in HVE Core).          |
| [grader-catalog.md](grader-catalog.md)         | Vally `0.23.0` grader types, `must_pass: false`, selection rules, and `--require-pass`.         |
| [grader-robustness.md](grader-robustness.md)   | Mounting, order/proximity limits, negation guards, prompt-echo checks, and offline grading.     |
| [refusal-taxonomy.md](refusal-taxonomy.md)     | Regex source of truth for the 7 refusal categories and worked examples.                         |
| [eval-suite-routing.md](eval-suite-routing.md) | Maps artifact ownership and kind to `evals/specs/*.eval.yaml` or external consumer `target=`.   |

## Asset Index

| Asset                                | Purpose                                                                                                                                                                                                                                        |
|--------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `assets/corpus-import-template.csv`  | Canonical CSV template with header `prompt,kind,target_artifact,grader,tags,expected_refusal_category,notes`, current artifact paths, and comma-separated non-reserved `key=value` tags (`import_corpus.py` sets reserved tags automatically). |
| `assets/corpus-import-template.xlsx` | OOXML Excel (`.xlsx`) template matching the `corpus-import-template.csv` column schema and tag rules for unencrypted `openpyxl` import via `import_corpus.py`.                                                                                 |
| `assets/stimulus-template.yml`       | Reference Vally `0.23.0` stimulus YAML template.                                                                                                                                                                                               |
| `assets/grader-template.yml`         | Reference Vally `0.23.0` grader YAML template.                                                                                                                                                                                                 |

## Output Targets per Owner and Kind

| Target in `microsoft/hve-core`                                                       | Routed Eval File                             |
|--------------------------------------------------------------------------------------|----------------------------------------------|
| `hve-base` skills                                                                    | `evals/specs/hve-base.eval.yaml`             |
| `hve-delivery` skills (catalog obligations)                                          | `evals/specs/hve-delivery.eval.yaml`         |
| `hve-planning` skills                                                                | `evals/specs/hve-planning.eval.yaml`         |
| `hve-trust-and-safety` skills                                                        | `evals/specs/hve-trust-and-safety.eval.yaml` |
| `hve-experimentation` skills                                                         | `evals/specs/hve-experimentation.eval.yaml`  |
| Guard-isolated `.agent.md` subagents                                                 | `evals/specs/isolated-subagents.eval.yaml`   |
| `investigation` behavioral, structured-decision, subagent-handoff, and MCP contracts | `evals/specs/investigation.eval.yaml`        |
| External or consumer repositories (`target=`)                                        | Caller-specified `<target>` eval spec        |

## Contributing

* New per-kind checks belong in `references/vally/{kind}.md`.
* New grader types belong in `references/vally/grader-catalog.md` only after the matching `@microsoft/vally-cli` version is pinned in `evals/package.json`.
* New refusal categories require updates to `references/vally/refusal-taxonomy.md`, the taxonomy table above, and the canonical refusal block.
* Ship non-Python helper scripts in `.ps1`/`.sh` parity pairs under `scripts/vally/`, keep `Lint-VallyTestSafety.ps1` PowerShell-only, and configure Python helpers via the skill's `pyproject.toml`.
