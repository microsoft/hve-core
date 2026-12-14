---
title: Phase Reference
description: Complete specification of the RAI Planner's six assessment phases including NIST AI RMF mapping, artifacts, and state transitions
sidebar_position: 5
sidebar_label: Phase Reference
keywords:
  - RAI phases
  - NIST AI RMF
  - RAI security model
  - RAI review summary
tags:
  - rai-planning
  - reference
  - phases
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
estimated_reading_time: 8
---

## Phase Summary

| Phase | Name                        | NIST AI RMF      | Key output (all in `rai-plan.md`)                                                 | State fields updated                                          |
|-------|-----------------------------|------------------|-----------------------------------------------------------------------------------|---------------------------------------------------------------|
| 1     | AI System Scoping           | Govern + Map     | `## System Definition` and `## Stakeholder Impact` sections                       | `currentPhase`, `entryMode`, `securityPlanRef`, `preflight`   |
| 2     | Risk Classification         | Govern           | `### Risk Classification Screening` subsection under `## System Definition`       | `riskClassification`                                          |
| 3     | RAI Standards Mapping       | Govern + Measure | `## Standards Mapping` section                                                    | `standardsMapped`, `principleTracker`                         |
| 4     | RAI Security Model Analysis | Measure          | `## Threat Addendum` section                                                      | `securityModelAnalysisStarted`, `raiThreatCount`              |
| 5     | RAI Impact Assessment       | Manage           | `## Control Surface Catalog`, `## Evidence Register`, and `## Tradeoffs` sections | `impactAssessmentGenerated`, `evidenceRegisterComplete`       |
| 6     | Review and Handoff          | Manage           | `## Review Summary` section, backlog items                                        | `handoffGenerated`, `signingRequested`, `signingManifestPath` |

## Phase 1: AI System Scoping

> NIST AI RMF alignment: Govern + Map

### Purpose

Establish the AI system's boundaries, identify all AI and ML components, and map stakeholder roles and data flows. This phase provides the foundation for every subsequent assessment phase.

### Inputs

* User answers to scoping questions (capture mode)
* PRD or BRD artifacts (from-prd mode)
* Security plan `state.json` and `aiComponents` array (from-security-plan mode)
* Optional document or Mural templates

### Process

Before beginning the scoping interview, the agent resolves the project slug and output preferences, then runs the Phase 1 preflight sequence:

1. Discover optional document and Mural templates. Validate and persist references by kind without URLs, credentials, or signed query data.
2. When templates exist, create assessment-content.md for their structure, output requirements, stable IDs, and recovery mappings. Persist a non-empty stableIdMap within every document or Mural template object. Treat placeholders as layout rather than content capacity.
3. Discover project materials and evidence. Inspect PRD or security-plan content here, and inspect recent communications only when WorkIQ is available and the user grants permission.
4. When templates exist, populate assessment-content.md, record evidence gaps, and expand it as needed while keeping rai-plan.md authoritative. Stable-ID and evidence-gap handling are applied during this step.

After preflight, the agent runs an exploration-first scoping interview, a compact set of questions per turn (3 to 5 gap-focused questions in `from-prd` and `from-security-plan` modes), covering:

* AI system purpose and intended outcomes
* Technology stack, model types, and frameworks
* Stakeholder roles (developers, operators, affected individuals, oversight bodies)
* Data inputs, training data sources, and output destinations
* Deployment model (cloud, edge, hybrid, on-device)
* Intended and unintended use contexts

In `from-security-plan` mode, AI components from the security plan are pre-populated and the agent focuses on RAI-specific aspects not covered during security assessment.

### Outputs

* `rai-plan.md` `## System Definition` section: AI system inventory, component catalog, and deployment context (with an `### AI Component Inventory` subsection)
* `rai-plan.md` `## Stakeholder Impact` section: Stakeholder roles, power dynamics, and impact pathways
* `assessment-content.md` (when templates are supplied)

