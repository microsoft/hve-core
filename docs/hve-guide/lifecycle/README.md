---
title: AI-Assisted Project Lifecycle Overview
description: Navigate the full AI-assisted engineering lifecycle from setup through operations with HVE Core tooling
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
keywords:
  - ai-assisted project lifecycle
  - lifecycle
  - stages
  - workflow
  - AI-assisted engineering
estimated_reading_time: 8
---

## Overview

HVE Core supports a 9-stage project lifecycle, from initial setup through ongoing operations, with consolidated skills, instructions, and guard-isolated subagents at each stage. Use this guide to navigate the full lifecycle and find the right workflow for your current project phase.

## Stage Overview

| Stage   | Name               | Key Skills and Instructions                                                                                                                             | Guide                                    |
|---------|--------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------|
| Stage 1 | Setup              | `/hve-setup`, `/git-workflow mode=setup`                                                                                                                | [Setup](setup)                           |
| Stage 2 | Discovery          | `/rpi phase=research`, `/requirements`, `/design-thinking`, `/ux-design`, `/security`, `/supply-chain`, `/responsible-ai`, `/privacy`, `/accessibility` | [Discovery](discovery)                   |
| Stage 3 | Product Definition | `/requirements`, `/architecture`, `/data-engineering`, `/security`, `/supply-chain`, `/responsible-ai`, `/privacy`, `/accessibility`                    | [Product Definition](product-definition) |
| Stage 4 | Decomposition      | `/backlog mode=decompose`, `/backlog mode=plan`                                                                                                         | [Decomposition](decomposition)           |
| Stage 5 | Sprint Planning    | `/backlog mode=plan`, `/backlog mode=groom`, `/backlog mode=execute`                                                                                    | [Sprint Planning](sprint-planning)       |
| Stage 6 | Implementation     | `/rpi phase=full`, `/rpi phase=plan`, `/rpi phase=implement`, `/hve-builder`, `/data-science`, coding-standard instructions                             | [Implementation](implementation)         |
| Stage 7 | Review             | `/rpi phase=review`, `/rpi phase=refine`, `/code-review`, `/hve-builder mode=review`, `/documentation mode=validate`                                    | [Review](review)                         |
| Stage 8 | Delivery           | `/git-workflow` (`commit`, `merge`, `pr-github`, `pr-ado`, `build-ado`, `gitlab`), `/backlog mode=execute`                                              | [Delivery](delivery)                     |
| Stage 9 | Operations         | `/documentation`, `/hve-builder`, `/investigation`                                                                                                      | [Operations](operations)                 |

## Where Are You?

Use this navigator to jump directly to the stage matching your current need.

| I want to...                                   | Start Here                                        |
|------------------------------------------------|---------------------------------------------------|
| Set up HVE Core for the first time             | [Stage 1: Setup](setup)                           |
| Understand requirements or research a topic    | [Stage 2: Discovery](discovery)                   |
| Create a product spec or architecture decision | [Stage 3: Product Definition](product-definition) |
| Break work into tasks or work items            | [Stage 4: Decomposition](decomposition)           |
| Plan a sprint or manage my backlog             | [Stage 5: Sprint Planning](sprint-planning)       |
| Write code, build features, or create content  | [Stage 6: Implementation](implementation)         |
| Review code or get PR feedback                 | [Stage 7: Review](review)                         |
| Merge, release, or deploy                      | [Stage 8: Delivery](delivery)                     |
| Monitor, maintain, or respond to incidents     | [Stage 9: Operations](operations)                 |

## Lifecycle Flow

```mermaid
flowchart LR
  accTitle: Project Lifecycle Flow and Feedback Loops
  accDescr: Nine stages progress from setup through operations, with feedback from review, delivery, and operations returning work to implementation.
    S1["Setup"] --> S2["Discovery"]
    S2 --> S3["Product Definition"]
    S3 --> S4["Decomposition"]
    S4 --> S5["Sprint Planning"]
    S5 --> S6["Implementation"]
    S6 --> S7["Review"]
    S7 --> S8["Delivery"]
    S8 --> S9["Operations"]
    S7 -.->|"rework"| S6
    S8 -.->|"next sprint"| S6
    S9 -.->|"hotfix"| S6
```

> [!TIP]
> [Design Thinking](../../design-thinking/using-together) can feed into this lifecycle at three exit points. See the [DT-RPI integration guide](../../design-thinking/dt-rpi-integration) for details.

## Stage Transition Rules

1. Design Thinking Exit 1 to Stage 2: Problem statement complete (Methods 1-3) feeds `/rpi phase=research` in Discovery
2. Design Thinking Exit 2 to Stage 2: Validated concept (Methods 4-6) feeds `/rpi phase=research` in Discovery
3. Design Thinking Exit 3 to Stage 2: Implementation spec (Methods 7-9) feeds `/rpi phase=research` in Discovery
4. Stage 1 to Stage 2: Installation complete
5. Stage 2 to Stage 3: BRD complete, handoff at `docs/project-planning/`
6. Stage 2 to Stage 4: TPMs skip PRD when BRD is sufficient
7. Stage 3 to Stage 4: PRD and ADRs finalized
8. Stage 4 to Stage 5: Work items created
9. Stage 5 to Stage 6: Sprint planned
10. Stage 6 to Stage 7: Implementation complete, `/clear` context when helpful
11. Stage 7 to Stage 8: PR approved
12. Stage 7 to Stage 6: Rework needed
13. Stage 8 to Stage 6: Next sprint
14. Stage 8 to Stage 9: Final sprint complete
15. Stage 9 to Stage 6: Hotfix needed

## Coverage Notes

Implementation has the broadest tooling surface because it combines RPI,
language standards, AI-artifact authoring, data science, and infrastructure
work. Delivery relies mainly on `/git-workflow`, `/backlog`, and auto-applied
instructions, while Setup remains intentionally narrow.

Each stage page follows a consistent structure covering purpose, key
activities, AI-assisted workflow, and cross-references. In Copilot CLI (or with
a repository copy in VS Code), invoke skills directly as `/rpi` or `/backlog`.
In VS Code with a plugin installed, add the plugin prefix such as
`/hve-core:rpi` or `/hve-base:rpi`.

## Next Steps

> [!TIP]
> Find your role-specific guide at [Role Guides](../roles/) to see which stages matter most for your work.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
