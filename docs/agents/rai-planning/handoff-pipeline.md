# Handoff Pipeline

## Security to Responsible AI Pipeline

`/security mode=planning` and `/responsible-ai mode=planning` form a connected planning pipeline. When `/security` detects AI or ML components during Phase 1, it records component metadata and enables Responsible AI follow-up. At Phase 6, `/security` recommends starting `/responsible-ai mode=planning` in `from-security-plan` mode.

```mermaid
flowchart LR
  accTitle: Security Planning to Responsible AI Planning Pipeline
  accDescr: Security planning detects AI components and passes project context, component details, and threat counts through state.json into responsible-ai system scoping and backlog handoff.
  subgraph SP ["/security mode=planning"]
    SP1["Phase 1<br/>Scoping"]
    SP6["Phase 6<br/>Handoff"]
    SP1 -->|"detects AI components"| SP6
  end

  subgraph Handoff ["State Transfer"]
    ST["security plan state.json<br/>aiComponents<br/>threat count<br/>project context"]
  end

  subgraph RP ["/responsible-ai mode=planning"]
    RP1["Phase 1<br/>AI System<br/>Scoping"]
    RP6["Phase 6<br/>Review &<br/>Handoff"]
    RP1 --> RP6
  end
  SP6 -->|"recommends entry"| ST
  ST -->|"pre-populates"| RP1
```

### What Responsible AI Planning Receives

Entering via `from-security-plan` reads the security plan's `state.json` (read-only) and inherits:

| Data                    | Source                                                                            | How it is used                                                        |
|-------------------------|-----------------------------------------------------------------------------------|-----------------------------------------------------------------------|
| AI component inventory  | `aiComponents` array                                                              | Pre-populates Phase 1 AI element catalog                              |
| Threat count            | Security plan threat count                                                        | Seeds `raiThreatCount` as the starting sequence for `T-RAI-{NNN}` IDs |
| Security plan reference | Path to security plan `state.json`                                                | Stored in `securityPlanRef` for cross-referencing                     |
| Project context         | Technology inventory, compliance targets, deployment context, stakeholder mapping | Pre-populates Phase 1 scope                                           |

`/responsible-ai` also reads `securityPlanRef` during Phase 4 to reuse STRIDE threats affecting AI components (cross-referenced as `T-{BUCKET}-AI-{NNN}`) and during Phase 5 to link shared evidence-register entries. When no security plan path is provided, the workflow lists `state.json` projects under `.copilot-tracking/security-plans/` so you can pick one.

> [!NOTE]
> `assessmentDepth` is not inherited from the security plan. It defaults to `Standard` and is confirmed during Phase 2 risk classification. Files under `.copilot-tracking/security-plans/` are never modified.

## Review Summary Generation

Phase 6 synthesizes `rai-plan.md` sections from Phases 1 through 5 into maturity observations across review dimensions rather than numeric scores, supporting review sign-off and backlog prioritization.

```mermaid
flowchart TD
  accTitle: RAI Review Summary Synthesis
  accDescr: The rai-plan.md sections written in Phases 1 through 5 feed the Phase 6 review summary, which reports maturity observations and produces handoffs for the backlog skill.
  P1["Phase 1<br/>AI System Scoping"] --> RS["Phase 6<br/>Review Summary"]
  P2["Phase 2<br/>Risk Classification"] --> RS
  P3["Phase 3<br/>Standards Mapping"] --> RS
  P4["Phase 4<br/>Security Model"] --> RS
  P5["Phase 5<br/>Impact Assessment"] --> RS
  RS --> EX["/backlog mode=execute"]
```

### Review Dimensions

| Dimension                     | What it covers                                                                    |
|-------------------------------|-----------------------------------------------------------------------------------|
| Scope boundary clarity        | Whether the system boundary, components, and intended use are clearly defined     |
| Risk identification coverage  | How completely AI-specific risks and threats were identified                      |
| Control surface adequacy      | Whether the control surface covers the identified risks                           |
| Evidence sufficiency          | Whether evidence supports each control claim                                      |
| Future work governance        | How identified gaps and follow-up work are tracked                                |
| Risk classification alignment | Whether the confirmed assessment depth matches risk indicators found in screening |