### State Transitions

| Field             | Before                                           | After                                                                                                                   |
|-------------------|--------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| `currentPhase`    | 1                                                | 2                                                                                                                       |
| `entryMode`       | set during init                                  | unchanged                                                                                                               |
| `securityPlanRef` | null                                             | path (if from-security-plan)                                                                                            |
| `preflight`       | `{ templates: [], assessmentContentFile: null }` | `{ templates: [...], assessmentContentFile: "..." }` when templates exist; `assessmentContentFile` stays null otherwise |

## Phase 2: Risk Classification

> NIST AI RMF alignment: Govern

### Purpose

Screen the AI system for risk using NIST AI RMF 1.0 trustworthiness characteristics to determine the suggested assessment depth tier for subsequent phases. The prohibited uses gate executes first, then three risk indicators derived from NIST subcategories determine the suggested depth tier.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1

### Process

The agent evaluates three risk indicators derived from NIST AI RMF 1.0 trustworthiness characteristics:

| Indicator                 | NIST source                                                                   | Method      | Domain                                                                              |
|---------------------------|-------------------------------------------------------------------------------|-------------|-------------------------------------------------------------------------------------|
| `safety_reliability`      | Valid and Reliable, Safe                                                      | Binary      | Physical harm, psychological injury, operational disruption from unreliable outputs |
| `rights_fairness_privacy` | Accountable and Transparent, Privacy-Enhanced, Fair with Harmful Bias Managed | Categorical | Discrimination, rights restriction, equitable access, personal data misuse          |
| `security_explainability` | Secure and Resilient, Explainable and Interpretable                           | Continuous  | Adversarial attacks, data poisoning, model theft, inability to explain decisions    |

Each indicator uses its own assessment method (binary, categorical, or continuous). When the user has supplied custom risk indicator extensions, those are incorporated as additional evaluation criteria alongside the default NIST-derived indicators.

### Depth Tier Assignment

| Activated count | Suggested tier |
|-----------------|----------------|
| 0               | Basic          |
| 1               | Standard       |
| 2+              | Comprehensive  |

### Outputs

* Risk classification screening summary in the `### Risk Classification Screening` subsection under `## System Definition` in `rai-plan.md`

### State Transitions

| Field                | Before                                            | After                                                                 |
|----------------------|---------------------------------------------------|-----------------------------------------------------------------------|
| `currentPhase`       | 2                                                 | 3                                                                     |
| `riskClassification` | default NIST AI RMF indicators, not yet evaluated | `indicators` evaluated, `activatedCount` and `suggestedDepthTier` set |

## Phase 3: RAI Standards Mapping

> NIST AI RMF alignment: Govern + Measure

### Purpose

Map each AI component against NIST AI RMF 1.0 trustworthiness characteristics and subcategories. Establish the evaluation framework used in Phases 4 and 5.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1

### Process

The agent maps components against seven NIST AI RMF 1.0 trustworthiness characteristics:

| Characteristic                 | Focus area                                                   |
|--------------------------------|--------------------------------------------------------------|
| Valid and Reliable             | Accurate outputs, consistent performance, degradation paths  |
| Safe                           | Physical and psychological harm prevention, failure modes    |
| Secure and Resilient           | Adversarial robustness, data protection, recovery mechanisms |
| Accountable and Transparent    | Oversight mechanisms, audit trails, decision traceability    |
| Explainable and Interpretable  | Model interpretability, decision explanation, disclosure     |
| Privacy-Enhanced               | Data minimization, consent, inference prevention             |
| Fair with Harmful Bias Managed | Bias detection, equitable outcomes, allocation harms         |

For each characteristic-component pair, the agent identifies:

* Applicable NIST AI RMF subcategories
* Regulatory jurisdiction and framework obligations
* Existing compliance posture

