# Handoff Pipeline

The final phases of `/supply-chain mode=planning` turn gap analysis into tracker-ready deliverables. Phase 5 writes a neutral backlog, and Phase 6 generates improvement projections for OpenSSF Scorecard scores, SLSA Build levels, and Best Practices Badge readiness alongside platform handoffs consumed by `/backlog mode=execute`.

## Backlog Generation Pipeline

```mermaid
flowchart TD
  accTitle: SSSC Backlog Generation Pipeline
  accDescr: Gap analysis and the standards map feed work-item generation, which writes a neutral backlog in Phase 5 before Phase 6 renders Azure DevOps work items and GitHub issues for the backlog skill.
  GA["Gap Analysis<br/>(Phase 4)"] --> WI["Work Item<br/>Generation"]
  SM["Standards Map<br/>(Phase 3)"] --> WI
  WI --> BL["sssc-backlog.md<br/>(Phase 5)"]
  BL --> ADO["ADO Work Items<br/>WI-SSSC-{NNN}<br/>(Phase 6)"]
  BL --> GH["GitHub Issues<br/>{{SSSC-TEMP-N}}<br/>(Phase 6)"]
  ADO --> EX["/backlog mode=execute"]
  GH --> EX
```

### From Gaps to Work Items

Each gap from Phase 4 maps to one or more backlog items written to `.copilot-tracking/sssc-plans/{slug}/sssc-backlog.md`:

* The gap description and Scorecard check link each item back to its source gap.
* Risk level determines priority (Critical -> P1, High -> P2, Medium -> P3, Low -> P4). Gaps without a Scorecard risk level, such as SBOM and SLSA gaps, derive priority from concern level instead (High -> P2, Moderate -> P3, Low -> P4), keeping P1 reserved for Critical Scorecard risk.
* The Phase 4 adoption category defines the implementation path.
* Phase 3 standards mappings anchor acceptance criteria.

### Dual-Platform Support

Phase 6 renders both formats by default, or only the target chosen in Phase 1 and recorded as `userPreferences.targetSystem` (`ado`, `github`, or `both`):

| Platform | Format            | Structure                                                                             |
|----------|-------------------|---------------------------------------------------------------------------------------|
| ADO      | `WI-SSSC-{NNN}`   | Title, HTML description, acceptance criteria, risk level and priority, type hierarchy |
| GitHub   | `{{SSSC-TEMP-N}}` | Issue title, YAML metadata, Markdown body, labels, milestone                          |

Each item contains enough context for an implementer to act without reading the full plan: gap description, affected Scorecard check, concrete adoption steps with workflow or script paths, and measurable acceptance criteria. When `/backlog mode=execute` applies the handoff, content sanitization strips internal IDs and `.copilot-tracking/` paths before API writes.

### Autonomy Tier

The autonomy tier is a session-level preference recorded as `userPreferences.autonomyTier` (`guided`, `partial`, or `full`, defaulting to `partial`). It controls how rendered work items reach your tracker during backlog execution:

| Tier    | Behavior                                                                                                |
|---------|---------------------------------------------------------------------------------------------------------|
| Guided  | Writes the handoff file so you create each work item in the target tracker manually                     |
| Partial | Drafts work items and presents batches of 5 to 10 for review before creating them on approval (default) |
| Full    | Creates the sanitized batch in one operation after you pre-approve the execution run                    |

## Improvement Projections

Phase 6 estimates expected gains across Scorecard, SLSA, and Badge criteria if the generated backlog completes.

### Scorecard Projection

| #   | Check        | Risk   | Current Score | Projected Score | Related Work Items     |
|-----|--------------|--------|---------------|-----------------|------------------------|
| *n* | *check_name* | *risk* | *current*/10  | *projected*/10  | *WI-SSSC-\{NNN\}, ...* |

A summary row reports the estimated overall Scorecard delta.

### SLSA Level Assessment

| Field           | Value                                         |
|-----------------|-----------------------------------------------|
| Current level   | Build L\{N\}                                  |
| Projected level | Build L\{N\}                                  |
| Remaining steps | What would still be needed beyond the backlog |

### Badge Readiness

| Field               | Value                                     |
|---------------------|-------------------------------------------|
| Current readiness   | Passing, Silver, Gold, or Not enrolled    |
| Projected readiness | Passing, Silver, or Gold                  |
| Missing criteria    | Items not covered by the backlog (if any) |

## Cross-Skill Handoff Coordination

`/supply-chain mode=planning` coordinates with peer planning and delivery skills through durable state and handoff files rather than automatic background dispatches.

```mermaid
flowchart LR
  accTitle: SSSC Cross-Skill Handoff Coordination
  accDescr: Security planning passes scope context into supply-chain planning, which writes handoff files for the backlog skill and retains optional references to responsible-ai planning.
  SecP["/security<br/>mode=planning"] -->|"state.json<br/>scope context"| SSSC["/supply-chain<br/>mode=planning"]
  SSSC -->|"handoff files"| BM["/backlog<br/>mode=execute"]
  SSSC -.->|"raiPlannerLink"| RAI["/responsible-ai<br/>mode=planning"]
```

| Direction                            | Description                                                                                                                                            |
|--------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------|
| `/security` to `/supply-chain`       | `from-security-plan` reads the Security Planner `state.json` to inherit scope context and stores the source path in `securityPlannerLink`              |
| `/supply-chain` to `/backlog`        | Phase 6 writes platform-specific handoff files under `.copilot-tracking/workitems/` and `.copilot-tracking/github-issues/` for `/backlog mode=execute` |
| `/supply-chain` to `/responsible-ai` | When `raiPlannerLink` is populated, the handoff summary retains a cross-reference for domain continuity                                                |

> [!NOTE]
> Cross-skill handoffs are file-based references rather than automatic invocations. You choose when to launch `/backlog mode=execute` or another planning skill.

## Pipeline Artifacts

All pipeline artifacts persist under `.copilot-tracking/`:

| Artifact                    | Path                                                                   | Phase  |
|-----------------------------|------------------------------------------------------------------------|--------|
| SSSC plan (primary)         | `.copilot-tracking/sssc-plans/{slug}/sssc-plan.md`                     | 1 to 6 |
| Backlog (neutral)           | `.copilot-tracking/sssc-plans/{slug}/sssc-backlog.md`                  | 5      |
| Work items (ADO)            | `.copilot-tracking/workitems/backlog/{slug}-sssc/work-items.md`        | 6      |
| Work items (GitHub)         | `.copilot-tracking/github-issues/discovery/{slug}-sssc/issues-plan.md` | 6      |
| Scorecard projection        | Included in `sssc-plan.md`                                             | 6      |
| Signing manifest (optional) | `.copilot-tracking/sssc-plans/{slug}/sssc-manifest.json`               | 6      |

## End-to-End Flow

<details>
<summary>Complete pipeline from gap analysis to handoff</summary>

1. Phase 4 produces gaps mapped to Scorecard checks, adoption categories, and T-shirt effort sizes.
2. Phase 5 converts gaps into work items with adoption steps, acceptance criteria, and P1 to P4 priority in `sssc-backlog.md`.
3. Phase 6 verifies every Phase 4 gap maps to a work item and computes Scorecard, SLSA, and Badge projections.
4. On confirmation, Phase 6 renders Azure DevOps, GitHub, or dual handoff files for `/backlog mode=execute`.
5. When accepted, Phase 6 writes the optional artifact signing manifest `sssc-manifest.json`.

</details>

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
