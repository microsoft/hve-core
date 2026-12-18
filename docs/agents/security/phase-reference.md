# Phase Reference

Each phase of `/security mode=planning` defines concrete inputs, outputs, state transitions, and gate behavior. This reference documents how the skill progresses through a complete security plan.

## Phase Summary

| Phase | Name               | Key output                     | State fields updated                                 | Gate type           |
|-------|--------------------|--------------------------------|------------------------------------------------------|---------------------|
| 1     | Project Scoping    | Scope definition               | `entryMode`, `context`, `raiEnabled`, `aiComponents` | Hard gate           |
| 2     | Bucket Analysis    | Bucket classification          | `bucketsCompleted`                                   | Summary-and-advance |
| 3     | Standards Mapping  | Controls per bucket            | `standardsMapped`                                    | Summary-and-advance |
| 4     | Security Model     | Threat catalog                 | `riskSurfaceStarted`                                 | Hard gate           |
| 5     | Backlog Generation | Work items                     | `handoffGenerated`                                   | Summary-and-advance |
| 6     | Review & Handoff   | Summary and RAI recommendation | `raiRecommendationShown`, `raiPlannerDispatched`     | Hard gate           |

Gate status is recorded under `phaseGates` in `state.json`. Phases 1, 4, and 6 are hard gates requiring explicit confirmation before advancing, while Phases 2, 3, and 5 are summary-and-advance gates. Cross-cutting fields (`noticeLog`, `disclaimerShownAt`, `referencesProcessed`) accumulate across every phase.

## Phase 1: Project Scoping

### Purpose

Capture the project's purpose, technology stack, deployment model, data classification, and compliance targets, and detect AI or ML components that warrant a downstream Responsible AI plan.

### Inputs

* User responses to scoping questions (`capture` mode).
* PRD or BRD artifacts under `.copilot-tracking/prd-sessions/` and `.copilot-tracking/brd-sessions/` (`from-prd` mode).

### Process

The workflow asks 3 to 5 questions per turn covering:

* Project purpose and business context.
* Technology stack and programming languages.
* Deployment model (cloud, on-premises, hybrid).
* Data classification and sensitivity levels.
* Compliance and regulatory requirements.
* AI and ML component identification.

### Outputs

* Completed scope definition in the security plan Markdown file.
* Project context stored under `context` (`techStack`, `deploymentModel`, `dataClassification`, `complianceTargets`).
* AI and ML detection results stored in state (`raiEnabled`, `raiScope`, `raiTier`, `aiComponents`).

### State Transitions

| Field          | Before | After                                                   |
|----------------|--------|---------------------------------------------------------|
| `currentPhase` | 1      | 2 (on user confirmation)                                |
| `entryMode`    | unset  | `from-prd` or `capture`                                 |
| `context`      | empty  | Tech stack, deployment, data classification, compliance |
| `raiEnabled`   | unset  | `true` or `false`                                       |
| `raiScope`     | unset  | `none`, `embedded`, or `delegated`                      |
| `raiTier`      | unset  | `none` through `comprehensive`                          |

## Phase 2: Bucket Analysis

### Purpose

Classify all application components into operational buckets with a cross-cutting overlay.

### Operational Buckets

| Bucket                | Covers                                                 |
|-----------------------|--------------------------------------------------------|
| Infrastructure        | Networking, compute, storage, cloud resources          |
| DevOps / Platform-ops | CI/CD pipelines, deployment, monitoring                |
| Build                 | Build systems, dependency management, artifact signing |
| Messaging             | Queues, event buses, pub/sub, webhooks                 |
| Data                  | Databases, caches, data lakes, ETL pipelines           |
| Web / UI / Reporting  | Frontend apps, APIs, dashboards, reporting             |
| Identity / Auth       | Authentication, authorization, secrets management      |

The cross-cutting `GS` overlay captures shared controls spanning multiple buckets, such as audit logging, encryption at rest, and network segmentation.

### Process

The workflow walks through each bucket to map components and cross-cutting controls. Components can appear in multiple buckets.

### State Transitions

| Field              | Before | After                            |
|--------------------|--------|----------------------------------|
| `currentPhase`     | 2      | 3 (on user confirmation)         |
| `bucketsCompleted` | `[]`   | Populated with completed buckets |

## Phase 3: Standards Mapping

### Purpose

Map each operational bucket to applicable controls from OWASP Top 10, NIST SP 800-53, and CIS Benchmarks.

