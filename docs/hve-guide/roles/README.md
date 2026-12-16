---
title: Role Guides
description: Find your role-specific guide for AI-assisted engineering with HVE Core tooling
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
keywords:
  - roles
  - guides
  - AI-assisted engineering
  - capabilities
estimated_reading_time: 5
---

HVE Core provides role-specific workflows through consolidated skills, scoped instructions, and guard-isolated subagents in `hve-core` (All) and its focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`). Each role guide covers recommended plugins and skills, stage walkthroughs, starter prompts, and collaboration patterns tailored to how you work.

## Role Overview

| Role                     | Primary Plugins                                    | Primary Stages                              | Guide                                                |
|--------------------------|----------------------------------------------------|---------------------------------------------|------------------------------------------------------|
| Engineer                 | `hve-base`, `hve-delivery`                         | Stage 2, Stage 3, Stage 6, Stage 7, Stage 8 | [Engineer](engineer)                                 |
| TPM                      | `hve-planning`, `hve-delivery`, `hve-base`         | Stage 2, Stage 3, Stage 4, Stage 5, Stage 8 | [TPM](tpm)                                           |
| Tech Lead / Architect    | `hve-base`, `hve-planning`, `hve-delivery`         | Stage 2, Stage 3, Stage 6, Stage 7, Stage 9 | [Tech Lead](tech-lead)                               |
| Security Architect       | `hve-trust-and-safety`, `hve-base`, `hve-delivery` | Stage 2, Stage 3, Stage 7, Stage 9          | [Security Architect](security-architect)             |
| Data Scientist           | `hve-planning`, `hve-base`, `hve-delivery`         | Stage 2, Stage 3, Stage 6, Stage 7, Stage 8 | [Data Scientist](data-scientist)                     |
| UX Designer              | `hve-planning`, `hve-base`                         | Stage 2, Stage 3, Stage 6, Stage 7, Stage 9 | [UX Designer](ux-designer)                           |
| SRE / Operations         | `hve-delivery`, `hve-trust-and-safety`, `hve-base` | Stage 1, Stage 3, Stage 6, Stage 8, Stage 9 | [SRE / Operations](sre-operations)                   |
| Business Program Manager | `hve-planning`, `hve-delivery`, `hve-base`         | Stage 2, Stage 3, Stage 4, Stage 5          | [Business Program Manager](business-program-manager) |
| New Contributor          | `hve-base`, `hve-delivery`                         | Stage 1, Stage 2, Stage 6, Stage 7          | [New Contributor](new-contributor)                   |
| Utility                  | `hve-base`, `hve-delivery`, `hve-planning`         | All                                         | [Utility](utility)                                   |

> Install `hve-core` (All) for every core workflow, or install only the focused plugins your role needs (do not combine All with core focused plugins). Opt-in `hve-experimentation` can coexist with either All or focused plugins.

## Find Your Role

| I want to...                                                  | Recommended Role Guide                               |
|---------------------------------------------------------------|------------------------------------------------------|
| Write code, implement features, or fix bugs                   | [Engineer](engineer)                                 |
| Plan projects, manage requirements, or track work             | [TPM](tpm)                                           |
| Design architecture, review code, or set standards            | [Tech Lead](tech-lead)                               |
| Assess security, create security models, or review compliance | [Security Architect](security-architect)             |
| Analyze data, build notebooks, or create dashboards           | [Data Scientist](data-scientist)                     |
| Run DT workshops, design user experiences, or test prototypes | [UX Designer](ux-designer)                           |
| Manage infrastructure, handle incidents, or deploy            | [SRE / Operations](sre-operations)                   |
| Define business outcomes or manage stakeholder alignment      | [Business Program Manager](business-program-manager) |
| Get started contributing to the project                       | [New Contributor](new-contributor)                   |
| Use cross-cutting utilities (workflow state, docs, media)     | [Utility](utility)                                   |

## Collaboration Patterns

Roles frequently collaborate across workflows. These scenarios illustrate common multi-role interactions:

* Engineers and tech leads collaborate on feature development with architecture review, coding standards enforcement, and implementation guidance. See the [Engineer](engineer) and [Tech Lead](tech-lead) guides.
* TPMs and security architects coordinate secure product launches combining requirements gathering, security model analysis, and compliance verification. See the [TPM](tpm) and [Security Architect](security-architect) guides.
* Data scientists and engineers bridge analytics pipeline development with data specification, notebook prototyping, and production integration. See the [Data Scientist](data-scientist) and [Engineer](engineer) guides.
* New contributors progress to engineers through onboarding from guided workflows to full autonomous engineering. See the [New Contributor](new-contributor) and [Engineer](engineer) guides.
* UX designers and engineers connect validated Design Thinking concepts to RPI implementation workflows, bridging user research to engineering sprints. See the [UX Designer](ux-designer) and [Engineer](engineer) guides.

## Coverage Notes

Each role intersects with 9 lifecycle stages, producing 81 role-stage pairs. Coverage levels across those pairs:

| Level    | Role-Stage Pairs | Percent |
|----------|-----------------:|--------:|
| Strong   |               13 |     16% |
| Moderate |               18 |     22% |
| Thin     |               18 |     22% |
| None     |               32 |     40% |

Strongest coverage: Engineer at Stages 6-7 (implementation and review), TPM at Stages 2-5 (requirements through sprint planning), SRE at Stage 9 (operations), UX Designer at Stages 2-3 (discovery and design via Design Thinking).

Thinnest roles: Security Architect (concentrated in Stages 2, 3, 7, and 9) and Business Program Manager (beta, sharing planning and backlog capabilities with TPM).

Least-covered stage: Stage 4 Decomposition, where TPM holds the primary workflow through `/backlog mode=decompose`.

> [!NOTE]
> Gaps represent contribution opportunities. See the [lifecycle stage guides](../lifecycle/) for per-stage details and [Contributing](../../contributing/) for guidance on authoring new skills, subagents, and instructions.

## Next Steps

> [!TIP]
> See the full project lifecycle at [AI-Assisted Project Lifecycle](../lifecycle/) to understand how stages connect across roles. Each stage guide maps available HVE Core skills and role-specific guidance for that phase of work.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
