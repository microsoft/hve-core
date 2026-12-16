---
title: Agent Overview
description: Architecture, state management, and operational details for the Security Planner agent
sidebar_position: 3
sidebar_label: Agent Overview
keywords:
  - security planner
  - agent architecture
  - state management
tags:
  - agents
  - security
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
estimated_reading_time: 7
---

The Security Planner is a phase-based conversational agent that produces security models, standards mappings, and backlog handoff artifacts. It detects AI/ML components during scoping and coordinates with the RAI Planner for responsible AI assessments.

## Architecture

```mermaid
flowchart TD
  accTitle: Security Planner Agent Architecture
  accDescr: The Security Planner reads and writes session state, generates plan files, activates research for standards questions, and follows identity, standards-mapping, and shared planner guidance.
  subgraph Agent
    SP["Security Planner"]
    RR["rpi-research"]
  end

  subgraph State
    SJ["state.json"]
    PF["Plan Files"]
  end

  subgraph Instructions
    I1["identity"]
    I2["standards-mapping"]
    I3["planner base (shared)"]
  end

  SP -->|"activates standards research"| RR
  SP -->|"reads/writes"| SJ
  SP -->|"generates"| PF
  SP -->|"follows"| I1 & I2 & I3
```

The agent is driven by the Security Planner agent definition plus a small set of instruction files: the security identity instructions govern overall behavior and state management, the standards-mapping instructions scope the delegated standards lookups, and the shared planner base supplies the common phase-orchestration scaffold. Phase-specific guidance for bucket classification, security model analysis, and backlog generation lives in the agent definition itself.

## State Management

All state lives in `.copilot-tracking/security-plans/{project-slug}/state.json`. The agent follows a six-step protocol on every turn:

| Step      | Action                                                                 |
|-----------|------------------------------------------------------------------------|
| READ      | Load the current state file                                            |
| VALIDATE  | Confirm the state schema is intact and the current phase is consistent |
| DETERMINE | Decide which phase and step to execute based on state and user input   |
| EXECUTE   | Perform the phase work (questions, analysis, artifact generation)      |
| UPDATE    | Modify the in-memory state to reflect completed work                   |
| WRITE     | Persist the updated state back to the file                             |

### State Fields

The state file tracks 26 fields across scoping, analysis, and handoff concerns. Twenty-one are required in every state file and five are optional, appearing once the planner reaches the step that sets them.

| Field                      | Type           | Description                                                                                                                                                                |
|----------------------------|----------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `projectSlug`              | string         | Kebab-case project identifier                                                                                                                                              |
| `securityPlanFile`         | string         | Path to the main plan markdown file                                                                                                                                        |
| `currentPhase`             | number         | Current phase (1-6)                                                                                                                                                        |
| `entryMode`                | string         | `from-prd` or `capture`                                                                                                                                                    |
| `phaseGates`               | object         | Per-phase gate status; phases 1, 4, 6 are hard gates                                                                                                                       |
| `bucketsCompleted`         | string[]       | Operational buckets that have been classified                                                                                                                              |
| `standardsMapped`          | string[]       | Buckets with completed standards mapping                                                                                                                                   |
| `riskSurfaceStarted`       | boolean        | Whether Phase 4 threat modeling has begun                                                                                                                                  |
| `handoffGenerated`         | object         | `{ado: boolean, github: boolean}`                                                                                                                                          |
| `context`                  | object         | Tech stack, deployment model, data classification, compliance                                                                                                              |
| `referencesProcessed`      | object[]       | `referenceEntry` objects, each with `filePath`, `type`, `processedInPhase`, `sourceDescription` and `status`                                                               |
| `nextActions`              | string[]       | Pending actions for the current or next phase                                                                                                                              |
| `disclaimerShownAt`        | string or null | ISO 8601 time the full disclaimer was last shown, `null` until it has been shown                                                                                           |
| `noticeLog`                | object[]       | Immutable record of every disclaimer/attribution display                                                                                                                   |
| `userPreferences`          | object         | Autonomy preference: `guided`, `partial`, or `full`                                                                                                                        |
| `raiEnabled`               | boolean        | Whether AI/ML components were detected                                                                                                                                     |
| `raiScope`                 | string         | `none`, `embedded`, or `delegated`                                                                                                                                         |
| `raiTier`                  | string         | `none`, `basic`, `standard`, or `comprehensive`                                                                                                                            |
| `raiRecommendationShown`   | boolean        | Whether the RAI recommendation has been presented                                                                                                                          |
| `raiPlannerDispatched`     | boolean        | Whether the user actually started the RAI Planner handoff                                                                                                                  |
| `aiComponents`             | string[]       | List of detected AI/ML components                                                                                                                                          |
| `dataClassificationScheme` | string         | Data-classification scheme in use; optional, defaults to the public taxonomy                                                                                               |
| `overlayConfigPath`        | string or null | Path to an out-of-repo private overlay config; optional, and `null` or absent means the public defaults apply                                                              |
| `completenessReview`       | object         | Phase 6 threat-model review; `status` is `PASS` or `INCOMPLETE`, and `gaps` is a `string[]`; optional                                                                      |
| `signingRequested`         | boolean        | Whether the user requested artifact signing at handoff; optional, and nothing in the repository reads the field, so treat absent and `false` alike. `null` is not accepted |
| `signingManifestPath`      | string or null | Path to the signing manifest; optional, and `null` when signing was not performed                                                                                          |

