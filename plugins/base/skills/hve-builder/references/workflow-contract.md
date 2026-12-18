---
description: 'Composable modes, fresh-context review default, parent-owned convergence, and outcome precedence for hve-builder.'
---
<!-- markdownlint-disable-file -->
# HVE Builder Workflow Contract

Control-flow authority for `hve-builder` runs. [requirements-catalog.md](requirements-catalog.md) defines artifact quality; this contract governs write authority, fresh-context review, convergence, and outcomes.

## Mode Composition

Modes are composable activities. Default to `create`, `improve`, and `refactor` together unless caller direction or intent narrows scope. Apply only the activities needed for the request.

* **Create:** add missing artifacts inside the approved boundary when no existing owner fits (prefer extending an existing domain skill under the consolidated `<30`-skill architecture before adding a new skill).
* **Improve:** fix defects or extend behavior after capturing the pre-edit baseline.
* **Refactor:** simplify structure or placement while preserving behavior outside explicitly requested changes.
* **Replace:** swap architectures or retire artifacts only within an approved replacement boundary (not part of the inferred default).
* **Review:** assess instruction quality against the catalog and rubric. Read-only alone; never grants write authority.
* **Validate:** run targeted mechanical checks. Alone, does not edit source or run qualitative review.
* **Conformance-tests:** author append-only Vally conformance test stimuli (`from-artifact` or `corpus-import`) following `references/vally/overview.md` and `references/vally/author-workflow.md` with safety-lint refusal enforcement and SHA-256 dedupe.

Honor narrower intent: `refactor only` preserves behavior; `review only`, `validate only`, and questions never edit source. Explicit no-edit boundaries always override inferred mutation modes.

## Lifecycle

1. **Scope and baseline:** Resolve targets, modes, requirements, write boundaries, and evidence root. For existing targets in mutating modes, capture current purpose, triggers, outputs, and non-tool capability surface (`skills`, `hooks`, etc.) before editing. Treat `tools:` as opaque.
2. **Research only when needed:** Keep bounded reads of known targets and supplied references inline. Invoke the `rpi` skill's research phase via [stage-dispatch.md](stage-dispatch.md) only for open-ended workspace exploration or decision-critical gaps (`Deferred` if required research is unavailable).
3. **Author:** Apply complete, coherent edits directly within the approved boundary.
4. **Validate:** Run fast, targeted non-mutating local checks covering changed files (never heavy full-repo suites by habit). Close in-scope mechanical findings before review.
5. **Fresh-context review (default):** Dispatch a read-only `general-purpose` subagent via [stage-dispatch.md](stage-dispatch.md) against the canonical disk files and `git diff`, explicitly selecting `model`, `reasoning_effort`, and `context_tier` from live tool options for the calling model family. Self-review inline only when subagent dispatch is unavailable.
6. **Parent-owned verification & convergence:** The parent reads every cited location, verifies each finding on its own reasoning, applies accepted required corrections in one batch, and runs targeted closure plus affected checks.

## Parent-Owned Convergence

* Gather the full finding set before editing and apply compatible in-scope corrections as one coherent batch.
* Always review the complete current candidate delta rather than skipping review as minor when the final repair is only a typo, especially when the task changed a decision rule, authority boundary, or safety behavior.
* Prefer targeted re-review of corrected finding IDs over repeating a full review; refresh broader review only when architecture, capability, or scope boundaries changed.
* Continue only while required findings remain and evidence shows a concrete path to progress. Stop immediately with unresolved findings and the smallest next action on no-progress signals (repeated same-cause defects with no new evidence-backed approach, or oscillating edits); never retry unchanged.
* When a required check or stage is unavailable and its prerequisite is still missing, resolve to `Deferred` rather than editing source or claiming a pass.
* Advisory or optional wording suggestions never block `Pass` or trigger another cycle. A read-only review always returns findings without editing source, even when it demonstrates a required source correction.

## Outcome Precedence

Resolve to the first matching condition against the current candidate:

1. **Blocked:** target identity, scope, safety, or decision-critical evidence cannot be resolved.
2. **Deferred:** a required stage (such as `rpi` research or a required check) is unavailable; name the exact rerun condition.
3. **Revise:** required review corrections remain, validation fails, or an acceptance criterion is unmet.
4. **Pass:** every required check and review gate passes and acceptance criteria are met.

## Evidence

Default evidence path: `.copilot-tracking/hve-builder/{{YYYY-MM-DD}}/`. Record targets, candidate revision, review verdict, finding dispositions (including rejected findings and rationale), targeted checks run, and stop reason. Use plain-text workspace-relative paths inside tracking files and Markdown links in user-facing responses. Preserve human-review checkboxes unchecked.
