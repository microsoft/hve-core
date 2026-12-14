---
title: Plugin Manifest Scripts
description: PowerShell tooling for synchronizing and validating the HVE Core plugin manifest
---

PowerShell tooling for synchronizing root `plugin.json` and focused `.github/plugins/<pkg>/plugin.json` manifests with the tracked distributable HVE Core component set and validating each marketplace locator against its own manifest. Discovery remains limited to tracked package-scoped artifacts under `.github`.

## Scripts

| Script                         | npm Command                    | Description                                       |
|--------------------------------|--------------------------------|---------------------------------------------------|
| Sync-PluginManifest.ps1        | `npm run plugin:sync`          | Write deterministic membership and locator parity |
| Sync-PluginManifest.ps1 -Check | `npm run lint:plugin-manifest` | Fail on manifest or marketplace locator drift     |
| Aggregate validation           | `npm run plugin:validate`      | Check the manifest and locator                    |

## Prerequisites

* PowerShell 7.4+
* Git, because membership is derived from tracked source paths

## Source to Manifest Pipeline

1. Author artifacts in `.github/plugins/<pkg>/` (agents, instructions, skills, canvas extensions). Repository-maintainer-only artifacts live directly under `.github/{agents,instructions,skills}/` without a package segment. HVE Core no longer accepts prompt files; see [Contributing Slash Commands](../../docs/contributing/prompts.md).
2. Stage new files with `git add`, then run `npm run plugin:sync` to derive root `plugin.json` and every focused `.github/plugins/<pkg>/plugin.json`
3. Run `npm run plugin:validate` for non-mutating manifest validation
4. Prepare or package the single extension separately when VSIX output is in scope

## Manifest Output

The script discovers these git-tracked paths under `.github/` and `.github/plugins/<topic>/` and emits their actual repository-relative paths:

* `agents/<package>/**/*.agent.md`
* `prompts/<package>/**/*.prompt.md`, mapped to `commands`, which stays empty because HVE Core no longer accepts prompt files
* `instructions/<package>/**/*.instructions.md`
* `skills/<package>/<skill>/SKILL.md`, unless the top-level license has a noncommercial qualifier
* `extensions/<package>/<extension>/extension.mjs`, declared as the package folder (for example `.github/plugins/base/extensions/hve-core`) in the `extensions` field

Artifacts without a package segment are excluded from discovery.
Opt-in plugins (such as `.github/plugins/experimentation/` or plugins tagged with `opt-in` or `experimental`) are excluded from root `plugin.json` and VS Code extension packaging while still synced and validated against the tracked distributable inventory.
Paths are unique and ordinal-sorted. Root manifest metadata is preserved, focused plugin manifests derive metadata from `.github/plugin/marketplace.json`, and the version follows root `package.json`.

The `extensions` field appears only when at least one extension container exists. Check mode verifies that each declared container stays inside the plugin root and holds an extension folder with `extension.mjs`. The VSIX ignores `extensions` because VS Code extensions have no canvas contribution point.

An `extension.mjs` directly under `.github/extensions/<name>/` is a repository-only project extension, such as the entry that loads the Session Log canvas in hve-core sessions, and is not plugin membership.

The manifest declares no `hooks`: support for it was removed with the telemetry hook, so a committed `hooks` field (or any other field the manifest cannot derive) is reported as drift rather than preserved. Validation also requires tracked, regular, non-empty root `plugin.json`, `README.md`, and `LICENSE` files.

## Synchronizing After Artifact Changes

```bash
npm run plugin:sync
npm run plugin:validate
```

To run the writer or check directly:

```powershell
pwsh -NoProfile -File scripts/plugins/Sync-PluginManifest.ps1
pwsh -NoProfile -File scripts/plugins/Sync-PluginManifest.ps1 -Check
```

Check mode writes nothing and exits nonzero on manifest or locator drift.

## Locator Validation

The catalog at `.github/plugin/marketplace.json` includes the root All plugin (`hve-core`), the four core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), and opt-in `hve-experimentation`. Each locator has a unique name and source and matches the metadata in its source's tracked `plugin.json`. Locators must not declare recipe fields such as `agents`, `commands`, `rules`, `skills`, `extensions`, `hooks`, or `x-hve`.

`Sync-PluginManifest.ps1` auto-syncs both root `plugin.json` and every focused `.github/plugins/<pkg>/plugin.json` manifest from git-tracked files, deriving focused plugin metadata from `.github/plugin/marketplace.json`. Adding a locator does not add a VSIX.

The Copilot CLI registration `microsoft/hve-core` tracks `main`; there are no release-channel plugin registrations. The catalog always locates the plugin root relative to the registered repository ref.

## Local Plugin Development

Contributor tooling for testing focused plugins live from a local checkout lives in `scripts/plugins/local-plugin.mjs` (paired with the repo-only `/setup-local-dev` skill). Its commands update only user `~/.copilot/settings.json` or gitignored `.github/copilot/settings.local.json` under a local `hve-core-local` directory-marketplace alias and never alter `.github/plugin/marketplace.json` or `plugin.json`.

| npm Command                               | Description                                                                 |
|-------------------------------------------|-----------------------------------------------------------------------------|
| `npm run plugin:local:list`               | Show catalog plugins and current local and published enablement status      |
| `npm run plugin:local:marketplace:add`    | Register the local directory-marketplace alias in Copilot settings          |
| `npm run plugin:local:marketplace:remove` | Remove the local marketplace alias and its enablement entries               |
| `npm run plugin:local:install`            | Enable one or more local plugins live (auto-registers the alias if missing) |
| `npm run plugin:local:uninstall`          | Remove local enablement for one or more plugins                             |

Always include `--` before arguments or flags so npm forwards options such as `--dry-run`, `--json`, and `--scope` to the script (for example, `npm run plugin:local:install -- hve-base --dry-run` or `npm run plugin:local:list -- --json`). For full options and host caveats, see [Live local plugin testing](../../.vscode/README.md#live-local-plugin-testing) and [Copilot Plugin](../../docs/getting-started/methods/cli-plugins.md#install-from-a-clone-or-branch).

## Release Boundary

Plugin validation produces no package archive or release evidence document. Release workflows package, attest, and publish one VSIX separately. The shipped `hve-core` locator points to the repository root.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
