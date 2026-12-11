---
title: Hve Core/Hve Builder
description: "Core authoring conventions for prompts, agents, subagents, instructions, and skills"
sidebar_position: 3
author: Microsoft
ms.date: 2026-11-24
ms.topic: reference
keywords:
  - instruction
  - hve-core
  - hve-core/hve-builder
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                       |
|-------------|---------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                 |
| Source      | `.github/plugins/base/instructions/hve-core/hve-builder.instructions.md`                    |
| Invocation  | Applied automatically to `**/*.prompt.md, **/*.agent.md, **/*.instructions.md, **/SKILL.md` |
| Interactive | No                                                                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Core authoring conventions for prompts, agents, subagents, instructions, and skills
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply these standards whenever prompts, agents, subagents, instruction files,
or skills are created or revised. Use them to choose the right artifact type,
load timing, delegation boundary, and validation evidence; route reusable
workflow behavior through `hve-builder` rather than duplicating it in wrappers.

## Example usage

When editing a skill or agent file in the repository:

```text
Refactor .github/plugins/sdlc/skills/coding-standards/python-foundational/SKILL.md so it focuses on high-signal Python invariants and removes stdlib basics.
```

With `hve-builder.instructions.md` applied automatically to `**/SKILL.md`, Copilot keeps the frontmatter portable, treats the `description` field as concise agent trigger instructions, avoids redundant boilerplate, and verifies the change with targeted skill and frontmatter checks.
