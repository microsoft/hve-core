# Project Planning Workflows

HVE Core supports structured project planning through consolidated skills covering requirements engineering, software architecture, reliability planning, UX design, backlog decomposition, and security planning. Invoke each skill directly in GitHub Copilot Chat, such as `/requirements`, `/architecture`, `/ux-design`, `/backlog`, and `/security`. In VS Code with a plugin installed, include the plugin prefix such as `/hve-core:requirements`, `/hve-planning:architecture`, or `/hve-trust-and-safety:security`.

## Why Use Guided Planning Workflows

Guided workflows give cross-functional teams repeatable structure across planning stages:

* Step-by-step discovery and review gates reduce ramp-up time and catch scope gaps early.
* Consistent templates make requirements, decision records, and security plans easier to review and compare across projects.
* Architecture decisions and security models are captured alongside the trade-offs and evidence that produced them.
* Session state persists under `.copilot-tracking/` so multi-day planning picks up where you left off.
* Business analysts, product managers, architects, and security engineers share traceable artifacts from discovery through backlog handoff.

> [!TIP]
> Start planning workflows early in a project lifecycle. Define business and product requirements first, then stabilize architecture decisions and SLO targets before running security threat modeling.

## Workflow Overview

| Workflow                                                          | Skill and Mode                                                            | Persistence    | Primary Output                                                |
|-------------------------------------------------------------------|---------------------------------------------------------------------------|----------------|---------------------------------------------------------------|
| [BRD and PRD Authoring](brd-prd-builders)                         | [`/requirements`](../../reference/skills/requirements) (`brd`/`prd`)      | JSON state     | Business and product requirements documents                   |
| [Proposal Responses](brd-prd-builders#proposal-response-workflow) | [`/requirements`](../../reference/skills/requirements) (`proposal`)       | YAML evidence  | Traceable internal-review RFI, RFP, and bid responses         |
| Outcome Hypotheses, Meeting Intake, and Risk Registers            | [`/requirements`](../../reference/skills/requirements)                    | Markdown       | Hypothesis briefs, transcript extractions, risk registers     |
| [ADR Authoring](adr-creation)                                     | [`/architecture`](../../reference/skills/architecture) (`adr`)            | JSON state     | Architecture Decision Records with validation and lineage     |
| [Architecture Diagrams and C4](arch-diagram-builder)              | [`/architecture`](../../reference/skills/architecture) (`diagrams`/`c4`)  | Markdown       | ASCII, Mermaid, C4, and `DS_CATALOG_V1` ERD diagrams          |
| WAF Reviews, SLO Planning, ISA-95 Networks, and Telemetry         | [`/architecture`](../../reference/skills/architecture)                    | Markdown       | Review records, SLI/SLO plans, ISA-95 assessments, telemetry  |
| UX Design Coaching and Artifacts                                  | [`/ux-design`](../../reference/skills/ux-design)                          | Markdown       | User needs, journeys, surface structure, handoff briefs       |
| [Backlog Planning and PRD Decomposition](../backlog/)             | [`/backlog`](../../reference/skills/backlog) (`decompose`/`plan`)         | Tracking files | Validated hierarchies and operations across ADO, GitHub, Jira |
| [Security Planning](../security/)                                 | [`/security`](../../reference/skills/security) (`planning`/`tm7`/`drift`) | JSON state     | STRIDE threat models, TM7 files, and backlog handoffs         |

## Requirements

The [`/requirements`](../../reference/skills/requirements) skill unifies outcome hypotheses (`mode=hypothesis`), meeting transcript extraction (`mode=meeting-intake`), BRD authoring (`mode=brd`, Discover, Define, and Govern), PRD authoring (`mode=prd`, Assess through Finalize), traceable proposal responses (`mode=proposal`), and qualitative risk registers (`mode=risk-register`).

BRD and PRD sessions persist JSON state under `.copilot-tracking/brd-sessions/` and `.copilot-tracking/prd-sessions/` for multi-session work and run read-only quality reviews through fresh-context `general-purpose` subagents. See [Requirements, BRD, and PRD Workflows](brd-prd-builders) for lifecycles, session resume, and the [Proposal Response Workflow](brd-prd-builders#proposal-response-workflow).

## Architecture and Reliability

The [`/architecture`](../../reference/skills/architecture) skill covers Architecture Decision Records (`mode=adr`), Well-Architected system reviews (`mode=review`), C4 software modeling (`mode=c4`), infrastructure and data-catalog diagrams (`mode=diagrams`), performance SLO and load-test planning (`mode=slo`), ISA-95 edge-to-Azure network design (`mode=isa95`), and OpenTelemetry-aligned telemetry foundations (`mode=telemetry`).

> [!TIP]
> Pair `mode=adr` with `mode=diagrams` or `mode=c4`: record the decision context and alternatives first, then generate a diagram showing how the chosen design fits the surrounding system.

Run `/architecture mode=slo` after requirements are captured and before security planning so measurable SLIs, SLOs, load models, and reliability targets shape both architecture and threat modeling. SLO planning produces a test matrix and reliability backlog rather than executing load tests directly.

* [ADR Authoring Workflow](adr-creation): Decision lifecycle, MADR template support, and bundled validation scripts.
* [Architecture Diagrams and Modeling](arch-diagram-builder): Code-to-diagram generation from IaC, C4 modeling, and catalog ERDs.

## Security Planning

The [`/security`](../../reference/skills/security) skill (`mode=planning`) runs STRIDE threat modeling across operational buckets, maps controls to industry standards, generates TM7 threat models (`mode=tm7`), correlates plan drift (`mode=drift`), and produces dual-platform backlog handoffs. When AI or ML components are detected, Phase 6 recommends continuing with `/responsible-ai mode=planning`.

> [!IMPORTANT]
> Run security planning after architecture decisions stabilize. Changes to service boundaries or data flows can invalidate earlier threat assumptions.

See [Security Planning](../security/) and [Security Plan Entry](security-plan-creator) for the full planning flow.

## Prerequisites

* HVE Core installed through the `hve-core` plugin (or focused plugins such as `hve-planning`, `hve-delivery`, and `hve-trust-and-safety`), the VS Code extension (`ise-hve-essentials.hve-core`), or a repository copy. See [Installing HVE Core](../../getting-started/install#install-the-plugin) and [Copy HVE Core Into Your Repository](../../getting-started/install#copy-hve-core-into-your-repository).
* A writable `.copilot-tracking/` directory for persisted BRD, PRD, ADR, backlog, and security session state.
* Infrastructure-as-code files (Terraform, Bicep, ARM, Kubernetes YAML, or Docker Compose) when generating infrastructure diagrams via `/architecture mode=diagrams`.
* Python 3.11+ and `uv` when running bundled `/architecture` ADR validation scripts or catalog ERD rendering.

## Recommended Sequencing

For greenfield projects, sequence planning skills so each artifact feeds the next stage:

1. Invoke `/requirements mode=hypothesis` or `/requirements mode=brd` to establish business context, then `/requirements mode=prd` for measurable product requirements.
2. Invoke `/architecture mode=adr` for key design choices, followed by `/architecture mode=diagrams` or `/architecture mode=c4` to visualize system boundaries.
3. Invoke `/architecture mode=slo` to establish measurable SLIs, SLOs, load models, and reliability backlogs.
4. Invoke `/security mode=planning` (and `/responsible-ai mode=planning` or `/supply-chain mode=planning` when applicable) once architecture and reliability targets stabilize.
5. Invoke `/backlog mode=decompose` to convert approved requirements into a validated work-item hierarchy before applying changes with `/backlog mode=execute`.

## Related Documentation

* [RPI Documentation](../../rpi/): Research, planning, implementation, and acceptance review workflows.
* [Backlog Management](../backlog/): Multi-platform work discovery, triage, sprint planning, and gated execution.
* [Skills Reference](../../reference/skills/): Complete index of consolidated skills and modes.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
