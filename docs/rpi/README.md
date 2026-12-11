---
title: Understanding the RPI Workflow
description: Learn how the Plan, Implement, Review, and Follow-up core lifecycle and optional RPI skills guide evidence-led delivery
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Understanding the RPI Workflow"
pagination_label: Understanding the RPI Workflow
author: Microsoft
ms.date: 2026-12-10
ms.topic: concept
keywords:
  - rpi workflow
  - rpi agent
  - rpi research
  - rpi plan
  - rpi implement
  - rpi review
  - rpi refine
  - rpi walkthrough
  - rpi challenger
  - follow-up
  - github copilot
estimated_reading_time: 7
---

The RPI lifecycle organizes AI-assisted engineering around a simple core flow backed by durable `.copilot-tracking/` artifacts on disk, plus optional skills you can pull in when a task needs them.

> **Core flow:** Plan (`rpi-plan`) → Implement (`rpi-implement`) → Review (`rpi-review`, fresh context by default) → Follow-up
>
> **Selectable optional phases (chat or RPI Workflow canvas):** Challenge (`rpi-challenger`) · Research (`rpi-research`) · Critique (`rpi-plan-critique`) · Refine (`rpi-refine`)
>
> **Standalone on demand:** Walkthrough (`rpi-walkthrough`)

## Why Use RPI

AI coding assistants can complete isolated edits quickly, but complex changes benefit from separating planning, execution, and independent review. Keeping canonical artifacts under `.copilot-tracking/` gives each phase a clean on-disk handoff so an isolated subagent or a separate agent session can critique a plan, implement changes, or review delivered code without inheriting earlier reasoning.

### Key benefits

* Starts directly in **Plan** (`rpi-plan`), inspecting local context first and invoking `rpi-research` only when genuine unknowns appear.
* Isolates **Review** (`rpi-review`) and optional **Critique** (`rpi-plan-critique`) in fresh context by default so an agent does not review its own work.
* Supports running any phase in the current session, via subagents, or in dedicated child sessions coordinated by a Project coordinator (`execution_plan` in session state).
* Lets you adjust optional phases and per-phase preferences for the current session or explicitly save them to `AGENTS.md` or a repo-level RPI skill.

> [!TIP]
> See [Why the RPI Workflow Works](why-rpi) for the rationale and principles behind phase separation.

## Core Lifecycle Phases

### 📋 Plan with `rpi-plan`

`/rpi-plan` is the default entry point. It inspects the local codebase, tests, docs, and supplied context directly to create a task-centered plan:

```text
.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md
```

When planning encounters genuine unknowns, architectural alternatives, or external specs that local inspection cannot settle, `rpi-plan` pulls in `/rpi-research` on demand.

The plan uses stable `Pxx` phase IDs and `Pxx-Txx` task IDs with matching `<!-- rpi:... -->` markers. It opens with an executive summary and a Phase Checklist containing a Mermaid change map (with a Before diagram when connections change). Each task carries `Goals:`, `Requirements:`, `Details:`, `References:`, and `Dependencies:` blocks.

For complex, multi-phase, or architectural plans, `rpi-plan` recommends and includes optional `rpi-plan-critique` (`PC-xxx` findings) in fresh context; for small straightforward plans it skips critique by default, while honoring any chat or canvas override.

### ⚡ Implement with `rpi-implement`

`/rpi-implement` executes approved `Pxx` or `Pxx-Txx` tasks in plan order, parallelizing file-disjoint work when beneficial, updating checkboxes immediately after evidence exists, adding `Guidance:` pointers for later tasks, and logging behavioral changes and validation in:

```text
.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md
```

### ✅ Review with `rpi-review` (and optional `rpi-refine`)

`/rpi-review` runs in a **fresh isolated subagent or fresh session by default** reading `.copilot-tracking/` artifacts and `git diff` so the reviewer does not self-review its own reasoning. It reconciles requirements, task completion, critique dispositions, business alignment, changes, and validation into:

```text
.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md
```

Optionally, the Review phase can also run `/rpi-refine` (subtractive simplification and redesign, writing `{{task_slug}}-refinement.md`). The agent decides whether to include `rpi-refine` from work scope and complexity, and you can request or disable it anytime via chat or the [RPI Workflow canvas](rpi-workflow-canvas). Both records keep execution status (`Complete`, `Partial`, `Blocked`) separate from outcome.

After a session's initial Review, repeated loops in the same session skip extra reviews for localized fixes and run a `surface`-depth check only for significant architectural or contract changes (unless you explicitly request a full review).

### ➡️ Follow-up

