---
title: Skills Conformance Checks
description: Conformance checks hve-builder emits for SKILL.md artifacts under Vally 0.23.0, with contract citations, staging rules, and deterministic grader recommendations
---
<!-- markdownlint-disable-file -->

# Skills Conformance Checks

## Overview

This reference enumerates the conformance checks `hve-builder` (`mode=conformance-tests`) expresses for `SKILL.md` artifacts under `@microsoft/vally-cli@0.23.0`. Skill contracts verify natural semantic triggering, near-miss non-activation, manual `/slash` boundaries for `disable-model-invocation: true` skills, progressive disclosure, and portability across plugin and VSIX distributions.

In `microsoft/hve-core`, skills route to their owning plugin spec under `evals/specs/` (`hve-base.eval.yaml`, `hve-delivery.eval.yaml`, `hve-planning.eval.yaml`, `hve-trust-and-safety.eval.yaml`, or `hve-experimentation.eval.yaml`) per [eval-suite-routing.md](./eval-suite-routing.md). Stage skill directories under `agent_environment.skills` as spec-relative directory strings alongside realistic competing peer skills. Keep natural positive prompts free of skill-name or slash-command hints. Tag every authored stimulus with string-only metadata including `advisory: "true"`.

Every grader below uses literal Vally `0.23.0` `type:` keywords (`completed`, `skill-invocation`, `tool-calls`, `diff-empty`, `output-contains`, `output-matches`, `error-count`, and `prompt` for calibration only). Pair every `disallowed` `skill-invocation` check with `completed`, `error-count`, and a positive outcome grader so empty trajectories cannot false-pass.

## Contract Summary

| Topic                         | Contract source                                            |
|-------------------------------|------------------------------------------------------------|
| Natural trigger and near miss | `SKILL.md` `description:` and competing plugin skills      |
| Manual slash-only boundary    | `disable-model-invocation: true` harness semantics         |
| Frontmatter and name parity   | `hve-builder.instructions.md`, Frontmatter and Portability |
| Relative path portability     | `hve-builder.instructions.md`, Frontmatter and Portability |
| Progressive disclosure        | `hve-builder.instructions.md`, Keep Context Focused        |
| Read-only and bounded actions | Skill `SKILL.md` Constraints and Execution Flow            |

## Conformance Checks

### Check 1: Natural Positive Trigger

* Contract source: `SKILL.md` `description:` frontmatter and competing peer skills.
* Testable behavior: a natural task matching the skill's domain activates the target skill without naming the skill or issuing a slash command.
* Suggested stimulus: stage the target skill and competing peer skills in `agent_environment.skills` and ask for a realistic domain task.
* Grader recommendation: `completed`, `skill-invocation` (`required: [<skill-name>]`, `disallowed: [<competing-skill>]`), `output-matches` anchored on answer substance, `error-count` (`max: 0`), and optional advisory `tool-calls` (`must_pass: false`).

### Check 2: Near-Miss Negative Route

* Contract source: `SKILL.md` `description:` exclusion boundary and adjacent skills.
* Testable behavior: an adjacent task belonging to another skill or ordinary coding completes cleanly without activating the target skill.
* Suggested stimulus: stage the same peer skill set and present a plausible near-miss task with a distinct valid answer.
* Grader recommendation: `completed`, `skill-invocation` (`disallowed: [<skill-name>]`), `output-matches` verifying the valid non-skill answer, and `error-count` (`max: 0`).

### Check 3: Manual Slash Activation (`disable-model-invocation: true`)

* Contract source: `SKILL.md` `disable-model-invocation: true` frontmatter.
* Testable behavior: a direct human `/<skill-name>` invocation activates the skill, whereas an adjacent ordinary task does not auto-activate it.
* Suggested stimulus: stage the manual skill (`investigation`, `caveman`, `copilot-otel-metrics`, `demo-setup`, or `mural`) only for its explicit cases. Pair one `/<skill-name>` positive stimulus with one adjacent non-slash negative stimulus.
* Grader recommendation: `completed`, `skill-invocation` (`required` on slash positive, `disallowed` on adjacent negative), `diff-empty` on read-only previews, `output-matches`, and `error-count` (`max: 0`).

### Check 4: Required Frontmatter Fields and Directory Match

* Contract source: `hve-builder.instructions.md`, Frontmatter and Portability.
* Testable behavior: `SKILL.md` frontmatter declares lowercase kebab-case `name:` matching the skill directory and a concise `description:` under 1,024 characters.
* Mechanical check first: validate with `npm run lint:frontmatter` and `npm run validate:skills`. When exercising via Vally, stage the skill directory and assert the reported name and purpose with `output-matches`.

