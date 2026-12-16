# Agent Systems Catalog

hve-core organizes specialized agents into functional groups. Each group combines agents, skills, and instruction files into cohesive workflows for specific engineering tasks.

| Group                                     | Complexity  | Documentation                                                                                                                  |
|-------------------------------------------|-------------|--------------------------------------------------------------------------------------------------------------------------------|
| RPI Orchestration                         | High        | [RPI Documentation](../rpi/README.md)                                                                                          |
| [Code Review](#code-review)               | Medium      | [Code Review](code-review/README.md)                                                                                           |
| [Backlog Management](#backlog-management) | Very High   | [Backlog Management](backlog/README.md)                                                                                        |
| [Project Planning](#project-planning)     | Medium-High | [Project Planning](project-planning/README.md)                                                                                 |
| [Security Planning](#security-planning)   | Very High   | [Security Planner](security/README.md), [SSSC Planner](sssc-planning/README.md)                                                |
| [RAI Planning](#rai-planning)             | Very High   | [RAI Planner](rai-planning/README.md)                                                                                          |
| [Data Science](#data-science)             | Medium      | Data Science                                                                                                                   |
| Experimental                              | Medium      | Experiment Designer                                                                                                            |
| DevOps Quality                            | High        | Planned                                                                                                                        |
| Meta/Engineering                          | High        | `hve-builder`, [Documentation](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/documentation/SKILL.md) |
| Infrastructure                            | Very High   | Planned                                                                                                                        |
| [Design Thinking](#design-thinking)       | High        | Active                                                                                                                         |

## RPI Orchestration

The Research, Plan, Implement, Review methodology separates complex tasks into specialized phases. The consolidated `/rpi` skill coordinates `phase=research`, `phase=plan`, `phase=implement`, `phase=review`, `phase=refine`, `phase=critique`, `phase=challenge`, `phase=walkthrough`, and full resumable lifecycles (`phase=full`) through durable `.copilot-tracking/` artifacts and the optional RPI Workflow canvas (`hve-core-rpi-workflow`). See the [RPI Documentation](../rpi/) for the full guide.

## Code Review

Code Review runs through the `/code-review` skill. It reviews a pull request, branch comparison, commit, local changes, or selected code against one captured snapshot, running functional review (`functional`, `standards`, `readiness`) by default and strictly opt-in non-functional vectors (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`) only when explicitly requested.
Small reviews run inline, and larger independent work runs as parallel subagents. Depth (`basic`, `standard`, or `comprehensive`) sets how far each perspective traces the change. You get a human-editable `review.md` report, and posting to a pull request requires your explicit consent. See the [Code Review Documentation](code-review/) for usage guides and canvas details.

## Backlog Management

Automates work discovery, triage, sprint planning, task planning, and execution across Azure DevOps, GitHub, and Jira through the `/backlog` skill. One workflow serves each supported tracker by resolving the active tracker at runtime, gated by read-only planning modes, tiered autonomy, dry-run preview, and content sanitization. See the [Backlog Management Documentation](backlog/README.md) for workflow guides and per-platform differences.

### Azure DevOps Delivery Workflows

These workflows have no cross-platform equivalent and remain Azure DevOps only:

| Workflow              | Documentation                                       |
|-----------------------|-----------------------------------------------------|
| Build monitoring      | [Build Monitoring](ado-backlog/build-monitoring.md) |
| Pull request creation | [Pull Request Creation](ado-backlog/pr-creation.md) |
| PRD planning          | [PRD Planning](ado-backlog/prd-planning.md)         |

## Project Planning

Specialized agents for project planning activities. Includes builders for Business Requirements Documents, Product Requirements Documents, and Architecture Decision Records, plus meeting analysis, network ISA-95 planning, system architecture review, and UX/UI design.

Agile story coaching now runs inside the backlog skill's work-item quality reference rather than as a separate agent, and architecture diagrams are delivered through the portable architecture-diagrams skill. See the [Project Planning Agents](project-planning/README.md).

## Data Science

Data science agents handle evaluation dataset creation, data specification generation, Jupyter notebook generation, and Streamlit dashboard generation and testing.

## Experimental

Exploratory agents for emerging workflows. Includes the Experiment Designer for minimum viable experiment (MVE) coaching.

## DevOps Quality

Agents focused on deployment reliability and build pipeline analysis.

## Meta/Engineering

The `hve-builder` skill creates, improves, refactors, reviews, and validates prompt-engineering artifacts through independent quality gates. The Documentation agent coordinates documentation audit, drift, authoring, and validation across the repository.

## Infrastructure

Manages cloud infrastructure provisioning and configuration. Handles Bicep and Terraform deployments with validation and drift detection.

## Security Planning

Guides teams through a structured security assessment covering system scoping, operational bucketing, standards mapping, security model analysis, impact assessment, and backlog handoff. The security planner agent conducts interactive sessions with structured state tracking and produces dual-platform work items for ADO and GitHub. The security reviewer agent performs automated security analysis of code changes. See the [Security Planner Documentation](security/) for phase details and entry modes.

The **SSSC Planner** guides teams through a structured supply chain security assessment. It inventories supply chain capabilities, maps against OpenSSF Scorecard, SLSA, Sigstore, and SBOM standards, performs gap analysis with adoption categories, and generates priority-sorted backlog items. Supported entry modes include capture, from-PRD, from-BRD, and from-security-plan. See [SSSC Planning](sssc-planning/README.md) for details.

## RAI Planning

Guides teams through a structured responsible AI assessment planning workflow covering AI system scoping, risk classification, RAI standards mapping, security model analysis, impact assessment, and review with backlog handoff. The RAI planner agent builds on security plan outputs when available and produces dual-platform work items for identified gaps. See the [RAI Planner Documentation](rai-planning/) for phase details and entry modes.

## Design Thinking

The `/design-thinking` skill provides AI-assisted coaching through the Design Thinking framework for human-centered design alongside the DT learning curriculum and optional FigJam or Figma export.

| Mode / Capability   | Purpose                                                            |
|---------------------|--------------------------------------------------------------------|
| Coaching            | Guides teams through Design Thinking methods with session tracking |
| Learning curriculum | Teaches the DT learning curriculum with exercises and reviews      |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
