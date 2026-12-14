---
title: RAI Assessment Template
description: 'Template structure for Responsible AI assessment documents aligned to NIST AI RMF 1.0 (7 Trustworthy AI Characteristics and MN-* Manage identifiers) and dual AI threat IDs'
sidebar_position: 6
author: microsoft/hve-core
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - responsible ai
  - nist ai rmf
  - template
---

This template defines the standard structure for Responsible AI assessment documents produced by the `responsible-ai` skill.

## Template Structure

````markdown
# RAI Assessment - [Project Name]

## Preamble

_Important to note:_ This Responsible AI assessment cannot certify or attest to the complete safety or fairness of an AI system. This document supports producing RAI-focused backlog items, evaluating against NIST AI RMF 1.0 (7 Trustworthy AI Characteristics and Govern/Map/Measure/Manage functions) and applicable regulatory frameworks, and documenting security model analysis, impact assessment, and tradeoff decisions.

## System Definition

| Field                | Value                                             |
|----------------------|---------------------------------------------------|
| System Name          | [System name]                                     |
| System Purpose       | [What the system does and the problem it solves]  |
| AI/ML Components     | [Model types, frameworks, training approaches]    |
| Deployment Model     | [Cloud, edge, hybrid, on-device]                  |
| Data Inputs          | [Training data sources, inference inputs]         |
| Data Outputs         | [Predictions, recommendations, generated content] |
| Intended Use Context | [Target users and operational environment]        |
| Out-of-Scope Uses    | [Explicitly excluded use cases]                   |
| Assessment Date      | [YYYY-MM-DD]                                      |
| Entry Mode           | [capture, from-prd, from-security-plan]           |

### AI Component Inventory

| Component        | Model Type                         | Training Approach                               | Inference Pipeline     | Primary Trustworthiness Characteristics |
|------------------|------------------------------------|-------------------------------------------------|------------------------|-----------------------------------------|
| [Component name] | [Classification, generation, etc.] | [Supervised, self-supervised, fine-tuned, etc.] | [API, embedded, batch] | [Fair, Safe, Privacy-Enhanced, etc.]    |

### Stakeholder Roles

| Stakeholder        | Role                                                       | Relationship to System                          |
|--------------------|------------------------------------------------------------|-------------------------------------------------|
| [Stakeholder name] | [Developer, operator, affected individual, oversight body] | [Direct user, indirect subject, reviewer, etc.] |

## Stakeholder Impact Map

| Stakeholder Group | Potential Impact                  | Impact Pathway      | Risk Level                 | Vulnerable Population |
|-------------------|-----------------------------------|---------------------|----------------------------|-----------------------|
| [Group name]      | [Description of potential impact] | [How impact occurs] | [Critical/High/Medium/Low] | [Yes/No]              |

## RAI Standards Mapping

### NIST AI RMF 1.0 — 7 Trustworthy AI Characteristics

| Characteristic                  | Applicable Components | Assessment Criteria                                                     | Tooling / Verification Signals                | Current Posture          |
|---------------------------------|-----------------------|-------------------------------------------------------------------------|-----------------------------------------------|--------------------------|
| Valid and Reliable              | [Components]          | Accuracy, calibration, cohort error bounds, drift thresholds            | Evaluation harnesses, cohort error analysis   | [Evidenced/Partial/Gap]  |
| Safe                            | [Components]          | Operational safety bounds, fail-safe fallbacks, harm-mitigation gates   | Safety evaluations, circuit breakers, staging | [Evidenced/Partial/Gap]  |
| Secure and Resilient            | [Components]          | Input/output boundary controls, AI STRIDE mitigations, recovery posture | Static analysis, AI STRIDE review, telemetry  | [Evidenced/Partial/Gap]  |
| Accountable and Transparent     | [Components]          | System cards, decision provenance, human oversight, audit logging       | Model cards, audit trails, governance gates   | [Evidenced/Partial/Gap]  |
| Explainable and Interpretable   | [Components]          | Feature attribution, rationale surfacing, operator interpretability     | Interpretability reports, confidence displays | [Evidenced/Partial/Gap]  |
| Privacy-Enhanced                | [Components]          | Data minimization, PII redaction, retention/erasure, training provenance | Privacy controls, telemetry redaction checks  | [Evidenced/Partial/Gap]  |
| Fair — with Harmful Bias Managed | [Components]         | Disaggregated subgroup evaluation, representation checks, bias controls | Fairlearn, disaggregated evaluation metrics   | [Evidenced/Partial/Gap]  |

