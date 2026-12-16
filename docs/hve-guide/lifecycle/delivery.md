---
title: "Stage 8: Delivery"
description: Merge approved changes, verify builds, and update tracking systems for release
sidebar_position: 9
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - delivery
  - merge
  - release
  - deployment
estimated_reading_time: 6
---

## Overview

Delivery takes approved pull requests through merge, build verification, and work item updates. This stage closes the loop between implementation and tracking systems, ensuring that completed work is accurately reflected across all project management surfaces.

## When You Enter This Stage

You enter Delivery after [Stage 7: Review](review) with an approved pull request.

> [!NOTE]
> Prerequisites: PR approved, CI checks passing, no merge conflicts.

## Available Tools

### Skills

| Skill          | How to Invoke                  | Purpose                                        |
|----------------|--------------------------------|------------------------------------------------|
| `git-workflow` | `/git-workflow mode=merge`     | Integrate local branches and resolve conflicts |
| `git-workflow` | `/git-workflow mode=build-ado` | Check Azure Pipelines build status and logs    |
| `git-workflow` | `/git-workflow mode=gitlab`    | Check GitLab merge requests and pipelines      |
| `backlog`      | `/backlog mode=execute run`    | Apply reviewed work item and backlog updates   |

### Auto-Activated Instructions

| Instruction          | Activates On                        | Purpose                                                  |
|----------------------|-------------------------------------|----------------------------------------------------------|
| `backlog-guardrails` | Files under a backlog tracking root | Requires the `backlog` skill before any tracker mutation |

Backlog conventions, the Azure DevOps pull request protocol, and GitHub community communication templates live inside `/backlog` and `/git-workflow` and load on demand when activated.

## Role-Specific Guidance

Engineers merge their approved PRs and verify builds. TPMs update work item status and close sprint tasks. SREs validate deployment pipelines and monitor post-merge build health. Data Scientists package notebooks, dashboards, and documentation for stakeholders.

* [Engineer Guide](../roles/engineer)
* [TPM Guide](../roles/tpm)
* [SRE/Operations Guide](../roles/sre-operations)
* [Data Scientist Guide](../roles/data-scientist)

## Starter Prompts

```text
/git-workflow mode=merge operation=merge branch=origin/main
```

This integrates `origin/main` into the current local branch. It does not merge a hosted PR or
authorize publishing. To request publication too, explicitly name the intended ordinary push, for
example: "After integrating, push this feature branch to its established origin upstream."
That consent covers the requested integration result without repeated approval. A rejected normal
push never authorizes force-pushing. Hosted PR merging remains a separate platform action subject
to repository checks and approval.

```text
/git-workflow mode=build-ado Check the Azure DevOps build status for the current branch's pull request.
```

```text
/backlog mode=execute run
```

## Stage Outputs and Next Stage

Delivery produces merged code on the target branch, updated work items, and verified build results. Transition to [Stage 6: Implementation](implementation) for the next sprint, or to [Stage 9: Operations](operations) when the final sprint is complete.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
