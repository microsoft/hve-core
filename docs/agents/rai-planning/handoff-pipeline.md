---
title: Handoff Pipeline
description: How the RAI Planner generates review summaries, produces backlog items, and connects to the Security Planner through the from-security-plan entry mode
sidebar_position: 6
sidebar_label: Handoff Pipeline
keywords:
  - RAI handoff
  - RAI review summary
  - backlog generation
  - security planner integration
tags:
  - rai-planning
  - concepts
  - handoff
author: Microsoft
ms.date: 2026-12-02
ms.topic: concept
estimated_reading_time: 6
---

## Security Planner to RAI Planner Pipeline

The Security Planner and RAI Planner form a connected assessment pipeline. When the Security Planner detects AI or ML components during Phase 1, it captures component details and enables RAI dispatch. At Phase 6, the Security Planner recommends starting the RAI Planner in `from-security-plan` mode.

<!-- cspell:ignore nrai -->
```mermaid
flowchart LR
  accTitle: Security Planner to RAI Planner Pipeline
  accDescr: Security planning detects AI components and passes project context, component details, and threat counts from its handoff into RAI system scoping.
  subgraph SP ["Security Planner"]
    SP1["Phase 1\nScoping"]
    SP6["Phase 6\nHandoff"]
    SP1 -->|"detects AI components"| SP6
  end

  subgraph Handoff ["State Transfer"]
    ST["security plan state.json<br/>aiComponents<br/>threat count<br/>project context"]
  end

  subgraph RP ["RAI Planner"]
    RP1["Phase 1\nAI System\nScoping"]
    RP6["Phase 6\nReview &<br/>Handoff"]
    RP1 --> RP6
  end
  SP6 -->|"recommends entry"| ST
  ST -->|"pre-populates"| RP1
```

### What the RAI Planner Receives

When entering via `from-security-plan` mode, the RAI Planner reads the security plan's `state.json` and inherits:

| Data                    | Source                                                                            | How it is used                                                        |
|-------------------------|-----------------------------------------------------------------------------------|-----------------------------------------------------------------------|
| AI component inventory  | `aiComponents` array                                                              | Pre-populates Phase 1 AI element catalog                              |
| Threat count            | The security plan's threat count                                                  | Seeds `raiThreatCount` as the starting sequence for `T-RAI-{NNN}` IDs |
| Security plan reference | Path to the security plan's `state.json`                                          | Stored in `securityPlanRef` for cross-referencing                     |
| Project context         | Technology inventory, compliance targets, deployment context, stakeholder mapping | Pre-populates Phase 1 scope                                           |

The RAI Planner also reads `securityPlanRef` in Phase 4, to reuse STRIDE threats relevant to AI components (cross-referenced as `T-{BUCKET}-AI-{NNN}`), and in Phase 5, to share evidence-register entries with the security plan.

When no security plan reference is supplied, the RAI Planner looks for `state.json` in each subdirectory of `.copilot-tracking/security-plans/` and lets the user choose a project.

> [!NOTE]
> The RAI assessment depth (`assessmentDepth`) is not inherited from the security plan. It defaults to `standard` and is confirmed during Phase 2 risk classification.
>
> The RAI Planner reads security plan artifacts as read-only. It never modifies files under `.copilot-tracking/security-plans/`.

## Review Summary Generation

Phase 6 produces a review summary covering observations across six dimensions. The review summary presents maturity indicators rather than numeric scores, supporting handoff decisions and backlog prioritization.

```mermaid
flowchart TD
  accTitle: RAI Review Summary Synthesis
  accDescr: The rai-plan.md sections written in Phases 1 through 5 all feed the Phase 6 review summary, which reports observations across six dimensions.
  P1["Phase 1<br/>AI System Scoping"] --> RS["Phase 6<br/>Review Summary"]
  P2["Phase 2<br/>Risk Classification"] --> RS
  P3["Phase 3<br/>Standards Mapping"] --> RS
  P4["Phase 4<br/>Security Model"] --> RS
  P5["Phase 5<br/>Impact Assessment"] --> RS
```

