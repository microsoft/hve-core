---
title: Handoff Pipeline
description: How the SSSC Planner generates backlog items, produces improvement projections, and hands off to backlog managers
sidebar_position: 6
sidebar_label: Handoff Pipeline
keywords:
  - sssc planner
  - backlog handoff
  - OpenSSF Scorecard
  - improvement projections
  - work items
tags:
  - agents
  - security
author: Microsoft
ms.date: 2026-12-02
ms.topic: concept
estimated_reading_time: 6
---

The SSSC Planner's final two phases convert analysis artifacts into actionable outputs. Phase 5 generates backlog items from gap analysis results, and Phase 6 orchestrates the handoff with improvement projections for Scorecard scores, SLSA levels, and Badge readiness.

## Backlog Generation Pipeline

```mermaid
flowchart TD
  accTitle: SSSC Backlog Generation Pipeline
  accDescr: Gap analysis and the standards map feed work-item generation, which writes a neutral backlog in Phase 5; Phase 6 renders it into Azure DevOps work items and GitHub issues.
  GA["Gap Analysis<br/>(Phase 4)"] --> WI["Work Item<br/>Generation"]
  SM["Standards Map<br/>(Phase 3)"] --> WI
  WI --> BL["sssc-backlog.md<br/>(Phase 5)"]
  BL --> ADO["ADO Work Items<br/>WI-SSSC-{NNN}<br/>(Phase 6)"]
  BL --> GH["GitHub Issues<br/>{{SSSC-TEMP-N}}<br/>(Phase 6)"]
```

### From Gaps to Work Items

Each gap from Phase 4 maps to one or more backlog items, which Phase 5 writes to the neutral intermediate backlog `.copilot-tracking/sssc-plans/{slug}/sssc-backlog.md`. The mapping follows this structure:

* The gap description and Scorecard check link the work item to its source.
* The risk level determines the priority assignment (Critical → P1, High → P2, Medium → P3, Low → P4). Gaps with no Scorecard risk level, such as SBOM and SLSA gaps, take priority from their concern level instead (High → P2, Moderate → P3, Low → P4); P1 is reserved for Critical Scorecard risk.
* The adoption category from Phase 4 provides the implementation approach.
* The standards mapping from Phase 3 provides compliance context for acceptance criteria.

### Dual-Platform Support

The agent generates both formats by default, or only the one chosen in Phase 1 and recorded as `userPreferences.targetSystem` (`ado`, `github`, or `both`):

| Platform | Format            | Structure                                                                             |
|----------|-------------------|---------------------------------------------------------------------------------------|
| ADO      | `WI-SSSC-{NNN}`   | Title, HTML description, acceptance criteria, risk level and priority, type hierarchy |
| GitHub   | `{{SSSC-TEMP-N}}` | Issue title, YAML metadata, markdown body, labels, milestone                          |

Work items include enough context for an implementer to act without re-reading the full SSSC plan: the gap description, affected Scorecard check, adoption steps with file paths or workflow references, and specific acceptance criteria.

### Autonomy Tier

The autonomy tier is one preference for the whole session, not a per-item assignment. It controls how rendered work items reach the backlog system. The agent asks for it with the other Phase 5 preferences and stores it as `userPreferences.autonomyTier` (`guided`, `partial`, or `full`). The default is Partial.

| Tier    | Behavior                                                                                                          |
|---------|-------------------------------------------------------------------------------------------------------------------|
| Guided  | The agent writes the handoff file; the user creates each work item in the target system                           |
| Partial | The agent drafts work items and presents batches of 5 to 10 for review before creating them on approval (default) |
| Full    | The agent creates the sanitized batch in one operation after the user pre-approves the run                        |

## Improvement Projections

Phase 6 generates three improvement projections that show the expected return on investment if all backlog items are completed.

### Scorecard Projection

For each of the 20 checks, the agent projects the score improvement:

| #   | Check        | Risk   | Current Score | Projected Score | Related Work Items     |
|-----|--------------|--------|---------------|-----------------|------------------------|
| *n* | *check_name* | *risk* | *current*/10  | *projected*/10  | *WI-SSSC-\{NNN\}, ...* |

