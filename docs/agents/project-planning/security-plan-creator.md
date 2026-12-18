# Security Planning Workflow

Security planning is consolidated under the `/security` skill (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:security` or `/hve-trust-and-safety:security`.

> [!IMPORTANT]
> `/security mode=planning` runs a phase-gated conversational workflow with operational bucket analysis, STRIDE threat modeling, TM7 generation (`mode=tm7`), and security-plan drift correlation (`mode=drift`). Session state persists under `.copilot-tracking/security-plans/{project-slug}/`, and Phase 6 recommends `/responsible-ai mode=planning` whenever AI or ML components are detected.

## Where to Go

* [Security Planning](../security/): Workflow overview, operational buckets, autonomy tiers, and quick start.
* [Entry Modes](../security/entry-modes): From-PRD and Capture entry modes for `/security mode=planning`.
* [Phase Reference](../security/phase-reference): Phase inputs, outputs, STRIDE format, and state transitions.
* [Handoff Pipeline](../security/handoff-pipeline): Dual-platform backlog generation and Responsible AI handoff.
* [Security skill reference](../../reference/skills/security): Complete `/security` modes including `review`, `drift`, `tm7`, and `code-scanning`.

## Next Steps

1. Record security architecture decisions in an [ADR](adr-creation) (`/architecture mode=adr`).
2. Review [Project Planning Workflows](./) for greenfield sequencing across `/requirements`, `/architecture`, and `/security`.

> [!TIP]
> Run `/security mode=planning` after completing your [BRD or PRD](brd-prd-builders) and stabilizing core architecture choices so threat modeling reflects documented system boundaries.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
