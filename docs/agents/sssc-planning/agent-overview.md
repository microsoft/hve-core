# Architecture and State Overview

The consolidated `/supply-chain` skill (`plugins/trust-and-safety/skills/supply-chain/SKILL.md`) coordinates conversational supply chain planning (`mode=planning`), point-in-time posture reviews (`mode=posture`), and OpenVEX v0.2.0 vulnerability triage (`mode=vex`).

## Architecture

```mermaid
flowchart TD
  accTitle: Supply Chain Skill and Subagent Architecture
  accDescr: The supply-chain skill runs planning inline with persisted state and research lookups, dispatches scoped general-purpose assessors and Security Finding Verifier for posture reviews, and dispatches CVE Reachability Assessor for VEX triage.
  subgraph Skill ["Consolidated /supply-chain Skill"]
    SC["/supply-chain<br/>planning, posture, vex"]
    RR["/rpi phase=research"]
  end

  subgraph Guards ["Delegated Subagents (user-invocable: false)"]
    CRA["CVE Reachability Assessor<br/>(mode=vex)"]
    SFV["Security Finding Verifier<br/>(mode=posture verification)"]
  end

  subgraph State ["Planning State & Artifacts"]
    SJ["state.json"]
    PF["sssc-plan.md &<br/>Backlog Handoffs"]
  end

  SC -->|"WAF/CAF lookups"| RR
  SC -->|"reads and writes"| SJ
  SC -->|"generates"| PF
  SC -->|"per-CVE reachability"| CRA
  SC -->|"optional FAIL/PARTIAL verify"| SFV
```

During `mode=planning`, `/supply-chain` loads selective planning references under `references/planning/` (`planner-workflow.md`, `adoption-categories.md`, `priority-derivation.md`, `telemetry-rules.md`), validates session state against `assets/schemas/sssc-state.schema.json`, and scaffolds deliverables from `assets/templates/sssc-plan-template.md`.

During `mode=vex`, `/supply-chain` enriches advisories in the parent session and dispatches the read-only `CVE Reachability Assessor` (`cve-reachability-assessor`) per CVE. During `mode=posture`, it evaluates posture references inline or through scoped `general-purpose` subagents and optionally verifies `FAIL` and `PARTIAL` findings through `Security Finding Verifier` (`security-verifier`, `Domain=supply-chain`). Both published subagents declare `user-invocable: false`.

## State Management

All planning state lives in `.copilot-tracking/sssc-plans/{project-slug}/state.json`. Every planning turn follows the same loop:

| Step      | Action                                                                 |
|-----------|------------------------------------------------------------------------|
| READ      | Load the current state file                                            |
| VALIDATE  | Confirm the state schema is intact and the current phase is consistent |
| DETERMINE | Decide which phase and step to execute based on state and user input   |
| EXECUTE   | Perform phase work (questions, analysis, artifact generation)          |
| UPDATE    | Update in-memory state to reflect completed work                       |
| WRITE     | Persist the updated state back to disk                                 |

### State Fields

The state file tracks fields across scoping, analysis, handoff, and disclaimer auditability:

