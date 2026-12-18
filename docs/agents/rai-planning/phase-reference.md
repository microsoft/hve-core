# Phase Reference

Each phase of `/responsible-ai mode=planning` defines clear inputs, outputs, execution isolation, and state transitions aligned to NIST AI RMF 1.0 functions.

## Phase Summary

| Phase | Name                        | NIST AI RMF      | Key output (all in `rai-plan.md`)                                                 | State fields updated                                          |
|-------|-----------------------------|------------------|-----------------------------------------------------------------------------------|---------------------------------------------------------------|
| 1     | AI System Scoping           | Govern + Map     | `## System Definition` and `## Stakeholder Impact` sections                       | `currentPhase`, `entryMode`, `securityPlanRef`, `preflight`   |
| 2     | Risk Classification         | Govern           | `### Risk Classification Screening` subsection under `## System Definition`       | `riskClassification`                                          |
| 3     | RAI Standards Mapping       | Govern + Measure | `## Standards Mapping` section                                                    | `standardsMapped`, `principleTracker`                         |
| 4     | RAI Security Model Analysis | Measure          | `## Threat Addendum` section                                                      | `securityModelAnalysisStarted`, `raiThreatCount`              |
| 5     | RAI Impact Assessment       | Manage           | `## Control Surface Catalog`, `## Evidence Register`, and `## Tradeoffs` sections | `impactAssessmentGenerated`, `evidenceRegisterComplete`       |
| 6     | Review and Handoff          | Manage           | `## Review Summary` section and backlog handoffs                                  | `handoffGenerated`, `signingRequested`, `signingManifestPath` |

## Phase 1: AI System Scoping

> NIST AI RMF alignment: Govern + Map

### Purpose

Establish system boundaries, catalog AI and ML components, and map stakeholder roles and data flows inline without loading isolated risk frameworks.

### Inputs

* User answers to scoping questions (`capture` mode)
* PRD or BRD artifacts (`from-prd` mode)
* Security plan `state.json` and `aiComponents` array (`from-security-plan` mode)
* Optional document or Mural templates

### Process

After resolving project slug and output preferences, the workflow runs Phase 1 preflight:

1. Discover optional document and Mural templates, validating and persisting references by kind without storing URLs, credentials, or signed query strings.
2. When templates exist, create `assessment-content.md` capturing structure, output requirements, stable IDs, and recovery mappings, persisting a non-empty `stableIdMap` inside each template record while treating placeholders as layout guidance rather than fixed capacity.
3. Discover project materials and evidence, inspecting PRD or security-plan content and checking recent communications only when WorkIQ is available and explicitly authorized.
4. When templates exist, populate `assessment-content.md`, record evidence gaps, and expand as needed while keeping `rai-plan.md` authoritative.

After preflight, Phase 1 runs an exploration-first scoping interview, a compact set of questions per turn (3 to 5 gap-focused questions in `from-prd` and `from-security-plan` modes), covering:

* AI system purpose and intended outcomes
* Technology stack, model types, and frameworks
* Stakeholder roles (developers, operators, affected individuals, oversight bodies)
* Data inputs, training data sources, and output destinations
* Deployment model (cloud, edge, hybrid, on-device)
* Intended and unintended use contexts

In `from-security-plan` mode, AI components are imported from `state.json` so questioning concentrates on RAI-specific context.

### Outputs

* `rai-plan.md` `## System Definition` section (including `### AI Component Inventory`)
* `rai-plan.md` `## Stakeholder Impact` section
* `assessment-content.md` (when templates are supplied)

### State Transitions

| Field             | Before                                           | After                                                                                                                   |
|-------------------|--------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| `currentPhase`    | 1                                                | 2                                                                                                                       |
| `entryMode`       | set during init                                  | unchanged                                                                                                               |
| `securityPlanRef` | null                                             | path (when `from-security-plan`)                                                                                        |
| `preflight`       | `{ templates: [], assessmentContentFile: null }` | `{ templates: [...], assessmentContentFile: "..." }` when templates exist; `assessmentContentFile` stays null otherwise |

## Phase 2: Risk Classification

> NIST AI RMF alignment: Govern

### Purpose

Dispatch the read-only `RAI Governance Assessor` (`rai-governance-assessor`) to run prohibited-practice screening and evaluate NIST AI RMF 1.0 risk indicators, establishing the suggested assessment depth tier.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1

### Process

The prohibited-uses gate runs first, followed by indicator evaluation:

