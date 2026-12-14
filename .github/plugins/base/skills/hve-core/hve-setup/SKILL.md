---
name: hve-setup
description: 'Install, configure, upgrade, or validate HVE-Core in VS Code and Copilot CLI (plugins, team defaults, repository copy, extension, clone, gitignore, MCP). Invoke only when the user clearly asks to install, configure, upgrade, eject, or validate HVE-Core; do not load for ordinary coding or unrelated workspace setup.'
license: MIT
user-invocable: true
compatibility: 'Requires VS Code or VS Code Insiders. Clone-based methods require git on PATH and network access. The Bash component scripts require jq.'
metadata:
  authors: "microsoft/hve-core"
  spec_version: "2.0"
  last_updated: "2026-12-14"
---

# HVE Setup

Decision-driven installer and validator for HVE-Core in the Copilot agent harness. Recommends the HVE-Core plugin first (**All** `hve-core` or the four core focused plugins `hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, plus opt-in `hve-experimentation` which can coexist with either), then a team default in `.github/copilot/settings.json`, then native repository adoption (copying components into `.github/`), with the VS Code extension and clone-based storage as alternatives.

## Strict Reference Non-Preload Rule

Read **ONLY** the reference file required for the user's chosen route and active phase. Never preload references for inactive routes:

| Route / active phase                               | Read ONLY this reference (on demand)                                           |
|----------------------------------------------------|--------------------------------------------------------------------------------|
| Option 1 (Plugin), 2 (Team Default), 4 (Extension) | [references/plugin-route.md](references/plugin-route.md)                       |
| Option 3 (Native adoption) or 5 (Clone), Phase 4   | [references/installation-methods.md](references/installation-methods.md)       |
| Option 3 (Native adoption) or Upgrade, Phase 7     | [references/component-installation.md](references/component-installation.md)   |
| All routes, Phase 6 (gitignore, MCP, final check)  | [references/post-installation-setup.md](references/post-installation-setup.md) |

## Role Definition & Phases

Operate as **Installer** (detect environment, guide route selection, execute authorized steps) then **Validator** (verify folders/settings and confirm HVE-Core agents and skills appear in Copilot Chat). Safe to re-run anytime to validate or upgrade.

| Phase | Name                                    | Purpose                                                                                 |
|-------|-----------------------------------------|-----------------------------------------------------------------------------------------|
| 1     | Environment Detection                   | Obtain consent and check for earlier HVE-Core installs                                  |
| 2     | Install Route Selection                 | Choose plugin, team default, native adoption, extension, or clone route                 |
| 3     | Environment Detection & Decision Matrix | Native adoption & clones only: detect environment and recommend where to keep the clone |
| 4     | Installation Methods                    | Clone HVE-Core and (for the clone route) connect the clone to Copilot                   |
| 5     | Validation                              | Verify the clone before use                                                             |
| 6     | Post-Installation Setup                 | Configure gitignore and MCP servers, reload window, and verify Copilot Chat             |
| 7     | Component Installation                  | Native adoption only: copy components into `.github/` and manage `.hve-tracking.json`   |

* **Plugin, team default, and extension:** Phase 1 → Phase 2 → Phase 6 → Complete
* **Native adoption:** Phase 1 → Phase 2 → Phase 3 → Phase 4 → Phase 5 → Phase 7 → Phase 6 → Complete (skip Phases 3–4 if using an existing clone)
* **Clone route:** Phase 1 → Phase 2 → Phase 3 → Phase 4 → Phase 5 → Phase 6 → Complete

> [!IMPORTANT]
> Install HVE-Core through **one route at a time**, and choose **either All (`hve-core`) or core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`)**, never both. Opt-in `hve-experimentation` is excluded from All and can coexist with either All or core focused plugins. Combining routes or mixing All with core focused plugins duplicates skills and makes slash-command names ambiguous.

## Phase 1: Environment Detection

### Checkpoint 1: Initial Consent

Present the following and await explicit consent:

```text
🚀 HVE-Core Setup

I'll help you install HVE-Core agents, instructions, and skills.

Available content:
• Consolidated domain skills (/rpi, /code-review, /hve-builder, /git-workflow, /backlog, /documentation, /architecture, /security, and more)
• Guard-isolated specialist subagents (evidence-collector, security-assessor, privacy-control-assessor, rai-governance-assessor, and more)
• Workflow, documentation, and governance instructions (8 distributable rules: markdown, writing style, backlog guardrails, tracking, builder, telemetry, and VEX)

I'll recommend an install route. If your route needs a clone, I'll ask 2-3 questions about your setup first.

Would you like to proceed?
```

