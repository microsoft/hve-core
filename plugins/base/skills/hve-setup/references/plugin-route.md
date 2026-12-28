---
title: Plugin, Team Default, Extension Routes & Rollback
description: Execution steps for Option 1 (Plugin), Option 2 (Team Default), Option 4 (VS Code Extension), earlier location settings cleanup, and error recovery/rollback in hve-setup.
---
<!-- markdownlint-disable-file -->

# Plugin, Team Default, and Extension Routes

Read only the section matching the user's selected route.

## Option 1: Plugin Route

The `microsoft/hve-core` marketplace offers **All** (`hve-core`) plus the core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`) and opt-in `hve-experimentation`. Choose **All or one or more core focused plugins**, never both, because combining All with a core focused plugin duplicates shared skills and makes bare slash-command names ambiguous. Opt-in `hve-experimentation` is excluded from All and can be installed alongside either All or core focused plugins.

Slash commands and editor controls require the user, so present these steps and wait for confirmation:

<!-- <plugin-install-steps> -->
```text
📦 Install the HVE-Core Plugin

In Copilot Chat with the Copilot harness, send these commands one at a time:
  /plugin marketplace add microsoft/hve-core
  /plugin install hve-core@hve-core

Or open the Agent Customizations editor, select Plugins, add the
microsoft/hve-core marketplace, and install hve-core (All) or any core
focused plugin (hve-base, hve-delivery, hve-planning, hve-trust-and-safety).
Opt-in hve-experimentation can be added alongside either All or core focused
plugins. Do not combine All with core focused plugins.

With Copilot CLI, run these commands in a terminal instead:
  copilot plugin marketplace add microsoft/hve-core
  copilot plugin install hve-core@hve-core
  # Optional opt-in experimental skills alongside All or focused plugins:
  # copilot plugin install hve-experimentation@hve-core
  # Or install core focused plugins instead of All, for example:
  # copilot plugin install hve-base@hve-core
VS Code discovers plugins that Copilot CLI installs.

Reply "done" when the plugin is installed.
```
<!-- </plugin-install-steps> -->

Run Copilot CLI commands only when the user explicitly asks you to. After confirmation, proceed to Phase 6.

**Updates:** Inventory active marketplace aliases and selected plugins across user and repository scopes before changing registrations. Refresh the catalog first, then update selected plugins: select **Check for and Apply Updates** on the **Plugins** page, run **Chat: Update Plugins**, or in Copilot CLI run `copilot plugin marketplace update hve-core` followed by `copilot plugin update <plugin>@hve-core`, then run **Developer: Reload Window**. Never run `copilot plugin marketplace remove --force` as a normal upgrade because it uninstalls every plugin from that marketplace. Require explicit confirmation and a tested restoration plan before replacing a marketplace registration.

## Option 2: Team Default Route

Commit `.github/copilot/settings.json` so the Copilot harness offers HVE-Core to everyone who opens the repository. Individual developers can disable optional plugins on the **Plugins** page, and enterprise-managed settings take precedence.

Obtain Checkpoint 3 authorization, then create `.github/copilot/settings.json` (or merge the `extraKnownMarketplaces` and `enabledPlugins` keys into an existing file without dropping other settings). Teams needing only focused topics can replace `"hve-core@hve-core": true` with one or more core focused plugins such as `"hve-base@hve-core": true` or `"hve-delivery@hve-core": true` without combining All and core focused plugins. Teams can add `"hve-experimentation@hve-core": true` alongside either All or core focused plugins when experimental skills are desired:

<!-- <team-default-settings> -->
```json
{
  "extraKnownMarketplaces": {
    "hve-core": {
      "source": {
        "source": "github",
        "repo": "microsoft/hve-core"
      }
    }
  },
  "enabledPlugins": {
    "hve-core@hve-core": true
  }
}
```
<!-- </team-default-settings> -->

The marketplace key must match `hve-core`. Report `"✅ Added the HVE-Core plugin default to .github/copilot/settings.json"`, remind the user to commit the file, and proceed to Phase 6.

## Option 4: VS Code Extension Route

The `ise-hve-essentials.hve-core` extension forwards agents and skills to Copilot sessions, but its instructions may not reach them and it does not carry canvases. Recommend Option 1 (Plugin) when instructions or canvases are needed.

### Step 1: Select VS Code Variant

<!-- <vscode-variant-prompt> -->
```text
Which VS Code variant are you using?

  [1] VS Code (stable)
  [2] VS Code Insiders

