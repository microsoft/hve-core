---
title: ai-evaluation
description: "Design and validate evaluation datasets and supporting guides for AI systems, conversational agents, and retrieval-grounded assistants, covering scoping interviews, difficulty and user-population distributions, dataset contracts, sample review, and metric and tooling selection."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - data
  - ai-evaluation
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                           |
|-------------|---------------------------------------------------------------------------------|
| Kind        | skill                                                                           |
| Source      | `.github/plugins/planning/skills/data/ai-evaluation`                            |
| Invocation  | Invoked directly as `/ai-evaluation`, or loaded on demand by referencing agents |
| Interactive | No                                                                              |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Design and validate evaluation datasets and supporting guides for AI systems, conversational agents, and retrieval-grounded assistants, covering scoping interviews, difficulty and user-population distributions, dataset contracts, sample review, and metric and tooling selection.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/ai-evaluation` (or let an agent load it on demand) when designing or validating evaluation datasets for response-producing AI systems such as conversational agents and RAG assistants.

It supports scoping interviews (`mode=scope`), JSON/CSV dataset generation (`mode=generate`), deterministic validation (`mode=validate`), representative sample review (`mode=review`), and evaluation guide and metric planning (`mode=metrics`). For trained-model predictive evaluation, use [`data-science`](data-science) (`mode=ml`) instead.

## Example usage

Invoke `/ai-evaluation` with a mode and target system to begin a scoping interview or generate an evaluation dataset:

```text
/ai-evaluation mode=scope system=support-rag-assistant scope an evaluation dataset for customer policy Q&A
```
