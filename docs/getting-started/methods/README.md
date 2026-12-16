---
title: Setup Methods
description: Guides for each way to install HVE Core and load it in the Copilot agent harness
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Setup Methods"
sidebar_position: 0
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - setup
  - installation
  - workspace
  - configuration
  - copilot plugin
estimated_reading_time: 3
---

HVE Core installs several ways. The Copilot Plugin is the starting point: choose All (`hve-core`) or any of four core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), plus optional opt-in `hve-experimentation` (which can coexist with either All or core focused plugins). Do not combine All with the four core focused plugins.

The other methods suit teams that pin a version, customize components, develop local plugins live from a clone, or work in containers. For MCP setup or a repository copy, invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code).

## Available Methods

| Method                             | Best For                                   | How Copilot Loads It                                                   | Complexity |
|------------------------------------|--------------------------------------------|------------------------------------------------------------------------|------------|
| [Copilot Plugin](cli-plugins)      | Most people, in VS Code or Copilot CLI     | Plugin (published marketplace or live directory marketplace)           | Low        |
| [VS Code Extension](extension)     | Marketplace installs with release channels | VS Code extension forwarding                                           | Low        |
| [Git Submodule](submodule)         | Pinned versions for a team                 | Repository settings, live directory marketplace, or plugin from source | Medium     |
| [Git-Ignored Clone](git-ignored)   | Local-only customization                   | Live directory marketplace, plugin from source, or repository settings | Low        |
| [Peer Clone](peer-clone)           | Side-by-side development and contribution  | Live directory marketplace or plugin from source                       | Medium     |
| [Multi-Root Workspace](multi-root) | Editing HVE Core next to your project      | Live directory marketplace or plugin from source                       | Medium     |
| [Mounted Workspace](mounted)       | Sharing one host copy with containers      | Repository settings                                                    | Medium     |
| [Codespaces](codespaces)           | Cloud-based development                    | Repository default or settings                                         | Low        |

To offer HVE Core to everyone who opens a repository without copying any files, commit the plugin defaults described in [Offer the Plugin to Your Team](../install#offer-the-plugin-to-your-team).

## Which Method Should You Choose?

Start with the **Copilot Plugin**. Move to a **Git Submodule** when your team needs a pinned, version-controlled copy, or copy HVE Core into your repository when it should own and customize the files. Use one method at a time: Copilot keeps copies that arrive by different routes, and each skill or subagent then appears more than once.

[Comparing Setup Methods](comparison) puts every method side by side. See the [Getting Started](../) guide for the recommended onboarding sequence.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
