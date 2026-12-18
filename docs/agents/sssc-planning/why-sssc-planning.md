# Why SSSC Planning

For each OpenSSF Scorecard gap, identify the workflow or configuration change you need. `/supply-chain mode=planning` checks which workflows you can reuse, maps capabilities to standards, estimates effort, and produces a backlog handoff.

## Adoption Paths Over Raw Scores

Supply chain work slows down when findings stop at a score without naming the change required. `/supply-chain mode=planning` applies the same [capability inventory](phase-reference#capability-inventory), [OpenSSF Scorecard mapping](phase-reference#openssf-scorecard), and [adoption categories](phase-reference#adoption-categories) to every repository so each gap maps to a concrete reusable workflow, configuration change, or new capability.

## How Each Phase Contributes

### Phase 1: Project Scoping

Scoping captures the repository's languages, package managers, CI platform, and release model up front so downstream checks reflect how artifacts are actually built and shipped.

### Phase 2: Supply Chain Assessment

Check which workflows you can reuse across hve-core and physical-ai-toolchain reference patterns before building new controls.

### Phase 3: Standards Mapping

Map capabilities to OpenSSF Scorecard, SLSA Build levels, Best Practices Badge criteria, Sigstore maturity, and SBOM standards.

### Phase 4: Gap Analysis

Classify each gap by adoption category (reusable workflow, workflow copy/modify, reusable workflow + script, platform configuration, new capability, or N/A) and estimate T-shirt effort. Review Critical gaps first.

### Phase 5: Backlog Generation

Translating gaps into Azure DevOps or GitHub work items with adoption steps, acceptance criteria, and risk-derived priorities (Critical -> P1, High -> P2, Medium -> P3, Low -> P4) prepares them directly for `/backlog mode=execute`.

### Phase 6: Review and Handoff

Projections for Scorecard checks, SLSA Build level, and Best Practices Badge readiness show stakeholders expected outcomes before implementation begins.

## Quality Comparison

| Dimension              | Manual Scorecard Review            | `/supply-chain mode=planning`                              |
|------------------------|------------------------------------|------------------------------------------------------------|
| Coverage consistency   | Varies by who runs the CLI         | Same capability inventory every time                       |
| Standards traceability | Scorecard score only               | Scorecard, SLSA, Badge, Sigstore, and SBOM mapped together |
| Gap identification     | Score-based without adoption paths | Standardized adoption categories with effort sizing        |
| Backlog quality        | Generic "improve score" items      | Specific items with adoption steps and acceptance criteria |
| Knowledge transfer     | Lost when maintainers rotate       | Captured in `sssc-plan.md` and `state.json`                |
| Improvement projection | Unavailable                        | Per-check Scorecard projections plus SLSA and Badge status |

## Incremental Adoption

1. Start with `capture` mode on one active repository to see the complete flow.
2. Adopt `from-prd` or `from-brd` mode when upstream `/requirements` artifacts exist.
3. Use `from-security-plan` mode to extend an existing `/security mode=planning` baseline with supply chain controls.
4. Adjust autonomy tiers before running `/backlog mode=execute` to match your team's review process.

## Choosing an Entry Mode

| Starting point                 | Recommended mode     | Reason                                            |
|--------------------------------|----------------------|---------------------------------------------------|
| PRD available                  | `from-prd`           | Seeds Phase 1 from existing product requirements  |
| BRD available                  | `from-brd`           | Seeds Phase 1 from existing business requirements |
| Completed security plan exists | `from-security-plan` | Inherits scope from Security Planner `state.json` |
| No formal requirements         | `capture`            | Gathers scope through structured interview        |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
