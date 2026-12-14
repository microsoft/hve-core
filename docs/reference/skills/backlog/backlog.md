---
title: backlog
description: "Plan, decompose, groom, and execute backlog work across Azure DevOps, GitHub, and Jira with platform resolution, three-tier autonomy, content sanitization guards, and isolated single-tracker execution."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - backlog
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                  |
|-------------|----------------------------------------------------------------------------------------|
| Kind        | skill                                                                                  |
| Source      | `.github/plugins/delivery/skills/backlog/backlog`                                      |
| Invocation  | Invoked directly as `/backlog`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                     |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Plan, decompose, groom, and execute backlog work across Azure DevOps, GitHub, and Jira with platform resolution, three-tier autonomy, content sanitization guards, and isolated single-tracker execution.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/backlog` when discovering, planning, decomposing, grooming, or executing work items across Azure Boards, GitHub Issues, or Jira. Because model invocation is disabled, invoke `/backlog` explicitly so external tracker reads and mutations happen only on request with dry-run previews and content sanitization guards.

## Example usage

Invoke `/backlog` with a mode and target tracker, for example decomposing a PRD into an issue hierarchy or running a dry-run sprint triage before writing any changes:

```text
/backlog mode=plan github triage open issues for the upcoming sprint
```
