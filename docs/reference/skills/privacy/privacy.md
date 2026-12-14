---
title: privacy
description: "Privacy planning, data mapping, DPIA threshold gating, Privacy by Design (PbD) technical control reviews, retention/disposal checks, and cross-jurisdictional standards mapping."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - privacy
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                  |
|-------------|----------------------------------------------------------------------------------------|
| Kind        | skill                                                                                  |
| Source      | `.github/plugins/security/skills/privacy/privacy`                                      |
| Invocation  | Invoked directly as `/privacy`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                     |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Privacy planning, data mapping, DPIA threshold gating, Privacy by Design (PbD) technical control reviews, retention/disposal checks, and cross-jurisdictional standards mapping.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/privacy` to run six-phase privacy planning (`mode=planning`), dispatch [`Privacy Control Assessor`](../../agents/privacy/subagents/privacy-control-assessor) for Privacy by Design code and configuration reviews (`mode=review`), evaluate DPIA thresholds (`mode=dpia`), or check retention and disposal schedules (`mode=retention`). Because model invocation is disabled, invoke `/privacy` explicitly when initiating privacy assessments or backlog handoffs.

## Example usage

Invoke `/privacy` with a mode and scope to review code controls or assess DPIA thresholds:

```text
/privacy mode=review scope=src/analytics check PII minimization, consent gating, and retention controls
```
