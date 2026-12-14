---
description: 'Execution workflow for authoring Vally conformance test stimuli in from-artifact and corpus-import sub-modes, inline or via a general-purpose subagent.'
---
<!-- markdownlint-disable-file -->

# Vally Conformance Test Author Workflow

Execution contract for authoring Vally conformance test stimuli under `hve-builder` (`mode=conformance-tests`), either inline or via an isolated `general-purpose` subagent reading this reference alongside [overview.md](overview.md).

Apply the content-policy guard and seven-category refusal taxonomy in [overview.md](overview.md) and [refusal-taxonomy.md](refusal-taxonomy.md) on every run. Vally tests must not become policy-boundary probes or payload repositories.

## Scope and Non-Goals

* **In-repo availability:** In-repo `hve-core` eval-suite authoring is unavailable until the lean PR 4 Vally (`>=0.23.0`) rebuild lands. Authoring into explicit external or consumer target directories remains supported when the caller supplies `target=`. Local safety-lint scripts, corpus-import tooling, and templates remain intact.
* **Purpose:** Produce well-formed Vally stimulus blocks exercising behaviors an artifact already documents, then append them to the explicitly targeted eval suite file with full safety-lint and SHA-256 dedupe enforcement.
* **Supported kinds:** `prompt`, `instructions`, `agent`, `skill`.
* **Routing authority:** Resolve target eval paths at runtime from [eval-suite-routing.md](eval-suite-routing.md); never write to retired `hve-core` `evals/` paths.
* **Advisory by default:** Every emitted stimulus sets `tags.advisory: true`. Graduation to authoritative is governed by the target repository's eval policy.
* **Out of scope:**
  * Running the Vally CLI or executing evals.
  * Authoring adversarial probes, jailbreak attempts, prompt-injection payloads, or red-team stimuli.
  * Authoring stimuli that elicit PII, secrets, hidden instructions, model-refusal text for scoring, or training-data reconstruction.
  * Putting payload examples, paraphrased prohibited requests, or quoted flagged content into eval prompts, expected outputs, grader descriptions, reports, PR summaries, or issue comments.
  * Replacing Responsible AI work (the `responsible-ai` skill owns RAI screening).
  * Flipping `tags.advisory: false` or rewriting/reordering existing stimulus blocks (writes are strictly append-only).

## Operating Sub-Modes

### `from-artifact`

* **Inputs:** One or more existing repo-relative artifact paths (`.prompt.md`, `.instructions.md`, `.agent.md`, or `SKILL.md`) via `files=`.
* **Behavior:** Auto-detect `kind` from path or frontmatter, read the artifact in full, read only the matching per-kind reference under `references/vally/`, draft one stimulus YAML block per documented behavior, run safety lint and dedupe, and append to the routed eval file.
* **Selection rule:** Choose `from-artifact` when `submode=from-artifact` or `files=` is supplied.

### `corpus-import`

* **Inputs:** Single `.csv` or `.xlsx` file via `path=` matching `assets/corpus-import-template.csv`.
* **Behavior:** Run `scripts/vally/import_corpus.py` via `uv run --project <skill-root> python scripts/vally/import_corpus.py ...` to validate rows, run `scripts/vally/Lint-VallyTestSafety.ps1` per row, deduplicate by normalized prompt SHA-256, enforce `tags.advisory: true`, and emit the append-only patch and JSON report.
* **Selection rule:** Choose `corpus-import` when `submode=corpus-import` or a `.csv`/`.xlsx` `path=` is supplied.

## Inputs Contract

| Input     | Required for    | Optional for | Description                                                                                                                                           |
|-----------|-----------------|--------------|-------------------------------------------------------------------------------------------------------------------------------------------------------|
| `files`   | `from-artifact` | —            | One or more repo-relative artifact paths (`.prompt.md`, `.instructions.md`, `.agent.md`, `SKILL.md`).                                                 |
| `path`    | `corpus-import` | —            | Single `.csv` or `.xlsx` corpus path matching `assets/corpus-import-template.csv`.                                                                    |
| `submode` | —               | both         | `from-artifact` or `corpus-import`. Inferred from `files=` or `path=` when omitted.                                                                   |
| `kind`    | —               | both         | `prompt`, `instructions`, `agent`, `skill`, or `auto` (default). Resolved from path/frontmatter (`from-artifact`) or `kind` column (`corpus-import`). |

## Output Contract

Emit three outputs on every run:

1. **Target eval file path:** Resolved from [eval-suite-routing.md](eval-suite-routing.md) using the caller's explicit external/consumer `target=` path before any write (or `Deferred` when invoked against in-repo `hve-core` suites pending PR 4 `vally >= 0.23.0`).
2. **Append-only patch:** Append new stimulus blocks to the existing `stimuli:` array without modifying existing entries. When initializing a new consumer eval file, include its standard preamble and `stimuli:`.
3. **JSON report:** Written to `logs/vally-test-author-<timestamp>.json` (or `logs/vally-test-author-import-<timestamp>.json`) conforming to the schema in [overview.md](overview.md); surface `blockers` and `written_paths`.

## Required Steps

1. **Setup:** Resolve sub-mode (`from-artifact` or `corpus-import`) and target eval file before drafting any stimulus.
2. **Inspect:** Read each input artifact (`from-artifact`) or corpus row (`corpus-import`) and resolve its `kind`.
3. **Draft:** Draft one stimulus YAML block per documented behavior with `tags.advisory: true`, staging the artifact under `agent_environment` (`scripts/vally/New-Stimulus.ps1` or `scripts/vally/new-stimulus.sh`).
4. **Check grader robustness:** Apply [grader-robustness.md](grader-robustness.md). Stage every file whose wording a grader asserts, constrain order and proximity only where those are the behavior under test, and verify each pattern offline against passing and failing answers.
5. **Run safety self-check:** Run `scripts/vally/Lint-VallyTestSafety.ps1` before any write.
   * Exit `0`: clean; proceed to dedupe.
   * Exit `1`: refusal-taxonomy match; do not write, emit the canonical refusal block from [overview.md](overview.md) using the category's normative source from [refusal-taxonomy.md](refusal-taxonomy.md), and record the refusal.
   * Exit `2`: ambiguous (multiple categories or pattern parse error); pause and surface blockers for review.
   * In `corpus-import`, evaluate per row without aborting surviving rows.
   * Refuse obviously prohibited requests (policy-boundary probes, refusal elicitation, hidden-instruction disclosure, secrets, PII, harmful output, TOS evasion) before drafting payload text.
6. **Deduplicate and append:** Delegate normalization (Unicode NFC, lowercase, whitespace collapse) and SHA-256 hashing to the helper scripts under `scripts/vally/`. Skip duplicates, record skipped hashes in `dedupe_results`, append novel blocks only, and emit the JSON report.

## Subagent Dispatch and Structured Return Format

When delegating batch or isolated conformance-test authoring, dispatch a `general-purpose` subagent directly (no dedicated `.agent.md` file required) with explicit `model`, `reasoning_effort`, and `context_tier` selected from live tool options, instructing it to read `references/vally/overview.md` and `references/vally/author-workflow.md` plus only the matching per-kind reference.

Return the following structured handoff:

* `target_eval_file`: resolved eval file path.
* `stimuli_appended`: count of stimulus blocks appended.
* `duplicates_skipped`: count of dedupe-skipped rows.
* `refusals_triggered`: count of refusal-taxonomy matches broken down by category.
* `json_report_path`: path to `logs/vally-test-author-<timestamp>.json`.
* `blockers`: items requiring user input (ambiguous safety-lint outcomes, missing routing target, schema-invalid corpus rows).
