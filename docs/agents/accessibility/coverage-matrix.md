# Accessibility Coverage Matrix

The Accessibility Coverage Matrix workflow runs through `/accessibility mode=coverage` (`hve-trust-and-safety` or `hve-core`), with companion runtime probes in `/accessibility mode=probe` and design-intent verification in `/accessibility mode=verify-intent`. In VS Code with a plugin installed, invoke `/hve-core:accessibility` or `/hve-trust-and-safety:accessibility`.

The workflow evaluates whether an accessibility assessment holds sufficient evidence to mark a criterion, surface, and method cell covered, combining static evidence, prior reports, and runtime probe results under strict method adequacy rules instead of treating every passing check as equal.

## Execution Operations

| Operation | Purpose                                                                    | Typical use                                   |
|-----------|----------------------------------------------------------------------------|-----------------------------------------------|
| `build`   | Create or expand the matrix from the current evidence set                  | Initial matrix creation                       |
| `refresh` | Recompute the matrix after new findings or updated inputs                  | Re-running after code or evidence changes     |
| `report`  | Render the current matrix state into JSON and Markdown artifacts           | Sharing findings or preparing human review    |
| `probe`   | Run the runtime harness for a specific probe against the current inventory | Investigating a gap or validating a candidate |

Explicit user confirmation is required before running `npm ci --ignore-scripts`, `scan.py`, system Chrome, or optional Windows NVDA screen-reader probes.

## Grid Model and Cell Lifecycle

The matrix models coverage as a criterion x surface x method grid:

* Criterion represents a framework-specific success criterion or control identifier.
* Surface represents a discrete UI surface such as a page, component, widget, global chrome, or content type.
* Method represents the evidence method, such as `static-source`, `axe-auto`, `runtime-automation`, `manual-keyboard`, `cognitive-walkthrough`, `screen-reader`, or another method recorded by the engine.

Each cell moves through a defined lifecycle when new evidence is ingested, a human override is applied, or coverage is recomputed after a probe or refresh.

| Lifecycle state  | Meaning                                                                 |
|------------------|-------------------------------------------------------------------------|
| `not-started`    | No evidence has been recorded for the cell yet                          |
| `blocked`        | Evidence collection is prevented by a dependency or external constraint |
| `partial`        | Some evidence exists, yet it remains incomplete or inconclusive         |
| `fail`           | Current evidence indicates a gap or failing result                      |
| `pass`           | A winning result has been recorded for the cell                         |
| `not-applicable` | The cell does not apply to the current surface and criterion            |

## Method Adequacy Semantics

A cell counts as covered only when its winning evidence method appears in the criterion's `adequateMethods` list in the reviewed criteria catalog. A pass from an inadequate method does not count as covered. The `probe-criteria-map.json` file records which criteria a probe reports on rather than authorizing coverage on its own.

The engine computes adequate coverage by dividing the number of applicable cells covered through an adequate method by the total number of applicable cells in scope, expressing the result as a percentage per framework and for the overall matrix.

## Surface Inventory, Runtime Harness, and Design Intent

The surface-inventory workflow is the sole producer of `a11y-runtime.config.json`. It inspects the codebase profile, infers the runtime discovery strategy, and emits a reviewable config conforming to `plugins/trust-and-safety/skills/accessibility/scripts/runtime_a11y/config-schema.json`.

The runtime harness lives under `plugins/trust-and-safety/skills/accessibility/scripts/runtime_a11y/` and runs via Python 3.11+ and `uv` (with Node.js >=22.12.0, Chrome, and ChromeDriver on `PATH` for `scan.py` browser scans). For design-intent records (`design-intent/<surface-id>.intent.yaml`), `/accessibility mode=verify-intent` runs `runtime_a11y verify-intent` and `project-intent` locally.

## Output Artifacts

Runtime artifacts persist under `.copilot-tracking/accessibility/coverage/`:

* `coverage-matrix-{repo-slug}.json` stores the structured matrix model, coverage summaries, and cell-level evidence state.
* `coverage-matrix-{repo-slug}.md` renders the same state for review and handoff, including the canonical accessibility CAUTION disclaimer and an unchecked human-review checkbox.

## Related Files

| File type     | Location                                                                                                                      |
|---------------|-------------------------------------------------------------------------------------------------------------------------------|
| Skill         | [`/accessibility` reference](../../reference/skills/accessibility) (`plugins/trust-and-safety/skills/accessibility/SKILL.md`) |
| Matrix guide  | `plugins/trust-and-safety/skills/accessibility/references/workflows/coverage-matrix.md`                                       |
| Inventory     | `plugins/trust-and-safety/skills/accessibility/references/workflows/surface-inventory.md`                                     |
| Reviewer page | [Accessibility Reviewer](accessibility-reviewer)                                                                              |
| Planner page  | [Accessibility Planner](accessibility-planner)                                                                                |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
