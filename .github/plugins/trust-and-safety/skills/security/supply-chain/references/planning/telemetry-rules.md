---
title: Supply Chain Telemetry Rules
description: Telemetry evidence rules for software supply chain plans and reviews.
---

# Supply Chain Telemetry Rules

* In supply-chain plans, require build and release resource attributes (`vcs.*`, `ci.*`) on corresponding build, provenance, signing, and release-integrity controls.
* In supply-chain reviews, flag findings that rely on build or release telemetry without corresponding `vcs.*` or `ci.*` evidence.
* Use published OpenTelemetry semantic conventions or established CI/CD instrumentation.
* Redact secrets, tokens, and personal data from attributes, logs, and examples.
* Record an explicit gap when telemetry evidence is unavailable; never invent telemetry.
