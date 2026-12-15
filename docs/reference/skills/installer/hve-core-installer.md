---
title: hve-core-installer
description: "Decision-driven HVE-Core installer for the Copilot harness: the plugin, a team default in repository settings, a full component copy into the repository, the VS Code extension, and clone-based storage, with environment detection, validation, and MCP setup"
sidebar_position: 1
author: Microsoft
ms.date: 2026-11-02
ms.topic: reference
keywords:
  - skill
  - installer
  - hve-core-installer
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                |
|-------------|--------------------------------------------------------------------------------------|
| Kind        | skill                                                                                |
| Source      | `.github/skills/installer/hve-core-installer`                                        |
| Invocation  | Invoked directly as `/hve-core-installer`, or loaded on demand by referencing agents |
| Interactive | No                                                                                   |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Decision-driven HVE-Core installer for the Copilot harness: the plugin, a team default in repository settings, a full component copy into the repository, the VS Code extension, and clone-based storage, with environment detection, validation, and MCP setup
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use this skill to choose, set up, and check an HVE-Core installation for the
Copilot agent harness. It offers five routes in order: the plugin (All
`hve-core` or any of the six focused plugins), a repository default in
`.github/copilot/settings.json`, copying every component into the repository,
the VS Code extension, and a clone. Clone-based methods suit customization,
shared version control, or controlled updates, and connect through a live
directory marketplace, a plugin installed from source, or folders declared in
`.github/copilot/settings.json`. Inside an `hve-core` contributor checkout,
the skill points contributors to the repository-only `/setup-local-dev` skill
for live cross-host plugin testing. Re-running can validate an existing setup
or offer an upgrade rather than assuming a new installation is needed. It
removes `chat.*Locations` entries from an earlier setup only after a Copilot
session shows HVE-Core.

Clone-based methods need Git and network access; Bash component scripts also
need `jq`. Detection begins with consent, and changes to
`.github/copilot/settings.json`, `.github/copilot/settings.local.json`,
`~/.copilot/settings.json`, `devcontainer.json`, or other settings require
explicit authorization. This is not permission to replace local customizations.

## Example usage

Ask: `/hve-core-installer Help a team using local VS Code select a clone-based
setup with controlled updates. Explain proposed changes before applying them.`
After initial consent, confirm the shell, environment, and team/update preferences.
The decision matrix should recommend the submodule method for that combination,
offer to connect it via `.github/copilot/settings.json`, a live directory
marketplace, or a plugin from source, and wait for the selected-method and
settings authorizations.

Success is verified artifact directories and configuration for the chosen method,
with actual paths and any reload action reported. Missing prerequisites or denied
authorization stop the relevant step; they are not a completed installation.

For the plugin route instead, expect the exact Agent Customizations editor steps
or `/plugin` commands to run yourself (choosing All `hve-core@hve-core` or
focused plugins such as `hve-base@hve-core`, not both), then a check that
`RPI Agent` and `/hve-core:rpi-research` (or `/hve-base:rpi-research`) appear
after a reload. Post-installation options and copying HVE-Core into the
repository remain separate choices; component collisions and upgrades require
their prescribed confirmations. Keep credentials private and never treat
rollback guidance as permission to delete an existing repository or customized
files.