### Review Dimensions

| Dimension                     | What it covers                                                                     |
|-------------------------------|------------------------------------------------------------------------------------|
| Scope boundary clarity        | Whether the system boundary, components, and intended use are clearly defined      |
| Risk identification coverage  | How completely AI-specific risks and threats were identified                       |
| Control surface adequacy      | Whether the control surface covers the identified risks                            |
| Evidence sufficiency          | Whether evidence supports each control claim                                       |
| Future work governance        | How the gaps and follow-up work the review identifies are tracked                  |
| Risk classification alignment | Whether the confirmed assessment depth fits the risk indicators found in screening |

Before generating backlog items, the planner also checks a closely related list that names tradeoff documentation and alignment with the selected framework in place of the last two dimensions.

## Backlog Generation

Work items are generated from the Phase 5 evidence register and maturity observations, using the shared dual-platform format from the `backlog-templates` skill.

### Dual-Platform Support

| Platform | ID format        | Formatting                     | Target system           |
|----------|------------------|--------------------------------|-------------------------|
| ADO      | `WI-RAI-{NNN}`   | HTML `<div>` wrapper           | Azure DevOps work items |
| GitHub   | `{{RAI-TEMP-N}}` | Markdown with YAML frontmatter | GitHub issues           |

### Autonomy Tiers

The autonomy tier is a session preference, not a per-item assignment. It is stored as `userPreferences.autonomyTier` (`guided`, `partial`, or `full`; default `partial`), chosen to fit the project context, and the user confirms the final handoff. It controls how rendered work items reach the backlog system.

| Tier            | Human involvement                                                                                  |
|-----------------|----------------------------------------------------------------------------------------------------|
| Full            | Agent creates the sanitized batch in one operation after the user pre-approves the run             |
| Partial         | Agent drafts items and presents batches of 5 to 10 for review, creating them on approval (default) |
| Guided (Manual) | Agent writes the handoff file; the user creates each work item                                     |

### Content Sanitization

All generated backlog content is sanitized before handoff:

1. Replace `.copilot-tracking/` paths with a descriptive phrase such as "RAI plan artifacts"
2. Replace absolute file system paths with workspace-relative references
3. Remove embedded state JSON or pointers to state JSON files
4. Preserve standards identifiers verbatim
5. Record a `sanitization` entry in the session's notice log for each sanitized artifact

The RAI Planner adds one rule of its own: no secrets, credentials, internal URLs, or PII in work item content.

## Pipeline Artifacts

The phase deliverables are sections of one consolidated `rai-plan.md` under `.copilot-tracking/rai-plans/{slug}/`. The backlog handoff files and the signing manifest stay separate files in the same directory.

| Artifact                      | Location                                                                     | Generated during |
|-------------------------------|------------------------------------------------------------------------------|------------------|
| System definition             | `rai-plan.md`, `## System Definition` (with AI component inventory)          | Phase 1          |
| Stakeholder impact            | `rai-plan.md`, `## Stakeholder Impact`                                       | Phase 1          |
| Template-aligned content      | `assessment-content.md` (only when a document or Mural template is supplied) | Phase 1          |
| Risk classification screening | `rai-plan.md`, `### Risk Classification Screening`                           | Phase 2          |
| Standards mapping             | `rai-plan.md`, `## Standards Mapping`                                        | Phase 3          |
| Threat addendum               | `rai-plan.md`, `## Threat Addendum`                                          | Phase 4          |
| Control surface catalog       | `rai-plan.md`, `## Control Surface Catalog`                                  | Phase 5          |
| Evidence register             | `rai-plan.md`, `## Evidence Register`                                        | Phase 5          |
| Tradeoffs                     | `rai-plan.md`, `## Tradeoffs`                                                | Phase 5          |
| Review summary                | `rai-plan.md`, `## Review Summary`                                           | Phase 6          |
| ADO backlog handoff           | `ado-backlog-handoff.md` (when the target system includes ADO)               | Phase 6          |
| GitHub backlog handoff        | `github-backlog-handoff.md` (when the target system includes GitHub)         | Phase 6          |
| Artifact manifest             | `artifact-manifest.json` (when signing is accepted)                          | Phase 6          |

