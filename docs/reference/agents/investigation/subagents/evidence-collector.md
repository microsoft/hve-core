---
title: Investigation Evidence Collector
description: "Explicit-dispatch only (invoked by the investigation skill; do not invoke autonomously): read-only bounded log, telemetry, and artifact evidence extraction returning redacted structured observations. Complexity: low to medium (use fast family model, low or medium reasoning, and long_context only for large log bundles)."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - agent
  - investigation
  - evidence-collector
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                 |
|-------------|---------------------------------------------------------------------------------------|
| Kind        | agent                                                                                 |
| Source      | `.github/plugins/delivery/agents/investigation/subagents/evidence-collector.agent.md` |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly)              |
| Interactive | No                                                                                    |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the investigation skill; do not invoke autonomously): read-only bounded log, telemetry, and artifact evidence extraction returning redacted structured observations. Complexity: low to medium (use fast family model, low or medium reasoning, and long_context only for large log bundles).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`investigation`](../../../skills/investigation/) skill dispatches `Investigation Evidence Collector` automatically when an investigation needs bounded, read-only extraction from logs, telemetry, or workspace artifacts with sensitive fields redacted before root cause synthesis.

## Example usage

Invoke `/investigation` on an operational incident; the skill dispatches `Investigation Evidence Collector` to gather redacted log and telemetry observations:

```text
/investigation mode=rca scope=checkout-502-errors investigate increased 502 responses after the latest deployment
```
