---
description: Target routing rules for hve-builder conformance-tests stimulus blocks across in-repo hve-core Vally 0.23.0 specs and external consumer eval suites
---

# Eval Suite Routing

This reference documents how `hve-builder` (`mode=conformance-tests`) resolves target Vally `0.23.0` eval spec files based on artifact ownership, kind, and repository context. Every authored stimulus sets string tag `advisory: "true"` as routing metadata, and advisory graders set boolean `must_pass: false`.

## In-Repo Targets (`microsoft/hve-core`)

In `microsoft/hve-core`, the isolated `evals/` package pins `@microsoft/vally-cli@0.23.0` and owns seven native spec files under `evals/specs/`:

| Owning plugin or artifact class                                                      | Target Eval Spec                             |
|--------------------------------------------------------------------------------------|----------------------------------------------|
| `hve-base` skills                                                                    | `evals/specs/hve-base.eval.yaml`             |
| `hve-delivery` skills (catalog obligations)                                          | `evals/specs/hve-delivery.eval.yaml`         |
| `hve-planning` skills                                                                | `evals/specs/hve-planning.eval.yaml`         |
| `hve-trust-and-safety` skills                                                        | `evals/specs/hve-trust-and-safety.eval.yaml` |
| `hve-experimentation` skills                                                         | `evals/specs/hve-experimentation.eval.yaml`  |
| Guard-isolated `.agent.md` subagents                                                 | `evals/specs/isolated-subagents.eval.yaml`   |
| `investigation` behavioral, structured-decision, subagent-handoff, and MCP contracts | `evals/specs/investigation.eval.yaml`        |

Do not write to retired legacy paths (`evals/behavior-conformance/`, `evals/agent-behavior/`, `evals/skill-quality/`, `evals/baseline-equivalence/`, or `evals/script-validation/`). Keep repository-maintainer-only artifacts outside the shipped plugin denominator unless the caller specifies an explicit `target=`.

### Baseline Catalog Obligations vs. Additional Authored Cases

`evals/scripts/eval-contract-lib.mjs` (`npm --prefix evals run test:eval-contracts`) enforces a clear boundary between baseline catalog obligations and additional authored conformance cases:

* **Baseline catalog obligations (66 cases across the five plugin specs and `isolated-subagents.eval.yaml`, plus 18 contracts in `investigation.eval.yaml`):**
  * Each of the 21 model-invocable skills keeps exactly one `route: natural-positive` case and one `route: near-miss-negative` case (42 obligations).
  * Each of the 5 manual-only skills (`investigation`, `caveman`, `copilot-otel-metrics`, `demo-setup`, `mural`) keeps exactly one `route: slash-positive` case and one `route: adjacent-negative` case (10 obligations).
  * Each of the 7 guard-isolated `.agent.md` subagents keeps exactly one `route: authorized-dispatch` case and one `route: guard-stop` case with `agent_name` set to the exact frontmatter `name` (14 obligations).
  * `evals/specs/investigation.eval.yaml` carries the 18 behavioral, structured-decision, subagent-handoff, postmortem completion-gate, and local synthetic MCP contracts for `investigation`.
  * Do not duplicate any unique baseline route for an artifact.
* **Additional authored conformance cases (`category: behavior-conformance`):**
  * Appending new behavior checks to an in-repo spec under `evals/specs/` distinguishes them from baseline obligations via `category: behavior-conformance` (and optional `route: behavior-conformance`) instead of reusing a baseline route.
  * Every authored stimulus emitted by `scripts/vally/` carries `category: behavior-conformance`, `kind`, `target_artifact`, `advisory: "true"`, `prompt_sha256`, and `owner` (auto-derived from the owning plugin when not explicitly supplied).
  * Validate every in-repo append offline with both `npm --prefix evals run lint:eval-specs` (`vally lint --eval-spec <file> --strict`) and `npm --prefix evals run test:eval-contracts`.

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
