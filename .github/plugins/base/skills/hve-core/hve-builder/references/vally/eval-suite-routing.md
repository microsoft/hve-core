---
description: Target routing rules and availability status for hve-builder conformance-tests stimulus blocks across external consumer eval suites and retired in-repo hve-core suites
---

# Eval Suite Routing

This reference documents how `hve-builder` (`mode=conformance-tests`) resolves target Vally eval suite files based on the artifact kind and repository context. Every stimulus emitted MUST be tagged `tags.advisory: true` so failures surface in summaries without blocking the build.

## In-Repo Status (`microsoft/hve-core`)

> [!IMPORTANT]
> In-repo `hve-core` eval-suite authoring is **unavailable** until the lean PR 4 Vally (`>=0.23.0`) rebuild lands. The legacy `evals/behavior-conformance/`, `evals/agent-behavior/`, and `evals/skill-quality/` trees were retired during repository consolidation. Do **not** recreate or write to those deleted paths inside `microsoft/hve-core`; return `Deferred` when asked to author in-repo `hve-core` eval suites.

## External and Consumer Repositories

Authoring into an external or consumer repository's eval suite remains supported when the caller explicitly specifies a target directory or eval file (`target=<path>`). Local safety-lint scripts (`scripts/vally/Lint-VallyTestSafety.ps1`), stimulus helpers (`scripts/vally/New-Stimulus.ps1` / `new-stimulus.sh`), corpus import (`scripts/vally/import_corpus.py`), and YAML/CSV/XLSX templates under `assets/` remain supported for consumer repositories.

| Kind           | Consumer Target Convention (under caller-specified `target=` root) | Notes                                                                      |
|----------------|--------------------------------------------------------------------|----------------------------------------------------------------------------|
| `skill`        | `<target>/skills/<skill-slug>.eval.yaml` (or caller-named file)    | One stimulus block per check from `references/vally/skills.md`.            |
| `instructions` | `<target>/instructions.eval.yaml` (or caller-named file)           | One stimulus block per check from `references/vally/instructions.md`.      |
| `agent`        | `<target>/agents/<slug>.yml` (or caller-named file)                | Slug = agent filename minus `.agent.md`; see `references/vally/agents.md`. |
| `prompt`       | `<target>/prompts.eval.yaml` (or caller-named file)                | One stimulus block per check from `references/vally/prompts.md`.           |

## Append-Only and Deduplication Rules

* Never modify or reorder existing stimulus blocks; append novel entries to the target file's `stimuli:` array.
* Enforce SHA-256 deduplication over normalized prompt text (Unicode NFC, lowercase, whitespace collapse) via `scripts/vally/`.
* Every emitted stimulus MUST set `tags.advisory: true`. Graduation from advisory to authoritative is a separate repository-level decision and is never performed by `hve-builder`.
* If neither an explicit consumer `target=` nor a supported rebuilt in-repo suite exists, stop cleanly with `Deferred` and report the missing target rather than inventing a path.
