---
description: 'Dispatch contracts for rpi-research and default fresh-context HVE Builder Reviewer subagent execution with explicit model, reasoning_effort, and context_tier selection.'
---
<!-- markdownlint-disable-file -->
# HVE Builder Stage Dispatch

Use this reference when dispatching isolated work from `hve-builder`. Every dispatch defines inputs, read/write boundaries, return shape, and explicit subagent model parameters.

## Explicit Subagent Parameters

Whenever dispatching `HVE Builder Reviewer` or any other subagent, explicitly pass `model`, `reasoning_effort`, and `context_tier` selected from the live models exposed by the subagent tool, defaulting to the latest models in the calling model's family matched to task scope (see [artifact-types.md](artifact-types.md)):

* **Targeted closure / routine review:** same-family fast / lower-reasoning model (`reasoning_effort: "medium"`, `context_tier: "default"`).
* **Full architecture or decision-rule review:** same-family standard / higher-reasoning model (`reasoning_effort: "high"`, `context_tier: "default"` or `"long_context"` for large multi-file diffs).
* **Large cross-cutting architecture review:** same-family highest-capability model when available (`reasoning_effort: "high"` or `"xhigh"`, `context_tier: "long_context"`).

User and repository instructions always override these defaults.

## `rpi-research` Bridge

Use `rpi-research` only for open-ended workspace exploration or decision-critical internal/external research. Keep bounded reads of known targets and supplied references inline.

Pass a concise brief with topic, purpose, scope, non-goals, criteria, constraints, known context, and evidence root. Consume the primary artifact path, status, key findings, and gaps. If required `rpi-research` is unavailable, resolve to `Deferred` with the exact rerun condition rather than improvising an ungrounded substitute.

## `HVE Builder Reviewer` Dispatch (Default Review Pass)

Dispatch `HVE Builder Reviewer` in fresh context by default once the complete, mechanically valid candidate exists on disk (fall back to inline self-review only when subagent dispatch is unavailable or the change is a trivial single-line edit).

Provide:

* Target paths, stated purpose, and `git diff` (for edits)
* Caller requirements, acceptance criteria, and pre-edit baseline (for maintenance)
* Paths to `requirements-catalog.md`, `review-rubric.md`, and applicable repository instructions
* Read-only boundary and explicit ignore list
* Review shape: full review or targeted closure of named finding IDs

Omit author reasoning and prior conclusions so the reviewer evaluates canonical disk artifacts independently. The reviewer never edits files, inspects `tools:`, or writes evidence. The parent verifies each returned finding at its cited location, applies accepted fixes, and writes the review record.

For targeted closure, pass only the original finding IDs, corrected targets, and acceptance evidence without widening into another full review.
