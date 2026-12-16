---
title: Canonical Privacy Citation Vocabulary
description: Unified six-field citation vocabulary preserving downstream DSE and PbD standards cross-references.
---

# Canonical Privacy Citation Vocabulary

Use this unified 6-field citation vocabulary whenever recording a privacy finding, control, data-catalog annotation, DPIA trigger, or backlog handoff item so downstream workflows and qualified reviewers can verify exact source identifiers.

| Field                             | Format / Example                                                                                     | Governing Reference                                                                                            |
|-----------------------------------|------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------|
| `gdpr_article`                    | GDPR article identifier (for example, `Art. 5(1)(c)`, `Art. 25`, `Art. 35`)                          | [gdpr.md](gdpr.md) / [cross-jurisdictional-mapping.md](cross-jurisdictional-mapping.md)                        |
| `ccpa_section`                    | CCPA/CPRA statutory section (for example, `Cal. Civ. Code § 1798.100`)                               | [ccpa-cpra.md](ccpa-cpra.md) / [cross-jurisdictional-mapping.md](cross-jurisdictional-mapping.md)              |
| `nist_pf_category`                | NIST Privacy Framework v1.0 category (for example, `ID.IM-P`, `CM.PO-P`, `CT.DM-P`)                  | [nist-privacy-framework.md](nist-privacy-framework.md)                                                         |
| `nistir8062_objective`            | NISTIR 8062 privacy engineering objective (`Predictability`, `Manageability`, `Disassociability`)    | [nistir-8062.md](nistir-8062.md)                                                                               |
| `owasp_privacy_id`                | OWASP Top 10 Privacy Risks v2.0 ID (`P1`–`P10`)                                                      | [owasp-privacy-risks.md](owasp-privacy-risks.md) (`CC-BY-SA-3.0`)                                              |
| `pbd_principle` / `app_principle` | Cavoukian PbD principle (`PbD-01`..`PbD-07`) and/or Australian Privacy Principle (`APP 1`..`APP 13`) | `../pbd-principles/00-principle-index.md` / [cross-jurisdictional-mapping.md](cross-jurisdictional-mapping.md) |

## Technical Control Posture Labels (Non-Legal)

Always report findings using engineering control posture labels rather than legal compliance rulings:

* **`Evidenced`** — Supporting code, configuration, or architecture controls are verified in place.
* **`Partial`** — Some controls exist, but gaps or unverified boundaries remain.
* **`Control Gap`** — Required technical control is missing or contradicts documented design intent.
* **`Insufficient Evidence`** — Available repository or plan artifacts cannot confirm whether the control is present.
