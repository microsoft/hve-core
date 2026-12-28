---
title: Security Telemetry Rules
description: Telemetry evidence rules for security planning and STRIDE threat models.
---

# Security Telemetry Rules

* Link observable STRIDE scenarios in security plans to documented security events and their actual log severity.
* Trace service-boundary operations using published semantic conventions or established service instrumentation.
* Use counters for counts and histograms with documented units for duration; treat unbounded values (such as user IDs, request payloads, or raw URLs) as unsuitable metric labels.
* Redact secrets, tokens, and personal data from attributes, logs, and examples.
* Record an explicit gap when telemetry evidence is unavailable; never invent instrumentation or log events.
