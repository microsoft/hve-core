---
title: Installation Methods
description: Phase 4 installation methods for the hve-core installer, covering where to keep an HVE-Core clone and how Copilot uses it.
---
<!-- markdownlint-disable-file -->

## Phase 4: Installation Methods

A clone is a way to store and pin a copy of HVE-Core. Clone HVE-Core with the method selected through the decision matrix, then continue by route:

* Clone route: connect the clone to Copilot as described in [Connect the Clone to Copilot](#connect-the-clone-to-copilot).
* Native adoption: stop after cloning. The clone is only the source that Phase 7 copies from. Leave it unconnected, because connecting it as well would deliver the same content through two routes.

For detailed documentation, see the [installation methods documentation](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/).

### Method Configuration

| Method         | Documentation                                                                                                 | Target Location                   | Inside the Checkout | Copilot Uses It Through                                                               | Best For                                        |
|----------------|---------------------------------------------------------------------------------------------------------------|-----------------------------------|---------------------|---------------------------------------------------------------------------------------|-------------------------------------------------|
| 1. Peer Clone  | [peer-clone.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/peer-clone.md)   | `../hve-core`                     | No                  | Live directory marketplace (recommended) or plugin from source                        | Local VS Code, solo developers                  |
| 2. Git-Ignored | [git-ignored.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/git-ignored.md) | `.hve-core/`                      | Yes                 | Live directory marketplace, plugin from source, or settings file                      | Devcontainer, isolation                         |
| 3. Mounted*    | [mounted.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/mounted.md)         | `.hve-core/` (host clone mounted) | Yes                 | Settings file, live directory marketplace, or plugin from source with a Plugins check | Devcontainers sharing one host clone            |
| 4. Codespaces  | [codespaces.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/codespaces.md)   | `.hve-core/`                      | Yes                 | Settings file                                                                         | Codespaces with a pinned or customized copy     |
| 5. Multi-Root  | [multi-root.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/multi-root.md)   | Per workspace file                | No                  | Live directory marketplace (recommended) or plugin from source                        | Local VS Code, HVE-Core open beside the project |
| 6. Submodule   | [submodule.md](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/submodule.md)     | `lib/hve-core`                    | Yes                 | Settings file, live directory marketplace, or plugin from source                      | Team version control                            |

*Method 3 (Mounted) is for advanced scenarios where host already has hve-core cloned. Most devcontainer users should use Method 2.

### Common Clone Operation

Generate a script for the user's shell (PowerShell or Bash) that:

1. Determines workspace root via `git rev-parse --show-toplevel`
2. Calculates target path based on method from table
3. Checks if target already exists
4. Clones if missing: `git clone https://github.com/microsoft/hve-core.git <target>`
5. Reports success with ✅ or skip with ⏭️

<!-- <clone-reference-powershell> -->
```powershell
$ErrorActionPreference = 'Stop'
$hveCoreDir = "<METHOD_TARGET_PATH>"  # Replace per method

if (-not (Test-Path $hveCoreDir)) {
    git clone https://github.com/microsoft/hve-core.git $hveCoreDir
    Write-Host "✅ Cloned HVE-Core to $hveCoreDir"
} else {
    Write-Host "⏭️ HVE-Core already exists at $hveCoreDir"
}
```
<!-- </clone-reference-powershell> -->

For Bash: Use `set -euo pipefail`, `test -d` for existence checks, and `echo` for output.

### Connect the Clone to Copilot

Use one connection per clone. Choose the connection that matches how the user works with the clone:

* **Live directory marketplace (recommended for clones)**: loads All (`hve-core`) or individual focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, or opt-in `hve-experimentation`) live from the clone across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without copying files.
* **Plugin from source**: installs a single plugin directory through VS Code's Agent Customizations editor (copies files into `~/.copilot/installed-plugins/_direct/` rather than live-reloading edits).
* **Declared folders in `.github/copilot/settings.json`**: available only for a clone inside the project's checkout (Methods 2, 3, 4, and 6).

Never use more than one connection for the same clone, and do not combine any clone connection with the published marketplace plugin or the VS Code extension.

#### Register the Clone as a Live Directory Marketplace

A directory-source marketplace points Copilot directly at the clone's `.github/plugin/marketplace.json` catalog without copying files into `~/.copilot/installed-plugins/` and without modifying the clone's manifests.

* **When no published `hve-core` marketplace is registered**, present these Copilot CLI commands (run them only if the user asks):

