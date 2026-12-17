# Why RAI Planning

## A Different Kind of Risk

Traditional application security planning focuses on how adversaries exploit software: injection, broken access control, and cryptographic failures where an attacker deliberately subverts intended behavior.

AI systems introduce an additional failure surface. A model can produce biased outputs, make opaque decisions affecting people's rights, or amplify existing disparities while operating exactly as engineered, with no external attacker present.

## Complementary Questions

`/security mode=planning` asks how an adversary can attack the system. `/responsible-ai mode=planning` asks how the system can cause harm even when functioning as built. Both questions require distinct threat taxonomies, governance standards, and control surfaces, so running security planning alone leaves AI-specific risk unexamined.

## How Each Phase Addresses AI Risk

### Phase 1: AI System Scoping

Establishes what the AI system does, who it affects, and where it runs, documenting AI and ML components, data inputs, and influenced decisions before risk analysis begins.

### Phase 2: Risk Classification

Screens the system through the read-only `RAI Governance Assessor` against prohibited-practice checks and risk indicators derived from NIST AI RMF 1.0 trustworthiness characteristics (safety and reliability, rights, fairness, and privacy, and security and explainability) to assign an assessment depth tier.

### Phase 3: RAI Standards Mapping

Maps every AI component to NIST AI RMF 1.0 trustworthiness characteristics, subcategories, and regulatory obligations, forming the baseline for Phases 4 and 5.

### Phase 4: RAI Security Model Analysis

Evaluates AI-specific threats through `RAI Governance Assessor` across data poisoning, model evasion, prompt injection, output manipulation, bias amplification, privacy leakage, and misuse escalation.

### Phase 5: RAI Impact Assessment

Verifies whether controls address each identified threat, records mitigation evidence and gaps, and documents tradeoffs where trustworthiness characteristics compete, such as transparency versus privacy or fairness across demographic groups.

### Phase 6: Review and Handoff

Compiles maturity observations across review dimensions and generates dual-platform backlog handoffs ready for `/backlog mode=execute`.

## Quality Comparison

| Dimension                | Ad-hoc assessment                     | `/responsible-ai mode=planning`                                                      |
|--------------------------|---------------------------------------|--------------------------------------------------------------------------------------|
| Threat coverage          | Varies by assessor expertise          | AI-specific threat categories evaluated systematically via `RAI Governance Assessor` |
| Standards traceability   | Often informal or missing             | Findings mapped to NIST AI RMF 1.0 trustworthiness characteristics and subcategories |
| Reproducibility          | Depends on individual notes           | Persisted `state.json` and `rai-plan.md` produce consistent structure across teams   |
| Backlog integration      | Manual translation to work items      | Dual-platform handoff files with autonomy tiers ready for `/backlog mode=execute`    |
| Security plan continuity | Separate process without shared state | `from-security-plan` imports AI components and continues threat ID sequences         |

## Incremental Adoption

You do not need deep RAI background to get started because `/responsible-ai mode=planning` guides discovery turn by turn:

| Step           | Activity                                                                                                           |
|----------------|--------------------------------------------------------------------------------------------------------------------|
| First session  | Run `capture` mode on a system you know well and review the resulting `rai-plan.md` sections                       |
| Second session | Run `from-security-plan` mode after `/security mode=planning` to see AI components and threat IDs transfer cleanly |
| Third session  | Review Phase 6 observations and apply prioritized backlog items via `/backlog mode=execute`                        |
| Ongoing        | Update the persisted plan as models, prompts, datasets, or deployment contexts evolve                              |

## Choosing an Entry Mode

| Factor                 | `capture`                             | `from-prd`                                   | `from-security-plan`                          |
|------------------------|---------------------------------------|----------------------------------------------|-----------------------------------------------|
| Starting context       | None, full interview from scratch     | PRD or BRD artifacts in `.copilot-tracking/` | Completed security plan with AI components    |
| AI component discovery | Manual during Phase 1 questions       | Extracted from product documentation         | Pre-populated from security plan `state.json` |
| Threat ID continuity   | Starts at `T-RAI-001`                 | Starts at `T-RAI-001`                        | Continues from security plan threat count     |
| Time to Phase 2        | Longest (full scoping interview)      | Medium (confirm and refine extracted scope)  | Shortest (verify pre-populated data)          |
| Best for               | Exploratory or standalone AI planning | Projects with existing product documentation | Follow-up after `/security mode=planning`     |

See [Entry Modes](entry-modes) for invocation steps and comparison guidance.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
