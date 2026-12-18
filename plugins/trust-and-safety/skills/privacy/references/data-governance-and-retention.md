---
title: Data Governance, Retention, Disposal, and Privacy Telemetry
description: Consolidated data governance controls, retention/disposal lifecycle requirements, and auditable privacy telemetry rules.
---

# Data Governance, Retention, Disposal, and Privacy Telemetry

## Privacy Telemetry Rules

In privacy plans, record observable data-processing decisions, consent-state transitions, and retention or erasure events as auditable log or metric signals. In reviews, flag findings about processing or consent signals that lack corresponding log or metric evidence. Record the event and outcome, never personal data, direct identifiers, consent text, credentials, or raw payloads. Use documented semantic conventions and bounded metric attributes; record missing evidence as a gap instead of inventing signals.

---

title: Data governance controls for release readiness
description: Operational data-governance controls (classification tiers, role-aware redaction, tiered retention, and tamper-evident audit) for production-readiness privacy planning

## Data governance controls for release readiness

Operational controls the privacy planner and reviewer apply when a system is approaching production and must demonstrate that regulated data is classified, minimized, redacted, retained, and provably audited. These controls complement the DPIA and data-flow reasoning: DPIA decides whether deeper review is warranted, while these controls specify the concrete data-governance mechanisms a release-readiness review expects to see in place.

Treat this as planning and review guidance, not legal advice. Anchor obligations to the standards packages in the framework index (NIST Privacy Framework, NISTIR 8062, GDPR, CCPA/CPRA, OWASP Top 10 Privacy Risks) and cite source-control identifiers verbatim.

## Data classification tiers

Classify each data element before selecting a control. Record the persona(s) that read or write it.

| Class         | Definition                                                        | Typical control posture                                 |
|---------------|-------------------------------------------------------------------|---------------------------------------------------------|
| Public        | Non-sensitive, publishable                                        | No special handling                                     |
| Internal      | Non-personal but not for public release                           | Access scoping                                          |
| PII           | Identifies or relates to a person                                 | Minimization, access scoping, retention limits          |
| Sensitive-PII | Special-category data (health, biometric, precise location)       | Redaction, strict access, DPIA trigger, short retention |
| Regulated     | Data subject to a specific regime (HIPAA, sector retention rules) | Regime-specific obligations and evidence                |

## Obligations mapping

Map each classified element to the obligations it triggers, then to a concrete control:

- Minimization and lawful basis or consent: collect only what the purpose needs; record the basis.
- Redaction: role-aware masking of personal data in outputs and logs.
- Retention and deletion: tiered schedule with an enforced deletion mechanism.
- Breach handling: detection, notification threshold, and response path.
- Subject access and erasure: how a request is served and evidenced.
- Audit: tamper-evident record of who did what, when, and to which data.

Record each obligation's status as `Present`, `Partial`, or `Missing` with a source-control reference so the reviewer can assert readiness.

## Role-aware redaction

Redaction is a role decision, not a blanket rule. For each output surface, state which subject and operator identifiers are visible, pseudonymized, or redacted. Public and cross-tenant outputs should redact or pseudonymize both subject and operator identifiers unless the recipient has a documented need, authorization, and lawful basis. Preserve the operator's direct identity in the access-controlled audit trail, and link external outputs to it through a non-identifying event or case reference. Output redaction must not delete or rewrite the underlying audit evidence, and "redact everything" is still the wrong instruction because it hides the accountability trail along with the sensitive data.

## Tiered retention

Retention is tiered, not binary. Capture the full-retention window and the summary-retention window separately, with the deletion or downgrade mechanism for each tier.

| Tier    | Contents                           | Window (example) | Mechanism                    |
|---------|------------------------------------|------------------|------------------------------|
| Full    | Complete record including PII      | 30 days          | Hard delete or crypto-shred  |
| Summary | Aggregated or de-identified record | 7 years          | Retain minimized fields only |

Anchor windows to the applicable regime or contractual requirement; mark proposed windows as assumptions to validate.

## Tamper-evident audit and evidence bundles

An audit trail that can be edited is not evidence. Require tamper-evidence and define what each entry captures and how a per-record evidence bundle is produced.

- Tamper-evidence: use immutable or write-once storage, or cryptographically chain entries and periodically sign or anchor checkpoints in an independently protected system. Restrict and audit administrative access, protect signing keys, define retention enforcement, and verify the chain and anchors when producing an evidence bundle.
- Entry captures: actor identity, timestamp, context, and stage or state change.
- Evidence bundle: for a regulated export (for example, FOIA or litigation hold), the set of audit entries and source records for one subject, plus a verification step that proves the chain is intact.

## Suggested use

Use this reference during Phase 4 (Controls) and Phase 5 (Impact) to specify concrete data-governance controls, and during a release-readiness review to mark each obligation `Present` / `Partial` / `Missing` against what the codebase actually implements.

## Planning synthesis

These controls are a planning synthesis derived from the referenced privacy standards and are not a substitute for legal advice.

## Source attribution

Obligations anchor to the standards packages indexed in `SKILL.md`:

- NIST Privacy Framework: https://www.nist.gov/privacy-framework
- NISTIR 8062: https://doi.org/10.6028/NIST.IR.8062
- GDPR: https://gdpr-info.eu
- CCPA/CPRA: https://oag.ca.gov/privacy/ccpa
- OWASP Top 10 Privacy Risks: https://owasp.org/www-project-top-10-privacy-risks/

---

title: Data Retention and Disposal
description: Deep-dive into Principle 05 lifecycle obligations covering retention schedules, disposal methods, legal holds, and verification

