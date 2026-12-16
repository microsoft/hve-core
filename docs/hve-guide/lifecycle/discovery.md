---
title: "Stage 2: Discovery"
description: Research requirements, gather context, and build foundational documents with AI-assisted exploration
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - discovery
  - research
  - requirements
  - BRD
estimated_reading_time: 6
---

## Overview

Discovery is where engagements take shape. This stage supports requirement gathering, technical research, business requirements documentation, security and privacy planning, and architectural exploration.

## When You Enter This Stage

You enter Discovery after completing [Stage 1: Setup](setup) with a configured environment.

> [!NOTE]
> Prerequisites: HVE Core installation complete, project repository initialized. In VS Code with a plugin installed, add the plugin prefix (such as `/hve-core:rpi` or `/hve-base:rpi`).

## Available Tools

| Skill              | How to Invoke                                                                 | Purpose                                                                              |
|--------------------|-------------------------------------------------------------------------------|--------------------------------------------------------------------------------------|
| `rpi`              | `/rpi phase=research` (or `/rpi phase=challenge`)                             | Research best practices, codebase patterns, and assumptions                          |
| `requirements`     | `/requirements mode=brd` (or `hypothesis`, `risk-register`, `meeting-intake`) | Create BRDs, outcome hypotheses, meeting extractions, and qualitative risk registers |
| `security`         | `/security mode=planning`                                                     | Generate security plans and STRIDE threat models                                     |
| `supply-chain`     | `/supply-chain mode=posture` (or `mode=planning`)                             | Assess supply chain security posture against OpenSSF standards                       |
| `responsible-ai`   | `/responsible-ai mode=planning`                                               | Assess Responsible AI risks and generate RAI plans                                   |
| `privacy`          | `/privacy mode=planning` (or `mode=dpia`)                                     | Perform data mapping and DPIA threshold screening                                    |
| `accessibility`    | `/accessibility mode=planning`                                                | Map product surfaces and accessibility conformance targets                           |
| `data-engineering` | `/data-engineering mode=catalog`                                              | Catalog data entities, relationships, and dataset profiles                           |
| `data-science`     | `/data-science mode=experiment` (or `problem-framing`, `feasibility`)         | Frame problem classes and design Minimum Viable Experiments (MVEs)                   |
| `architecture`     | `/architecture mode=adr` (or `mode=diagrams`, `c4`)                           | Document architecture decisions and generate diagrams                                |
| `ux-design`        | `/ux-design mode=coach` (or `mode=artifact`)                                  | Frame user needs, map journeys, and sketch surface structures                        |
| `backlog`          | `/backlog mode=plan`                                                          | Discover and triage existing work items across trackers                              |
| `design-thinking`  | `/design-thinking mode=coach`                                                 | Guide teams through Design Thinking methods for user-centered requirements discovery |

## Design Thinking as Pre-Research Methodology

> [!NOTE]
> Teams can invoke `/design-thinking mode=coach` during Discovery to run scope
> conversations (Method 1) and design research (Method 2) before activating
> `/rpi phase=research`. Design Thinking produces validated problem statements
> and stakeholder maps that strengthen technical research.

## Validating Unknowns with Minimum Viable Experiments

> [!NOTE]
> When Discovery surfaces unknowns across data, technology, or use cases, invoke `/data-science mode=experiment` (or `/requirements mode=hypothesis`) to design a Minimum Viable Experiment (MVE) before committing to full implementation. The workflow guides problem discovery, hypothesis formation, vetting criteria, and experiment planning so results inform go/no-go decisions and reduce downstream risk.

## Role-Specific Guidance

TPMs lead Discovery, producing BRDs and coordinating research across disciplines. Engineers contribute technical feasibility research. Tech Leads evaluate architecture options. Security Architects drive security model analysis. Data Scientists define data requirements.

* [TPM Guide](../roles/tpm)
* [Engineer Guide](../roles/engineer)
* [Tech Lead Guide](../roles/tech-lead)
* [Security Architect Guide](../roles/security-architect)
* [Data Scientist Guide](../roles/data-scientist)
* [UX Designer Guide](../roles/ux-designer)

UX designers use Discovery-stage skills alongside `/design-thinking mode=coach` and `/ux-design` for structured user research. The nine Design Thinking methods, including interview planning, environmental observation, and input synthesis, complement `/rpi phase=research` with empathy-driven requirements gathering. See the [Design Thinking documentation](../../design-thinking/) for method details.

## Starter Prompts

```text
/rpi phase=research Research best practices for container orchestration with
Kubernetes, focusing on namespace isolation for multi-tenant environments,
resource quota configuration, and secret management approaches like external
secrets operator vs sealed secrets.
```

```text
/requirements mode=brd Create a business requirements document for the customer
onboarding portal. Target enterprise customers with 500+ seats, with the
objective of reducing onboarding time from 2 weeks to 3 days. Include
integration requirements for existing SSO and billing systems and SOC 2 Type II
compliance constraints.
```

```text
/security mode=planning Generate a security plan for the /api/payments endpoint
in our customer-facing REST API. Scope the plan to authentication via OAuth 2.0
with Azure AD B2C, PCI DSS compliance for payment tokenization, and a security
model covering injection and broken access control. Exclude infrastructure and
network-level controls.
```

```text
/supply-chain mode=posture Assess this repository's supply chain security
posture against the OpenSSF Scorecard.
```

```text
/responsible-ai mode=planning Assess the responsible AI risks for this project
based on the security plan.
```

## Stage Outputs and Next Stage

Discovery produces BRDs, research summaries, security plans, data specifications, architecture decision records, supply chain security assessments, and RAI assessments. Transition to [Stage 3: Product Definition](product-definition) when the BRD is complete (handoff at `docs/project-planning/`). TPMs who have a sufficient BRD can skip directly to [Stage 4: Decomposition](decomposition).

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
