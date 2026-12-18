---
title: Design Intent Verification Reference
description: Invocation, two-layered outcome resolution, override conflict rules, exit codes, and Markdown projection for verify-intent and project-intent.
---

# Design Intent Verification

Consuming projects declare expected surface accessibility semantics in human-authored Design Intent Records at `design-intent/<surface-id>.intent.yaml` (field contract in [record-contract.md](../design-intent/record-contract.md)). This skill verifies runtime probe results against those declarations.

## Verify an Intent Record (`verify-intent`)

```bash
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" verify-intent \
  --record design-intent/<surface-id>.intent.yaml \
  --results results.json
```

* `--record`: authored record (read-only; never rewritten).
* `--results`: aggregated JSON output from `run-all`.
* `--out`: optional output path (defaults to `design-intent/.verification/<surface-id>.earl.json`).

### Outcome Resolution & Two-Layered Interpretation

Rows join on `(surface, state, emitting probe, criterion)` and apply worst-criterion precedence:

| Situation                         | Outcome    | Mode        |
|-----------------------------------|------------|-------------|
| Every matched criterion passed    | `passed`   | `automatic` |
| Any matched criterion failed      | `failed`   | `automatic` |
| Probe only informs criterion      | `cantTell` | `automatic` |
| No result row matched             | `untested` | `automatic` |
| Expectation uses `assert: custom` | `untested` | `manual`    |

Every emitted assertion records two layers:

* `observedOutcome`: raw runtime outcome (never overwritten by human override).
* `effectiveOutcome`: fail-safe precedence (`failed` from either side wins; human `passed` settles only `untested`, `cantTell`, or `inapplicable`; otherwise observed outcome stands).
* `overrideConflict`: `true` when observed and human override are opposite conclusive outcomes (`passed` vs. `failed`). A conclusive conflict emits a stderr `Warning:` and fails closed if the expectation is `blocking: true`.

Graphics and diagram semantics use `assert: custom` and resolve through human review (see [graphics-aria-svg-aam.md](../frameworks/graphics-aria-svg-aam.md)).

### Exit Codes

| Exit Code | Meaning                                                    |
|-----------|------------------------------------------------------------|
| `0`       | Artifact written; no blocking expectation failed or missed |
| `1`       | Malformed record or results document (nothing written)     |
| `2`       | Record or results document unreadable                      |
| `3`       | Blocking expectation resolved `failed` (intent drift)      |
| `4`       | Blocking expectation was never evaluated (coverage drift)  |

## Render a Record for Human Review (`project-intent`)

```bash
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" project-intent \
  --record design-intent/<surface-id>.intent.yaml \
  --out handoff.md
```

Renders deterministic Markdown from the record alone (omit `--out` for stdout); generate on demand rather than committing.