# Data Retention and Disposal

This reference expands PbD-05 (End-to-End Security) with detailed guidance on data retention schedules, disposal methods, legal hold procedures, and verification practices.

## Retention schedule requirements

A retention schedule must define for each personal data category:

| Field                   | Description                             | Example                                     |
|-------------------------|-----------------------------------------|---------------------------------------------|
| Data category           | Classification of the personal data     | Customer contact details                    |
| Processing purpose      | Why the data is collected and used      | Service delivery, billing                   |
| Lawful basis            | Legal ground for processing             | Contract performance (GDPR Art. 6(1)(b))    |
| Retention period        | Duration the data is kept               | 3 years post-contract termination           |
| Retention justification | Why this period (not shorter or longer) | Statutory limitation period + 1 year buffer |
| Disposal method         | How data will be destroyed              | Cryptographic erasure + backup purge        |
| Review trigger          | When to reassess the schedule           | Annual privacy review or regulation change  |

## Retention period determination

When determining appropriate retention periods:

1. Start with the minimum period required to fulfill the processing purpose.
2. Check regulatory minimum retention requirements (tax records, financial audit trails, employment records).
3. Apply statutory limitation periods where legal exposure requires data preservation.
4. Add no more buffer than demonstrably necessary beyond the regulatory or purpose-driven minimum.
5. Document the justification for the chosen period explicitly.

## Disposal methods

| Method                          | When to use                                              | Verification                                                   |
|---------------------------------|----------------------------------------------------------|----------------------------------------------------------------|
| Cryptographic erasure           | Cloud-hosted data with managed encryption keys           | Key destruction confirmed; data rendered unrecoverable         |
| Logical deletion with overwrite | On-premises database records                             | Overwrite verification; sector-level confirmation              |
| Physical destruction            | Decommissioned storage media                             | Certificate of destruction from certified vendor               |
| De-identification               | Data has ongoing analytical value; identity not required | Re-identification risk assessment passes threshold             |
| Anonymization                   | Statistical or research use cases                        | k-anonymity, l-diversity, or differential privacy verification |

## Backup and replica considerations

- Retention policies must account for backup copies, replicas, CDN caches, and disaster recovery stores.
- Define maximum acceptable delay between primary disposal and backup purge (backup retention lag).
- If backup retention exceeds primary retention, document the gap and implement compensating controls (access restriction on backup media).
- Include backup purge verification in disposal audit trail.

## Legal hold procedures

A legal hold suspends normal disposal when litigation, investigation, or regulatory action requires data preservation.

### Legal hold lifecycle

1. **Initiation** — Legal counsel issues hold notice specifying scope (data categories, date ranges, custodians).
2. **Scope documentation** — Hold scope is recorded with start date, justification, and affected data stores.
3. **Automated suspension** — Disposal automation is paused for in-scope data; hold is enforced technically where possible.
4. **Periodic review** — Holds are reviewed at defined intervals (e.g., quarterly) to confirm continued necessity.
5. **Release** — Legal counsel issues release notice; normal disposal resumes for previously held data.
6. **Disposal execution** — Released data proceeds through standard disposal method and verification.

### Legal hold anti-patterns

- Holds applied without defined scope (entire database frozen indefinitely).
- No review cadence; holds persist years beyond their justification.
- No technical enforcement; disposal automation continues despite hold notice.
- Hold release does not trigger disposal; data persists indefinitely after release.

## Disposal verification checklist

- [ ] Primary data store: deletion confirmed (logs or system confirmation)
- [ ] Backup copies: purge scheduled within defined backup retention lag
- [ ] Replicas and caches: invalidated or expired
- [ ] Third-party processors: disposal confirmation received (contractual obligation under DPA)
- [ ] Audit trail: disposal event logged with timestamp, method, and operator
- [ ] Verification: independent confirmation that data is unrecoverable (spot-check or attestation)

## Regulatory mapping for retention and disposal

| Regulation | Reference       | Requirement                                                                                 |
|------------|-----------------|---------------------------------------------------------------------------------------------|
| GDPR       | Art. 5(1)(e)    | Storage limitation — no longer than necessary for purposes                                  |
| GDPR       | Art. 17         | Right to erasure on request (subject to exemptions)                                         |
| GDPR       | Art. 28(3)(g)   | Processor must delete or return data at end of service                                      |
| APP        | APP 4.3         | Destroy or de-identify unsolicited information where required, subject to stated conditions |
| APP        | APP 11.2        | Destroy or de-identify when no longer needed for any purpose                                |
| CCPA/CPRA  | §1798.100(a)(3) | Disclose retention period or criteria for determining it                                    |
| CCPA/CPRA  | §1798.105       | Right to deletion (subject to exemptions)                                                   |

## Citation fields for findings

- `pbd_principle`: PbD-05 End-to-End Security
- `retention_category`: The data category being assessed
- `retention_gap`: Description of the gap (e.g., "no defined retention period", "disposal not verified")

---

Content synthesized from GDPR storage limitation requirements, Australian Privacy Principles APP 4 and APP 11, and CCPA/CPRA disclosure and deletion rights. Paraphrased with attribution for planning use.

Official sources: [GDPR](https://eur-lex.europa.eu/eli/reg/2016/679/oj), [APPs](https://www.oaic.gov.au/privacy/australian-privacy-principles/read-the-australian-privacy-principles), and [CCPA retention disclosure](https://leginfo.legislature.ca.gov/faces/codes_displaySection.xhtml?lawCode=CIV&sectionNum=1798.100).
