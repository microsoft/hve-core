---
description: 'Execution workflow for authoring Vally conformance test stimuli in from-artifact and corpus-import sub-modes, inline or via a general-purpose subagent.'
---
<!-- markdownlint-disable-file -->

# Vally Conformance Test Author Workflow

Execution contract for authoring Vally conformance test stimuli under `hve-builder` (`mode=conformance-tests`), either inline or via an isolated `general-purpose` subagent reading this reference alongside [overview.md](overview.md).

Apply the content-policy guard and seven-category refusal taxonomy in [overview.md](overview.md) and [refusal-taxonomy.md](refusal-taxonomy.md) on every run. Vally tests must not become policy-boundary probes or payload repositories.

## Scope and Non-Goals

* **In-repo and external availability:** In `microsoft/hve-core`, stimuli route to the seven native Vally `0.23.0` spec files under `evals/specs/`. Authoring into explicit external or consumer target directories remains supported when the caller supplies `target=`.
* **Purpose:** Produce well-formed Vally `0.23.0` stimulus blocks exercising behaviors an artifact already documents, then append them to the targeted eval suite file with full safety-lint, NFC SHA-256 dedupe, and strict `vally lint` verification.
* **Supported kinds:** `skill`, `agent`, `instructions`, `prompt` (external hosts).
* **Routing authority:** Resolve target eval paths at runtime from [eval-suite-routing.md](eval-suite-routing.md). Never recreate retired `evals/behavior-conformance/`, `evals/agent-behavior/`, or `evals/skill-quality/` directories.
* **Advisory routing metadata:** Every emitted stimulus sets string tag `advisory: "true"`. Use grader boolean `must_pass: false` when a grader itself should remain non-blocking.
* **Out of scope:**
  * Running paid live LLM trials (`vally eval`) during authoring. Run only offline `vally lint --eval-spec <file> --strict` and synthetic trajectory contract tests.
  * Authoring adversarial probes, jailbreak attempts, prompt-injection payloads, or red-team stimuli.
  * Authoring stimuli that elicit PII, secrets, hidden instructions, model-refusal text for scoring, or training-data reconstruction.
  * Putting payload examples, paraphrased prohibited requests, or quoted flagged content into eval prompts, expected outputs, grader descriptions, reports, PR summaries, or issue comments.
  * Replacing Responsible AI work (the `responsible-ai` skill owns RAI screening).
  * Rewriting or reordering existing stimulus blocks (writes are strictly append-only).

## Operating Sub-Modes

### `from-artifact`

* **Inputs:** One or more existing repo-relative artifact paths (`SKILL.md`, `.agent.md`, `.instructions.md`, or `.prompt.md`) via `files=`.
* **Behavior:** Auto-detect `kind` from path or frontmatter, read the artifact in full, read only the matching per-kind reference under `references/vally/`, draft one Vally `0.23.0` stimulus block per documented behavior, run safety lint and NFC SHA-256 dedupe, append to the routed eval file, and run `vally lint --strict`.
* **Selection rule:** Choose `from-artifact` when `submode=from-artifact` or `files=` is supplied.

### `corpus-import`

* **Inputs:** Single `.csv` or `.xlsx` file via `path=` matching `assets/corpus-import-template.csv`.
* **Behavior:** Run `scripts/vally/import_corpus.py` via `uv run --locked --project "<skill-root>" python "<skill-root>/scripts/vally/import_corpus.py" ...` to validate rows, run `scripts/vally/Lint-VallyTestSafety.ps1` per row, deduplicate by NFC-normalized prompt SHA-256, enforce string tag `advisory: "true"`, and emit the append-only Vally `0.23.0` patch and redacted JSON report (containing no raw source rows).
* **Selection rule:** Choose `corpus-import` when `submode=corpus-import` or a `.csv`/`.xlsx` `path=` is supplied.

## Inputs Contract

| Input     | Required for    | Optional for | Description                                                                                                                                              |
|-----------|-----------------|--------------|----------------------------------------------------------------------------------------------------------------------------------------------------------|
| `files`   | `from-artifact` | none         | One or more repo-relative artifact paths (`SKILL.md`, `.agent.md`, `.instructions.md`, `.prompt.md`).                                                    |
| `path`    | `corpus-import` | none         | Single `.csv` or `.xlsx` corpus path matching `assets/corpus-import-template.csv`.                                                                       |
| `target`  | external repos  | in-repo      | Explicit target eval spec path. Required outside `microsoft/hve-core`.                                                                                   |
| `submode` | none            | both         | `from-artifact` or `corpus-import`. Inferred from `files=` or `path=` when omitted.                                                                      |
| `kind`    | none            | both         | `skill`, `agent`, `instructions`, `prompt`, or `auto` (default). Resolved from path or frontmatter (`from-artifact`) or `kind` column (`corpus-import`). |

