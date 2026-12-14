# {{DISPLAY_NAME}}

> {{DESCRIPTION}}

{{BODY}}

## Included Artifacts

{{ARTIFACTS}}

## Getting Started

After installing this extension, its skills, non-user-invocable subagents, and instructions are available in VS Code for GitHub Copilot:

1. **Run skills** as `/` slash commands in Copilot Chat (for example, `/rpi phase=research` or `/code-review`), or let Copilot load them automatically when relevant
2. **Subagents** shipped in this extension are non-user-invocable (`user-invocable: false`). Skills dispatch them automatically for isolated review, verification, or drafting tasks. They do not appear in the Copilot Chat agent picker, and this extension ships no top-level agents
3. **Instructions and canvases:** Bundled instruction files may not reach every
   Copilot Chat host session automatically, and this VSIX does not package live
   canvases (`hve-core-rpi-workflow`, `hve-core-session-log`,
   `hve-core-code-review`) or opt-in experimental skills
   (`hve-experimentation`). If you rely on live canvases or plugin-delivered
   instructions, install the
   [`hve-core` plugin](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/methods/cli-plugins.md)
   instead, and use one install route at a time

### Post-Installation Setup

Some skills create workflow artifacts in your project directory. See the [installation guide](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/install.md#post-installation-update-your-gitignore) for recommended `.gitignore` configuration and other setup details.

## HVE Core Identity and Channels

This extension contains the complete active non-experimental HVE Core VSIX component set (skills, non-user-invocable subagents, and instructions, excluding live canvases and opt-in experimental skills).

Review channel ownership, release assurance, and selective clone adoption:

[HVE Core Identity and Channels](https://github.com/microsoft/hve-core/blob/main/docs/getting-started/packages.md)

## Pre-release Channel

HVE Core publishes the same complete component set on two release channels:

| Channel     | Description                                         | Membership        |
|-------------|-----------------------------------------------------|-------------------|
| Stable      | Promoted release cadence                            | Complete manifest |
| Pre-release | Early access to changes ahead of the next promotion | Complete manifest |

Both channels ship identical content. They differ in version, cadence, release source, and Marketplace channel behavior.

To install the pre-release version, select **Install Pre-Release Version** from the extension page in VS Code.

## Requirements

* VS Code version 1.106.1 or higher
* GitHub Copilot extension

## License

MIT License - see [LICENSE](LICENSE) for details

## Support

For issues, questions, or contributions, visit the [GitHub repository](https://github.com/microsoft/hve-core).