A summary row provides the estimated overall Scorecard score improvement.

### SLSA Level Assessment

The agent projects which SLSA Build level the repository would achieve:

| Field           | Value                                         |
|-----------------|-----------------------------------------------|
| Current level   | Build L\{N\}                                  |
| Projected level | Build L\{N\}                                  |
| Remaining steps | What would still be needed beyond the backlog |

### Badge Readiness

The agent assesses which Best Practices Badge tier the repository would qualify for:

| Field               | Value                                     |
|---------------------|-------------------------------------------|
| Current readiness   | Passing, Silver, Gold, or Not enrolled    |
| Projected readiness | Passing, Silver, or Gold                  |
| Missing criteria    | Items not covered by the backlog (if any) |

## Cross-Agent Handoff

The SSSC Planner coordinates with other agents through state file references rather than direct dispatch.

```mermaid
flowchart LR
  accTitle: SSSC Cross-Agent Handoff Coordination
  accDescr: Security planning passes scope context to SSSC planning, which hands work to the Backlog Manager and may retain a reference to RAI planning.
  SecP["Security Planner"] -->|"state.json<br/>scope context"| SSSC["SSSC Planner"]
  SSSC -->|"handoff files"| BM["Backlog Manager"]
  SSSC -.->|"raiPlannerLink"| RAI["RAI Planner"]
```

| Direction                | Description                                                                                                                                               |
|--------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| Security Planner to SSSC | The `from-security-plan` entry mode reads the Security Planner's completed state file to inherit scope context. `securityPlannerLink` records the source. |
| SSSC to Backlog Manager  | Handoff files are written to platform-specific paths for the Backlog Manager (targeting Azure DevOps or GitHub) to consume.                               |
| SSSC to RAI Planner      | If `raiPlannerLink` is populated, the handoff summary includes a cross-reference for continuity across security domains.                                  |

> [!NOTE]
> Cross-agent handoffs are references, not automatic dispatches. The user decides whether to invoke the next agent.

## Pipeline Artifacts

All artifacts generated by the handoff pipeline are stored under `.copilot-tracking/`.

| Artifact                    | Path                                                                   | Phase |
|-----------------------------|------------------------------------------------------------------------|-------|
| SSSC plan (primary)         | `.copilot-tracking/sssc-plans/{slug}/sssc-plan.md`                     | 1-6   |
| Backlog (neutral)           | `.copilot-tracking/sssc-plans/{slug}/sssc-backlog.md`                  | 5     |
| Work items (ADO)            | `.copilot-tracking/workitems/backlog/{slug}-sssc/work-items.md`        | 6     |
| Work items (GitHub)         | `.copilot-tracking/github-issues/discovery/{slug}-sssc/issues-plan.md` | 6     |
| Scorecard projection        | Included in the SSSC plan file                                         | 6     |
| Signing manifest (optional) | `.copilot-tracking/sssc-plans/{slug}/sssc-manifest.json`               | 6     |

The consolidated `sssc-plan.md` is the primary durable deliverable that accumulates across all six phases. The `sssc-backlog.md` neutral backlog and the `sssc-manifest.json` signing manifest are written to the session directory. The platform-specific handoff files are written under `.copilot-tracking/workitems/` and `.copilot-tracking/github-issues/` for the Backlog Manager to consume.

## End-to-End Flow

<details>
<summary>Complete pipeline from gap analysis to handoff</summary>

1. Phase 4 produces gaps with Scorecard check mappings, adoption categories, and effort sizing.
2. Phase 5 converts each gap into one or more work items with adoption steps and acceptance criteria, gives each a priority (P1-P4) from its risk or concern level, and writes them to `sssc-backlog.md`.
3. Phase 6 validates completeness: every Phase 4 gap has a corresponding work item.
4. Improvement projections are generated for Scorecard scores, SLSA levels, and Badge readiness.
5. On confirmation, work items are formatted for the selected target system (ADO, GitHub, or both) and written as handoff files for the Backlog Manager to consume.
6. The agent offers to sign the session artifacts and writes `sssc-manifest.json` when the user accepts.

</details>

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
