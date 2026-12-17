# Stage 6: Implementation

## Overview

Implementation covers coding, content creation, AI customization authoring, data analysis, and infrastructure work. `/rpi` uses a Plan-first core flow (`Plan -> Implement -> Review -> Follow-up`) backed by durable `.copilot-tracking/` artifacts, pulling in optional Research, Challenge, Critique, and Refine phases only when the task needs them.

## When You Enter This Stage

You enter Implementation after completing [Stage 5: Sprint Planning](sprint-planning) with assigned work items. You also re-enter this stage from [Stage 7: Review](review) when rework is needed, from [Stage 8: Delivery](delivery) at the start of each new sprint, or from [Stage 9: Operations](operations) for hotfixes.

> [!NOTE]
> Prerequisites: Sprint planned with assigned work items. Development environment configured from [Stage 1: Setup](setup). In VS Code with a plugin installed, add the plugin prefix (such as `/hve-core:rpi` or `/hve-base:rpi`).

## Available Tools

### Auto-Activated Instructions

HVE Core ships distributable workflow, documentation, and governance instructions that activate automatically based on file path. It does not ship automatic programming-language rule sets. Add language conventions under your own repository's `.github/instructions/` directory when needed:

| Instruction                 | Plugin                 | Activates On                                                             | Purpose                                            |
|-----------------------------|------------------------|--------------------------------------------------------------------------|----------------------------------------------------|
| `copilot-tracking`          | `hve-base`             | `.copilot-tracking/{research,plans,changes,reviews,...}/**`              | Tracking workspace file organization               |
| `copilot-tracking-location` | `hve-base`             | `**/.copilot-tracking/**`                                                | Tracking workspace discovery and location rules    |
| `hve-builder`               | `hve-base`             | `**/*.prompt.md`, `**/*.agent.md`, `**/*.instructions.md`, `**/SKILL.md` | Customization authoring conventions                |
| `backlog-guardrails`        | `hve-delivery`         | `**/.copilot-tracking/{workitems,github-issues,jira-issues}/**`          | Guarded mutation and sanitization rules            |
| `markdown`                  | `hve-delivery`         | `**/*.md`                                                                | Markdown formatting rules                          |
| `writing-style`             | `hve-delivery`         | `**/*.md`                                                                | Voice and tone conventions                         |
| `telemetry-overlay`         | `hve-planning`         | Planning, ADR, PRD, DT, review, and changes tracking paths               | OpenTelemetry semantic conventions and foundations |
| `vex-standards`             | `hve-trust-and-safety` | `**/security/vex/**`, `**/.copilot-tracking/security/vex/**`             | OpenVEX v0.2.0 mutation and status logic           |

### Skills

| Skill                           | How to Invoke                                 | Purpose                                                                 |
|---------------------------------|-----------------------------------------------|-------------------------------------------------------------------------|
| `rpi`                           | `/rpi phase=full`                             | Coordinate the complete resumable RPI lifecycle with optional canvas    |
| `rpi`                           | `/rpi phase=plan` (optional `phase=critique`) | Default start: create a task-centered plan and optional critique        |
| `rpi`                           | `/rpi phase=research`                         | Optional on-demand investigation for genuine unknowns                   |
| `rpi`                           | `/rpi phase=implement`                        | Execute approved work and record change evidence                        |
| `rpi`                           | `/rpi phase=review` (optional `phase=refine`) | Fresh-context acceptance reconciliation and optional refinement         |
| `data-science`                  | `/data-science mode=analysis` (or `mode=ml`)  | Produce EDA notebooks, dashboards, and ML experiments                   |
| `data-engineering`              | `/data-engineering mode=dataops`              | Implement Bronze/Silver/Gold pipeline code and DataOps invariants       |
| `hve-builder`                   | `/hve-builder mode=create` (or `improve`)     | Author or refine instructions, subagents, skills, and conformance tests |
| `presentation-media-production` | `/presentation-media-production mode=gif`     | Convert video captures to optimized GIFs and demo media                 |
| `git-workflow`                  | `/git-workflow mode=commit`                   | Stage selected paths and commit with conventional messages              |

## Role-Specific Guidance

Engineers spend the majority of their engagement time here. Tech Leads contribute architecture-sensitive implementations. Data Scientists use notebook and dashboard workflows. SREs handle infrastructure code. New Contributors start with guided tasks.

* [Engineer Guide](../roles/engineer)
* [Tech Lead Guide](../roles/tech-lead)
* [Data Scientist Guide](../roles/data-scientist)
* [SRE / Operations Guide](../roles/sre-operations)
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

### Single-Phase RPI Runs

Use single-phase invocations when you want explicit boundaries between phases. Start in Plan by default, and invoke Research only when genuine unknowns cannot be settled from local files:

```text
/rpi phase=plan Create an implementation plan for adding cursor-based
pagination to the /api/v2/search endpoint following the existing pattern in
src/api/handlers/list-resources.py.
```

If an external library or unfamiliar subsystem needs deeper investigation first, invoke optional Research:

```text
/rpi phase=research Investigate cursor encoding options and pagination envelope
constraints across src/api/handlers/.
```

Execute an approved plan:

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

After implementation, validate the changes in fresh context:

```text
/rpi phase=review Validate the pagination implementation against the plan.
Check cursor encoding, page size limits, response envelope consistency,
and error handling for invalid cursor values.
```

## Stage Outputs and Next Stage

Implementation produces source code, documentation, notebooks, dashboards, customization artifacts, and infrastructure definitions. Transition to [Stage 7: Review](review) when implementation is complete. Use `/clear` to reset context before starting review if accumulated history no longer serves the task.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
