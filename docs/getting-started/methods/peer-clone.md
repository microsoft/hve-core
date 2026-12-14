---
title: Peer Directory Clone Installation
description: Clone HVE Core next to your project and load it via a live directory marketplace or as a plugin from source
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - peer directory
  - installation
  - github copilot
  - local development
  - directory marketplace
  - plugin from source
estimated_reading_time: 5
---

Peer Directory Clone keeps HVE Core in a sibling folder next to your project, and you connect that clone as a live directory marketplace (recommended for active edits and focused plugins) or install it in VS Code as a plugin from source. It is a simple setup for developers who use local VS Code without devcontainers.

## When to Use This Method

✅ **Use this when:**

* You are using local VS Code (no devcontainer)
* You are working solo on a project
* You want a copy of HVE Core on disk that you update or pin with Git
* You are developing or testing HVE Core itself

❌ **Consider alternatives when:**

* You use devcontainers → [Git-Ignored Folder](git-ignored) or [Mounted Directory](mounted)
* You use Codespaces → [GitHub Codespaces](codespaces)
* Your team needs version control → [Submodule](submodule)
* You maintain your organization's fork of HVE Core → [Multi-Root Workspace](multi-root)

## How It Works

HVE Core keeps its marketplace catalog at `.github/plugin/marketplace.json`, root `plugin.json` for All, and five focused plugin manifests under `.github/plugins/` (`base`, `delivery`, `planning`, `trust-and-safety`, and opt-in `experimentation`).

Registering the clone as a live directory marketplace lets VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI load edits directly from disk without copying files. Alternatively, you can install the clone root (or a focused `.github/plugins/<topic>` folder) as a plugin from source in VS Code.

```text
projects/
├── my-project/              # Your project, with no HVE Core settings
│
└── hve-core/                # Sibling clone (live directory marketplace or plugin from source)
    ├── plugin.json          # Root manifest (All)
    └── .github/
        ├── plugin/marketplace.json
        └── plugins/         # Focused plugin roots (base, delivery, planning, trust-and-safety, experimentation)
```

A project can also list customization folders in `.github/copilot/settings.json`, but only folders inside the project checkout. A sibling folder such as `../hve-core` is outside the checkout and cannot be listed there, so this method installs it as a plugin.

> [!NOTE]
> If an earlier setup added `chat.agentFilesLocations`, `chat.instructionsFilesLocations`, or `chat.agentSkillsLocations` entries for HVE Core to `.vscode/settings.json`, remove them. Copilot does not need them. Switch to the Copilot harness and confirm HVE Core loads there before you remove them, as [Use One Route at a Time](../install#use-one-route-at-a-time) describes.

## Quick Start

To use HVE Core without keeping a clone, install the `hve-core` plugin as described in [Install the Plugin](../install#install-the-plugin). For guided installation-method selection, MCP configuration, or copying HVE Core into your project, invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code). Use the manual steps below to install from a peer clone.

## Manual Setup

### Step 1: Clone HVE Core

Open a terminal in your project's parent directory:

```bash
# Navigate to parent of your project
cd /path/to/projects

# Clone HVE Core as a sibling
git clone https://github.com/microsoft/hve-core.git
```

Your directory structure should now look like:

```text
projects/
├── my-project/
└── hve-core/
```

### Step 2: Connect the Clone to Copilot

Choose one connection route:

#### Option A: Live Directory Marketplace (Recommended)

A live directory marketplace loads All (`hve-core`) or individual focused plugins directly from your clone without copying files into `~/.copilot/installed-plugins/`:

* **If no published `hve-core` marketplace is registered**, run:

  ```bash
  copilot plugin marketplace add /path/to/projects/hve-core
  copilot plugin install hve-core@hve-core
  # Or install a focused plugin instead, such as hve-base@hve-core
  ```

* **If the published `hve-core` marketplace is already registered**, or when contributing to `hve-core`, run `/setup-local-dev` inside `../hve-core` or use `npm run plugin:local:install -- hve-base --scope repo --target /path/to/projects/my-project` to register under a collision-free `hve-core-local` alias. See [Live Directory Marketplace](cli-plugins#live-directory-marketplace) for all options and host caveats.

#### Option B: Install as a Plugin from Source in VS Code

Install the clone's root folder (which holds `plugin.json` for All) or `.github/plugins/<topic>` (for a focused plugin) from the VS Code UI:

1. Run **Chat: Open Customizations** from the Command Palette to open the Agent Customizations editor, and select **Plugins**.
2. Select the add (`+`) button next to **User**.
3. Enter the clone's local folder path, such as `/path/to/projects/hve-core`.

Running **Chat: Install Plugin from Source** from the Command Palette (`Ctrl+Shift+P`) does the same. Note that this route copies plugin files into `~/.copilot/installed-plugins/_direct/` rather than loading live edits from disk.

> [!IMPORTANT]
> Use one install route at a time. When the same content arrives through more than one route, for example this plugin and the HVE Core VS Code extension, Copilot lists agents more than once in the subagent list and does not remove the copies.

### Step 3: Validate Installation

1. Run **Developer: Reload Window** from the Command Palette so new chat sessions pick up the plugin.
2. Open Copilot Chat (`Ctrl+Alt+I`) with the Copilot harness, which is the VS Code default.
3. Type `/` and confirm skills such as `/hve-core:rpi` and `/hve-core:code-review` appear (or `/hve-base:rpi` for focused `hve-base`). VS Code prefixes a plugin's skills with the plugin name.

## Updating HVE Core

To get the latest version, pull in the clone:

```bash
cd ../hve-core
git pull
```

Then run **Developer: Reload Window** so new chat sessions pick up the change. If the change still does not show up, open the **Plugins** page in the Agent Customizations editor and select **Check for and Apply Updates** (the refresh icon), or run **Chat: Update Plugins**.

## Troubleshooting

### Skills Not Appearing

#### Check the clone

```bash
# From your project directory
ls ../hve-core/plugin.json
```

If the file is missing, verify:

1. HVE Core is cloned at the correct location
2. Your terminal is in your project directory

#### Check the plugin install

1. Open the Agent Customizations editor, select **Plugins**, and confirm `hve-core` is listed.
2. If it is missing, repeat Step 2 with the path of the folder that holds `plugin.json`.
3. Run **Developer: Reload Window** and start a new chat session.

### Doesn't Work in Devcontainer

Peer directory clone does not work in devcontainers because the container cannot access files outside the mounted workspace.

#### Solutions

* Use [Git-Ignored Folder](git-ignored) for self-contained installation
* Use [Mounted Directory](mounted) to share HVE Core across projects

## Limitations

| Aspect           | Status                                            |
|------------------|---------------------------------------------------|
| Devcontainers    | ❌  Not supported                                 |
| Codespaces       | ❌  Not supported                                 |
| Team sharing     | ⚠️  Each developer clones and installs separately |
| Project settings | ✅  None needed                                   |
| Version pinning  | ⚠️  Manual (use git checkout)                     |
| Setup complexity | ✅  Simple (clone, then install from source)      |
| Update process   | ✅  git pull, then reload the window              |

## Next Steps

* [Your First Workflow](../first-workflow): Try HVE Core with a real task
* [Multi-Root Workspace](multi-root): Open your organization's fork next to your project
* [Submodule](submodule): Add version control for teams

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
