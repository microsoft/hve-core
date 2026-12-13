---
title: RPI Agent
description: "Coordinate an RPI session through Plan, Implement, Review, and Follow-up with selectable optional phases (Challenge, Research, Critique, Refine), multi-session handoffs, fresh-context review, and the RPI Workflow canvas. Use when one task needs multi-phase RPI coordination."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-10
ms.topic: reference
keywords:
  - agent
  - hve-core
  - rpi-agent
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                     |
|-------------|-----------------------------------------------------------|
| Kind        | agent                                                     |
| Source      | `.github/plugins/base/agents/hve-core/rpi-agent.agent.md` |
| Invocation  | Selected from the chat agent picker as `RPI Agent`        |
| Interactive | Yes                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Coordinate an RPI session through Plan, Implement, Review, and Follow-up with selectable optional phases (Challenge, Research, Critique, Refine), multi-session handoffs, fresh-context review, and the RPI Workflow canvas. Use when one task needs multi-phase RPI coordination.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Select `RPI Agent` from the chat agent picker when you want a dedicated agent entry point that preloads the [rpi](../../skills/rpi/rpi.md) skill to coordinate the core lifecycle (**Plan → Implement → Review → Follow-up**) with four selectable optional phases (`rpi-challenger`, `rpi-research`, `rpi-plan-critique`, `rpi-refine`) and multi-session handoffs; [rpi-walkthrough](../../skills/rpi/rpi-walkthrough) remains available standalone on demand.
You can also invoke the [rpi](../../skills/rpi/rpi.md) skill directly as `/rpi` or let the model load it on demand without switching agents.

It persists mode, active phase, artifact pointers (`challenge`, `research`, `plan`, `critique`, `changes`, `review`, `refinement`, `walkthrough`), `optional_skills` toggles, optional `execution_plan` preferences, decisions, blockers, and ranked follow-ups in one JSON state record per task under `.copilot-tracking/rpi-sessions/<date>/<session>/<task>-state.json`.
Phase artifacts stay in their own dated folders on disk so separate sessions, Project coordinators, and isolated subagents can hand off cleanly.

When the host offers the RPI Workflow canvas, the agent opens it once per conversation to show the session. You can enable, skip, or disable optional phases, adjust per-phase preferences for the current session, or save recurring preferences into `AGENTS.md` or a repo-level RPI skill. The [RPI Workflow Canvas](../../../rpi/rpi-workflow-canvas) guide shows how to use it.

It offers two modes:

| Mode        | Behavior                                                                                                                                                                                                                                                                                                                       |
|-------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `manual`    | Walks you through the active phase's artifacts and waits for an explicit next-phase request or a `/rpi-*` command. You own every material decision.                                                                                                                                                                            |
| `automatic` | An explicit automatic request, such as "full auto", starts automatic progression without another mode question. The agent makes ordinary decisions and runs required in-scope follow-ups through repeated RPI loops until the requested outcome is complete. Explicitly retained decisions and progression limits still apply. |

Both modes stop for blockers, required human review, and destructive, hard-to-reverse, or externally visible actions.

On the session's initial pass, Planning pulls in [rpi-research](../../skills/rpi/rpi-research) on demand for unknowns and optionally includes fresh-context [rpi-plan-critique](../../skills/rpi/rpi-plan-critique) for complex or multi-phase plans; Review runs fresh-context [rpi-review](../../skills/rpi/rpi-review) in an isolated subagent or fresh session by default plus optional [rpi-refine](../../skills/rpi/rpi-refine) when scope warrants it.
When another session (such as a Project coordinator) coordinates the session and the completed changes are significant enough to benefit from coordinator-managed review across dedicated sessions, the agent sends a `handoff` report with the state, plan, and changes paths so the coordinator can run or delegate the reviews and provide the resulting records back.

Accepted findings from `rpi-review` (`RV-xxx`) and `rpi-refine` (`RF-xxx`) either feed into `rpi-plan` as new `Pxx` planning phases on the active plan for a repeated loop in the same session, or start a separate RPI session with standard RPI rules.
After the session's first Review completes, follow-up loops in the same session skip another review when fixes stay localized to accepted finding targets, run a `surface`-depth check when the loop introduced significant architectural, contract, domain, or cross-cutting changes, and run another full review only when you explicitly ask for one.

