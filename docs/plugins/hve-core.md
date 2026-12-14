---
title: HVE Core
description: Complete HVE Core plugin identity, distribution channels, membership policy, and capability inventory
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - package
  - hve core
  - foundation
---

Install `hve-core` for **All**, or install one or more focused plugins if you need only their workflows. All includes every core focused plugin (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`). Opt-in experimental skills live separately in [`hve-experimentation`](hve-experimentation) and are excluded from All and the VSIX.

> [!CAUTION]
> HVE Core evolves quickly. Evaluate these assets as adaptable engineering patterns, review changes before adoption, and use the VS Code extension or a pinned clone when reproducible, release-gated source is required. The plugin tracks `main` in both VS Code and Copilot CLI, and `main` has no release gate or release attestation.

Root `plugin.json` owns complete non-experimental membership and is the only source of contributions for the VSIX. The marketplace catalog points to six roots (All, four core focused plugins, and opt-in `hve-experimentation`). Each focused manifest lists only descendants of its own root under `.github/plugins/`, while All references the same tracked non-experimental files. A recommendation pairs useful workflows, not installation dependencies.

## Choose a Plugin

| What you need                                                                                  | Exact CLI install name          |
|------------------------------------------------------------------------------------------------|---------------------------------|
| All HVE Core workflows (excluding opt-in experimental skills)                                  | `hve-core@hve-core`             |
| [RPI, HVE Builder, HVE Setup, code review, and canvases](hve-base)                             | `hve-base@hve-core`             |
| [Git workflows, backlogs, documentation, and investigation](hve-delivery)                      | `hve-delivery@hve-core`         |
| [Requirements, architecture, Design Thinking, UX, data, reporting, and media](hve-planning)    | `hve-planning@hve-core`         |
| [Security, supply chain/VEX, privacy, Responsible AI, and accessibility](hve-trust-and-safety) | `hve-trust-and-safety@hve-core` |
| [Opt-in experimental skills (Mural, OTel, Caveman, Demo Setup)](hve-experimentation)           | `hve-experimentation@hve-core`  |

Use **All or core focused plugins**, not both. Opt-in `hve-experimentation` is excluded from All and can coexist with either All or core focused plugins. Copilot CLI keeps independent installations. With All and a core focused plugin installed together, the same skill can appear twice and a bare invocation can be ambiguous. A qualified name such as `hve-base:rpi` selects the intended one.

The VS Code extension's Stable and PreRelease channels contain the same complete agents, instructions,
and skills. Channel selection changes source ownership, cadence, version,
release assurance, and VS Code Marketplace behavior, not membership. Canvases
ship only in the Copilot plugin, because the VSIX has no canvas contribution point.

The plugin has one registration, `microsoft/hve-core`, which tracks `main` in both VS Code and Copilot CLI. There are no PreRelease or Stable plugin channels. The extension's PreRelease follows a reviewed promotion from `main` to `release/prerelease`, and Stable follows a reviewed promotion from `release/prerelease` to `release/stable`.

Release workflows package one VSIX from an exact release tag and bind it to its source SHA with SPDX and provenance attestations. Stable also publishes OpenVEX.

## Install and Select

In VS Code, open the Agent Customizations editor, select **Plugins**, add the `microsoft/hve-core` marketplace, and install `hve-core`. A Copilot chat session accepts the same steps as commands: `/plugin marketplace add microsoft/hve-core`, then `/plugin install hve-core@hve-core`. From Copilot CLI, register the marketplace and install the plugin:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-core@hve-core
```

VS Code also discovers plugins that Copilot CLI installs, and it shows the plugin's skills with the plugin name as a prefix, such as `/hve-core:rpi`.

Install the extension as `ise-hve-essentials.hve-core` for the complete VSIX. A shipped rule file is not proof that the host applies it automatically. For a repository-owned copy, use `hve-setup` from `hve-base` or All to copy its supported components. The installer records `selection.profile` and `selection.components` in `.hve-tracking.json` and does not copy hooks.

Contributors developing or testing unpublished changes to All or any focused plugin from a local `hve-core` checkout can run `/setup-local-dev` or `npm run plugin:local:install -- <plugin>` to load plugins live across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without altering `.github/plugin/marketplace.json` or `plugin.json`. See [Live Directory Marketplace](../getting-started/methods/cli-plugins#live-directory-marketplace).

The full repository-relative path inventory remains machine-readable in root `plugin.json`. Agent, instruction, and skill reference pages are available under `docs/reference/`.

## Component Inventory

The source conventions below are relative to `.github/` for All-only components or `.github/plugins/<topic>/` for a focused topic.

| Component kind    | Manifest field | Source convention                                   |
|-------------------|----------------|-----------------------------------------------------|
| Agents            | `agents`       | `agents/<collection>/**/*.agent.md`                 |
| Instructions      | `rules`        | `instructions/<collection>/**/*.instructions.md`    |
| Skills            | `skills`       | `skills/<collection>/<skill>/SKILL.md`              |
| Canvas extensions | `extensions`   | `extensions/<collection>/<extension>/extension.mjs` |

The `commands` field is empty. The Copilot harness does not load prompt files, so HVE Core ships none, and its slash commands are user-invocable skills. The `extensions` field lists package folders, such as `.github/plugins/base/extensions/hve-core`, and the host loads each extension folder inside them.

### Canvases

`hve-base` and All (`hve-core`) ship the Session Log canvas (`hve-core-session-log`), the RPI Workflow canvas (`hve-core-rpi-workflow`), and the Code Review canvas (`hve-core-code-review`).

The Session Log canvas (`hve-core-session-log`) lists the Copilot sessions recorded on your machine and shows the selected session as a live, navigable log: system prompt, prompts, responses and reasoning, tool calls with their arguments and results, model and context usage, skills, instructions, and each subagent as its own log. It opens on the current session and refreshes while visible.

The RPI Workflow canvas (`hve-core-rpi-workflow`) shows an RPI session from your workspace's `.copilot-tracking/` folder phase by phase, or a sample session with made-up data. You read research and plans and suggest edits to them, answer the agent's decisions and see how it understood your answers, ask for more research, watch implementation and its discoveries, and work through review findings and follow-ups.
For a real session, it follows the RPI files while it is open and shows every loop in the session folder (`.copilot-tracking/rpi-sessions/<date>/<session>/`). It moves to the running loop in the same panel, and you can switch to any loop or to another session.
It also lists the local Copilot sessions with RPI work in a session picker, on the Not connected page and in the session menu, and you can show one here or open its canvas in a new panel. Input you send from another session's task goes to that session's agent through its canvas, or, when that canvas does not take it, through this chat's agent.
The canvas never changes the files. What you add waits until you open Review and send, which lists every item to check, edit, or discard and shows the exact message before it reaches your chat; the agent then updates the files.
The `/rpi` skill opens the canvas on its session when the host offers it and treats what you send from it as your direction.
The [RPI Workflow Canvas](../rpi/rpi-workflow-canvas) guide shows how to use it, with screenshots from a real session.

Canvases are an experimental Copilot feature. They render in the GitHub Copilot app, in the Copilot CLI with experimental extensions turned on, and in VS Code when `chat.canvases.enabled` is on for a Copilot harness session.
Ask the agent to open a canvas by name, or open it from the host's canvas list.
See the [Session Log README](https://github.com/microsoft/hve-core/blob/main/.github/plugins/base/extensions/hve-core/session-log/README.md), the [RPI Workflow README](https://github.com/microsoft/hve-core/blob/main/.github/plugins/base/extensions/hve-core/rpi-workflow/README.md), and the [Code Review canvas guide](../agents/code-review/canvas) for actions, data, and privacy details.

### Capability Areas

The complete plugin includes:

* RPI lifecycle coordination, research, planning, implementation, review, and walkthroughs
* HVE Builder authoring, review, validation, and Vally conformance support
* Code review for pull requests, branches, commits, local changes, and selected code backed by one immutable snapshot and the Code Review canvas
* Eight distributable workflow and governance instructions (`copilot-tracking`, `copilot-tracking-location`, `hve-builder`, `backlog-guardrails`, `markdown`, `writing-style`, `telemetry-overlay`, and `vex-standards`)
* Security, TM7 threat-model generation, supply-chain security, privacy, accessibility, and Responsible AI planning and review
* Outcome hypotheses, business requirements, product requirements, architecture decisions, performance, proposal and RFP responses, and backlog workflows
* Azure DevOps, GitHub, GitLab, and Jira integrations
* Source-grounded engagement reporting, review, Council critique, and optional
  Outlook draft creation
* Design Thinking, UX, data science, experimentation, diagrams, voice-over, and demo media tooling
* Documentation authoring, release workflows, Git operations, and local
  telemetry foundations
* Session Log canvas for reading Copilot sessions, tool calls, and subagents
  as a live log
* RPI Workflow canvas for following and steering the workspace's RPI sessions
  phase by phase

### Membership Policy

`npm run plugin:sync` includes tracked package-scoped agents, instructions, skills, and canvas extensions under `.github/plugins/<topic>/` (excluding opt-in plugins such as `hve-experimentation` from root `plugin.json` and the VSIX).
A skill is included when `<plugin>/skills/<collection>/<skill>/SKILL.md` is tracked and its top-level license has no noncommercial qualifier.
Extension package containers under `.github/plugins/<topic>/extensions/<package>` are included when a tracked `extension.mjs` exists.

Extension folders placed directly under `.github/extensions/` are repository-only project extensions and stay out of the plugin.

Repository-root artifacts without a package segment (including repository-only contributor skills directly under `.github/skills/<skill>/` such as `setup-local-dev`) are repository-specific and excluded from plugin manifests and the VSIX. The manifest is unique and ordinal-sorted and declares no hooks. `npm run plugin:validate` checks this membership without writing.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
