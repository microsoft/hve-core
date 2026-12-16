---
title: Accessibility Reviewer
description: Orchestrator agent that profiles a codebase, assesses applicable accessibility skills, verifies findings, and generates a consolidated WCAG, ARIA APG, COGA, Section 508, and EN 301 549 conformance report
sidebar_position: 2
sidebar_label: Accessibility Reviewer
keywords:
  - accessibility reviewer
  - accessibility audit
  - WCAG 2.2
  - Section 508
  - conformance report
tags:
  - agents
  - accessibility
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
estimated_reading_time: 6
---

The Accessibility Reviewer is an orchestrator agent that audits a codebase against accessibility skills, verifies the findings, and produces a consolidated conformance report. It delegates to specialized subagents and supports audit, diff, and plan modes.

> A reviewer is only as useful as the findings it can defend. Every FAIL and PARTIAL finding passes through deep verification before it reaches the report.

## Purpose

* Profile the codebase to determine which accessibility skills apply.
* Assess applicable skills (WCAG 2.2, ARIA APG, COGA, Section 508, EN 301 549) and collect findings.
* Verify FAIL and PARTIAL findings through a deep verifier before reporting.
* Generate a consolidated report with summary counts and a severity breakdown.

## When to Use

| Scenario                                             | Recommended mode  |
|------------------------------------------------------|-------------------|
| Full review of an existing codebase                  | `audit` (default) |
| Review only the surfaces touched by a set of changes | `diff`            |
| Evaluate an accessibility plan document before build | `plan`            |

## Modes and Inputs

:::table{caption="Review modes and the inputs each mode accepts"}

| Mode    | Behavior                                                                      | Key inputs                           |
|---------|-------------------------------------------------------------------------------|--------------------------------------|
| `audit` | Profiles the full codebase, assesses applicable skills, and verifies findings | Optional path focus, skills override |
| `diff`  | Assesses only the changed files, then verifies findings                       | Changed files                        |
| `plan`  | Assesses a plan document and passes findings through without verification     | Plan document                        |

:::

Additional inputs accepted across modes include an optional path focus, a skills-list override, a target skill (which fast-paths past the profiler), and a prior scan report.

## The Pipeline

```mermaid
flowchart LR
  accTitle: Accessibility Review Pipeline
  accDescr: Review moves from setup through codebase profiling, applicable-skill assessment, finding verification, report generation, and summary computation.
  A["Setup"] --> B["Profile Codebase"]
  B --> C["Assess Applicable Skills"]
  C --> D["Verify Findings"]
  D --> E["Generate Report"]
  E --> F["Compute Summary"]
```

| Step | Stage                    | What happens                                                                                                             |
|------|--------------------------|--------------------------------------------------------------------------------------------------------------------------|
| 1    | Setup                    | Resolve mode, focus paths, and the skill set to assess                                                                   |
| 2    | Profile Codebase         | The Codebase Profiler determines which skills apply; a supplied target skill bypasses this step                          |
| 3    | Assess Applicable Skills | Each applicable skill produces findings; diff mode assesses only changed files, plan mode assesses the plan content      |
| 4    | Verify Findings          | Audit and diff modes run the Finding Deep Verifier per skill for FAIL and PARTIAL findings; plan mode skips verification |
| 5    | Generate Report          | The Report Generator produces the consolidated report from verified findings                                             |
| 6    | Compute Summary          | A completion summary displays counts, assessed skills, the report path, and any excluded skills with reasons             |

## Subagents

| Subagent                     | Responsibility                                                |
|------------------------------|---------------------------------------------------------------|
| Codebase Profiler            | Determines which accessibility skills apply to the codebase   |
| Accessibility Skill Assessor | Assesses a single skill and produces findings                 |
| Finding Deep Verifier        | Re-verifies FAIL and PARTIAL findings in audit and diff modes |
| Report Generator             | Produces the consolidated conformance report                  |

If a subagent response is incomplete or malformed, the orchestrator retries once and then excludes that skill, recording the reason.

## Outputs

The reviewer writes a consolidated report under `.copilot-tracking/accessibility/{{YYYY-MM-DD}}/`. Report filenames encode the review mode, repository slug, and date:

* `accessibility-report-{{REPO}}-{{YYYYMMDD}}.md` for audit mode
* `accessibility-report-diff-{{REPO}}-{{YYYYMMDD}}.md` for diff mode
* `accessibility-plan-assessment-{{REPO}}-{{YYYYMMDD}}.md` for plan mode

The report includes summary counts, the list of assessed skills, a severity breakdown, and any excluded skills with reasons.

## Cross-Planner Integration

The reviewer's deterministic signals can be shared with the Security Planner's profiler and vice versa when both run in the same session. See [Cross-Planner Integration](../../getting-started/cross-planner-integration.md) for the full matrix.

## Related Files

| File type  | Location                                                                                                                                                                              |
|------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill      | `plugins/trust-and-safety/skills/accessibility/SKILL.md`                                                                                                                              |
| Workflows  | `plugins/trust-and-safety/skills/accessibility/references/workflows/coverage-matrix.md` and `plugins/trust-and-safety/skills/accessibility/references/workflows/surface-inventory.md` |
| References | `plugins/trust-and-safety/skills/accessibility/references/`                                                                                                                           |
| Reports    | `.copilot-tracking/accessibility/`                                                                                                                                                    |

## Next Steps

* [Accessibility Planner](accessibility-planner) for upstream framework selection and backlog handoff.
* [Coverage matrix workflow](coverage-matrix) as a complementary runtime probe capability for accessibility coverage analysis.
* [Accessibility Planner Quickstart](../../getting-started/accessibility-planner) for a five-minute walkthrough.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
