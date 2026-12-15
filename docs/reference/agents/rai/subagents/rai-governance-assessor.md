---
title: RAI Governance Assessor
description: "Explicit-dispatch only (invoked by the responsible-ai or code-review skill; do not invoke autonomously): read-only technical governance evaluation of AI system architecture, code, or design plans against one assigned Responsible AI framework reference. Complexity: high (prefer flagship family model, high reasoning, and long_context for cross-component AI governance reviews)."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - agent
  - rai
  - rai-governance-assessor
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                    |
|-------------|------------------------------------------------------------------------------------------|
| Kind        | agent                                                                                    |
| Source      | `.github/plugins/trust-and-safety/agents/rai/subagents/rai-governance-assessor.agent.md` |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly)                 |
| Interactive | No                                                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the responsible-ai or code-review skill; do not invoke autonomously): read-only technical governance evaluation of AI system architecture, code, or design plans against one assigned Responsible AI framework reference. Complexity: high (prefer flagship family model, high reasoning, and long_context for cross-component AI governance reviews).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`responsible-ai`](../../../skills/rai/responsible-ai) skill (and [`code-review`](../../../skills/coding-standards/code-review) when AI system changes are reviewed) dispatches `RAI Governance Assessor` for read-only, isolated evaluation of AI architecture, code, or design plans against an assigned Responsible AI framework reference.

## Example usage

Invoke `/responsible-ai` in review mode on an AI component; the skill dispatches `RAI Governance Assessor` to evaluate technical governance controls:

```text
/responsible-ai mode=review scope=src/agents/classifier assess NIST AI RMF governance and EU AI Act screening
```
