---
title: Privacy Control Assessor
description: "Explicit-dispatch only (invoked by the privacy or code-review skill; do not invoke autonomously): read-only architecture, configuration, and code review for data-minimization, retention, consent, and privacy-by-design technical controls. Complexity: medium to high (use medium reasoning for diff/single-principle checks; high reasoning with long_context for full-repo or multi-document data-flow reviews)."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - agent
  - privacy
  - privacy-control-assessor
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                         |
|-------------|-----------------------------------------------------------------------------------------------|
| Kind        | agent                                                                                         |
| Source      | `.github/plugins/trust-and-safety/agents/privacy/subagents/privacy-control-assessor.agent.md` |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly)                      |
| Interactive | No                                                                                            |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the privacy or code-review skill; do not invoke autonomously): read-only architecture, configuration, and code review for data-minimization, retention, consent, and privacy-by-design technical controls. Complexity: medium to high (use medium reasoning for diff/single-principle checks; high reasoning with long_context for full-repo or multi-document data-flow reviews).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`privacy`](../../../skills/privacy/) skill (and [`code-review`](../../../skills/coding-standards/code-review) when privacy-sensitive changes are reviewed) dispatches `Privacy Control Assessor` for read-only, isolated inspection of architecture, configuration, and code against data-minimization, retention, consent, and Privacy by Design controls.

## Example usage

Invoke `/privacy` in review mode on a service or pull request diff; the skill dispatches `Privacy Control Assessor` automatically:

```text
/privacy mode=review scope=src/telemetry evaluate PII collection and retention controls
```
