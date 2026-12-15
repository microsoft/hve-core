---
title: VS Code Workspace Settings and MCP Servers
description: What the repository's VS Code settings configure and how to enable the sample MCP servers for Copilot sessions
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - mcp
  - github copilot
  - vscode
  - configuration
estimated_reading_time: 4
---

## Workspace settings

`settings.json` sets formatting, the YAML and JSON schemas that validate frontmatter, ADR configs, and planner state files, and commit message generation. Generated commit messages follow `.github/plugins/delivery/skills/git/git-workflow/references/commit-message.md`, the same conventions the `/git-workflow` skill uses.

For work in this checkout, VS Code uses `chat.agentFilesLocations` for agent folders (including subagents), `chat.agentSkillsLocations` for the folders containing skill directories, and `chat.instructionsFilesLocations` for rules. The settings include the repo-only `.github/{agents,instructions,skills}` folders and the four core focused plugin roots (`base`, `delivery`, `planning`, and `security`) under `.github/plugins/`. The opt-in `experimentation` plugin is excluded by default.

These are VS Code settings, not Copilot CLI settings. From outside the checkout, use `copilot --plugin-dir /absolute/path/to/hve-core/.github/plugins/base skill list --json` to check a local topic without installing it. A mounted rule file does not establish automatic policy application.

For live cross-host testing across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without copying files, use the `/setup-local-dev` skill or `npm run plugin:local:install -- <plugin>` (see [Live local plugin testing](#live-local-plugin-testing)).

When adding or renaming a collection, update its matching setting. In another workspace choose one discovery route rather than loading both a clone and an installed plugin.

### Live local plugin testing

The repo-only `/setup-local-dev` skill and `npm run plugin:local:*` scripts register this checkout under a local `hve-core-local` directory-marketplace alias in user or repository Copilot settings, keeping `.vscode/settings.json`, `.github/extensions/`, `.github/plugin/marketplace.json`, and `plugin.json` untouched.

To avoid duplicating agents, skills, and canvases inside VS Code when `.vscode/settings.json` is active in this checkout, either pass `--suppress-in-repo` with user-scope installs (`npm run plugin:local:install -- hve-base --suppress-in-repo`) or scope activation to another repository (`npm run plugin:local:install -- hve-base --scope repo --target /path/to/other-repo`). Always place `--` before flags when using `npm run`.

For the full command sequence, `--disable-published` options, and upstream host caveats, see [Live Directory Marketplace](../docs/getting-started/methods/cli-plugins.md#live-directory-marketplace).

## MCP servers

MCP servers are off by default. `.mcp.json.sample` at the repository root lists the servers some HVE Core agents use, in the portable format that Copilot sessions read from `.mcp.json` at the workspace root. To turn them on, copy the sample to `.mcp.json` and delete the servers you don't need. `.gitignore` excludes `.mcp.json`, so your copy stays out of commits.

| Server   | Transport                          | Used by                                                                   |
|----------|------------------------------------|---------------------------------------------------------------------------|
| `workiq` | stdio through `npx`, needs Node.js | `engagement-reporting` skill and optional `responsible-ai` planning steps |
| `figma`  | HTTP, signs in with OAuth          | `design-thinking` skill's Figma export                                    |

Copilot includes a GitHub MCP server, so the sample has no `github` entry. Workflows that reference `github/<tool>` use the built-in server. Azure DevOps workflows in the `backlog` skill need an Azure DevOps MCP server that you configure yourself; see [MCP configuration](../docs/getting-started/mcp-configuration.md).

## Credentials

Keep tokens out of `.mcp.json`. When a server needs a secret, reference an environment variable as `${NAME}` in its `env` values or HTTP headers, and set the variable in the environment where VS Code runs. The portable format has no `${input:...}` prompts, and VS Code does not forward servers that use them from `.vscode/mcp.json` to Copilot sessions.

## References

* [MCP configuration reference](https://code.visualstudio.com/docs/agents/reference/mcp-configuration)
* [Migrate customizations to the Copilot harness](https://code.visualstudio.com/docs/agent-customization/migrate-customizations)
* [GitHub MCP Server](https://github.com/github/github-mcp-server)

---

*🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
