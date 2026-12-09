---
title: hve-builder
description: "Create, improve, refactor, replace, review, or validate instructions, agents, subagents, and skills for modern frontier models and GitHub Copilot App. Use for Copilot customization authoring, cleanup, workflow extensions, and fresh-context review."
sidebar_position: 7
author: Microsoft
ms.date: 2026-12-09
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
Create, improve, refactor, replace, review, or validate instructions, agents, subagents, and skills for modern frontier models and GitHub Copilot App. Use for Copilot customization authoring, cleanup, workflow extensions, and fresh-context review.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `hve-builder` whenever an instruction file, agent, subagent, or skill is being created, upgraded, refactored, replaced, reviewed, or validated for modern frontier models and GitHub Copilot App. Authoring applies the instruction-quality requirements catalog, targeted local validation, and fresh-context review against the review rubric.

By default, the parent dispatches the read-only [HVE Builder Reviewer](../../agents/hve-core/subagents/hve-builder-review) in fresh context against canonical disk files and `git diff`, explicitly selecting same-family `model`, `reasoning_effort`, and `context_tier`, then verifies each finding, applies accepted corrections in one batch, and runs targeted closure. Self-review is used only when subagent dispatch is unavailable or the edit is trivial.

Modes compose naturally and default to `create,improve,refactor` together. Refactoring preserves behavior outside intended improvements; replacing an architecture or retiring required behavior needs an approved boundary. `review` and `validate` alone remain strictly read-only.

Use `vally-tests` for conformance-test authoring, and `rpi-research` only for open-ended exploration or decision-critical research gaps.

## Example usage

Ask to add missing input-handling guidance and consolidate repeated rules in an existing skill. Without a mode argument, the skill can improve the current instructions, refactor duplication, and create a support reference only when needed. To request assessment without changes, use `mode=review,validate` or say "review and validate only; do not edit."

Ask to make `rpi-research` and `rpi-plan` use an internal design-document corpus. The skill reads both workflows, notes that each selects helpers whose name or description marks them for research or planning, and creates a skill that documents where the corpus lives, how to run its indexing script, and how to cite results.

When the corpus is large enough that indexing would crowd out the parent's context, it adds a research specialist subagent that runs the index in an isolated lane and returns cited evidence to `rpi-research`. It then runs local validation and, because the change adds a new dispatch surface, asks `HVE Builder Reviewer` for a fresh-context review of the candidate.

If the review finds a missing required handoff, the main agent verifies it, fixes it with related findings in one batch, reruns affected checks, and closes the finding IDs with a targeted re-review. It records the review against the delivered revision and stops when the requirements are met. Advisory wording suggestions do not trigger another loop, and repeated failures without an evidence-backed resolving action are reported rather than retried blindly.
