---
title: "Stage 9: Operations"
description: Monitor production systems, respond to incidents, and maintain documentation post-delivery
sidebar_position: 10
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - operations
  - monitoring
  - incidents
  - maintenance
estimated_reading_time: 6
---

## Overview

Operations covers the ongoing lifecycle after delivery, including incident triage and root cause analysis, documentation maintenance, AI customization refinement, and system monitoring.

## When You Enter This Stage

You enter Operations after completing the final sprint delivery in [Stage 8: Delivery](delivery).

> [!NOTE]
> Prerequisites: Production deployment complete. Monitoring and alerting configured.

## Available Tools

### Auto-Activated Instructions

| Instruction     | Activates On | Purpose                             |
|-----------------|--------------|-------------------------------------|
| `writing-style` | `**/*.md`    | Enforces voice and tone conventions |
| `markdown`      | `**/*.md`    | Enforces Markdown formatting rules  |
| `hve-builder`   | AI artifacts | Enforces authoring standards        |

### Skills

| Skill           | How to Invoke                                                                          | Purpose                                                                       |
|-----------------|----------------------------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `investigation` | `/investigation mode=triage` (or `mode=rca`, `mode=postmortem`)                        | Formal outage triage, falsifiable RCA, and postmortems (direct `/slash` only) |
| `documentation` | `/documentation mode=audit` (or `drift`, `validate`, `author`, `spell-check`)          | Audit, detect drift in, validate, author, and spell-check documentation       |
| `hve-builder`   | `/hve-builder mode=review` (or `improve`, `refactor`, `validate`, `conformance-tests`) | Maintain operational AI artifacts and Vally conformance tests                 |
| `rpi`           | `/rpi phase=research`                                                                  | Investigate decision-critical operational evidence gaps                       |

> [!NOTE]
> `/investigation` sets `disable-model-invocation: true`, so Copilot does not
> trigger it automatically. Invoke it directly with `/investigation mode=triage`,
> `/investigation mode=rca`, or `/investigation mode=postmortem` (or
> `/hve-core:investigation` / `/hve-delivery:investigation` in VS Code). When
> evidence collection requires isolation, `/investigation` dispatches the
> read-only `Investigation Evidence Collector` subagent automatically. If
> evidence confirms or strongly indicates a security breach, unauthorized
> access, or credential compromise, stop operational triage or RCA immediately
> and escalate to human-led security incident command.

## Role-Specific Guidance

SREs lead Operations, handling incident response and system monitoring. Tech Leads contribute to architecture-level maintenance decisions. Engineers address hotfixes and ongoing code maintenance.

* [SRE/Operations Guide](../roles/sre-operations)
* [Tech Lead Guide](../roles/tech-lead)
* [Engineer Guide](../roles/engineer)

## Starter Prompts

### Incident Triage and Root Cause Analysis

```text
/investigation mode=triage Users are reporting 504 Gateway Timeout errors on
the /api/v2/orders endpoint in East US 2. Errors started at 14:32 UTC after
the App Service scaled down during a scheduled maintenance window. Severity 2.
```

### Documentation Maintenance

```text
/documentation mode=validate Scope docs, focus accuracy.
```

```text
/documentation mode=drift Scan docs/getting-started/ for accuracy against
current scripts/ and .github/ artifacts. Several install scripts changed in the
v3.2 release and the setup guides may reference outdated flags or file paths.
```

### AI Artifact Refinement

```text
/hve-builder mode=review targets=.github/plugins/delivery/skills/investigation/investigation/SKILL.md
Evaluate its activation, operational safeguards, output contract, and host
compatibility.
```

After review, use `/hve-builder mode=improve` or `mode=refactor` only when source
changes are approved. To create a new skill or instruction from an existing
implementation file, use `/hve-builder mode=create`:

```text
/hve-builder mode=create Create a scoped instruction file from
src/api/handlers/search.py documenting query parsing, pagination, and response
envelope patterns.
```

### Operational Continuity

Resume operational work from the artifacts owned by the active workflow. For
incident triage or root cause analysis, invoke `/investigation` directly again
after compaction (because `disable-model-invocation: true` blocks model
re-activation), reopen the isolated checkpoint or incident report, renew
approvals, and continue from its recorded status and next actions. Escalate
confirmed security breaches to human-led security incident command rather
than continuing operational RCA. For documentation work, resume from the
documentation workflow's session record and target files. For HVE Builder,
resume from its author, review, behavior, and validation evidence.

## Stage Outputs and Next Stage

Operations produces updated documentation, incident reports, refined customization artifacts, and maintenance records. When a hotfix is needed, transition back to [Stage 6: Implementation](implementation) to address the issue through `/rpi`.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