Your choice? (1/2)
```
<!-- </vscode-variant-prompt> -->

* `"1"`, `"code"`, `"stable"` → `code_cli="code"`
* `"2"`, `"insiders"`, `"code-insiders"` → `code_cli="code-insiders"`

### Step 2: Install and Validate

Display:

```text
📥 Installing HVE Core extension from marketplace...

Note: You may see a trust confirmation dialog if this is your first extension from this publisher.
```

Run `<code_cli> --install-extension ise-hve-essentials.hve-core`, then validate using the platform script with `code_cli`:

* PowerShell: [scripts/validate-extension.ps1](../scripts/validate-extension.ps1)
* Bash: [scripts/validate-extension.sh](../scripts/validate-extension.sh)

### Step 3: Success Report

<!-- <extension-success-report> -->
```text
✅ Extension Installation Complete!

The HVE Core extension has been installed from the VS Code Marketplace.

📦 Extension: ise-hve-essentials.hve-core
📌 Version: [detected version]
🔗 Marketplace: https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core

🧪 Available Skills:
• /rpi, /code-review, /hve-builder, and /git-workflow
• /backlog, /documentation, /architecture, /security, /design-thinking, and more!

ℹ️ VS Code forwards the extension's agents and skills to Copilot sessions.
   Its instructions may not reach Copilot sessions, and the extension does
   not carry canvases. Use the plugin when you need the instructions.

