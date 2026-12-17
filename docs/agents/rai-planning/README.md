# RAI Planning

Responsible AI (RAI) planning runs through `/responsible-ai mode=planning` (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:responsible-ai` or `/hve-trust-and-safety:responsible-ai`. The workflow structures AI risk governance around NIST AI RMF 1.0 Trustworthy AI Characteristics and Govern, Map, Measure, and Manage functions, producing traceable plans and backlog handoffs.

> Applying the same structured evaluation across every AI system improves risk coverage, makes tradeoffs explicit for stakeholders, and surfaces governance gaps before launch.

The consolidated `/responsible-ai` skill also supports codebase, diff, and design-plan governance reviews (`mode=review`) and optional Phase 2 stakeholder-impact Mural bootstrapping (`mode=mural`, requiring opt-in `hve-experimentation` for live Mural board access). See the [Responsible AI skill reference](../../reference/skills/responsible-ai) for full arguments and mode rules.

## Why Use RAI Planning

| Benefit                  | Description                                                                                                                             |
|--------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| Systematic coverage      | Maps each AI component against NIST AI RMF 1.0 trustworthiness characteristics and AI threat categories rather than ad-hoc reviews      |
| Guard-isolated screening | Dispatches read-only `RAI Governance Assessor` for Phase 2 prohibited-practice screening, Phase 4 AI threat overlays, and `mode=review` |
| Structured outcomes      | Generates maturity observations, tradeoff records, and dual-platform work items ready for `/backlog mode=execute`                       |
| Security plan continuity | Inherits AI component data and continues threat ID sequences directly from a completed `/security mode=planning` `state.json`           |

> [!TIP]
> When a security plan already exists, start with `from-security-plan` entry mode. It pre-populates Phase 1 scope from the security plan's `state.json` and continues RAI threat IDs cleanly after the security threat count.

## How It Works

`/responsible-ai mode=planning` runs sequential phases aligned to NIST AI RMF functions. Phases 2, 3, and 6 are hard gates requiring explicit confirmation before advancing, while Phases 1, 4, and 5 are summary-and-advance gates that proceed after review unless you object.

```mermaid
flowchart LR
  accTitle: RAI Planning Assessment
  accDescr: NIST AI RMF Govern, Map, Measure, and Manage functions organize the phases of responsible-ai planning from AI system scoping and risk classification through impact assessment and review handoff.
    subgraph govern ["Govern + Map"]
        P1["Phase 1<br/>AI System Scoping"]
        P2["Phase 2<br/>Risk Classification"]
    end

    subgraph measure ["Govern + Measure"]
        P3["Phase 3<br/>RAI Standards<br/>Mapping"]
        P4["Phase 4<br/>RAI Security Model"]
    end

    subgraph manage ["Manage"]
        P5["Phase 5<br/>Impact Assessment"]
        P6["Phase 6<br/>Review & Handoff"]
    end

    P1 --> P2 --> P3 --> P4 --> P5 --> P6
```

### Phase 1: AI System Scoping

Runs inline to capture system purpose, technology stack, deployment model, data inputs and outputs, and stakeholder roles, establishing assessment boundaries under NIST Govern and Map.

### Phase 2: Risk Classification

Dispatches the read-only `RAI Governance Assessor` (`rai-governance-assessor`, `user-invocable: false`) for prohibited-practice screening and NIST-aligned risk indicator evaluation, determining the suggested assessment depth tier (`Basic`, `Standard`, or `Comprehensive`).

### Phase 3: RAI Standards Mapping

Maps AI components and behaviors to NIST AI RMF 1.0 trustworthiness characteristics (Valid and Reliable, Safe, Secure and Resilient, Accountable and Transparent, Explainable and Interpretable, Privacy-Enhanced, and Fair with Harmful Bias Managed) along with NIST subcategories and applicable regulatory obligations.

### Phase 4: RAI Security Model Analysis

Dispatches the read-only `RAI Governance Assessor` to analyze AI-specific threats using the AI STRIDE overlay. Threats receive `T-RAI-{NNN}` IDs with optional `T-{BUCKET}-AI-{NNN}` cross-references in `rai-plan.md`.

### Phase 5: RAI Impact Assessment

Runs inline to evaluate control surface coverage per threat, document existing mitigations and gaps, analyze competing trustworthiness tradeoffs, and build the control surface catalog and evidence register.

### Phase 6: Review and Handoff

Runs inline to compile maturity observations across review dimensions, display the verbatim RAI Planning CAUTION disclaimer, and generate Azure DevOps (`WI-RAI-{NNN}`) and GitHub (`{{RAI-TEMP-N}}`) handoffs ready for `/backlog mode=execute`.

## Entry Modes

Entry modes control how Phase 1 starts and converge at Phase 2 once AI system scoping completes:

| Mode                 | Source              | Best for                                                |
|----------------------|---------------------|---------------------------------------------------------|
| `capture`            | Fresh interview     | New AI projects without prior artifacts                 |
| `from-prd`           | PRD or BRD files    | Projects with existing product definition artifacts     |
| `from-security-plan` | Security plan state | Projects that completed `/security mode=planning` first |

See [Entry Modes](entry-modes) for invocation examples and comparison guidance.

## Related Pages

| Page                                                                      | Description                                                          |
|---------------------------------------------------------------------------|----------------------------------------------------------------------|
| [Why RAI Planning](why-rai-planning)                                      | Rationale for structured RAI assessment over ad-hoc reviews          |
| [Architecture and State Overview](agent-overview)                         | Skill modes, guard-isolated subagents, state schema, and resume flow |
| [Entry Modes](entry-modes)                                                | Choosing between `capture`, `from-prd`, and `from-security-plan`     |
| [Phase Reference](phase-reference)                                        | Inputs, outputs, and state transitions for every phase               |
| [Handoff Pipeline](handoff-pipeline)                                      | Backlog generation, review summary, and Security-to-RAI transfer     |
| [Security Planning](../security/)                                         | Upstream `/security mode=planning` workflow that feeds RAI planning  |
| [Responsible AI skill reference](../../reference/skills/responsible-ai)   | Complete `/responsible-ai` modes (`planning`, `review`, `mural`)     |
| [RAI Governance Assessor](../../reference/agents/rai-governance-assessor) | Read-only guard-isolated subagent for governance and threat checks   |
| [Security Finding Verifier](../../reference/agents/security-verifier)     | Read-only verifier (`Domain=rai`) for `mode=review` audit/diff runs  |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
