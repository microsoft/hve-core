---
title: security
description: "Application security planning, STRIDE threat modeling, TM7 generation, plan-drift correlation, defensive framework reviews, and GitHub code-scanning alert triage."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - security
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                   |
|-------------|-----------------------------------------------------------------------------------------|
| Kind        | skill                                                                                   |
| Source      | `.github/plugins/security/skills/security/security`                                     |
| Invocation  | Invoked directly as `/security`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                      |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Application security planning, STRIDE threat modeling, TM7 generation, plan-drift correlation, defensive framework reviews, and GitHub code-scanning alert triage.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/security` for application security planning (`mode=planning`), defensive framework reviews dispatching [`Security Framework Assessor`](../../agents/security/subagents/security-assessor) and [`Security Finding Verifier`](../../agents/security/subagents/security-verifier) (`mode=review`), plan-drift correlation (`mode=drift`), STRIDE/TM7 threat modeling (`mode=tm7`), or GitHub code-scanning alert triage (`mode=code-scanning`).

Because model invocation is disabled, invoke `/security` explicitly for structured security reviews and threat models.

## Example usage

Invoke `/security` with a mode and scope to run a checklist review, generate a TM7 threat model, or triage alerts:

```text
/security mode=review scope=src/api/payments assess input validation, authz, and secret handling
```
