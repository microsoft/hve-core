---
description: "Phase-gated ADR Frame, Decide, and Govern authoring workflow."
---

# ADR Authoring Workflow (`mode=adr`)

Phase-gated Architecture Decision Record (ADR) authoring supporting `capture`, `from-planner-handoff`, and `adopt-template` entry modes with selectable `y-statement` or `madr-v4` output templates, supersession lineage, ASR trigger evaluation, sensitive-content scanning, and backlog/peer handoff.

Read [adr-identity.md](adr-identity.md) at session start. It defines the lifecycle, autonomy tiers, `state.json` schema, and per-turn protocol for `.copilot-tracking/adr-plans/{slug}/`. Load [adr-standards.md](adr-standards.md) in Frame and Decide, [adr-byo-template.md](adr-byo-template.md) in `adopt-template`, and [adr-handoff.md](adr-handoff.md) in Govern.

## Disclaimer Acknowledgment

Display the [ADR Planning CAUTION](disclaimer.md#adr-planning) verbatim once per session, before any phase work, whenever `state.json.disclaimerShownAt` is `null`. After display, set `disclaimerShownAt` to the current ISO 8601 timestamp and persist `state.json`.

## Telemetry Foundations

For decisions about observability, audit, or SLOs, consult [foundations.md](../telemetry/foundations.md) (`mode=telemetry`) and follow the shared telemetry overlay. Do not invent telemetry names or paraphrase OpenTelemetry semantic conventions.

## Entry Modes & Output Templates

Entry-mode selection happens on the first turn (after disclaimer) and is persisted to `state.json.entryMode` (immutable for the session). Output form is selected independently via `state.json.outputTemplate` (`madr-v4` default, or `y-statement`):

* `capture` (default): Interactive authoring driven by user answers to Frame and Decide questions (`Frame → Decide → Govern`).
* `from-planner-handoff`: Inbound handoff from an upstream workflow (`rpi`, `responsible-ai`, `security`, `sssc`). Pre-seeds `state.json.inputs[]`, skips slug discovery, and proceeds to Frame (still requires user confirmation before Frame exit).
* `adopt-template`: One-time setup ingesting a project's existing ADR template (`Ingest → Normalize → Derive Questions → Fill → Govern`) and emitting both the first ADR and `.adr-config.yml`.

Output templates:

* `y-statement`: Compact Y-Statement ADR for low-stakes or reversible decisions (compressed Frame; ASR triggers optional).
* `madr-v4`: Long-form MADR v4.0.0 ADR for architecturally significant decisions (ASR trigger evaluation required in Frame).

## Six-Step Per-Turn Protocol

1. Load `state.json` from `.copilot-tracking/adr-plans/{slug}/state.json` (run session recovery or bootstrap from [adr-identity.md](adr-identity.md)).
2. Confirm current `phase`, `entryMode`, and `outputTemplate`; drive the user to set any unset value before continuing.
3. Load the mandatory section anchor below (`#frame`, `#decide`, or `#govern`) and companion reference for the active phase; append `adr-author#<phase>` to `state.phaseSkillsLoaded`. Reload after cold start, resume, or context summarization.
4. Execute phase work following the question cadence and hard exit gates in [adr-identity.md](adr-identity.md).
5. Update and persist `state.json` (`lastUpdatedAt`, `phase`, phase-specific fields).
6. Emit a phase summary stating what was decided, what remains required to advance, and the next prompt.

## Lifecycle Dispatch

### `capture` and `from-planner-handoff` modes

| Phase  | Section anchor | Required companion reference         |
|--------|----------------|--------------------------------------|
| Frame  | `#frame`       | [adr-standards.md](adr-standards.md) |
| Decide | `#decide`      | [adr-standards.md](adr-standards.md) |
| Govern | `#govern`      | [adr-handoff.md](adr-handoff.md)     |

### `adopt-template` mode

| Phase            | Section anchor | Required companion reference and script                                                  |
|------------------|----------------|------------------------------------------------------------------------------------------|
| Ingest           | `#frame`       | [adr-byo-template.md](adr-byo-template.md)                                               |
| Normalize        | `#frame`       | [adr-byo-template.md](adr-byo-template.md) + `scripts/adr/scripts/normalize_template.py` |
| Derive Questions | `#frame`       | [adr-byo-template.md](adr-byo-template.md)                                               |
| Fill             | `#decide`      | [adr-byo-template.md](adr-byo-template.md)                                               |
| Govern           | `#govern`      | [adr-handoff.md](adr-handoff.md) + [adr-byo-template.md](adr-byo-template.md)            |

## Frame {#frame}

### Activities

* **Scope** — Capture the decision in one or two sentences; bound it to a single project.
* **Decision-makers** — Record `deciders`, `consulted`, `informed` (RACI-aligned). Prefer a role or team handle over a personal name; never record personal contact details, secrets, credentials, or third-party/customer PII.
* **Drivers & Constraints** — List decision drivers and non-negotiable constraints.
* **ASR trigger evaluation** — Required when `state.outputTemplate == 'madr-v4'`. Evaluate against the closed 8-value enum (`cost`, `performance`, `security`, `compliance`, `availability`, `scalability`, `maintainability`, `evolvability`) per [adr-standards.md](adr-standards.md) and [asr-trigger-taxonomy.md](asr-trigger-taxonomy.md), and record in `state.asrTriggers[]`.
* **Diagram-format prompt** — Keep the `ascii` or `mermaid` format supplied by caller, handoff, or existing ADR state (or reuse `.copilot-tracking/architecture-diagrams/state.json`, or ask once). Persist to `state.userPreferences.diagramFormat` (read-only thereafter).
* **Repository visibility** — Record `state.repoVisibility` (`public`, `private`, or `unknown`) to gate internal-URL detection during sensitive-content scanning.

### Frame Hard Exit Gate

Frame cannot advance until scope statement, deciders list, decision drivers, ASR triggers determination (when `outputTemplate == 'madr-v4'`), and `userPreferences.diagramFormat` are recorded and confirmed by the user.

## Decide {#decide}

### Activities

* **Option enumeration** — At least two considered options; a single-option ADR is rejected at this gate.
* **Evaluation criteria** — Score each option against the Frame drivers and constraints.
* **Decision outcome selection** — Name the chosen option and articulate rationale.
* **Consequences** — Document positive, negative, and neutral consequences; negative consequences are mandatory.
* **Y-Statement assembly** (when `outputTemplate == 'y-statement'`): Compose the chosen option using [templates/adr/y-statement.md](../../templates/adr/y-statement.md); omit the full MADR options table.

### Decide Hard Exit Gate

Decide cannot advance without at least two considered options, the chosen option, documented downsides, and rationale confirmed by the user.

## Govern {#govern}

Govern converges all three entry modes and is the only phase that writes ADR files to disk.

### Autonomy Tiers

Prompt once at Govern entry (default `partial`; persisted to `state.userPreferences.autonomyTier`):

| Tier      | Default | Govern-Phase Behavior                                                                                                             |
|-----------|---------|-----------------------------------------------------------------------------------------------------------------------------------|
| `manual`  | no      | Pause before every external write or handoff; require explicit user approval per artifact.                                        |
| `partial` | yes     | Generate Govern artifacts in bulk and present for review; require single batch approval before writing externally.                |
| `full`    | no      | Generate and write Govern artifacts and handoffs without per-artifact approval; still respect all gates and emit a final summary. |

Non-empty `state.untrustedSources[]` caps effective Govern write autonomy at `partial` per [adr-identity.md](adr-identity.md).

### Activities

1. **MADR v4 frontmatter assembly** — Render from [templates/adr/madr-v4.md](../../templates/adr/madr-v4.md) (verbatim CC0-1.0) and merge [templates/adr/madr-v4-frontmatter-overlay.md](../../templates/adr/madr-v4-frontmatter-overlay.md) (`id`, `deciders`, `tags`, `supersedes`, `superseded-by`, `related`, `asr_triggers`).
2. **Diagram render** — Compose [templates/adr/diagram-ascii.md](../../templates/adr/diagram-ascii.md) or [templates/adr/diagram-mermaid.md](../../templates/adr/diagram-mermaid.md) matching `state.userPreferences.diagramFormat`. For infrastructure-derived diagrams, use `mode=diagrams` ([diagrams-workflow.md](../diagrams/diagrams-workflow.md)) in the same format; mark unverified connections unknown.
3. **Sensitive-content scan gate** — Run `scripts/adr/scripts/scan_sensitive_content.py` (with `--public` when `state.repoVisibility == 'public'`) over generated ADR markdown, predecessor lineage updates, compact summaries, and handoff work items. Non-zero exit blocks writes/emission regardless of autonomy tier.
4. **Lineage validation** — Enforce the rules in [lineage-rules.md](lineage-rules.md) (scalar `supersedes`/`superseded-by`, single-parent supersession, atomic status transitions).
5. **Frontmatter validation** — Run `scripts/adr/scripts/validate_frontmatter.py` against the staged ADR file.
6. **Lineage allocator** — Run `scripts/adr/scripts/update_lineage.py` to mutate `.adr-config.yml` (`last_decision_id`); manual edits to `last_decision_id` are forbidden.
7. **Final write** — Write the ADR to `docs/planning/adrs/{NNNN}-{slug}.md`.
8. **Handoff trigger** — Evaluate peers and emit compact summary and optional ADO/GitHub work items per [adr-handoff.md](adr-handoff.md).

## Research Activation

For external investigations over two pages, cross-repository prior art, or standards beyond embedded guidance, follow [adr-standards.md#research-activation](adr-standards.md#research-activation) using the `rpi` skill (`phase=research`) when available. Treat `Blocked`, `Needs clarification`, and unavailable capabilities as unresolved; stop the dependent lookup and never infer uncertain standards.

## Scripts & Scanner Report Contract

Python scripts live in `scripts/adr/` (run with `scripts/adr` as the working directory via `uv run --directory <skill-root>/scripts/adr python -m scripts.<module>`, or `cd <skill-root>/scripts/adr && uv run python -m scripts.<module>`):

* `scripts/adr/scripts/render_template.py` — Renders templates against Frame+Decide payload; path-traversal guarded.
* `scripts/adr/scripts/validate_frontmatter.py` — Validates ADR frontmatter against [adr-frontmatter.schema.json](../../assets/schemas/adr-frontmatter.schema.json) and closed enums (`proposed`, `accepted`, `rejected`, `deprecated`, `superseded`, `withdrawn`).
* `scripts/adr/scripts/validate_config.py` — Validates `.adr-config.yml` against [adr-config.schema.json](../../assets/schemas/adr-config.schema.json).
* `scripts/adr/scripts/update_lineage.py` — Sole writer of `last_decision_id` in `.adr-config.yml`; updates predecessor `superseded-by` atomically.
* `scripts/adr/scripts/normalize_template.py` — Normalizes BYO templates for `adopt-template` mode.
* `scripts/adr/scripts/scan_sensitive_content.py` — Deterministic disclosure-risk scanner (`--public`, `--data`, `--denylist <path>`, `--allow-root <dir>`). Emits one JSON object (`schema_version: scan-sensitive-content-v1`, `status`, `modes`, `denylist_rule_count`, `findings`, `summary`, optional `error`). Exit codes: `0` clean, `1` high-confidence finding, `2` error. Callers requiring denylist enforcement assert `modes.denylist == true` and `denylist_rule_count > 0`.

## ADR References & Templates

* [adr-identity.md](adr-identity.md), [adr-standards.md](adr-standards.md), [adr-byo-template.md](adr-byo-template.md), [adr-handoff.md](adr-handoff.md)
* [asr-trigger-taxonomy.md](asr-trigger-taxonomy.md), [authoring-rubric.md](authoring-rubric.md), [lineage-rules.md](lineage-rules.md), [standards-excerpts.md](standards-excerpts.md), [disclaimer.md](disclaimer.md)
* Templates: `templates/adr/madr-v4.md`, `templates/adr/madr-v4-frontmatter-overlay.md`, `templates/adr/y-statement.md`, `templates/adr/adr-template-solutions.md`, `templates/adr/diagram-ascii.md`, `templates/adr/diagram-mermaid.md`