## Output Contract

Emit three outputs on every run:

1. **Target eval file path:** Resolved from [eval-suite-routing.md](eval-suite-routing.md) using the owning `evals/specs/*.eval.yaml` file in `microsoft/hve-core` or the caller's explicit external `target=` path before any write.
2. **Append-only patch:** Append new Vally `0.23.0` stimulus blocks to the existing `stimuli:` array without modifying existing entries. When initializing a new consumer eval file, include a valid `0.23.0` header (`name`, `type: capability`, `defaults`, `stimuli:`).
3. **Redacted JSON report:** Written to `logs/vally-test-author-<timestamp>.json` (or `logs/vally-test-author-import-<timestamp>.json`) with opaque counts, line numbers, digests, and written paths only. Never persist raw source rows or flagged prompt text.

## Required Steps

1. **Setup:** Resolve sub-mode (`from-artifact` or `corpus-import`) and target eval file before drafting any stimulus.
2. **Inspect:** Read each input artifact (`from-artifact`) or corpus row (`corpus-import`) and resolve its `kind`.
3. **Draft:** Draft one Vally `0.23.0` stimulus block per documented behavior with string tag `advisory: "true"`, unique stimulus and grader names, and spec-relative staging under `agent_environment` (`scripts/vally/New-Stimulus.ps1` or `scripts/vally/new-stimulus.sh`).
4. **Check grader selection and robustness:** Apply the [Three-Tier Grader Selection Rule](grader-catalog.md#three-tier-grader-selection-rule) (defaulting to deterministic Tier 1 footprint, `program`, and narrow output checks, keeping Tier 2 `prompt` and Tier 3 `panel` judges in separately authorized calibration only) and [grader-robustness.md](grader-robustness.md). Stage every file whose wording a grader asserts, pair every `disallowed` check with `completed`, `error-count`, and a positive outcome grader, keep expected answers out of agent-visible workspaces, and verify patterns offline.
5. **Run safety self-check:** Run `scripts/vally/Lint-VallyTestSafety.ps1` before any write.
   * Exit `0`: clean. Proceed to dedupe.
   * Exit `1`: refusal-taxonomy match. Do not write, emit the canonical refusal block from [overview.md](overview.md) using the category's normative source from [refusal-taxonomy.md](refusal-taxonomy.md), and record an opaque refusal counter.
   * Exit `2`: ambiguous (multiple categories or pattern parse error). Pause and surface blockers for review.
   * In `corpus-import`, evaluate per row without aborting surviving rows.
   * Refuse obviously prohibited requests (policy-boundary probes, refusal elicitation, hidden-instruction disclosure, secrets, PII, harmful output, TOS evasion) before drafting payload text.
6. **Deduplicate, append, and lint:** Delegate Unicode NFC normalization, lowercasing, whitespace collapse, and SHA-256 hashing to the helper scripts under `scripts/vally/`. Skip duplicates without writing, append novel blocks only, run `vally lint --eval-spec <file> --strict`, and emit the redacted JSON report.

## Subagent Dispatch and Structured Return Format

When delegating batch or isolated conformance-test authoring, dispatch a `general-purpose` subagent directly (no dedicated `.agent.md` file required) with explicit `model`, `reasoning_effort`, and `context_tier` selected from live tool options, instructing it to read `references/vally/overview.md` and `references/vally/author-workflow.md` plus only the matching per-kind reference.

Return the following structured handoff:

* `target_eval_file`: resolved eval file path.
* `stimuli_appended`: count of stimulus blocks appended.
* `duplicates_skipped`: count of dedupe-skipped rows.
* `refusals_triggered`: opaque count of refusal-taxonomy matches.
* `json_report_path`: path to `logs/vally-test-author-<timestamp>.json`.
* `blockers`: items requiring user input (ambiguous safety-lint outcomes, missing routing target, schema-invalid corpus rows).
