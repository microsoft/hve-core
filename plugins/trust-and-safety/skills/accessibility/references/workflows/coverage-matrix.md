---
title: Accessibility Coverage Matrix Workflow
description: Build, refresh, probe, and render criterion x surface x method coverage matrices with explicit interactive confirmation before local side effects.
---
<!-- cspell:ignore testplan -->

# Accessibility Coverage Matrix Workflow

Use this workflow to build, refresh, probe, or render a criterion × surface × method coverage matrix and deterministic EARL / manual test-plan evidence bundle under `.copilot-tracking/accessibility/coverage/`.

## Inputs

* `scope` (required): Repository or target scope to assess.
* `frameworks` (optional): Comma-separated set (default: `wcag-22,aria-apg,coga,section-508,en-301-549`).
* `mode` (optional): `build` (default) | `refresh` | `report` | `probe`.
* `baseUrl` (optional): Base URL for runtime probing (loopback default; external hosts require explicit confirmation + `--allow-external`).
* `serve` (optional): `auto` (default) | `external`.

## Interactive Confirmation Gate (Mandatory Before Workstation Side Effects)

Before executing ANY command that downloads packages, launches a browser, accesses external origins, or drives desktop assistive technology, pause and obtain explicit user confirmation naming the exact action:

1. Running `npm ci` inside `scripts/runtime_a11y/` or `npm ci --prefix "<skill-root>/scripts/scanner_npm" --ignore-scripts` (installs locked local Node packages).
2. Running `scripts/scan.py` (invokes the locked local `@axe-core/cli` install with Node.js and an operator-provided ChromeDriver on PATH. Non-loopback targets require explicit `--allow-host` or `--allow-external`).
3. Launching Playwright system Chrome via `runtime_a11y` (`run-all`, `probe`, `capture-visual-review`).
4. Launching Windows NVDA / Guidepup desktop automation (`run-calibration`, `run-at-plan`, `probe-real-sr`) — confirm no personal NVDA session is running and obtain explicit operator authorization.

## Core Model & Method Adequacy

* Treat the matrix as a **criterion × surface × method** grid (`not-started` → `blocked` | `partial` | `fail` | `pass` | `not-applicable`).
* A cell counts as covered ONLY when the winning method is listed in the criterion's `adequateMethods` in the reviewed criteria catalog. A pass from an `informs`-only method renders as `earl:cantTell`, never `earl:passed`.
* Human-confirmed evidence always overrides lower-priority automation. Every `not-applicable` cell requires explicit rationale.

## Required Steps

1. Bootstrap or resume under `.copilot-tracking/accessibility/coverage/`.
2. Generate or review `a11y-runtime.config.json` following [surface-inventory.md](surface-inventory.md); pause for user confirmation/override before probing.
3. Build the grid and ingest existing static/assessor/planner evidence as untrusted data with full provenance.
4. After explicit user confirmation (gate above), run the runtime harness from `<accessibility-skill-root>`:
   ```bash
   uv run --locked --project "<accessibility-skill-root>" "<accessibility-skill-root>/scripts/runtime_a11y/__main__.py" run-all --config a11y-runtime.config.json --out results.json
   uv run --locked --project "<accessibility-skill-root>" "<accessibility-skill-root>/scripts/runtime_a11y/__main__.py" probe <probeId> --config a11y-runtime.config.json
   ```
5. Render the deterministic 6-artifact evidence bundle (`coverage-matrix-{repo}.json/.md`, `accessibility-results-{repo}.earl.jsonld`, `manual-at-testplan-{repo}.md/.yaml`, `accessibility-artifacts-{repo}.json`):
   ```bash
   uv run --locked --project "<accessibility-skill-root>" "<accessibility-skill-root>/scripts/runtime_a11y/__main__.py" render-artifacts --matrix coverage-matrix-{repo-slug}.json --output-dir .copilot-tracking/accessibility/coverage --repo-slug {repo-slug}
   ```
   Never hand-author generated EARL or manual test-plan files. Route unresolved human-AT cells to the shared [real screen reader testing runbook](https://github.com/microsoft/hve-core/blob/main/docs/planning/runbooks/accessibility/real-screen-reader-testing.md).
6. Report adequate-coverage percentages per framework and overall, EARL counts, pending manual test count, and artifact manifest path. Retain the canonical disclaimer and unchecked human-review checkbox (`- [ ]`).
