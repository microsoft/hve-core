# Why SSSC Planning

Supply chain security often stalls when teams run OpenSSF Scorecard once and react to raw numbers or rely on an informal roadmap carried by one maintainer. As repositories grow, dependencies shift, and compliance targets rise, ad-hoc posture work loses continuity.

`/supply-chain mode=planning` gives teams a repeatable path from capability inventory through standards mapping, adoption categorization, and backlog handoff.

## Adoption Paths Over Raw Scores

Most supply chain gaps persist because adoption steps stay vague rather than because teams lack awareness. Engineers know dependency pinning and build provenance matter, yet progress slows until each gap names a concrete reusable workflow, configuration change, or new capability with clear effort sizing.

`/supply-chain mode=planning` applies the same [capability inventory](phase-reference#capability-inventory), [OpenSSF Scorecard mapping](phase-reference#openssf-scorecard), and [adoption categories](phase-reference#adoption-categories) across every repository.

## How Each Phase Contributes

### Phase 1: Project Scoping

Scoping captures the repository's languages, package managers, CI platform, and release model up front so downstream checks reflect how artifacts are actually built and shipped.

### Phase 2: Supply Chain Assessment

Inventorying capabilities across hve-core and physical-ai-toolchain patterns highlights existing workflows teams can reuse instead of rebuilding controls from scratch.

### Phase 3: Standards Mapping

Mapping capabilities to OpenSSF Scorecard, SLSA Build levels, Best Practices Badge criteria, Sigstore maturity, and SBOM standards gives engineering and security reviewers a shared vocabulary.

### Phase 4: Gap Analysis

Classifying every gap by adoption category (reusable workflow, workflow copy/modify, reusable workflow + script, platform configuration, new capability, or N/A) alongside T-shirt effort turns abstract audit findings into concrete work. Sorting by Scorecard risk ensures Critical gaps move first.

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

Teams can adopt SSSC planning step by step:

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
