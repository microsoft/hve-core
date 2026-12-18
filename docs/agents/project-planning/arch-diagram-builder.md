# Architecture Diagrams and Modeling

Use `/architecture mode=diagrams` and `/architecture mode=c4` (`hve-planning` or `hve-core`) to generate ASCII, Mermaid, C4, and data-catalog diagrams directly from your repository. In VS Code with a plugin installed, invoke `/hve-core:architecture` or `/hve-planning:architecture`.

## Supported Diagram and Modeling Modes

| Mode       | Input sources                                                                    | Output                                                                  |
|------------|----------------------------------------------------------------------------------|-------------------------------------------------------------------------|
| `diagrams` | Terraform, Bicep, ARM, Kubernetes YAML, Docker Compose, scripts, `DS_CATALOG_V1` | ASCII or Mermaid infrastructure diagrams and deterministic catalog ERDs |
| `c4`       | Repository source structure, service manifests, and architecture notes           | C4 Context, Container, and Component diagrams rendered in Mermaid       |

For deterministic `DS_CATALOG_V1` entity-relationship diagrams, `/architecture mode=diagrams` uses the bundled Python renderer under `scripts/diagrams/render_catalog_erd.py` via `uv`. Optional Mermaid CLI verification requires Node.js, `mmdc`, and Chromium.

## When to Use These Modes

* Inspect Terraform, Bicep, ARM, Kubernetes YAML, Docker Compose, or deployment scripts to visualize actual deployed resources.
* Map service boundaries, ingress paths, network zones, and data stores for ADRs, onboarding guides, and design reviews.
* Produce C4 Context, Container, or Component views without maintaining separate drawing files outside Git.
* Render `DS_CATALOG_V1` entity-relationship diagrams deterministically alongside data engineering artifacts.

## Suggested Workflow

1. Identify the infrastructure files, service directories, or data catalog you want to visualize.
2. Invoke `/architecture mode=diagrams` or `/architecture mode=c4` naming the target layer (such as networking, compute, or data) and preferred format (ASCII or Mermaid).
3. Review the draft against your source manifests and refine labels, boundaries, or grouping in follow-up turns.
4. Re-run the mode after infrastructure or service changes so diagrams stay aligned with code.

## Example Prompts

```text
/architecture mode=diagrams
Analyze the Terraform and Bicep files in this repository and create an
ASCII architecture diagram for the application platform. Show public ingress,
app services, data stores, and shared platform services.
```

```text
/architecture mode=c4
Generate a Mermaid C4 Container diagram for src/api/ and src/workers/,
showing external identity providers, message queues, and primary databases.
```

## Related Documentation

* [Architecture skill reference](../../reference/skills/architecture): Complete mode guide including `adr`, `review`, `slo`, `isa95`, and `telemetry`.
* [Project Planning Workflows](./): Overview and sequencing across planning skills.
* [ADR Authoring Workflow](adr-creation): Pair diagrams with formal architecture decision records.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