### NIST AI RMF 1.0 — Core Functions (Govern, Map, Measure, Manage)

| Function | Category | Subcategory | Applicability    | Current Posture           |
|----------|----------|-------------|------------------|---------------------------|
| Govern   | GV-1     | GV-1.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-1     | GV-1.2      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-2     | GV-2.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-3     | GV-3.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-4     | GV-4.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-5     | GV-5.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Govern   | GV-6     | GV-6.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Map      | MP-1     | MP-1.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Map      | MP-2     | MP-2.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Map      | MP-3     | MP-3.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Map      | MP-4     | MP-4.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Map      | MP-5     | MP-5.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Measure  | MS-1     | MS-1.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Measure  | MS-2     | MS-2.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Measure  | MS-3     | MS-3.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Measure  | MS-4     | MS-4.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Manage   | MN-1     | MN-1.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Manage   | MN-2     | MN-2.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Manage   | MN-3     | MN-3.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |
| Manage   | MN-4     | MN-4.1      | [Applicable/N/A] | [Implemented/Partial/Gap] |

## RAI Security Model Addendum

### AI-Specific Risk Categories

| Category                | Control Focus                                                     |
|-------------------------|-------------------------------------------------------------------|
| Training data integrity | Provenance, validation, and integrity of training/fine-tuning data |
| Input boundary safety   | Robustness against unexpected or out-of-distribution inputs       |
| Context integrity       | Separation of trusted instructions from untrusted external data   |
| Output integrity        | Validation, schema enforcement, and safe downstream handling      |
| Disproportionate impact | Detection and mitigation of harmful subgroup performance gaps     |
| Confidentiality leakage | Prevention of unintended PII or training-data disclosure          |
| Scope boundary enforcement | Guardrails preventing unauthorized or out-of-scope system use  |

### Threat Catalog (Dual Threat-ID Convention)

Use `T-RAI-###` for RAI-managed threats and `T-{BUCKET}-AI-###` when cross-referencing the Security Planner's bucketed threat model.

| Threat ID                  | Category   | STRIDE        | Affected Surface | Description          | Likelihood                      | Impact                     | Risk         |
|----------------------------|------------|---------------|------------------|----------------------|---------------------------------|----------------------------|--------------|
| T-RAI-001 / T-APP-AI-001   | [Category] | [STRIDE type] | [Control surface]| [Threat description] | [Likely/Possible/Unlikely/Rare] | [Critical/High/Medium/Low] | [Risk level] |

### Severity Matrix

| Likelihood \ Impact | Low    | Medium | High     | Critical |
|---------------------|--------|--------|----------|----------|
| Very likely         | Medium | High   | Critical | Critical |
| Likely              | Low    | Medium | High     | Critical |
| Possible            | Low    | Medium | Medium   | High     |
| Unlikely            | Low    | Low    | Medium   | Medium   |
| Rare                | Low    | Low    | Low      | Medium   |

## Control Surface Catalog

| Control ID    | Threat ID            | Characteristic     | Control Type             | Control Description     | Implementation Status     |
|---------------|----------------------|--------------------|--------------------------|-------------------------|---------------------------|
| [EV-ABBR-NNN] | [T-RAI-NNN]          | [Trustworthy char] | [Prevent/Detect/Respond] | [What the control does] | [Implemented/Planned/Gap] |

### Control Surface Matrix (7 Trustworthy AI Characteristics)

| Characteristic                  | Prevent                                   | Detect                                | Respond                          |
|---------------------------------|-------------------------------------------|---------------------------------------|----------------------------------|
| Valid and Reliable              | [Dataset validation, model gating]        | [Drift & cohort error monitoring]     | [Fallback routing, retraining]   |
| Safe                            | [Policy guardrails, bounded capabilities] | [Safety filter & anomaly telemetry]   | [Kill-switch, human escalation]  |
| Secure and Resilient            | [Boundary separation, least privilege]    | [Audit logging, integrity checks]     | [Revocation, incident containment]|
| Accountable and Transparent     | [Model cards, approval gates, RBAC]       | [Compliance & provenance audits]      | [Escalation & governance review] |
| Explainable and Interpretable   | [Structured rationales, citations]        | [Explanation fidelity monitoring]     | [UI clarity updates, override]   |
| Privacy-Enhanced                | [Data minimization, PII redaction]        | [Leakage & retention audits]          | [Erasure workflow, rotation]     |
| Fair — with Harmful Bias Managed | [Balanced sampling, subgroup criteria]   | [Disaggregated metric monitoring]     | [Recalibration, mitigation patch]|

