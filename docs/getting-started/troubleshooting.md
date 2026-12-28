# Troubleshooting

Diagnose common setup problems and check frequently asked questions for the HVE Core plugin across Copilot CLI, GitHub Copilot App, and VS Code, as well as the VS Code extension and repository adoption.

## Common Installation Problems

### Changes Do Not Show Up in Chat

You installed, updated, or edited HVE Core files, but new chat sessions still behave the old way. An instruction file you added, changed, or deleted is not reflected.

#### Solutions

1. Run `Developer: Reload Window` from the Command Palette (`Ctrl+Shift+P` or `Cmd+Shift+P`). VS Code keeps its list of path-specific instructions for the life of the window, so new chat sessions see instruction changes only after a reload.
2. Start a new chat session after the reload and confirm **Copilot** appears at the start of its title. HVE Core supports only the Copilot harness.

### Plugin Not Loading After Install

The `hve-core` plugin is installed, but its skills or subagents are missing from Copilot.

#### Solutions

1. In VS Code, run **Chat: Open Customizations**, select **Plugins**, and confirm `hve-core` (or your focused plugin) is listed and enabled.
2. Confirm that agent plugins are enabled in VS Code: `chat.plugins.enabled` must be `true`.
3. In GitHub Copilot App, open **Customize** then **Installed** to confirm the plugin is active, then start a new project session.
4. In Copilot CLI, run `copilot plugin list` and `copilot skill list` to confirm the expected plugins appear from your registered source ref. If you registered a release branch or tag ref, inspect `.github/plugin/marketplace.json` on that ref and run `copilot plugin marketplace browse hve-core`, because release branches currently carry older catalogs until promotion (for example, the current Prerelease branch uses `hve-core-all` as the full bundle).
5. Reload VS Code and look for the plugin prefix. In VS Code, prefix the skill with the plugin name, for example `/hve-core:rpi` (All) or `/hve-base:rpi` (`hve-base`).

### Extension Not Loading After Install

The extension appears in the Extensions sidebar, but HVE Core skills are not available in Copilot Chat.

#### Solutions

