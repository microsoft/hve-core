---
title: "Stage 4: Decomposition"
description: Break product requirements into actionable work items and task hierarchies
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - decomposition
  - work items
  - task breakdown
  - ADO
estimated_reading_time: 6
---

## Overview

Decomposition converts finalized product specifications into trackable work items. This stage bridges planning artifacts and execution by creating structured task hierarchies in Azure DevOps, GitHub Issues, or Jira.

## When You Enter This Stage

You enter Decomposition after completing [Stage 3: Product Definition](product-definition) with finalized PRDs and ADRs. TPMs who skipped Product Definition enter directly from [Stage 2: Discovery](discovery) with a sufficient BRD.

> [!NOTE]
> Prerequisites: PRD or BRD finalized with clear acceptance criteria. Azure DevOps, GitHub, or Jira project configured.

## Available Tools

| Skill     | How to Invoke                  | Purpose                                                  |
|-----------|--------------------------------|----------------------------------------------------------|
| `backlog` | `/backlog mode=decompose`      | Plan a work item hierarchy from a PRD, read-only         |
| `backlog` | `/backlog mode=plan my-work`   | Retrieve your assigned work items                        |
| `backlog` | `/backlog mode=plan task-plan` | Enrich assigned work into an implementation handoff      |
| `backlog` | `/backlog mode=execute run`    | Apply a reviewed handoff to the tracker                  |
| `backlog` | `/backlog mode=groom`          | Refine stories and assess backlog health across trackers |

## Role-Specific Guidance

TPMs own Decomposition, creating work item hierarchies that engineers pick up during Sprint Planning. The quality of decomposition directly affects implementation velocity.

* [TPM Guide](../roles/tpm)

## Starter Prompts

### ADO Work Items

```text
/backlog mode=decompose platform=ado Convert the PRD at
docs/project-planning/customer-onboarding-v2.md into an Azure DevOps work item
hierarchy plan. Create epics for each major feature area, user stories for
individual capabilities, and tasks for implementation steps. Tag all items with
"onboarding-v2".
```

Decomposition plans read-only and emits a reviewed handoff that a separate execution pass applies to the tracker:

```text
/backlog mode=execute run
```

Retrieve the work already assigned to you:

```text
/backlog mode=plan my-work
```

Enrich that assigned work into an ordered implementation handoff:

```text
/backlog mode=plan task-plan
```

### GitHub Issues

```text
/backlog mode=decompose platform=github Convert the PRD at
docs/project-planning/customer-onboarding-v2.md into a GitHub issue hierarchy.
Create tracking issues for each major feature area, task issues for
implementation steps, and apply the "onboarding-v2" label to all items.
```

Review the handoff, then create the issues with `/backlog mode=execute run`. After creating issues, add them to a GitHub Project for tracking:

```text
Add all issues labeled "onboarding-v2" to the "Onboarding v2" GitHub
Project. Use the gh CLI to list matching issues and add each one to
the project board.
```

## Stage Outputs and Next Stage

Decomposition produces work item hierarchies in ADO, GitHub Issues, or Jira, with acceptance criteria traced to PRD requirements. Transition to [Stage 5: Sprint Planning](sprint-planning) when work items are created and prioritized.

## Coverage Notes

> [!NOTE]
> Teams that use GitHub Issues, Azure DevOps, or Jira use the same `/backlog` skill (`/hve-core:backlog` or `/hve-delivery:backlog` in VS Code). The skill resolves the backing tracker at runtime.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
