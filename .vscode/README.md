---
title: VS Code Workspace Settings and MCP Servers
description: What the repository's VS Code settings configure and how to enable the sample MCP servers for Copilot sessions
author: Microsoft
ms.date: 2026-12-07
ms.topic: reference
keywords:
  - mcp
  - github copilot
  - vscode
  - configuration
estimated_reading_time: 4
---

## Workspace settings

`settings.json` sets formatting, the YAML and JSON schemas that validate frontmatter and planner state files, and commit message generation. Generated commit messages follow `.github/plugins/sdlc-git/skills/hve-core/git-commit/references/commit-message.md`, the same conventions the `/git-commit` skill uses.

For work in this checkout, VS Code uses `chat.agentFilesLocations` for agent folders (including subagents), `chat.agentSkillsLocations` for the folders containing skill directories, and `chat.instructionsFilesLocations` for rules. The settings include the conventional directories and the neutral topic roots under `.github/plugins/`.

These are VS Code settings, not Copilot CLI settings. From outside the checkout, use `copilot --plugin-dir /absolute/path/to/hve-core/.github/plugins/base skill list --json` to check a local topic without installing it. A mounted rule file does not establish automatic policy application.

For live cross-host testing across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without copying files, use the `/setup-local-dev` skill or `npm run plugin:local:install -- <plugin>` (see [Live local plugin testing](#live-local-plugin-testing)).

When adding or renaming a collection, update its matching setting. In another workspace choose one discovery route rather than loading both a clone and an installed plugin.

### Live local plugin testing

The repo-only `/setup-local-dev` skill and `npm run plugin:local:*` scripts register this checkout under a local directory-marketplace alias (`hve-core-local` by default) in user or repository Copilot settings, keeping `.vscode/settings.json`, `.github/plugin/marketplace.json`, and `plugin.json` untouched. Always place `--` before flags so npm forwards options such as `--dry-run`, `--json`, and `--scope` to the script:

```bash
# Preview and enable a focused plugin across all Copilot hosts while avoiding
# duplicates with .vscode/settings.json inside this hve-core checkout
npm run plugin:local:install -- hve-base --suppress-in-repo --dry-run
npm run plugin:local:install -- hve-base --suppress-in-repo

# Enable a local plugin only inside another repository for isolated testing
npm run plugin:local:install -- hve-base --scope repo --target /path/to/other-repo

# Inspect status, verify live CLI discovery, or remove the local registration
npm run plugin:local:list -- --json
npm run plugin:local:verify -- hve-base --target /path/to/other-repo
npm run plugin:local:marketplace:remove -- --restore-published
```

Add `--disable-published` with `install` when published `hve-core` plugins are also enabled, and add `--self-contained` with `--scope repo` to keep all entries inside the target repository's gitignored `.github/copilot/settings.local.json`. For workflow tradeoffs and upstream host caveats, see [Copilot Plugin](../docs/getting-started/methods/cli-plugins.md#install-from-a-clone-or-branch).

## MCP servers

MCP servers are off by default. `.mcp.json.sample` at the repository root lists the servers some HVE Core agents use, in the portable format that Copilot sessions read from `.mcp.json` at the workspace root. To turn them on, copy the sample to `.mcp.json` and delete the servers you don't need. `.gitignore` excludes `.mcp.json`, so your copy stays out of commits.

| Server   | Transport                          | Used by                                                                      |
|----------|------------------------------------|------------------------------------------------------------------------------|
| `workiq` | stdio through `npx`, needs Node.js | Meeting Analyst, Engagement Report Generator, and optional RAI Planner steps |
| `figma`  | HTTP, signs in with OAuth          | The DT Coach's Figma export                                                  |

Copilot includes a GitHub MCP server, so the sample has no `github` entry. Agents whose tools lists name `github/<tool>` use the built-in server. The Azure DevOps backlog agents need an Azure DevOps MCP server that you configure yourself; see [MCP configuration](../docs/getting-started/mcp-configuration.md).

## Credentials

Keep tokens out of `.mcp.json`. When a server needs a secret, reference an environment variable as `${NAME}` in its `env` values or HTTP headers, and set the variable in the environment where VS Code runs. The portable format has no `${input:...}` prompts, and VS Code does not forward servers that use them from `.vscode/mcp.json` to Copilot sessions.

## References

* [MCP configuration reference](https://code.visualstudio.com/docs/agents/reference/mcp-configuration)
* [Migrate customizations to the Copilot harness](https://code.visualstudio.com/docs/agent-customization/migrate-customizations)
* [GitHub MCP Server](https://github.com/github/github-mcp-server)

---

*🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
