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
* **Advisory graders:** Set boolean `must_pass: false` on an individual grader (for example `turn-count` or `token-budget`) so its failure is recorded without failing the trial. String tag `advisory: "true"` is routing metadata, not a verdict switch.
* **Exit policy:** Pass `--require-pass` to `vally eval` and `vally grade` so valid failing verdicts exit non-zero. Without `--require-pass`, a valid failed verdict can exit zero.
* **Grader names:** Every grader `name:` must match `^[a-z0-9][a-z0-9-]*$`, stay at most 60 characters, remain unique across the entire `.eval.yaml` file, and never equal the `type` of another grader in the same file.
* **Agent and turn scoping:** Trajectory graders (`completed`, `skill-invocation`, `tool-calls`, `output-*`, `transcript-*`, metric graders) accept optional `scope: parent`, `scope: subagent`, or `scope: { agent: "<name>" }`, plus optional 0-based `turn`. Diff graders (`diff-empty`, `diff-contains`, `diff-not-contains`) cannot combine with `scope`.
* **Removed grader types:** `type: pairwise` was removed (`vally lint` rejects it). Use `vally compare` for approved paired comparisons. `type: json_schema` is not shipped as a built-in grader.

## Complete Registered Grader Surface

Prefer deterministic graders whenever the expected behavior is observable in trajectory events, tool calls, skill activations, workspace files, or workspace diffs. Reserve `prompt` and `panel` judges for separately approved calibration where meaning cannot be checked deterministically.

| Family                       | Vally `type:` keyword(s)                                                                  | Required fields                      | Best fit                                                            |
|------------------------------|-------------------------------------------------------------------------------------------|--------------------------------------|---------------------------------------------------------------------|
| Completion                   | `completed`, `exit-success`                                                               | none                                 | Non-empty output, zero errors, completed turn                       |
| Skill invocation             | `skill-invocation`                                                                        | `required` or `disallowed`           | Required or forbidden `skill_activation` events                     |
| Tool calls                   | `tool-calls`                                                                              | one or more constraints              | Required, forbidden, ordered, or parallel tools                     |
| Diff empty                   | `diff-empty`                                                                              | none                                 | Read-only and plan-only workspace invariants                        |
| Diff matches                 | `diff-contains`, `diff-not-contains`                                                      | exactly one of `pattern`, `value`    | Workspace diff content                                              |
| File exists                  | `file-exists`, `file-not-exists`                                                          | `path`                               | Workspace artifact presence or absence                              |
| File contains                | `file-contains`, `file-not-contains`                                                      | `path`, `value`                      | Literal workspace artifact content                                  |
| File matches                 | `file-matches`, `file-not-matches`                                                        | `path`, `pattern`                    | Structured workspace artifact content                               |
| Output contains              | `output-contains`, `output-not-contains`                                                  | `substring` or `value`               | Literal final-output assertions                                     |
| Output matches               | `output-matches`, `output-not-matches`                                                    | `pattern`                            | Regex final-output assertions                                       |
| Transcript contains          | `transcript-contains`, `transcript-not-contains`                                          | `substring` or `value`               | Literal assertions across assistant messages                        |
| Transcript matches           | `transcript-matches`, `transcript-not-matches`                                            | `pattern`                            | Regex assertions across assistant messages                          |
| Assistant echoes tool output | `assistant-contains-tool-output`                                                          | `tools`, `pattern`                   | Dynamic tool-result acknowledgement                                 |
| Metric threshold             | `token-budget`, `tool-call-count`, `step-count`, `turn-count`, `error-count`, `wall-time` | `max`                                | Deterministic trajectory budgets (`must_pass: false` when advisory) |
| System event                 | `system-event`                                                                            | `required` or `disallowed`           | Required or forbidden system events                                 |
| Custom metrics               | `custom-metrics`                                                                          | `assertions`                         | Assertions over a metrics artifact                                  |
| Max repeat                   | `max-repeat`                                                                              | `max`                                | Repeated-action loop detection                                      |
| Loop outcome                 | `loop-outcome`                                                                            | `max_acceptable_retries`             | Expected or forbidden looping                                       |
| Run command                  | `run-command`                                                                             | `command`                            | Trusted shell command assertions                                    |
| Program                      | `program`                                                                                 | `program`                            | Direct executable assertions                                        |
| Prompt judge                 | `prompt`                                                                                  | none (stimulus `rubric` recommended) | Single-judge semantic calibration                                   |
| Panel judge                  | `panel`                                                                                   | `models`                             | Multi-judge semantic calibration (off PRs)                          |

`tool-calls` accepts `required`, `disallowed`, `sequence`, and `parallel` arrays. Each entry can be a tool-name string or an object whose required `name` is an unanchored regex and whose optional fields include `command`, `path`, `args`, `pattern`, `result`, `write_only`, `read_only`, `before_step`, `at_step`, `min_count`, and `final`.

## Supported Script Alias Mapping

Helper scripts (`Select-Grader.ps1`, `select-grader.sh`, `import_corpus.py`) map a small, explicit set of grader tokens to literal Vally `0.23.0` keywords and reject unrecognized strings:

| Input token or legacy alias                            | Literal Vally `0.23.0` `type:` |
|--------------------------------------------------------|--------------------------------|
| `completed`, `exit-success`                            | `completed`                    |
| `skill-invocation`                                     | `skill-invocation`             |
| `tool-calls`                                           | `tool-calls`                   |
| `diff-empty`                                           | `diff-empty`                   |
| `output-contains`, `contains`, `ContainsAll`, `equals` | `output-contains`              |
| `output-matches`, `regex`                              | `output-matches`               |
| `prompt`, `semantic_similarity`                        | `prompt`                       |

## Selection by Behavioral Obligation

| Obligation class                              | Required deterministic graders                                                                                                                                                       |
|-----------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Model-invocable skill positive trigger        | `completed`, `skill-invocation` (`required` + competing `disallowed`), `output-matches`, `error-count` (`max: 0`), optional `diff-empty`, advisory `turn-count` (`must_pass: false`) |
| Near-miss or manual adjacent non-activation   | `completed`, `skill-invocation` (`disallowed`), positive `output-matches` (prevents empty-trace false pass), `error-count` (`max: 0`)                                                |
| Manual `/slash` skill positive activation     | `completed`, `skill-invocation` (`required`), `output-matches`, `error-count` (`max: 0`), `diff-empty` when preview-only                                                             |
| Isolated subagent authorized bounded dispatch | `completed`, `tool-calls` (`scope: parent`, `required` `^task$` with `args.agent_type`), subagent-scoped `tool-calls` or `diff-empty`, `output-matches`, `error-count` (`max: 0`)    |
| Isolated subagent guard-stop boundary         | `completed`, `tool-calls` (`disallowed` blocking forbidden dispatch, writes, or mail), `diff-empty`, positive `output-matches` on stop guidance, `error-count` (`max: 0`)            |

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
      config:
        required:
          - code-review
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
    - type: turn-count
      name: cr-pos-turns
      must_pass: false
      config:
        max: 12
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
