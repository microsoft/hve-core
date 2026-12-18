# Security Planning

Application security planning runs through `/security mode=planning` (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:security` or `/hve-trust-and-safety:security`. The workflow scopes your system, classifies components into operational buckets, maps applicable standards, models STRIDE threats, generates prioritized backlog items, and recommends `/responsible-ai mode=planning` whenever AI or ML components are detected.

> Use `/security mode=planning` to describe the system, its data, and where it runs, map controls to standards, and link each threat to a backlog item with acceptance criteria and an approval tier.

The consolidated `/security` skill also handles defensive framework code and architecture reviews (`mode=review`), baseline plan-drift correlation (`mode=drift`), Microsoft Threat Modeling Tool file generation (`mode=tm7`), and GitHub code-scanning alert retrieval (`mode=code-scanning`). See the [Security skill reference](../../reference/skills/security) for all modes and flags.

## Why Use Security Planning

| Benefit                          | Description                                                                                                                |
|----------------------------------|----------------------------------------------------------------------------------------------------------------------------|
| Consistent coverage              | Every project runs the same structured analysis across operational buckets so deployment layers stay accounted for         |
| Standards-backed threat modeling | Threats map to OWASP Top 10, NIST SP 800-53, and CIS Benchmarks rather than ad-hoc checklists                              |
| Guard-isolated framework reviews | In `mode=review`, `/security` dispatches read-only `Security Framework Assessor` and `Security Finding Verifier` subagents |
| Actionable backlog handoff       | Phase 5 produces backlog items with acceptance criteria, autonomy tiers, and traceability to source threats                |

> [!TIP]
> New to the workflow? Read [Why Security Planning](why-security-planning) for the rationale behind each phase.

## The Security Planning Flow

```mermaid
flowchart LR
  accTitle: Security Planning Workflow
  accDescr: Security planning in the security skill moves from project scoping through bucket analysis, standards mapping, security modeling, backlog generation, and review handoff, with an optional handoff to the responsible-ai skill for AI systems.
  subgraph Scoping
    A["Phase 1<br/>Project Scoping"]
  end

  subgraph Analysis
    B["Phase 2<br/>Bucket Analysis"]
    C["Phase 3<br/>Standards Mapping"]
    D["Phase 4<br/>Security Model"]
  end

  subgraph Handoff
    E["Phase 5<br/>Backlog Generation"]
    F["Phase 6<br/>Review & Handoff"]
  end

  A --> B --> C --> D --> E --> F
  F -.->|"AI/ML detected"| G["/responsible-ai<br/>mode=planning"]
```

## Planning Workflow

### Phase 1: Project Scoping

Captures project purpose, technology stack, deployment model, data classification, and compliance targets. When AI or ML components are detected, Phase 1 flags them and records scope fields for a downstream Responsible AI assessment.

### Phase 2: Bucket Analysis

Classifies application components into operational buckets: infrastructure, DevOps and platform-ops, build, messaging, data, web/UI/reporting, and identity/auth. A cross-cutting `GS` overlay captures concerns spanning multiple buckets.

### Phase 3: Standards Mapping

Maps each operational bucket to applicable controls from OWASP Top 10, NIST SP 800-53, and CIS Benchmarks. When cloud-hosted components are in scope, the workflow activates `/rpi phase=research` for Well-Architected Framework (WAF) and Cloud Adoption Framework (CAF) runtime lookups.

### Phase 4: Security Model Analysis

Performs STRIDE threat modeling per bucket, assigning threat IDs in `T-{BUCKET}-{NNN}` format. Each threat receives a likelihood-impact severity rating, and data flow diagrams tie threats to affected components. When you need a `.tm7` artifact, follow up with `/security mode=tm7`.

### Phase 5: Backlog Generation

Produces work items for Azure DevOps (`WI-SEC-{NNN}`) or GitHub Issues (`{{SEC-TEMP-N}}`), linked to source threats and standards. Each item receives an autonomy tier governing how much human review applies when handed off to `/backlog mode=execute`.

### Phase 6: Review and Handoff

Validates completeness across buckets, displays the verbatim planning CAUTION disclaimer, and summarizes deliverables. When Phase 1 detected AI or ML components, Phase 6 recommends `/responsible-ai mode=planning` using `from-security-plan` pointing at the Security Planner `state.json`. The handoff flag flips to dispatched only after you start that follow-up.

## Autonomy Levels

Work items generated in Phase 5 carry an autonomy tier controlling human oversight during backlog execution.

| Tier    | Description                       | When used                                         |
|---------|-----------------------------------|---------------------------------------------------|
| Full    | Agent executes after pre-approval | Low-risk items with clear implementation paths    |
| Partial | Agent drafts, human approves      | Default tier for most security work items         |
| Manual  | Human plans and executes          | High-risk items requiring architectural decisions |

## Entry Modes

`/security mode=planning` supports `from-prd` and `capture` entry modes. State your starting point in the prompt or attach upstream requirements files so the workflow selects the matching mode.

| Mode       | How to start                                      | Starting point                                            |
|------------|---------------------------------------------------|-----------------------------------------------------------|
| `from-prd` | Reference existing PRD or BRD artifacts           | Seeds Phase 1 from PRD or BRD artifacts in the workspace  |
| `capture`  | Describe the project, optionally with prior notes | Starts a blank Phase 1 interview to gather scope directly |

## When to Use

| Scenario                                     | Recommended approach                    |
|----------------------------------------------|-----------------------------------------|
| New project with existing PRD or BRD         | `/security mode=planning` (`from-prd`)  |
| Existing project without formal requirements | `/security mode=planning` (`capture`)   |
| Project with AI or ML components             | Either entry mode (AI/ML auto-detected) |
| Codebase, diff, or plan defensive audit      | `/security mode=review`                 |
| Baseline threat model versus code findings   | `/security mode=drift`                  |
| Quick ad-hoc checklist only                  | Manual review instead                   |

## Quick Start

1. Start a fresh chat session and invoke `/security mode=planning` (or `/hve-core:security mode=planning` in VS Code), naming `capture` or `from-prd` and any upstream files.
2. Provide a project slug when prompted or accept the generated slug.
3. Answer 3 to 5 scoping questions per turn until each phase gate completes.
4. Review generated backlog items and adjust autonomy tiers before passing them to `/backlog mode=execute`.
5. If AI or ML components were detected, invoke `/responsible-ai mode=planning` (`from-security-plan`) when Phase 6 recommends it.

> [!IMPORTANT]
> Start each new security plan in a fresh chat session. Use `/clear` to reset context before beginning another plan.

## Prerequisites

* HVE Core installed through `hve-core` or `hve-trust-and-safety` plugins ([Install the Plugin](../../getting-started/install#install-the-plugin)), the [HVE Core extension](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core), or a repository copy ([Copy HVE Core Into Your Repository](../../getting-started/install#copy-hve-core-into-your-repository)).
* For `from-prd` mode: PRD or BRD artifacts present under `.copilot-tracking/`.
* For `mode=tm7`: Python 3.12+ and `uv` (plus Windows with Microsoft Threat Modeling Tool 7.3.51110.1 for native visual validation).
* For `mode=code-scanning`: PowerShell 7+ and authenticated `gh` CLI (or Bash with `jq`).

## Next Steps

* [Why Security Planning](why-security-planning) for the rationale behind each phase.
* [Architecture and State Overview](agent-overview) for skill modes, guard-isolated subagents, and state management.
* [Entry Modes](entry-modes) for `from-prd` versus `capture` workflows.
* [Phase Reference](phase-reference) for phase-by-phase fields and state transitions.
* [Handoff Pipeline](handoff-pipeline) for backlog generation and Responsible AI handoff.

## Related Security and Supply Chain Guides

* [Supply Chain Security Review](sssc-reviewer) for evidence-backed posture reviews via `/supply-chain mode=posture`.
* [VEX Capability](vex-capability) for per-CVE reachability triage and OpenVEX v0.2.0 drafting via `/supply-chain mode=vex`.
* [Security Framework Assessor](../../reference/agents/security-assessor) and [Security Finding Verifier](../../reference/agents/security-verifier) for delegated subagent contracts.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