<!-- <directory-marketplace-cli-steps> -->
```text
🔌 Register Your HVE-Core Clone as a Live Directory Marketplace

Run these commands in a terminal:
  copilot plugin marketplace add [clone path]
  copilot plugin install hve-core@hve-core
  # Or install one or more core focused plugins instead (do not combine with hve-core):
  # copilot plugin install hve-base@hve-core
  # Optional opt-in experimental skills can coexist with either All or core focused plugins:
  # copilot plugin install hve-experimentation@hve-core

VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI all load
edits live from [clone path].

Reply "done" when the plugin is enabled.
```
<!-- </directory-marketplace-cli-steps> -->

* **When the published `hve-core` marketplace is already registered**, or when scoping activation to a single repository, register the clone under a collision-free alias such as `hve-core-local` in `~/.copilot/settings.json` (user scope) or gitignored `.github/copilot/settings.local.json` (repository scope). Get approval under Checkpoint 3 before writing either file, and merge only the two keys while preserving unrelated settings:

<!-- <directory-marketplace-settings> -->
```json
{
  "extraKnownMarketplaces": {
    "hve-core-local": {
      "source": {
        "source": "directory",
        "path": "<CLONE_PATH>"
      }
    }
  },
  "enabledPlugins": {
    "hve-core@hve-core-local": true
  }
}
```
<!-- </directory-marketplace-settings> -->

Replace `"hve-core@hve-core-local": true` with one or more core focused plugins (for example, `"hve-base@hve-core-local": true`) when the user does not need All. Never combine `hve-core` with core focused plugins under the same alias. Opt-in `hve-experimentation` can coexist with either All or core focused plugins. If the user is working directly inside an `hve-core` contributor checkout, recommend the repository-only `/setup-local-dev` skill (or `npm run plugin:local:install -- <plugin>`) instead of hand-editing settings.

Before applying a live directory marketplace, tell the user these rules and current host caveats:

* Keep `.github/copilot/settings.local.json` gitignored for personal local overrides. Commit `.github/copilot/settings.json` only when every teammate has the clone at the same relative path (for example, a submodule at `lib/hve-core`).
* Copilot CLI reads `.github/copilot/settings.local.json` only after the repository folder is trusted in Copilot CLI.
* Some GitHub Copilot App builds omit live directory-marketplace plugins from **Customize → Plugins → Installed** even though their agents, skills, and extensions load live in sessions. Verify with `copilot plugin list --json` or a new session.
* Current Copilot CLI builds do not surface `.instructions.md` files from plugin `rules`, whereas VS Code's plugin loader does. Validate path-specific instructions in VS Code.

#### Install the Clone as a Plugin from Source

Installing from source works wherever the VS Code host can read the folder and loads a single plugin manifest: use the clone's root folder (which holds `plugin.json`) for All, or `.github/plugins/<topic>` for a single focused plugin. This route copies plugin files into `~/.copilot/installed-plugins/_direct/` instead of loading edits live, and Copilot CLI has deprecated direct local-path installs, so prefer a live directory marketplace when you edit the clone or want to switch focused plugins. How this route behaves inside a dev container or codespace is not confirmed, so there the user must check that `hve-core` appears on the **Plugins** page before relying on it.

Editor controls and Command Palette commands need the user, so present these steps with the resolved clone path and wait for confirmation:

<!-- <plugin-from-source-steps> -->
```text
🔌 Install Your HVE-Core Clone as a Plugin from Source

1. Open the Agent Customizations editor and select Plugins.
2. Select the add (+) button next to User or Workspace.
3. Enter the clone's root folder (for All) or .github/plugins/<topic>
   (for a focused plugin): [clone path]

Or run "Chat: Install Plugin from Source" from the Command Palette
and enter the same folder.

In a dev container or codespace, check that hve-core appears on the
Plugins page before you rely on it.

Reply "done" when the plugin is installed.
```
<!-- </plugin-from-source-steps> -->

#### Declare the Clone in `.github/copilot/settings.json`

Use this only for a clone inside the project's checkout: Methods 2, 3, and 4 (`.hve-core`) or Method 6 (`lib/hve-core`). Get approval under Checkpoint 3, then create `.github/copilot/settings.json` with the content below, or merge the keys into the existing file. Replace `<PREFIX>` with the clone's path relative to the checkout root. Focused topics live under `<PREFIX>/.github/plugins/<topic>/` (the example below selects `base`, which provides `/rpi`, `/code-review`, `/hve-builder`, and `/hve-setup` via skills and instructions. Topics that also ship guard-isolated subagents (`delivery`, `planning`, and `trust-and-safety`) add `"agentDirectories": ["<PREFIX>/.github/plugins/<topic>/agents"]`). The traditional `<PREFIX>/.github/{agents,skills,instructions}` trees no longer contain every workflow, so recommend a live directory marketplace or root plugin route when the user wants All.

