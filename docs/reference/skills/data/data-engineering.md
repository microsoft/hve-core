---
title: data-engineering
description: "Create and validate DS_CATALOG_V1 data catalogs, apply DataOps Bronze/Silver/Gold tier and pipeline invariants, write DS/MLOps tests and drift observability, and run user-gated synthetic dataset generation with SYNTHETIC_DATA_OPERATION_V1 preflight validation."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - data
  - data-engineering
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                              |
|-------------|------------------------------------------------------------------------------------|
| Kind        | skill                                                                              |
| Source      | `.github/plugins/planning/skills/data/data-engineering`                            |
| Invocation  | Invoked directly as `/data-engineering`, or loaded on demand by referencing agents |
| Interactive | No                                                                                 |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Create and validate DS_CATALOG_V1 data catalogs, apply DataOps Bronze/Silver/Gold tier and pipeline invariants, write DS/MLOps tests and drift observability, and run user-gated synthetic dataset generation with SYNTHETIC_DATA_OPERATION_V1 preflight validation.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/data-engineering` (or let an agent load it on demand) to author and validate `DS_CATALOG_V1` data catalogs (`mode=catalog`), apply DataOps Bronze/Silver/Gold tier and pipeline invariants (`mode=dataops`), write DS/MLOps tests (`mode=testing`), configure drift observability (`mode=observability`), or run user-gated synthetic dataset generation (`mode=synth-data`, which requires explicit user request and `SYNTHETIC_DATA_OPERATION_V1` preflight validation).

## Example usage

Invoke `/data-engineering` with a mode and subject to build a data catalog or apply DataOps validation rules:

```text
/data-engineering mode=catalog subject=orders-lakehouse inventory tables, relationships, and privacy citations
```
