---
title: HVE Builder Reviewer
description: "Default fresh-context reviewer for instructions, agents, subagents, and skills. Reads canonical disk artifacts and git diff against the hve-builder requirements catalog and review rubric, returning severity-graded suggestions for the calling parent to verify and apply."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - agent
  - hve-core
  - hve-builder-review
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                        |
|-------------|------------------------------------------------------------------------------|
| Kind        | agent                                                                        |
| Source      | `.github/plugins/base/agents/hve-core/subagents/hve-builder-review.agent.md` |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly)     |
| Interactive | No                                                                           |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Default fresh-context reviewer for instructions, agents, subagents, and skills. Reads canonical disk artifacts and git diff against the hve-builder requirements catalog and review rubric, returning severity-graded suggestions for the calling parent to verify and apply.
<!-- END AUTO-GENERATED: overview -->

## When to use it

`HVE Builder Reviewer` is the default fresh-context reviewer dispatched by [hve-builder](../../../skills/hve-core/hve-builder) during its review pass so an authoring agent does not grade its own work in the same context. The parent dispatches it with explicit same-family `model`, `reasoning_effort`, and `context_tier` settings matched to review complexity (falling back to inline self-review only when subagent dispatch is unavailable or for trivial edits).

The reviewer reads the canonical candidate files on disk and `git diff` against the supplied requirements catalog, review rubric, and repository instructions, then returns severity-graded findings with the smallest resolving change for each plus an advisory `Pass`, `Revise`, or `Blocked` verdict. It also handles targeted closure of named finding IDs after corrections.

Every finding is a suggestion. The calling parent reads each cited location, confirms or rejects the finding, applies required corrections itself, and records the review evidence. The reviewer writes no files, treats agent `tools:` configuration as opaque, and never messages the user directly.

## Example usage

A representative dispatch from an `hve-builder` run that just changed a skill's stage gates:

```text
Review .github/skills/example/example-skill/SKILL.md and its references/workflow.md
against the hve-builder requirements catalog and review rubric. Purpose: the skill
now requires local validation before its review stage. Baseline: the pre-edit copy
at the supplied path. Read-only; ignore tools: configuration. Return one complete
finding set.
```

The reviewer returns, for example, one High required finding that the new gate is stated in the SKILL.md flow but contradicted by an older sentence in the reference, with the section names and a one-line fix. The main agent reads both sections, confirms the contradiction, removes the stale sentence, and asks the reviewer to close that finding ID.
