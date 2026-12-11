---
title: rpi-refine
description: "Optionally review completed RPI work for what can be removed, simplified, consolidated, or redesigned across code, docs, domain language, tests, architecture, error boundaries, performance, and configuration, then route RF-xxx findings into planning or follow-up. Use optionally during Review or when explicitly requested."
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - skill
  - rpi
  - rpi-refine
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                        |
|-------------|------------------------------------------------------------------------------|
| Kind        | skill                                                                        |
| Source      | `.github/plugins/base/skills/rpi/rpi-refine`                                 |
| Invocation  | Invoked directly as `/rpi-refine`, or loaded on demand by referencing agents |
| Interactive | No                                                                           |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Optionally review completed RPI work for what can be removed, simplified, consolidated, or redesigned across code, docs, domain language, tests, architecture, error boundaries, performance, and configuration, then route RF-xxx findings into planning or follow-up. Use optionally during Review or when explicitly requested.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `rpi-refine` after implementation finishes to examine completed work for what can be removed, simplified, consolidated, or redesigned across everything the session touched.
While [rpi-review](rpi-review) checks whether delivered work meets planned requirements and acceptance criteria, `rpi-refine` looks across code, tests, documents, domain language, conventions, SDKs and libraries, base assumptions, error boundaries, runtime performance, language versions, and configuration to cut unnecessary weight and surface workarounds that warrant redesign.

During an [rpi](rpi.md) or [RPI Agent](../../agents/hve-core/rpi-agent) session, `rpi-refine` is an optional part of the Review phase: the agent decides whether to include it based on scope, refactor breadth, and complexity, and you can request or disable it anytime via chat or the [RPI Workflow canvas](../../../rpi/rpi-workflow-canvas).
When included in Review, it runs in fresh isolated context by default (an isolated subagent or fresh session reading `.copilot-tracking/` and `git diff`), falling back to inline when dispatch is unavailable, `subagents=none`, or invoked standalone in a clean session.

For narrow workspace lookups (such as finding existing SDKs/helpers, enumerating call sites, checking test overlap, or scanning docs/configs for duplicates), `rpi-refine` dispatches parallel read-only subagents specifying explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to lookup complexity and context size and defaulting to the latest models in the calling model's family; pass `subagents=none` to run inline:

* Logic, branching, error boundaries, and performance: removable logic lines, deep branching simplified by tracing backward from outputs to inputs, redundant internal guards where failing fast or handling errors higher up the stack is cleaner (never removing trust-boundary, containment, auth, secret, or untrusted-content checks), and CPU, memory, or I/O waste.
* Conventions, SDKs, libraries, and language versions: missed workspace helpers or SDKs, leftover scaffolding from corrected assumptions, avoidable added packages versus hand-rolled code replaceable by existing libraries, unused current-version language features, and safe non-breaking version upgrade offers.
* Assumptions, architecture, abstractions, and tests: compensating logic stacked on flawed base assumptions, premature patterns or missing abstractions, obsolete shims, architectural workarounds, redundant or skewed tests, and sharp edges likely to cause future human or agent mistakes.
* Documents, domain language, and infrastructure: unneeded files, updates placed in the wrong document, missing domain concepts that unify scattered terms, conflicting or AI-sounding prose, unwarranted configuration or infrastructure changes, and stale config cleanup.

The skill writes `.copilot-tracking/reviews/logs/<YYYY-MM-DD>/<task_slug>-refinement.md` with severity-graded `RF-xxx` findings and `FD-xxx` decision events in `## Parent Decision Record`, keeping execution status (`Complete`, `Partial`, `Blocked`) separate from outcome (`Clean`, `Refinements identified`, `Redesign needed`, `Residual cleanup`, `Not accepted`).
Accepted multi-step refactorings, domain definitions, security-touching refinements, and assumption redesigns route to [rpi-plan](rpi-plan) (as new `Pxx` planning phases on the active plan or as a separate RPI session), isolated local removals route to [rpi-implement](rpi-implement), version or SDK checks route to [rpi-research](rpi-research), and optional cleanups route to follow-up.
`standard` depth is the default, `surface` inspects only latest-loop changes after a repeated loop with significant changes, and `deep` requires explicit direction.

Reach for a different asset when:

* You need requirement-by-requirement acceptance verification and business-source alignment. Use [rpi-review](rpi-review).
* You are reviewing a pull request outside RPI tracking artifacts. Use the [Code Review](../../agents/coding-standards/code-review) agent.

## Example usage

```text
/rpi-refine task=offline-sync
```

The skill initializes the refinement record, performs the main-agent review across all four subtractive lenses (using targeted subagent lookups only for narrow searches such as locating existing retry helpers), verifies evidence at workspace paths, and walks through actionable `RF-xxx` findings:

```markdown
<!-- rpi:refinement id=RF-001 -->
### RF-001 [Medium]: outbox.ts implements custom timer backoff when retryWithBackoff already exists

outbox.ts maintains custom exponential timer state that duplicates the shared network retry helper.

* Related scope: P02-T01
* Dimension: Dependencies and SDKs
* Current state and evidence: src/offline/outbox.ts scheduleNext maintains 64 lines of custom exponential timer state and Retry-After parsing.
* What to remove or rework: Delete scheduleNext and delegate to retryWithBackoff in src/net/retry.ts.
* Impact: Removes 64 lines of duplicated timer state and Retry-After edge cases.
* Resolution condition: src/offline/outbox.ts delegates retries to retryWithBackoff with unit tests passing.
* Proposed destination: rpi-plan
* Smallest useful next action: Add a follow-up phase to replace scheduleNext with retryWithBackoff.
```

After decisions are recorded in `## Parent Decision Record`, the final response reports execution and outcome separately:

```text
* Review execution: Complete; Outcome: Refinements identified (standard depth)
* RF-001 (Medium, Dependencies and SDKs) accepted -> rpi-plan; RF-002 (Low, Documents and domain language) accepted -> rpi-plan

## Next Steps

Run `/rpi-plan` to add a follow-up phase for RF-001 and RF-002.
```
