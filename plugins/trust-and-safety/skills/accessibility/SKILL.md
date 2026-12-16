---
name: accessibility
description: "Accessibility planning, WCAG 2.2 / ARIA APG / COGA / Section 508 / EN 301 549 reviews, coverage matrices, runtime probes, and design-intent verification."
argument-hint: "[mode=planning|review|coverage|probe|verify-intent] [scope=...]"
license: MIT
compatibility: "Requires Python 3.11+ and uv. Runtime scanning and probes additionally require Node.js >=22.12.0, a one-time locked install with npm ci --ignore-scripts, system Chrome, ChromeDriver on PATH for scan.py, and optional Windows NVDA setup."
user-invocable: true
disable-model-invocation: false
metadata:
  authors: "microsoft/hve-core"
  spec_version: "1.0"
  last_updated: "2026-12-14"
---

# Accessibility

Canonical accessibility skill covering six-phase conversational planning, framework reviews, coverage-matrix generation, runtime browser/AT probes, and design-intent verification.

Read **only** the references for the active mode. **Never bulk-load all framework files** (`references/frameworks/` exceeds 450 KB combined).

## Mode Router

| Mode                | Trigger / User Intent                                                          | Selective References (Read Only What Applies)                                                                                                                                                                                             | Execution & Subagents                                                                                             |
|---------------------|--------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------|
| **`planning`**      | 6-phase Accessibility Planner (`discovery` → `backlog-handoff`)                | [planning-identity.md](references/planning-identity.md), [license-posture.md](references/license-posture.md), plus active phase file in `references/phases/`                                                                              | Inline; read only selected framework roll-ups in Phase 3                                                          |
| **`review`**        | Audit, diff, or plan accessibility review                                      | [reviewer-orchestration.md](references/workflows/reviewer-orchestration.md), [framework-assessment.md](references/workflows/framework-assessment.md), [accessibility-review-disclaimer.md](references/accessibility-review-disclaimer.md) | Dispatch safe `general-purpose` subagents scoped to **1** `references/frameworks/<id>.md` file each               |
| **`coverage`**      | Build, refresh, probe, or render criterion × surface × method matrix           | [coverage-matrix.md](references/workflows/coverage-matrix.md), [surface-inventory.md](references/workflows/surface-inventory.md), [scanner-and-harness.md](references/tooling/scanner-and-harness.md)                                     | Explicit user confirmation required before `npm ci --ignore-scripts`, `scan.py`, Chrome, or NVDA                  |
| **`probe`**         | Run `scan.py` or `runtime_a11y` probes / visual capture / evidence composition | [scanner-and-harness.md](references/tooling/scanner-and-harness.md), [evidence-composition-adoption.md](references/evidence-composition-adoption.md)                                                                                      | Explicit user confirmation required before locked `npm ci --ignore-scripts`, `scan.py`, Chrome, or NVDA execution |
| **`verify-intent`** | Verify or render `design-intent/<surface-id>.intent.yaml`                      | [design-intent-verification.md](references/tooling/design-intent-verification.md), [record-contract.md](references/design-intent/record-contract.md)                                                                                      | Local Python CLI (`runtime_a11y verify-intent` / `project-intent`)                                                |

## Method Adequacy (Decide vs. Inform) & Tier Graduation

* **Adequacy doctrine:** Static analysis (`axe`, source inspection) decides ONLY static-decidable structure (`1.1.1`, `1.4.3`, `2.4.2`, `3.1.1`, name presence). It only **informs** four failure classes that require runtime interaction probes or a human AT pass to decide: **interaction behavior** (`2.1.1`, `2.1.2`, `2.4.3`, `2.4.7`, `2.4.11`), **announcement correctness** (`1.3.1`, `4.1.2`, `4.1.3`), **adaptive rendering** (`1.4.4`, `1.4.10`, `1.4.12`), and **faux semantics** (`1.3.1`/`2.4.3`). Machine-readable map: [scripts/runtime_a11y/probe-criteria-map.json](scripts/runtime_a11y/probe-criteria-map.json).
* **Calibration ≠ conformance:** Passing AT calibration proves harness readiness, never product conformance.
* **Tier graduation (`riskClassification.tier` / `A11Y_TIER`):** Core probes always block; interaction/announcement/adaptive/faux-semantics probes are advisory at `basic`, ratchet-blocking on new/changed surfaces at `standard` (default), and blocking everywhere at `comprehensive`.

## Scoped Subagent Dispatch (Zero Dedicated `.agent.md` Needed)

When evaluating multiple frameworks, dispatch standard `general-purpose` subagents scoped to **exactly one** `references/frameworks/<id>.md` file plus [framework-assessment.md](references/workflows/framework-assessment.md) and [license-posture.md](references/license-posture.md) (EN 301 549 is strictly **cite-only** — never reproduce verbatim text). Explicitly pass a live same-family `model`, `reasoning_effort`, and `context_tier`:

* `wcag-22`, `coga`, `section-508`, `graphics-aria-svg-aam`: mid/flagship family model, `reasoning_effort: "medium"`, `context_tier: "default"`.
* `en-301-549`, `aria-apg`, or multi-surface repo audits: flagship family model, `reasoning_effort: "high"`, `context_tier: "long_context"`.

## Framework & Phase Index

* **Frameworks (`references/frameworks/`):** [wcag-22.md](references/frameworks/wcag-22.md), [aria-apg.md](references/frameworks/aria-apg.md), [coga.md](references/frameworks/coga.md), [section-508.md](references/frameworks/section-508.md), [en-301-549.md](references/frameworks/en-301-549.md), [graphics-aria-svg-aam.md](references/frameworks/graphics-aria-svg-aam.md), [at-announcement-model.md](references/frameworks/at-announcement-model.md).
* **Planning Phases (`references/phases/`):** [capture-coaching.md](references/phases/capture-coaching.md) (Phase 1 & 4), [framework-selection.md](references/phases/framework-selection.md) (Phase 2), [impact-assessment.md](references/phases/impact-assessment.md) (Phase 5), [backlog-handoff.md](references/phases/backlog-handoff.md) (Phase 6).
* **Disclaimers & License:** [planning-identity.md](references/planning-identity.md) (planning CAUTION), [accessibility-review-disclaimer.md](references/accessibility-review-disclaimer.md) (review CAUTION), [license-posture.md](references/license-posture.md).
