---
title: investigation
description: "Explicit user-invoked investigation workflow for operational incident triage, falsifiable root cause analysis, statistical cohort testing, and postmortem reporting. Invoke ONLY when explicitly asked to investigate an outage, production incident, or formal root-cause analysis, never for routine code debugging."
sidebar_position: 17
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - investigation
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                        |
|-------------|----------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                        |
| Source      | `plugins/delivery/skills/investigation`                                                      |
| Invocation  | Invoked directly as `/investigation`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                           |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit user-invoked investigation workflow for operational incident triage, falsifiable root cause analysis, statistical cohort testing, and postmortem reporting. Invoke ONLY when explicitly asked to investigate an outage, production incident, or formal root-cause analysis, never for routine code debugging.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/investigation` for operational incident triage (`mode=triage`), falsifiable root cause analysis (`mode=rca`), or structured postmortem reporting (`mode=postmortem`). Because model invocation is disabled (`disable-model-invocation: true`), invoke `/investigation` explicitly when investigating an outage, production incident, or formal root cause analysis so incident evidence collection, statistical cohort testing, and root cause hypotheses never fire during routine debugging.

## Example usage

Invoke `/investigation` with a mode and incident scope to run structured root cause analysis:

```text
/investigation mode=rca scope=api-latency-spike diagnose p99 latency regression in the orders service
```
