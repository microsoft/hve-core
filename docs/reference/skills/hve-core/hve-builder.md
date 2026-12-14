---
title: hve-builder
description: "Create, improve, refactor, replace, review, validate, or author Vally conformance tests for Copilot instructions, agents, subagents, and skills. Use for artifact authoring, frontmatter and plugin conventions, workflow extensions, fresh-context review, and conformance test scaffolding."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - hve-core
  - hve-builder
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                         |
|-------------|-------------------------------------------------------------------------------|
| Kind        | skill                                                                         |
| Source      | `.github/plugins/base/skills/hve-core/hve-builder`                            |
| Invocation  | Invoked directly as `/hve-builder`, or loaded on demand by referencing agents |
| Interactive | No                                                                            |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Create, improve, refactor, replace, review, validate, or author Vally conformance tests for Copilot instructions, agents, subagents, and skills. Use for artifact authoring, frontmatter and plugin conventions, workflow extensions, fresh-context review, and conformance test scaffolding.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `hve-builder` whenever an instruction file, agent, subagent, or skill is being created, upgraded, refactored, replaced, reviewed, or validated. Authoring applies the instruction-quality requirements catalog, targeted local validation, and fresh-context review against the review rubric.

By default, the parent dispatches a standard read-only fresh-context subagent against canonical disk files and `git diff`, explicitly selecting same-family `model`, `reasoning_effort`, and `context_tier`, then verifies each finding, applies accepted corrections in one batch, and runs targeted closure. Self-review is used only when subagent dispatch is unavailable.

Modes compose naturally and default to `create,improve,refactor` together. Refactoring preserves behavior outside intended improvements; replacing an architecture or retiring required behavior needs an approved boundary. `review` and `validate` alone remain strictly read-only.

Use `mode=conformance-tests` for Vally conformance-test authoring into explicit external or consumer target directories (in-repo `hve-core` eval-suite authoring is unavailable until the lean PR 4 Vally `>=0.23.0` rebuild). Invoke the `/rpi` skill's research phase only for open-ended exploration or decision-critical research gaps.

## Example usage

Ask to add missing input-handling guidance and consolidate repeated rules in an existing skill. Without a mode argument, the skill can improve the current instructions, refactor duplication, and create a support reference only when needed. To request assessment without changes, use `mode=review,validate` or say "review and validate only; do not edit."

Ask to make the `/rpi` skill's `research` and `plan` phases use an internal design-document corpus. The skill reads the workflow references, notes how each phase selects helpers whose name or description marks them for research or planning, and creates a skill that documents where the corpus lives, how to run its indexing script, and how to cite results.

When the corpus is large enough that indexing would crowd out the parent's context, it can dispatch a fresh-context subagent with the skill instructions rather than creating a dedicated `.agent.md` unless tool scoping or hidden-skill preloading is required. It then runs local validation and dispatches a read-only fresh-context review subagent against the candidate.

If the review finds a missing required handoff, the main agent verifies it, fixes it with related findings in one batch, reruns affected checks, and closes the finding IDs with a targeted re-review. It records the review against the delivered revision and stops when the requirements are met. Advisory wording suggestions do not trigger another loop, and repeated failures without an evidence-backed resolving action are reported rather than retried blindly.
