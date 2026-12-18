# Accessibility Reviewer

Accessibility review runs through `/accessibility mode=review` (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:accessibility mode=review` or `/hve-trust-and-safety:accessibility mode=review`. It profiles a codebase, evaluates applicable accessibility frameworks in isolated `general-purpose` subagents, verifies `FAIL` and `PARTIAL` findings before reporting, and writes a consolidated conformance report across `audit`, `diff`, and `plan` scopes.

> Every `FAIL` and `PARTIAL` finding in `audit` and `diff` reviews passes through independent verification so the final report cites concrete evidence and respects method adequacy boundaries.

## Purpose

* Profile the codebase to identify which accessibility framework references apply without bulk-loading unused framework files.
* Assess applicable frameworks (`wcag-22`, `aria-apg`, `coga`, `section-508`, `en-301-549`, `graphics-aria-svg-aam`, and `at-announcement-model`) while enforcing cite-only handling for EN 301 549.
* Distinguish static-decidable checks from interaction, announcement, adaptive-rendering, and faux-semantics classes that require runtime probes or human assistive-technology testing.
* Produce a consolidated report with summary metrics, severity grouping, excluded framework reasons, and unchecked human-review checkboxes.

## When to Use

| Scenario                                             | Recommended review scope |
|------------------------------------------------------|--------------------------|
| Full review of an existing codebase                  | `audit` (default)        |
| Review only the surfaces touched by a set of changes | `diff`                   |
| Evaluate an accessibility plan document before build | `plan`                   |

For runtime browser or screen-reader probes and design-intent checks, pair `mode=review` with `/accessibility mode=probe`, `/accessibility mode=coverage`, and `/accessibility mode=verify-intent`. See the [Accessibility skill reference](../../reference/skills/accessibility) for full options.

## Review Scopes and Inputs

:::table{caption="Review scopes and the inputs each scope accepts"}

| Scope   | Behavior                                                                           | Key inputs                              |
|---------|------------------------------------------------------------------------------------|-----------------------------------------|
| `audit` | Profiles the full codebase, assesses applicable frameworks, and verifies findings  | Optional path focus, framework override |
| `diff`  | Assesses changed files against applicable frameworks, then verifies findings       | Changed files                           |
| `plan`  | Evaluates a plan document and passes findings through without runtime verification | Plan document                           |

:::

Additional inputs accepted across scopes include an optional path focus, a framework override list, a single target framework (which skips profiling), and a prior scan report.

## Method Adequacy and Tier Graduation

Review findings follow strict method adequacy rules mapped in `scripts/runtime_a11y/probe-criteria-map.json`:

* Static analysis (`axe` and source inspection) decides only static-decidable structure (`1.1.1`, `1.4.3`, `2.4.2`, `3.1.1`, and accessible name presence).
* Static analysis only informs interaction behavior (`2.1.1`, `2.1.2`, `2.4.3`, `2.4.7`, `2.4.11`), announcement correctness (`1.3.1`, `4.1.2`, `4.1.3`), adaptive rendering (`1.4.4`, `1.4.10`, `1.4.12`), and faux semantics (`1.3.1` and `2.4.3`), which require runtime probes or a human assistive-technology pass to decide.
* Passing assistive-technology calibration proves harness readiness rather than product conformance.
* Tier graduation (`riskClassification.tier` or `A11Y_TIER`) enforces core probes across every tier, keeps interaction, announcement, adaptive, and faux-semantics probes advisory at `basic`, ratchets them to blocking on new or changed surfaces at `standard` (default), and enforces blocking everywhere at `comprehensive`.

## The Pipeline

```mermaid
flowchart LR
  accTitle: Accessibility Review Pipeline
  accDescr: Review moves from setup through codebase profiling, scoped framework assessment in general-purpose subagents, finding verification, report generation, and summary computation.
  A["Setup"] --> B["Profile Codebase"]
  B --> C["Scoped Framework<br/>Assessments"]
  C --> D["Verify Findings"]
  D --> E["Generate Report"]
  E --> F["Compute Summary"]
```

| Step | Stage                        | What happens                                                                                  |
|------|------------------------------|-----------------------------------------------------------------------------------------------|
| 1    | Setup                        | Resolve review scope (`audit`, `diff`, `plan`), focus paths, and framework set                |
| 2    | Profile Codebase             | Determine which framework references apply unless a single target framework was supplied      |
| 3    | Scoped Framework Assessments | Dispatch `general-purpose` subagents scoped to one `references/frameworks/<id>.md` file each  |
| 4    | Verify Findings              | Verify `FAIL` and `PARTIAL` findings in `audit` and `diff` scopes (`plan` skips verification) |
| 5    | Generate Report              | Assemble the consolidated conformance report with the verbatim review CAUTION notice          |
| 6    | Compute Summary              | Print counts, assessed frameworks, report path, and any excluded frameworks with reasons      |

## Scoped Subagent Execution

`/accessibility mode=review` does not require a dedicated custom `.agent.md` subagent. When evaluating multiple frameworks, the skill dispatches standard `general-purpose` subagents, each scoped to a single file under `references/frameworks/` along with `references/workflows/framework-assessment.md` and `references/license-posture.md`.

This prevents bulk-loading the entire framework directory into a single context window. If a subagent response is incomplete or malformed, the workflow retries once and otherwise records that framework as excluded with the reason.

## Outputs

Reports are written under `.copilot-tracking/accessibility/{{YYYY-MM-DD}}/`:

* `accessibility-report-{{REPO}}-{{YYYYMMDD}}.md` for `audit` scope
* `accessibility-report-diff-{{REPO}}-{{YYYYMMDD}}.md` for `diff` scope
* `accessibility-plan-assessment-{{REPO}}-{{YYYYMMDD}}.md` for `plan` scope

Each report includes summary counts, assessed frameworks, severity groupings, method-adequacy boundaries, and any excluded frameworks with reasons.

## Cross-Planner Integration

Deterministic profiling signals can be shared with `/security` when both run in the same planning or review cycle. See [Cross-Planner Integration](../../getting-started/cross-planner-integration) for the full matrix.

## Related Files

| File type  | Location                                                                                                                                         |
|------------|--------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill      | [`/accessibility` reference](../../reference/skills/accessibility) (`plugins/trust-and-safety/skills/accessibility/SKILL.md`)                    |
| Workflows  | `plugins/trust-and-safety/skills/accessibility/references/workflows/reviewer-orchestration.md`, `coverage-matrix.md`, and `surface-inventory.md` |
| References | `plugins/trust-and-safety/skills/accessibility/references/`                                                                                      |
| Reports    | `.copilot-tracking/accessibility/`                                                                                                               |

## Next Steps

* [Accessibility Planner](accessibility-planner) for upstream framework selection and backlog handoff.
* [Accessibility Coverage Matrix](coverage-matrix) for criterion-by-surface-by-method coverage tracking and runtime probes.
* [Accessibility Planner Quickstart](../../getting-started/accessibility-planner) for a short guided walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
