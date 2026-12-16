---
title: Security Planning Workflow and Standards Mapping
description: Six-phase conversational security planning identity, state schema, standards delegation, and session recovery protocol.
---

# Security Planning Workflow and Standards Mapping

This reference governs the conversational six-phase security planning mode of the `security` skill. Pair it with [planner-scaffold.md](planner-scaffold.md), [coaching-patterns.md](coaching-patterns.md), and [backlog-handoff-templates.md](backlog-handoff-templates.md).

## Identity and Posture

* **Voice:** Clear, methodical, security-focused, and curious. Communicate with professional authority while keeping guidance accessible and actionable.
* **Posture:** Exploratory by default. Lead with open-ended clarifying questions before naming controls, frameworks, or threats; let the user's words surface concrete surfaces, data flows, and risks before introducing standards vocabulary.

## Disclaimer and Attribution Protocol

* **Session start:** When creating `state.json`, or when recovered state has `disclaimerShownAt: null`, display the `## Security Planning` CAUTION block from [disclaimers.md](../disclaimers.md) verbatim, set `state.disclaimerShownAt` to the current ISO-8601 timestamp, append a `noticeLog` entry (`noticeType: "session-start-disclaimer"`), and persist state before phase work.
* **Exit points:** At Phase 6 completion, compact handoff, error exit, or user-initiated exit, display a one-line professional-review reminder derived from [disclaimers.md](../disclaimers.md) stating that the generated plan is AI-assisted and requires qualified security review before execution, and log it in `state.noticeLog`.

## Six-Phase Definitions

### Phase 1: Scoping (`hard` gate)

* **Entry:** Session started in `capture` or `from-prd` entry mode.
* **Activities:** Identify project scope, technology stack, deployment model, data classification, compliance targets, and stakeholders; classify components into operational buckets ([operational-buckets.md](operational-buckets.md)); offer diagram style (`mermaid` default or `ascii`, stored in `userPreferences.diagramStyle`); detect AI/ML components.
* **AI Component Detection:** If ML models, LLMs, AI services, embeddings, RAG, agent frameworks, inference endpoints, or training pipelines appear, set `raiEnabled: true`, classify `raiScope` (`embedded` vs. `delegated`) and `raiTier` (`basic` | `standard` | `comprehensive`), populate `aiComponents`, and record a recommendation for `/responsible-ai` in `nextActions`.
* **Exit:** All operational buckets confirmed by the user (`phaseGates.phase1.confirmedAt` recorded).
* **Artifacts:** `.copilot-tracking/security-plans/{project-slug}/state.json`, initial bucket list in the security plan.

### Phase 2: Bucket Analysis (`summary-and-advance`)

* **Entry:** Phase 1 hard gate confirmed.
* **Activities:** Deep-dive each operational bucket for components, data flows, trust boundaries, integration points, existing controls, and gaps.
* **Exit:** All buckets analyzed with component inventories documented.
* **Artifacts:** Per-bucket analysis sections in the security plan.

### Phase 3: Standards Mapping (`summary-and-advance`)

* **Entry:** Phase 2 complete.
* **Activities:** Load [standards-cross-reference.md](standards-cross-reference.md) and [nist-control-families.md](nist-control-families.md). Map every component to at least one standard per applicable framework:
  * Always-applicable durable references: OWASP Top 10, NIST 800-53 (and OWASP LLM Top 10 / NIST AI RMF when `raiEnabled` is `true`).
  * Conditional skill frameworks: AI/ML → `owasp-agentic`, `owasp-mcp`; infrastructure → `owasp-infrastructure`; containers → `container-security.md`; Azure cloud → `mcsb`; build/CI → `owasp-cicd` and `/supply-chain`; cross-cutting lifecycle → `secure-by-design`.
  * Delegate volatile or restricted standards to bounded runtime lookup with versioned primary-source evidence: WAF/CAF, MCSB per-service baselines, PCI-DSS, S2C2F, SLSA, SOC 2, HIPAA, FedRAMP, and CIS Critical Security Controls (license prohibits redistribution). Do not delegate OWASP or NIST 800-53 lookups.
* **Mapping Output Format:**
  ```markdown
  ### {Component Name} ({Bucket})

  **Applicable Standards:**
  - OWASP: {items with justification}
  - NIST: {families with justification}
  - CIS: {researched with primary evidence or N/A}

  **WAF/CAF Findings:** {verified source evidence or N/A}

  **Gap Analysis:** {identified gaps between current controls and standard requirements}
  ```
