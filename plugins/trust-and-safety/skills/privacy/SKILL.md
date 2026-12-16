---
name: privacy
description: "Privacy engineering planning, data mapping, DPIA threshold gating, Privacy by Design technical control reviews, retention schedules, and cross-jurisdictional mappings. Invoke only when the user clearly requests privacy planning, DPIA analysis, or a privacy control review; do not load during routine feature coding or debugging."
argument-hint: "[mode=planning|review|dpia|retention] [scope=...]"
license: CC-BY-4.0 AND CC-BY-SA-3.0 AND MIT
user-invocable: true
metadata:
  authors: "NIST (Privacy Framework, NISTIR 8062); Ann Cavoukian (PbD 7 Principles); OWASP (Top 10 Privacy Risks); Microsoft (hve-core)"
  spec_version: "1.0"
  last_updated: "2026-12-13"
  content_based_on: "https://www.nist.gov/privacy-framework; https://doi.org/10.6028/NIST.IR.8062; https://owasp.org/www-project-top-10-privacy-risks/; https://www.ipc.on.ca/sites/default/files/legacy/2018/01/pbd.pdf"
---

# Privacy

Consolidated privacy skill uniting phase-gated privacy planning, DPIA gating, data governance/retention, cross-jurisdictional standards mapping, and Privacy by Design (PbD) codebase/architecture technical control reviews.

> [!NOTE]
> This skill is an engineering planning and technical-control review aid, not legal advice. All findings use technical control posture labels (`Evidenced`, `Partial`, `Control Gap`, `Insufficient Evidence`) and require review by privacy counsel or a data protection officer.

Display the verbatim CAUTION block from [references/disclaimers.md](references/disclaimers.md) (`## Privacy Planning` for planning/DPIA; `## Privacy Review` for reviews) at session start and before full reports or handoffs.

## Mode Router

| Mode            | Trigger / User Intent                                                            | Tier-1 Selective References                                                                                                                                                                       | Subagent Dispatch                                                                                                                                    |
|-----------------|----------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`planning`**  | Conversational privacy plan (`capture` or `from-prd`)                            | [planning-workflow.md](references/planning-workflow.md), [canonical-citations.md](references/standards/canonical-citations.md), plus phase-needed files in `references/standards/`                | Inline for `capture`; dispatch `Privacy Control Assessor` for `from-prd` corpus extraction or codebase evidence checks                               |
| **`dpia`**      | Evaluate DPIA threshold triggers and high-risk data flows                        | [dpia-thresholds.md](references/standards/dpia-thresholds.md), [nist-privacy-framework.md](references/standards/nist-privacy-framework.md), [nistir-8062.md](references/standards/nistir-8062.md) | Inline or `Privacy Control Assessor` when inspecting repository schemas/configs                                                                      |
| **`retention`** | Check retention schedules, disposal controls, legal holds, and privacy telemetry | [data-governance-and-retention.md](references/data-governance-and-retention.md), [05-end-to-end-security.md](references/pbd-principles/05-end-to-end-security.md)                                 | Dispatch `Privacy Control Assessor` for repository/IaC/database config verification                                                                  |
| **`review`**    | Privacy by Design (PbD) codebase, diff, or architecture control review           | [canonical-citations.md](references/standards/canonical-citations.md), [00-principle-index.md](references/pbd-principles/00-principle-index.md)                                                   | **MANDATORY Tier-2 isolation:** dispatch `Privacy Control Assessor` (reads `references/assessment/` + applicable `references/pbd-principles/01..07`) |

## Guard-Isolation & Subagent Model Routing

* Keep conversational `capture` planning inline in the primary session (reading only `planning-workflow.md`, `disclaimers.md`, and needed standards).
* For codebase/IaC/PRD privacy scans, PbD principle assessments, and opt-in sector profiles (`references/assessment/industry-privacy-profiles.md`), **do not bulk-load `references/assessment/` or sensitive-data profiles in the primary session** — dispatch `Privacy Control Assessor` via `task`, explicitly passing a live same-family model:
  * Single-diff or single-principle checks: latest mid/flagship model in your family, `reasoning_effort: "medium"`, `context_tier: "default"`.
  * Full-repository data-flow, retention, or multi-document PRD reviews: latest flagship model in your family, `reasoning_effort: "high"`, `context_tier: "long_context"`.
* **Never** log, quote, or persist raw PII, sample customer/health/financial records, or legal compliance determinations (`COMPLIANT`/`NON_COMPLIANT`).

## Reference Index

* **Disclaimers & Workflow:** [disclaimers.md](references/disclaimers.md), [planning-workflow.md](references/planning-workflow.md), [data-governance-and-retention.md](references/data-governance-and-retention.md).
* **Standards (`references/standards/`):** [canonical-citations.md](references/standards/canonical-citations.md), [nist-privacy-framework.md](references/standards/nist-privacy-framework.md), [nistir-8062.md](references/standards/nistir-8062.md), [dpia-thresholds.md](references/standards/dpia-thresholds.md), [gdpr.md](references/standards/gdpr.md), [ccpa-cpra.md](references/standards/ccpa-cpra.md), [cross-jurisdictional-mapping.md](references/standards/cross-jurisdictional-mapping.md), [owasp-privacy-risks.md](references/standards/owasp-privacy-risks.md).
* **PbD Principles (`references/pbd-principles/`):** `00-principle-index.md` and `01` through `07` (load selectively).
* **Assessment (`references/assessment/` — read by `Privacy Control Assessor`):** `assessment-protocol.md`, `finding-schema.md`, `implementation-patterns.md`, `industry-privacy-profiles.md`.

## License and Per-Directory Attribution

This skill uses compound SPDX `CC-BY-4.0 AND CC-BY-SA-3.0 AND MIT`. ShareAlike (`CC-BY-SA-3.0`) is strictly isolated to `references/standards/owasp-privacy-risks.md` and does not propagate to MIT workflow files or CC-BY-4.0 summaries.

| Path / Directory                                                                                                                                                                 | License        | Origin / Attribution                                                                                                                         |
|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------|----------------------------------------------------------------------------------------------------------------------------------------------|
| `references/standards/owasp-privacy-risks.md`                                                                                                                                    | `CC-BY-SA-3.0` | Adapted from OWASP Top 10 Privacy Risks v2.0 (<https://owasp.org/www-project-top-10-privacy-risks/>)                                         |
| `references/disclaimers.md`, `references/planning-workflow.md`                                                                                                                   | `MIT`          | Repository-original privacy planning protocol and disclaimers                                                                                |
| `SKILL.md`, `references/data-governance-and-retention.md`, `references/standards/` (all except `owasp-privacy-risks.md`), `references/assessment/`, `references/pbd-principles/` | `CC-BY-4.0`    | Repository-original synthesis and paraphrased standards (NIST PF/NISTIR 8062 public domain; Cavoukian PbD; paraphrased GDPR, CCPA/CPRA, APP) |
