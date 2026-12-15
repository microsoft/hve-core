---
title: Architecture Overview
description: HVE Core system design and component relationships
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Architecture Overview"
pagination_label: Architecture Overview
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
keywords:
  - architecture
  - system design
  - hve core
---

HVE Core provides a Copilot customization framework that enables teams to extend GitHub Copilot with project-specific context, workflows, and automation. The framework organizes reusable AI artifacts, development scripts, and documentation into a cohesive system that integrates with VS Code and GitHub workflows.

## System Architecture

The following diagram illustrates the primary components and their relationships:

```mermaid
graph TD
    accTitle: HVE Core System Component Architecture
    accDescr: The extension connects to agents, instructions, and skills, scripts provide linting, security, and plugin tooling, and documentation organizes guides and architecture references.
    EXT[Extension] --> AGENTS[Agents]
    EXT --> INSTRUCTIONS[Instructions]
    EXT --> SKILLS[Skills]
    SCRIPTS[Scripts] --> LINTING[Linting]
    SCRIPTS --> SECURITY[Security]
    SCRIPTS --> MANIFEST[Plugin Manifest]
    DOCS[Documentation] --> GUIDES[User Guides]
    DOCS --> ARCH[Architecture]
```

## Component Summary

| Component           | Location                   | Purpose                                                                                      |
|---------------------|----------------------------|----------------------------------------------------------------------------------------------|
| Plugins             | `plugins/`                 | Focused distributable plugin packages (`agents/`, `instructions/`, `skills/`, `extensions/`) |
| Extension           | `extension/`               | VS Code extension providing contribution points for AI artifacts                             |
| Scripts             | `scripts/`                 | PowerShell automation for linting, security validation, and manifest sync                    |
| Documentation       | `docs/`                    | User guides, architecture docs, and contribution guidelines                                  |
| GitHub Assets       | `.github/`                 | Workflows, marketplace catalog, issue templates, and repo-only AI artifacts                  |
| Dev Container       | `.devcontainer/`           | Codespaces and local container development environment                                       |
| Frontmatter Schema  | `scripts/linting/schemas/` | JSON schemas for AI artifact validation                                                      |
| GitHub Workflows    | `.github/workflows/`       | CI/CD pipelines for validation, security, and release automation                             |
| Access Control      | `.github/CODEOWNERS`       | Path-based review requirements and ownership                                                 |
| MCP Configuration   | `.mcp.json.sample`         | Sample MCP servers to copy into a workspace-root `.mcp.json`                                 |
| Plugin Manifest     | `plugin.json`              | Deterministic membership for the plugin and extension                                        |
| Test Infrastructure | `scripts/tests/`           | Pester test suites with fixtures and mocks                                                   |

## Core Subsystems

### Extension

The VS Code extension serves as the integration layer between HVE Core artifacts and the Copilot experience. It registers contribution points that allow Copilot to discover and use agents, instructions, and skills defined within the repository. The extension follows VS Code extension packaging conventions and includes its own README and license.

### Scripts

Automation scripts handle quality assurance and development workflows. The scripts directory organizes functionality into specialized subdirectories:

* Linting scripts validate markdown formatting, link integrity, YAML structure, and PowerShell code quality
* Security scripts verify dependency pinning and SHA staleness for workflow actions
* Plugin scripts synchronize and validate the canonical plugin manifest
* Library modules provide shared utilities like verified downloads

### Plugins

Root `plugin.json` defines the complete `hve-core` membership from canonical agents, instructions, distributable skills, and extensions discovered under `plugins/<pkg>/` (excluding opt-in `plugins/experimentation/`). `.github/plugin/marketplace.json` contains a locator to the repository root (`.`) for All and one locator per focused plugin (`"source": "./plugins/<pkg>"`).

Agent Plugins and the Copilot CLI install from those roots and resolve the repository README and LICENSE, while extension preparation uses root `plugin.json` membership for one VSIX with extension-owned metadata.

See [scripts/plugins/README.md](https://github.com/microsoft/hve-core/blob/main/scripts/plugins/README.md) for synchronization and validation commands.

### Documentation

User-facing documentation guides teams through installation, configuration, and effective use of the framework. The RPI (Researcher, Planner, Implementor) methodology documentation helps teams structure their AI-assisted development workflows. Contributing guides explain how to author AI artifacts that follow project conventions.

### GitHub Assets and Plugin Packages

The `.github/` directory contains workflow definitions, issue templates, the
marketplace catalog (`.github/plugin/marketplace.json`), and
repository-maintainer-only AI artifacts directly under
`.github/{agents,instructions,skills,extensions}/`. Distributable components
live in flat plugin packages under `plugins/<pkg>/` (for example,
`plugins/base/skills/rpi/` and `plugins/delivery/instructions/`). Instruction
files provide scoped workflow, documentation, and governance rules that Copilot
applies when working with matching files. Guard-isolated subagents under
`plugins/<pkg>/agents/` handle specialized read-only or draft-only tasks
dispatched by owning skills.

Skills package executable utilities with cross-platform scripts and domain-specific guidance. Each skill is self-contained with a `SKILL.md` file describing capabilities and usage patterns. User-invocable skills also run as slash commands, such as `/rpi phase=research` or `/code-review`, giving users reusable starting points for common operations. By convention, distributable skills live under `plugins/<pkg>/skills/<skill-name>/`.

### MCP Configuration

Copilot sessions read MCP servers from `.mcp.json` at the workspace root and from the user file `~/.copilot/mcp-config.json`. Both files hold a top-level `mcpServers` object. HVE Core ships `.mcp.json.sample` at its repository root with the WorkIQ and Figma servers. Copy it to `.mcp.json`, which this repository's `.gitignore` excludes, and keep the servers you use:

```json
{
  "mcpServers": {
    "figma": {
      "type": "http",
      "url": "https://mcp.figma.com/mcp"
    }
  }
}
```

Copilot includes a GitHub MCP server, so HVE Core does not configure a separate `github` server. Supply secrets through environment variables written as `${NAME}`. See [MCP Server Configuration](../getting-started/mcp-configuration) for server setup.

## Component Relationships

Components interact through well-defined boundaries. The extension registers contribution points for agents, instructions, and skills. VS Code forwards the extension's agents and skills to Copilot sessions, but the extension's instructions may not reach them. In a workspace, Copilot also discovers `.github/agents`, `.github/skills`, and `.github/instructions` at any folder depth, with no settings required.
Scripts operate independently of the extension but share configuration files like `PSScriptAnalyzer.psd1` and schema definitions in `scripts/linting/schemas/`.

Documentation references both the extension capabilities and script utilities, providing guidance on how to use each component effectively. The tracking directory (`.copilot-tracking/`) serves as a workspace for AI-assisted workflows, storing work item discoveries, plan artifacts, and change records that bridge human and AI collaboration.

GitHub workflows orchestrate script execution for continuous integration, running linting and security checks on pull requests. The extension packaging scripts prepare the VS Code extension for distribution, bundling required assets and generating the installable VSIX package.

## Further Reading

* [AI Artifacts Architecture](ai-artifacts.md) - How agents, skills, and instructions reach a Copilot session
* [Agentic Workflows](agentic-workflows) - End-to-end process flow for AI-driven issue triage, implementation, and review
* [Build Workflows](workflows.md) - GitHub Actions CI/CD pipeline architecture
* [Testing Architecture](testing.md) - PowerShell Pester test infrastructure

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
