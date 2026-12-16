---
title: RAI Impact-Assessment Telemetry Rules
description: Model-output observability and privacy-safe telemetry guidance loaded strictly during Phase 5 impact assessment.
---

# RAI Impact-Assessment Telemetry Rules

Load this reference ONLY during Phase 5 (Impact Assessment) or when reviewing AI system observability controls.

* Record model-output latency, policy-boundary enforcement rates, and safety-filter trigger counts as operational telemetry metrics in the impact-assessment record.
* Use duration histograms with documented units and counters with bounded categorical outcomes for rates.
* Follow documented OpenTelemetry semantic conventions for generative AI and inference services.
* NEVER export raw user prompts, model completions, personal identifiers, credentials, or sensitive payloads as telemetry attributes or logs.
* Record missing or uninstrumented metrics as explicit evidence gaps rather than estimating or fabricating measurements.