Before generating backlog items, Phase 6 also verifies tradeoff documentation and alignment with the selected framework.

## Backlog Generation

Work items render from the Phase 5 evidence register and maturity observations using dual-platform templates ready for `/backlog mode=execute`.

### Dual-Platform Support

| Platform | ID format        | Formatting                     | Target system           |
|----------|------------------|--------------------------------|-------------------------|
| ADO      | `WI-RAI-{NNN}`   | HTML `<div>` wrapper           | Azure DevOps work items |
| GitHub   | `{{RAI-TEMP-N}}` | Markdown with YAML frontmatter | GitHub issues           |

### Autonomy Tiers

Autonomy tier is a session preference recorded as `userPreferences.autonomyTier` (`guided`, `partial`, or `full`, defaulting to `partial`) governing how items reach your tracker during backlog execution:

| Tier            | Human involvement                                                                            |
|-----------------|----------------------------------------------------------------------------------------------|
| Full            | Creates the sanitized batch in one operation after you pre-approve the run                   |
| Partial         | Drafts items and presents batches of 5 to 10 for review, creating them on approval (default) |
| Guided (Manual) | Writes the handoff file so you create each work item manually                                |

### Content Sanitization

All generated backlog content is sanitized before handoff:

1. Replace `.copilot-tracking/` paths with descriptive text such as "RAI plan artifacts".
2. Replace absolute file system paths with workspace-relative references.
3. Remove embedded state JSON or pointers to `state.json` files.
4. Preserve standards identifiers verbatim.
5. Record a `sanitization` entry in `noticeLog` for each sanitized artifact.
6. Exclude secrets, credentials, internal URLs, and PII from all work item text.

## Pipeline Artifacts

Phase deliverables accumulate as sections of `rai-plan.md` under `.copilot-tracking/rai-plans/{slug}/`, while backlog handoffs and optional signing manifests stay separate files alongside `state.json`.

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
| ADO backlog handoff           | `ado-backlog-handoff.md` (when target system includes ADO)                   | Phase 6          |
| GitHub backlog handoff        | `github-backlog-handoff.md` (when target system includes GitHub)             | Phase 6          |
| Artifact manifest             | `artifact-manifest.json` (when signing is accepted)                          | Phase 6          |

## Artifact Attribution and Review

Persisted Phase 5 and Phase 6 RAI artifacts append transparency footers distinguishing internal phase records from human-facing review deliverables.

### AI-Content Note

Every Phase 5 and Phase 6 artifact appends an AI-assistance note:

```markdown
> Note: The author created this content with assistance from AI. All outputs
> should be reviewed and validated by a qualified human reviewer before use.
```

### Human Review Checkbox

Human-facing artifacts append an unchecked review checkbox beneath the transparency note, which only a qualified human reviewer converts from `[ ]` to `[x]`:

```markdown
> - [ ] Reviewed and validated by a qualified human reviewer
```

### Full Disclaimer

The Handoff Summary and Compact Handoff Summary append the full Responsible AI CAUTION disclaimer after the review checkbox, affirming that outputs are assistive material requiring independent legal, compliance, and domain review.

### Footer Classification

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
> Transparency note outline and monitoring summary are optional artifacts produced only when enabled in Phase 1 output preferences (`includeOptionalArtifacts`).

<details>
<summary>End-to-end assessment flow</summary>

1. `/security mode=planning` completes Phase 6 with `raiEnabled: true` and AI component metadata in `state.json`.
2. You invoke `/responsible-ai mode=planning` in `from-security-plan` mode pointing at the security plan's `state.json`.
3. Phase 1 imports AI components and threat count offsets read-only.
4. Phases 1 through 5 build `rai-plan.md`, delegating Phase 2 risk screening and Phase 4 AI threat-overlay analysis to `RAI Governance Assessor`.
5. Phase 6 compiles maturity observations across review dimensions and generates sanitized backlog handoffs for `/backlog mode=execute`.
6. Optional artifact signing writes `artifact-manifest.json` when accepted.
7. All plan records persist under `.copilot-tracking/rai-plans/{project-slug}/`.

</details>

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
