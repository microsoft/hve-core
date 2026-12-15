---
title: architecture
description: "Author Architecture Decision Records (ADRs), conduct Well-Architected system architecture reviews, model C4 software architectures, render cloud/IaC and data-catalog diagrams, plan performance SLOs and load tests, design ISA-95 edge-to-Azure networks, and apply OpenTelemetry-aligned telemetry foundations."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - planning
  - architecture
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/planning/skills/planning/architecture`                        |
| Invocation  | Invoked directly as `/architecture`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Author Architecture Decision Records (ADRs), conduct Well-Architected system architecture reviews, model C4 software architectures, render cloud/IaC and data-catalog diagrams, plan performance SLOs and load tests, design ISA-95 edge-to-Azure networks, and apply OpenTelemetry-aligned telemetry foundations.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/architecture` (or let an agent load it on demand) to author Architecture Decision Records (`mode=adr`), run Well-Architected reviews (`mode=review`), model C4 software architectures (`mode=c4`), render cloud, IaC, or data-catalog diagrams (`mode=diagrams`), plan performance SLOs and load tests (`mode=slo`), design ISA-95 edge-to-Azure networks (`mode=isa95`), or apply OpenTelemetry-aligned telemetry foundations (`mode=telemetry`). For formal business or product requirements, use [`requirements`](requirements).

## Example usage

Invoke `/architecture` with a mode and context to draft an ADR or run a Well-Architected review:

```text
/architecture mode=adr context=event-bus-selection compare Azure Service Bus and Event Hubs for order events
```
