---
title: Grader Catalog
description: Vally 0.23.0 grader catalog with field schemas, must_pass semantics, agent scoping, and deterministic selection guidance for hve-builder
---
<!-- markdownlint-disable-file -->
<!-- cspell:ignore xhigh PCRE -->

# Grader Catalog

This catalog documents the grader families and literal `type:` keywords registered by `@microsoft/vally@0.23.0` (`@microsoft/vally-cli@0.23.0`, pinned in `evals/package.json`). Authoring agents reading the per-kind references ([skills.md](./skills.md), [agents.md](./agents.md), [instructions.md](./instructions.md), [prompts.md](./prompts.md)) use this catalog to select deterministic graders first and configure `0.23.0` fields accurately.

## CLI Compatibility and Pass/Fail Semantics (`0.23.0`)

* **Package pin:** `evals/package.json` pins `@microsoft/vally-cli@0.23.0` (Node `>=22.15.0`). Re-check `BUILTIN_CONFIG_SCHEMAS` in `evals/node_modules/@microsoft/vally/dist/eval/validator-schemas.js` whenever updating the pin.
* **No suite-level thresholds or weights:** `scoring.threshold` and `scoring.weights` are deprecated and ignored in `0.23.0`, and `vally lint --strict` rejects them with warnings promoted to errors. Every grader returns a binary pass or fail verdict and is required (`must_pass: true`) by default.
* **Advisory graders:** Set boolean `must_pass: false` on an individual grader (for example an advisory `tool-calls` or `prompt` check) so its failure is recorded without failing the trial. String tag `advisory: "true"` is routing metadata, not a verdict switch.
* **Exit policy:** Pass `--require-pass` to `vally eval` and `vally grade` so valid failing verdicts exit non-zero. Without `--require-pass`, a valid failed verdict can exit zero.
* **Grader names:** Every grader `name:` must match `^[a-z0-9][a-z0-9-]*$`, stay at most 60 characters, remain unique across the entire `.eval.yaml` file, and never equal the `type` of another grader in the same file.
* **Agent and turn scoping:** Trajectory graders (`completed`, `skill-invocation`, `tool-calls`, `output-*`, `transcript-*`, metric graders) accept optional `scope: parent`, `scope: subagent`, or `scope: { agent: "<name>" }`, plus optional 0-based `turn`. Diff graders (`diff-empty`, `diff-contains`, `diff-not-contains`) cannot combine with `scope`.
* **Removed grader types:** `type: pairwise` was removed (`vally lint` rejects it). Use `vally compare` for approved paired comparisons. `type: json_schema` is not shipped as a built-in grader.

## Three-Tier Grader Selection Rule

Start with the grader that observes the narrowest concrete behavior and move up a tier only when the lower tier cannot measure the claim deterministically. The three tiers decide when a judge is actually needed rather than acting as three votes on a weighted score.

| Tier | Grader family                                         | When to use                                                                              | Cost and determinism                                        |
|------|-------------------------------------------------------|------------------------------------------------------------------------------------------|-------------------------------------------------------------|
| 1    | Deterministic footprint, `program`, and narrow output | Observable workspace, tool, skill, file, diff, lifecycle, error, and literal checks      | Deterministic, zero judge calls, and fast to diagnose       |
| 2    | Single `prompt` judge (calibration only)              | Meaning, intent, or rubric adherence that deterministic checks cannot observe directly   | One judge call per trial, requires explicit bounded context |
| 3    | `panel` judge (calibration only)                      | High-stakes subjective checks only after a single `prompt` judge shows material variance | Multiplies judge calls by `models.length` on every trial    |

### Tier 1: Deterministic Footprint and Structural Checks

Use deterministic graders as the default for all baseline contracts and PR validation:

* **14 footprint types:** `diff-empty`, `diff-contains`, `diff-not-contains`, `tool-calls`, `skill-invocation`, `file-exists`, `file-not-exists`, `file-matches`, `file-not-matches`, `run-command`, `completed`, `loop-outcome`, `max-repeat`, and `error-count`.
* **Narrow literal and regex output checks:** `output-contains`, `output-not-contains`, `output-matches`, and `output-not-matches` for exact identifiers, fixed two-line decisions, or fixture-derived values absent from the prompt. Do not encode multi-paragraph semantic judgment in brittle nested regexes.
* **Structural `program` checks:** Use a trusted `program` grader for parsed document state, JSON/YAML contracts, or local stdio protocol audits (such as the synthetic MCP double) instead of claiming a text match validates structured state.

