---
description: 'Shared telemetry overlay applying OpenTelemetry-aligned vocabulary from the architecture skill across planner, ADR, PRD, DT, accessibility, code-review, and implementation artifacts'
applyTo: '**/.copilot-tracking/sssc-plans/**, **/.copilot-tracking/sssc-reviews/**, **/.copilot-tracking/rai-plans/**, **/.copilot-tracking/security-plans/**, **/.copilot-tracking/adr-plans/**, **/docs/planning/adrs/**, **/.copilot-tracking/prd-sessions/**, **/.copilot-tracking/dt/**, **/.copilot-tracking/accessibility/**, **/.copilot-tracking/privacy-plans/**, **/.copilot-tracking/privacy-reviews/**, **/.copilot-tracking/reviews/code-reviews/**, **/.copilot-tracking/changes/**'
---

# Shared Telemetry Overlay

## When to Apply

Activates whenever the active agent or skill produces or revises artifacts that touch observable behavior, audit trails, or production telemetry decisions. For Design Thinking artifacts under `.copilot-tracking/dt/**`, also apply the Design Thinking telemetry expectations in the `design-thinking` skill (`references/methods/dt-coach-telemetry.md`).

## Required Vocabulary Source

Always consult the `architecture` skill (`mode=telemetry`, `references/telemetry/foundations.md`) for trace, metric, log, PII, and resource-attribute vocabulary. Do not invent telemetry names; do not paraphrase OpenTelemetry semantic conventions.

## Decision Tree

1. Is the new behavior observable in production? If no, stop. No telemetry required.
2. Does it cross a service boundary or process? If yes, require trace span(s) per the `architecture` skill's Trace Vocabulary section (`references/telemetry/foundations.md`).
3. Does it produce a measurable rate, count, or duration? If yes, choose an instrument from the `architecture` skill's Metric Vocabulary section and apply UCUM units.
4. Does it carry PII? If yes, consult the `architecture` skill's `references/telemetry/pii-denylist.md` and apply the redaction strategy listed there.
5. Is the cardinality bound? If no, demote to a log event; do not emit as a metric attribute.

## Fallback

When the `architecture` skill's telemetry reference does not yet cover a needed concept, propose an addition through `references/telemetry/proposed-additions.md` in the same change. Do not silently invent vocabulary.
