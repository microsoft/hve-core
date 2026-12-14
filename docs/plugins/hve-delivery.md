---
title: Git workflows, multi-platform backlogs, documentation, investigation, and coding standards
description: Manage local Git, pull and merge requests, Azure DevOps/GitHub/Jira backlogs, repository documentation, operational investigation, and language coding standards with hve-delivery.
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-13
ms.topic: how-to
keywords:
  - Copilot plugin
  - hve-delivery
  - git-workflow
  - backlog
  - documentation
  - investigation
  - root-cause-analysis
  - incident-triage
  - postmortem
  - coding-standards
---

Use `/git-workflow` for workstation Git setup, Conventional Commits, branch merges and rebases, GitHub and Azure DevOps pull requests, Azure Pipelines build inspection, GitLab merge requests and pipelines, and PR reference XML generation.

Use `/backlog` to plan, decompose PRDs, groom GitHub issues, and apply reviewed handoffs across Azure DevOps, GitHub, and Jira.
Use `/documentation` to audit, detect drift in, validate, author, and configure spell-checking for repository documentation.
Use `/investigation` for operational incident triage, falsifiable root cause analysis, statistical cohort testing, and postmortem reporting.
The plugin also ships language coding-standard and Markdown writing instructions automatically scoped by file type.

## Install

Register the `microsoft/hve-core` marketplace once, then run:

```bash
copilot plugin install hve-delivery@hve-core
```

In VS Code, choose `hve-delivery` in the same marketplace. Pair with [`hve-base`](hve-base) for RPI workflows, HVE Builder, and code review if useful; no companion install is required. If you already use [All](hve-core), it contains this topic.

See [Git Workflow](../reference/skills/git/git-workflow), [Backlog](../reference/skills/backlog/), [Documentation](../reference/skills/documentation/), or [Investigation](../reference/skills/investigation/) for an entry point.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