Subagent dispatches explicitly specify `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to each subtask's complexity and context size and defaulting to the latest models in the calling model's family. Pass `subagents=none` to work inline.

Reach for a different asset when:

* The next action is already clear. Invoke the phase skill directly.
* You want to understand or challenge something before committing to work. Use [rpi-walkthrough](../../skills/rpi/rpi-walkthrough) or [rpi-challenger](../../skills/rpi/rpi-challenger).

## How to use it

1. Select **RPI Agent** from the chat agent picker.
2. Describe the task, or supply an issue or PR reference, a task slug, or an existing artifact path. An explicit anchor identifies the task; a new conversation alone does not resume earlier work.
3. In manual mode, the agent walks you through each phase's artifacts and asks whether to refine the work or advance. Request the next phase in your answer or invoke the matching `/rpi-*` command.
4. To switch to automatic mode, ask for "full auto" or ask the agent to automatically iterate through RPI until the work is finished. No second confirmation is needed. When intent is unspecified, choose one of the four options below. Every question includes freeform input.
5. When a retained decision or exceptional confirmation pauses the session, answer the question; the session resumes automatically.
6. In automatic mode, the agent feeds required in-scope follow-ups into `rpi-plan` as new `Pxx` planning phases (or into a separate RPI session when broader rework warrants it), honoring your decision preferences. Optional improvements stay unselected. The session stops when acceptance criteria are met, or pauses when a blocker prevents progress.

The opening question is "How would you like us to work on this?":

* Handle it end to end: the agent makes decisions and runs all RPI phases and needed follow-ups until your request is complete.
* Keep going, but check with me: the agent progresses automatically and asks when decisions or direction need clarification throughout the workflow, including Review and follow-up selection.
* Plan with me: the agent plans the work (pulling in research on demand when unknowns appear) with questions where needed, then explains the artifacts and stops before Implementation so you can refine the plan together.
* Work through each phase with me: the agent asks about unclear decisions, explains each phase's artifacts, and waits for you to choose when to advance.

You can retain follow-up selection through the second option or a custom answer. Answer the follow-up question; you can also stop or switch to manual mode at any time. Resuming automatic mode preserves explicitly retained decisions and a stop-before-Implementation boundary unless you change them.

With the stop-before-Implementation option, the agent completes Planning, including its critique unless you skipped it and its decision gates, then returns to manual mode in Plan. It walks you through the research and plan, including trade-offs and readiness, and offers refinement or an explicit Implementation request. Iteration preserves the task and its planning decisions. Resuming the conversation alone does not start Implementation.

If a critique is interrupted before it saves a result, resuming the task reruns it; a missing result is never a pass. Resuming does not remove your stop-before-Implementation boundary.

## Example usage

```text
Work through each phase with me to add Azure Blob Storage output to the pipeline writers.
```

The agent uses manual mode, walks you through the Research findings, and asks whether to refine them or advance:

```text
Research is complete. Use the azure-storage-blob async client with managed identity in production, as you confirmed. Nothing else is waiting on you, so Planning can start whenever you're ready.

Session: manual mode, Research phase, task blob-storage

| Artifact                                                                                                                         | Description               |
|----------------------------------------------------------------------------------------------------------------------------------|---------------------------|
| [.copilot-tracking/research/2026-09-04/blob-storage-research.md](.copilot-tracking/research/2026-09-04/blob-storage-research.md) | Primary research artifact |

## Next Steps

Would you like to refine the research or move to Planning? You can also enter a different next step.
To continue, request Planning in your answer or run `/rpi-plan`.
```

To delegate progression and ordinary decisions explicitly:

```text
Use automatic mode. Make the decisions and keep iterating through RPI loops until the storage output and its required tests are complete.
```

After `rpi-review` and `rpi-refine` identify a missing emulator test and a duplicate retry helper, the agent appends a follow-up planning phase without a prompt:

```text
* Mode: automatic; session: running; task blob-storage: active; phase: Follow-up
* Acceptance review: Complete (Defects found, RV-001); Refinement review: Complete (Refinements identified, RF-001)

Selected required follow-up:
1. Add emulator integration test (RV-001) and replace custom retry loop with shared backoff helper (RF-001).

Transitioning to Plan to append P04 for RV-001 and RF-001; localized fixes in P04 will be validated without repeating full Review.
```

Once required work has passing validation, the agent stops the automatic session and reports completion, noting when follow-up changes after the initial Review were validated without a repeat review.
A repeated unresolved finding without measurable progress or a materially different evidence-backed corrective approach pauses as a no-progress blocker; file changes alone do not justify another loop.