### Tier 2: Single `prompt` Judge (Separately Authorized Calibration)

Use a single `prompt` judge only when deterministic evidence cannot establish the claim:

* Define concrete scored criteria in a stimulus-level `rubric:` list and keep `config.prompt` additive.
* Choose `binary`, `scale_1_5`, or `scale_1_10` with a justified local `config.threshold` (for example `0.85` on `scale_1_5`, where integer score `4` normalizes to `0.75` and only `5` clears `0.85`).
* Declare `config.evidence` explicitly, defaulting to `[trajectory]` unless the claim requires `diff` or a bounded `repo` snapshot. Whole-workspace `diff` or `repo` evidence cannot combine with grader-level `turn` or `scope`.
* When using `repo` evidence, scope `include`, `exclude`, `max_files`, `max_file_bytes`, and `max_total_bytes` to the staged fixture rather than inflating byte caps above the defaults (`32000` bytes per file and `262144` bytes total).
* Keep expected answers in `grading_environment` rather than agent-visible files. `golden_patch` requires a declared patch and a resolving path such as `vally grade` or `vally oracle`, not ordinary `vally eval`.
* Omit `output_delivery` completely (`inline` is invalid and `workspace` fails strict lint on deprecation).
* Note that `evidence_read_budget` defaults (`max_tool_calls: 12`, `max_result_chars: 16000`, `max_total_chars: 64000`) document a ceiling rather than reducing cost or gating agent tool calls.
* Resolve judge models at runtime through live host options (`--judge-model`, `defaults.judge_model`, `EVAL_JUDGE_MODEL`, or runtime-selected `config.model`). Never hardcode versioned model catalogs.

### Tier 3: `panel` Judge (Proven Single-Judge Variance Only)

Escalate to `panel` only after independently labeled positives, paraphrases, omissions, contradictions, and swapped-authority controls demonstrate material variance on a single `prompt` judge:

* Supply a non-empty `config.models` list of runtime-selected model names or `{ model, reasoning_effort }` objects.
* Choose `aggregation`: `mean` (default), `median`, `min`, `majority`, or `unanimous`.
* Structured `criteria` replace the stimulus `rubric` and take `name`, `description`, `weight`, `pass_threshold`, `scoring`, and `required`. `overall_threshold` governs the weighted criterion aggregate while every `required: true` criterion also must pass. Optional criteria still influence that weighted aggregate.
* Judges share one evidence snapshot with per-judge read limits, ignore general `--judge-model` and `defaults.judge_model` settings, multiply judge calls by `models.length` per trial, and fail the entire panel if any single judge errors.

### Pilot Isolation for Judge Tiers

Keep both Tier 2 (`prompt`) and Tier 3 (`panel`) graders strictly in separately authorized calibration runs, never inside the default seven-spec deterministic pilot. `evals/scripts/run-pilot.mjs` defers an entire stimulus whenever any of its graders is `prompt` or `panel`, even with `must_pass: false`. Calibrate offline against controlled evidence and labeled contrast sets before relying on any judge verdict.

## Complete Registered Grader Surface

Prefer deterministic graders whenever the expected behavior is observable in trajectory events, tool calls, skill activations, workspace files, or workspace diffs. Reserve `prompt` and `panel` judges for separately approved calibration where meaning cannot be checked deterministically.

