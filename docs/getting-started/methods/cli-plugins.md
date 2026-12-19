# Copilot Plugin

Install All (`hve-core`), core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), or opt-in `hve-experimentation` from the `microsoft/hve-core` marketplace across Copilot CLI, GitHub Copilot App, and VS Code. See the [plugin selection table](../../plugins/hve-core#choose-a-plugin) to pick the right scope.

> [!IMPORTANT]
> Use `main` to follow the current guides and flat plugin catalog. The Stable and Prerelease branches currently carry older plugin catalogs until promotion. Check the catalog at a chosen ref before naming focused plugins. A plugin installed from source has no release attestation at any ref. For an attested build, install the [VS Code Extension](extension).

## When to Use This Method

Use the Copilot Plugin when:

* You want the complete or focused HVE Core skill set, instructions, and interactive canvases (`hve-core-rpi-workflow`, `hve-core-code-review`, and `hve-core-session-log`)
* You work in Copilot CLI, GitHub Copilot App, VS Code, or any combination of them
* You want to add opt-in `hve-experimentation` skills alongside core workflows

Consider alternatives when:

* You need a published VSIX with SLSA provenance, SPDX SBOM, and Stable OpenVEX attestations: [VS Code Extension](extension)
* Your repository should own and customize HVE Core files under `.github/`: [Copy HVE Core Into Your Repository](../install#copy-hve-core-into-your-repository)
* Your team needs a commit-pinned checkout tracked in Git: [Git Submodule](submodule)

## Prerequisites

* GitHub Copilot CLI, GitHub Copilot App, or VS Code with GitHub Copilot signed in and using the Copilot harness

## Install in Copilot CLI

Copilot CLI supports `owner/repo#ref` on `copilot plugin marketplace add`. Choose the source you want and run only its marketplace command. Branch sources pick up newer commits when you update, while a tag keeps the catalog at that version.

| Source                     | Marketplace command                                                    | Catalog behavior                                                                                                                 |
|----------------------------|------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| Main (current development) | `copilot plugin marketplace add microsoft/hve-core`                    | Default branch with the current flat catalog                                                                                     |
| Stable release branch      | `copilot plugin marketplace add microsoft/hve-core#release/stable`     | Moving release branch (currently holds an older catalog until promotion)                                                         |
| Prerelease branch          | `copilot plugin marketplace add microsoft/hve-core#release/prerelease` | Moving prerelease branch (currently holds an older catalog until promotion)                                                      |
| Specific release tag       | `copilot plugin marketplace add microsoft/hve-core#v4.0.0`             | Fixed catalog at the named `v<version>` or `prerelease-v<version>` [release tag](https://github.com/microsoft/hve-core/releases) |

Before you remove your current marketplace or choose plugins from a release branch or tag, check `.github/plugin/marketplace.json` on the destination branch or tag. Match the plugins you need by description. After registering the source, inspect its catalog:

```bash
copilot plugin marketplace browse hve-core
```

For All on `main`, Stable, or `v4.0.0`, run `copilot plugin install hve-core@hve-core`:

```bash
copilot plugin install hve-core@hve-core
copilot plugin list
```

If the catalog lists `hve-core-all` as the full bundle, as the current Prerelease branch does, run `copilot plugin install hve-core-all@hve-core` instead. Check the result with `copilot plugin list`.

VS Code also discovers plugins installed through Copilot CLI. Each push to `main` publishes an unattested dependency SBOM (see [Continuous Main SBOM](../../contributing/release-process#continuous-main-sbom)), which does not replace release attestations.

For a smaller installation on `main`, install focused plugins instead of All, for example:

```bash
copilot plugin install hve-base@hve-core
copilot plugin install hve-delivery@hve-core
```

Do not combine All (`hve-core`) with core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), because shared bare skill names can become ambiguous. Opt-in `hve-experimentation` is excluded from All and can coexist with either setup.

## Install in GitHub Copilot App

1. Open **Customize** in the sidebar.
2. Select the marketplace settings control next to the marketplace dropdown and add `microsoft/hve-core`.
3. Search the marketplace for `hve-core` (or a focused plugin) and select **Install**.
4. Open **Installed** to manage your active plugins, then start a new session in your project.

## Install in VS Code

1. Confirm **Copilot** is selected as the chat session target.
2. Run **Chat: Open Customizations** from the Command Palette and select **Browse**.
3. Open the source menu, choose **Configure Marketplaces**, select **Add Marketplace**, and enter `microsoft/hve-core`.
4. Return to **Browse**, choose the `hve-core` marketplace, and install `hve-core` (or a focused plugin). The first install from a new marketplace asks you to trust it.

If your editor has no **Browse** page, select **Plugins** and then **Browse Marketplace**. You can also send each line separately in a Copilot chat session:

```text
/plugin marketplace add microsoft/hve-core
/plugin install hve-core@hve-core
```

To offer the plugin to everyone who opens a repository, commit the defaults described in [Offer the Plugin to Your Team](../install#offer-the-plugin-to-your-team).

## Update an Installed Plugin

For routine updates on your current branch registration, keep the existing `hve-core` marketplace registration and refresh it before updating each installed plugin. On `main`, plugins report the development version that follows the last Stable release, such as `4.1.0-dev`, which changes only once per Stable release. Copilot CLI tracks commits rather than the version number, so `copilot plugin update` still installs newer `main` content.

In VS Code, select **Check for and Apply Updates** on the **Plugins** page of the Agent Customizations editor, or run **Chat: Update Plugins**.

In Copilot CLI:

1. Check your active marketplace aliases and installed plugin names:

   ```bash
   copilot plugin marketplace list
   copilot plugin list
   ```

2. Refresh the marketplace catalog, then update each installed plugin by its actual installed name:

   ```bash
   copilot plugin marketplace update hve-core
   copilot plugin update <installed-plugin>@hve-core
   ```

   For example, update `hve-core@hve-core` for All on `main`, Stable, or `v4.0.0`, `hve-core-all@hve-core` if installed from the current Prerelease branch, or each installed focused or experimental plugin (`hve-base@hve-core`, `hve-experimentation@hve-core`).

> [!WARNING]
> Never run `copilot plugin marketplace remove hve-core --force` as a routine update. Removing the marketplace uninstalls every plugin installed from that registration.

After updating in VS Code, run **Developer: Reload Window** so new chat sessions pick up changed instructions.

## Replace an Earlier Registration

Every source ref (`main`, `#release/stable`, `#release/prerelease`, or a published tag) registers under the same marketplace alias, `hve-core`. Switching an existing installation to a different branch or tag requires removing the current `hve-core` registration first.

> [!WARNING]
> Running `copilot plugin marketplace remove hve-core --force` uninstalls **all plugins installed from that registration**. Record your active selections and check user (`~/.copilot/settings.json`) and repository (`.github/copilot/settings.json`, `.github/copilot/settings.local.json`) defaults before proceeding.

<details>
<summary>Switch an existing installation to another branch or tag</summary>

1. Inventory every marketplace alias and plugin selection across user (`~/.copilot/settings.json`) and repository (`.github/copilot/settings.json`, `.github/copilot/settings.local.json`) settings, and record the plugins you want to restore:

   ```bash
   copilot plugin marketplace list
   copilot plugin list
   ```

2. Before you remove your current marketplace, check `.github/plugin/marketplace.json` on the destination branch or tag. Match the plugins you need by description.
3. Only when you are ready to remove the current installation, remove the existing registration (this uninstalls all plugins installed from `hve-core`):

   ```bash
   copilot plugin marketplace remove hve-core --force
   ```

4. Register the new source ref (`microsoft/hve-core`, `microsoft/hve-core#release/stable`, `microsoft/hve-core#release/prerelease`, or `microsoft/hve-core#<tag>`) and inspect its catalog:

   ```bash
   copilot plugin marketplace add microsoft/hve-core
   copilot plugin marketplace browse hve-core
   ```

5. Reinstall your selections using the plugin names from that catalog. For All on `main`, Stable, or `v4.0.0`, run `copilot plugin install hve-core@hve-core`. If the catalog lists `hve-core-all` as the full bundle, as the current Prerelease branch does, run `copilot plugin install hve-core-all@hve-core` instead. Check the result with `copilot plugin list`.

</details>

If your earlier setup on `main` used a retired focused plugin name (`hve-sdlc`, `hve-project-planning`, `hve-sdlc-security`, or `hve-core-all` on the flat catalog), see [Retired Package Identities](../package-migration#retired-package-identities) for its replacement.

## Install From a Clone or Branch

For active development on a local `hve-core` clone, register the checkout as a live directory marketplace so VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI load changes directly from your working tree without copying files.

### Live Directory Marketplace

| Scenario                                            | Recommended workflow                                                                                                             |
|-----------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| No published `hve-core` marketplace is registered   | Run `copilot plugin marketplace add /path/to/hve-core`, then install a plugin such as `copilot plugin install hve-base@hve-core` |
| Published `hve-core` marketplace is already present | Inside the `hve-core` checkout, run `/setup-local-dev` or `npm run plugin:local:install -- <plugin>`                             |

The repository-only `/setup-local-dev` skill and `npm run plugin:local:*` scripts register your checkout under a collision-free `hve-core-local` directory-marketplace alias in `~/.copilot/settings.json` or gitignored `.github/copilot/settings.local.json`, leaving `.github/plugin/marketplace.json`, `plugin.json`, and `.vscode/settings.json` untouched. Include `--` before flags so npm forwards options such as `--dry-run`, `--json`, and `--scope`:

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
> Keep these current host caveats in mind when testing live directory-marketplace plugins:
>
> * Some GitHub Copilot App builds omit live directory-marketplace plugins from **Customize → Plugins → Installed** even though their subagents, skills, and canvases load live in sessions. Verify discovery with `copilot plugin list` or a new session.
> * Current Copilot CLI builds do not surface `.instructions.md` files declared in plugin `rules`, whereas VS Code's plugin loader and `.vscode/settings.json` do. Validate path-specific instructions in VS Code.
> * Enabling a local plugin at user scope (`--scope user`) while opening `hve-core` in VS Code can duplicate agents, skills, or canvases alongside `.vscode/settings.json`. Use `--suppress-in-repo` with `--scope user`, or use `--scope repo --target /path/to/other-repo`.

### Direct Path, Branch Catalog, and One-Off CLI Checks

Direct local-path installation (`copilot plugin install ./path`, or **Chat: Install Plugin from Source** and the `+` button under **Plugins** in VS Code) is less suited for active development. Copilot CLI has deprecated direct local-path installs, and this route copies plugin files into `~/.copilot/installed-plugins/_direct/` instead of loading live edits from disk.

For a Git URL, VS Code clones the repository and installs the plugin. A plugin installed from source in VS Code can be updated or uninstalled, but not toggled on or off. For a fixed local copy, check out a reviewed tag in your clone before installing from source. A local tag checkout differs from an attested Marketplace VSIX release. See [Peer Directory Clone](peer-clone).

To check a local topic without installing it, start outside the checkout and run:

```bash
copilot --plugin-dir /absolute/path/to/hve-core/plugins/delivery skill list --json
```

Check `source: "plugin"` and its path. Point `--plugin-dir` at the repository root to inspect All.

## Plugin Contents

| Component    | Loaded by Copilot     | Description                                                                                                                                |
|--------------|-----------------------|--------------------------------------------------------------------------------------------------------------------------------------------|
| Subagents    | Yes                   | Guard-isolated specialist subagents (`user-invocable: false`) dispatched by skills                                                         |
| Skills       | Yes                   | Consolidated domain skills, including `/rpi` and `/code-review`                                                                            |
| Instructions | Host-dependent        | Rule files with `applyTo` scopes. Installation alone does not confirm automatic application                                                |
| Canvases     | App, CLI, and VS Code | Interactive panels: RPI Workflow (`hve-core-rpi-workflow`), Code Review (`hve-core-code-review`), and Session Log (`hve-core-session-log`) |

Each marketplace choice resolves to its own `plugin.json`. All points to the repository root and references the same non-experimental source files as the focused manifests.

## Limitations

* A plugin installed from source carries no release attestation, whether registered on `main`, `release/stable`, `release/prerelease`, or a published tag. For attested release builds, install the [VS Code Extension](extension).
* `main` carries the current flat plugin catalog. The Stable and Prerelease branches currently carry older catalogs until promotion, so verify available plugin names at your chosen ref before installing focused plugins.
* Ref selection happens on `copilot plugin marketplace add`, not on `copilot plugin install` or `copilot plugin update`. A tag registration (`#v4.0.0` or `#prerelease-v<version>`) stays fixed at that tag until you switch registrations. UI dialogs in Copilot App and VS Code may not expose the same `#ref` syntax as Copilot CLI.
* Installing the plugin alongside another route, such as the VS Code extension or a declared clone, duplicates skills and subagents. Keep one route.
* In VS Code, plugin skills carry the plugin name as a prefix, such as `/hve-core:rpi` (All) or `/hve-base:rpi` (`hve-base`).

## Using Skills After Installation

After installing the plugin, its skills, instructions, and delegated subagents are available in new sessions.

### Invoking Skills

Invoke workflows through slash commands (or choose the skill in GitHub Copilot App), or let Copilot trigger model-invocable skills automatically. When verifying a focused plugin installation, check a command shipped by that package (only `hve-core` and `hve-base` include `/rpi`). See [Check That It Works](../install#check-that-it-works) for per-package verification commands:

| Workflow             | VS Code (`hve-core` or focused)                            | Copilot CLI      | Behavior                                                                                                                                           |
|----------------------|------------------------------------------------------------|------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| RPI lifecycle        | `/hve-core:rpi` or `/hve-base:rpi`                         | `/rpi`           | Runs a single phase (`plan`, `research`, `implement`, `review`, `refine`, `critique`, `challenge`, `walkthrough`) or a full session (`phase=full`) |
| Code review          | `/hve-core:code-review` or `/hve-base:code-review`         | `/code-review`   | Runs independent functional code review with optional Code Review canvas (`hve-core-code-review`)                                                  |
| HVE Setup            | `/hve-core:hve-setup` or `/hve-base:hve-setup`             | `/hve-setup`     | Guides installation, repository adoption, gitignore, and MCP setup                                                                                 |
| Backlog management   | `/hve-core:backlog` or `/hve-delivery:backlog`             | `/backlog`       | Plans, decomposes PRDs, grooms issues, and runs guarded backlog updates                                                                            |
| Git workflow         | `/hve-core:git-workflow` or `/hve-delivery:git-workflow`   | `/git-workflow`  | Handles commits, PRs and MRs, merges, Azure Pipelines builds, and GitLab tasks                                                                     |
| Documentation        | `/hve-core:documentation` or `/hve-delivery:documentation` | `/documentation` | Audits, detects drift in, authors, and validates documentation                                                                                     |
| Requirements         | `/hve-core:requirements` or `/hve-planning:requirements`   | `/requirements`  | Authors BRDs, PRDs, outcome hypotheses, and risk registers                                                                                         |
| Security review      | `/hve-core:security` or `/hve-trust-and-safety:security`   | `/security`      | Runs security planning, STRIDE threat modeling, defensive reviews, and alert triage                                                                |
| Experimental caveman | `/hve-experimentation:caveman`                             | `/caveman`       | Runs opt-in ultra-compressed response prose (explicit `/slash` invocation only)                                                                    |

Copilot can select skills automatically unless `disable-model-invocation: true` is set. Manual skills (`investigation` plus the opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`) require direct human `/slash` invocation so parent sessions and `general-purpose` subagents cannot activate them implicitly. For manual-only skill status in Copilot CLI, see [github/copilot-cli#4438](https://github.com/github/copilot-cli/issues/4438).

### Example: Planning Workflow

Run `/rpi phase=plan` to inspect a repository and review a proposed scope before changing files (or `/rpi phase=full` for a full resumable lifecycle with the RPI Workflow canvas):

```text
> /rpi phase=plan Check how this project documents its folders. Propose a README policy that fits the existing layout. Show me an example from the repo and flag any exceptions. Stop before editing source files.
```

In VS Code with the `hve-core` plugin installed, use `/hve-core:rpi phase=plan` (or `/hve-base:rpi phase=plan` with `hve-base`). In GitHub Copilot App, choose the `rpi` skill and enter the request starting at `phase=plan`.

### Guard-Isolated Subagents

Most workflows run through consolidated skills rather than top-level chat agents. Focused plugins (`hve-delivery`, `hve-planning`, and `hve-trust-and-safety`) also bundle delegated subagents (`user-invocable: false`) such as `evidence-collector`, `outlook-drafter`, `security-assessor`, `privacy-control-assessor`, and `rai-governance-assessor` that owning skills dispatch when tool or context isolation is required.

Run `copilot skill list` or `/help` in a CLI session to list every available skill in your active plugins.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
