# Handoff Pipeline

The final phases of `/security mode=planning` turn threat analysis into actionable outputs. Phase 5 generates backlog items ready for `/backlog mode=execute`, and Phase 6 orchestrates final review and recommends `/responsible-ai mode=planning` when AI or ML components are in scope.

## Backlog Generation Pipeline

```mermaid
flowchart TD
  accTitle: Security Backlog Generation Pipeline
  accDescr: The threat catalog and standards map feed work-item generation and autonomy-tier assignment, producing Azure DevOps work items and GitHub issues for the backlog skill.
  T["Threat Catalog<br/>(Phase 4)"] --> WI["Work Item<br/>Generation"]
  S["Standards Map<br/>(Phase 3)"] --> WI
  WI --> AT["Autonomy Tier<br/>Assignment"]
  AT --> ADO["ADO Work Items<br/>WI-SEC-{NNN}"]
  AT --> GH["GitHub Issues<br/>{{SEC-TEMP-N}}"]
  ADO --> EXEC["/backlog mode=execute"]
  GH --> EXEC
```

### From Threats to Work Items

Each threat from Phase 4 maps to one or more backlog items:

* The threat ID (`T-{BUCKET}-{NNN}`) links each work item back to its source threat.
* Severity ratings inform the suggested autonomy tier.
* Phase 3 standards mappings provide compliance context for acceptance criteria.

### Dual-Platform Support

Phase 5 writes work items for Azure DevOps, GitHub, or both depending on your selection:

| Platform | Format           | Structure                                                        |
|----------|------------------|------------------------------------------------------------------|
| ADO      | `WI-SEC-{NNN}`   | Title, description, acceptance criteria, severity, autonomy tier |
| GitHub   | `{{SEC-TEMP-N}}` | Issue title, body, labels, milestone suggestion                  |

Each work item carries enough context for an implementer to act without re-reading the entire security plan: threat description, affected components, applicable standards, and concrete acceptance criteria. Before `/backlog mode=execute` submits items to an external tracker, content sanitization strips internal planning IDs and `.copilot-tracking/` paths.

### Autonomy Tier Assignment

Each work item receives a suggested autonomy tier based on implementation risk:

| Signal                         | Typical tier | Rationale                            |
|--------------------------------|--------------|--------------------------------------|
| Critical severity threat       | Manual       | Requires architectural decisions     |
| High severity, clear fix       | Partial      | Agent drafts, human reviews          |
| Medium severity, known pattern | Partial      | Standard remediation with oversight  |
| Low severity, configuration    | Full         | Low risk, agent executes on approval |

You can adjust any suggested tier during Phase 5 review.

## Responsible AI Handoff

When Phase 1 detects AI or ML components, `state.json` tracks Responsible AI fields throughout analysis:

| Field                    | Set during | Values                                          |
|--------------------------|------------|-------------------------------------------------|
| `raiEnabled`             | Phase 1    | `true` or `false`                               |
| `raiScope`               | Phase 1    | `none`, `embedded`, or `delegated`              |
| `raiTier`                | Phase 1    | `none`, `basic`, `standard`, or `comprehensive` |
| `aiComponents`           | Phase 1    | List of detected components                     |
| `raiRecommendationShown` | Phase 6    | `true` once the recommendation is presented     |
| `raiPlannerDispatched`   | Phase 6    | `true` only after the user starts the handoff   |

Presenting the recommendation sets `raiRecommendationShown`, while `raiPlannerDispatched` turns `true` only once you actually launch `/responsible-ai mode=planning`. Resuming a pending session continues surfacing the handoff until you act on it.

### How the Handoff Works

In Phase 6, when `raiEnabled` is `true`, `/security mode=planning`:

1. Summarizes AI and ML findings from the security analysis, including affected buckets and identified threats.
2. Recommends invoking `/responsible-ai mode=planning` in `from-security-plan` entry mode.
3. Points `securityPlanRef` at the Security Planner `state.json` path so `/responsible-ai` reads structured fields such as `aiComponents` directly from state.

### What Responsible AI Planning Receives

`/responsible-ai mode=planning` (`from-security-plan`) consumes:

* The security plan's `state.json` (read-only).
* The detected AI and ML components list.
* The RAI scope and tier classification.
* Threat counts and AI-related threat IDs so Responsible AI threat numbering continues cleanly.

```mermaid
flowchart LR
  accTitle: Security to Responsible AI Handoff
  accDescr: Security planning Phase 6 passes session state and AI context into responsible-ai planning Phase 1, which continues through Phases 2 to 6.
  SP["/security mode=planning<br/>Phase 6"] -->|"state.json<br/>AI/ML context"| RP["/responsible-ai<br/>mode=planning Phase 1"]
  RP --> RP2["RAI Analysis<br/>Phases 2-6"]
```

> [!NOTE]
> The handoff is a recommendation rather than an automatic dispatch. Start `/responsible-ai mode=planning` in a fresh chat session when you are ready to proceed.

## Pipeline Artifacts

All handoff artifacts persist under the project's tracking directory:

| Artifact               | Path                                                        | Phase |
|------------------------|-------------------------------------------------------------|-------|
| Backlog items (ADO)    | `.copilot-tracking/security-plans/{slug}/backlog-ado.md`    | 5     |
| Backlog items (GitHub) | `.copilot-tracking/security-plans/{slug}/backlog-github.md` | 5     |
| Review summary         | `.copilot-tracking/security-plans/{slug}/review-summary.md` | 6     |
| RAI dispatch record    | Updated in `state.json` (`raiPlannerDispatched: true`)      | 6     |

## End-to-End Flow

<details>
<summary>Complete pipeline from threat to handoff</summary>

1. Phase 4 produces threats with IDs, severity ratings, and bucket assignments.
2. Phase 5 converts each threat into work items with acceptance criteria and suggested autonomy tiers.
3. Work items render in Azure DevOps, GitHub, or both formats.
4. Phase 6 validates completeness across all buckets and threats.
5. If `raiEnabled` is `true`, Phase 6 recommends starting `/responsible-ai mode=planning` (`from-security-plan`).
6. Reviewed backlog handoffs apply through `/backlog mode=execute`, and AI follow-ups run in a fresh `/responsible-ai` session.

</details>

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
