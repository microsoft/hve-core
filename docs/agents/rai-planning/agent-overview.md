# Architecture and State Overview

The consolidated `/responsible-ai` skill (`plugins/trust-and-safety/skills/responsible-ai/SKILL.md`) coordinates phase-gated Responsible AI planning (`mode=planning`), guard-isolated technical framework reviews (`mode=review`), and optional Phase 2 stakeholder-impact Mural board bootstrapping (`mode=mural`).

## Architecture

```mermaid
flowchart TD
  accTitle: Responsible AI Skill and Subagent Architecture
  accDescr: The responsible-ai skill runs Phases 1, 5, and 6 inline with persisted state and research lookups, dispatches the read-only RAI Governance Assessor for Phase 2 screening, Phase 4 threat overlays, and framework reviews, and dispatches Security Finding Verifier for audit and diff verification.
  subgraph Skill ["Consolidated /responsible-ai Skill"]
    RAI["/responsible-ai<br/>planning, review, mural"]
    RR["/rpi phase=research"]
  end

  subgraph Guards ["Guard-Isolated Subagents (user-invocable: false)"]
    RGA["RAI Governance Assessor<br/>(rai-governance-assessor)"]
    SFV["Security Finding Verifier<br/>(Domain=rai)"]
  end

  subgraph State ["Assessment State & Artifacts"]
    SJ["state.json"]
    AF["rai-plan.md &<br/>Backlog Handoffs"]
  end

  RAI -->|"regulatory lookups"| RR
  RAI -->|"reads and writes"| SJ
  RAI -->|"generates"| AF
  RAI -->|"Phase 2, Phase 4, mode=review"| RGA
  RGA -->|"FAIL and PARTIAL (audit/diff)"| SFV
  SFV -->|"RAI_DEEP_VERIFICATION_V1"| RAI
```

`/responsible-ai` keeps Phase 1 capture, Phase 5 impact assessment, and Phase 6 backlog handoff inline using only selective references under `references/planning/` (`identity.md`, `planner-scaffold.md`, `capture-coaching.md`, `impact-assessment.md`, `backlog-handoff.md`), `references/license-posture.md`, `references/disclaimers.md`, and `references/telemetry.md`.

For Phase 2 prohibited-practice screening, Phase 4 AI threat-overlay analysis, and `mode=review` framework evaluations (`nist-ai-rmf-govern`, `nist-ai-rmf-map`, `nist-ai-rmf-measure`, `nist-ai-rmf-manage`, `ai-stride-overlay`, `eu-ai-act`), the skill dispatches the read-only `RAI Governance Assessor` (`rai-governance-assessor`), which loads isolated files under `references/risk-and-harm/` and `references/frameworks/`.

In `mode=review` (`audit` and `diff` scopes only, never `plan`), `Security Finding Verifier` (`security-verifier`, `Domain=rai`) verifies `FAIL` and `PARTIAL` findings and returns `RAI_DEEP_VERIFICATION_V1` records. Both subagents declare `user-invocable: false`.

## State Management

All assessment state persists under `.copilot-tracking/rai-plans/{project-slug}/state.json`, validated against `assets/schemas/rai-state.schema.json`.

### State Fields

| Field                          | Type           | Purpose                                                                            |
|--------------------------------|----------------|------------------------------------------------------------------------------------|
| `projectSlug`                  | string         | Kebab-case project identifier                                                      |
| `raiPlanFile`                  | string         | Path to the consolidated RAI plan Markdown file                                    |
| `currentPhase`                 | number         | Current phase (`1` to `6`)                                                         |
| `entryMode`                    | string         | `capture`, `from-prd`, or `from-security-plan`                                     |
| `preflight`                    | object         | Phase 1 preflight data (`templates` array and `assessmentContentFile` string)      |
| `disclaimerShownAt`            | string or null | ISO 8601 timestamp when the CAUTION disclaimer was displayed                       |
| `noticeLog`                    | array          | Log of disclaimers, attribution notices, and exit reminders                        |
| `phaseGates`                   | object         | Per-phase gate type (`hard` vs `summary-and-advance`) and `confirmedAt` timestamps |
| `securityPlanRef`              | string or null | Path to security plan `state.json` when using `from-security-plan`                 |
| `assessmentDepth`              | string         | Assessment tier (`Basic`, `Standard`, or `Comprehensive`)                          |
| `riskClassification`           | object         | Phase 2 risk classification results including `suggestedDepthTier`                 |
| `standardsMapped`              | boolean        | Whether Phase 3 mapping is complete                                                |
| `securityModelAnalysisStarted` | boolean        | Whether Phase 4 analysis has begun                                                 |
| `raiThreatCount`               | number         | Running count of identified RAI threats                                            |
| `impactAssessmentGenerated`    | boolean        | Whether Phase 5 assessment is complete                                             |
| `evidenceRegisterComplete`     | boolean        | Whether the evidence register is finalized                                         |
| `handoffGenerated`             | object         | Dual-format handoff status (`{ "ado": false, "github": false }`)                   |
| `gateResults`                  | object         | Gate outcomes for threat coverage                                                  |
| `runningObservations`          | array          | Cross-phase observation log with phase number, observation text, and flag level    |
| `principleTracker`             | object         | Per-principle coverage status, threat counts, and open observations                |
| `referencesProcessed`          | array          | Files read and incorporated                                                        |
| `nextActions`                  | array          | Pending action items for the current phase                                         |
| `signingRequested`             | boolean        | Whether artifact signing was requested                                             |
| `signingManifestPath`          | string or null | Path to the signing manifest file                                                  |
| `userPreferences`              | object         | User-specified interaction and output preferences                                  |

