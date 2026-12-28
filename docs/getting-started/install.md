# Installing HVE Core

HVE Core packages skills, instructions, guard-isolated subagents, and interactive canvases for GitHub Copilot. It targets the Copilot agent harness across Copilot CLI, GitHub Copilot App, and VS Code. Pick one install route, verify that HVE Core loaded, and add `.copilot-tracking/` to your project's `.gitignore`.

> [!IMPORTANT]
> HVE Core changes quickly. Review the workflows before relying on them in production. Use `main` to follow the current examples and flat plugin catalog. The Stable and Prerelease branches currently carry older plugin catalogs until promotion. A plugin installed from source has no release attestation at any ref. For a published build with release attestations, use the [VS Code extension](#use-the-vs-code-extension).

## Use the Copilot Harness

The following routes target the Copilot harness. VS Code's Local harness does not load the skills that HVE Core workflows rely on. For OpenAI Codex, [install the experimental adapter](codex) for your account or one project.

VS Code displays a session's harness at the start of its chat title. To switch, start a new chat and select **Copilot** in the **Session Target** control before sending your first prompt. See [Choose an agent harness](https://code.visualstudio.com/docs/agents/run/agent-harnesses).

## Choose an Install Route

| Route                                                  | What you get                                                                                               | Choose it when                                                                                |
|--------------------------------------------------------|------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------|
| [Plugin](#install-the-plugin)                          | All (`hve-core`) or focused plugins with canvases in Copilot CLI, Copilot App, and VS Code                 | You want the complete or focused skill set and canvases                                       |
| [Repository default](#offer-the-plugin-to-your-team)   | The plugin offered to everyone who opens a repository via `.github/copilot/settings.json`                  | Your team wants one shared setup without copying files                                        |
| [Repository copy](#copy-hve-core-into-your-repository) | Copies of every root manifest component owned by your repository                                           | Your repository should own and customize HVE Core files                                       |
| [VS Code extension](#use-the-vs-code-extension)        | Published Stable and PreRelease VSIX channels with release attestations                                    | You manage editor tools through the Visual Studio Marketplace or require release attestations |
| [A clone](#work-from-a-clone)                          | A pinned or editable checkout loaded as a live directory marketplace, plugin from source, or settings path | You pin a commit, develop local edits, or work in specialized container setups                |

Start with the plugin unless you specifically require Marketplace VSIX attestations, repository-owned copies, or a pinned clone. [Compare Setup Methods](methods/#compare-setup-methods) puts every option side by side.

## Install the Plugin

The `hve-core` plugin carries all core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), including the [RPI Workflow canvas](../rpi/rpi-workflow-canvas), Code Review canvas (`hve-core-code-review`), and Session Log canvas (`hve-core-session-log`).

Choose [focused plugins](../plugins/hve-core#choose-a-plugin) instead if you want a smaller installation. Do not combine All (`hve-core`) with the core focused plugins. Opt-in `hve-experimentation` is excluded from All and the VSIX and can coexist with either setup.

### Copilot CLI

In Copilot CLI, choose the source ref on `copilot plugin marketplace add` (`main` by default, `#release/stable`, `#release/prerelease`, or a published tag such as `#v4.0.0`). Branch sources pick up changes when you update, while a tag stays at that version.

Before you remove your current marketplace or choose plugins from a release branch or tag, check `.github/plugin/marketplace.json` on the destination branch or tag and match the plugins you need by description.

```bash
# Main (current development and current flat catalog)
copilot plugin marketplace add microsoft/hve-core

# Or follow a release branch or published tag instead:
# copilot plugin marketplace add microsoft/hve-core#release/stable
# copilot plugin marketplace add microsoft/hve-core#release/prerelease
# copilot plugin marketplace add microsoft/hve-core#v4.0.0

copilot plugin marketplace browse hve-core
```

For All on `main`, Stable, or `v4.0.0`, run `copilot plugin install hve-core@hve-core`. If the catalog lists `hve-core-all` as the full bundle, as the current Prerelease branch does, run `copilot plugin install hve-core-all@hve-core` instead. Check the result with `copilot plugin list`:

```bash
copilot plugin install hve-core@hve-core
copilot plugin list
```

VS Code also discovers plugins installed through Copilot CLI. See [Copilot Plugin](methods/cli-plugins) for all ref selectors, source switching, and limitations.

### GitHub Copilot App

1. Open **Customize** in the sidebar.
2. Select the marketplace settings control beside the marketplace dropdown and add `microsoft/hve-core`.
3. Search the marketplace for `hve-core` (or a focused plugin) and select **Install**.
4. Open **Installed** to manage the plugin, then start a new session in your project.

### VS Code

1. Confirm **Copilot** is selected as the chat session target.
2. Run **Chat: Open Customizations** from the Command Palette and select **Browse**.
3. Open the source menu, choose **Configure Marketplaces**, select **Add Marketplace**, and enter `microsoft/hve-core`.
4. Return to **Browse**, choose the `hve-core` marketplace, and install `hve-core` (or a focused plugin). The first install from a new marketplace asks you to trust it.

If your editor has no **Browse** page, select **Plugins** and then **Browse Marketplace**. You can also send each line separately in a Copilot chat session:

```text
/plugin marketplace add microsoft/hve-core
/plugin install hve-core@hve-core
```

### Update the Plugin

In VS Code, select **Check for and Apply Updates** on the **Plugins** page, or run **Chat: Update Plugins**. In Copilot CLI, refresh the marketplace before updating each plugin by its actual installed name:

```bash
copilot plugin list
copilot plugin marketplace update hve-core
copilot plugin update <installed-plugin>@hve-core
```

For example, use `hve-core@hve-core` for All on `main`, Stable, or `v4.0.0`, or `hve-core-all@hve-core` if that is the full bundle installed from the current Prerelease branch. For branch sources, this pulls newer changes on the registered branch. For tag refs, the registration stays at that tag. To switch an existing registration to another branch or tag, follow [Replace an Earlier Registration](methods/cli-plugins#replace-an-earlier-registration).

## Offer the Plugin to Your Team

Commit `.github/copilot/settings.json` to a repository to offer HVE Core to everyone who opens it with the Copilot harness:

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

The Copilot harness treats this file as repository plugin defaults. Each person can turn the plugin off on the **Plugins** page, and enterprise-managed settings take precedence. The key under `extraKnownMarketplaces` must be `hve-core` because that matches the marketplace name.

Teams that need a narrower set can enable [focused plugins](../plugins/hve-core#choose-a-plugin) such as `"hve-base@hve-core": true` and `"hve-delivery@hve-core": true` instead of `"hve-core@hve-core": true`. Do not combine All (`hve-core`) with core focused plugins. Opt-in `"hve-experimentation@hve-core": true` can coexist with either setup.

## Copy HVE Core Into Your Repository

Copilot discovers skills, instructions, and subagents inside a project's `.github/skills`, `.github/instructions`, and `.github/agents` folders without extra settings. If your repository should own its HVE Core files, invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code, or `/hve-core-installer` on the published `v4.0.0` Stable VSIX) to run the guided copy flow:

1. Clone or pin the HVE Core source version to adopt.
2. Confirm that the installer copies every component declared by root `plugin.json`.
3. Review component kinds and collisions before anything is written.
4. Choose automatic source updates or a controlled pinned version.

The installer copies the full set because skills and subagents reference bundled instructions and helpers by name, and partial copies can omit required dependencies. When an earlier install recorded a partial profile such as `custom`, the installer stops before writing, explains the risk, and offers to upgrade to the complete `all` set or skip the upgrade.

Copied components land under `.github/agents`, `.github/instructions`, and `.github/skills`, recorded in `.hve-tracking.json` (schema version 2). Once your repository has its copies, uninstall the plugin or extension so Copilot does not load HVE Core twice.

## Use the VS Code Extension

Install [HVE Core from the Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core) (`ise-hve-essentials.hve-core`) for Stable, or choose **Switch to Pre-Release Version** on the extension page for PreRelease builds. Both channels use the same extension ID and package whatever root `plugin.json` declares at their tagged commit.

Published VSIX releases carry SLSA provenance and SPDX SBOM attestations (and Stable also publishes OpenVEX evidence). See [SBOM and Provenance Verification](../security/sbom-verification). The extension omits canvases, and its instructions may not reach Copilot sessions.

> [!NOTE]
> The currently published `v4.0.0` Stable VSIX was built before the `plugins/` consolidation on `main`. It still includes experimental skills such as `caveman`, `mural`, and `copilot-otel-metrics`, pre-consolidation skill names, and `/hve-core-installer` instead of `/hve-setup`. Future VSIX builds promoted from `main` omit opt-in `hve-experimentation` skills and ship `/hve-setup` with the consolidated skill set. See [VS Code Extension](methods/extension) for install and update steps.

## Work From a Clone

Use a clone to pin a revision or work on HVE Core locally.

### Live Directory Marketplace (Recommended for Clones)

Register the clone as a directory-source marketplace so VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI load All (`hve-core`) or individual focused plugins live from disk without copying files. Run `copilot plugin marketplace add /path/to/hve-core` when no published `hve-core` marketplace is registered, or use a collision-free `hve-core-local` alias via `/setup-local-dev` or `npm run plugin:local:*` inside an `hve-core` checkout. See [Live Directory Marketplace](methods/cli-plugins#live-directory-marketplace).

### Plugin From Source

For any folder VS Code can read, open the Agent Customizations editor, select **Plugins**, select the add (`+`) button next to **User** or **Workspace**, and enter the clone root (for All) or `plugins/<topic>` (for a focused plugin). **Chat: Install Plugin from Source** in the Command Palette does the same. This route copies plugin files into `~/.copilot/installed-plugins/_direct/` rather than loading edits live.

### Literal Folders in `.github/copilot/settings.json`

For a copy inside your project's checkout, such as a submodule or a git-ignored folder, list topic folders in `.github/copilot/settings.json`. This example selects `base` (`/rpi`, `/code-review`, `/hve-builder`, and `/hve-setup`). Topics that ship delegated subagents (`delivery`, `planning`, and `trust-and-safety`) also include `"agentDirectories": ["lib/hve-core/plugins/<topic>/agents"]`:

```json
{
  "skillDirectories": ["lib/hve-core/plugins/base/skills"],
  "instructionDirectories": ["lib/hve-core/plugins/base/instructions"]
}
```

Each path must be a literal folder inside a trusted checkout. Absolute paths, `~`, environment variables, globs, and paths that leave the checkout are rejected. Listing or mounting a folder does not confirm automatic application of path-specific instructions. Use a live directory marketplace or the root plugin to select the complete distributed inventory rather than listing every topic manually.

| Where the copy lives                      | How Copilot loads it                                                   | Guide                                      |
|-------------------------------------------|------------------------------------------------------------------------|--------------------------------------------|
| A folder next to your project             | Live directory marketplace or plugin from source                       | [Peer Directory Clone](methods/peer-clone) |
| A submodule in your project               | Repository settings, live directory marketplace, or plugin from source | [Git Submodule](methods/submodule)         |
| A git-ignored folder in your project      | Live directory marketplace, plugin from source, or repository settings | [Git-Ignored Folder](methods/git-ignored)  |
| A host folder mounted into a container    | Repository settings, when mounted inside the workspace                 | [Mounted Directory](methods/mounted)       |
| GitHub Codespaces                         | Repository default, or a clone inside the repository                   | [GitHub Codespaces](methods/codespaces)    |
| A second folder in a multi-root workspace | Live directory marketplace or plugin from source                       | [Multi-Root Workspace](methods/multi-root) |

[Compare Setup Methods](methods/#compare-setup-methods) puts every route side by side.

## Use One Route at a Time

Copilot does not deduplicate copies that arrive through different routes. If you install the plugin alongside the extension or a declared clone, skills and subagents appear more than once. Keep one route and remove the others.

Earlier HVE Core guides set `chat.agentFilesLocations`, `chat.instructionsFilesLocations`, and `chat.agentSkillsLocations` in VS Code settings. Copilot CLI and GitHub Copilot App ignore those settings, while VS Code still forwards their folders to Copilot sessions and loads HVE Core a second time. Remove them in this order:

1. Switch to the Copilot harness, as described in [Use the Copilot Harness](#use-the-copilot-harness).
2. Install one route above and confirm it works using [Check That It Works](#check-that-it-works).
3. Remove the legacy `chat.*Locations` entries pointing at HVE Core, reload the window, and run the checks again.

## Check That It Works

Verify with a skill that belongs to the package or route you installed. Only `hve-core` (All), `hve-base`, repository copies, and the VS Code extension include `/rpi`.

### Check Each Client

| Client             | How to verify                                                                                                                                                                |
|--------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Copilot CLI        | Run `copilot plugin list` and `copilot skill list` (or `/help` inside a session) and confirm a skill from your installed package appears                                     |
| GitHub Copilot App | Open **Customize** then **Installed** to confirm `hve-core` or your focused plugins appear, start a new project session, and select a skill from your installed package      |
| VS Code            | Confirm **Copilot** appears at the start of the chat title, type `/`, and look for the command matching your installed package below (plugin skills use `/<plugin>:<skill>`) |

### Package-Specific Verification Commands

| Installed package (on `main`)        | Copilot CLI / Copilot App          | VS Code (plugin prefix)          |
|--------------------------------------|------------------------------------|----------------------------------|
| `hve-core` (All)                     | `/rpi`                             | `/hve-core:rpi`                  |
| `hve-base`                           | `/rpi`                             | `/hve-base:rpi`                  |
| `hve-delivery`                       | `/backlog` or `/git-workflow`      | `/hve-delivery:backlog`          |
| `hve-planning`                       | `/requirements` or `/architecture` | `/hve-planning:requirements`     |
| `hve-trust-and-safety`               | `/security` or `/accessibility`    | `/hve-trust-and-safety:security` |
| `hve-experimentation`                | `/caveman` or `/mural`             | `/hve-experimentation:caveman`   |
| Repository copy or VS Code extension | `/rpi` (unprefixed)                | `/rpi` (unprefixed)              |

If you installed an older catalog such as `hve-core-all` on current `release/prerelease`, use that installed plugin name as the VS Code prefix (for example `/hve-core-all:rpi`).

After installing, updating, or editing HVE Core files in VS Code, run **Developer: Reload Window**. VS Code caches path-specific instructions for the life of the window, so new chat sessions see instruction updates only after a reload.

If something is missing, see [Troubleshooting](troubleshooting).

## Developer Setup

Contributors modifying HVE Core itself work in a fork:

1. Fork and clone the repository:

   ```bash
   git clone https://github.com/<your-fork>/hve-core.git
   ```

2. Install dependencies:

   ```bash
   cd hve-core && npm ci
   ```

3. Open the folder in VS Code. A devcontainer configuration is included for containerized development.

Inside this checkout, `.vscode/settings.json` already discovers workspace agents, skills, and instructions by component type, including the focused plugin folders under `plugins/`.

To test local focused plugins live across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without copying files or modifying manifests, run `/setup-local-dev` or `npm run plugin:local:install -- <plugin>`.

Pass `--suppress-in-repo` with `--scope user` to avoid duplicates alongside `.vscode/settings.json`, or use `--scope repo --target <other-repo>` to isolate testing to another repository. See [Live Directory Marketplace](methods/cli-plugins#live-directory-marketplace) for all options, `--plugin-dir` one-off CLI checks, and host caveats.

## Distribution Identity and Channels

The marketplace offers All (`hve-core`), the core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), and opt-in `hve-experimentation`. The single `ise-hve-essentials.hve-core` extension draws its supported components from All. See [HVE Core Identity and Channels](packages) for branch refs, VSIX release channels, and release evidence.

## Post-Installation: Update Your .gitignore

Add this line to your project's `.gitignore`:

```text
.copilot-tracking/
```

> [!IMPORTANT]
> This applies to every install route. Skills create `.copilot-tracking/` inside your project directory, not inside HVE Core.

The folder holds working files such as plans, research notes, change logs, review records, and backlog planning files. Workflows use them to preserve context across phases and sessions without committing local scratch records to repository history.

## MCP Server Configuration (Optional)

Some HVE Core skills can use Model Context Protocol (MCP) servers for services such as Azure DevOps, Microsoft Learn, Context7, Figma, or WorkIQ. Skills operate without them. Copilot reads servers from `.mcp.json` at the workspace root. See [MCP Server Configuration](mcp-configuration) for templates, requirements, and troubleshooting.

## Next Steps

* Confirm your client responds in [First Interaction](./#first-interaction)
* Walk through a planning decision in [Your First Full Workflow](first-workflow)
* Review the methodology in [RPI Workflow](../rpi/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