| Field                       | Type     | Description                                                                                                                         |
|-----------------------------|----------|-------------------------------------------------------------------------------------------------------------------------------------|
| `projectSlug`               | string   | Kebab-case project identifier                                                                                                       |
| `ssscPlanFile`              | string   | Path to the main SSSC plan Markdown file                                                                                            |
| `currentPhase`              | number   | Current phase (`1` to `6`)                                                                                                          |
| `entryMode`                 | string   | `capture`, `from-prd`, `from-brd`, or `from-security-plan`                                                                          |
| `phaseGates`                | object   | Per-phase gate status, with Phases 1, 4, and 6 as hard gates and Phases 2, 3, and 5 as summary-and-advance                          |
| `scopingComplete`           | boolean  | Whether Phase 1 scoping is complete                                                                                                 |
| `assessmentComplete`        | boolean  | Whether Phase 2 capability inventory is complete                                                                                    |
| `standardsMapped`           | boolean  | Whether Phase 3 standards mapping is complete                                                                                       |
| `gapAnalysisComplete`       | boolean  | Whether Phase 4 gap analysis is complete                                                                                            |
| `backlogGenerated`          | boolean  | Whether Phase 5 backlog generation is complete                                                                                      |
| `handoffGenerated`          | object   | `{ado: boolean, github: boolean}`                                                                                                   |
| `context.techStack`         | string[] | Target repository technology stack                                                                                                  |
| `context.packageManagers`   | string[] | Package managers in use                                                                                                             |
| `context.ciPlatform`        | string   | CI/CD platform (GitHub Actions, Azure Pipelines, and others)                                                                        |
| `context.releaseStrategy`   | string   | Release strategy (tags, branches, automated releases)                                                                               |
| `context.complianceTargets` | string[] | Compliance frameworks targeted                                                                                                      |
| `referencesProcessed`       | object[] | Reference entries (`filePath`, `type`, `sourceDescription`, `processedInPhase`, `status`) for consumed artifacts                    |
| `nextActions`               | string[] | Pending actions for the current or next phase                                                                                       |
| `userPreferences`           | object   | Autonomy tier (`guided`, `partial`, or `full`), output detail level, target system, audience profile, and optional artifact toggles |
| `ssscEnabled`               | boolean  | Whether SSSC planning is active                                                                                                     |
| `signingRequested`          | boolean  | Whether the user opted into Sigstore signing of session artifacts                                                                   |
| `signingManifestPath`       | string   | Path to the signing manifest produced after Phase 6                                                                                 |
| `disclaimerShownAt`         | string   | ISO 8601 timestamp when the full CAUTION disclaimer was shown                                                                       |
| `noticeLog`                 | object[] | Audit log of disclaimers, framework attributions, and review reminders                                                              |
| `securityPlannerLink`       | string   | Path to the upstream Security Planner state file                                                                                    |
| `raiPlannerLink`            | string   | Path to an associated Responsible AI state file                                                                                     |

## Interaction Model

| Guardrail                        | Description                                                                                    |
|----------------------------------|------------------------------------------------------------------------------------------------|
| 3 to 5 questions per turn        | Moves scoping forward without overloading a single turn                                        |
| Status checklists                | Tracks pending (❓), answered (✅), and blocked (❌) questions                                 |
| Explicit phase-gate confirmation | Summarizes completed phase findings and asks for confirmation before advancing past hard gates |

## Session Resume

When resuming an existing SSSC plan:

1. Read `state.json` from `.copilot-tracking/sssc-plans/{project-slug}/`.
2. Display the verbatim SSSC Planning CAUTION disclaimer when `disclaimerShownAt` is missing and record the timestamp.
3. Present current phase progress and checklist status.
4. Summarize completed work and remaining actions.
5. Continue from the active incomplete action.

After chat compaction, the workflow reads existing assessment, standards mapping, gap analysis, and backlog artifacts before rebuilding active questions.

## Operational Constraints

* Generated planning files stay under `.copilot-tracking/sssc-plans/{project-slug}/` (with backlog handoffs written to `.copilot-tracking/workitems/` and `.copilot-tracking/github-issues/`).
* Planning never modifies application source code or checks human-review checkboxes (`- [ ]`).
* `/rpi phase=research` handles WAF and CAF runtime lookups when cloud-hosted components are in scope.
* Cross-workflow references (`securityPlannerLink`, `raiPlannerLink`) link related plans without automatically dispatching another workflow.

## Related Files

| File type    | Location                                                                                                                                                |
|--------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill        | [`/supply-chain` reference](../../reference/skills/supply-chain) (`plugins/trust-and-safety/skills/supply-chain/SKILL.md`)                              |
| Subagents    | [CVE Reachability Assessor](../../reference/agents/cve-reachability-assessor) and [Security Finding Verifier](../../reference/agents/security-verifier) |
| Instructions | `plugins/trust-and-safety/instructions/vex-standards.instructions.md`                                                                                   |
| References   | `plugins/trust-and-safety/skills/supply-chain/references/` (`planning/`, `posture/`, `vex/`)                                                            |
| State        | `.copilot-tracking/sssc-plans/{project-slug}/state.json`                                                                                                |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
