---
title: MVE Tracking Artifact Conventions
description: Session directory layout, canonical filenames, experiment-type field, and file hygiene for Minimum Viable Experiment tracking artifacts
---

# MVE Tracking Artifact Conventions

Use these conventions whenever creating or updating Minimum Viable Experiment (MVE) session artifacts.

## Session Directory

Store each experiment session under one tracking directory:

```text
.copilot-tracking/mve/{{YYYY-MM-DD}}/{{experiment-name}}/
```

`{{experiment-name}}` is a short kebab-case identifier derived from the problem statement.

## Artifact Names and Placement

| File                   | Holds                                                                                   |
|------------------------|-----------------------------------------------------------------------------------------|
| `context.md`           | Problem statement, customer and stakeholder context, business case, and experiment type |
| `hypotheses.md`        | Testable hypotheses with priority ranking and rationale                                 |
| `vetting.md`           | Vetting results and red flag assessment                                                 |
| `experiment-design.md` | Approach, scope, timeline, resources, success criteria                                  |
| `mve-plan.md`          | Consolidated MVE plan                                                                   |
| `outcome.md`           | Evidence bindings, execution status, hypothesis outcomes, and downstream decision       |
| `backlog-brief.md`     | Optional requirements bridge for backlog planning consumption                           |

Record the experiment type explicitly in `context.md` (for example `data feasibility`, `machine learning`, `architecture`, `LLM`, `performance`, `use case`, `UX`, `prototyping`, `hardware`, or `undetermined` when Phase 1 evidence does not yet support classification). Conditional loading of `references/ml/` at Phase 4 reads this recorded field rather than inferring from conversation prose.

## File Hygiene

* Use Markdown for all session artifacts.
* Include `<!-- markdownlint-disable-file -->` at the top of every Markdown file created under `.copilot-tracking/`.
* Update artifacts progressively as each phase proceeds rather than writing them once at the end.
* Retain pointers to canonical `rpi` and challenge artifacts at their canonical roots rather than copying them into the MVE folder.
