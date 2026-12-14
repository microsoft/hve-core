---
title: Why the RPI Workflow Works
description: The psychology and principles behind the evidence-led RPI lifecycle and its entry modes
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
keywords:
  - rpi workflow
  - ai constraints
  - research readiness
  - hallucination prevention
  - ai coding
  - evidence-led review
estimated_reading_time: 8
---

AI coding assistants handle simple tasks quickly. Ask for a function that reverses a string, and you get working code in seconds. Ask for a feature that touches twelve files across three services, and you often get output that compiles cleanly while breaking existing conventions and call paths.

If you have spent hours debugging AI-generated code that ignored your project's naming rules, missed existing abstractions, or called deprecated APIs, you have seen what happens when one turn tries to investigate, design, implement, and verify all at once.

## The Real Problem

When you ask an AI assistant to "build a feature," it optimizes for producing plausible code immediately. Plausible output and repository-correct output require different work.

> [!WARNING]
> **Common failure mode**
>
> You: "Build me a Terraform module for Azure IoT"
>
> AI: *immediately generates 2000 lines of code*
>
> Reality: Missing dependencies, wrong variable names, outdated patterns, breaks existing infrastructure

Without phase boundaries, the model has unrestricted access to edit files as soon as a prompt arrives. It writes code before verifying variable naming conventions in existing modules, checking whether a resource already exists, or confirming whether an API is current.

## Constraining Each Phase

Bounding what the model is allowed to do during each phase changes what it optimizes for.

`/rpi` keeps **Plan → Implement → Review → Follow-up** as the core flow, offers four selectable optional phases (`challenge`, `research`, `critique`, `refine`) in chat or the RPI Workflow canvas, and provides `/rpi phase=walkthrough` standalone on demand:

* `/rpi phase=plan` is the default entry point: it inspects local context directly, invokes optional Research (`phase=research`) on demand when genuine unknowns appear, and optionally runs fresh-context Critique (`phase=critique`) for complex plans.
* `/rpi phase=implement` executes approved work, records behavioral changes and validation on disk, and returns material discoveries for plan reconciliation.
* `/rpi phase=review` runs in a fresh isolated subagent or separate session by default, reading `.copilot-tracking/` and `git diff` so an agent does not self-review its own work, recording `RV-xxx` findings and routes.
* Optional Refine (`/rpi phase=refine`) evaluates completed work for subtractive simplification and redesign (`RF-xxx`) as part of Review when scope warrants it or when requested via chat or canvas.
* Optional Challenge (`/rpi phase=challenge`) pressure-tests assumptions before acting (and can be skipped anytime once started), while standalone `/rpi phase=walkthrough` explains existing code and artifacts on demand.
* Any phase can also run in a dedicated separate session orchestrated by a Project coordinator through `.copilot-tracking/` handoffs.

When a long lifecycle needs a fresh context, durable artifacts preserve the task identity, evidence, decisions, and next action. A reset reduces accumulated context without requiring a new research stage or a fresh run of every completed phase.

Invoke `/rpi phase=full` (or `/hve-core:rpi phase=full` for All and `/hve-base:rpi phase=full` for `hve-base` in VS Code) to run the coordinated lifecycle with persisted session state and fresh-context subagent or session handoffs through `.copilot-tracking/`.

For standalone code reviews of a pull request, branch diff, commit, or local changes outside an RPI plan, use `/code-review` (`/hve-core:code-review` or `/hve-base:code-review` in VS Code), which also supports the Code Review canvas (`hve-core-code-review`).

### The Difference in Practice

**Without RPI**, AI thinks: "This looks like a reasonable variable name. I will use `prefix`."

**With RPI**, research evidence finds: "12 existing modules in this repository use `resource_prefix`, and `variables.tf` contains the established pattern."

When the model is read-only during research, it optimizes for verified repository evidence rather than plausible code.

## What Happens in Each Lifecycle Concept

Understanding what changes across phases shows why separation reduces rework.

### Research: Investigating a Demonstrated Gap

Research runs when readiness shows that planning cannot responsibly proceed with the supplied evidence. `/rpi phase=research` stays focused on the gap:

* Searches for existing patterns instead of inventing new ones.
* Cites precise source locations when they support a finding.
* Distinguishes evidence, assumptions, and unresolved questions.
* Documents dependencies, APIs, conventions, and planning readiness.

When evidence is adequate, Research is reused or satisfied-and-skipped instead of repeated.

### Planning Phase: Sequencing, Not Improvising

`/rpi phase=plan` synthesizes adequate evidence into an adaptable implementation strategy. It owns one checklist and drafts every phase itself. Planning focuses on:

* Giving each phase a coherent outcome goal and each task an observable behavior or capability goal.
* Identifying dependencies between changes.
* Keeping requirements, details, and linked references under the task they inform, and leaving verification choices to the implementer.
* Showing the overall change as a small change map in the Phase Checklist, grouped by where changes land, with each change tagged by the phases that make it and a Before view when the plan rewires how parts connect.
* Using code as illustrative guidance unless a real interface or requirement makes it binding.
* Optionally running an independent fresh-context Critique (`phase=critique`) before implementation readiness under scope-based `auto` defaults for complex, multi-phase, or architectural plans (or whenever you request or skip it via chat or canvas).

