---
title: "Stage 5: Sprint Planning"
description: Organize work items into sprints and manage backlog priorities with AI-assisted planning
sidebar_position: 6
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - sprint planning
  - backlog
  - triage
  - agile
estimated_reading_time: 6
---

## Overview

Sprint Planning organizes decomposed work items into actionable sprints. This stage covers backlog triage, work discovery, priority assignment, and sprint scoping using tracker-agnostic backlog management workflows in `/backlog`.

## When You Enter This Stage

You enter Sprint Planning after completing [Stage 4: Decomposition](decomposition) with work items created and ready for prioritization.

> [!NOTE]
> Prerequisites: Work items exist in GitHub Issues, Azure DevOps, or Jira. Repository has labels and milestones configured for sprint tracking.

## Available Tools

| Skill     | How to Invoke                 | Purpose                                                  |
|-----------|-------------------------------|----------------------------------------------------------|
| `backlog` | `/backlog mode=plan discover` | Find candidate work items for sprint planning, read-only |
| `backlog` | `/backlog mode=plan triage`   | Classify and label unprocessed items, read-only          |
| `backlog` | `/backlog mode=plan sprint`   | Create a sprint plan from backlog priorities, read-only  |
| `backlog` | `/backlog mode=groom`         | Assess backlog health and refine story quality           |
| `backlog` | `/backlog mode=execute run`   | Apply a reviewed handoff to the tracker                  |
| `backlog` | `/backlog mode=execute add`   | Add a single new item to the backlog                     |

## Role-Specific Guidance

TPMs lead Sprint Planning, balancing priorities across the backlog and coordinating with Tech Leads on technical sequencing. Tech Leads contribute capacity estimates and identify dependency chains.

* [TPM Guide](../roles/tpm)
* [Tech Lead Guide](../roles/tech-lead)

## Starter Prompts

### Issue Discovery

Survey the backlog for candidate work. Discovery is read-only and writes an analysis file you review before continuing:

```text
/backlog mode=plan discover
```

The workflow resolves your tracker, runs its preflight, and asks which discovery path fits. Supply search terms such as `authentication` and a target iteration such as `v2.4.0` when prompted, or point it at a requirements document such as `docs/architecture/prd-notifications.md`.

### Backlog Triage

Classify untriaged items with label suggestions, iteration assignment, and duplicate detection:

```text
/backlog mode=plan triage
```

Triage is read-only. It writes a triage plan with its recommendations, and a separate execution pass applies them.

### Sprint Planning

Build a prioritized sprint plan from a target iteration with capacity constraints and a sprint goal:

```text
/backlog mode=plan sprint
```

### Backlog Execution

Dry-run a reviewed handoff to preview item operations before committing changes:

```text
/backlog mode=execute run --dry-run
```

When the preview matches your intent, apply it:

```text
/backlog mode=execute run
```

Create a single new item conversationally, using repository templates where they exist:

```text
/backlog mode=execute add
```

### User Story Coaching

Invoke `/backlog mode=groom` to create a story from a rough idea or refine a vague existing story:

```text
/backlog mode=groom I need a story for adding webhook notifications when
deployment status changes. The platform team needs real-time alerts in their
monitoring dashboard.
```

```text
/backlog mode=groom Help me refine this story: Title: Improve error handling,
Description: Handle errors better, AC: Errors are handled.
```

### Full Backlog Orchestration

Coordinate triage and sprint planning end-to-end with `/backlog`:

```text
/backlog mode=plan Prepare the v2.4.0 milestone for sprint planning. Triage any
needs-triage issues first, then build a prioritized sprint plan with a 15-issue
capacity.
```

## Stage Outputs and Next Stage

Sprint Planning produces a scoped sprint with prioritized issues, assigned owners, and milestone targets. Transition to [Stage 6: Implementation](implementation) when the sprint is planned and work items are assigned.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