When the assessment requires detail beyond the embedded standards, the planner uses supplied authoritative references or an available research capability for versioned lookups of specific frameworks (WAF, CAF, ISO 42001, EU AI Act details). The embedded `rai-standards` EU AI Act reference is read when an EU jurisdiction applies.

### Outputs

* `rai-plan.md` `## Standards Mapping` section: Characteristic-by-component mapping with NIST subcategory references and compliance gaps

### State Transitions

| Field              | Before                                          | After                                                                               |
|--------------------|-------------------------------------------------|-------------------------------------------------------------------------------------|
| `currentPhase`     | 3                                               | 4                                                                                   |
| `standardsMapped`  | false                                           | true                                                                                |
| `principleTracker` | `mappedInPhase3: false` for each characteristic | `mappedInPhase3: true` and `suggestedStatus` updated for each characteristic mapped |

## Phase 4: RAI Security Model Analysis

> NIST AI RMF alignment: Measure

### Purpose

Identify AI-specific threats across all components using a structured threat taxonomy. Each threat receives a unique identifier and concern level.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1
* `rai-plan.md` `## Standards Mapping` section from Phase 3
* Security plan threat catalog (when using from-security-plan mode)

### Process

The agent applies threat analysis across seven AI-specific categories:

| Category            | Threat focus                                                |
|---------------------|-------------------------------------------------------------|
| Data poisoning      | Manipulation of training or fine-tuning data                |
| Model evasion       | Adversarial inputs designed to cause misclassification      |
| Prompt injection    | Manipulation of LLM prompts to override instructions        |
| Output manipulation | Altering model outputs in transit or post-processing        |
| Bias amplification  | Model behavior that reinforces or amplifies existing biases |
| Privacy leakage     | Extraction of training data, PII, or sensitive information  |
| Misuse escalation   | System capabilities repurposed for unintended harmful uses  |

Each threat receives a sequential identifier in `T-RAI-{NNN}` format. When a threat overlaps with a Security Planner operational bucket, it also receives a `T-{BUCKET}-AI-{NNN}` cross-reference ID. In `from-security-plan` mode, numbering continues from the security plan's threat count to maintain a unified threat registry.

### Concern Level Assessment

Each threat is assigned a concern level based on contextual analysis rather than a fixed matrix:

| Concern level | Meaning                                                        |
|---------------|----------------------------------------------------------------|
| Low           | Threat is unlikely to manifest or impact is minimal            |
| Moderate      | Threat warrants attention and monitoring                       |
| High          | Threat requires active mitigation before production deployment |

### Outputs

* `rai-plan.md` `## Threat Addendum` section: Threat catalog with IDs, categories, affected control surface, trust boundary, concern levels, and proposed mitigations

### State Transitions

| Field                          | Before                                                              | After                       |
|--------------------------------|---------------------------------------------------------------------|-----------------------------|
| `currentPhase`                 | 4                                                                   | 5                           |
| `securityModelAnalysisStarted` | false                                                               | true                        |
| `raiThreatCount`               | 0, or the security plan's threat count in `from-security-plan` mode | count of identified threats |

## Phase 5: RAI Impact Assessment

> NIST AI RMF alignment: Manage

### Purpose

Explore control surface completeness for each identified threat. Document evidence of existing mitigations, identify gaps, and analyze tradeoffs between competing trustworthiness characteristics.

### Inputs

* `rai-plan.md` `## Threat Addendum` section from Phase 4
* `rai-plan.md` `## Standards Mapping` section from Phase 3
* Evidence provided by the user or discovered in the codebase

### Process

For each threat identified in Phase 4, the agent evaluates:

* Whether a control or mitigation exists
* What evidence supports the control's effectiveness
* Whether the control introduces tradeoffs with other trustworthiness characteristics
* What gaps remain and what remediation is recommended

Common tradeoff examples:

