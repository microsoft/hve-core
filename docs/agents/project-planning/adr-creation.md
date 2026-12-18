# ADR Authoring Workflow

Architecture Decision Record (ADR) authoring runs through `/architecture mode=adr` (`hve-planning` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:architecture mode=adr` or `/hve-planning:architecture mode=adr`.

## Lifecycle

ADR authoring follows a Frame, Decide, and Govern sequence:

| Phase  | Focus                                                                                                   |
|--------|---------------------------------------------------------------------------------------------------------|
| Frame  | Capture the architectural decision drivers, constraints, stakeholders, and existing supersession        |
| Decide | Evaluate concrete options, trade-offs, operational risks, and consequences before selecting one         |
| Govern | Render the ADR from an approved template (including MADR v4.0.0), validate metadata, and record lineage |

## Bundled Tooling and Guardrails

The `/architecture` skill ships an isolated `uv` Python project under `scripts/adr/` that supports deterministic template rendering (`render_template.py`), frontmatter and configuration validation (`validate_frontmatter.py`, `validate_config.py`), supersession lineage updates (`update_lineage.py`), template normalization (`normalize_template.py`), and sensitive-content scanning (`scan_sensitive_content.py`).

Supplied templates, inbound handoffs, and external lookups are treated strictly as untrusted data. Path-traversal and sensitive-content scan gates remain enforced, and human owners retain decision approval.

## Example Prompt

```text
/architecture mode=adr
Frame and author an ADR comparing Azure Service Bus and Azure Event Hubs
for order-event distribution across our fulfillment services. Include
cost, replay semantics, ordering guarantees, and operational overhead.
```

## Related Resources

* [Architecture skill reference](../../reference/skills/architecture): Complete list of `/architecture` modes (`adr`, `review`, `c4`, `diagrams`, `slo`, `isa95`, `telemetry`).
* [Architecture Diagrams and Modeling](arch-diagram-builder): Pair ADRs with ASCII, Mermaid, or C4 diagrams.
* [Project Planning Workflows](./): Sequencing requirements, ADRs, SLO targets, and security planning.
* Live skill definition at [`plugins/planning/skills/architecture/SKILL.md`](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/architecture/SKILL.md) and ADR identity protocol at [`plugins/planning/skills/architecture/references/adr/adr-identity.md`](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/architecture/references/adr/adr-identity.md).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
