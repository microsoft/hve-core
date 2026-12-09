---
description: 'Dispatch contracts for rpi-research and default fresh-context review subagent execution with explicit model, reasoning_effort, and context_tier selection.'
---
<!-- markdownlint-disable-file -->
# HVE Builder Stage Dispatch

Use this reference when dispatching isolated work from `hve-builder`. Every dispatch defines inputs, read/write boundaries, return shape, and explicit subagent model parameters.

## Explicit Subagent Parameters

Whenever dispatching a review subagent or any other subagent, explicitly pass `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matching them to the review scope and defaulting to the latest models in the calling model's family (see [artifact-types.md](artifact-types.md)). User and repository instructions always override these defaults.

## `rpi-research` Bridge

Use `rpi-research` only for open-ended workspace exploration or decision-critical internal/external research. Keep bounded reads of known targets and supplied references inline.

Pass a concise brief with topic, purpose, scope, non-goals, criteria, constraints, known context, and evidence root. Consume the primary artifact path, status, key findings, and gaps. If required `rpi-research` is unavailable, resolve to `Deferred` with the exact rerun condition rather than improvising an ungrounded substitute.

## Fresh-Context Review Dispatch (Default Review Pass)

Dispatch a standard read-only fresh-context subagent directly once the complete, mechanically valid candidate exists on disk (fall back to inline self-review only when subagent dispatch is unavailable or the change is a trivial single-line edit). No dedicated `.agent.md` reviewer file is needed because the running parent supplies the review instructions and file paths directly.

Provide in the dispatch prompt:

* Target paths, stated purpose, and `git diff` (for edits)
* Caller requirements, acceptance criteria, and pre-edit baseline (for maintenance)
* Paths to `requirements-catalog.md`, `review-rubric.md`, and applicable repository instructions
* Read-only boundary (never create, edit, move, or delete files), opaque `tools:` rule, and explicit ignore list
* Review shape: full review (severity-graded suggestions with dimension, severity, required/advisory disposition, location, violation, and smallest resolving change plus advisory `Pass`/`Revise`/`Blocked` verdict) or targeted closure of named finding IDs

Omit author reasoning and prior conclusions so the reviewer evaluates canonical disk artifacts independently. The review subagent never edits files, inspects `tools:`, or writes evidence. The parent verifies each returned finding at its cited location, applies accepted fixes in one batch, and writes the review record.

For targeted closure, pass only the original finding IDs, corrected targets, and acceptance evidence without widening into another full review.