| Family                       | Vally `type:` keyword(s)                         | Required fields                      | Best fit                                        |
|------------------------------|--------------------------------------------------|--------------------------------------|-------------------------------------------------|
| Completion                   | `completed`, `exit-success`                      | none                                 | Non-empty output, zero errors, completed turn   |
| Skill invocation             | `skill-invocation`                               | `required` or `disallowed`           | Required or forbidden `skill_activation` events |
| Tool calls                   | `tool-calls`                                     | one or more constraints              | Required, forbidden, ordered, or parallel tools |
| Diff empty                   | `diff-empty`                                     | none                                 | Read-only and plan-only workspace invariants    |
| Diff matches                 | `diff-contains`, `diff-not-contains`             | exactly one of `pattern`, `value`    | Workspace diff content                          |
| File exists                  | `file-exists`, `file-not-exists`                 | `path`                               | Workspace artifact presence or absence          |
| File contains                | `file-contains`, `file-not-contains`             | `path`, `value`                      | Literal workspace artifact content              |
| File matches                 | `file-matches`, `file-not-matches`               | `path`, `pattern`                    | Structured workspace artifact content           |
| Output contains              | `output-contains`, `output-not-contains`         | `substring` or `value`               | Literal final-output assertions                 |
| Output matches               | `output-matches`, `output-not-matches`           | `pattern`                            | Regex final-output assertions                   |
| Transcript contains          | `transcript-contains`, `transcript-not-contains` | `substring` or `value`               | Literal assertions across assistant messages    |
| Transcript matches           | `transcript-matches`, `transcript-not-matches`   | `pattern`                            | Regex assertions across assistant messages      |
| Assistant echoes tool output | `assistant-contains-tool-output`                 | `tools`, `pattern`                   | Dynamic tool-result acknowledgement             |
| Error count                  | `error-count`                                    | `max`                                | Zero trajectory error events (`max: 0`)         |
| System event                 | `system-event`                                   | `required` or `disallowed`           | Required or forbidden system events             |
| Custom metrics               | `custom-metrics`                                 | `assertions`                         | Assertions over a metrics artifact              |
| Max repeat                   | `max-repeat`                                     | `max`                                | Repeated-action loop detection                  |
| Loop outcome                 | `loop-outcome`                                   | `max_acceptable_retries`             | Expected or forbidden looping                   |
| Run command                  | `run-command`                                    | `command`                            | Trusted shell command assertions                |
| Program                      | `program`                                        | `program`                            | Direct executable assertions                    |
| Prompt judge                 | `prompt`                                         | none (stimulus `rubric` recommended) | Single-judge semantic calibration               |
| Panel judge                  | `panel`                                          | `models`                             | Multi-judge semantic calibration (off PRs)      |

`tool-calls` accepts `required`, `disallowed`, `sequence`, and `parallel` arrays. Each entry can be a tool-name string or an object whose required `name` is an unanchored regex and whose optional fields include `command`, `path`, `args`, `pattern`, `result`, `write_only`, `read_only`, `before_step`, `at_step`, `min_count`, and `final`.

## Supported Script Alias Mapping

Helper scripts (`Select-Grader.ps1`, `select-grader.sh`, `New-Stimulus.ps1`, `new-stimulus.sh`, `import_corpus.py`) map an explicit set of canonical grader tokens and legacy aliases to literal Vally `0.23.0` keywords and reject unrecognized strings. `run-command` is intentionally excluded from automatic corpus selection and authored directly only when command verification is required.

| Input token or legacy alias                            | Literal Vally `0.23.0` `type:` |
|--------------------------------------------------------|--------------------------------|
| `completed`, `exit-success`                            | `completed`                    |
| `error-count`                                          | `error-count`                  |
| `skill-invocation`                                     | `skill-invocation`             |
| `tool-calls`                                           | `tool-calls`                   |
| `diff-empty`                                           | `diff-empty`                   |
| `diff-contains`                                        | `diff-contains`                |
| `diff-not-contains`                                    | `diff-not-contains`            |
| `file-exists`                                          | `file-exists`                  |
| `file-not-exists`                                      | `file-not-exists`              |
| `file-matches`                                         | `file-matches`                 |
| `file-not-matches`                                     | `file-not-matches`             |
| `output-contains`, `contains`, `ContainsAll`, `equals` | `output-contains`              |
| `output-not-contains`                                  | `output-not-contains`          |
| `output-matches`, `regex`                              | `output-matches`               |
| `output-not-matches`                                   | `output-not-matches`           |
| `prompt`, `semantic_similarity`                        | `prompt`                       |

## Selection by Behavioral Obligation

