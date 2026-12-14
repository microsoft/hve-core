---
description: Target routing rules for hve-builder conformance-tests stimulus blocks across in-repo hve-core Vally 0.23.0 specs and external consumer eval suites
---

# Eval Suite Routing

This reference documents how `hve-builder` (`mode=conformance-tests`) resolves target Vally `0.23.0` eval spec files based on artifact ownership, kind, and repository context. Every authored stimulus sets string tag `advisory: "true"` as routing metadata, and advisory graders set boolean `must_pass: false`.

## In-Repo Targets (`microsoft/hve-core`)

In `microsoft/hve-core`, the isolated `evals/` package pins `@microsoft/vally-cli@0.23.0` and owns six native spec files under `evals/specs/`:

| Owning plugin or artifact class      | Target Eval Spec                             |
|--------------------------------------|----------------------------------------------|
| `hve-base` skills                    | `evals/specs/hve-base.eval.yaml`             |
| `hve-delivery` skills                | `evals/specs/hve-delivery.eval.yaml`         |
| `hve-planning` skills                | `evals/specs/hve-planning.eval.yaml`         |
| `hve-trust-and-safety` skills        | `evals/specs/hve-trust-and-safety.eval.yaml` |
| `hve-experimentation` skills         | `evals/specs/hve-experimentation.eval.yaml`  |
| Guard-isolated `.agent.md` subagents | `evals/specs/isolated-subagents.eval.yaml`   |

Do not write to retired legacy paths (`evals/behavior-conformance/`, `evals/agent-behavior/`, `evals/skill-quality/`, `evals/baseline-equivalence/`, or `evals/script-validation/`). Keep repository-maintainer-only artifacts outside the shipped plugin denominator unless the caller specifies an explicit `target=`.

## External and Consumer Repositories

Authoring into an external or consumer repository remains supported when the caller explicitly specifies a target directory or eval file (`target=<path>`). Local safety-lint scripts (`scripts/vally/Lint-VallyTestSafety.ps1`), stimulus helpers (`scripts/vally/New-Stimulus.ps1` and `new-stimulus.sh`), corpus import (`scripts/vally/import_corpus.py`), and YAML/CSV/XLSX templates under `assets/` resolve `agent_environment` source paths relative to the actual target spec depth rather than assuming `../../`.

| Kind           | Consumer Target Convention (under caller-specified `target=` root) | Notes                                                                       |
|----------------|--------------------------------------------------------------------|-----------------------------------------------------------------------------|
| `skill`        | `<target>/<plugin-or-skill-slug>.eval.yaml` (or caller-named file) | Stage skill directories as spec-relative strings under `skills:`.           |
| `agent`        | `<target>/isolated-subagents.eval.yaml` (or caller-named file)     | Stage `.agent.md` via `files:` and verify dispatch with `tool-calls`.       |
| `instructions` | `<target>/instructions.eval.yaml` (or caller-named file)           | Stage `.instructions.md` via `files:` with matching and non-matching paths. |
| `prompt`       | `<target>/prompts.eval.yaml` (or caller-named file)                | External hosts only. HVE Core ships entry points as user-invocable skills.  |

## Append-Only and Deduplication Rules

* Never modify or reorder existing stimulus blocks. Append novel entries to the target file's `stimuli:` array.
* Enforce SHA-256 deduplication over NFC-normalized, lowercased, whitespace-collapsed prompt text via `scripts/vally/`. Match both `# sha256:<hex>` comments and `prompt_sha256` string tags across PowerShell, Bash, and Python helpers.
* Keep every stimulus tag value a string (or array of strings), including `advisory: "true"`.
* Ensure every stimulus `name` and every grader `name` is unique within the target eval file and validate with `vally lint --eval-spec <file> --strict`.
* If outside `microsoft/hve-core` and no explicit `target=` is supplied, stop cleanly with `Deferred` and report the missing target rather than inventing a path.
