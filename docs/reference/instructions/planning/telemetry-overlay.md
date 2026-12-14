---
title: Planning/Telemetry Overlay
description: "Shared telemetry overlay applying OpenTelemetry-aligned vocabulary from the architecture skill across planner, ADR, PRD, DT, accessibility, code-review, and implementation artifacts"
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - instruction
  - planning
  - planning/telemetry-overlay
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
|-------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Source      | `.github/plugins/planning/instructions/planning/telemetry-overlay.instructions.md`                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| Invocation  | Applied automatically to `**/.copilot-tracking/sssc-plans/**, **/.copilot-tracking/sssc-reviews/**, **/.copilot-tracking/rai-plans/**, **/.copilot-tracking/security-plans/**, **/.copilot-tracking/adr-plans/**, **/docs/planning/adrs/**, **/.copilot-tracking/prd-sessions/**, **/.copilot-tracking/dt/**, **/.copilot-tracking/accessibility/**, **/.copilot-tracking/privacy-plans/**, **/.copilot-tracking/privacy-reviews/**, **/.copilot-tracking/reviews/code-reviews/**, **/.copilot-tracking/changes/**` |
| Interactive | No                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Shared telemetry overlay applying OpenTelemetry-aligned vocabulary from the architecture skill across planner, ADR, PRD, DT, accessibility, code-review, and implementation artifacts
<!-- END AUTO-GENERATED: overview -->

## When to use it

This instruction loads automatically whenever Copilot reads or edits planning, review, or change artifacts under `**/.copilot-tracking/{sssc-plans,sssc-reviews,rai-plans,security-plans,adr-plans,prd-sessions,dt,accessibility,privacy-plans,privacy-reviews,reviews/code-reviews,changes}/**` or `**/docs/planning/adrs/**`.

It keeps OpenTelemetry-aligned trace, metric, log, and PII-handling vocabulary consistent with the [`architecture`](../../skills/planning/architecture) skill across planning and review documents.

## Example usage

When you author an ADR under `docs/planning/adrs/` or a security plan under `.copilot-tracking/security-plans/`, `telemetry-overlay` automatically applies consistent span, metric, and PII-redaction conventions:

```text
Update docs/planning/adrs/0012-audit-logging.md with telemetry requirements for request tracing and PII redaction
```