<!-- <settings-directories> -->
```json
{
  "skillDirectories": ["<PREFIX>/.github/plugins/base/skills"],
  "instructionDirectories": ["<PREFIX>/.github/plugins/base/instructions"]
}
```
<!-- </settings-directories> -->

Before writing, tell the user what this declaration does and does not cover:

* Paths must be literal folders inside the checkout. Absolute paths, `~`, environment variables, globs, and paths that leave the checkout are rejected.
* The folders load only when the workspace folder is trusted.
* Copilot finds agents and skills nested by package under each declared folder, and inlines instructions that have no `applyTo`.
* Whether path-specific instructions (those with `applyTo`) load from these folders is not confirmed yet. Every HVE-Core instruction declares `applyTo`, so when the user needs the instructions, recommend a plugin route instead: a live directory marketplace or plugin from source on a local machine, or the HVE-Core plugin or team default in a dev container or codespace.
* A sibling folder such as `../hve-core` or a folder in the home directory is outside the checkout and cannot be declared. Connect it as a live directory marketplace or plugin from source instead.
* The same file can also hold the plugin keys from the team default route. Do not enable the HVE-Core plugin there while the clone's folders are declared, because the agents would then arrive through two routes.
* Commit the file only when everyone who opens the repository gets the same folder. A submodule qualifies, and so does a `.hve-core` folder that committed devcontainer configuration mounts or clones (Methods 3 and 4). A git-ignored clone made by hand (Method 2) does not.

### Method-Specific Instructions

#### Method 1: Peer Clone

Clone to parent directory: `Split-Path $workspaceRoot -Parent | Join-Path -ChildPath "hve-core"`

The peer clone is outside the project's checkout. For the clone route, register it as a live directory marketplace (recommended for live edits and focused plugins) or install it as a plugin from source.

#### Method 2: Git-Ignored

Additional steps before cloning:

1. Create `.hve-core/` directory
2. Add `.hve-core/` to `.gitignore` (create if missing)
3. Clone into `.hve-core/`

For the clone route, register `.hve-core` as a live directory marketplace (keep personal `.github/copilot/settings.local.json` gitignored) or install it as a plugin from source. When the user prefers declared folders, list `<PREFIX>/.github/plugins/<topic>/...` with `<PREFIX>` set to `.hve-core` and keep that declaration out of commits, because other checkouts do not have the git-ignored folder.

#### Method 3: Mounted Directory

Method 3 shares one HVE-Core clone on the host across several devcontainer projects. Each project mounts the clone into a git-ignored `.hve-core/` folder inside its workspace folder. It needs host-side setup and a container rebuild, and it does not work in Codespaces, which has no access to the host file system.

**Step 1:** Display pre-rebuild instructions:

```text
📋 Pre-Rebuild Setup Required

Clone hve-core on your HOST machine (not in container):
  cd <parent-of-your-project>
  git clone https://github.com/microsoft/hve-core.git
```

**Step 2:** After approval under Checkpoint 3, add the mount to devcontainer.json. It mounts the host clone at `.hve-core` inside the container's workspace folder:

<!-- <method-3-devcontainer-mount> -->
```jsonc
{
  "mounts": [
    "source=${localWorkspaceFolder}/../hve-core,target=${containerWorkspaceFolder}/.hve-core,type=bind,readonly=true,consistency=cached"
  ]
}
```
<!-- </method-3-devcontainer-mount> -->

The object form is an alternative:

<!-- <method-3-devcontainer-mount-object> -->
```jsonc
{
  "mounts": [
    {
      "type": "bind",
      "source": "${localWorkspaceFolder}/../hve-core",
      "target": "${containerWorkspaceFolder}/.hve-core"
    }
  ]
}
```
<!-- </method-3-devcontainer-mount-object> -->

**Step 3:** Add `.hve-core/` to `.gitignore` (create if missing) so Git does not pick up the mounted copy:

```text
# Shared HVE Core mount (local only)
.hve-core/
```

**Step 4:** Have the user run **Dev Containers: Rebuild Container**, then validate that the mount exists at `.hve-core` in the project folder.

**Step 5:** Treat `.hve-core` as a pre-existing source. Before Phase 7 collision detection or component copy, apply the upstream-source verification in [component-installation.md](component-installation.md) to `.hve-core`. A missing or unexpected `origin` warns and requires confirmation without automatically rejecting an intentional fork or local clone.

**Step 6:** For the clone route, declare the mounted topic folders (for example, `.hve-core/.github/plugins/base/skills` and `.hve-core/.github/plugins/base/instructions`, plus `agentDirectories` for `delivery`, `planning`, or `security` if selected) in `.github/copilot/settings.json`, following Declare the Clone in `.github/copilot/settings.json` above with `<PREFIX>` set to `.hve-core`, and tell the user its limits.

