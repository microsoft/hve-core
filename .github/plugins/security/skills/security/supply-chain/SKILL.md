---
name: supply-chain
description: "Software supply chain security (SSSC) posture assessment, OpenSSF Scorecard/SLSA/Sigstore/SBOM planning, and OpenVEX v0.2.0 vulnerability triage. Invoke only when the user clearly requests an SSSC posture audit, supply-chain hardening plan, or VEX triage; do not load for routine dependency installs or ordinary code edits."
argument-hint: "[mode=posture|planning|vex] [scope=...]"
license: Apache-2.0 AND CC-BY-4.0 AND MIT
compatibility: "VEX gate script and tests require Python 3.11+ and uv."
user-invocable: true
metadata:
  authors: "OpenVEX Community; microsoft/hve-core"
  spec_version: "1.0"
  framework_revision: "1.0.0"
  last_updated: "2026-12-13"
  content_based_on: "https://github.com/openvex/spec/blob/main/OPENVEX-SPEC.md"
---

# Supply Chain Security

Consolidated software supply chain security (SSSC) and OpenVEX v0.2.0 skill covering posture reviews, six-phase SSSC planning, and evidence-backed VEX triage.

Read **only** the references for the active mode. Display the verbatim `## SSSC Planning` CAUTION block from [references/disclaimers.md](references/disclaimers.md) before full assessments, plans, or backlog handoffs.

## Mode Router

| Mode           | Trigger / User Intent                                                                          | Tier-1 Selective References                                                                                                                                                                                                                                                                  | Subagent Dispatch                                                                                                                                                             |
|----------------|------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`posture`**  | Evaluate Scorecard, SLSA, Sigstore, SBOM, Badge, or the 27 supply-chain capabilities           | [references/posture/00-index.md](references/posture/00-index.md) + only the relevant standard(s) in `references/posture/`                                                                                                                                                                    | Inline or `general-purpose` subagents scoped to 1 `references/posture/*.md` file each (`reasoning_effort: "medium"`)                                                          |
| **`planning`** | Conversational 6-phase SSSC planning (`capture`, `from-prd`, `from-brd`, `from-security-plan`) | [references/planning/planner-workflow.md](references/planning/planner-workflow.md), [adoption-categories.md](references/planning/adoption-categories.md), [priority-derivation.md](references/planning/priority-derivation.md), [telemetry-rules.md](references/planning/telemetry-rules.md) | Inline; validate state with [sssc-state.schema.json](assets/schemas/sssc-state.schema.json) and scaffold with [sssc-plan-template.md](assets/templates/sssc-plan-template.md) |
| **`vex`**      | Draft, review, or gate OpenVEX v0.2.0 statements and per-CVE reachability                      | [vex-standards.md](references/vex/vex-standards.md), [openvex-schema.md](references/vex/openvex-schema.md), [cve-data-sources.md](references/vex/cve-data-sources.md), [vex-generation.md](references/vex/vex-generation.md)                                                                 | **MANDATORY Tier-2 isolation:** dispatch `CVE Reachability Assessor` (1 per CVE) for component-presence and reachability triage                                               |

## Subagent Orchestration & Model Routing

* **Safe posture reviews (`mode=posture`):** Dispatch `general-purpose` subagents scoped to the exact `references/posture/*.md` file(s) needed, explicitly passing a live same-family model (`reasoning_effort: "medium"`, `context_tier: "default"`). For independent fresh-context verification of `FAIL`/`PARTIAL` posture findings, optionally dispatch `Security Finding Verifier` (`Domain=supply-chain`, flagship family model, `reasoning_effort: "high"`, `context_tier: "long_context"`).
* **Per-CVE VEX reachability (`mode=vex`):**
  1. The parent orchestrator fetches or supplies the bounded OSV/NVD advisory profile (package PURL, version range, CVSS/CWE, advisory URL, vulnerable symbol if known) — `CVE Reachability Assessor` intentionally has no `web` tool.
  2. Dispatch one `CVE Reachability Assessor` per CVE in parallel, explicitly passing the latest flagship model in your family with `reasoning_effort: "high"` (or `"xhigh"` for deep transitive call graphs) and `context_tier: "long_context"`.
  3. Enforce the **non-negotiable fail-closed guard:** when component presence or code-path reachability cannot be verified with concrete repository evidence, the ONLY valid OpenVEX status is `under_investigation`.
  4. Apply the document mutation contract ([vex-standards.md](references/vex/vex-standards.md)): increment `version`, refresh UTC `timestamp`, regenerate `@id`, and preserve `tooling`. Use [assets/pr-body-scaffold.yml](assets/pr-body-scaffold.yml) for draft VEX PRs and `scripts/vex_gate.py` for deterministic pre-activation gating.

## Bundled References & Executable Assets

* **Posture standards (`references/posture/`):** `00-index.md`, `capabilities-inventory.md`, `openssf-scorecard.md`, `scorecard-check-mapping.md`, `slsa-levels.md`, `sigstore-maturity.md`, `sbom-elements.md`, `best-practices-badge.md`.
* **Planning (`references/planning/` & `assets/`):** `planner-workflow.md`, `adoption-categories.md`, `priority-derivation.md`, `telemetry-rules.md`, `assets/schemas/sssc-state.schema.json`, `assets/templates/sssc-plan-template.md`.
* **VEX (`references/vex/`, `scripts/`, `assets/`):** `vex-standards.md`, `openvex-schema.md`, `vex-status-logic.md`, `cve-data-sources.md`, `vex-generation.md`, `scripts/vex_gate.py`, `assets/pr-body-scaffold.yml`.

## License and Per-Directory Attribution

This skill uses compound SPDX `Apache-2.0 AND CC-BY-4.0 AND MIT`:

| Path / Directory                                                                                                                                                                                              | License      | Origin / Attribution                                                                                                                 |
|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------|--------------------------------------------------------------------------------------------------------------------------------------|
| `references/vex/openvex-schema.md`, `references/vex/vex-status-logic.md`                                                                                                                                      | `Apache-2.0` | Derived from OpenVEX Specification v0.2.0 (<https://github.com/openvex/spec/blob/main/OPENVEX-SPEC.md>), © OpenVEX Contributors      |
| `references/vex/cve-data-sources.md`                                                                                                                                                                          | `CC-BY-4.0`  | Repository-original advisory-source guidance                                                                                         |
| `SKILL.md`, `SECURITY.md`, `scripts/`, `tests/`, `assets/`, `references/disclaimers.md`, `references/posture/`, `references/planning/`, `references/vex/vex-standards.md`, `references/vex/vex-generation.md` | `MIT`        | Repository-original workflows, schemas, gate script, and posture catalogs (OpenSSF Scorecard/SLSA/Sigstore/SBOM attributed per file) |
