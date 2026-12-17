# VS Code Extension Installation

The HVE Core extension (`ise-hve-essentials.hve-core`) installs HVE Core from the Visual Studio Marketplace with Stable and PreRelease channels. VS Code forwards the extension's skills and delegated subagents to Copilot chat sessions. Published VSIX builds carry SLSA provenance and SPDX SBOM attestations, and Stable also publishes OpenVEX evidence. See [SBOM and Provenance Verification](../../security/sbom-verification).

The extension omits canvases and opt-in `hve-experimentation`, and its instructions may not reach Copilot sessions. Choose the [Copilot Plugin](cli-plugins) when you need canvases, path-specific instructions, or experimental skills.

## When to Use This Method

Use the VS Code Extension when:

* You manage editor tools through the Visual Studio Marketplace
* You require attested Stable or PreRelease VSIX packages
* You rely on core HVE Core skills and delegated subagents without canvases
* You do not need to modify HVE Core components locally

Consider alternatives when:

* You need canvases, path-specific instructions in Copilot sessions, or opt-in `hve-experimentation`: [Copilot Plugin](cli-plugins)
* Your repository should own and customize HVE Core files: [Copy HVE Core Into Your Repository](../install#copy-hve-core-into-your-repository) or [Git-Ignored Folder](git-ignored)
* Your team needs commit-pinned version control in Git: [Git Submodule](submodule)
* You are contributing to HVE Core or testing an unpublished branch: [Peer Directory Clone](peer-clone)

## How It Works

The extension ships the non-experimental HVE Core component set from root `plugin.json` (excluding opt-in `hve-experimentation` and canvases). Stable and PreRelease use the same extension ID (`ise-hve-essentials.hve-core`) and package identical component kinds from their tagged commits, differing in version, cadence, and release timing.

```text
VS Code
├── HVE Core extension (from the Visual Studio Marketplace)
│   ├── plugins/*/agents/         # Delegated subagents forwarded to Copilot sessions
│   ├── plugins/*/skills/         # Consolidated skills forwarded to Copilot sessions
│   └── plugins/*/instructions/   # May not reach Copilot sessions
└── Copilot chat sessions use the forwarded skills and subagents
```

## Quick Start

### Option 1: Install from the Visual Studio Marketplace

1. Open VS Code and open the Extensions view (`Ctrl+Shift+X`).
2. Search for "HVE Core" or open the [HVE Core Marketplace listing](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core).
3. Select **Install** for Stable. On the extension page, choose **Switch to Pre-Release Version** for prerelease builds.

### Option 2: Install from Command Line

```bash
code --install-extension ise-hve-essentials.hve-core
```

### Option 3: Install Using VS Code Insiders

```bash
code-insiders --install-extension ise-hve-essentials.hve-core
```

## Verification

1. Open GitHub Copilot Chat (`Ctrl+Alt+I`). New chat sessions use the Copilot harness by default.
2. Type `/` and confirm consolidated HVE Core skills such as `/rpi`, `/code-review`, `/documentation`, and `/architecture` appear.

If you switch to another route later, such as the plugin, uninstall the extension first so skills and subagents do not appear twice.

## Post-Installation (Optional)

Add `.copilot-tracking/` to your project's `.gitignore`. Skills write working artifacts there for every install route, including the extension. See [Update Your .gitignore](../install#post-installation-update-your-gitignore).

## Included Components

The extension packages non-experimental distributable skills, delegated subagents, and instruction files from root `plugin.json` (opt-in `hve-experimentation` and canvases are plugin-only):

| Component           | Examples                                                                                                            | Reaches Copilot sessions |
|---------------------|---------------------------------------------------------------------------------------------------------------------|--------------------------|
| Core skills         | `/rpi`, `/code-review`, `/hve-builder`, `/hve-setup`                                                                | Yes                      |
| Domain skills       | `/git-workflow`, `/backlog`, `/documentation`, `/architecture`, `/requirements`, `/security`                        | Yes                      |
| Delegated subagents | `evidence-collector`, `outlook-drafter`, `security-assessor`, `privacy-control-assessor`, `rai-governance-assessor` | Yes                      |
| Instructions        | `markdown`, `writing-style`, `copilot-tracking`, `hve-builder`, `backlog-guardrails`, `vex-standards`               | May not                  |

HVE Core no longer ships prompt files. [Retired Prompt Commands](../package-migration#retired-prompt-commands) maps each former prompt command to its replacement.

## Updating

VS Code updates Marketplace extensions automatically by default. You can also open the Extensions view, find "HVE Core", and select **Update**. To switch channels, choose **Switch to Pre-Release Version** (or **Switch to Release Version**) on the extension page, then confirm skills still appear in a new Copilot chat session.

See [VS Code Extension Channels](../packages#vs-code-extension-channels) for how Stable and PreRelease releases are promoted, tagged, and attested.

## Tradeoffs

| Aspect                           | Behavior                                                                                               |
|----------------------------------|--------------------------------------------------------------------------------------------------------|
| Release attestations             | Published VSIX builds carry SLSA provenance and SPDX SBOM attestations (Stable also publishes OpenVEX) |
| Marketplace management           | Install, update, and switch channels in Extensions view without changing your repository               |
| Instructions in Copilot sessions | May not reach Copilot chat sessions                                                                    |
| Canvases                         | Not included (use the Copilot Plugin for RPI Workflow, Code Review, and Session Log canvases)          |
| Customization                    | Cannot modify packaged components locally                                                              |
| Version pinning                  | Follows the latest published release on the selected channel                                           |

## Common Scenarios

| Scenario                      | Recommended flow                                                                                                                                                     |
|-------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Personal editor setup         | Install from the Marketplace and invoke `/rpi phase=plan`, `/rpi phase=full`, or `/code-review`                                                                      |
| Multi-machine developer       | Enable VS Code Settings Sync so the extension installs across synced machines                                                                                        |
| Team onboarding               | Share the Marketplace link, or commit plugin defaults in `.github/copilot/settings.json` ([Offer the Plugin to Your Team](../install#offer-the-plugin-to-your-team)) |
| Moving to local customization | Run `/hve-setup` to copy components into `.github/`, then uninstall the extension to avoid duplicates                                                                |

## Troubleshooting

See [Troubleshooting](../troubleshooting) for all install routes. Specific checks for the extension:

* If skills are missing, confirm HVE Core is enabled in the Extensions view and that you are signed in to GitHub Copilot, then follow [Extension Not Loading After Install](../troubleshooting#extension-not-loading-after-install). The extension runs no code and has no output channel.
* If you rely on path-specific instructions or canvases, uninstall the extension, install the [Copilot Plugin](cli-plugins), and reload the window.
* If skills or subagents appear twice, keep one install route. See [Duplicate Agents from More Than One Install Route](../troubleshooting#duplicate-agents-from-more-than-one-install-route).

### Update Not Appearing

1. In the Extensions view, open **More Actions** (`...`) and select **Check for Extension Updates**.
2. Find "HVE Core" and select **Update**.

## MCP Configuration or Repository Copies

The extension includes `/hve-setup`. Invoke `/hve-setup` when you want curated `.mcp.json` setup, help comparing install routes, or a repository-owned copy of HVE Core under `.github/`.

| Capability                 | HVE Core Extension | `/hve-setup` Skill                          |
|----------------------------|--------------------|---------------------------------------------|
| Managed component delivery | Yes                | Copies components into your repository      |
| MCP server templates       | No                 | Generates curated `.mcp.json` entries       |
| Repository-owned files     | No                 | Copies subagents, instructions, and skills  |
| Install route guidance     | No                 | Compares plugin, clone, and settings routes |

> [!NOTE]
> `/hve-setup` runs as a skill inside any Copilot conversation. There is no separate installer agent or extension ID.

## Migration Guide

For retired plugin or extension IDs, see [Migrate to the HVE Core Identity](../package-migration). VS Code does not transfer settings or state automatically between different extension IDs.

### From a Clone to the Extension

1. Remove HVE Core entries added for the clone, such as legacy `chat.*Locations` settings or folder entries in `.github/copilot/settings.json`.
2. Uninstall any plugin installed from the local clone path.
3. Optionally delete the clone.
4. Install `ise-hve-essentials.hve-core` using Quick Start above.
5. Reload the window and confirm skills appear in Copilot Chat.

### From the Extension to the Plugin

1. Uninstall the extension from the Extensions view.
2. Install the [Copilot Plugin](cli-plugins).
3. Reload the window and confirm skills appear in Copilot Chat.

## Next Steps

* Run the planning decision walkthrough in [Your First Full Workflow](../first-workflow)
* Compare every option in [Compare Setup Methods](./#compare-setup-methods)
* Verify a published VSIX release in [SBOM and Provenance Verification](../../security/sbom-verification)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
