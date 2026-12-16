---
title: "Stage 3: Product Definition"
description: Transform business requirements into product specifications and architecture decisions
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - product definition
  - PRD
  - ADR
  - architecture
estimated_reading_time: 6
---

## Overview

Product Definition transforms Discovery outputs into actionable specifications. This stage focuses on creating product requirements documents, formalizing architecture decisions, and validating that product direction aligns with business needs.

## When You Enter This Stage

You enter Product Definition after completing [Stage 2: Discovery](discovery) with a finalized BRD.

> [!NOTE]
> Prerequisites: BRD complete and available at `docs/project-planning/`. Architecture options explored during Discovery.

## Available Tools

| Skill            | How to Invoke                                                        | Purpose                                                    |
|------------------|----------------------------------------------------------------------|------------------------------------------------------------|
| `requirements`   | `/requirements mode=prd` (or `mode=proposal`, `mode=risk-register`)  | Author PRDs from BRDs and traceable proposal responses     |
| `architecture`   | `/architecture mode=adr` (or `mode=diagrams`, `c4`, `review`, `slo`) | Formalize ADRs, architecture diagrams, and SLO foundations |
| `security`       | `/security mode=planning` (or `mode=tm7`)                            | Validate security requirements and threat models in specs  |
| `supply-chain`   | `/supply-chain mode=planning`                                        | Validate supply chain security in product specs            |
| `responsible-ai` | `/responsible-ai mode=planning`                                      | Validate RAI requirements in product specs                 |
| `privacy`        | `/privacy mode=planning`                                             | Validate privacy controls and retention schedules in specs |
| `accessibility`  | `/accessibility mode=planning`                                       | Validate WCAG, ARIA, and Section 508 criteria in specs     |

## Design Thinking for Product Concepts

Teams that used `/design-thinking mode=coach` during Discovery can carry Design Thinking outputs into Product Definition. Methods 4-5 (Brainstorming and User Concepts) produce validated solution concepts with Desirability, Feasibility, and Viability analysis that strengthen PRD requirements.

Continue with `/design-thinking mode=coach` to refine concepts before formal PRD creation, then run `/design-thinking mode=rpi-handoff` when ready for engineering handoff. See the [Design Thinking documentation](../../design-thinking/) for method details.

## Role-Specific Guidance

TPMs own Product Definition, translating BRDs into PRDs with clear acceptance criteria. Tech Leads contribute architecture decisions and validate technical feasibility of proposed requirements.

* [TPM Guide](../roles/tpm)
* [Tech Lead Guide](../roles/tech-lead)
* [UX Designer Guide](../roles/ux-designer)

## Starter Prompts

```text
/requirements mode=prd Create a PRD from the BRD at
docs/project-planning/fleet-management-v1.md. Define the vehicle tracking
dashboard requirements with acceptance criteria for real-time GPS updates,
geofence alerting, and non-functional requirements for sub-500ms map tile
rendering at 10,000 concurrent sessions.
```

For explicit proposal-response work, invoke `/requirements mode=proposal` and name the approved BRD or PRD so each claim cites verified source artifacts. Structural readiness is advisory and never grants approval or release authority. See the [proposal response workflow](../../agents/project-planning/brd-prd-builders#proposal-response-workflow).

```text
/architecture mode=adr Document the architecture decision for choosing
PostgreSQL over CosmosDB for the order management service. Include decision
drivers around query complexity and transaction support, alternatives
considered, and the migration path from the existing MongoDB deployment.
```

```text
/architecture mode=diagrams Generate an architecture diagram for the
event-driven order processing pipeline. Show the message flow from API gateway
through the event bus to worker services, including the dead-letter queue and
monitoring integration.
```

## Stage Outputs and Next Stage

Product Definition produces PRDs, ADRs, and architecture diagrams. Transition to [Stage 4: Decomposition](decomposition) when PRDs and ADRs are finalized.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
