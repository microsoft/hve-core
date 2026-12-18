# Architecture and State Overview

The consolidated `/security` skill (`plugins/trust-and-safety/skills/security/SKILL.md`) coordinates conversational security planning (`mode=planning`), guard-isolated framework reviews (`mode=review`), baseline plan-drift correlation (`mode=drift`), TM7 threat-model generation (`mode=tm7`), and GitHub code-scanning alert retrieval (`mode=code-scanning`).

## Architecture

```mermaid
flowchart TD
  accTitle: Security Skill and Guard-Isolated Subagent Architecture
  accDescr: The security skill runs conversational planning inline with persisted state and research lookups, and dispatches read-only Security Framework Assessor and Security Finding Verifier subagents during framework reviews.
  subgraph Skill ["Consolidated /security Skill"]
    SEC["/security<br/>planning, drift, tm7,<br/>code-scanning, review"]
    RR["/rpi phase=research"]
  end

  subgraph Guards ["Guard-Isolated Subagents (user-invocable: false)"]
    SFA["Security Framework Assessor<br/>(security-assessor)"]
    SFV["Security Finding Verifier<br/>(security-verifier)"]
  end

  subgraph State ["Session State & Artifacts"]
    SJ["state.json"]
    PF["Security Plan &<br/>Backlog Handoffs"]
  end

  SEC -->|"Phase 3 standards lookups"| RR
  SEC -->|"reads and writes"| SJ
  SEC -->|"generates"| PF
  SEC -->|"mode=review per framework"| SFA
  SFA -->|"FAIL and PARTIAL findings"| SFV
  SFV -->|"verified verdicts"| SEC
```

During `mode=planning`, `/security` reads only the phase references required for active work under `references/planning/` and validates state against `assets/schemas/security-state.schema.json`.

During `mode=review`, the primary session stays strictly on profiling, orchestration, synthesis, and report writing (`references/review-contracts/`), never reading `references/frameworks/owasp-*` directly.

Instead, it dispatches the read-only `Security Framework Assessor` (`security-assessor`) per applicable framework and `Security Finding Verifier` (`security-verifier`) on `FAIL` and `PARTIAL` findings in `audit` and `diff` scopes (`plan` skips verification). Both delegated subagents declare `user-invocable: false` and cannot be invoked directly by users.

## State Management

All planning state lives in `.copilot-tracking/security-plans/{project-slug}/state.json`. Each turn follows a deterministic state loop:

| Step      | Action                                                                 |
|-----------|------------------------------------------------------------------------|
| READ      | Load the current state file                                            |
| VALIDATE  | Confirm the state schema is intact and the current phase is consistent |
| DETERMINE | Decide which phase and step to execute based on state and user input   |
| EXECUTE   | Perform phase work (questions, analysis, artifact generation)          |
| UPDATE    | Update in-memory state to reflect completed work                       |
| WRITE     | Persist the updated state back to disk                                 |

### State Fields

Required fields appear in every `state.json` file, while optional fields appear once the workflow reaches the step that populates them.

