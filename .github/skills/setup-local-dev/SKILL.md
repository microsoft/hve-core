---
name: setup-local-dev
description: 'Set up and remove live local hve-core plugins from this repository checkout across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI on Windows, macOS, and Linux without mutating plugin manifests or copying files. Repository-only contributor skill.'
argument-hint: '[action=list|marketplace:add|marketplace:remove|install|uninstall] [plugin=...] [scope=user|repo] [target=<dir>]'
license: MIT
user-invocable: true
disable-model-invocation: true
---

# Setup Local Dev

## Goal

Enable `hve-core` contributors on Windows, macOS, and Linux to register this local checkout as a live directory-source marketplace (default alias `hve-core-local`) and selectively install or remove individual plugins across Visual Studio Code, the VS Code Agents App, the GitHub Copilot App, and Copilot CLI. Plugins load live from disk with no file copies into `~/.copilot/installed-plugins/` and no edits to `.github/plugin/marketplace.json`, `plugin.json`, or `.vscode/settings.json`.

This skill belongs strictly to the `hve-core` repository. Keep it directly under `.github/skills/setup-local-dev/`, outside package directories, plugin manifests, and VSIX membership.

## Inputs

* `action` (optional): `list` (default), `marketplace:add`, `marketplace:remove`, `install`, or `uninstall`.
* `plugin` (optional): one or more catalog plugin names (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, opt-in `hve-experimentation`, `hve-core`) or `all`. `install all` enables the four core focused plugins only (excluding opt-in `hve-experimentation` unless named explicitly). `uninstall all` removes all `*@<alias>` entries.
* `scope` (optional): `user` (default for `install` and `uninstall`), `repo`, or `all` (default for `marketplace:remove`).
* `target` (optional): target repository directory for `--scope repo` or `list` (defaults to this repository root).
* Additional flags supported by `scripts/plugins/local-plugin.mjs`: `--alias <name>` (defaults to `hve-core-local`, rejecting published `hve-core`), `--disable-published`, `--restore-published`, `--suppress-in-repo` (with `--scope user`), `--force`, `--dry-run`, and `--json` (for `list`).

## Success Criteria

* Every invocation runs `node scripts/plugins/local-plugin.mjs` directly rather than `npm run` without `--`, so npm never consumes flags such as `--dry-run`, `--json`, or `--scope`.
* Every mutating action previews its target JSON with `--dry-run` and obtains explicit user confirmation before writing `~/.copilot/settings.json` or `<target>/.github/copilot/settings.local.json`.
* Any external `--target` directory is confirmed by the user before writing `<target>/.github/copilot/settings.local.json`.
* `.github/plugin/marketplace.json`, `plugin.json`, `.github/plugins/`, `.vscode/settings.json`, and `.github/extensions/` remain unchanged.

## Flow

1. Inspect current state:

   ```bash
   node scripts/plugins/local-plugin.mjs list --json
   ```

   Include `--target <dir>` when checking an external repository. Review available plugins, whether `hve-core-local` is registered, and whether published `<plugin>@hve-core` entries are active.

2. Resolve scope and coexistence options with the user:
   * **Root vs. core focused mutual exclusion (opt-in coexistence allowed)**: `hve-core` (All) cannot be combined with core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`) under the same alias. Opt-in `hve-experimentation` can coexist with either `hve-core` (All) or core focused plugins. `install all` enables the four core focused plugins only.
   * **Coexistence with `.vscode/settings.json`**: `.vscode/settings.json` and `.github/extensions/` stay intact inside `hve-core`. When installing globally (`--scope user`), pass `--suppress-in-repo` so `hve-core/.github/copilot/settings.local.json` sets `<plugin>@hve-core-local: false` and avoids duplicates in VS Code. Alternatively, scope enablement to another checkout with `--scope repo --target <other-repo>`.
   * **Coexistence with published plugins**: pass `--disable-published` on `install` to shadow active published `<plugin>@hve-core` and `hve-core@hve-core` entries as `false`, and `--restore-published` on `uninstall` or `marketplace remove` to restore them.

3. Preview mutations with `--dry-run`, for example:

   ```bash
   node scripts/plugins/local-plugin.mjs install hve-base --scope user --suppress-in-repo --disable-published --dry-run
   ```

   Show the target file path(s), planned `extraKnownMarketplaces` and `enabledPlugins` changes, and any warnings.

4. After explicit user confirmation, run the same command without `--dry-run`. If the script refuses to overwrite or remove an existing alias pointing to another checkout, ask before passing `--force` or picking another `--alias`.

5. Share verification and host reload steps:
   * **Copilot CLI**: run `copilot plugin list` (or `copilot skill list`) in a target directory where the plugin is enabled.
   * **VS Code / VS Code Agents App**: run **Developer: Reload Window** or reopen the workspace.
   * **GitHub Copilot App**: start a new session in the target workspace (some builds omit live directory-marketplace plugins from **Customize → Plugins → Installed** even when they load live in sessions).
   * Note that current Copilot CLI builds do not surface `.instructions.md` files from plugin `rules`; validate path-specific instructions in VS Code.

## Constraints

* Invoke `node scripts/plugins/local-plugin.mjs` directly. When sharing npm commands with the user, always include `--` before flags (for example, `npm run plugin:local:install -- hve-base --dry-run`).
* Never write to `~/.copilot/settings.json` or `<target>/.github/copilot/settings.local.json` without previewing via `--dry-run` and obtaining user confirmation first.
* Never edit `.github/plugin/marketplace.json`, `plugin.json`, `.github/plugins/`, `.vscode/settings.json`, or `.github/extensions/`.

## Stop Rules

* Stop after `list` when the user only asked to inspect status.
* Stop after `--dry-run` if the user declines or has not confirmed the write.
* Stop and report the error when `scripts/plugins/local-plugin.mjs` fails (malformed JSONC, mutual exclusion, alias conflict, or unknown plugin).

## Final Response Contract

Report the action taken, the exact command(s) run, target settings file(s) inspected or modified, warnings emitted, verification or host reload steps, and any teardown reminders (`--restore-published` or external `--target` cleanup).
