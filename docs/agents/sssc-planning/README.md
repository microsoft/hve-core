# SSSC Planning

Software supply chain security (SSSC) planning runs through `/supply-chain mode=planning` (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:supply-chain` or `/hve-trust-and-safety:supply-chain`.

The workflow scopes your repository, inventories existing security capabilities across hve-core and physical-ai-toolchain patterns, maps posture to OpenSSF Scorecard, SLSA, Sigstore, SBOM, and Best Practices Badge criteria, classifies gaps by adoption path, generates prioritized backlog items, and computes improvement projections.

> Repeatable SSSC planning gives every repository the same capability inventory, concrete adoption categories per gap, and evidence-linked work items ready for `/backlog mode=execute`.

The consolidated `/supply-chain` skill also handles point-in-time posture reviews (`mode=posture`, see [Supply Chain Security Review](../security/sssc-reviewer)) and OpenVEX v0.2.0 vulnerability triage (`mode=vex`, see [VEX Capability](../security/vex-capability)). Check the [Supply Chain skill reference](../../reference/skills/supply-chain) for complete flags.

## Why Use SSSC Planning

| Benefit                   | Description                                                                                                                        |
|---------------------------|------------------------------------------------------------------------------------------------------------------------------------|
| Consistent coverage       | Every repository uses the same capability inventory and OpenSSF Scorecard mapping so build and release controls stay visible       |
| Standards-backed analysis | Gaps map to OpenSSF Scorecard, SLSA Build levels, Sigstore maturity, SBOM standards, and Best Practices Badge criteria             |
| Actionable output         | Phase 5 and Phase 6 produce backlog items with adoption steps, risk-derived priorities, and projected score improvements per check |

> [!TIP]
> New to supply chain planning? Read [Why SSSC Planning](why-sssc-planning) for the rationale behind each phase.

## The SSSC Planning Flow

```mermaid
flowchart LR
  accTitle: SSSC Planning Workflow
  accDescr: Supply-chain planning in the supply-chain skill moves from project scoping through capability assessment, standards mapping, gap analysis, backlog generation, and review handoff into the backlog skill.
  subgraph Scoping
    A["Phase 1<br/>Project Scoping"]
  end

  subgraph Analysis
    B["Phase 2<br/>Supply Chain Assessment"]
    C["Phase 3<br/>Standards Mapping"]
    D["Phase 4<br/>Gap Analysis"]
  end

  subgraph Handoff
    E["Phase 5<br/>Backlog Generation"]
    F["Phase 6<br/>Review & Handoff"]
  end

  A --> B --> C --> D --> E --> F
  F -.->|"Backlog handoff"| G["/backlog<br/>mode=execute"]
```

## Planning Workflow

### Phase 1: Project Scoping

Captures target repository technology stack, package managers, CI platform, release strategy, and compliance targets. Entry mode determines whether scope starts from conversation (`capture`), a PRD (`from-prd`), a BRD (`from-brd`), or an existing Security Planner `state.json` (`from-security-plan`).

### Phase 2: Supply Chain Assessment

Inventories supply chain security capabilities across hve-core and physical-ai-toolchain reference patterns using the [capability inventory](phase-reference#capability-inventory). Each capability records its origin (hve-core unique, PAT unique, or shared) and coverage status (✅ present, ⚠️ partial, ❌ missing, ➖ not applicable).

### Phase 3: Standards Mapping

Maps the capability inventory to the [standard areas](phase-reference#standard-areas): OpenSSF Scorecard checks, SLSA Build Track (L0 to L3), Best Practices Badge (Passing, Silver, Gold), Sigstore signing maturity, and SBOM generation standards, estimating current scores per check.

### Phase 4: Gap Analysis

Compares current posture against desired targets, classifies each gap by [adoption category](phase-reference#adoption-categories) (reusable workflow, workflow copy/modify, reusable workflow + script, platform configuration, new capability, or N/A), and assigns T-shirt effort sizing.

### Phase 5: Backlog Generation

Produces work items for Azure DevOps (`WI-SSSC-{NNN}`) or GitHub Issues (`{{SSSC-TEMP-N}}`), linked to source gaps and standards. Priority derives from Scorecard risk level (Critical -> P1, High -> P2, Medium -> P3, Low -> P4).

### Phase 6: Review and Handoff

Validates completeness, projects Scorecard check improvements (current versus projected score), SLSA Build level progression, and Best Practices Badge readiness, and writes platform-specific handoff files ready for `/backlog mode=execute`.

## Autonomy Levels

Work items generated in Phase 5 carry a session-level autonomy tier governing oversight during execution.

| Tier    | Description                      | When used                                     |
|---------|----------------------------------|-----------------------------------------------|
| Full    | Pre-approved single batch run    | Low-risk configuration changes                |
| Partial | Drafted in reviewed batches      | Default tier for most supply chain work items |
| Guided  | Handoff written for manual entry | High-risk items requiring new capabilities    |

## Entry Modes

`/supply-chain mode=planning` supports `capture`, `from-prd`, `from-brd`, and `from-security-plan` entry modes. State your starting point in your prompt or attach upstream artifacts.

| Mode                 | How to start                                         | Starting point                                             |
|----------------------|------------------------------------------------------|------------------------------------------------------------|
| `capture`            | Describe the repository, optionally with prior notes | Starts a blank Phase 1 interview to gather scope directly  |
| `from-prd`           | Reference your product requirements                  | Seeds Phase 1 from PRD artifacts found in the workspace    |
| `from-brd`           | Reference your business requirements                 | Seeds Phase 1 from BRD artifacts found in the workspace    |
| `from-security-plan` | Extend a completed security plan                     | Seeds Phase 1 from an existing Security Planner state file |

## When to Use

| Scenario                                        | Recommended approach                                 |
|-------------------------------------------------|------------------------------------------------------|
| New repository with existing PRD                | `/supply-chain mode=planning` (`from-prd`)           |
| New repository with existing BRD                | `/supply-chain mode=planning` (`from-brd`)           |
| Repository with completed security plan         | `/supply-chain mode=planning` (`from-security-plan`) |
| Existing repository without formal requirements | `/supply-chain mode=planning` (`capture`)            |
| Point-in-time posture report                    | `/supply-chain mode=posture`                         |
| Dependency vulnerability reachability and VEX   | `/supply-chain mode=vex`                             |

## Quick Start

1. Start a fresh chat session and invoke `/supply-chain mode=planning` (or `/hve-core:supply-chain mode=planning` in VS Code), naming `capture`, `from-prd`, `from-brd`, or `from-security-plan`.
2. Provide a project slug when prompted or accept the generated slug.
3. Answer 3 to 5 scoping questions per turn until each phase gate completes.
4. Review generated backlog items, projections, and autonomy preferences.
5. After Phase 6, run `/backlog mode=execute` against the reviewed handoff to create work items in Azure DevOps or GitHub.

> [!IMPORTANT]
> Start each new SSSC plan in a fresh chat session. Use `/clear` to reset context before starting another plan.

## Prerequisites

* HVE Core installed through `hve-core` or `hve-trust-and-safety` plugins ([Install the Plugin](../../getting-started/install#install-the-plugin)), the [HVE Core extension](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core), or a repository copy ([Copy HVE Core Into Your Repository](../../getting-started/install#copy-hve-core-into-your-repository)).
* For `from-prd` or `from-brd` mode: PRD or BRD artifacts present under `.copilot-tracking/`.
* For `from-security-plan` mode: a completed Security Planner `state.json` under `.copilot-tracking/security-plans/`.

## Next Steps

* [Why SSSC Planning](why-sssc-planning) for the rationale behind each phase.
* [Architecture and State Overview](agent-overview) for skill modes, delegated subagents, and `state.json` details.
* [Entry Modes](entry-modes) for comparing entry workflows.
* [Phase Reference](phase-reference) for capability inventories, standard areas, and state transitions.
* [Handoff Pipeline](handoff-pipeline) for backlog generation and improvement projections.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