## Interaction Model

The agent follows strict question rules during each phase:

| Guardrail                 | Description                                                                                                                                                                                                                                                                                                                                                                                                                    |
|---------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 3-5 questions per turn    | Enough to make progress without overwhelming the user                                                                                                                                                                                                                                                                                                                                                                          |
| Emoji checklists          | Questions use ❓ for pending, ✅ for answered, and ❌ for blocked items                                                                                                                                                                                                                                                                                                                                                        |
| Hard gates                | Phases 1, 4, and 6 set `gate` to `hard`. The agent stops for explicit approval and records the time in `phaseGates.phaseN.confirmedAt`                                                                                                                                                                                                                                                                                         |
| Summary-and-advance gates | Phases 2, 3, and 5 set `gate` to `summary-and-advance`. The agent surfaces a brief phase summary and proceeds unless the user objects, and records no confirmation time. Rules 6 and 7 of the planner Question Sequence Logic still require an explicit confirmation before every phase advance, and `phase-reference.md` annotates the phase 2 and 3 transitions the same way, so neither has been qualified for these phases |

## Session Resume

When a conversation resumes from a prior session, the agent follows a four-step recovery protocol:

1. Read the state file from `.copilot-tracking/security-plans/{project-slug}/`.
2. Validate that the state schema matches the expected version.
3. Present a summary of completed phases and pending work.
4. Continue from the current phase without re-asking answered questions.

A five-step post-summarization recovery handles cases where conversation context was compacted by the chat system.

## Operational Constraints

* All generated files are placed under `.copilot-tracking/security-plans/{project-slug}/`.
* The agent never modifies source code or files outside its tracking directory.
* The planner activates `rpi-research` for runtime standards and framework lookups during Phase 3, covering WAF and CAF as well as MCSB, PCI-DSS, S2C2F, SLSA, SOC 2, HIPAA, and FedRAMP when those are in scope.
* When AI/ML components were detected, Phase 6 recommends the RAI Planner and suggests the `from-security-plan` entry mode pointed at the Security Planner `state.json`, but the handoff is marked dispatched only once the user starts it.

## Related Files

| File type  | Location                                                                                                                      |
|------------|-------------------------------------------------------------------------------------------------------------------------------|
| Skill      | `plugins/trust-and-safety/skills/security/SKILL.md`                                                                           |
| Subagents  | `plugins/trust-and-safety/agents/security-assessor.agent.md` and `plugins/trust-and-safety/agents/security-verifier.agent.md` |
| References | `plugins/trust-and-safety/skills/security/references/`                                                                        |
| State      | `.copilot-tracking/security-plans/{project-slug}/state.json`                                                                  |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
