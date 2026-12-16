---
title: "Stage 1: Setup"
description: Install and configure HVE Core tooling for your project with guided onboarding
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - ai-assisted project lifecycle
  - setup
  - installation
  - configuration
  - onboarding
estimated_reading_time: 6
---

## Overview

Setup is the entry point for every HVE Core engagement. This stage covers installing HVE Core, configuring your development environment, and recording repository conventions in durable project guidance. All roles begin here before advancing to Discovery.

## When You Enter This Stage

You enter Setup when starting a new project or joining an existing engagement that uses HVE Core tooling.

> [!NOTE]
> Prerequisites: VS Code with GitHub Copilot Chat enabled, or GitHub Copilot CLI installed. See [Getting Started](../../getting-started/install) for detailed installation instructions.

## Available Tools

| Tool          | Type        | How to Invoke                                                            | Purpose                                          |
|---------------|-------------|--------------------------------------------------------------------------|--------------------------------------------------|
| hve-setup     | Skill       | `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code) | Install, configure, adopt, and validate HVE Core |
| git-workflow  | Skill       | `/git-workflow mode=setup`                                               | Configure Git settings for the project           |
| writing-style | Instruction | Auto-activated on `**/*.md`                                              | Enforces voice and tone conventions              |
| markdown      | Instruction | Auto-activated on `**/*.md`                                              | Enforces Markdown formatting rules               |
| hve-builder   | Instruction | Auto-activated on AI artifacts                                           | Enforces authoring standards                     |

## Role-Specific Guidance

All roles pass through Setup as their first step. Engineers and new contributors spend the most time here configuring language-specific tooling. TPMs and Tech Leads typically complete Setup quickly and advance to [Stage 2: Discovery](discovery).

For role-specific onboarding paths, see the [Role Guides](../roles/).

## Starter Prompts

Install the [HVE Core plugin](../../getting-started/methods/cli-plugins), or choose another route in the [installation guide](../../getting-started/install).

To copy HVE Core into your repository, configure `.gitignore`, or set up MCP servers, invoke `/hve-setup`:

```text
/hve-setup Set up HVE Core for my Python microservices project. Configure
.copilot-tracking/ in .gitignore, add curated MCP servers if needed, and
verify skills appear in Copilot Chat.
```

```text
/git-workflow mode=setup
```

Record durable repository conventions in `.github/copilot-instructions.md` or
a scoped instruction file using `/hve-builder`:

```text
/hve-builder mode=create Add scoped Python test conventions: 4-space
indentation, type hints on public functions, and pytest for files under tests/.
```

## Stage Outputs and Next Stage

Setup produces a configured development environment with HVE Core plugins or repository copies installed and repository conventions recorded in project guidance. Transition to [Stage 2: Discovery](discovery) when installation is complete.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