### Frameworks

| Framework      | Scope                         | Usage                              |
|----------------|-------------------------------|------------------------------------|
| OWASP Top 10   | Web application risks         | Mapped to Web/UI and Data buckets  |
| NIST SP 800-53 | Security and privacy controls | Mapped across all buckets          |
| CIS Benchmarks | Configuration baselines       | Mapped to Infrastructure and Build |

When cloud-hosted components are in scope, the workflow activates `/rpi phase=research` for Well-Architected Framework (WAF) and Cloud Adoption Framework (CAF) runtime lookups.

### State Transitions

| Field             | Before | After                         |
|-------------------|--------|-------------------------------|
| `currentPhase`    | 3      | 4 (on user confirmation)      |
| `standardsMapped` | `[]`   | Populated with mapped buckets |

## Phase 4: Security Model Analysis

### Purpose

Perform STRIDE threat modeling per bucket, producing a structured threat catalog.

### STRIDE Categories

<!-- cspell:disable -->
| Category                   | Question the threat answers                              |
|----------------------------|----------------------------------------------------------|
| **S**poofing               | Can an attacker impersonate a legitimate user or system? |
| **T**ampering              | Can data or code be modified without detection?          |
| **R**epudiation            | Can actions be denied or hidden?                         |
| **I**nformation Disclosure | Can sensitive data be exposed?                           |
| **D**enial of Service      | Can the system be made unavailable?                      |
| **E**levation of Privilege | Can an attacker gain unauthorized access?                |
<!-- cspell:enable -->

### Threat Identification Format

Each threat receives a unique identifier in `T-{BUCKET}-{NNN}` format, where `BUCKET` identifies the operational bucket and `NNN` is sequential.

### Severity Rating

Threats use a likelihood-impact matrix:

| Likelihood x Impact | Result   |
|---------------------|----------|
| High x High         | Critical |
| High x Medium       | High     |
| Medium x High       | High     |
| Medium x Medium     | Medium   |
| Low x any           | Low      |

### State Transitions

| Field                | Before  | After  |
|----------------------|---------|--------|
| `currentPhase`       | 4       | 5      |
| `riskSurfaceStarted` | `false` | `true` |

## Phase 5: Backlog Generation

### Purpose

Convert identified threats into actionable backlog items with acceptance criteria and autonomy tier assignments ready for `/backlog mode=execute`.

### Work Item Formats

| Platform | ID format        | Example          |
|----------|------------------|------------------|
| ADO      | `WI-SEC-{NNN}`   | `WI-SEC-001`     |
| GitHub   | `{{SEC-TEMP-N}}` | `{{SEC-TEMP-1}}` |

### Autonomy Tiers

| Tier    | Human involvement          | Typical use                             |
|---------|----------------------------|-----------------------------------------|
| Full    | Pre-approves batch run     | Low-risk configuration changes          |
| Partial | Review and approve         | Default for most security remediations  |
| Manual  | Human plans and implements | Architectural changes, policy decisions |

### State Transitions

| Field              | Before                        | After              |
|--------------------|-------------------------------|--------------------|
| `currentPhase`     | 5                             | 6                  |
| `handoffGenerated` | `{ado: false, github: false}` | Updated per target |

## Phase 6: Review and Handoff

### Purpose

Validate the complete analysis, present a summary, and recommend `/responsible-ai mode=planning` when AI or ML components are in scope.

### Review Checklist

Validation confirms:

* All operational buckets have been classified.
* Standards are mapped for every in-scope bucket.
* Threats exist per bucket with severity ratings.
* Backlog items link back to source threats.
* AI and ML components (when detected) are flagged for Responsible AI assessment.

### Responsible AI Recommendation

When `raiEnabled` is `true`, Phase 6:

1. Recommends invoking `/responsible-ai mode=planning` in `from-security-plan` mode.
2. Sets `securityPlanRef` to the Security Planner `state.json`.
3. Sets `raiRecommendationShown` to `true` after presenting the recommendation.
4. Sets `raiPlannerDispatched` to `true` only once you actually launch the Responsible AI follow-up.

### State Transitions

| Field                    | Before  | After                                           |
|--------------------------|---------|-------------------------------------------------|
| `currentPhase`           | 6       | 6                                               |
| `raiRecommendationShown` | `false` | `true`                                          |
| `raiPlannerDispatched`   | `false` | `true` (only after the user starts the handoff) |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