Session state is kept alongside them in `state.json`.

## Artifact Attribution and Review

Persisted RAI artifacts include transparency footers that communicate AI involvement and establish expectations for human review. Footer composition varies based on whether an artifact is consumed by subsequent agent phases or delivered to human reviewers for validation and decision-making.

### AI-Content Note

Every Phase 5 and Phase 6 artifact includes a transparency note at the end of the file:

<!-- markdownlint-disable search-replace -->
> **Note** - The author created this content with assistance from AI. All outputs should be reviewed and validated by a qualified human reviewer before use.
<!-- markdownlint-enable search-replace -->

### Human Review Checkbox

Artifacts delivered to human reviewers include a review validation checkbox beneath the AI-content note:

<!-- markdownlint-disable MD004 -->
> - [ ] Reviewed and validated by a qualified human reviewer
<!-- markdownlint-enable MD004 -->

Reviewers check this box upon completing their assessment to signal that the content has been validated.

### Full Disclaimer

The Handoff Summary and Compact Handoff Summary append the full RAI Planner disclaimer after the review checkbox. This disclaimer establishes that the agent is an assistive tool only and that all outputs require independent review by appropriate legal and compliance reviewers before use.

### Footer Classification

The following table shows which footer components `.github/config/footer-with-review.yml` assigns to each Phase 5 and Phase 6 artifact. Agentic artifacts are consumed by subsequent agent phases, while human-facing artifacts are delivered to reviewers.

| Artifact                  | Phase | Category     | AI-content note | Review checkbox | Full disclaimer |
|---------------------------|-------|--------------|:---------------:|:---------------:|:---------------:|
| Control surface catalog   | 5     | Agentic      |        ✓        |                 |                 |
| Evidence register         | 5     | Agentic      |        ✓        |                 |                 |
| RAI tradeoffs             | 5     | Human-facing |        ✓        |        ✓        |                 |
| RAI review summary        | 6     | Human-facing |        ✓        |        ✓        |                 |
| ADO work items            | 6     | Human-facing |        ✓        |        ✓        |                 |
| GitHub issues             | 6     | Human-facing |        ✓        |        ✓        |                 |
| Transparency note outline | 6     | Human-facing |        ✓        |        ✓        |                 |
| Monitoring summary        | 6     | Human-facing |        ✓        |        ✓        |                 |
| Handoff summary           | 6     | Human-facing |        ✓        |        ✓        |        ✓        |
| Compact handoff summary   | 6     | Human-facing |        ✓        |        ✓        |        ✓        |

> [!NOTE]
> Transparency note outline and monitoring summary are optional artifacts, generated only when the user opts in through the Phase 1 output preferences (`includeOptionalArtifacts`).

<details>
<summary>End-to-end assessment flow</summary>

1. Security Planner completes Phase 6 with `raiEnabled: true` and AI component data in state
2. User starts the RAI Planner agent in `from-security-plan` entry mode, supplying the security plan's `state.json` path as `securityPlanRef` or choosing from the discovered security plans
3. RAI Planner reads the security plan and pre-populates Phase 1 with AI components and the threat count offset
4. Phases 1-5 proceed with focused assessment of AI-specific risks, building on the security plan's foundation and writing each phase's section of `rai-plan.md`
5. Phase 6 produces the review summary with observations across six dimensions
6. Backlog items are generated for identified gaps in the target system's format (ADO, GitHub, or both)
7. The agent offers to sign the session artifacts and writes `artifact-manifest.json` when the user accepts
8. Assessment artifacts persist under `.copilot-tracking/rai-plans/{project-slug}/` for future reference and updates

</details>

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
