---
title: Getting Started with HVE Core
description: Quick setup guide for using HVE Core Copilot customizations in your projects
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Getting Started with HVE Core"
pagination_label: Getting Started with HVE Core
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - github copilot
  - copilot plugin
  - setup
  - getting started
estimated_reading_time: 5
---

You have installed HVE Core. Here is how to put it to work.

You can invoke HVE Core skills immediately, and many tasks complete in a single
turn. Most of HVE Core's value comes from RPI (Research, Plan, Implement,
Review), a methodology that separates investigation, planning, execution, and
independent verification. Instead of asking AI to write code right away, you
research unknowns first, plan second, implement third, and review last.

This guide walks you through four steps, each building on the last:

| Step                                                   | What You Do                                                | Time    |
|--------------------------------------------------------|------------------------------------------------------------|---------|
| [First Interaction](first-interaction)                 | Invoke `/rpi` in Copilot Chat or CLI and see it respond    | 1 min   |
| [First Research](first-research)                       | Use `/rpi phase=research` on your own codebase             | 5 min   |
| [First Full Workflow](first-workflow)                  | Run a complete Research, Plan, Implement, and Review cycle | 20 min  |
| [Growing with HVE](../hve-guide/roles/new-contributor) | Progress through four milestones toward independent use    | Ongoing |

> [!TIP]
> Already comfortable with AI-assisted development? Skip to
> [First Full Workflow](first-workflow) or invoke
> [`/rpi`](../reference/skills/rpi/) for either a single phase
> (`phase=research`, `phase=plan`, `phase=implement`, `phase=review`, `phase=refine`, `phase=critique`, `phase=challenge`, or `phase=walkthrough`) or a full resumable lifecycle (`phase=full`). In VS Code with the plugin installed, use `/hve-core:rpi` (or `/hve-base:rpi` for the focused base plugin). For standalone code reviews of a PR, branch, or local diff, use `/code-review` (`/hve-core:code-review` in VS Code).

Need installation help? The [Installation Guide](install) covers every
route. The quickest is the
[Copilot plugin](methods/cli-plugins), which works in VS Code and
Copilot CLI.

Review [HVE Core Identity and Channels](packages) to choose a source channel or repository adoption.

## Troubleshooting

### Installation Issues

#### Agent or skill not available

* Confirm the chat uses the Copilot harness: Copilot appears at the start of the chat title. HVE Core does not support VS Code's Local harness
* Ensure GitHub Copilot is installed and you are signed in
* Run `Developer: Reload Window` from the Command Palette (`Ctrl+Shift+P` on Windows and Linux or `Cmd+Shift+P` on macOS)
* Check that HVE Core is installed: the plugin appears on the **Plugins** page of the Agent Customizations editor, or the extension shows as installed in the Extensions view
* Remember that plugin skills carry the plugin name prefix in VS Code, such as `/hve-core:rpi` or `/hve-base:rpi`

#### Copilot not discovering customizations

* Reload the window after you install, update, or edit HVE Core files, then start a new chat session
* For a clone listed in `.github/copilot/settings.json`, check that each path is a literal folder inside the checkout and that the workspace folder is trusted
* After a Copilot session shows HVE Core from your install route, remove `chat.*Locations` entries that point at HVE Core from an earlier setup, and keep only one install route

#### Git or clone errors

* Verify Git is installed: run `git --version` in terminal
* Check network connectivity to github.com
* See the [installation guide](install) for method-specific troubleshooting

## Optional Scripts

HVE Core includes utility scripts you may want to copy into your project:

| Script                                             | Purpose                                            |
|----------------------------------------------------|----------------------------------------------------|
| `scripts/linting/Validate-MarkdownFrontmatter.ps1` | Validate markdown frontmatter against JSON schemas |
| `scripts/linting/Invoke-PSScriptAnalyzer.ps1`      | Run PSScriptAnalyzer with project settings         |
| `scripts/security/Test-DependencyPinning.ps1`      | Check GitHub Actions for pinned dependencies       |

Copy the scripts you need to your project's `scripts/` directory and adjust paths as needed.

## Next Steps

* Start the journey: [Your First Interaction](first-interaction)
* Learn the [RPI Workflow](../rpi/) for complex tasks
* Browse [available skills](../reference/skills/) and [guard-isolated subagents](../reference/agents/) for the full catalog

## Design Thinking Path

For projects requiring user-centered requirements discovery before implementation:

* [Design Thinking Guide](../design-thinking/): Start here for a Design Thinking overview
* [Using Design Thinking](../design-thinking/dt-coach): Learn to run Design Thinking coaching with `/design-thinking`
* [DT to RPI Integration](../design-thinking/dt-rpi-integration): Transition from Design Thinking to RPI implementation

## See Also

* [Installation Guide](install): Every install route and how to choose one
* [MCP Configuration](mcp-configuration): Configure Model Context Protocol servers
* [Role Guides](../hve-guide/roles/): Find your role-specific guide

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