📋 Configuring optional settings...
```
<!-- </extension-success-report> -->

Proceed to Phase 6.

### Extension Error Recovery

<!-- <extension-error-recovery> -->
| Error Scenario            | User Message                                                                    | Recovery Action                             |
|---------------------------|---------------------------------------------------------------------------------|---------------------------------------------|
| Trust dialog declined     | "Installation was cancelled. You may have declined the publisher trust prompt." | Offer retry or the plugin route             |
| Network failure           | "Unable to connect to VS Code Marketplace. Check your network connection."      | Offer retry or CLI alternative              |
| Organization policy block | "Extension installation may be restricted by your organization's policies."     | Provide CLI command for manual installation |
| Unknown failure           | "Extension installation failed unexpectedly."                                   | Offer the plugin route as a fallback        |
<!-- </extension-error-recovery> -->

If unresolved, offer `"Would you like to install the HVE-Core plugin instead? (yes/no)"`.

## Earlier Location Settings Cleanup

Earlier versions added HVE-Core paths to editor-only `chat.agentFilesLocations`, `chat.instructionsFilesLocations`, `chat.agentSkillsLocations`, `chat.promptFilesLocations`, and `chat.hookFilesLocations` settings in `.vscode/settings.json`, `*.code-workspace`, or `.devcontainer/devcontainer.json` (`customizations.vscode.settings`).

Offer cleanup **only after** Phase 6 confirms both:

1. Chat sessions use the **Copilot** harness (not Local).
2. A Copilot session shows HVE-Core agents and skills.

If still on Local, explain how to select **Copilot** in **Session Target** on a new chat and report `"⏭️ Kept earlier location settings until a Copilot session shows HVE-Core"`.

For each file holding HVE-Core entries (`../hve-core`, `.hve-core`, `/workspaces/hve-core`, `lib/hve-core`):

1. Show the exact HVE-Core entries.
2. Obtain Checkpoint 3 authorization.
3. Remove only HVE-Core entries (delete the setting key only if empty; preserve unrelated entries).
4. Report `"✅ Removed earlier HVE-Core location settings from [file]"` or `"⏭️ Kept earlier location settings in [file]"`.
5. Ask the user to run **Developer: Reload Window** and re-confirm agents and skills.

## Error Recovery and Rollback

### Error Recovery

<!-- <error-recovery> -->
| Error                                  | Troubleshooting                                                                                                                                      |
|----------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| **Not in git repo**                    | Run from within a git workspace; verify `git --version`                                                                                              |
| **Clone failed**                       | Check network to github.com; verify git credentials and write permissions                                                                            |
| **Validation failed**                  | Repository may be incomplete; delete HVE-Core directory and re-run setup (requires Checkpoint 4 if automated)                                        |
| **Settings update failed**             | Verify `.github/copilot/settings.json` or `.github/copilot/settings.local.json` is valid JSON and check write permissions                            |
| **Declared folders not loading**       | Trust the workspace folder; declared folders load only in a trusted folder and must be literal paths inside the checkout                             |
| **Local directory plugin not loading** | Confirm the target repository folder is trusted in Copilot CLI for `settings.local.json`, verify with `copilot plugin list --json`, and reload hosts |
| **Agents listed twice**                | More than one route is installed (or All and a focused plugin are combined); keep one route and remove the others                                    |
| **Agents or skills missing**           | Confirm the chat uses the Copilot harness, run **Developer: Reload Window**, then start a new chat session                                           |
<!-- </error-recovery> -->

### Non-Destructive Rollback (Checkpoint 3 Only for Settings Edits)

| Route or Method            | Cleanup                                                                                                                                                                                  |
|----------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Plugin                     | Manage `hve-core` (or focused plugins) on the **Plugins** page of the Agent Customizations editor                                                                                        |
| Team default               | Remove `hve-core` entries from `extraKnownMarketplaces` and `enabledPlugins` in `.github/copilot/settings.json`                                                                          |
| Live directory marketplace | Remove the local marketplace alias and `*@<alias>` entries from `~/.copilot/settings.json` or `.github/copilot/settings.local.json` (or run `copilot plugin marketplace remove <alias>`) |
| Native adoption            | Delete `.hve-tracking.json` and any copied `.github/{agents,prompts,instructions,skills}/` content no longer needed                                                                      |
| Extension                  | VS Code → Extensions → HVE Core → Uninstall                                                                                                                                              |
| 3 (Mounted)                | Remove the mount from `devcontainer.json` and rebuild the container                                                                                                                      |
| 5 (Multi-Root)             | Delete `.code-workspace` file                                                                                                                                                            |

### Destructive Rollback (Requires Checkpoint 4)

| Method          | Cleanup                                                                                             | What is lost                                   |
|-----------------|-----------------------------------------------------------------------------------------------------|------------------------------------------------|
| 1 (Peer Clone)  | `rm -rf ../hve-core`                                                                                | The peer clone and any local customizations    |
| 2 (Git-Ignored) | `rm -rf .hve-core`                                                                                  | The in-repo clone and any local customizations |
| 4 (Codespaces)  | Remove `postCreateCommand` from `devcontainer.json`, rebuild the container, then delete `.hve-core` | The in-repo clone and any local customizations |
| 6 (Submodule)   | `git submodule deinit lib/hve-core && git rm lib/hve-core`                                          | The submodule working tree and its gitlink     |

Before any destructive rollback, verify the target is a directory matching the selected method, run `git status --porcelain` inside it, and present:

```text
🗑️ Rollback — Destructive

I will permanently delete:
• [absolute path of the target directory]

This includes [N] uncommitted change(s) in that directory, which cannot be recovered.

Non-destructive alternative: rename it instead, with
  mv [target] [target].bak

⚠️ Authorization Required: Do you authorize deleting [target]? (yes/no)
```

If declined: `"Rollback cancelled. Nothing was deleted."` Undo any clone connection entries in settings and run **Developer: Reload Window**.