1. Run `Developer: Reload Window` from the Command Palette.
2. Verify that GitHub Copilot Chat is installed and active in the Extensions sidebar. HVE Core requires it.
3. Confirm your VS Code version is 1.106.1 or later under Help > About. That is the minimum the extension declares, not a guarantee that every newer Copilot feature is present, so keep VS Code current.
4. The extension only declares skills, subagents, and instructions. It runs no code and has no output channel of its own. If it is enabled and components are still missing, follow [Agent or Skill Not Appearing in Copilot](#agent-or-skill-not-appearing-in-copilot).

### Agent or Skill Not Appearing in Copilot

Some skills or guard-isolated subagents are missing from the `/` command list or subagent dispatch.

#### Solutions

1. Check the harness in VS Code. **Copilot** appears at the start of the chat title. HVE Core supports only the **Copilot** harness, and a **Local** session does not load package-scoped skills. If the title shows **Local**, start a new chat and select **Copilot** in the **Session Target** control. See [Use the Copilot Harness](install#use-the-copilot-harness).
2. Check the route you used. Plugin components appear on the **Plugins** page of the Agent Customizations editor (or **Customize** then **Installed** in Copilot App). Components copied into your repository load from `.github/agents`, `.github/skills`, and `.github/instructions`.
3. Copilot Chat loads workspace-scoped customizations only when a folder or workspace is open. Opening a single file does not activate workspace customizations.
4. For a clone listed in `.github/copilot/settings.json`, check that each path is a literal folder inside the checkout and that the workspace folder is trusted. Copilot rejects absolute paths, `~`, environment variables, globs, and paths that leave the checkout.
5. If you copied HVE Core into your repository, inspect `.hve-tracking.json` (schema version 2) and confirm that the recorded subagents, instructions, and complete skills were copied.
6. Ensure your `.gitignore` does not exclude `.github/agents/` or `.github/skills/` directories.
7. Copilot can select skills automatically unless `disable-model-invocation: true` is set. Manual skills (`investigation` plus the opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`) require direct human `/slash` invocation.
8. Skills call specialist subagents (`.agent.md` files with `user-invocable: false`). You won't see those subagents in the picker. Invoke workflows through their slash commands such as `/rpi`, `/code-review`, `/security`, `/privacy`, `/responsible-ai`, `/supply-chain`, and `/accessibility`.

### Instructions Not Applied

HVE Core skills work, but guidelines from HVE Core instructions do not appear to apply.

#### Solutions

1. Reload the VS Code window, as described in [Changes Do Not Show Up in Chat](#changes-do-not-show-up-in-chat).
2. Copilot provides each session a table of path-specific instructions and their `applyTo` patterns, and the agent reads a matching instruction when working on a matching file. Confirm the file matches the instruction's `applyTo` pattern.
3. The VS Code extension's instructions may not reach Copilot sessions. Use the plugin when you rely on them.
4. Current Copilot CLI builds do not surface `.instructions.md` files declared in plugin `rules`. Validate path-specific instructions in VS Code.
5. For a clone listed in `.github/copilot/settings.json`, Copilot inlines instructions without `applyTo`. Loading path-specific instructions from those folders is not confirmed, so use the plugin when you need them.

### Duplicate Agents from More Than One Install Route

Skills or subagents appear more than once, or behave inconsistently after you install HVE Core through an additional route.

#### Solutions

1. Copilot does not deduplicate copies arriving through different routes. The plugin, the extension, copied components, a clone in `.github/copilot/settings.json`, and legacy `chat.*Locations` settings each add copies. Combining All (`hve-core`) with core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`) also duplicates shared skills. Opt-in `hve-experimentation` is excluded from All and can coexist with either setup.
2. Keep one route, and choose either All or core focused plugins (not both). Uninstall the plugin or extension you no longer want, remove HVE Core entries from `.github/copilot/settings.json`, and delete legacy `chat.*Locations` entries pointing at HVE Core.
3. Before deleting copied `.github/` files, compare them with `.hve-tracking.json` and preserve local modifications. Uninstalling the plugin or extension does not remove repository files.

### Live Local Plugin Not Discovered or Duplicated

You registered a local `hve-core` checkout as a live directory marketplace via `/setup-local-dev` or `npm run plugin:local:*`, and plugins either duplicate inside `hve-core`, fail to appear in Copilot CLI, or are missing from the Copilot App Installed list.

#### Solutions

1. For duplicate entries inside `hve-core` in VS Code, `.vscode/settings.json` already discovers workspace agents, skills, and instructions. Re-run with `--suppress-in-repo` for user-scope installs (`npm run plugin:local:install -- hve-base --suppress-in-repo`), or scope activation to another repository with `--scope repo --target /path/to/other-repo`.
2. For overlap with published plugins, pass `--disable-published` on `install` to shadow active published `*@hve-core` entries while testing locally, and pass `--restore-published` on `uninstall` or `marketplace:remove` to restore them.
3. If repo-local overrides in `.github/copilot/settings.local.json` are ignored by Copilot CLI, confirm the target repository folder is trusted in Copilot CLI, then run `copilot plugin list` in that directory.
4. Some GitHub Copilot App builds omit live directory-marketplace plugins from **Customize → Plugins → Installed** even though their subagents, skills, and canvases load live in sessions. Verify with `copilot plugin list` or a new session. See [Live Directory Marketplace](methods/cli-plugins#live-directory-marketplace).

### Version Compatibility Issues

Errors appear after updating VS Code, Copilot CLI, or HVE Core, or skills reference features that are missing.

#### Solutions

1. When updating VS Code or Copilot CLI, update GitHub Copilot Chat and HVE Core as well. Refresh the marketplace catalog before updating plugins in CLI (`copilot plugin marketplace update hve-core`, then `copilot plugin update <plugin>@hve-core`), or select **Check for and Apply Updates** on the **Plugins** page in VS Code.
2. Review the [CHANGELOG](https://github.com/microsoft/hve-core/blob/main/CHANGELOG.md) for breaking changes between versions.
3. If repository-copied artifacts are out of sync, remove the tracked `.github/` HVE Core artifacts and run `/hve-setup` for a clean copy.

### npm ci Cannot Reach the Package Registry

`npm ci` fails with `ENOTCONN`, a connection timeout, or a request error against `registry.npmjs.org`. This affects clone-based contributor setups only, not the plugin or the Marketplace extension.

#### Solutions

1. Some networks block public package registries and require installs to route through an approved feed proxy. Set the registry override in your environment, then rerun `npm ci`.
2. A user-level `~/.npmrc` has no effect here. This repository commits a project-level `.npmrc`, and npm resolves configuration in the order `cli > env > project .npmrc > user .npmrc > global`, so only an environment variable or CLI flag takes precedence.
3. Keep the proxy address out of every tracked file, and use restore commands only. Commands that resolve dependencies write proxy URLs into lockfiles.

See [Install behind a restricted network](../contributing/validation#install-behind-a-restricted-network) for per-platform setup and dependency rules.

### RPI Workflow Canvas Not Available

`/rpi phase=full` does not open the RPI Workflow canvas (`hve-core-rpi-workflow`), `/code-review` does not open the Code Review canvas (`hve-core-code-review`), or the canvases are missing from your host's canvas list.

#### Solutions

1. Install the `hve-core` or `hve-base` plugin. The VS Code extension does not carry canvases. VS Code picks up plugins installed through Copilot CLI. See [Copilot Plugin](methods/cli-plugins).
2. In VS Code, enable `chat.canvases.enabled`, start a new session with the Copilot harness, and send a message before opening the canvas menus.
3. In Copilot CLI, enable experimental features with `--experimental` or `/experimental on`.
4. For issues inside the canvas, such as a Not connected screen, see [Troubleshooting](../rpi/rpi-workflow-canvas#troubleshooting) in the canvas guide.

## Installation FAQ

### Which Install Route Should I Use?

| Scenario                                            | Recommended installation                                                                                                                                 |
|-----------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------|
| You want the current flat catalog and canvases      | The [`hve-core` plugin](methods/cli-plugins) (or focused plugins)                                                                                        |
| Everyone who opens a repository should get HVE Core | [Plugin defaults](install#offer-the-plugin-to-your-team) in `.github/copilot/settings.json`                                                              |
| You need attested Marketplace release builds        | The [HVE Core VS Code extension](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core)                                        |
| You want repository-owned files                     | Clone or pin HVE Core, then invoke `/hve-setup`                                                                                                          |
| You plan to contribute to HVE Core                  | Clone the repository and use [Developer Setup](install#developer-setup) and [Live Directory Marketplace](methods/cli-plugins#live-directory-marketplace) |

### How Do I Migrate from a Retired Identity?

Follow [Migrate to the HVE Core Identity](package-migration). VS Code does not transfer settings or installation state automatically between different extension IDs, so install and verify `ise-hve-essentials.hve-core` before uninstalling any retired extension.

### Can I Use More Than One Install Route?

Installing HVE Core through multiple routes in the same workspace lists skills and subagents more than once. Keep one route per workspace. See [Duplicate Agents from More Than One Install Route](#duplicate-agents-from-more-than-one-install-route).

### How Do I Update to the Latest Version?

* Plugin on a branch ref (`main`, `release/stable`, or `release/prerelease`): follow [Update the Plugin](install#update-the-plugin). Refresh the marketplace catalog before updating each installed plugin.
* Plugin on a tag ref (`#v4.0.0` or `#prerelease-v<version>`): the registration stays at that tag until you switch refs via [Replace an Earlier Registration](methods/cli-plugins#replace-an-earlier-registration).
* VS Code extension: VS Code updates Marketplace extensions automatically, or you can check for updates in the Extensions view.
* Clone: pull updates with `git pull upstream main`, then rerun `npm ci` if `package.json` changed.

After any update in VS Code, run **Developer: Reload Window** so new chat sessions pick up the change.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
