---
title: Security Framework Assessor
description: "Explicit-dispatch only (invoked by the security or code-review skill; do not invoke autonomously): read-only defensive security checklist evaluation for one assigned framework against source, diff, or design plans. Complexity: medium to high (use medium reasoning for single-checklist diff scans; high reasoning with long_context for full-repo audits)."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - agent
  - security
  - security-assessor
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                   |
|-------------|-----------------------------------------------------------------------------------------|
| Kind        | agent                                                                                   |
| Source      | `.github/plugins/trust-and-safety/agents/security/subagents/security-assessor.agent.md` |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly)                |
| Interactive | No                                                                                      |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the security or code-review skill; do not invoke autonomously): read-only defensive security checklist evaluation for one assigned framework against source, diff, or design plans. Complexity: medium to high (use medium reasoning for single-checklist diff scans; high reasoning with long_context for full-repo audits).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`security`](../../../skills/security/) skill (and [`code-review`](../../../skills/coding-standards/code-review) when security checklists apply) dispatches `Security Framework Assessor` for read-only, isolated evaluation of a single assigned defensive security checklist against source files, diffs, or design plans.

## Example usage

Invoke `/security` in review mode on a target directory or diff; the skill dispatches `Security Framework Assessor` per applicable checklist:

```text
/security mode=review scope=src/auth review authentication and session handling against OWASP ASVS
```
