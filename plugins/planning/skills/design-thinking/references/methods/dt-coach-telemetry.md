---
description: Design Thinking Coach telemetry overlay applying `architecture` (`mode=telemetry`) vocabulary to DT session artifacts
---

# Design Thinking Coach Telemetry Overlay

## When to Apply

Activates whenever the parent agent produces or revises DT session artifacts that touch observable behavior, audit trails, or production telemetry decisions.

## Required Vocabulary Source

Always consult the `architecture` skill (`mode=telemetry`, `references/telemetry/foundations.md`) for trace, metric, log, PII, and resource-attribute vocabulary. Do not invent telemetry names; do not paraphrase OpenTelemetry semantic conventions.

## Decision Tree

1. Is the new behavior observable in production? If no, stop. No telemetry required.
2. Does it cross a service boundary or process? If yes, require trace span(s) per the skill's Trace Vocabulary section.
3. Does it produce a measurable rate, count, or duration? If yes, choose an instrument from the skill's Metric Vocabulary section and apply UCUM units.
4. Does it carry PII? If yes, consult the `architecture` skill's `references/telemetry/pii-denylist.md` and apply the redaction strategy listed there.
5. Is the cardinality bound? If no, demote to a log event; do not emit as a metric attribute.
6. When prototypes graduate to functional builds, hand off telemetry expectations to the implementing engineer using the skill.

## Fallback

When the skill does not yet cover a needed concept, propose an addition through the `architecture` skill's `references/telemetry/proposed-additions.md` in the same change. Do not silently invent vocabulary.