The plan acts as a contract. When implementation begins, execution follows the approved scope rather than making unrecorded decisions on the fly.

### Implementation Phase: Following, Not Inventing

`/rpi phase=implement` directly executes approved `Pxx` or `Pxx-Txx` work. It remains flexible within the evidence boundary:

* No time wasted rediscovering conventions.
* Completion checkboxes change only after completion evidence exists.
* Descriptive change evidence and truthful validation establish what happened.
* A significant discovery updates the affected plan after its required decision and pauses only dependent work. A follow-up critique runs only when you ask for one.

### Review Phase: Independent Verification and Optional Simplification

Review runs in fresh context by default using `.copilot-tracking/` artifacts and `git diff` as the handoff so judgment stays independent from authorship:

* `/rpi phase=review` dispatches a fresh-context isolated subagent (or fresh session) by default to compare the plan, critique, business alignment, changes, and validation evidence, separating execution status from outcome and routing defects and gaps.
* Optional `/rpi phase=refine` runs as part of Review when work breadth or complexity warrants subtractive simplification (or whenever requested via chat or the RPI Workflow canvas) to strip avoidable complexity, dead scaffolding, redundant tests, misplaced docs, and architectural workarounds, feeding accepted rework into new `Pxx` plan phases or a separate RPI session.

### Follow-up: Routing, Not Relabeling

Follow-up records the next owner after review. It avoids hiding work inside a generic loop or merging residual work into the active task. A task returns to the earliest affected concept, or residual work becomes a distinct next item.

## The Quality Difference

RPI produces measurably different outcomes than single-turn AI coding:

| Aspect             | Single-Turn Approach                | RPI Approach                                                         |
|--------------------|-------------------------------------|----------------------------------------------------------------------|
| Pattern matching   | Invents plausible patterns          | Uses verified patterns when evidence is needed                       |
| Traceability       | "The AI wrote it this way"          | Links decisions and changes to durable evidence                      |
| Knowledge transfer | Context remains in one conversation | Reusable research, plan, change, and review artifacts                |
| Rework             | Assumptions surface late            | Review routes each gap to the earliest responsible lifecycle concept |
| Validation         | Hope it works or manual testing     | Records evidence or an explicit unavailable or skipped reason        |

### Shifting the Prompt Pattern

Instead of asking "Write this code," ask for evidence, planning, and verified implementation in sequence.

RPI treats research as a readiness decision, planning as evidence-led coordination, implementation as direct execution, and review as evidence reconciliation. Each task takes only the lifecycle actions it needs.

## The Learning Curve

Your first RPI lifecycle may feel slower as you practice judging research readiness, preserving durable evidence, and selecting the smallest responsible next action.

By your third feature, the lifecycle feels predictable. Research runs faster because you scope genuine gaps, planning tightens because you recognize the evidence needed for your codebase, and implementation stays focused on approved work.

Over time, research, plan, change, and review artifacts document how decisions were made and which follow-up work remains.

## Full Lifecycle vs. Single-Phase Runs

The consolidated `/rpi` skill supports both end-to-end orchestration and single-phase invocations. Choose the mode that matches how you want to start.

### Full Lifecycle (`/rpi phase=full`)

Use `/rpi phase=full` (`/hve-core:rpi phase=full` or `/hve-base:rpi phase=full` in VS Code) when you want persisted session state, optional RPI Workflow canvas steering, and coordinated progression across phases. It starts in Plan by default (pulling in optional Research only when unknowns appear) and supports both manual mode (step-by-step confirmation) and automatic mode (completing phases through Review and ranking follow-up work).

### Single-Phase Commands (`/rpi phase=<phase>`)

Use `/rpi phase=research`, `/rpi phase=plan`, `/rpi phase=critique`, `/rpi phase=implement`, `/rpi phase=review`, `/rpi phase=refine`, `/rpi phase=challenge`, or `/rpi phase=walkthrough` when the next responsible lifecycle action is already known. Each single-phase run loads only its active phase reference and template and stops cleanly without auto-chaining downstream phases.

### Matching the Mode to the Task

| Invocation mode      | Use it when                                           | Lifecycle contract                                                                |
|----------------------|-------------------------------------------------------|-----------------------------------------------------------------------------------|
| `/rpi phase=full`    | You want coordinated multi-phase state and the canvas | Plan-first core flow, on-demand Research, and selectable optional activation      |
| `/rpi phase=<phase>` | The next responsible action is already known          | Bounded single-phase work that stops cleanly without auto-chaining                |
| `/code-review`       | You want a standalone PR, branch, or diff code review | Functional-first review with opt-in non-functional vectors and Code Review canvas |

### Evidence-Driven Escalation

Research readiness, planning critique, implementation-time discoveries, and review findings determine when a task returns to an earlier phase. Start with adequate evidence when it exists, and invoke `/rpi phase=research` when a demonstrated gap prevents credible planning or review.

## Next Steps

* [Your First RPI Workflow](../getting-started/first-workflow): 15-minute hands-on tutorial
* [Using RPI Together](using-together): context management and handoffs
* [RPI Overview](./): the lifecycle concepts explained
* [Context Engineering](context-engineering): deliberate context reset and artifact-based resumption

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
