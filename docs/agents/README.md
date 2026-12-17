# Workflows

HVE Core groups task-oriented engineering workflows into consolidated skills that you invoke directly in GitHub Copilot Chat, such as `/requirements`, `/architecture`, `/backlog`, `/git-workflow`, `/code-review`, `/accessibility`, `/security`, `/supply-chain`, `/responsible-ai`, `/privacy`, and the opt-in `/mural` skill from `hve-experimentation`. In VS Code with a plugin installed, skill commands include the plugin prefix, such as `/hve-core:security` or `/hve-trust-and-safety:security`.

Use this guide to pick the workflow that matches your current task. For full command flags and mode options, check the generated [Skills Reference](../reference/skills/).

## Route by Task

| Task                                | Skill                                                     | Workflow Guides                                                                                                                                                                |
|-------------------------------------|-----------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Research, plan, implement, review   | [`/rpi`](../reference/skills/rpi)                         | [RPI Workflow](../rpi/)                                                                                                                                                        |
| Planning and requirements           | [`/requirements`](../reference/skills/requirements)       | [Project Planning](project-planning/), [BRD and PRD Authoring](project-planning/brd-prd-builders)                                                                              |
| Architecture and diagrams           | [`/architecture`](../reference/skills/architecture)       | [ADR Authoring](project-planning/adr-creation), [Architecture Diagrams](project-planning/arch-diagram-builder)                                                                 |
| Backlog management and PRD planning | [`/backlog`](../reference/skills/backlog)                 | [Backlog Management](backlog/), [PRD Planning](ado-backlog/prd-planning)                                                                                                       |
| Git, pull requests, and pipelines   | [`/git-workflow`](../reference/skills/git-workflow)       | [Pull Request Creation](ado-backlog/pr-creation), [Build Monitoring](ado-backlog/build-monitoring)                                                                             |
| Code review                         | [`/code-review`](../reference/skills/code-review)         | [Code Review](code-review/), [Code Review Canvas](code-review/canvas), [Language Skills](code-review/language-skills)                                                          |
| Accessibility planning and review   | [`/accessibility`](../reference/skills/accessibility)     | [Accessibility Planner](accessibility/accessibility-planner), [Accessibility Reviewer](accessibility/accessibility-reviewer), [Coverage Matrix](accessibility/coverage-matrix) |
| Application security                | [`/security`](../reference/skills/security)               | [Security Planning](security/), [Security Plan Entry](project-planning/security-plan-creator)                                                                                  |
| Supply chain security and VEX       | [`/supply-chain`](../reference/skills/supply-chain)       | [SSSC Planning](sssc-planning/), [Supply Chain Review](security/sssc-reviewer), [VEX Capability](security/vex-capability)                                                      |
| Responsible AI governance           | [`/responsible-ai`](../reference/skills/responsible-ai)   | [RAI Planning](rai-planning/)                                                                                                                                                  |
| Privacy engineering                 | [`/privacy`](../reference/skills/privacy)                 | [Privacy Reference](../reference/skills/privacy), [Privacy Control Assessor](../reference/agents/privacy-control-assessor)                                                     |
| Design Thinking                     | [`/design-thinking`](../reference/skills/design-thinking) | [Design Thinking](../design-thinking/)                                                                                                                                         |
| Mural collaboration (opt-in)        | [`/mural`](../reference/skills/mural)                     | [Mural Credentials](mural/credentials)                                                                                                                                         |

## Planning and Requirements

Invoke `/requirements` (`hve-planning` or `hve-core`) to frame outcome hypotheses, extract requirements from meeting transcripts, author BRDs and PRDs with persisted session state, prepare traceable proposal responses, and build qualitative risk registers.

* [Project Planning](project-planning/): Workflow overview and greenfield sequencing across requirements, architecture, reliability, and security.
* [BRD and PRD Authoring](project-planning/brd-prd-builders): Lifecycles, session persistence, quality reviews, and the proposal-response workflow.

## Architecture

Invoke `/architecture` (`hve-planning` or `hve-core`) to author ADRs, conduct Well-Architected system reviews, model C4 diagrams, render infrastructure and data-catalog diagrams, define performance SLOs, design ISA-95 networks, and apply OpenTelemetry semantic conventions.

* [ADR Authoring](project-planning/adr-creation): Frame, Decide, and Govern ADR lifecycle with validation and sensitive-content scanning.
* [Architecture Diagrams](project-planning/arch-diagram-builder): ASCII and Mermaid diagram generation from IaC sources, C4 modeling, and catalog ERDs.

## Backlog and Git Delivery

Invoke `/backlog` (`hve-delivery` or `hve-core`) for read-only work discovery, triage, sprint planning, task planning, PRD hierarchy decomposition, GitHub grooming, and guarded execution across Azure DevOps, GitHub, and Jira. Invoke `/git-workflow` for Git configuration, Conventional Commits, merges and rebases, GitHub and Azure Repos pull requests, Azure Pipelines build inspection, GitLab merge requests and pipelines, and PR XML references.

* [Backlog Management](backlog/): Multi-platform backlog workflows, platform differences, autonomy tiers, dry-run gates, and content sanitization.
* [PRD Planning](ado-backlog/prd-planning): Read-only PRD hierarchy decomposition with `/backlog mode=decompose` followed by guarded `/backlog mode=execute`.
* [Pull Request Creation](ado-backlog/pr-creation): Local preparation and gated PR creation via `/git-workflow mode=pr-ado`, `mode=pr-github`, and `mode=gitlab`.
* [Build Monitoring](ado-backlog/build-monitoring): Read-only Azure Pipelines status, log, and change inspection via `/git-workflow mode=build-ado`.

## Code Review

