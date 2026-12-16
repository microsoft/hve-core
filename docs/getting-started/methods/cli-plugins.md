---
title: Copilot Plugin
description: Install all HVE Core workflows or select focused plugins from the same Copilot marketplace
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - copilot plugin
  - agent plugins
  - copilot cli
  - plugins
  - installation
estimated_reading_time: 7
---

Use the [plugin selection table](../../plugins/hve-core#choose-a-plugin) to pick All (`hve-core`), any of the four core focused topics (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), or opt-in `hve-experimentation`. Both VS Code and Copilot CLI use the `microsoft/hve-core` marketplace.

## When to Use This Method

✅ **Use this when:**

* You want every HVE Core agent, skill, and instruction from one install
* You work in VS Code, in Copilot CLI, or in both
* You want canvases such as the [RPI Workflow canvas](../../rpi/rpi-workflow-canvas)
* You are comfortable with content that follows `main`

❌ **Consider alternatives when:**

* Your team needs a pinned version → [Git Submodule](submodule)
* Your repository should own and customize its copy → [Copy HVE Core Into Your Repository](../install#copy-hve-core-into-your-repository)
* You need attested release packages or a Marketplace release channel → [VS Code Extension](extension)

## Prerequisites

* VS Code with GitHub Copilot, or GitHub Copilot CLI installed and authenticated

## Install in VS Code

1. Run **Chat: Open Customizations** from the Command Palette to open the Agent Customizations editor.
2. Select **Browse**, open the source menu, and select **Configure Marketplaces**.
3. Select **Add Marketplace** and enter `microsoft/hve-core`.
4. Return to **Browse**, choose the `hve-core` marketplace from the source menu, and install the `hve-core` plugin. The first install from a new marketplace asks you to trust it.

If your editor has no **Browse** page, select **Plugins** and then **Browse Marketplace** instead. In a Copilot chat session, the same install takes two commands:

```text
/plugin marketplace add microsoft/hve-core
/plugin install hve-core@hve-core
```

To offer the plugin to everyone who opens a repository, commit the defaults described in [Offer the Plugin to Your Team](../install#offer-the-plugin-to-your-team).

## Install in Copilot CLI

Register the repository as a plugin marketplace:

```bash
copilot plugin marketplace add microsoft/hve-core
```

The registration tracks the `main` branch, which has no release gate or release attestation. Each push to `main` publishes an unattested dependency SBOM, described in [Continuous Main SBOM](../../contributing/release-process#continuous-main-sbom).

List the plugins in the registered marketplace, or type `/plugin` in a Copilot CLI chat session to browse them:

```bash
copilot plugin marketplace browse hve-core
```

Install `hve-core`, which includes the Research, Plan, Implement, Review lifecycle:

```bash
copilot plugin install hve-core@hve-core
```

VS Code also picks up plugins that Copilot CLI installs, so a CLI install covers both clients.

For Git workflows, pull and merge requests, multi-platform backlogs, documentation, and investigation only, use `copilot plugin install hve-delivery@hve-core` **instead**. Installing a focused plugin does not install its recommended companions.

Do not combine All (`hve-core`) with any of the four core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), because shared bare skill names can become ambiguous. Opt-in `hve-experimentation` is excluded from All and can coexist with either All or core focused plugins.

## Update an Installed Plugin

In VS Code, select **Check for and Apply Updates** on the **Plugins** page of the Agent Customizations editor, or run **Chat: Update Plugins**.

In Copilot CLI, follow this sequence to upgrade safely:

1. Inventory existing marketplace aliases and plugin selections across both user scope (`~/.copilot/settings.json`) and repository scopes (`.github/copilot/settings.json` and `.github/copilot/settings.local.json`):

   ```bash
   copilot plugin marketplace list
   copilot plugin list
   ```

2. Refresh the marketplace catalog first, then update each selected plugin:

   ```bash
   copilot plugin marketplace update hve-core
   copilot plugin update hve-core@hve-core
   ```

   If you use focused plugins (or opt-in `hve-experimentation`), update each selected plugin by name, such as `copilot plugin update hve-base@hve-core` or `copilot plugin update hve-experimentation@hve-core`.

> [!WARNING]
> Never use `copilot plugin marketplace remove --force` as a normal upgrade. It uninstalls every plugin selection from that marketplace without a restoration plan.

After an update, run **Developer: Reload Window** in VS Code so new chat sessions pick up changed instructions.

## Replace an Earlier Registration

If you registered a release-channel or tag ref, such as
`microsoft/hve-core#release/stable` or `microsoft/hve-core#hve-core-v<version>`,
replace that registration so you follow `main`. The `release/prerelease` and
`release/stable` branches hold extension release history and are not supported
plugin sources, and a tag ref stays fixed at that tag. Some Copilot CLI versions
(such as `0.0.407`) reject a `#ref` suffix on the marketplace source, so
registrations on those client versions always follow the default branch, `main`.

Before removing the old registration, inventory every installed plugin from that marketplace alias across user scope (`copilot plugin list`, `~/.copilot/settings.json`) and repository scopes (`.github/copilot/settings.json`, `.github/copilot/settings.local.json`) so you have a complete restoration plan.

Then remove the obsolete registration, add `microsoft/hve-core`, and reinstall each recorded plugin (mapping any retired focused plugins such as `hve-sdlc`, `hve-project-planning`, or `hve-sdlc-security` to their replacements):

```bash
copilot plugin marketplace remove hve-core --force
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-core@hve-core
```

If you previously registered or installed a retired package identity, the
[retired package identities](../package-migration#retired-package-identities)
section of the migration guide maps each retired focused plugin, extension, command, skill, and
agent to its replacement.

## Install From a Clone or Branch

For active development on a local `hve-core` clone, register the checkout as a live directory marketplace so VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI load changes directly from your working tree without copying files.

### Live Directory Marketplace

Choose the setup path that matches your environment:

| Scenario                                            | Recommended workflow                                                                                                             |
|-----------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| No published `hve-core` marketplace is registered   | Run `copilot plugin marketplace add /path/to/hve-core`, then install a plugin such as `copilot plugin install hve-base@hve-core` |
| Published `hve-core` marketplace is already present | Inside the `hve-core` checkout, run `/setup-local-dev` or `npm run plugin:local:install -- <plugin>`                             |

The repo-only `/setup-local-dev` skill and `npm run plugin:local:*` scripts register your checkout under a collision-free `hve-core-local` directory-marketplace alias in `~/.copilot/settings.json` or gitignored `.github/copilot/settings.local.json`, leaving `.github/plugin/marketplace.json`, `plugin.json`, and `.vscode/settings.json` untouched. Always include `--` before flags so npm forwards options such as `--dry-run`, `--json`, and `--scope` to the script:

```bash
# Preview and enable a local plugin across hosts while avoiding
# duplicates with .vscode/settings.json inside the hve-core checkout
npm run plugin:local:install -- hve-base --suppress-in-repo --dry-run
npm run plugin:local:install -- hve-base --suppress-in-repo

# Enable a local plugin only inside another repository for isolated testing
npm run plugin:local:install -- hve-base --scope repo --target /path/to/other-repo

# Inspect local and published status, check live CLI discovery, or remove the local alias
npm run plugin:local:list -- --json
copilot plugin list
npm run plugin:local:marketplace:remove -- --restore-published
```

Add `--disable-published` during `install` if you already have published `hve-core` plugins enabled, then pass `--restore-published` on `uninstall` or `marketplace:remove` to re-enable them.

> [!NOTE]
> Keep these current host limitations in mind when testing live directory-marketplace plugins:
>
> * Some GitHub Copilot App builds omit live directory-marketplace plugins from the **Customize → Plugins → Installed** UI list even though their agents, skills, and extensions load live in chat sessions. Verify discovery with `copilot plugin list` or inside a new session.
> * Current Copilot CLI builds do not surface `.instructions.md` files declared in plugin `rules`, whereas VS Code's plugin loader and `.vscode/settings.json` do. Validate path-specific instruction rules in VS Code.
> * Enabling a local plugin at user scope (`--scope user`) while opening `hve-core` in VS Code can list duplicate agents, skills, or canvases alongside `.vscode/settings.json`. Use `--suppress-in-repo` with `--scope user`, or use `--scope repo --target /path/to/other-repo`.

### Direct Path, Branch Catalog, and One-Off CLI Checks

Direct local-path installation (`copilot plugin install ./path`, or **Chat: Install Plugin from Source** and the `+` button under **Plugins** in VS Code's Agent Customizations editor) is less suited for active development. Copilot CLI has deprecated direct local-path installs, and this route copies plugin files into `~/.copilot/installed-plugins/_direct/` instead of loading live edits from your checkout.

For a Git URL, VS Code clones the repository and installs the plugin. A plugin installed from source in VS Code can be updated or uninstalled, but not enabled or disabled. For a fixed local copy, check out a reviewed tag in your clone before installing from source. A fixed local checkout stays at that ref until you check out another ref and differs from an attested Marketplace VSIX release. [Peer Directory Clone](peer-clone) walks through setting up a clone that sits next to your project.

For a remote branch catalog, register `microsoft/hve-core#<branch-or-commit>` in a separate CLI profile and browse the `hve-core` marketplace. To check a local topic **without installing it**, start outside the checkout and run:

```bash
copilot --plugin-dir /absolute/path/to/hve-core/plugins/delivery skill list --json
```

Check `source: "plugin"` and its path. Point `--plugin-dir` at the repository root to test All. VS Code uses separate workspace location settings inside the `hve-core` checkout, and those settings do not configure the standalone CLI.

## Plugin Contents

| Component    | Loaded by Copilot   | Description                                                                                                                                |
|--------------|---------------------|--------------------------------------------------------------------------------------------------------------------------------------------|
| Agents       | Yes                 | Guard-isolated specialist subagents dispatched by skills                                                                                   |
| Skills       | Yes                 | Consolidated domain skills, including `/rpi` and `/code-review`                                                                            |
| Instructions | Host-dependent      | Rule files with `applyTo` scopes. Installation alone does not demonstrate automatic application                                            |
| Canvases     | VS Code / CLI / App | Interactive panels: RPI Workflow (`hve-core-rpi-workflow`), Code Review (`hve-core-code-review`), and Session Log (`hve-core-session-log`) |

Each marketplace choice resolves to a different directory with its own `plugin.json`. All points to the repository root. Its manifest draws from the same sources as the focused manifests, with no copied topic payloads or plugin archives.

## Limitations

* The registration follows `main`. It has no PreRelease or Stable channel and no published-release assurance.
* Installer-level version pinning is not supported by VS Code plugin install steps, `copilot plugin install`, or `copilot plugin update`. Some Copilot CLI versions (such as `0.0.407`) reject a `#ref` suffix on marketplace sources, and any branch catalog or local tag checkout carries no release attestation.
* For a pinned source checkout, use the [Git Submodule](submodule) method. For attested Marketplace release channels, install the [VS Code extension](extension), whose publish workflow verifies build-provenance attestations before uploading each channel's current release (the extension follows the current release of its selected channel rather than pinning an older version).
* Installing the plugin next to another route, such as the extension or a declared clone, lists each skill and subagent more than once. Keep one route.
* In VS Code, plugin skills carry the plugin name as a prefix, such as `/hve-core:rpi` (for All) or `/hve-base:rpi` (for `hve-base`).

## Using Skills After Installation

After you install the plugin, its skills, instructions, and guard-isolated subagents are available in new chat sessions.

### Invoking Skills

Invoke HVE Core workflows directly from the default chat mode via slash commands, or let Copilot trigger model-invocable skills automatically:

| Workflow      | VS Code (`hve-core` / focused)                             | Copilot CLI      | Behavior                                                                                                                                          |
|---------------|------------------------------------------------------------|------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| RPI lifecycle | `/hve-core:rpi` or `/hve-base:rpi`                         | `/rpi`           | Runs one phase (`phase=research`, `plan`, `implement`, `review`, `refine`, `critique`, `challenge`, `walkthrough`) or full session (`phase=full`) |
| Code review   | `/hve-core:code-review` or `/hve-base:code-review`         | `/code-review`   | Runs standalone functional code review with optional Code Review canvas (`hve-core-code-review`)                                                  |
| HVE Setup     | `/hve-core:hve-setup` or `/hve-base:hve-setup`             | `/hve-setup`     | Guides installation, repository adoption, gitignore, and MCP setup                                                                                |
| Git workflow  | `/hve-core:git-workflow` or `/hve-delivery:git-workflow`   | `/git-workflow`  | Handles commits, PRs/MRs, merge prep, Azure Pipelines builds, and GitLab CLI tasks                                                                |
| Documentation | `/hve-core:documentation` or `/hve-delivery:documentation` | `/documentation` | Audits, detects drift in, authors, and validates documentation                                                                                    |

Twenty-one of the 26 distributable skills are model-invocable. Five distributable skills set `disable-model-invocation: true`: `investigation` (formal outage triage and RCA) plus the four opt-in `hve-experimentation` skills (`caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`).
This blocks the `skill()` tool for both parent/coordinator sessions and `general-purpose` subagents so only direct human `/slash` commands or `.agent.md` `skills:` preloads load them.
All other core plugin skills keep model invocation enabled so both interactive and delegated workflows can invoke them directly.
For manual-only skill status in Copilot CLI, see [github/copilot-cli#4438](https://github.com/github/copilot-cli/issues/4438).

### Example: Research Workflow

Invoke `/rpi phase=research` for a single research phase (or `/rpi phase=full` for a full resumable lifecycle with the RPI Workflow canvas `hve-core-rpi-workflow`):

```text
> /rpi phase=research API authentication patterns for REST APIs
[Skill executes the research phase and creates a research document]
```

In VS Code with the `hve-core` plugin installed, use `/hve-core:rpi phase=research` (or `/hve-base:rpi phase=research` with `hve-base`).

Continue with follow-up questions in the same session:

```text
> How do OAuth2 and API keys compare for microservices?
[Follow-up within same session context]
```

### Guard-Isolated Subagents

Most workflows run through consolidated skills rather than standalone top-level agents. Focused plugins (`hve-delivery`, `hve-planning`, and `hve-trust-and-safety`) also bundle read-only or tool-scoped subagents (such as `evidence-collector`, `security-assessor`, `privacy-control-assessor`, and `rai-governance-assessor`) that skills dispatch automatically when isolation boundaries are required.

Run `copilot skill list` or `/help` in a CLI session to see every available skill in your active plugins.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
