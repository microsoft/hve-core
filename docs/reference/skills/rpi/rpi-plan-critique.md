---
title: rpi-plan-critique
description: "Perform a read-only independent credibility critique of an RPI plan in fresh context without editing it and write a PC-xxx critique record. Use optionally on complex or multi-phase plans, when requested by the user or canvas, or to reconcile earlier critique findings."
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-10
ms.topic: reference
keywords:
  - skill
  - rpi
  - rpi-plan-critique
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                               |
|-------------|-------------------------------------------------------------------------------------|
| Kind        | skill                                                                               |
| Source      | `.github/plugins/base/skills/rpi/rpi-plan-critique`                                 |
| Invocation  | Invoked directly as `/rpi-plan-critique`, or loaded on demand by referencing agents |
| Interactive | No                                                                                  |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Perform a read-only independent credibility critique of an RPI plan in fresh context without editing it and write a PC-xxx critique record. Use optionally on complex or multi-phase plans, when requested by the user or canvas, or to reconcile earlier critique findings.
<!-- END AUTO-GENERATED: overview -->

## When to use it

`rpi-plan-critique` is the optional readiness check inside planning. [rpi-plan](rpi-plan) recommends and includes it for complex, multi-phase, or architectural plans (and skips it for small straightforward plans unless you request it via chat or canvas), writing its assigned artifact under `.copilot-tracking/reviews/plans/` without editing the plan. A run that produces no assessment has no verdict and never counts as a pass.

You can also invoke it directly for an independent, evidence-bounded read of an existing plan; it needs no planning parent. A `Pass`, `Revise`, or `Blocked` verdict is advisory: confirmed user direction outranks critique advice, and a `Revise` verdict means the planner revises the plan or asks for a decision.

By default, the critique isolates judgment from authorship by dispatching standard fresh-context read-only subagent(s) across the coverage, evidence, executability, and risk lenses (in parallel for multi-phase plans), specifying explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool matched to each lens's complexity and context size.
Set `effort=` to override reasoning effort, or `subagents=none` to run inline. The critique parent verifies every returned candidate at its cited location before assigning `PC-xxx` IDs.

A plan gets at most one critique. Corrections, implementation-time updates, and replanning do not start
another; a follow-up critique runs only when you ask for one. When a correction changes
requirements, scope, or architecture, the planner says so at closeout so you can decide. When a
follow-up runs, it receives the earlier critique and the changed plan sections, marks each earlier
finding resolved, still open, or superseded, and checks the changed text for new gaps. It writes to a numbered output path, such as
`blob-storage-plan-critique-2.md`, so earlier critiques stay intact.

The critique considers requirements across the supplied plan. Tasks need not repeat established requirements solely for restatement, and an abbreviated excerpt does not prove the full plan omits a detail. Explicitly missing tests, conflicting task instructions and material evidence gaps still warrant findings; stating a requirement does not by itself prove implementation coverage.

| Depth      | When                       | Behavior                                                                                        |
|------------|----------------------------|-------------------------------------------------------------------------------------------------|
| `standard` | Default                    | Assesses the complete supplied boundary once, prioritizing blockers and omitting cosmetic notes |
| `deep`     | Explicit user request only | Traces evidence more broadly and includes substantive lower-severity concerns                   |

Reach for a different asset when:

* The plan does not exist yet. Run [rpi-plan](rpi-plan), which includes the critique under scope-based `auto` defaults for complex or multi-phase plans (and honors your chat or canvas override).
* A critique already exists for the task. Revise the plan from its findings through [rpi-plan](rpi-plan), and ask for a follow-up critique only if you want the revision checked again.
* You want to assess implementation rather than the plan. Run [rpi-review](rpi-review).

## Example usage

```text
/rpi-plan-critique plan=.copilot-tracking/plans/2026-09-04/blob-storage-plan.md output=.copilot-tracking/reviews/plans/2026-09-04/blob-storage-plan-critique.md depth=standard
```

The critique writes the artifact and returns a compact verdict:

```text
* Critique execution: Complete; depth standard (default)
* Verdict: Revise
* Findings: 1 High, 1 Medium, 0 Low
* Highest impact: PC-001 [High] P02-T02 specifies unbounded retries, contradicting NFR-002's three-attempt limit
* Action owner: planning parent; smallest next action: align P02-T02 with the confirmed limit
* User response required: no

## Next Steps

Apply the correction in the plan through `/rpi-plan`.
```

To re-check a revised plan against earlier findings, pass the earlier critique and a numbered output path:

```text
/rpi-plan-critique plan=.copilot-tracking/plans/2026-09-04/blob-storage-plan.md prior=.copilot-tracking/reviews/plans/2026-09-04/blob-storage-plan-critique.md output=.copilot-tracking/reviews/plans/2026-09-04/blob-storage-plan-critique-2.md
```
