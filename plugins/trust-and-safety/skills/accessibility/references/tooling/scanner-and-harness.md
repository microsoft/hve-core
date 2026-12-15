---
title: Accessibility Scanner and Runtime Probe Harness Reference
description: CLI usage, prerequisites, confirmation gates, server modes, probe inventory, evidence composition, ARIA-AT contract, and CI regression gate for scan.py and runtime_a11y.
---
<!-- cspell:ignore testplan -->

# Accessibility Scanner and Runtime Probe Harness

Read this reference when running `scripts/scan.py`, invoking `scripts/runtime_a11y/__main__.py`, composing evidence bundles, or wiring CI regression gates.

## Side-Effect Confirmation Gate

Obtain explicit user confirmation before running `npm ci --ignore-scripts`, `npm ci`, `scan.py`, Playwright Chrome probes, or Windows NVDA automation. Loopback HTTP(S) origins need no allowlist flag. Non-loopback hosts require explicit user authorization plus `--allow-host HOST` or `--allow-external`.

## Path A: Standalone Scanner (`scripts/scan.py`)

* **Prerequisites:** Python 3.11+ with `uv`, Node.js `>=22.12.0` on PATH (required by the locked WebDriver package), a one-time locked install of `@axe-core/cli` without changing directory, and a ChromeDriver matching the installed Chrome on PATH (because `--ignore-scripts` skips package install hooks, operators provide ChromeDriver through endpoint tooling):
  ```bash
  npm ci --prefix "<skill-root>/scripts/scanner_npm" --ignore-scripts
  ```
* **Usage:**
  ```bash
  uv run --locked --project "<skill-root>" python "<skill-root>/scripts/scan.py" https://example.com --allow-host example.com
  uv run --locked --project "<skill-root>" python "<skill-root>/scripts/scan.py" ./page.html --output results.json
  ```
* **Parameters:** `target` (authorized HTTP(S) URL or existing regular local file), `--output` (default stdout), `--allow-host` (repeatable), `--allow-external`. Rejects network shares, directories, missing files, credentials in URLs, leading-dash targets, and non-HTTP(S) schemes.
* **Exit codes:** `0` success, `1` scan failed or invalid JSON, `2` scanner unavailable (Node.js missing, locked scanner install absent, or ChromeDriver not on PATH) or target rejected.
* **Framework mapping:** `impact` is `minor` | `moderate` | `serious` | `critical`. Axe `wcagNNN` tags map to informative evidence pointing at normative WCAG criteria (never a standalone conformance verdict).

## Path B: Runtime Probe Harness (`scripts/runtime_a11y/__main__.py`)

### Prerequisites

* Python 3.11+ (`uv`), Node.js, and system Google Chrome (`channel: 'chrome'`).
* Skill-local Node dependencies installed once inside `scripts/runtime_a11y/` (pinned `playwright@1.61.1`, `@axe-core/playwright@4.12.1`, `@guidepup/virtual-screen-reader@0.32.1`, `@guidepup/guidepup@0.34.0`):
  ```bash
  PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm ci
  ```
* Optional Windows NVDA automation requires separate machine setup + manifest-selected Guidepup NVDA asset install (`@guidepup/setup@0.25.3 setup` / `install nvda`) and preflight check:
  ```bash
  uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" run-calibration --config <path-to>/a11y-runtime.config.json --prerequisite-only
  ```
  Never start a personal NVDA instance before an automated run.

### Core Subcommands

```bash
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" run-all --config a11y-runtime.config.json --out results.json
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" probe <probeId> --config a11y-runtime.config.json
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" render-artifacts --matrix coverage-matrix-repo.json --output-dir .copilot-tracking/accessibility/coverage --repo-slug repo
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" compose-evidence --help
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" capture-visual-review --config a11y-runtime.config.json --run-root .copilot-tracking/accessibility/local-runs/<run-name>
uv run --locked --project "<skill-root>" "<skill-root>/scripts/runtime_a11y/__main__.py" run-at-plan --help
```

### Server Modes (`serveMode`)

| `serveMode` | Behavior                                                                                                           |
|-------------|--------------------------------------------------------------------------------------------------------------------|
| `auto`      | Reuses healthy loopback server or builds/starts an owned loopback server and stops it afterward                    |
| `served`    | Requires an already-running loopback server; fails fast if unreachable                                             |
| `external`  | Never probes/starts a server; target must already be reachable (non-loopback needs allowlist / `--allow-external`) |
| `off`       | Never probes/starts a server                                                                                       |

### Probe Inventory & Adequacy Map

`scripts/runtime_a11y/probe-criteria-map.json` defines `decides` vs. `informs` per probe:

* **Always-blocking core probes:** `probe-axe`, `probe-dom-hygiene`, `probe-broken-links`, `probe-console-errors`, `probe-target-size`, `probe-contrast`, `probe-reflow-resize`.
* **Tier-graduated interaction/announcement probes (`A11Y_TIER`: `basic` advisory, `standard` ratchet via `A11Y_RATCHET_SURFACES`, `comprehensive` blocking):** `probe-keyboard-traversal`, `probe-widget-keyboard`, `probe-live-region`, `probe-aria-tree`, `probe-virtual-sr`, `probe-real-sr` (advisory/manual unless explicitly opted in).
* **Additional diagnostic probes:** `probe-focus-visible`, `probe-focus-obscured`, `probe-forced-colors`, `probe-reduced-motion`, `probe-structure-crawl`, `probe-name-in-label`, `probe-use-of-color`, `probe-text-spacing`, `probe-hover-focus`, `probe-link-purpose`, `probe-input-purpose`, `probe-forms`, `probe-context-change`, `probe-orientation`, `probe-audio-control`, `probe-timing`, `probe-zoom-blocker`, `probe-title-lang`.

Real-NVDA capture modes: `single`, `clear-and-capture`, and `action` (fails closed without `triggerAfterDriverStart` and a real Guidepup driver).

### Evidence Composition, ARIA-AT, and CI Gate

* **Evidence bundle composition (`compose-evidence`):** Combines downstream catalogs, cadence scope, run context, normalized source envelopes, state proofs, and optional digest-bound qualified-reviewer supplements. Never includes raw screen-reader phrases or restricted transcript paths. Additional completeness exit codes: `5` (automated incomplete), `6` (reviewer pending/invalid), `7` (release incomplete). See [evidence-composition-adoption.md](../evidence-composition-adoption.md).
* **Public ARIA-AT contract:** `scripts/runtime_a11y/aria-at-catalog.json` maintains commit-pinned upstream provenance; the five starter defaults (modal dialog, checkbox, select-only combobox, menu button, tabs) stay citation-bearing manual-only; synthetic execution is separate and never claims a pass.
* **CI regression gate:** See [accessibility-coverage.workflow-template.yml](../ci/accessibility-coverage.workflow-template.yml), [probe-spec-parity.md](../ci/probe-spec-parity.md), and [act-rule-format.md](../ci/act-rule-format.md).
* **Testing:** Browserless unit tests run with `node --test` over `tests/runtime_a11y/runner/*.test.mjs`; browser smoke tests (`*.smoke.mjs`) require system Chrome and skill-local `node_modules`.
