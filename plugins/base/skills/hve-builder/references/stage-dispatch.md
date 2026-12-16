---
description: 'Dispatch contracts for the rpi research phase bridge and default fresh-context review subagent execution with explicit model, reasoning_effort, and context_tier selection.'
---
<!-- markdownlint-disable-file -->
# HVE Builder Stage Dispatch

Use this reference when dispatching isolated work from `hve-builder`. Every dispatch defines inputs, read/write boundaries, return shape, and explicit subagent model parameters.

## Explicit Subagent Parameters

Pass explicit `model`, `reasoning_effort`, and `context_tier` selected from the live subagent tool options on every subagent dispatch, following the same-family routing rule in [requirements-catalog.md](requirements-catalog.md) (Section 5) and [artifact-types.md](artifact-types.md). Never hardcode model tables.

## `rpi` Research Phase Bridge

Use the `rpi` skill's research phase only for open-ended workspace exploration or decision-critical internal/external research. Keep bounded reads of known targets and supplied references inline.

Pass a concise brief with topic, purpose, scope, non-goals, criteria, constraints, known context, and evidence root. Consume the primary artifact path, status, key findings, and gaps. If required research is unavailable, resolve to `Deferred` with the exact rerun condition rather than improvising an ungrounded substitute.

## Fresh-Context Review Dispatch (Default Review Pass)

Dispatch a read-only `general-purpose` subagent directly once the complete, mechanically valid candidate exists on disk (fall back to inline self-review only when subagent dispatch is unavailable). No dedicated `.agent.md` reviewer file is needed because the running parent supplies the review instructions and file paths directly.

Provide in the dispatch prompt:

* Target paths, stated purpose, and `git diff` (for edits)
* Caller requirements, acceptance criteria, and pre-edit baseline (for maintenance)
* Paths to `requirements-catalog.md`, `review-rubric.md`, and applicable repository instructions
* Read-only boundary (never create, edit, move, or delete files), opaque `tools:` rule, and explicit ignore list
* Review shape: full review (severity-graded suggestions with dimension, severity, required/advisory disposition, location, violation, and smallest resolving change plus advisory `Pass`/`Revise`/`Blocked` verdict) or targeted closure of named finding IDs

Omit author reasoning and prior conclusions so the reviewer evaluates canonical disk artifacts independently. The review subagent never edits files, inspects `tools:`, or writes evidence. The parent verifies each returned finding at its cited location. In authorized writing modes (`create`, `improve`, `refactor`, `replace`), the parent applies accepted fixes in one batch and writes the review record. In read-only `review` and `validate` modes, the parent returns verified findings and evidence without editing any files.

For targeted closure, pass only the original finding IDs, corrected targets, and acceptance evidence without widening into another full review.
