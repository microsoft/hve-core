# Why Security Planning

Security analysis often breaks down when teams run generic checklists that miss project-specific boundaries or rely on institutional threat models carried only in senior engineers' heads. As services grow, engineers rotate, and compliance obligations evolve, ad-hoc reviews drift.

`/security mode=planning` gives teams a repeatable structure that captures system context, maps every layer to industry standards, and turns identified threats into actionable backlog items.

## Process Consistency

Most recurring security gaps stem from missing structure rather than missing awareness. Engineers know to check for injection or broken access control, yet without a consistent sequence, checks happen unevenly across services. Running `/security mode=planning` applies the same operational-bucket analysis, standards mapping, and STRIDE severity model to every project.

## How Each Phase Contributes

### Phase 1: Project Scoping

Scoping requires teams to articulate system purpose, data sensitivity, and runtime boundaries before listing threats, preventing blind threat enumeration without an accurate attack surface.

### Phase 2: Bucket Analysis

Classifying components across operational buckets (infrastructure, DevOps, build, messaging, data, web/UI, identity/auth) with a cross-cutting `GS` overlay ensures deployment and pipeline layers receive the same attention as application endpoints.

### Phase 3: Standards Mapping

Mapping buckets to OWASP Top 10, NIST SP 800-53, and CIS Benchmarks gives engineers, reviewers, and auditors a shared vocabulary grounded in established controls.

### Phase 4: Security Model Analysis

STRIDE threat modeling per bucket assigns durable IDs (`T-{BUCKET}-{NNN}`), severity ratings, and data-flow context so every threat remains traceable through remediation and optional TM7 export (`/security mode=tm7`).

### Phase 5: Backlog Generation

Converting threats into backlog items with acceptance criteria closes the gap between analysis and delivery. Autonomy tiers regulate oversight when items are applied through `/backlog mode=execute`.

### Phase 6: Review and Handoff

Final review checks coverage across every bucket before deliverables leave planning. When AI or ML components are present, Phase 6 recommends `/responsible-ai mode=planning` (`from-security-plan`) pointed at `state.json` so AI governance builds directly on security context.

## Quality Comparison

| Dimension              | Ad-hoc review                   | `/security mode=planning`                    |
|------------------------|---------------------------------|----------------------------------------------|
| Coverage consistency   | Varies by reviewer              | Same operational-bucket structure every time |
| Standards traceability | Informal or missing             | OWASP, NIST, and CIS mapped per bucket       |
| Threat identification  | Depends on individual expertise | STRIDE modeling with severity ratings        |
| Backlog quality        | Generic "fix security" items    | Specific items with acceptance criteria      |
| Knowledge transfer     | Lost when engineers rotate      | Captured in plan artifacts and `state.json`  |
| AI/ML risk coverage    | Often skipped                   | Auto-detected with Responsible AI handoff    |

## Incremental Adoption

Teams can scale adoption gradually:

1. Start with `capture` mode on one active project to walk through every phase.
2. Adopt `from-prd` mode once BRD or PRD artifacts are routinely generated via `/requirements`.
3. Tune autonomy tiers to match your team's review comfort when applying items through `/backlog mode=execute`.
4. Follow the Phase 6 handoff into `/responsible-ai mode=planning` for services containing AI or ML components.

## Choosing an Entry Mode

| Starting point                  | Recommended mode | Reason                                      |
|---------------------------------|------------------|---------------------------------------------|
| PRD or BRD available            | `from-prd`       | Seeds Phase 1 from existing requirements    |
| No formal requirements          | `capture`        | Gathers scope through structured interview  |
| Prior security plan exists      | Either           | Starts a new plan informed by prior context |
| AI/ML components known up front | Either           | Both modes auto-detect AI/ML during Phase 1 |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
