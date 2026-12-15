---
title: Base workflow, builder, setup, code review, and canvases
description: Run the RPI lifecycle, build Copilot customizations with HVE Builder, set up HVE Core with HVE Setup, review code, and open the RPI Workflow, Session Log, and Code Review canvases.
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: how-to
keywords:
  - Copilot plugin
  - hve-base
  - rpi
  - hve-builder
  - hve-setup
  - code-review
---

Start with `/rpi` for a single phase (research, plan, challenge, critique, implement, review, refine, or walkthrough) or a full resumable RPI lifecycle, `/hve-builder` to author, review, or test an agent, instruction, or skill, `/hve-setup` to install or configure HVE Core, or `/code-review` to review a captured change. The plugin also ships the RPI Workflow, Session Log, and Code Review canvases.

## Install

Register the `microsoft/hve-core` marketplace once, then run:

```bash
copilot plugin install hve-base@hve-core
```

In VS Code, choose `hve-base` in the same marketplace. Pair with [`hve-delivery`](hve-delivery) for Git workflows, pull and merge requests, multi-platform backlogs, documentation, and language coding standards if useful; no companion install is required. If you already use [All](hve-core), it contains this topic.

See [RPI](../reference/skills/rpi/), [HVE Builder](../reference/skills/hve-core/hve-builder), or [Code Review](../reference/skills/coding-standards/code-review) for an entry point.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
