---
title: rpi
description: "Research, plan, challenge, critique, implement, review, refine, or walk through software changes, either as a single requested phase or a full resumable RPI lifecycle, using durable .copilot-tracking/ artifacts, fresh-context subagents, and the optional hve-core-rpi-workflow canvas."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - rpi
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                 |
|-------------|-----------------------------------------------------------------------|
| Kind        | skill                                                                 |
| Source      | `.github/plugins/base/skills/rpi/rpi`                                 |
| Invocation  | Invoked directly as `/rpi`, or loaded on demand by referencing agents |
| Interactive | No                                                                    |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Research, plan, challenge, critique, implement, review, refine, or walk through software changes, either as a single requested phase or a full resumable RPI lifecycle, using durable .copilot-tracking/ artifacts, fresh-context subagents, and the optional hve-core-rpi-workflow canvas.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `rpi` (invoked directly as `/rpi` or discovered naturally by the model) either for a **single requested phase** (`phase=research`, `plan`, `challenge`, `critique`, `implement`, `review`, `refine`, or `walkthrough`) or for a **full resumable lifecycle** (`phase=full`: **Plan → Implement → Review → Follow-up**) with durable `.copilot-tracking/` state, selectable optional phases, and optional multi-session coordination.

Single-phase requests load only the active phase's reference and template and stop cleanly when that phase finishes, without creating session state or chaining later phases.
Full-lifecycle runs persist mode, active phase, artifact pointers (`challenge`, `research`, `plan`, `critique`, `changes`, `review`, `refinement`, `walkthrough`), `optional_skills` toggles for the four selectable optional phases (`challenger`, `research`, `plan_critique`, `refine`), optional `execution_plan` phase preferences (`target`, `subagents`, `model`, `note`), decisions, blockers, and ranked follow-ups in one JSON state record per task under `.copilot-tracking/rpi-sessions/<date>/<session>/<task>-state.json`.
Phase artifacts stay in their own dated folders on disk so separate agent sessions, Project coordinators, and isolated subagents can hand off cleanly.

When the host offers the RPI Workflow canvas (`hve-core-rpi-workflow`), full-lifecycle runs open it once per conversation to show the session. You can enable, skip, or disable optional phases (`skill-control`), adjust per-phase session or subagent preferences for this session (`workflow-pref`), or explicitly save recurring preferences into `AGENTS.md` or a repo-level RPI skill (`save-instructions`). The [RPI Workflow Canvas](../../../rpi/rpi-workflow-canvas) guide shows how to use it.

Full-lifecycle runs offer two modes:

| Mode        | Behavior                                                                                                                                                                                                                                                                                                                         |
|-------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `manual`    | Walks you through the active phase's artifacts and waits for an explicit next-phase request or `/rpi phase=...` command. You own every material decision.                                                                                                                                                                        |
| `automatic` | An explicit automatic request, such as "full auto", starts automatic progression without another mode question. The session makes ordinary decisions and runs required in-scope follow-ups through repeated RPI loops until the requested outcome is complete. Explicitly retained decisions and progression limits still apply. |

Both modes stop for blockers, required human review, and destructive, hard-to-reverse, or externally visible actions.

On a session's initial pass, Planning pulls in the `research` phase on demand for unknowns and optionally includes fresh-context `critique` for complex or multi-phase plans; Review runs fresh-context acceptance `review` in an isolated subagent or fresh session by default plus optional subtractive `refine` when scope warrants it. You can request or disable any optional phase via chat or the canvas.
When another session (such as a Project coordinator) coordinates the session and the completed changes are significant enough to benefit from coordinator-managed review across dedicated sessions, `rpi` sends a `handoff` report with the state, plan, and changes paths so the coordinator can run or delegate the reviews and provide the resulting records back.

Accepted findings from Review (`RV-xxx`) and Refine (`RF-xxx`) either feed into Plan as new `Pxx` planning phases on the active plan for a repeated loop in the same session, or start a separate RPI session with standard RPI rules.
To avoid review-and-implement ping-pong in the same session, follow-up loops after the session's first Review skip another review when fixes stay localized to accepted finding targets, run a `surface`-depth check when the loop introduced significant architectural, contract, domain, or cross-cutting changes, and run another full review only when you explicitly ask for one.

Subagent dispatches explicitly specify `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to each subtask's complexity and context size and defaulting to the latest models in the calling model's family (overridable by user or repository instructions). Pass `subagents=none` to work inline.

Reach for a different asset when:

* You want a captured-change functional or specialist code review outside an RPI plan. Use [`code-review`](../coding-standards/code-review).
* You are authoring or refactoring Copilot agents, instructions, or skills. Use [`hve-builder`](../hve-core/hve-builder).

## Example usage

### Run a single phase

```text
/rpi phase=research Investigate Azure Blob Storage async client options for the pipeline writers.
```

The skill loads only the research phase references, writes `.copilot-tracking/research/<date>/<task>-research.md`, and stops without chaining Planning.

### Start a full manual or automatic RPI session

```text
/rpi mode=automatic Make the decisions and keep iterating through RPI loops until the storage output and its required tests are complete.
```

After fresh-context `review` and `refine` subagents identify a missing emulator test (`RV-001`) and a duplicate retry helper (`RF-001`), the session feeds both into `plan` as a new `Pxx` follow-up phase:

```text
* Mode: automatic; session: running; task blob-storage: active; phase: Follow-up
* Acceptance review: Complete (Defects found, RV-001); Refinement review: Complete (Refinements identified, RF-001)

Selected required follow-up:
1. Add emulator integration test (RV-001) and replace custom retry loop with shared backoff helper (RF-001).

Transitioning to Plan to append P04 for RV-001 and RF-001; localized fixes in P04 will be validated without repeating full Review.
```

Once required work has passing validation, the skill stops the automatic session and reports completion, noting when follow-up changes after the initial Review were validated without a repeat review.