Registering `.hve-core` as a live directory marketplace or installing the mount as a plugin from source (with a path such as `/workspaces/my-project/.hve-core`) is an alternative when the user confirms discovery inside the container (via `copilot plugin list --json` or the **Plugins** page). When the user takes that alternative, skip the declared folder entries.

#### Method 4: postCreateCommand (Codespaces)

When the user needs no pinned or customized copy, recommend the Team Default Route from Phase 2 instead. That route puts the plugin keys in `.github/copilot/settings.json` and needs no clone. Copilot then offers HVE-Core to everyone who opens the repository in a codespace.

For a pinned or customized copy, clone HVE-Core into `.hve-core/` inside the repository folder. There the copy persists under `/workspaces` and sits inside the checkout, where the settings file can declare it.

**Step 1:** Add `.hve-core/` to `.gitignore` (create if missing):

```text
# HVE Core clone (created by postCreateCommand)
.hve-core/
```

**Step 2:** After approval under Checkpoint 3, add the clone command to devcontainer.json:

<!-- <method-4-devcontainer> -->
```jsonc
{
  "postCreateCommand": "[ -d .hve-core ] || git clone --depth 1 https://github.com/microsoft/hve-core.git .hve-core"
}
```
<!-- </method-4-devcontainer> -->

To pin a version, add `--branch <release-tag>` to the clone command. To refresh the clone each time the codespace starts, also add a `postStartCommand` of `cd .hve-core && git pull --ff-only 2>/dev/null || true`.

**Step 3:** For the clone route, declare the cloned topic folders (for example, `.hve-core/.github/plugins/base/skills` and `.hve-core/.github/plugins/base/instructions`, plus `agentDirectories` for `delivery`, `planning`, or `security` if selected) in `.github/copilot/settings.json`, following Declare the Clone in `.github/copilot/settings.json` above with `<PREFIX>` set to `.hve-core`, and tell the user its limits. When the file holds the HVE-Core plugin keys from the team default, remove them so HVE-Core arrives through one route.

**Step 4:** Remind the user to commit `.gitignore`, `devcontainer.json`, and the settings file, then create a new codespace or run **Codespaces: Rebuild Container** in an existing one.

#### Method 5: Multi-Root Workspace

After approval under Checkpoint 3, create `hve-core.code-workspace` file with folders array pointing to both project and HVE-Core.

> [!IMPORTANT]
> The dev container spec has no `workspaceFile` property. Codespaces and devcontainers always open in single-folder mode. The user must manually open the `.code-workspace` file after the container starts (`File > Open Workspace from File...` or `code <path>.code-workspace`). For Codespaces, Method 4 is usually more convenient because it does not require a workspace switch.

Local VS Code: use a relative clone path from the workspace file's directory.

<!-- <method-5-workspace-local> -->
```json
{
  "folders": [
    { "name": "My Project", "path": "." },
    { "path": "../hve-core" }
  ]
}
```
<!-- </method-5-workspace-local> -->

User opens the `.code-workspace` file instead of the folder. The HVE-Core folder is outside the project's checkout, so for the clone route, register it as a live directory marketplace (recommended for live fork edits and focused plugins) or install it as a plugin from source.

Resolve the HVE-Core folder's actual clone path from the workspace file and treat it as a pre-existing source. Before Phase 7 collision detection or component copy, apply the upstream-source verification in [component-installation.md](component-installation.md). A missing or unexpected `origin` warns and requires confirmation; it does not automatically reject an intentional fork or local clone.

#### Method 6: Submodule

Use git submodule commands instead of clone:

```bash
git submodule add https://github.com/microsoft/hve-core.git lib/hve-core
git submodule update --init --recursive
git add .gitmodules lib/hve-core
git commit -m "Add HVE-Core as submodule"
```

Team members run `git submodule update --init --recursive` after cloning.

Optional devcontainer.json for auto-initialization:

<!-- <method-6-devcontainer> -->
```jsonc
{
  "onCreateCommand": "git submodule update --init --recursive",
  "updateContentCommand": "git submodule update --remote lib/hve-core || true"
}
```
<!-- </method-6-devcontainer> -->

For the clone route, pick one connection for the whole team:

* Declare the submodule's topic folders in `.github/copilot/settings.json` with the prefix `lib/hve-core` and commit the file. Everyone who initializes the submodule and opens the repository in a trusted folder then gets the agents and skills for those topics. Path-specific instructions from declared folders are not confirmed.
* Or register `lib/hve-core` as a live directory marketplace (via `copilot plugin marketplace add ./lib/hve-core` or committed `extraKnownMarketplaces` with `"source": "directory"` and `"path": "./lib/hve-core"`).
* Or leave the settings file out and have each person install `lib/hve-core` as a plugin from source in VS Code.