### State Protocol

Every planning turn follows this protocol:

| Step | Action    | Description                                                   |
|------|-----------|---------------------------------------------------------------|
| 1    | READ      | Load `state.json` at turn start                               |
| 2    | VALIDATE  | Confirm state integrity and check for missing fields          |
| 3    | DETERMINE | Identify current phase and next actions from state            |
| 4    | EXECUTE   | Perform phase work (questions, analysis, artifact generation) |
| 5    | UPDATE    | Update `state.json` with results                              |
| 6    | WRITE     | Persist updated `state.json` to disk                          |

## Interaction Model

The workflow asks up to 7 focused questions per turn using status checklists:

| Marker | Meaning                                            |
|--------|----------------------------------------------------|
| ❓     | Pending: question not yet answered                 |
| ✅     | Complete: answer received and recorded             |
| ❌     | Blocked or skipped: user indicated "skip" or "n/a" |

Each turn starts by showing checklist progress. Once all questions for a phase reach ✅ or ❌, the workflow summarizes findings. At hard gates (Phases 2, 3, and 6) it waits for explicit confirmation before advancing. At summary-and-advance gates (Phases 1, 4, and 5) it advances after presenting the summary unless you object.

## Session Resume Protocol

When resuming an existing RAI plan:

1. Read `state.json` from `.copilot-tracking/rai-plans/{project-slug}/`.
2. If `disclaimerShownAt` is `null`, display the verbatim startup CAUTION announcement and record the timestamp.
3. Display current phase progress and checklist status.
4. Read persisted `preflight` state and revalidate every template by kind before dereferencing it:
   * For document templates, normalize the workspace-relative path, resolve it against the workspace root, and reject paths escaping the workspace.
   * For Mural templates, accept only the stored opaque ID and keep authentication inside the tool boundary.
   * When `templates` is non-empty, verify `assessmentContentFile` and pause to recreate it from validated templates, authoritative `rai-plan.md`, and each template's local `stableIdMap` if missing or unusable (requiring every local map to be non-empty, one-to-one, and consistent, or requesting confirmation before issuing replacement IDs).
   * When `templates` is empty, require a `null` content file. Stop and ask if validation or recreation fails.
5. Continue from the active incomplete action.

### Post-Summarization Recovery

When chat context compacts, recovery reconstructs state cleanly:

1. Read `state.json` for project slug and current phase.
2. Display the startup CAUTION notice if `disclaimerShownAt` is `null` and record the timestamp.
3. Run the complete Step 4 preflight validation and recovery check before reconstructing phase context.
4. Read the plan file referenced in `raiPlanFile`.
5. Reconstruct context from completed `rai-plan.md` sections (`## System Definition`, `## Standards Mapping`, `## Threat Addendum`, and `## Control Surface Catalog`).
6. Identify the next incomplete task in the active phase and resume with a concise recovery summary.

> [!NOTE]
> Conversational CAUTION notices appear in chat at session start, resume, and exit. Persisted Phase 5 and Phase 6 Markdown artifacts carry separate transparency notes, human-review checkboxes, and handoff disclaimers. See [Artifact Attribution and Review](handoff-pipeline#artifact-attribution-and-review).

## Operational Constraints

* Generated planning files stay under `.copilot-tracking/rai-plans/{project-slug}/`.
* `/responsible-ai` never modifies application source code or checks human-review checkboxes (`- [ ]`).
* Embedded NIST AI RMF 1.0 and paraphrased EU AI Act references live inside `plugins/trust-and-safety/skills/responsible-ai/references/frameworks/` and obey `references/license-posture.md` (restricted ISO/IEC standards are never reproduced verbatim).
* Additional regulatory or architecture lookups (WAF, CAF, ISO 42001, EU AI Act updates) activate `/rpi phase=research`.
* In `from-security-plan` mode, files under `.copilot-tracking/security-plans/` are read strictly read-only.

## Related Files

| File                                                                                                                             | Purpose                                                       |
|----------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------|
| [`/responsible-ai` reference](../../reference/skills/responsible-ai) (`plugins/trust-and-safety/skills/responsible-ai/SKILL.md`) | Consolidated Responsible AI planning, review, and Mural skill |
| [RAI Governance Assessor](../../reference/agents/rai-governance-assessor)                                                        | Read-only isolated governance and threat-overlay subagent     |
| [Security Finding Verifier](../../reference/agents/security-verifier)                                                            | Read-only `Domain=rai` finding verifier subagent              |
| `plugins/trust-and-safety/skills/responsible-ai/references/`                                                                     | Planning guidance, licensing posture, and isolated frameworks |
| `.copilot-tracking/rai-plans/{project-slug}/state.json`                                                                          | Persisted assessment state                                    |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
