---
title: data-science
description: "Coach data-science workstreams and author validated data/ML feasibility studies with PRD handoffs, EDA notebooks and analytical dashboards, ML experimentation setups and readiness checklists, problem-class framing, and Minimum Viable Experiment (MVE) design."
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - data
  - data-science
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/planning/skills/data/data-science`                            |
| Invocation  | Invoked directly as `/data-science`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Coach data-science workstreams and author validated data/ML feasibility studies with PRD handoffs, EDA notebooks and analytical dashboards, ML experimentation setups and readiness checklists, problem-class framing, and Minimum Viable Experiment (MVE) design.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/data-science` (or let an agent load it on demand) to coach data-science engagements (`mode=coach`), author validated data/ML feasibility studies with PRD handoffs (`mode=feasibility`), or build EDA notebooks and analytical dashboards (`mode=analysis`).

It also supports ML experimentation and readiness checks (`mode=ml`), problem-class framing (`mode=problem-framing`), and Minimum Viable Experiment design (`mode=experiment`). For generative AI assistant evaluation datasets, use [`ai-evaluation`](ai-evaluation) instead.

## Example usage

Invoke `/data-science` with a mode and subject to author a feasibility study or design an experiment:

```text
/data-science mode=feasibility subject=churn-prediction assess data readiness and define success metrics
```
