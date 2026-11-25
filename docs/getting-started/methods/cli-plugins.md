---
title: Copilot Plugin
description: Install all HVE Core workflows or select focused plugins from the same Copilot marketplace
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-10
ms.topic: how-to
keywords:
  - copilot plugin
  - agent plugins
  - copilot cli
  - plugins
  - installation
estimated_reading_time: 7
---

Use the [plugin selection table](../../plugins/hve-core#choose-a-plugin) to pick All (`hve-core`) or any of six focused topics. Both VS Code and Copilot CLI use the `microsoft/hve-core` marketplace.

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

The registration tracks the `main` branch, which has no release gate or release attestation. Each push to `main` publishes an unattested dependency SBOM, described in [Continuous Main SBOM](../../contributing/release-process.md#continuous-main-sbom).

List the plugins in the registered marketplace, or type `/plugin` in a Copilot CLI chat session to browse them:

```bash
copilot plugin marketplace browse hve-core
```

Install `hve-core`, which includes the Research, Plan, Implement, Review lifecycle:

```bash
copilot plugin install hve-core@hve-core
```

VS Code also picks up plugins that Copilot CLI installs, so a CLI install covers both clients.

For just Git, GitHub pull requests, and GitHub backlogs, use `copilot plugin install hve-sdlc-git@hve-core` **instead**. Installing a topic does not install its recommended companions. Installing All alongside a topic can make bare skill names ambiguous.

## Update an Installed Plugin

In VS Code, select **Check for and Apply Updates** on the **Plugins** page of the Agent Customizations editor, or run **Chat: Update Plugins**.

In Copilot CLI, refreshing the marketplace catalog and updating the installed plugin are separate actions. Because the registration tracks `main`, refresh the catalog first:

```bash
copilot plugin marketplace update hve-core
copilot plugin update hve-core@hve-core
```

After an update, run **Developer: Reload Window** in VS Code so new chat sessions pick up changed instructions.

## Replace an Earlier Registration

If an earlier guide had you register a release-channel or tag ref, such as `microsoft/hve-core#release/stable` or `microsoft/hve-core#hve-core-v<version>`, remove that registration and register the repository again to follow `main`. The `release/prerelease` and `release/stable` branches hold extension release history and are not supported plugin sources, and a tag ref stays fixed at that tag.
Some Copilot CLI versions, such as 0.0.407, reject the `#ref` suffix, so a registration there always follows the default branch, `main`:

```bash
copilot plugin marketplace remove hve-core --force
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-core@hve-core
```

In some Copilot CLI versions, `--force` also uninstalls plugins installed from that marketplace. Check `copilot plugin marketplace remove --help` for your version.

If you previously registered or installed a retired package identity, the
[retired package identities](../package-migration#retired-package-identities)
section of the migration guide maps each retired extension, command, skill, and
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

For a Git URL, VS Code clones the repository and installs the plugin. A plugin installed from source in VS Code can be updated or uninstalled, but not enabled or disabled. For a fixed copy, check out a reviewed tag in the clone before you install it from source. The clone stays at that tag until you check out another ref. [Peer Directory Clone](peer-clone) walks through setting up a clone that sits next to your project.

For a remote branch catalog, register `microsoft/hve-core#<branch-or-commit>` in a separate CLI profile and browse the `hve-core` marketplace. To check a local topic **without installing it**, start outside the checkout and run:

```bash
copilot --plugin-dir /absolute/path/to/hve-core/.github/plugins/sdlc-git skill list --json
```

Check `source: "plugin"` and its path. Point `--plugin-dir` at the repository root to test All. VS Code uses separate workspace location settings inside the `hve-core` checkout; those settings do not configure the standalone CLI.

## Plugin Contents

| Component    | Loaded by Copilot | Description                                                                                     |
|--------------|-------------------|-------------------------------------------------------------------------------------------------|
| Agents       | Yes               | Custom chat agents for specialized workflows                                                    |
| Skills       | Yes               | Self-contained skill packages, including the RPI phase entry points                             |
| Instructions | Host-dependent    | Rule files with `applyTo` scopes; installation alone does not demonstrate automatic application |
| Canvases     | VS Code           | Interactive panels such as the RPI Workflow canvas and the Session Log                          |

Each marketplace choice resolves to a different directory with its own `plugin.json`. All points to the repository root. Its manifest draws from the same sources as the focused manifests; there are no copied topic payloads or plugin archives.

## Limitations

* The registration follows `main`. It has no PreRelease or Stable channel and no published-release assurance.
* The installer cannot pin a version. The VS Code install steps, `copilot plugin install`, and `copilot plugin update` take no version or ref. Copilot CLI 0.0.407 rejects a `#ref` suffix on the marketplace source, and a branch catalog registered for testing carries no release attestation.
* For a pinned version, use the [Git Submodule](submodule) method. For security-sensitive use, install the [VS Code extension](extension). Its Stable channel publishes only release packages whose attestation the publish workflow verifies first. The extension has no version pinning either, so it installs the current version of its channel.
* Installing the plugin next to another route, such as the extension or a declared clone, lists each agent more than once. Keep one route.
* In VS Code, plugin skills carry the plugin name as a prefix, such as `/hve-core:rpi-research`.

## Using Agents After Installation

After you install the plugin, its agents and skills are available in new chat sessions.

### Skills vs Agent Mode

The plugin offers two ways to work:

| Mode  | VS Code                                | Copilot CLI                 | Behavior                                                |
|-------|----------------------------------------|-----------------------------|---------------------------------------------------------|
| Skill | `/hve-core:rpi-research`               | `/rpi-research`             | Activates one reusable capability from the default mode |
| Agent | Select `RPI Agent` in the agent picker | `/agent hve-core:rpi-agent` | Switches to the coordinated RPI lifecycle               |

Skills run a specific workflow and produce structured output. Agent mode keeps the conversation with a specialized agent until you switch away.

> [!IMPORTANT]
> Copilot does not switch to a custom agent on behalf of a skill. For lifecycle
> coordination, run `/rpi` (`/hve-core:rpi` in VS Code) from the default mode,
> or select `RPI Agent` (`hve-core:rpi-agent` in Copilot CLI), which preloads
> the same `rpi` skill:
>
> ```text
> /agent hve-core:rpi-agent
> Research API authentication patterns before deciding whether planning is ready.
> ```
>
> Invoke a direct phase skill such as `/rpi-research` for one phase. Skills that
> do not require an agent context work directly from the default mode.

Manual-only skills such as `git-commit`, `git-merge`, and `git-setup` set
`disable-model-invocation: true`, so agents never start them for you. For their
status in Copilot CLI, see
[github/copilot-cli#4438](https://github.com/github/copilot-cli/issues/4438).

### Example: Research Workflow

Invoke the Research phase skill directly:

```text
> /rpi-research topic="API authentication patterns"
[Skill executes the research workflow and creates a research document]
```

Continue with follow-up questions in the same session:

```text
> What are common API authentication patterns for REST APIs?
[Research conversation continues]
> How do OAuth2 and API keys compare for microservices?
[Follow-up within same agent context]
```

### Available Agents

In Copilot CLI, these agents are available through `/agent <qualified-name>`:

* `hve-core:rpi-agent` coordinates Research, Plan, Implement, Review, and Follow-up
* `hve-core:documentation` audits, authors, and validates documentation

Start an interactive scripted invocation with the same qualified identifier:

```bash
copilot --agent hve-core:rpi-agent
```

Run `/help` in a CLI session to see every available command and agent. In VS Code, the agent picker lists the same agents by display name, such as `RPI Agent` and `Documentation`.

### When to Use Each Mode

* Use direct skills (`/rpi-research`, `/rpi-plan`, `/rpi-implement`, `/rpi-review`) from the default mode for one bounded responsibility that does not require a custom agent.
* Use `/rpi` from the default mode, or **agent mode** with `RPI Agent`, for lifecycle coordination.
* Stay in **agent mode** for exploratory conversations, follow-up questions, or tasks that don't fit a predefined skill.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
