---
title: documentation
description: "Audit, detect drift in, validate, author, and configure spell-checking for repository documentation with local-safe verification and specialist planner escalation."
sidebar_position: 12
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - documentation
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                           |
|-------------|---------------------------------------------------------------------------------|
| Kind        | skill                                                                           |
| Source      | `plugins/delivery/skills/documentation`                                         |
| Invocation  | Invoked directly as `/documentation`, or loaded on demand by referencing agents |
| Interactive | No                                                                              |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Audit, detect drift in, validate, author, and configure spell-checking for repository documentation with local-safe verification and specialist planner escalation.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/documentation` (or ask naturally) when auditing repository documentation for coverage and drift, validating doc builds and links, authoring guides or reference pages, or configuring `cspell` spell-checking. Escalate to specialist skills for security threat models, architecture decisions, or formal requirements documents.

## Example usage

Invoke `/documentation` with the target mode to run a drift audit or configure repository spell-checking:

```text
/documentation mode=drift check docs/getting-started against current CLI commands
```