Follow-up feeds accepted `RV-xxx` and `RF-xxx` findings back into `rpi-plan` as new `Pxx` phases, routes evidence gaps to `rpi-research`, hands broader redesigns off to a separate RPI session, or closes out cleanly once acceptance criteria hold.

## Optional Phases and Standalone Skills

Enable, request, skip, or disable the four optional phases anytime via slash commands, chat, or the RPI Workflow canvas (`optional_skills` in session state):

* Challenge (`/rpi-challenger`): grill assumptions, boundaries, and unstated decisions with one sharp non-leading question per turn before planning or acting; skippable anytime once started (`.copilot-tracking/challenges/`).
* Research (`/rpi-research`): gather and synthesize codebase (`C#`) and external (`W#`) evidence directly before planning or on demand from `rpi-plan` (`.copilot-tracking/research/`).
* Critique (`/rpi-plan-critique`): fresh-context independent critique (`PC-xxx`) before Implementation (`.copilot-tracking/reviews/plans/`).
* Refine (`/rpi-refine`): subtractive simplification and redesign (`RF-xxx`) as an optional part of Review (`.copilot-tracking/reviews/logs/`).

You can also invoke **Walkthrough** (`/rpi-walkthrough`) directly as a standalone on-demand skill whenever you want a guided explanation of code, UI flows, or `.copilot-tracking/` artifacts (`.copilot-tracking/walkthroughs/` when a decisions ledger is created).

## RPI Entry Surfaces

Choose the entry surface that fits your work:

| Entry surface        | Tier             | Use it when                                                          |
|----------------------|------------------|----------------------------------------------------------------------|
| `/rpi`               | Core wrapper     | You want multi-phase session state, multi-session handoffs & canvas  |
| `RPI Agent`          | Core wrapper     | You want the agent-picker entry point preloading `/rpi`              |
| `/rpi-plan`          | Core             | Default start: create or revise a task-centered plan                 |
| `/rpi-implement`     | Core             | Execute approved `Pxx` / `Pxx-Txx` tasks and record changes          |
| `/rpi-review`        | Core             | Run fresh-context acceptance reconciliation (`RV-xxx`)               |
| `/rpi-challenger`    | Optional phase   | Pressure-test assumptions and framing before acting                  |
| `/rpi-research`      | Optional phase   | Investigate unknowns directly or on demand from `rpi-plan`           |
| `/rpi-plan-critique` | Optional phase   | Independently critique a complex plan before Implementation          |
| `/rpi-refine`        | Optional phase   | Subtractive simplification and redesign as part of Review (`RF-xxx`) |
| `/rpi-walkthrough`   | Standalone skill | Understand existing code, UI, or tracking artifacts step by step     |

> [!TIP]
> When your host shows canvases, `/rpi` opens the [RPI Workflow canvas](rpi-workflow-canvas) beside the chat so you can follow phases across single or coordinated sessions, answer decisions, adjust optional phases and per-phase preferences for the current session, or save those preferences to `AGENTS.md` or a repo-level RPI skill.

## Managing Context Between Phases

Because canonical artifacts live on disk under `.copilot-tracking/`, you can run `/clear`, start a fresh session, or dispatch isolated subagents without losing task identity, decisions, or progress:

```text
[optional challenge / research] → plan [+ optional critique] → changes → fresh-context review [+ optional refine] → follow-up
```

For details on context isolation, see [Context Engineering](context-engineering).

## Quick Start

1. Start with `/rpi` (or `/rpi-plan` directly) and describe your goal.
2. Pull in `/rpi-challenger` or `/rpi-research` only if framing or unknowns need deeper investigation.
3. Implement approved tasks with `/rpi-implement`.
4. Verify with fresh-context `/rpi-review` (plus optional `/rpi-refine` for broader changes), then route any accepted findings into Follow-up.

## Next Steps

* [Why the RPI Workflow Works](why-rpi) - Understand why phase separation and fresh-context review improve reliability
* [Using RPI Together](using-together) - Follow a complete end-to-end walkthrough
* [Context Engineering](context-engineering) - Why context isolation matters
* [RPI Walkthrough](rpi-walkthrough) - Explore code or artifacts through a guided explanation
* [RPI Workflow Canvas](rpi-workflow-canvas) - Follow and steer a session phase by phase beside the chat
* [Agents Reference](../reference/agents/) - All available agents
* [Agent Systems Catalog](../agents/) - Browse all agent families beyond RPI

## See Also

* [Engineer Guide](../hve-guide/roles/engineer.md) - Role-specific guide for engineers using RPI
* [Tech Lead Guide](../hve-guide/roles/tech-lead.md) - Architecture review and prompt engineering workflows
* [Stage 6: Implementation](../hve-guide/lifecycle/implementation.md) - Where RPI fits in the project lifecycle

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
