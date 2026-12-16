---
title: RPI Walkthrough
description: Explore code, features, interfaces, or RPI artifacts through a guided, evidence-linked explanation
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - rpi walkthrough
  - code walkthrough
  - guided explanation
  - change capture
  - github copilot
estimated_reading_time: 5
---

Use standalone `/rpi phase=walkthrough` whenever you want to understand code, UI flows, or `.copilot-tracking/` artifacts before deciding what to change. In VS Code with a plugin installed, use `/hve-core:rpi phase=walkthrough` (for All) or `/hve-base:rpi phase=walkthrough` (for `hve-base`).

Invoke it directly in chat anytime. It inspects the target first, splits it into coherent segments, and explains one segment at a time with navigable links (or delivers all segments at once when requested or running non-interactively).

Walkthrough mode is read-only by default. It records a decisions-and-changes ledger
only when you make a material decision or request a change during the
conversation.

## Start a Walkthrough

Invoke `/rpi phase=walkthrough` with a target and optional detail level:

```text
/rpi phase=walkthrough target=README.md detail=deep
```

You can also use an open or attached file as the target:

```text
/rpi phase=walkthrough detail=normal chat
```

The available inputs are:

| Input           | Purpose                                                                         |
|-----------------|---------------------------------------------------------------------------------|
| `target=...`    | Select a file, feature, UI or UX area, library, or `.copilot-tracking` artifact |
| `detail=brief`  | Focus on purpose, structure, and the main flow                                  |
| `detail=normal` | Balance the main flow with important implementation details (the default)       |
| `detail=deep`   | Trace detailed behavior, dependencies, and design rationale                     |
| `chat`          | Use the current conversation to refine the target and starting point            |

When no target can be inferred, the skill asks what you want to explore. When
several unrelated targets match, it asks you to choose one before continuing.

## Follow the Segment Loop

Before the explanation begins, the walkthrough reviews the target and plans a
sequence that follows its real structure. A code walkthrough might move from
an entry point through control flow and key dependencies. An artifact
walkthrough usually follows its sections in reading order.

```mermaid
flowchart LR
accTitle: RPI walkthrough segment loop
accDescr: The walkthrough resolves and reviews a target, plans segments, explains one segment at a time, and either continues, reviews more deeply, or finishes by closing without a handoff or handing work off.
    A[Resolve target] --> B[Review evidence]
    B --> C[Plan segments]
    C --> D[Explain one segment]
    D --> E{Continue or go deeper?}
    E -->|Continue| D
    E -->|Go deeper| B
    E -->|Finish| F[Close or hand off]
```

Each segment includes:

* A heading that shows your current position
* An explanation of what the segment does, how it connects, and why it exists
* Inline links and a reference table pointing to the relevant files and lines
* One or two questions that let you continue or request more depth

Before the first segment, the walkthrough includes an overview diagram when the
target has meaningful structure or flow. A later segment includes a focused
diagram only when it clarifies relationships not already clear from the overview
and prose.

The skill pauses at each segment boundary. You control the pace and can change
the detail level during the walkthrough.

## Capture Decisions and Requested Changes

An explanation alone does not create an artifact. When you make a material
decision or request a change, the skill creates a dated ledger at:

```text
.copilot-tracking/walkthroughs/{{YYYY-MM-DD}}/{{task_slug}}-decisions.md
```

The ledger keeps the request connected to the evidence that prompted it. Each
entry is reconciled as applied now, handed off to RPI work, deferred, or
declined. The walkthrough does not modify source files unless you explicitly
ask it to apply the requested change now and the change is safely scoped.

For example, after learning how an authentication path handles expired tokens,
you might request consistent audit logging. The walkthrough records that
request and its disposition without interrupting the remaining explanation.

## Continue into RPI Work

A walkthrough may pull in research evidence needed for an accurate explanation.
In a standalone walkthrough, it does not automatically continue into downstream
RPI work. At closeout, it recommends the smallest applicable `/rpi` command
when a ledger entry was handed off or still needs further work:

| Need                                                       | Recommended command    |
|------------------------------------------------------------|------------------------|
| A decision depends on missing evidence                     | `/rpi phase=research`  |
| A requested change needs a durable implementation strategy | `/rpi phase=plan`      |
| A scoped, approved change is ready to apply                | `/rpi phase=implement` |
| Completed work needs acceptance review                     | `/rpi phase=review`    |
| Completed work needs subtractive simplification or rework  | `/rpi phase=refine`    |

When an active RPI parent workflow owns continuation, the walkthrough returns
the ledger and evidence to that parent instead of selecting the next command.
When no decision or requested change needs follow-up, it closes without an RPI
handoff.

## Next Steps

* [Understanding the RPI Workflow](./): Choose the `/rpi` phase that owns your next action
* [Using RPI Together](using-together): See how RPI lifecycle concepts connect through durable evidence
* [Context Engineering](context-engineering): Manage conversation context across longer workflows

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
