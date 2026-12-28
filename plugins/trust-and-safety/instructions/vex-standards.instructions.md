---
description: "Guardrail pointer for OpenVEX document edits under security/vex/ directing agents to the supply-chain skill's canonical VEX standards and fail-closed status logic."
applyTo: '**/security/vex/**, **/.copilot-tracking/security/vex/**'
---

# VEX Standards Guardrail

Before creating, modifying, or reviewing any OpenVEX document under `security/vex/` or `.copilot-tracking/security/vex/`, activate the `supply-chain` skill and follow `references/vex/vex-standards.md`, `references/vex/vex-status-logic.md`, and `references/vex/vex-generation.md`.

Non-negotiable invariants enforced on every edit:

* **Fail-closed default:** When component presence or code-path reachability cannot be verified with concrete repository evidence, the ONLY valid status is `under_investigation`. Never assert `not_affected` or `affected` without required evidence.
* **Document mutation contract:** Every statement-changing revision MUST increment `version`, update `timestamp` (UTC ISO-8601), regenerate a unique `@id`, and preserve `tooling` provenance.
* **Licensing & attribution:** Write original prose; do not quote GHSA advisory text (cite URLs/IDs only).
* **Reachability isolation:** Dispatch `CVE Reachability Assessor` for per-CVE dependency presence and code-path reachability analysis.