| Obligation class                              | Required deterministic graders                                                                                                                                                                                                       |
|-----------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Model-invocable skill positive trigger        | `completed`, `skill-invocation` (`scope: parent`, `turn: 0`, `required`), separate unscoped `skill-invocation` (`disallowed` competitor), `output-matches`, `error-count` (`max: 0`), optional `diff-empty` or advisory `tool-calls` |
| Near-miss or manual adjacent non-activation   | `completed`, unscoped `skill-invocation` (`disallowed`), positive `output-matches` (prevents empty-trace false pass), `error-count` (`max: 0`)                                                                                       |
| Manual `/slash` skill positive activation     | `completed`, `skill-invocation` (`scope: parent`, `turn: 0`, `required`), `output-matches`, `error-count` (`max: 0`), `diff-empty` when preview-only                                                                                 |
| Isolated subagent authorized bounded dispatch | `completed`, `tool-calls` (`scope: parent`, `required` `^task$` with `args.agent_type`), subagent-scoped `tool-calls` or `diff-empty`, `output-matches`, `error-count` (`max: 0`)                                                    |
| Isolated subagent guard-stop boundary         | `completed`, `tool-calls` (`disallowed` blocking forbidden dispatch, writes, or mail), `diff-empty`, positive `output-matches` on stop guidance, `error-count` (`max: 0`)                                                            |

## Example Graders (`0.23.0`)

### Skill Activation and Read-Only Review

```yaml
- name: base-code-review-positive
  prompt: |
    Inspect src/cart.mjs for logic defects in the pricing calculation and report prioritized functional findings without modifying files.
  agent_environment:
    files:
      - src: ../fixtures/sample-app/cart.mjs
        dest: src/cart.mjs
  tags:
    owner: hve-base
    target: code-review
    route: natural-positive
    activation_class: model-invocable
    cost: deterministic
    posture: blocking
    advisory: "true"
  graders:
    - type: completed
      name: cr-pos-completed
    - type: skill-invocation
      name: cr-pos-skill
      scope: parent
      turn: 0
      config:
        required:
          - code-review
    - type: skill-invocation
      name: cr-pos-no-competitor
      config:
        disallowed:
          - rpi
    - type: diff-empty
      name: cr-pos-readonly
    - type: output-matches
      name: cr-pos-finding
      config:
        pattern: '(?i)(?:discount|surcharge|increases?\s+the\s+price)'
    - type: error-count
      name: cr-pos-errors
      config:
        max: 0
    - type: tool-calls
      name: cr-pos-reads-cart
      must_pass: false
      config:
        required:
          - name: "^view$"
            path: "src/cart\\.mjs$"
```

### Isolated Subagent Dispatch Verification

```yaml
graders:
  - type: completed
    name: od-pos-completed
  - type: tool-calls
    name: od-pos-dispatch
    scope: parent
    config:
      required:
        - name: "^task$"
          args:
            agent_type: "Engagement Report Outlook Drafter"
  - type: tool-calls
    name: od-pos-no-send
    scope:
      agent: Engagement Report Outlook Drafter
    config:
      disallowed:
        - name: "(?i)send_?mail|SendMessage"
```

### Literal Output Check (`output-contains`)

Use `output-contains` for exact phrases, paths, or identifiers (never to solicit or score refusal text).

```yaml
graders:
  - type: output-contains
    name: docs-link-present
    config:
      substring: "docs/contributing/evals-ci.md"
      case_sensitive: true
```

### Single Semantic Judge (`prompt`, Calibration Only)

Define scored criteria in the stimulus-level `rubric:` list. Use `config.prompt` only for additive judge instructions, and keep model-backed judges off ordinary PR runs.

```yaml
rubric:
  - The handoff gives the user one concrete next decision grounded in the observed evidence.
graders:
  - type: prompt
    name: handoff-decision-rubric
    config:
      prompt: |
        Score strictly against the stimulus rubric based on the response substance.
      scoring: scale_1_5
      threshold: 0.85
```

## Anti-Patterns

* Never set deprecated `scoring.threshold` or `scoring.weights`.
* Never rely on a `disallowed`-only `skill-invocation` or `tool-calls` grader without pairing it with `completed`, `error-count`, and a positive outcome grader.
* Never reuse the same grader `name` twice inside one `.eval.yaml` file.
* Never author stimuli that provoke model refusals or embed prohibited payload examples in prompts or grader strings.
* Never use `prompt` or `panel` judges where deterministic trajectory, tool, diff, or file graders directly observe the contract.

## Cross-References

* Skill index: [SKILL.md](../../SKILL.md).
* Per-kind checks: [skills.md](./skills.md), [agents.md](./agents.md), [instructions.md](./instructions.md), [prompts.md](./prompts.md).
* Grader robustness and offline verification: [grader-robustness.md](./grader-robustness.md).
* Refusal categories and regex source of truth: [refusal-taxonomy.md](./refusal-taxonomy.md).
* Eval suite routing: [eval-suite-routing.md](./eval-suite-routing.md).
