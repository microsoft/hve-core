---
title: TPM Guide
description: HVE Core support for technical program managers driving requirements, backlog management, and delivery coordination
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - TPM
  - project management
  - requirements
  - backlog
estimated_reading_time: 10
---

This guide is for you if you drive project planning, manage requirements, coordinate sprints, triage backlogs, or bridge business needs to technical delivery. TPMs use consolidated HVE Core skills spanning discovery, product definition, decomposition, sprint planning, and delivery.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-planning`, `hve-delivery`, and `hve-base`) in VS Code or Copilot CLI. Backlog management is not split by tracker: `/backlog` resolves Azure DevOps, GitHub, or Jira at runtime.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Generates business requirements documents (BRDs) from stakeholder conversations with `/requirements mode=brd`
2. Transforms BRDs into product requirements documents (PRDs) with traceability using `/requirements mode=prd`
3. Decomposes PRDs into Azure DevOps, GitHub, or Jira work items with `/backlog mode=decompose`
4. Discovers, categorizes, and triages work items across repositories with `/backlog mode=plan`
5. Plans sprints with priority-based item selection and capacity considerations
6. Coaches user story quality and tracks backlog health with `/backlog mode=groom`
7. Drafts source-grounded weekly engagement reports with `/engagement-reporting`

## Your Lifecycle Stages

> [!NOTE]
> TPMs primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research requirements, gather context, discover existing issues
> [Stage 3: Product Definition](../lifecycle/product-definition): Create BRDs and PRDs, define product specifications
> [Stage 4: Decomposition](../lifecycle/decomposition): Break down requirements into work items and tasks
> [Stage 5: Sprint Planning](../lifecycle/sprint-planning): Triage issues, plan sprints, manage backlog
> [Stage 8: Delivery](../lifecycle/delivery): Track delivery, update work items, close milestones

## Stage Walkthrough

1. Stage 2: Discovery. Run `/rpi phase=research` for technical investigation and `/backlog mode=plan discover` to find and categorize existing work items across trackers.
2. Stage 3: Product Definition. Use `/requirements mode=brd` to create business requirements, then `/requirements mode=prd` to generate a product specification from the BRD.
3. Stage 4: Decomposition. Plan a work item hierarchy from PRD requirements with read-only `/backlog mode=decompose`, then apply its reviewed handoff with `/backlog mode=execute run`.
4. Stage 5: Sprint Planning. Triage discovered items with `/backlog mode=plan triage`, then build the sprint with `/backlog mode=plan sprint`. Both are read-only and produce plans that a separate `/backlog mode=execute run` pass applies.
5. Stage 8: Delivery. Update work items as features ship, close completed milestones, and track delivery status.

## Starter Prompts

```text
/requirements mode=brd Create a business requirements document for the customer
onboarding portal. Target enterprise customers with 500+ seats, with the
objective of reducing onboarding time from 2 weeks to 3 days. Include
integration requirements for existing SSO and billing systems and SOC 2 Type II
compliance constraints.
```

```text
/requirements mode=prd Generate a PRD from the BRD at
docs/project-planning/customer-onboarding-v2.md. Focus on the self-service
registration flow with acceptance criteria for each user story, non-functional
requirements for sub-200ms API responses, and a data migration plan from the
legacy system.
```

When coordinating an RFI, RFP, tender, bid, or questionnaire, invoke `/requirements mode=proposal` and reference the approved BRD or PRD so claims cite verified evidence. Human owners retain disclosure, commitment, approval, submission, and release decisions. See the [proposal response workflow](../../agents/project-planning/brd-prd-builders#proposal-response-workflow).

```text
/backlog mode=plan discover
```

```text
/backlog mode=groom Refine the user story for the notification preferences
feature. The current story says "users can manage notifications" but lacks
specifics. Target mobile and web channels, support per-category opt-in/opt-out,
and ensure GDPR consent tracking. Help me write acceptance criteria that are
binary and testable.
```

```text
/backlog mode=decompose platform=ado Convert the PRD at
docs/project-planning/notification-service-v3.md into an Azure DevOps work item
hierarchy plan. Map each functional requirement to a user story and each
non-functional requirement to a task under the "Platform Quality" epic. Set
iteration path to Sprint 24.
```

Review the resulting handoff, then apply it:

```text
/backlog mode=execute run
```

## Key Skills and Workflows

| Skill                  | How to Invoke                                                      | Purpose                                                              | Docs                                                                          |
|------------------------|--------------------------------------------------------------------|----------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `requirements`         | `/requirements mode=brd\|prd\|proposal\|hypothesis\|risk-register` | BRDs, PRDs, proposal responses, hypotheses, meeting intake, risks    | [Requirements](../../reference/skills/planning/requirements)                  |
| `backlog`              | `/backlog mode=plan\|decompose\|groom\|execute\|jira`              | Discovery, triage, decomposition, sprint planning, guarded execution | [Backlog Management](../../agents/backlog/)                                   |
| `design-thinking`      | `/design-thinking mode=coach`                                      | Stakeholder alignment and scope conversations                        | [Design Thinking](../../design-thinking/)                                     |
| `ux-design`            | `/ux-design mode=coach\|artifact`                                  | UX problem framing, journey mapping, engineering handoff             | [UX Design](../../reference/skills/design-thinking/ux-design)                 |
| `engagement-reporting` | `/engagement-reporting`                                            | Source-grounded internal or external weekly engagement reports       | [Engagement Reporting](../../reference/skills/reporting/engagement-reporting) |
| `rpi`                  | `/rpi phase=research` or `/rpi phase=full`                         | Technical and requirement research and lifecycle coordination        | [RPI docs](../../rpi/)                                                        |

TPMs benefit from `/design-thinking mode=coach` when stakeholder alignment requires structured scope conversations (Method 1) or empathy-driven research techniques. Design Thinking methods produce validated problem statements and stakeholder maps that strengthen BRD creation.

## Tips

| Do                                                           | Don't                                                     |
|--------------------------------------------------------------|-----------------------------------------------------------|
| Start with `/requirements mode=brd` before creating items    | Create work items without documented requirements         |
| Use `/backlog mode=plan discover` before manual searches     | Manually scan repositories for open issues                |
| Let `/backlog mode=plan sprint` propose sprint priorities    | Assign sprint items without capacity or priority analysis |
| Triage issues with labels and milestones systematically      | Leave discovered issues uncategorized                     |
| Preview mutations with `/backlog mode=execute run --dry-run` | Apply batch tracker updates without reviewing the handoff |

## Related Roles

* TPM + Security Architect: Secure product launches require requirements gathering paired with security model analysis and compliance verification. Security plans integrate into the BRD/PRD workflow. See the [Security Architect Guide](security-architect).
* TPM + Engineer: TPMs define requirements and manage backlogs while engineers implement. Work item decomposition flows directly into RPI planning. See the [Engineer Guide](engineer).

## Next Steps

> [!TIP]
> Explore backlog automation across trackers: [Backlog Management](../../agents/backlog/)
> Understand the full project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)
> Review collaboration with Security: [Security Architect Guide](security-architect)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