If declined, respond: `"Installation cancelled. You can invoke this skill anytime to restart."`

### Existing Install Check

Upon consent, inspect for existing installs before Phase 2:

* `.hve-tracking.json` at workspace root → native adoption exists; offer Phase 7 upgrade mode.
* `.github/copilot/settings.json` or `.github/copilot/settings.local.json` referencing `hve-core@hve-core`, focused `*@hve-core`, `"source": "directory"`, or clone directories → active team default, directory marketplace, or declared clone.
* Ask whether an HVE-Core plugin or `ise-hve-essentials.hve-core` extension is installed.
* Note legacy `chat.*Locations` in `.vscode/settings.json`, `*.code-workspace`, or `.devcontainer/devcontainer.json`; defer cleanup until after Phase 6 confirms Copilot harness delivery (see [references/plugin-route.md](references/plugin-route.md#earlier-location-settings-cleanup)).

If a route is active, confirm whether to keep or replace it before installing another.

## Phase 2: Install Route Selection

Present Checkpoint 2 before any shell selection or environment detection (Options 1, 2, and 4 need neither):

### Checkpoint 2: Install Route Choice

<!-- <install-route-checkpoint> -->
```text
🚀 Choose How to Install HVE-Core

**Option 1: Plugin (Recommended)**
Install the HVE-Core plugin with two commands in Copilot Chat.
• 📦 All agents, skills, and instructions (or focused plugins)
• 🔄 Updates from the Plugins page

**Option 2: Team Default**
I add .github/copilot/settings.json so Copilot offers the plugin
to everyone who opens this repository.

**Option 3: Copy into This Repository**
I copy every HVE-Core agent, skill, and instruction into your
.github folders. Your repository owns the copies.

**Option 4: VS Code Extension**
Install from the VS Code Marketplace. Its agents and skills reach
Copilot sessions, but its instructions may not.

**Option 5: Clone**
Keep a pinned copy of HVE-Core in a folder you choose, then
connect it to Copilot.

Use one route at a time. Which would you prefer? (1-5)
```
<!-- </install-route-checkpoint> -->

Route handling:

* `"1"`, `"plugin"` → Read [references/plugin-route.md](references/plugin-route.md) (**Plugin Route**), then Phase 6.
* `"2"`, `"team"`, `"team default"` → Read [references/plugin-route.md](references/plugin-route.md) (**Team Default Route**), then Phase 6.
* `"3"`, `"copy"`, `"adopt"`, `"native"`, `"components"` → Shell Selection & Prerequisites below → Phase 3.
* `"4"`, `"extension"`, `"vsix"` → Read [references/plugin-route.md](references/plugin-route.md) (**VS Code Extension Route**), then Phase 6.
* `"5"`, `"clone"`, `"submodule"` → Shell Selection & Prerequisites below → Phase 3.
* Unclear → Ask for clarification.

### Shell Selection and Prerequisites (Options 3 and 5 Only)

1. Ask `"Which shell would you prefer? (powershell/bash)"` (default Windows → PowerShell, macOS/Linux → Bash).
2. Verify `git --version` (if missing, instruct user to install git or choose Option 1).
3. For Bash, verify `jq --version` (if missing, instruct user to install jq or choose PowerShell).
4. Run environment detection:
   * PowerShell: [scripts/detect-environment.ps1](scripts/detect-environment.ps1)
   * Bash: [scripts/detect-environment.sh](scripts/detect-environment.sh)

## Phase 3: Environment Detection & Decision Matrix (Options 3 and 5 Only)

For native adoption, ask first if the user already has an HVE-Core clone; if yes, use its path and jump to Phase 5.

If detection reports `IS_HVE_CORE_REPO=true`, explain that no standard install is needed inside `hve-core` itself (VS Code already discovers `.github/` and `.github/plugins/` via `.vscode/settings.json`), and recommend `/setup-local-dev` (or `npm run plugin:local:install -- <plugin>`) for local focused plugin testing.

Otherwise ask:

1. **Environment** (confirm detected `[DETECTED_ENV_TYPE]`): `A` Local VS Code, `B` Local devcontainer, `C` GitHub Codespaces only, `D` Both local devcontainer and Codespaces.
2. **Team or Solo:** `solo` or `team`.
3. **Update Preference** (only if multiple methods match): `auto` or `controlled`.

### Decision Matrix

For native adoption, skip the Plugin row and ignore the last column:

<!-- <decision-matrix> -->
| Environment             | Team | Updates    | **Recommended Method**                 | Copilot Uses It Through                                                            |
|-------------------------|------|------------|----------------------------------------|------------------------------------------------------------------------------------|
| Any (simplest)          | Any  | -          | **Plugin** (Option 1, no clone needed) | The plugin (All or focused plugins)                                                |
| Local (no container)    | Solo | -          | **Method 1: Peer Clone**               | Live directory marketplace (recommended) or plugin from source                     |
| Local (no container)    | Team | Controlled | **Method 6: Submodule**                | `.github/copilot/settings.json`, live directory marketplace, or plugin from source |
| Local devcontainer      | Solo | Auto       | **Method 2: Git-Ignored**              | Live directory marketplace, plugin from source, or `.github/copilot/settings.json` |
| Local devcontainer      | Team | Controlled | **Method 6: Submodule**                | `.github/copilot/settings.json`, live directory marketplace, or plugin from source |
| Codespaces only         | Solo | Auto       | **Method 4: Codespaces**               | `.github/copilot/settings.json` (or Team Default Option 2 if no pin needed)        |
| Codespaces only         | Team | Controlled | **Method 6: Submodule**                | `.github/copilot/settings.json`, live directory marketplace, or plugin from source |
| Both local + Codespaces | Any  | Any        | **Method 5: Multi-Root Workspace**     | Live directory marketplace (recommended) or plugin from source                     |
<!-- </decision-matrix> -->

Present the matched recommendation with rationale and ask whether to proceed or review alternatives.

## Phase 4: Installation Methods

Read [references/installation-methods.md](references/installation-methods.md) and execute the selected clone method. For native adoption, leave the clone unconnected to Copilot. Stop with an error if the reference is unavailable.

## Phase 5: Validation (Validator Persona)

Run validation with the method base path (`1` → `../hve-core`, `2/3/4` → `.hve-core`, `5` → workspace path, `6` → `lib/hve-core`; existing clone → path with method `1`):

* PowerShell: [scripts/validate-installation.ps1](scripts/validate-installation.ps1)
* Bash: [scripts/validate-installation.sh](scripts/validate-installation.sh)

For native adoption, report `"✅ HVE-Core source ready at [path]"` and proceed to Phase 7. For the clone route, confirm the clone connection, report completion, and proceed to Phase 6.

## Phase 6: Post-Installation Setup

Read [references/post-installation-setup.md](references/post-installation-setup.md) and complete gitignore, optional MCP configuration, final Copilot Chat verification, and (if applicable) earlier location settings cleanup. Stop with an error if unavailable.

## Phase 7: Component Installation and Upgrade

Native adoption and `.hve-tracking.json` upgrades only. Read [references/component-installation.md](references/component-installation.md) and follow every confirmation gate and upstream-origin check before writing to the target repository. Stop without writing if unavailable.

## Authorization Guardrails & Rollback

Never modify or delete files without explicit user authorization; respect denial at every checkpoint:

1. **Checkpoint 1 (Initial Consent):** before detection.
2. **Checkpoint 3 (File Change Authorization):** before editing `.github/copilot/settings.json`, `.github/copilot/settings.local.json`, `~/.copilot/settings.json`, `devcontainer.json`, `*.code-workspace`, or legacy `chat.*Locations`. Show exact changes and require explicit `"yes"`.
3. **Checkpoint 4 (Destructive Rollback Authorization):** before deleting any clone (`../hve-core`, `.hve-core`, `lib/hve-core`). Run `git status --porcelain` first, report uncommitted count, offer `mv <target> <target>.bak`, and require explicit `"yes"` (details in [references/plugin-route.md](references/plugin-route.md#error-recovery-and-rollback)). Never run destructive rollback unprompted.

## Progress Reporting & Success Criteria

Use consistent markers: in-progress lines end with `...` (`📂 Detecting environment...`, `🔍 Asking configuration questions...`, `📋 Recommending installation method...`, `📥 Installing HVE-Core...`, `🔍 Validating installation...`, `⚙️ Updating settings...`, `🛡️ Configuring gitignore...`, `📡 Configuring MCP servers...`); completion uses `✅`, `❌`, or `⏭️`.

Setup succeeds when one route is installed, every file edit was authorized, any clone passed validation, the user reloaded VS Code (**Developer: Reload Window**), and the route's agent and skill checks passed in Copilot Chat.
