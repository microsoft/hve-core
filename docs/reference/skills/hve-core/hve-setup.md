---
title: hve-setup
description: "Install, configure, upgrade, or validate HVE-Core in VS Code and Copilot CLI (plugins, team defaults, repository copy, extension, clone, gitignore, MCP). Invoke only when the user clearly asks to install, configure, upgrade, eject, or validate HVE-Core; do not load for ordinary coding or unrelated workspace setup."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - hve-core
  - hve-setup
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                       |
|-------------|-----------------------------------------------------------------------------|
| Kind        | skill                                                                       |
| Source      | `.github/plugins/base/skills/hve-core/hve-setup`                            |
| Invocation  | Invoked directly as `/hve-setup`, or loaded on demand by referencing agents |
| Interactive | No                                                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Install, configure, upgrade, or validate HVE-Core in VS Code and Copilot CLI (plugins, team defaults, repository copy, extension, clone, gitignore, MCP). Invoke only when the user clearly asks to install, configure, upgrade, eject, or validate HVE-Core; do not load for ordinary coding or unrelated workspace setup.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/hve-setup` when installing, upgrading, ejecting, or validating HVE Core in a workspace or user profile across VS Code, GitHub Copilot App, or Copilot CLI. Reach for `/setup-local-dev` instead only when testing unpublished local changes inside a checkout of the `microsoft/hve-core` repository itself.

## Example usage

Invoke `/hve-setup` in Copilot chat to detect your host environment, choose an installation route (marketplace plugin, team repository settings, component copy, VS Code extension, or clone storage), configure `.gitignore` and MCP servers, and validate the resulting installation:

```text
/hve-setup install hve-base and hve-delivery for this repository
```
