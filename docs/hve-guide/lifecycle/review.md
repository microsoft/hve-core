---
title: "Stage 7: Review"
description: Validate implementations through code review, PR management, and quality assessment
sidebar_position: 8
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - review
  - pull request
  - code review
  - quality
estimated_reading_time: 6
---

## Overview

Review validates that implementations meet acceptance criteria and quality standards before delivery. `/rpi phase=review` reconciles the task-centered plan, critique dispositions, plan updates, changes, and validation evidence before routing open work. For standalone PR, branch, commit, or local diff reviews outside an RPI plan, `/code-review` provides functional-first code review with opt-in non-functional vectors and the optional Code Review canvas (`hve-core-code-review`).

## When You Enter This Stage

You enter Review after completing implementation work in [Stage 6: Implementation](implementation).

> [!NOTE]
> Prerequisites: In-scope implementation is reviewable, with the plan, changes, and validation evidence available. Commit after the review outcome is conformant or explicitly accepted. Use `/clear` to reset context when a fresh conversation will improve evidence reconciliation.

## Available Tools

### Review Skills

| Skill              | How to Invoke                                                        | Purpose                                                                                              |
|--------------------|----------------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| `rpi`              | `/rpi phase=review` (and optional `/rpi phase=refine`)               | Fresh-context acceptance review against the approved RPI plan and optional subtractive refinement    |
| `code-review`      | `/code-review`                                                       | Standalone functional-first review of PRs, branches, commits, or local diffs with Code Review canvas |
| `hve-builder`      | `/hve-builder mode=review` (or `mode=validate`, `conformance-tests`) | Review, validate, or write Vally conformance tests for instructions, subagents, and skills           |
| `data-engineering` | `/data-engineering mode=testing`                                     | Validate data pipelines, drift observability, and dashboard outputs                                  |
| `ai-evaluation`    | `/ai-evaluation mode=validate` (or `mode=review`)                    | Validate AI evaluation datasets and review sample quality                                            |
| `documentation`    | `/documentation mode=validate` (or `mode=audit`, `mode=drift`)       | Audit, detect drift in, and validate documentation                                                   |
| `security`         | `/security mode=review` (or `mode=drift`, `mode=code-scanning`)      | Defensive security review, plan-drift correlation, and code-scanning alert triage                    |
| `accessibility`    | `/accessibility mode=review` (or `mode=probe`)                       | WCAG, ARIA, and Section 508 review and runtime accessibility probes                                  |

### Pull Request and Commit Skills

| Skill          | How to Invoke                  | Purpose                                                                              |
|----------------|--------------------------------|--------------------------------------------------------------------------------------|
| `git-workflow` | `/git-workflow mode=commit`    | Stage selected paths and commit using Conventional Commits (or message-only)         |
| `git-workflow` | `/git-workflow mode=pr-github` | Create a GitHub pull request for current changes                                     |
| `git-workflow` | `/git-workflow mode=pr-ado`    | Prepare or create an Azure Repos pull request with optional work items and reviewers |
| `git-workflow` | `/git-workflow mode=gitlab`    | Create or inspect GitLab merge requests and pipelines                                |

## Role-Specific Guidance

Engineers submit work for review and participate as peer reviewers. Tech Leads serve as primary reviewers, evaluating architecture alignment and code quality. Data Scientists review notebooks and dashboard outputs. Security Architects validate implementation against security requirements and compliance standards.

* [Engineer Guide](../roles/engineer)
* [Tech Lead Guide](../roles/tech-lead)
* [Data Scientist Guide](../roles/data-scientist)
* [Security Architect Guide](../roles/security-architect)

## Starter Prompts

### Implementation Review

```text
/rpi phase=review Review today's changes to the authentication service against
.copilot-tracking/plans/2025-01-15/auth-refactor-plan.md. Reconcile the Pxx
and Pxx-Txx goals, task-local acceptance criteria, completion evidence, and
validation on the new endpoints.
```

```text
/rpi phase=review plan=.copilot-tracking/plans/2025-01-15/pagination-plan.md changes=.copilot-tracking/changes/2025-01-15/pagination-changes.md research=.copilot-tracking/research/2025-01-15/pagination-research.md
```

### Standalone Code Review and Pull Request Workflow

```text
/code-review Review the open PR for the payment processing refactor, focusing
on breaking changes to the /api/payments endpoint. Add vectors=security to
check trust boundaries and credential handling in configuration files.
```

```text
/git-workflow mode=pr-github branch=origin/main
```

```text
/git-workflow mode=pr-ado adoProject=hve-core draft=true base=main Create the
pull request in the hve-core Azure DevOps project and link work items 54321 and
54322.
```

### Dashboard and Pipeline Validation

```text
/data-engineering mode=testing Validate the sensor monitoring dashboard at
src/dashboards/sensor_monitor.py, verifying that readings render within the
range declared for that dataset and all navigation links resolve correctly.
```

### RPI Evidence Reconciliation and Artifact Review

```text
/rpi phase=review Review the API redesign evidence set:
- Plan: .copilot-tracking/plans/2025-01-15/api-redesign-plan.md
- Plan critique: .copilot-tracking/reviews/plans/2025-01-15/api-redesign-plan-critique.md
- Changes: .copilot-tracking/changes/2025-01-15/api-redesign-changes.md

Reconcile requirements, Pxx and Pxx-Txx completion evidence, amendments,
divergences, and validation. Record severity-graded RV-xxx findings and route
each open item.
```

Review a Copilot customization artifact with `/hve-builder`:

```text
/hve-builder mode=review targets=.github/plugins/base/skills/rpi/rpi/SKILL.md
Evaluate activation, lifecycle routing, review requirements, and host
compatibility.
```

### Documentation Review

```text
/documentation mode=validate Scope docs/hve-guide/lifecycle, validation-only,
focus accuracy.
```

## Stage Outputs and Next Stage

Review produces reviewed pull requests with feedback, validation reports, and approval decisions. Transition to [Stage 8: Delivery](delivery) when the PR is approved. Return to [Stage 6: Implementation](implementation) when rework is needed.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