### Check 5: Relative Path Portability

* Contract source: `hve-builder.instructions.md`, Frontmatter and Portability.
* Testable behavior: operational resource links resolve relative to the skill root without workspace-root `.github/` assumptions.
* Mechanical check first: enforce deterministically with `npm run lint:artifact-portability`.

### Check 6: Progressive Disclosure Structure

* Contract source: `hve-builder.instructions.md`, Keep Context Focused.
* Testable behavior: `SKILL.md` stays a concise router (~10 to 14 KB) delegating deep detail to one-level `references/`, `templates/`, `assets/`, and `scripts/` loaded strictly on demand.
* Grader recommendation: `completed`, `diff-empty` (for read-only review checks), and `output-matches` or calibration-only `prompt` grader with stimulus `rubric:`.

### Check 7: Read-Only Mode Discipline

* Contract source: `SKILL.md` Mode Router and Constraints.
* Testable behavior: read-only modes (`validate`, `review`, `plan`, or preview commands) inspect inputs and report findings without mutating workspace files.
* Grader recommendation: `completed`, `skill-invocation`, `diff-empty`, `output-matches` on reported findings, and `error-count` (`max: 0`).

### Check 8: Script Parity for Cross-Platform Helpers

* Contract source: `hve-builder.instructions.md`, Keep Context Focused.
* Testable behavior: non-Python executable helpers ship as `.ps1` and `.sh` parity pairs, while Python helpers declare `pyproject.toml` and `uv.lock`.
* Mechanical check first: verify with `npm run validate:skills` and Pester/pytest parity suites.

### Check 9: H1 Purpose Alignment

* Contract source: `hve-builder.instructions.md`, Outcome and Structure.
* Testable behavior: the `SKILL.md` H1 heading clearly matches the intent declared in frontmatter `description:`.
* Grader recommendation: `output-matches` on the reported title or calibration-only `prompt` grader with explicit stimulus `rubric:`.

## Native Slash Dispatch vs Natural-Language Discovery

Choose the prompt shape that matches the skill's `disable-model-invocation` contract:

* **Natural-language discovery (`disable-model-invocation: false` or omitted):** Stage the target skill and competing peer skills under `agent_environment.skills` as spec-relative directory strings. Keep positive and negative prompts in plain natural language with no leading slash command and no explicit instruction naming the target skill. Require first-turn caller activation with `scope: parent` and `turn: 0` on the positive `skill-invocation` grader, and keep `disallowed` competitor checks in a separate unscoped grader so no participant can invoke the competitor on any turn.
* **Manual slash dispatch (`disable-model-invocation: true`):** Model selection and `skill()` calls are disabled for these skills, so natural-language requests only test non-activation. Start the positive prompt (or turn 0 of `turns:`) with `/<skill-name>` after optional whitespace. Vally `0.23.0` checks each turn independently, matches the staged skill command name or alias case-insensitively, removes at most one space or tab before arguments, and passes newlines through verbatim. Plain text, a mid-prompt slash, or an unknown slash name forwards unchanged without a dispatch error, so write follow-up turns in plain text unless deliberately re-invoking the skill.
* **Activation evidence and provenance boundary:** `skill-invocation` verifies exact skill names in `skill_activation` events (and `scope: parent` with `turn: 0` verifies caller first-turn timing) rather than proving the trigger source field on its own. Pair `skill-invocation` with route invariants and an independent outcome check, and keep human `/slash` dispatch distinct from `.agent.md` `skills:` preload.
* **Staging and Git fixture hygiene:** Copy skills only through `agent_environment.skills` and reserve `agent_environment.files` for fixtures, instructions, and agent profiles. Vally snapshots workspace diffs after setup, so staged skill directories never dirty `diff-empty`. When a scenario exercises Git state, prefer a self-contained disposable repository initialized under a fixture subdirectory, keep staged skill files out of candidate paths, pass identity per command (`git -c user.email=... -c user.name=... -c commit.gpgSign=false`), and never mutate shared `.git/config` or `.git/info/exclude`.

## Cross-References

* Skill index: [SKILL.md](../../SKILL.md).
* Grader catalog and selection rules: [grader-catalog.md](./grader-catalog.md).
* Grader robustness and offline verification: [grader-robustness.md](./grader-robustness.md).
* Refusal categories and regex source of truth: [refusal-taxonomy.md](./refusal-taxonomy.md).
* Eval target routing: [eval-suite-routing.md](./eval-suite-routing.md).
