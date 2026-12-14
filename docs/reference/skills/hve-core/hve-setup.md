---
title: hve-setup
description: "Install, configure, upgrade, or validate HVE-Core in VS Code and Copilot CLI via marketplace plugins, team defaults, repository component copy, VS Code extension, or clone storage, with environment detection, gitignore, and MCP setup."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - hve-core
  - hve-setup
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                    |
|-------------|------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                    |
| Source      | `.github/plugins/base/skills/hve-core/hve-setup`                                         |
| Invocation  | Invoked directly as `/hve-setup`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Install, configure, upgrade, or validate HVE-Core in VS Code and Copilot CLI via marketplace plugins, team defaults, repository component copy, VS Code extension, or clone storage, with environment detection, gitignore, and MCP setup.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/hve-setup` when installing, upgrading, ejecting, or validating HVE Core in a workspace or user profile across VS Code, GitHub Copilot App, or Copilot CLI. Reach for `/setup-local-dev` instead only when testing unpublished local changes inside a checkout of the `microsoft/hve-core` repository itself.

## Example usage

Invoke `/hve-setup` in Copilot chat to detect your host environment, choose an installation route (marketplace plugin, team repository settings, component copy, VS Code extension, or clone storage), configure `.gitignore` and MCP servers, and validate the resulting installation:

```text
/hve-setup install hve-base and hve-delivery for this repository
```