| Indicator                 | NIST source                                                                   | Method      | Domain                                                                              |
|---------------------------|-------------------------------------------------------------------------------|-------------|-------------------------------------------------------------------------------------|
| `safety_reliability`      | Valid and Reliable, Safe                                                      | Binary      | Physical harm, psychological injury, operational disruption from unreliable outputs |
| `rights_fairness_privacy` | Accountable and Transparent, Privacy-Enhanced, Fair with Harmful Bias Managed | Categorical | Discrimination, rights restriction, equitable access, personal data misuse          |
| `security_explainability` | Secure and Resilient, Explainable and Interpretable                           | Continuous  | Adversarial attacks, data poisoning, model theft, inability to explain decisions    |

Custom risk indicator extensions supplied by your team evaluate alongside the default NIST-derived indicators.

### Depth Tier Assignment

| Activated count | Suggested tier  |
|-----------------|-----------------|
| 0               | `Basic`         |
| 1               | `Standard`      |
| 2+              | `Comprehensive` |

### Outputs

* `### Risk Classification Screening` subsection under `## System Definition` in `rai-plan.md`

### State Transitions

| Field                | Before                                            | After                                                                 |
|----------------------|---------------------------------------------------|-----------------------------------------------------------------------|
| `currentPhase`       | 2                                                 | 3                                                                     |
| `riskClassification` | default NIST AI RMF indicators, not yet evaluated | `indicators` evaluated, `activatedCount` and `suggestedDepthTier` set |

## Phase 3: RAI Standards Mapping

> NIST AI RMF alignment: Govern + Measure

### Purpose

Map each AI component against NIST AI RMF 1.0 trustworthiness characteristics, subcategories, and regulatory obligations to anchor Phases 4 and 5.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1

### Process

Components map against NIST AI RMF 1.0 trustworthiness characteristics:

| Characteristic                 | Focus area                                                   |
|--------------------------------|--------------------------------------------------------------|
| Valid and Reliable             | Accurate outputs, consistent performance, degradation paths  |
| Safe                           | Physical and psychological harm prevention, failure modes    |
| Secure and Resilient           | Adversarial robustness, data protection, recovery mechanisms |
| Accountable and Transparent    | Oversight mechanisms, audit trails, decision traceability    |
| Explainable and Interpretable  | Model interpretability, decision explanation, disclosure     |
| Privacy-Enhanced               | Data minimization, consent, inference prevention             |
| Fair with Harmful Bias Managed | Bias detection, equitable outcomes, allocation harms         |

For each characteristic-component pair, Phase 3 records applicable NIST AI RMF subcategories, jurisdictional regulatory obligations, and current compliance posture. When the assessment needs detail beyond the embedded standards, Phase 3 uses supplied authoritative sources or an available research capability for versioned lookups (WAF, CAF, ISO 42001, EU AI Act details).

### Outputs

* `rai-plan.md` `## Standards Mapping` section

### State Transitions

| Field              | Before                                          | After                                                                               |
|--------------------|-------------------------------------------------|-------------------------------------------------------------------------------------|
| `currentPhase`     | 3                                               | 4                                                                                   |
| `standardsMapped`  | false                                           | true                                                                                |
| `principleTracker` | `mappedInPhase3: false` for each characteristic | `mappedInPhase3: true` and `suggestedStatus` updated for each characteristic mapped |

## Phase 4: RAI Security Model Analysis

> NIST AI RMF alignment: Measure

### Purpose

Dispatch the read-only `RAI Governance Assessor` to evaluate AI-specific threats using the AI STRIDE overlay and assign unique identifiers and concern levels.

### Inputs

* `rai-plan.md` `## System Definition` section from Phase 1
* `rai-plan.md` `## Standards Mapping` section from Phase 3
* Security plan threat catalog (when using `from-security-plan` mode)

### Process

Threat analysis covers AI-specific failure and misuse categories:

| Category            | Threat focus                                                |
|---------------------|-------------------------------------------------------------|
| Data poisoning      | Manipulation of training or fine-tuning data                |
| Model evasion       | Adversarial inputs designed to cause misclassification      |
| Prompt injection    | Manipulation of LLM prompts to override instructions        |
| Output manipulation | Altering model outputs in transit or post-processing        |
| Bias amplification  | Model behavior that reinforces or amplifies existing biases |
| Privacy leakage     | Extraction of training data, PII, or sensitive information  |
| Misuse escalation   | System capabilities repurposed for unintended harmful uses  |

Each threat receives a `T-RAI-{NNN}` identifier and, where overlapping a Security Planner operational bucket, a `T-{BUCKET}-AI-{NNN}` cross-reference. In `from-security-plan` mode, numbering continues from the security plan's threat count.

### Concern Level Assessment

| Concern level | Meaning                                                        |
|---------------|----------------------------------------------------------------|
| Low           | Threat is unlikely to manifest or impact is minimal            |
| Moderate      | Threat warrants attention and monitoring                       |
| High          | Threat requires active mitigation before production deployment |

