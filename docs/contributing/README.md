---
title: Contributing AI Artifacts
description: Guides for contributing agents, instructions, and prompts to hve-core
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Contributing AI Artifacts"
pagination_label: Contributing AI Artifacts
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - contributing
  - agents
  - instructions
  - prompts
  - ai artifacts
estimated_reading_time: 2
---

Guidelines and standards for contributing AI artifacts to hve-core.

## Finding the Right Guide

Use this table to navigate to the appropriate guide based on what you want to contribute:

| I want to...                            | Start here                                                                                                      |
|-----------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| Report a bug or suggest an enhancement  | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#reporting-bugs)               |
| Submit a code change                    | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#your-first-code-contribution) |
| Improve general documentation           | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#improving-the-documentation)  |
| Choose local validation or reproduce CI | [Validation Commands](validation)                                                                               |
| Test local plugin changes live          | [Live Directory Marketplace](../getting-started/methods/cli-plugins#live-directory-marketplace)                 |
| Create or modify a hook                 | [Hooks](hooks.md)                                                                                               |
| Create or modify an agent               | [Custom Agents](custom-agents.md)                                                                               |
| Create or modify an instruction file    | [Instructions](instructions.md)                                                                                 |
| Contribute a slash command              | [Slash Commands](prompts.md)                                                                                    |
| Create or modify a skill                | [Skills](skills.md)                                                                                             |
| Understand shared AI artifact standards | [Common Standards](ai-artifacts-common.md)                                                                      |
| Learn about the release process         | [Release Process](release-process.md)                                                                           |
| Check CI and review requirements        | [Branch Protection](branch-protection.md)                                                                       |
| Wire up evals for an AI artifact in CI  | [Evals in CI](evals-ci.md)                                                                                      |
| See the project roadmap                 | [Roadmap](ROADMAP.md)                                                                                           |

## Contribution Guides

| Guide                                                                 | Description                                                                      |
|-----------------------------------------------------------------------|----------------------------------------------------------------------------------|
| [Common Standards](ai-artifacts-common.md)                            | Shared conventions, quality gates, and rejection criteria for all contributions  |
| [Accessibility Manual Validation](accessibility-manual-validation.md) | Public-safe, manual validation steps for the HVE Core docs accessibility bug set |
| [Custom Agents](custom-agents.md)                                     | How to create and submit new agent definitions                                   |
| [Instructions](instructions.md)                                       | How to create repository-specific coding guidelines                              |
| [Slash Commands](prompts.md)                                          | Why reusable slash commands are contributed as skills                            |
| [Skills](skills.md)                                                   | How to create skill packages with scripts and documentation                      |
| [Hooks](hooks.md)                                                     | How to implement hook manifests, scripts, and collection registration            |
| [Release Process](release-process.md)                                 | Extension channels, maturity levels, and publishing workflow                     |
| [Evals in CI](evals-ci.md)                                            | Auth contract, fork-PR policy, and how to add a new eval spec                    |
| [Validation Commands](validation)                                     | Local-safe defaults, named CI-owned lanes, prerequisites, and cleanup            |

## Before You Start

1. Read the [Common Standards](ai-artifacts-common.md) first - it defines quality gates that apply to all artifact types
2. Check existing artifacts in `plugins/` and `.github/` to avoid duplicating functionality
3. Review the [main Contributing Guide](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md) for general contribution process

## Quick Links

* [Plugins Directory](https://github.com/microsoft/hve-core/blob/main/plugins/) (distributable agents, instructions, skills, and extensions)
* [Repo-Only Agents Directory](https://github.com/microsoft/hve-core/blob/main/.github/agents/)
* [Repo-Only Instructions Directory](https://github.com/microsoft/hve-core/blob/main/.github/instructions/)
* [Repo-Only Skills Directory](https://github.com/microsoft/hve-core/blob/main/.github/skills/)

---

*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
