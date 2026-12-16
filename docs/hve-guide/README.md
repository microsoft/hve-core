---
title: HVE Guide
description: Role-specific guides and the AI-assisted project lifecycle for engineering teams using HVE Core
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: HVE Guide"
pagination_label: HVE Guide
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - hve guide
  - roles
  - ai-assisted project lifecycle
  - engineering guide
estimated_reading_time: 3
---

## Overview

The HVE Guide combines two complementary perspectives on AI-assisted engineering: the project lifecycle that defines *what* happens at each stage of delivery, and the role guides that define *how* each team member participates. Together, they provide a map of HVE Core skills, instructions, and guard-isolated subagents organized by both workflow stage and team responsibility.

## Sections

### AI-Assisted Project Lifecycle

A 9-stage lifecycle from initial setup through ongoing operations, with AI-assisted tooling at each stage. Every stage maps to specific consolidated skills, auto-applied instructions, and guard-isolated subagents.

```mermaid
flowchart LR
  accTitle: AI-Assisted Project Lifecycle
  accDescr: Nine stages progress from setup through operations, with rework, next-sprint, hotfix, and next-iteration paths returning work to earlier stages.
    S1["1 · Setup"] --> S2["2 · Discovery"]
    S2 --> S3["3 · Product Definition"]
    S3 --> S4["4 · Decomposition"]
    S4 --> S5["5 · Sprint Planning"]
    S5 --> S6["6 · Implementation"]
    S6 --> S7["7 · Review"]
    S7 --> S8["8 · Delivery"]
    S8 --> S9["9 · Operations"]
    S7 -.->|"rework"| S6
    S8 -.->|"next sprint"| S6
    S9 -.->|"hotfix"| S6
    S9 -.->|"next iteration"| S2
```

> [!TIP]
> [Design Thinking](../design-thinking/using-together) can feed into this lifecycle at three exit points. See the [DT-RPI integration guide](../design-thinking/dt-rpi-integration) for details.

| Stage   | Name               | Key Skills and Instructions                                                                                                                             |
|---------|--------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|
| Stage 1 | Setup              | `/hve-setup`, `/git-workflow mode=setup`                                                                                                                |
| Stage 2 | Discovery          | `/rpi phase=research`, `/requirements`, `/design-thinking`, `/ux-design`, `/security`, `/supply-chain`, `/responsible-ai`, `/privacy`, `/accessibility` |
| Stage 3 | Product Definition | `/requirements`, `/architecture`, `/data-engineering`, `/security`, `/supply-chain`, `/responsible-ai`, `/privacy`, `/accessibility`                    |
| Stage 4 | Decomposition      | `/backlog mode=decompose`, `/backlog mode=plan`                                                                                                         |
| Stage 5 | Sprint Planning    | `/backlog mode=plan`, `/backlog mode=groom`, `/backlog mode=execute`                                                                                    |
| Stage 6 | Implementation     | `/rpi phase=full`, `/rpi phase=plan`, `/rpi phase=implement`, `/hve-builder`, `/data-science`, coding-standard instructions                             |
| Stage 7 | Review             | `/rpi phase=review`, `/rpi phase=refine`, `/code-review`, `/hve-builder mode=review`, `/documentation mode=validate`                                    |
| Stage 8 | Delivery           | `/git-workflow` (`commit`, `merge`, `pr-github`, `pr-ado`, `build-ado`, `gitlab`), `/backlog mode=execute`                                              |
| Stage 9 | Operations         | `/documentation`, `/hve-builder`, `/investigation`                                                                                                      |

> Cross-cutting: each workflow persists its own durable state, evidence, and
> handoff artifacts when work must span conversations.

**[AI-Assisted Project Lifecycle Overview →](lifecycle/)**

### Role Guides

Ten role-specific guides covering recommended skills, stage walkthroughs, starter prompts, and collaboration patterns tailored to how you work.

| Role                     | Primary Stages                              | Guide                                                      |
|--------------------------|---------------------------------------------|------------------------------------------------------------|
| Engineer                 | Stage 2, Stage 3, Stage 6, Stage 7, Stage 8 | [Engineer](roles/engineer)                                 |
| TPM                      | Stage 2, Stage 3, Stage 4, Stage 5, Stage 8 | [TPM](roles/tpm)                                           |
| Tech Lead / Architect    | Stage 2, Stage 3, Stage 6, Stage 7, Stage 9 | [Tech Lead](roles/tech-lead)                               |
| Security Architect       | Stage 2, Stage 3, Stage 7, Stage 9          | [Security Architect](roles/security-architect)             |
| Data Scientist           | Stage 2, Stage 3, Stage 6, Stage 7, Stage 8 | [Data Scientist](roles/data-scientist)                     |
| SRE / Operations         | Stage 1, Stage 3, Stage 6, Stage 8, Stage 9 | [SRE / Operations](roles/sre-operations)                   |
| Business Program Manager | Stage 2, Stage 3, Stage 4, Stage 5          | [Business Program Manager](roles/business-program-manager) |
| New Contributor          | Stage 1, Stage 2, Stage 6, Stage 7          | [New Contributor](roles/new-contributor)                   |
| UX Designer              | Stage 2, Stage 3, Stage 6, Stage 7          | [UX Designer](roles/ux-designer)                           |
| Utility                  | All                                         | [Utility](roles/utility)                                   |

**[Browse All Role Guides →](roles/)**

## Where to Start

```mermaid
flowchart TD
  accTitle: HVE Guide Navigation Entry Points
  accDescr: A starting decision routes readers to the lifecycle overview, stage navigator, role finder, or role capability reference according to their goal.
    START{Where to Start?} -->|Understand the workflow| LC[Lifecycle Overview]
    START -->|Find tools for my phase| SN[Stage Navigator]
    START -->|Get my role guide| RF[Role Finder]
    START -->|Find tools for my role| CQ[Role Capability Reference]
```

| I want to...                            | Go Here                                           |
|-----------------------------------------|---------------------------------------------------|
| Understand the full project workflow    | [Lifecycle Overview](lifecycle/)                  |
| Find tools for my current project phase | [Stage Navigator](lifecycle/#where-are-you)       |
| Get my role-specific guide              | [Role Finder](roles/#find-your-role)              |
| Find HVE Core tools for my role         | [Role Capability Reference](roles/#role-overview) |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
