# HVE Core Identity and Channels

Compare what each plugin and VS Code extension includes and which releases have attestations. HVE Core publishes one marketplace (`hve-core`) for Copilot plugins and one Visual Studio Marketplace extension (`ise-hve-essentials.hve-core`).

## Choose Your Scope

On `main`, the marketplace offers `hve-core` (All), [core focused plugins](../plugins/hve-core#choose-a-plugin) (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), and optional `hve-experimentation`. Install either All or selected core focused plugins, not both. Optional `hve-experimentation` is excluded from All and the VSIX and can coexist with either setup. No common companion plugin is required to use a focused plugin.

Root `plugin.json` lists every distributable non-experimental component for All and is the sole input to `ise-hve-essentials.hve-core`. Each marketplace entry points to its own manifest. Focused plugins do not produce separate VSIX packages.

## Copilot Plugin Sources

In Copilot CLI, `copilot plugin marketplace add` accepts `microsoft/hve-core` (default `main`) as well as `owner/repo#ref` selectors for release branches and tags. Every source registers under the `hve-core` marketplace alias:

| Source selector                              | Catalog behavior                                                                              | Release attestation |
|----------------------------------------------|-----------------------------------------------------------------------------------------------|---------------------|
| `microsoft/hve-core`                         | Follows `main` and carries the current flat plugin catalog                                    | None                |
| `microsoft/hve-core#release/stable`          | Follows the moving Stable release branch (currently carries an older catalog until promotion) | None                |
| `microsoft/hve-core#release/prerelease`      | Follows the moving Prerelease branch (currently carries an older catalog until promotion)     | None                |
| `microsoft/hve-core#v4.0.0` (or another tag) | Stays fixed at that published `v<version>` or `prerelease-v<version>` tag                     | None                |

Use `main` to follow the current guides and flat catalog names. Before you remove your current marketplace, check `.github/plugin/marketplace.json` on the destination branch or tag. Match the plugins you need by description.

After registering the source, run `copilot plugin marketplace browse hve-core`. For All on `main`, Stable, or `v4.0.0`, run `copilot plugin install hve-core@hve-core`. If the catalog lists `hve-core-all` as the full bundle, as the current Prerelease branch does, run `copilot plugin install hve-core-all@hve-core` instead. Check the result with `copilot plugin list`. A plugin loaded from source has no release attestation, even when registered against a release branch or tag.

In GitHub Copilot App and VS Code UI marketplace dialogs, add `microsoft/hve-core`. Keep CLI `#ref` syntax separate from UI claims unless your client explicitly supports ref selectors.

## VS Code Extension Channels

The extension is published to the Visual Studio Marketplace in Stable and PreRelease channels. Both carry the same components under the same identity, `ise-hve-essentials.hve-core`, and differ in version and cadence. PreRelease uses odd minor versions and Stable uses even minor versions, so Stable can lag PreRelease and newer `main` content.

This numbering describes how releases are published, not how VS Code selects or updates a channel. Verify that skills remain available after switching channels on the extension page.

Release workflows promote source from `main` to `release/prerelease` and then to `release/stable`. A promotion merge creates no tag. Release-please opens a managed pull request on the target branch, and merging it creates the channel's `prerelease-v<version>` or `v<version>` tag and draft release. Release branches, tags, and published releases hold release history, and PreRelease publication does not sync versions or `CHANGELOG.md` back into `main`.

Maintainers create each release branch before its first release, as described in [Starting the Release Channels](../contributing/release-process#starting-the-release-channels).

When the release workflow publishes a channel release, it runs review and release gates, packages one VSIX from that exact tag, attaches SLSA provenance and SPDX SBOM attestations, and verifies provenance. Stable releases also publish OpenVEX evidence. That release assurance applies only to the published VSIX, not to plugins installed from source. See [SBOM and Provenance Verification](../security/sbom-verification).

## What's included

Each VSIX packages whatever root `plugin.json` declares at its tagged commit, and choosing a channel never filters membership. On `main` (for future VSIX releases), root `plugin.json` includes tracked non-experimental artifacts under `plugins/` (excluding opt-in `hve-experimentation` and skills with a top-level noncommercial license qualifier) and ships `/hve-setup`.

The currently published `v4.0.0` Stable VSIX was tagged before the `plugins/` consolidation on `main`, so it still ships experimental skills such as `caveman`, `mural`, and `copilot-otel-metrics`, pre-consolidation skill names, and `/hve-core-installer` instead of `/hve-setup`.

## Copilot Marketplace Registration

[Install the Plugin](install#install-the-plugin) and [Copilot Plugin](methods/cli-plugins) cover registration, updates, and switching between branches or tags. To move an existing registration to another ref, follow [Replace an Earlier Registration](methods/cli-plugins#replace-an-earlier-registration).

## Repository Adoption

For a repository-owned copy, invoke `/hve-setup` (or `/hve-core-installer` on the currently published `v4.0.0` Stable VSIX) to copy every component declared by root `plugin.json`. Schema version 2 records `selection.profile` and `selection.components`, does not assign package ownership, and copies no hooks.

## After Installation

With the plugin installed:

1. Consolidated skills appear as slash commands and through model discovery. In Copilot CLI, invoke a skill from your installed package directly (`/rpi`, `/backlog`, `/requirements`, `/security`, or `/caveman`). In GitHub Copilot App, choose the skill in chat. In VS Code, plugin skills use the `/<plugin>:<skill>` prefix (for example `/hve-core:rpi` or `/hve-delivery:backlog`). See [Check That It Works](install#check-that-it-works).
2. Copilot can select skills automatically unless `disable-model-invocation: true` is set. Invoke manual skills explicitly by name (`investigation`, plus the opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`).
3. Guard-isolated specialist subagents (`evidence-collector`, `outlook-drafter`, `privacy-control-assessor`, `rai-governance-assessor`, `cve-reachability-assessor`, `security-assessor`, and `security-verifier`) declare `user-invocable: false` and are dispatched by owning skills for narrowly delegated tasks. For example, `evidence-collector` reads telemetry and logs for `/investigation`, and `outlook-drafter` creates an approved HTML draft for `/engagement-reporting`.
4. The manifest includes path-scoped instruction rules. Whether a client applies a rule automatically when its `applyTo` pattern matches depends on the host.

The VS Code extension delivers the skills and subagents from its tagged commit's root `plugin.json` to Copilot sessions (future builds from `main` match All without opt-in experimental skills, while the currently published `v4.0.0` Stable VSIX predates consolidation and still includes experimental skills and `/hve-core-installer`), but its instructions may not reach sessions and it omits canvases. See [Use the VS Code Extension](install#use-the-vs-code-extension).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
