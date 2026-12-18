# Managing the HVE Core Plugin Manifest

Understand how `plugins/<pkg>/plugin.json`, root `plugin.json`, and `.github/plugin/marketplace.json` govern plugin discovery, VS Code extension packaging, and owned repository copies.

## Manifest Authority

Root `plugin.json` is the distribution manifest for the `hve-core` (All) plugin and the VS Code VSIX. Each focused plugin under `plugins/<pkg>/plugin.json` (`base`, `delivery`, `planning`, `trust-and-safety`, and opt-in `experimentation`) declares the tracked components inside its own package directory. Opt-in `plugins/experimentation/` is excluded from root `plugin.json` and VSIX packaging so teams adopt it explicitly alongside either All or core focused plugins.

Each manifest's `agents`, `commands`, `rules`, `skills`, and `extensions` arrays are deterministic repository-relative outputs derived from git-tracked files under `plugins/<pkg>/`. Manifests declare no `hooks` field.

| Field        | Lists                                                                                                    | Included In     |
|--------------|----------------------------------------------------------------------------------------------------------|-----------------|
| `agents`     | Non-user-invocable subagent files (`.agent.md`)                                                          | Plugin and VSIX |
| `commands`   | Prompt files (`.prompt.md`), kept empty because HVE Core ships none and the Copilot harness ignores them | Plugin and VSIX |
| `rules`      | Path-scoped instruction files (`.instructions.md`)                                                       | Plugin and VSIX |
| `skills`     | Distributable skill folders                                                                              | Plugin and VSIX |
| `extensions` | Canvas extension package folders                                                                         | Plugin only     |

`.github/plugin/marketplace.json` is the marketplace catalog and single metadata source of truth for All (`hve-core`), core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), and opt-in `hve-experimentation`. It stores locator metadata only and never repeats component arrays. Because a fork keeps both `plugin.json` and `.github/plugin/marketplace.json`, it can serve as its own marketplace (see [Distribute Your Fork](forking#distribute-your-fork)).

## Add or Change a Component

1. Add or update canonical artifacts under `plugins/<pkg>/{agents,instructions,skills,extensions}/` using the flat layout. Place repository-maintainer-only artifacts directly under `.github/{agents,instructions,skills,extensions}/` so they remain excluded from plugins and VSIX packaging.
2. Run `npm run plugin:sync` to derive root `plugin.json` and every focused `plugins/<pkg>/plugin.json` from tracked paths.
3. Update `docs/plugins/hve-core.md` (and the relevant focused plugin page under `docs/plugins/`) when user-visible capabilities or package scope changes.
4. Run the checks in [Validation and Package Staging](#validation-and-package-staging).

Every manifest entry maps directly to canonical source beneath `plugins/<pkg>/`. Do not add fallback readers, copied plugin trees, or duplicate membership lists.

## Source Refs, Channels, and Attestations

Manifest synchronization discovers every convention-matching tracked artifact. Plugin validation checks deterministic ordering, locator parity and containment, declared component coverage, and hook manifests.

In Copilot CLI (`1.0.124-3` and later), marketplace registrations accept a ref on `marketplace add` (`microsoft/hve-core` defaults to `main`, and `#release/stable`, `#release/prerelease`, or a published tag such as `#v4.0.0` select a specific branch or tag). Verify `.github/plugin/marketplace.json` on the selected ref before naming focused plugins, because release branches and older tags predating the flat plugin layout still list earlier plugin names until promoted.

Stable and PreRelease are also VS Code Marketplace extension channels publishing the root `plugin.json` component set (agents, instructions, and skills, without canvases or opt-in `hve-experimentation`). Published VSIX releases carry verifiable SLSA provenance, SPDX SBOM attestations, and Stable-only OpenVEX evidence. Plugins installed from `main`, a release branch, or a tag do not carry VSIX release attestations.

## Hooks

Plugin manifests declare no hooks, and `/hve-setup` does not copy hooks during repository adoption.

## Validation and Package Staging

Ordinary validation reads canonical `plugins/` sources without copying payloads. Extension preparation (`scripts/extension/Prepare-Extension.ps1`) reads root `plugin.json` fields (`agents`, `commands`, `rules`, and `skills`), writes them as VS Code `chatAgents`, `chatPromptFiles`, `chatInstructions`, and `chatSkills` contributions, refreshes `extension/package.json` and `extension/README.md`, and omits `extensions`.

Run these local-safe checks after changing distributable components:

```bash
npm run plugin:sync
npm run plugin:validate
npm run docs:generate:check
npm run test:ps -- -TestPath scripts/tests/plugins/
npm run test:ps -- -TestPath scripts/tests/extension/
```

## Owned Repository Copies

When a repository adopts an owned local copy with `/hve-setup`, the setup workflow resolves components from root `plugin.json` and copies the complete manifest so cross-skill and instruction references stay intact. It maps repository-relative `plugins/<pkg>/...` entries into `.github/` paths that Copilot discovers automatically without extra settings.

Schema version 2 in `.hve-tracking.json` records `selection.profile` and `selection.components`. Fresh copies record the `all` profile. Earlier installations that recorded `custom` upgrade to the complete manifest set so preloaded skills and instructions are not left out. See [Copy HVE Core Into Your Repository](../getting-started/install#copy-hve-core-into-your-repository) for the walkthrough.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