Invoke `/code-review` (`hve-base` or `hve-core`) to review a pull request, branch comparison, commit, local working tree, or selected code against a single immutable snapshot. Functional review (`functional`, `standards`, `readiness`) runs by default, while non-functional vectors (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`) stay unloaded unless explicitly requested. Keep `/code-review` distinct from RPI acceptance review (`/rpi phase=review`).

* [Code Review](code-review/): Targets, modes, depth settings, parallel tasks, verification, and gated PR publishing.
* [Code Review Canvas](code-review/canvas): Interactive `hve-core-code-review` panel beside chat for navigating areas, diffs, findings, and feedback.
* [Language Skills](code-review/language-skills): How the standards perspective resolves repository instructions and Workspace-origin skills.

## Accessibility

Invoke `/accessibility` (`hve-trust-and-safety` or `hve-core`) to plan accessibility conformance, run framework reviews across WCAG 2.2, ARIA APG, COGA, Section 508, and EN 301 549, maintain a criterion-surface-method coverage matrix, execute confirmed runtime probes, and verify design-intent records.

* [Accessibility Planner](accessibility/accessibility-planner): Phase-gated planning from discovery through dual-platform backlog handoff.
* [Accessibility Reviewer](accessibility/accessibility-reviewer): Scoped review pipeline, method adequacy rules, and tier graduation.
* [Coverage Matrix](accessibility/coverage-matrix): Criterion-by-surface-by-method grid model, runtime harness, and evidence persistence.

## Security

Invoke `/security` (`hve-trust-and-safety` or `hve-core`) for conversational STRIDE security planning, TM7 threat-model generation, security-plan drift correlation, guard-isolated framework reviews, and GitHub code-scanning alert retrieval.

* [Security Planning](security/): Operational buckets, standards mapping, STRIDE threat modeling, backlog generation, and Responsible AI handoff.
* [Security Plan Entry](project-planning/security-plan-creator): Routing guide from project planning into `/security`.

## Supply Chain and VEX

Invoke `/supply-chain` (`hve-trust-and-safety` or `hve-core`) for phase-gated SSSC planning, OpenSSF Scorecard/SLSA/Sigstore/SBOM posture reviews, and OpenVEX v0.2.0 vulnerability triage.

* [SSSC Planning](sssc-planning/): Capability inventory, standards mapping, gap analysis, backlog generation, and improvement projections.
* [Supply Chain Review](security/sssc-reviewer): Evidence-backed posture assessment across audit, diff, and plan modes.
* [VEX Capability](security/vex-capability): Per-CVE reachability analysis via `CVE Reachability Assessor`, fail-closed status rules, and OpenVEX drafting.

## Responsible AI

Invoke `/responsible-ai` (`hve-trust-and-safety` or `hve-core`) for NIST AI RMF 1.0 aligned Responsible AI planning, AI STRIDE threat overlays, EU AI Act technical screening, codebase or design reviews, and optional Mural board bootstrapping.

* [RAI Planning](rai-planning/): Entry modes, phase specifications, guard-isolated risk and threat reviews, and Security-to-RAI handoff.

## Opt-in Mural Collaboration

Install the opt-in `hve-experimentation` plugin alongside `hve-core` or focused plugins to access `/mural`. Because `/mural` sets `disable-model-invocation: true`, you invoke it explicitly (for example, `/mural` or `/hve-experimentation:mural`) and approve writes before any board mutation runs.

* [Mural Credentials](mural/credentials): Backend selection (`auto`, `keyring`, `file`, `env-only`), bootstrap walkthrough, devcontainer recipes, migration, and threat model notes.

## Additional Skills and Delegated Subagents

Additional consolidated skills live in the [Skills Reference](../reference/skills/), including `/rpi` for end-to-end development lifecycles, `/documentation` for doc audits and drift checks, `/investigation` for incident root-cause analysis, `/data-engineering`, `/data-science`, `/ai-evaluation`, `/ux-design`, `/engagement-reporting`, `/presentation-media-production`, `/hve-builder`, and `/hve-setup`.

Published agent definitions under `plugins/*/agents/` declare `user-invocable: false` and cannot be invoked directly by users. Owning skills dispatch them for bounded tasks:

| Delegated Subagent                                                         | Owning Skills                                                   | Tool Boundary                                                                            |
|----------------------------------------------------------------------------|-----------------------------------------------------------------|------------------------------------------------------------------------------------------|
| [Security Framework Assessor](../reference/agents/security-assessor)       | `/security`, `/code-review`                                     | Read-only evaluation of one assigned defensive security framework                        |
| [Security Finding Verifier](../reference/agents/security-verifier)         | `/security`, `/responsible-ai`, `/supply-chain`, `/code-review` | Read-only fresh-context verification of `FAIL` and `PARTIAL` findings                    |
| [CVE Reachability Assessor](../reference/agents/cve-reachability-assessor) | `/supply-chain`, `/code-review`                                 | Read-only OpenVEX component-presence and call-path reachability analysis (no `web` tool) |
| [RAI Governance Assessor](../reference/agents/rai-governance-assessor)     | `/responsible-ai`, `/code-review`                               | Read-only technical governance evaluation against one Responsible AI framework           |
| [Privacy Control Assessor](../reference/agents/privacy-control-assessor)   | `/privacy`, `/code-review`                                      | Read-only data-minimization, retention, consent, and PbD technical control review        |
| [Investigation Evidence Collector](../reference/agents/evidence-collector) | `/investigation`                                                | Read-only bounded log, telemetry, and diagnostic evidence extraction                     |
| [Engagement Report Outlook Drafter](../reference/agents/outlook-drafter)   | `/engagement-reporting`                                         | Constrained draft-only boundary creating one approved HTML Outlook draft (never sends)   |

See the [Agents Reference](../reference/agents/) for full subagent metadata and plugin membership.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