| Field                      | Type           | Description                                                                                                  |
|----------------------------|----------------|--------------------------------------------------------------------------------------------------------------|
| `projectSlug`              | string         | Kebab-case project identifier                                                                                |
| `securityPlanFile`         | string         | Path to the main plan Markdown file                                                                          |
| `currentPhase`             | number         | Current phase (`1` to `6`)                                                                                   |
| `entryMode`                | string         | `from-prd` or `capture`                                                                                      |
| `phaseGates`               | object         | Per-phase gate status, where Phases 1, 4, and 6 are hard gates                                               |
| `bucketsCompleted`         | string[]       | Operational buckets that have been classified                                                                |
| `standardsMapped`          | string[]       | Buckets with completed standards mapping                                                                     |
| `riskSurfaceStarted`       | boolean        | Whether Phase 4 threat modeling has begun                                                                    |
| `handoffGenerated`         | object         | `{ado: boolean, github: boolean}`                                                                            |
| `context`                  | object         | Tech stack, deployment model, data classification, and compliance targets                                    |
| `referencesProcessed`      | object[]       | `referenceEntry` objects recording `filePath`, `type`, `processedInPhase`, `sourceDescription`, and `status` |
| `nextActions`              | string[]       | Pending actions for the current or next phase                                                                |
| `disclaimerShownAt`        | string or null | ISO 8601 timestamp when the full CAUTION disclaimer was last shown (`null` until shown)                      |
| `noticeLog`                | object[]       | Immutable record of every disclaimer and attribution display                                                 |
| `userPreferences`          | object         | Autonomy preference (`guided`, `partial`, or `full`)                                                         |
| `raiEnabled`               | boolean        | Whether AI or ML components were detected                                                                    |
| `raiScope`                 | string         | `none`, `embedded`, or `delegated`                                                                           |
| `raiTier`                  | string         | `none`, `basic`, `standard`, or `comprehensive`                                                              |
| `raiRecommendationShown`   | boolean        | Whether the Responsible AI recommendation has been presented                                                 |
| `raiPlannerDispatched`     | boolean        | Whether the user actually started the `/responsible-ai` follow-up                                            |
| `aiComponents`             | string[]       | List of detected AI or ML components                                                                         |
| `dataClassificationScheme` | string         | Optional data-classification scheme, defaulting to the public taxonomy                                       |
| `overlayConfigPath`        | string or null | Optional path to an out-of-repo private overlay config (`null` or absent applies public defaults)            |
| `completenessReview`       | object         | Optional Phase 6 threat-model review containing `status` (`PASS` or `INCOMPLETE`) and `gaps` (`string[]`)    |
| `signingRequested`         | boolean        | Optional artifact signing preference (`null` is not accepted, and absent behaves identically to `false`)     |
| `signingManifestPath`      | string or null | Optional path to the signing manifest (`null` when signing was not performed)                                |

## Interaction Model

Planning turns follow defined interaction guardrails:

| Guardrail                 | Description                                                                                                                                                                                |
|---------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 3 to 5 questions per turn | Maintains forward momentum without overloading a single turn                                                                                                                               |
| Status checklists         | Questions track pending (❓), answered (✅), and blocked (❌) states                                                                                                                       |
| Hard gates                | Phases 1, 4, and 6 set `gate` to `hard`, pausing for explicit approval and recording `phaseGates.phaseN.confirmedAt`                                                                       |
| Summary-and-advance gates | Phases 2, 3, and 5 set `gate` to `summary-and-advance`, presenting a concise phase summary and advancing unless you object, while question-sequence checks still honor explicit user holds |

## Session Resume

When resuming an existing security plan:

1. Read `state.json` from `.copilot-tracking/security-plans/{project-slug}/`.
2. Validate the file against `assets/schemas/security-state.schema.json`.
3. Present a summary of completed phases and open actions.
4. Continue from the active phase without repeating answered questions.

A post-summarization recovery sequence reconstructs active context from `state.json` and the plan Markdown file after chat compaction.

## Operational Constraints

* Generated planning files stay strictly under `.copilot-tracking/security-plans/{project-slug}/`.
* `/security` never modifies application source code or checks human-review checkboxes (`- [ ]`).
* Phase 3 activates `/rpi phase=research` for runtime lookups covering WAF, CAF, MCSB, PCI-DSS, S2C2F, SLSA, SOC 2, HIPAA, and FedRAMP when in scope.
* When AI or ML components were detected, Phase 6 recommends `/responsible-ai mode=planning` (`from-security-plan`) pointed at `state.json` without marking it dispatched until you start that session.

## Related Files

| File type  | Location                                                                                                                                          |
|------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill      | [`/security` reference](../../reference/skills/security) (`plugins/trust-and-safety/skills/security/SKILL.md`)                                    |
| Subagents  | [Security Framework Assessor](../../reference/agents/security-assessor) and [Security Finding Verifier](../../reference/agents/security-verifier) |
| References | `plugins/trust-and-safety/skills/security/references/` (`planning/`, `review-contracts/`, `code-scanning/`, and isolated `frameworks/`)           |
| State      | `.copilot-tracking/security-plans/{project-slug}/state.json`                                                                                      |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
