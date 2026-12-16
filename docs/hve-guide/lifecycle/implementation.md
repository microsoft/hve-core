---
title: "Stage 6: Implementation"
description: Build features, write code, and create content with the full suite of AI-assisted development tools
sidebar_position: 7
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - implementation
  - coding
  - RPI
  - development
estimated_reading_time: 8
---

## Overview

Implementation has the broadest tooling surface in the project lifecycle. This stage covers coding, content creation, AI customization authoring, data analysis, and infrastructure work. The `/rpi` skill keeps Research, Plan, Implement, Review, and Follow-up distinct while providing structured execution guidance for complex tasks.

## When You Enter This Stage

You enter Implementation after completing [Stage 5: Sprint Planning](sprint-planning) with assigned work items. You also re-enter this stage from [Stage 7: Review](review) when rework is needed, from [Stage 8: Delivery](delivery) at the start of each new sprint, or from [Stage 9: Operations](operations) for hotfixes.

> [!NOTE]
> Prerequisites: Sprint planned with assigned work items. Development environment configured from [Stage 1: Setup](setup). In VS Code with a plugin installed, add the plugin prefix (such as `/hve-core:rpi` or `/hve-base:rpi`).

## Available Tools

### Auto-Activated Instructions

HVE Core ships eight distributable workflow, documentation, and governance instructions that activate automatically based on file path. Add project-specific language instructions under your own repository's `.github/instructions/` folder when your team needs repo-specific rules:

| Instruction                 | Activates On                             | Purpose                                            |
|-----------------------------|------------------------------------------|----------------------------------------------------|
| `markdown`                  | `**/*.md`                                | Markdown formatting rules                          |
| `writing-style`             | `**/*.md`                                | Voice and tone conventions                         |
| `hve-builder`               | AI artifacts (`SKILL.md`, `*.agent.md`)  | Customization authoring conventions                |
| `copilot-tracking`          | `.copilot-tracking/**`                   | Tracking workspace file organization               |
| `copilot-tracking-location` | Tracking discovery paths                 | Tracking workspace discovery and location rules    |
| `backlog-guardrails`        | Backlog workflow files                   | Guarded mutation and sanitization rules            |
| `telemetry-overlay`         | Observable service and telemetry changes | OpenTelemetry semantic conventions and foundations |
| `vex-standards`             | OpenVEX documents                        | OpenVEX v0.2.0 mutation and status logic           |

### Skills

| Skill                           | How to Invoke                                 | Purpose                                                                 |
|---------------------------------|-----------------------------------------------|-------------------------------------------------------------------------|
| `rpi`                           | `/rpi phase=full`                             | Coordinate the complete resumable RPI lifecycle with optional canvas    |
| `rpi`                           | `/rpi phase=research`                         | Close a demonstrated evidence gap                                       |
| `rpi`                           | `/rpi phase=plan` (optional `phase=critique`) | Create a task-centered plan and independent critique                    |
| `rpi`                           | `/rpi phase=implement`                        | Execute approved work and record change evidence                        |
| `rpi`                           | `/rpi phase=review` (optional `phase=refine`) | Reconcile implementation evidence and route follow-up                   |
| `data-science`                  | `/data-science mode=analysis` (or `mode=ml`)  | Produce EDA notebooks, dashboards, and ML experiments                   |
| `data-engineering`              | `/data-engineering mode=dataops`              | Implement Bronze/Silver/Gold pipeline code and DataOps invariants       |
| `hve-builder`                   | `/hve-builder mode=create` (or `improve`)     | Author or refine instructions, subagents, skills, and conformance tests |
| `presentation-media-production` | `/presentation-media-production mode=gif`     | Convert video captures to optimized GIFs and demo media                 |
| `git-workflow`                  | `/git-workflow mode=commit`                   | Stage selected paths and commit with conventional messages              |

## Role-Specific Guidance

Engineers are the primary users of Implementation, spending the majority of their engagement time here. Tech Leads contribute architecture-sensitive implementations. Data Scientists use notebook and dashboard workflows. SREs handle infrastructure code. New Contributors start with guided tasks.

* [Engineer Guide](../roles/engineer)
* [Tech Lead Guide](../roles/tech-lead)
* [Data Scientist Guide](../roles/data-scientist)
* [SRE/Operations Guide](../roles/sre-operations)
* [New Contributor Guide](../roles/new-contributor)

## Starter Prompts

### Full RPI Workflow

Invoke `/rpi phase=full` (`/hve-core:rpi phase=full` or `/hve-base:rpi phase=full` in VS Code):

```text
/rpi phase=full Implement the pagination logic for the /api/v2/search endpoint.
Add cursor-based pagination with a default page size of 50 and a maximum of 200
results per request. Follow the existing pagination pattern in
src/api/handlers/list-resources.py.
```

### Step-by-Step RPI Phases

Use single-phase invocations when you want explicit boundaries between phases:

```text
/rpi phase=research Investigate how the existing list-resources handler in
src/api/handlers/list-resources.py implements pagination. Identify the
cursor encoding strategy, default and maximum page sizes, and response
envelope structure.
```

After research completes, plan the implementation:

```text
/rpi phase=plan Create an implementation plan for adding cursor-based
pagination to the /api/v2/search endpoint following the patterns documented in
the research output.
```

Execute the plan:

```text
/rpi phase=implement Build the webhook delivery system following the task goals,
targets, dependencies, and acceptance criteria in
.copilot-tracking/plans/2026-07-13/webhook-delivery-plan.md. Start with P01.
```

Produce data analysis notebooks and dashboards with `/data-science`:

```text
/data-science mode=analysis Create a data analysis notebook for the Q4 sales
transactions dataset in data/sales-q4-2025.parquet. Include data quality
assessment, revenue trend analysis by product category and region, and customer
cohort segmentation using RFM scoring.
```

After implementation, validate the changes:

```text
/rpi phase=review Validate the pagination implementation against the plan.
Check cursor encoding, page size limits, response envelope consistency,
and error handling for invalid cursor values.
```

## Stage Outputs and Next Stage

Implementation produces source code, documentation, notebooks, dashboards, customization artifacts, and infrastructure definitions. Transition to [Stage 7: Review](review) when implementation is complete. Use `/clear` to reset context before starting the review cycle if accumulated history no longer serves the review.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