## Evidence Register

| Evidence ID     | Threat ID            | Characteristic     | Control Type             | Coverage Status    | Verification Status                      | Evidence Source        |
|-----------------|----------------------|--------------------|--------------------------|--------------------|------------------------------------------|------------------------|
| EV-[ABBR]-[NNN] | [T-RAI-NNN]          | [Trustworthy char] | [Prevent/Detect/Respond] | [Full/Partial/Gap] | [Verified/Unverified/Partially Verified] | [Artifact or document] |

**Legend:**

* Characteristic abbreviations: `VAL` (Valid & Reliable), `SAFE` (Safe), `SEC` (Secure & Resilient), `ACCT` (Accountable & Transparent), `EXPL` (Explainable & Interpretable), `PRIV` (Privacy-Enhanced), `FAIR` (Fair — with Harmful Bias Managed)
* Coverage Status: Full, Partial, Gap
* Verification Status: Verified, Partially Verified, Unverified

## Tradeoff Analysis

| Tradeoff        | Competing Characteristics             | Description                                         | Resolution Recommendation            |
|-----------------|---------------------------------------|-----------------------------------------------------|--------------------------------------|
| [Tradeoff name] | [Characteristic A] vs. [Characteristic B] | [How the characteristics conflict in this system] | [Recommended approach and rationale] |

Common tradeoff patterns:

| Tradeoff                               | Example                                                                      |
|----------------------------------------|------------------------------------------------------------------------------|
| Explainability vs. Privacy-Enhanced    | Detailed feature explanations may expose sensitive training attributes       |
| Fairness vs. Valid & Reliable metrics  | Group-parity constraints may shift aggregate accuracy across populations     |
| Safety vs. Availability / Inclusiveness | Over-strict filtering may disproportionately block benign user cohorts      |

## Scorecard

### Dimension Scores

| Dimension                   | Score (1-5) | Assessment           |
|-----------------------------|-------------|----------------------|
| Scope Boundary Clarity      | [1-5]       | [Assessment summary] |
| Risk Identification Quality | [1-5]       | [Assessment summary] |
| Control Surface Adequacy    | [1-5]       | [Assessment summary] |
| Evidence Sufficiency        | [1-5]       | [Assessment summary] |
| Future Work Governance      | [1-5]       | [Assessment summary] |
| **Total**                   | **[X]/25**  |                      |

### Outcome Tiers

| Tier                 | Score Range | Meaning                                                               |
|----------------------|-------------|-----------------------------------------------------------------------|
| Approved             | 20–25       | Assessment is comprehensive; proceed with identified mitigations      |
| Conditional          | 15–19       | Assessment has gaps; proceed with conditions and remediation timeline |
| Remediation Required | Below 15    | Significant gaps identified; remediation before proceeding            |

**Assessment outcome:** [Approved/Conditional/Remediation Required]

## Backlog Items

### [Priority] [Work Item Title]

**Trustworthy AI Characteristic:** [Characteristic] | **Threat ID:** [T-RAI-NNN or T-{BUCKET}-AI-NNN or "N/A"]
**Effort:** [S/M/L/XL] | **Control Type:** [Prevent/Detect/Respond]
**Prerequisite:** [Work item ID or "None"]

#### Description

[What needs to be done and why — include the Responsible AI governance benefit]

#### Implementation Steps

1. [Concrete step with workspace-relative file path or tool reference]
2. [Next step]

#### Acceptance Criteria

- [ ] [Verifiable criterion]
- [ ] [Verifiable criterion]

#### ADO Mapping

- Type: [Epic/Feature/User Story/Task]
- Tags: rai, [characteristic], [control-category]

#### GitHub Mapping

- Labels: rai, [characteristic], [control-category]
- Milestone: [Milestone name]
````