| Tradeoff                 | Example                                                                         |
|--------------------------|---------------------------------------------------------------------------------|
| Transparency vs. Privacy | Explaining model decisions may reveal sensitive training data                   |
| Fairness vs. Performance | Debiasing techniques may reduce model accuracy for some populations             |
| Safety vs. Inclusiveness | Conservative safety filters may disproportionately restrict certain user groups |

### Outputs

* `rai-plan.md` `## Control Surface Catalog` section: Control inventory mapped to threats with effectiveness ratings
* `rai-plan.md` `## Evidence Register` section: Evidence log documenting existing mitigations, gaps, and collection difficulty
* `rai-plan.md` `## Tradeoffs` section: Characteristic conflict analysis with resolution recommendations

The Control Surface Catalog and Evidence Register sections are agentic content that includes only the AI-content transparency note. The Tradeoffs section is human-facing content that also includes the human review checkbox. See [Handoff Pipeline](handoff-pipeline#artifact-attribution-and-review) for the complete footer classification.

### State Transitions

| Field                       | Before | After |
|-----------------------------|--------|-------|
| `currentPhase`              | 5      | 6     |
| `impactAssessmentGenerated` | false  | true  |
| `evidenceRegisterComplete`  | false  | true  |

## Phase 6: Review and Handoff

> NIST AI RMF alignment: Manage

### Purpose

Generate a review summary covering observations across six dimensions and produce backlog items for identified gaps. Hand off to ADO or GitHub.

### Inputs

* Completed `rai-plan.md` sections from Phases 1-5
* User preferences for backlog format and handoff system

### Process

The agent generates a review summary covering observations across six dimensions:

| Dimension                     | What it covers                                                                  |
|-------------------------------|---------------------------------------------------------------------------------|
| Scope Boundary Clarity        | Whether the AI system's boundaries, components, and context are clearly defined |
| Risk Identification Coverage  | Whether threats and risk indicators were identified across all components       |
| Control Surface Adequacy      | Whether controls cover the identified threats                                   |
| Evidence Sufficiency          | Whether evidence supports each control claim                                    |
| Future Work Governance        | Whether open gaps are captured as owned, trackable follow-up work               |
| Risk Classification Alignment | Whether the assessment depth matches the risk classification                    |

The review summary presents observations and maturity indicators rather than numeric scores. Findings are organized to support handoff decisions and backlog prioritization.

### Backlog Generation

Gaps identified across Phases 3-5 are converted to work items using the same dual-platform format as the Security Planner:

* ADO work items use `WI-RAI-{NNN}` temporary IDs
* GitHub issues use `{{RAI-TEMP-N}}` temporary IDs
* Default autonomy tier is Partial (`partial`): the user approves each batch of 5-10 drafted items before they are created. Manual handoff (`guided`) emits local drafts only, and Full (`full`) requires explicit advance authorization for the scoped batch

### Outputs

* `rai-plan.md` `## Review Summary` section: Observations across six dimensions and maturity indicators
* Backlog drafts in `ado-backlog-handoff.md` and/or `github-backlog-handoff.md`, for the selected target
* `artifact-manifest.json` (SHA-256 manifest) when artifact signing is accepted

All Phase 6 artifacts are human-facing and include the AI-content transparency note and human review checkbox. Each backlog handoff file, the handoff summary, and the compact handoff summary also end with the verbatim RAI Planning CAUTION. See [Handoff Pipeline](handoff-pipeline#artifact-attribution-and-review) for the complete footer classification.

### State Transitions

| Field                 | Before                              | After                                                                                                          |
|-----------------------|-------------------------------------|----------------------------------------------------------------------------------------------------------------|
| `currentPhase`        | 6                                   | 6 (terminal)                                                                                                   |
| `handoffGenerated`    | `{ "ado": false, "github": false }` | `true` for each platform generated (for example `{ "ado": true, "github": false }` when only ADO was targeted) |
| `signingRequested`    | false                               | true when artifact signing is accepted                                                                         |
| `signingManifestPath` | null                                | path of `artifact-manifest.json` when signing is accepted                                                      |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