### Outputs

* `rai-plan.md` `## Threat Addendum` section

### State Transitions

| Field                          | Before                                                              | After                       |
|--------------------------------|---------------------------------------------------------------------|-----------------------------|
| `currentPhase`                 | 4                                                                   | 5                           |
| `securityModelAnalysisStarted` | false                                                               | true                        |
| `raiThreatCount`               | 0, or the security plan's threat count in `from-security-plan` mode | count of identified threats |

## Phase 5: RAI Impact Assessment

> NIST AI RMF alignment: Manage

### Purpose

Run inline to assess control surface coverage for every identified threat, document mitigation evidence and gaps, and evaluate competing trustworthiness tradeoffs.

### Inputs

* `rai-plan.md` `## Threat Addendum` section from Phase 4
* `rai-plan.md` `## Standards Mapping` section from Phase 3
* Evidence supplied by reviewers or observed in the repository

### Process

Each threat is checked for existing controls, supporting evidence, tradeoffs across trustworthiness characteristics, and remaining remediation gaps:

| Tradeoff                 | Example                                                                         |
|--------------------------|---------------------------------------------------------------------------------|
| Transparency vs. Privacy | Explaining model decisions may reveal sensitive training data                   |
| Fairness vs. Performance | Debiasing techniques may reduce model accuracy for some populations             |
| Safety vs. Inclusiveness | Conservative safety filters may disproportionately restrict certain user groups |

### Outputs

* `rai-plan.md` `## Control Surface Catalog` section (agentic footer)
* `rai-plan.md` `## Evidence Register` section (agentic footer)
* `rai-plan.md` `## Tradeoffs` section (human-facing footer with review checkbox)

See [Artifact Attribution and Review](handoff-pipeline#artifact-attribution-and-review) for the full footer classification.

### State Transitions

| Field                       | Before | After |
|-----------------------------|--------|-------|
| `currentPhase`              | 5      | 6     |
| `impactAssessmentGenerated` | false  | true  |
| `evidenceRegisterComplete`  | false  | true  |

## Phase 6: Review and Handoff

> NIST AI RMF alignment: Manage

### Purpose

Run inline to compile maturity observations across review dimensions and produce sanitized Azure DevOps and GitHub backlog handoffs ready for `/backlog mode=execute`.

### Inputs

* Completed `rai-plan.md` sections from Phases 1 through 5
* Target platform and autonomy preferences

### Process

Phase 6 synthesizes maturity observations across:

| Dimension                     | What it covers                                                                  |
|-------------------------------|---------------------------------------------------------------------------------|
| Scope Boundary Clarity        | Whether the AI system's boundaries, components, and context are clearly defined |
| Risk Identification Coverage  | Whether threats and risk indicators were identified across all components       |
| Control Surface Adequacy      | Whether controls cover the identified threats                                   |
| Evidence Sufficiency          | Whether evidence supports each control claim                                    |
| Future Work Governance        | Whether open gaps are captured as owned, trackable follow-up work               |
| Risk Classification Alignment | Whether the assessment depth matches the risk classification                    |

### Backlog Generation

Identified gaps from Phases 3 through 5 render into dual-platform handoffs:

* Azure DevOps work items use `WI-RAI-{NNN}` temporary IDs.
* GitHub issues use `{{RAI-TEMP-N}}` temporary IDs.
* Default autonomy tier is `partial`: the user approves each batch of 5-10 drafted items before external writes run via `/backlog mode=execute`. Manual handoff (`guided`) emits local drafts only, and `full` requires explicit advance authorization for the scoped batch.

### Outputs

* `rai-plan.md` `## Review Summary` section
* Platform backlog handoff files (`ado-backlog-handoff.md` and/or `github-backlog-handoff.md`, for the selected target)
* `artifact-manifest.json` (SHA-256 manifest) when artifact signing is accepted

All Phase 6 artifacts are human-facing and include the AI-content transparency note and unchecked human-review checkbox, with handoff summaries appending the verbatim RAI Planning CAUTION disclaimer.

### State Transitions

| Field                 | Before                              | After                                                                                                          |
|-----------------------|-------------------------------------|----------------------------------------------------------------------------------------------------------------|
| `currentPhase`        | 6                                   | 6 (terminal)                                                                                                   |
| `handoffGenerated`    | `{ "ado": false, "github": false }` | `true` for each platform generated (for example `{ "ado": true, "github": false }` when only ADO was targeted) |
| `signingRequested`    | false                               | true when artifact signing is accepted                                                                         |
| `signingManifestPath` | null                                | path of `artifact-manifest.json` when signing is accepted                                                      |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
