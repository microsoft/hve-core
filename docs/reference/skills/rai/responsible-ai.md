---
title: responsible-ai
description: "Responsible AI six-phase planning, NIST AI RMF 1.0 governance, EU AI Act technical screening, AI STRIDE review, impact assessment, and backlog handoff."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - rai
  - responsible-ai
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                         |
|-------------|-----------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                         |
| Source      | `.github/plugins/security/skills/rai/responsible-ai`                                          |
| Invocation  | Invoked directly as `/responsible-ai`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                            |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Responsible AI six-phase planning, NIST AI RMF 1.0 governance, EU AI Act technical screening, AI STRIDE review, impact assessment, and backlog handoff.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/responsible-ai` to run six-phase Responsible AI planning (`mode=planning`), dispatch [`RAI Governance Assessor`](../../agents/rai/subagents/rai-governance-assessor) and [`Security Finding Verifier`](../../agents/security/subagents/security-verifier) for NIST AI RMF 1.0, EU AI Act, and AI STRIDE reviews (`mode=review`), or facilitate collaborative Mural governance workshops (`mode=mural`).

Because model invocation is disabled, invoke `/responsible-ai` explicitly when running AI governance reviews or impact assessments.

## Example usage

Invoke `/responsible-ai` with a mode and scope to evaluate an AI system against Responsible AI governance frameworks:

```text
/responsible-ai mode=review scope=src/rag-pipeline evaluate NIST AI RMF controls and EU AI Act risk tier
```