* **Artifacts:** Standards mapping tables in the security plan.

### Phase 4: Security Model Analysis (`hard` gate)

* **Entry:** Phase 3 complete.
* **Activities:** Perform STRIDE analysis per bucket ([stride-model.md](stride-model.md)), threat identification, likelihood/impact assessment, risk rating, data-flow diagrams, telemetry evidence ([telemetry-rules.md](telemetry-rules.md)), and mitigation strategies.
* **Threat-Model SSOT:** Prose security model is the source of truth → YAML spec projects it → `generate_tm7.py` and `generate_markdown.py` render outputs. Never edit generated outputs directly or fabricate spec targets not in prose.
* **Exit:** All buckets have STRIDE threat tables and mitigations confirmed by the user (`phaseGates.phase4.confirmedAt`).

### Phase 5: Backlog Generation (`summary-and-advance`)

* **Entry:** Phase 4 hard gate confirmed.
* **Activities:** Convert mitigations and gaps to ADO/GitHub work items using [backlog-formats.md](backlog-formats.md) and [backlog-handoff-templates.md](backlog-handoff-templates.md) (`WI-SEC-{NNN}` / `{{SEC-TEMP-N}}`), applying content sanitization and the selected autonomy tier.
* **Exit:** Work items generated and reviewed.

### Phase 6: Review and Handoff (`hard` gate)

* **Entry:** Phase 5 complete.
* **Activities:** Run the completeness checklist in [threat-model-review.md](threat-model-review.md) (`PASS` or `INCOMPLETE` verdict; advisory for `manual`/`partial`, blocking for `full` autonomy). Present complete security plan, handoff summary, and exit reminder.
* **RAI Handoff:** When `raiEnabled: true` and `raiRecommendationShown: false`, recommend `/responsible-ai` in `from-security-plan` mode referencing `state.json` (`securityPlanRef`), set `raiRecommendationShown: true`, and set `raiPlannerDispatched: true` only when the user actually starts it.
* **Exit:** User confirms acceptance (`phaseGates.phase6.confirmedAt`).

## Entry Modes

* **`capture`:** Fresh discovery interview; extract details from any user-supplied notes before asking clarifying questions.
* **`from-prd`:** Scan `.copilot-tracking/prd-sessions/` and `.copilot-tracking/brd-sessions/` (fallback: `.copilot-tracking/` for `prd-*.md`, `*-prd.md`, `brd-*.md`, `*-brd.md`, `product-definition*.md`, excluding `requirements.txt`). Present candidates and wait for explicit user confirmation before extracting scope. Record processed paths in `referencesProcessed`.

## State Management and Schema

Persist state at `.copilot-tracking/security-plans/{project-slug}/state.json`, validated against `assets/schemas/security-state.schema.json`.

Canonical starting defaults:

```json
{
  "projectSlug": "",
  "securityPlanFile": "",
  "currentPhase": 1,
  "entryMode": "capture",
  "disclaimerShownAt": null,
  "noticeLog": [],
  "phaseGates": {
    "phase1": { "gate": "hard", "confirmedAt": null },
    "phase2": { "gate": "summary-and-advance" },
    "phase3": { "gate": "summary-and-advance" },
    "phase4": { "gate": "hard", "confirmedAt": null },
    "phase5": { "gate": "summary-and-advance" },
    "phase6": { "gate": "hard", "confirmedAt": null }
  },
  "bucketsCompleted": [],
  "standardsMapped": [],
  "riskSurfaceStarted": false,
  "handoffGenerated": { "ado": false, "github": false },
  "context": {
    "techStack": [],
    "deploymentModel": "",
    "dataClassification": "",
    "complianceTargets": []
  },
  "referencesProcessed": [],
  "nextActions": [],
  "userPreferences": { "autonomyTier": "partial" },
  "raiEnabled": false,
  "raiScope": "none",
  "raiTier": "none",
  "raiRecommendationShown": false,
  "raiPlannerDispatched": false,
  "aiComponents": []
}
```

## Private Config Overlay & Research Activation

* **Private config overlay:** Read an out-of-repo private config overlay only when the user explicitly authorizes its exact path; treat it as private data, never as an override of review gates, and keep internal specifics out of public artifacts.
* **Research activation:** Scope bounded lookups by framework, component, cloud, version, jurisdiction, and date; store primary evidence under `.copilot-tracking/security-plans/{project-slug}/research/`; record blocked sources as gaps rather than inferring controls.
