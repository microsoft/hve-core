---
title: Business Program Manager Guide
description: HVE Core support for business program managers driving stakeholder alignment, business outcomes, and program coordination
sidebar_position: 6
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - BPM
  - program management
  - business requirements
  - stakeholder alignment
estimated_reading_time: 10
---

> [!IMPORTANT]
> The BPM role guide is in beta. BPM workflows build on shared planning, requirements, and reporting skills. As dedicated BPM workflows mature, this guide will be updated with additional starter prompts.

This guide is for you if you define business outcomes, manage stakeholder alignment, coordinate cross-team programs, or bridge business strategy to technical delivery. Business program managers share many tools with TPMs while focusing on business-level requirements, stakeholder communication, and outcome tracking rather than technical implementation detail.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-planning`, `hve-delivery`, and `hve-base`) in VS Code or Copilot CLI.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Generates business requirements documents (BRDs), outcome hypotheses, and meeting transcript extractions with `/requirements`
2. Drafts traceable RFI, RFP, and proposal responses grounded in approved BRDs and PRDs with `/requirements mode=proposal`
3. Coaches user story creation and refinement with testable acceptance criteria using `/backlog mode=groom`
4. Drafts source-grounded weekly engagement reports with `/engagement-reporting`
5. Supports competitive and market investigation with `/rpi phase=research`

## BPM vs TPM

The BPM and TPM roles share tooling while applying it differently:

| Aspect            | BPM Focus                                                               | TPM Focus                                                 |
|-------------------|-------------------------------------------------------------------------|-----------------------------------------------------------|
| Primary artifacts | Business requirements, outcome definitions, engagement reports          | Technical requirements, work item hierarchies             |
| Stakeholder scope | Business leaders, customers, cross-org partners                         | Engineering teams, technical stakeholders                 |
| Measurement       | Business outcomes, ROI, customer impact                                 | Sprint velocity, delivery milestones, technical quality   |
| Lifecycle stages  | Stage 2: Discovery, Stage 3: Product Definition, Stage 4: Decomposition | Stage 2 through Stage 8 with deeper technical involvement |

For technical backlog management, Azure DevOps integration, or GitHub issue workflows, see the [TPM Guide](tpm).

## Your Lifecycle Stages

> [!NOTE]
> BPMs primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research business requirements, competitive landscape, market context
> [Stage 3: Product Definition](../lifecycle/product-definition): Define business requirements and outcome specifications
> [Stage 4: Decomposition](../lifecycle/decomposition): Break down business objectives into program milestones
> [Stage 5: Sprint Planning](../lifecycle/sprint-planning): Coordinate cross-team planning and milestone alignment

## Stage Walkthrough

1. Stage 2: Discovery. Use `/rpi phase=research` to investigate business context, competitive landscape, and stakeholder needs, and `/requirements mode=meeting-intake` to extract requirements from meeting transcripts.
2. Stage 3: Product Definition. Run `/requirements mode=brd` to create business requirements documents from stakeholder conversations and strategy inputs.
3. Stage 3: Advisory. Use `/requirements mode=hypothesis` for outcome framing and `/requirements mode=proposal` for traceable proposal or RFP responses.
4. Stage 4: Decomposition. Break business objectives into program milestones and coordinate cross-team dependencies.
5. Stage 5: Planning. Use `/backlog mode=groom` to create or refine user stories with clear acceptance criteria for program work items.

## Starter Prompts

### Business Requirements

```text
/requirements mode=brd Create a business requirements document for the customer
onboarding portal. Target enterprise customers with 500+ seats, with the
objective of reducing onboarding time from 2 weeks to 3 days. Include
integration requirements for existing SSO and billing systems and SOC 2 Type II
compliance constraints.
```

To resume a previous session:

```text
/requirements mode=brd Continue my claims automation BRD. Pick up where we left
off and focus on completing the data and reporting requirements section.
```

For an explicit RFI, RFP, tender, bid, or questionnaire, run `/requirements mode=proposal` and name the approved BRD so each claim cites verified text rather than recalled summaries. The resulting response evidence is for internal review and does not grant external-use authority. See the [proposal response workflow](../../agents/project-planning/brd-prd-builders#proposal-response-workflow).

### Product Requirements Discovery

```text
/requirements mode=prd We are building a webhook notification system for our
API platform. Walk me through requirements discovery: identify who the target
users are, what pain points exist with the current polling approach, and what
measurable outcomes indicate success. Three enterprise customers provided
interview feedback we can reference.
```

```text
/requirements mode=hypothesis Advise on prioritization for the identity and
access management product area. We have 12 open feature requests and 5 bugs.
Revenue impact and customer escalation status should weigh highest. Budget
constraints limit us to 2 engineers for the next quarter.
```

Reserve `/backlog` (`mode=plan`, `mode=decompose`, `mode=execute`) for tracker-bound work.

### User Story Coaching

```text
/backlog mode=groom I need a user story for adding webhook retry logic to our
event notification service. Deliveries currently fail silently when endpoints
return 5xx errors, and customers are missing critical billing events.
```

```text
/backlog mode=groom Help me refine this story. Title: Improve error handling.
Description: Make error handling better across the API. AC: Errors should be
handled properly. Write testable acceptance criteria tied to specific API
endpoints.
```

### Business Context Research

```text
/rpi phase=research Research best practices for migrating from manual invoice
approval workflows to automated AP processing. Compare ERP-integrated solutions
versus standalone AP automation platforms across processing volume limits,
three-way matching accuracy, audit trail completeness, and average reduction in
days payable outstanding. Our finance team processes 8,000 invoices per month
with a 12% exception rate we need to cut in half.
```

### UX Research

```text
/ux-design mode=artifact op=map-journey Create a Jobs-to-be-Done analysis and
user journey map for the first-time developer onboarding flow. Target audience
is enterprise developers with 3-5 years experience migrating from a competitor
platform. Include accessibility requirements for WCAG AA compliance and
keyboard-only navigation support.
```

## Key Skills and Workflows

| Skill                  | How to Invoke                                                                      | Purpose                                                          | Docs                                                                          |
|------------------------|------------------------------------------------------------------------------------|------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `requirements`         | `/requirements mode=brd\|prd\|hypothesis\|meeting-intake\|proposal\|risk-register` | BRDs, PRDs, hypotheses, transcripts, proposals, risks            | [Requirements](../../reference/skills/planning/requirements)                  |
| `engagement-reporting` | `/engagement-reporting mode=report\|review\|council\|distribute`                   | Source-grounded weekly status reports and Outlook draft creation | [Engagement Reporting](../../reference/skills/reporting/engagement-reporting) |
| `backlog`              | `/backlog mode=groom\|plan`                                                        | Work item creation, refinement, and backlog coaching             | [Backlog Management](../../agents/backlog/)                                   |
| `rpi`                  | `/rpi phase=research`                                                              | Business context and market research                             | [RPI workflow](../../rpi/)                                                    |
| `ux-design`            | `/ux-design mode=coach\|artifact`                                                  | UX framing and journey mapping for business-facing deliverables  | [UX Design](../../reference/skills/design-thinking/ux-design)                 |
| `design-thinking`      | `/design-thinking mode=coach`                                                      | Design Thinking coaching for user-centered program design        | [Design Thinking](../../design-thinking/)                                     |
| `git-workflow`         | `/git-workflow mode=commit\|pr-github\|pr-ado`                                     | Conventional commits and pull requests                           | [Git Workflow](../../reference/skills/git/git-workflow)                       |

BPMs benefit from `/design-thinking mode=coach` when program design requires user-centered validation. Design Thinking scope conversations (Method 1) and user concepts (Method 5) help ground business requirements in validated user needs before formal BRD creation.

## Tips

| Do                                                        | Don't                                                     |
|-----------------------------------------------------------|-----------------------------------------------------------|
| Start with `/requirements mode=brd` for structured specs  | Create informal requirements without BRD structure        |
| Use `/requirements mode=hypothesis` for outcome decisions | Make prioritization decisions without measurable criteria |
| Focus on business outcomes and stakeholder alignment      | Dive into technical implementation details                |
| Coordinate with TPMs for technical decomposition          | Attempt Azure DevOps or GitHub issue management directly  |
| Research market context with `/rpi phase=research` first  | Assume business context without investigation             |

## Related Roles

* BPM + TPM: BPMs define business requirements and outcomes. TPMs decompose them into technical specifications and work items so business intent carries through to implementation. See the [TPM Guide](tpm).
* BPM + Security Architect: Business requirements include compliance and security constraints. Security plans validate that business commitments are technically achievable. See the [Security Architect Guide](security-architect).

## Next Steps

> [!TIP]
> Browse the complete HVE Core inventory: [HVE Core package](../../plugins/hve-core)
> Understand the TPM workflow for technical handoff: [TPM Guide](tpm)
> See how program management fits the project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)

---

> [!NOTE]
> Dedicated BPM workflow automation and business outcome tracking are planned improvements.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
