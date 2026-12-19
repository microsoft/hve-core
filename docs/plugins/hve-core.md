# HVE Core

Install `hve-core` for **All**, or install focused plugins if you need only specific workflows. All includes every core focused plugin (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`). Opt-in experimental skills live separately in [`hve-experimentation`](hve-experimentation) and are excluded from All and the VSIX.

> [!CAUTION]
> HVE Core changes quickly. Review the workflows before relying on them in production. A plugin installed from source has no release attestation, even when registered against a release branch or tag. For an attested release build, install the VS Code extension from the Visual Studio Marketplace.

The VS Code extension uses root `plugin.json` to decide what to package. The marketplace lists All, the core focused plugins, and optional `hve-experimentation`. Each focused manifest lists only descendants of its own folder under `plugins/`, while All references the same tracked non-experimental files. Pairings between focused plugins are recommendations, not installation dependencies.

## Choose a Plugin

| What you need                                                                                  | Exact CLI install name          |
|------------------------------------------------------------------------------------------------|---------------------------------|
| All HVE Core workflows (excluding opt-in experimental skills)                                  | `hve-core@hve-core`             |
| [RPI, HVE Builder, HVE Setup, code review, and canvases](hve-base)                             | `hve-base@hve-core`             |
| [Git workflows, backlogs, documentation, and investigation](hve-delivery)                      | `hve-delivery@hve-core`         |
| [Requirements, architecture, Design Thinking, UX, data, reporting, and media](hve-planning)    | `hve-planning@hve-core`         |
| [Security, supply chain/VEX, privacy, Responsible AI, and accessibility](hve-trust-and-safety) | `hve-trust-and-safety@hve-core` |
| [Opt-in experimental skills (Mural, OTel, Caveman, Demo Setup)](hve-experimentation)           | `hve-experimentation@hve-core`  |

Use **All or core focused plugins**, not both. Opt-in `hve-experimentation` is excluded from All and can coexist with either setup. With All and a core focused plugin installed together, shared skills appear twice and a bare invocation can become ambiguous. A qualified name such as `hve-base:rpi` selects the intended one.

### Compose Focused Plugins

Combine focused plugins to match your team's scope without installing All:

* Core delivery loop: install `hve-base@hve-core` for `/rpi` and `/code-review` together with `hve-delivery@hve-core` for `/git-workflow`, `/backlog`, `/documentation`, and `/investigation`.
* Architecture and requirements: add `hve-planning@hve-core` for `/requirements`, `/architecture`, `/design-thinking`, `/ux-design`, data workflows, engagement reporting, and media production.
* Trust and safety gates: add `hve-trust-and-safety@hve-core` for `/security`, `/supply-chain`, `/privacy`, `/responsible-ai`, and `/accessibility`.
* Opt-in experiments: add `hve-experimentation@hve-core` alongside either All or focused plugins when you explicitly want `/caveman`, `/copilot-otel-metrics`, `/demo-setup`, or `/mural`.

## Channels and Release Evidence

In Copilot CLI, `copilot plugin marketplace add` accepts `microsoft/hve-core` (default `main`) as well as `owner/repo#ref` selectors such as `#release/stable`, `#release/prerelease`, or a published tag such as `#v4.0.0`. Use `main` for the current flat plugin catalog, or pin a published release tag for a fixed, reviewed plugin set. `v4.0.0` predates the current focused-plugin layout.

On `main`, plugins report the development version that follows the last Stable release, such as `4.1.0-dev`. In Copilot CLI, `copilot plugin update` still installs new `main` content, because the CLI tracks commits rather than the version number.

The Stable and Prerelease branches currently carry older plugin catalogs until promotion (for example, the current Prerelease branch uses `hve-core-all` as the full bundle). Before you remove an existing marketplace or pick plugins from a release branch or tag, check `.github/plugin/marketplace.json` on the destination ref and run `copilot plugin marketplace browse hve-core`. A plugin installed from source has no release attestation at any ref.

The VS Code extension (`ise-hve-essentials.hve-core`) ships identical non-experimental agents, instructions, and skills on its Stable and PreRelease channels. Release workflows package one VSIX from an exact release tag and bind it to its source SHA with SLSA provenance and SPDX SBOM attestations. Stable also publishes OpenVEX evidence. Canvases ship only in the Copilot plugin, because the VSIX has no canvas contribution point. See [SBOM and Provenance Verification](../security/sbom-verification).

## Install and Select

In Copilot CLI, register your chosen source and install the plugin:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-core@hve-core
```

For branch or tag refs in Copilot CLI, switching sources, and routine updates, see [Copilot Plugin](../getting-started/methods/cli-plugins).

In GitHub Copilot App, open **Customize**, add `microsoft/hve-core` in marketplace settings, search for `hve-core` (or a focused plugin), and select **Install**.

In VS Code, use **Copilot** as the chat session target, run **Chat: Open Customizations**, select **Browse**, add `microsoft/hve-core` through **Configure Marketplaces**, and install your chosen plugin. VS Code also discovers plugins installed by Copilot CLI and prefixes plugin skills with the plugin name, such as `/hve-core:rpi` or `/hve-base:rpi`.

Install the extension as `ise-hve-essentials.hve-core` for the complete VSIX. A shipped rule file is not proof that the host applies it automatically. For a repository-owned copy, invoke `/hve-setup` from `hve-base` or All to copy every component declared by root `plugin.json`. The installer records `selection.profile` and `selection.components` in `.hve-tracking.json` and copies no hooks.

Contributors developing or testing unpublished changes from a local `hve-core` checkout can run `/setup-local-dev` or `npm run plugin:local:install -- <plugin>` to load plugins live across VS Code, VS Code Agents App, GitHub Copilot App, and Copilot CLI without altering `.github/plugin/marketplace.json` or `plugin.json`. See [Live Directory Marketplace](../getting-started/methods/cli-plugins#live-directory-marketplace).

The complete repository-relative path inventory stays machine-readable in root `plugin.json`. Reference pages for skills, instructions, and guard-isolated subagents live under [Reference](../reference/).

## Component Inventory

The source conventions below are relative to `plugins/<topic>/` for a focused topic.

| Component kind    | Manifest field | Source convention                      |
|-------------------|----------------|----------------------------------------|
| Subagents         | `agents`       | `agents/<name>.agent.md`               |
| Instructions      | `rules`        | `instructions/<name>.instructions.md`  |
| Skills            | `skills`       | `skills/<skill>/SKILL.md`              |
| Canvas extensions | `extensions`   | `extensions/<extension>/extension.mjs` |

The `commands` field is empty. The Copilot harness does not load prompt files, so HVE Core ships none and exposes workflows as user-invocable skills.

Published `.agent.md` files declare `user-invocable: false` and run as narrowly delegated subagents invoked by owning skills (for example, `evidence-collector` reads material for `/investigation` and `outlook-drafter` can create an approved draft for `/engagement-reporting`). The `extensions` field lists the extension root folder, such as `plugins/base/extensions`, and the host loads each extension folder inside it.

### Canvases

`hve-base` and All (`hve-core`) ship the Session Log canvas (`hve-core-session-log`), the RPI Workflow canvas (`hve-core-rpi-workflow`), and the Code Review canvas (`hve-core-code-review`).

The Session Log canvas (`hve-core-session-log`) lists the Copilot sessions recorded on your machine and shows the selected session as a live, navigable log: system prompt, prompts, responses and reasoning, tool calls with their arguments and results, model and context usage, skills, instructions, and each subagent as its own log. It opens on the current session and refreshes while visible.

The RPI Workflow canvas (`hve-core-rpi-workflow`) shows an RPI session from your workspace's `.copilot-tracking/` folder phase by phase, or a sample session with synthetic data. You read research and plans and suggest edits to them, answer open decisions and see how Copilot understood your answers, ask for additional research, watch implementation and its discoveries, and work through review findings and follow-ups.

For a real session, the canvas follows the RPI files while open and shows every loop in the session folder (`.copilot-tracking/rpi-sessions/<date>/<session>/`). It moves to the active loop in the same panel, and you can switch to any loop or another session.

The session picker on the Not connected page and in the session menu lists local Copilot sessions with RPI work so you can show one in place or open its canvas in a new panel. Input you send from another session's task goes to that session's agent through its canvas, or through the current chat's agent when that canvas does not take it.

The canvas never modifies files directly. What you add waits until you open Review and send, which lists every item to check, edit, or discard and shows the exact message before it reaches your chat. Your agent then updates the files. The `/rpi` skill opens the canvas on its session when the host offers it and treats what you send from it as your direction. The [RPI Workflow Canvas](../rpi/rpi-workflow-canvas) guide shows how to use it with captures from a real session.

Canvases are an experimental Copilot feature. They render in GitHub Copilot App, in Copilot CLI with experimental extensions turned on, and in VS Code when `chat.canvases.enabled` is on for a Copilot harness session. Ask Copilot to open a canvas by name, or open it from the host's canvas list. You can use all skills in chat without opening a canvas.

See the [Session Log README](https://github.com/microsoft/hve-core/blob/main/plugins/base/extensions/session-log/README.md), the [RPI Workflow README](https://github.com/microsoft/hve-core/blob/main/plugins/base/extensions/rpi-workflow/README.md), and the [Code Review canvas guide](../agents/code-review/canvas) for actions, data, and privacy details.

### Capability Areas

The complete plugin includes:

* RPI lifecycle coordination, research, planning, implementation, review, and walkthroughs
* HVE Builder authoring, review, validation, and Vally conformance support
* Code review for pull requests, branches, commits, local changes, and selected code backed by one immutable snapshot and the Code Review canvas
* Distributable workflow and governance instructions (`copilot-tracking`, `copilot-tracking-location`, `hve-builder`, `backlog-guardrails`, `markdown`, `writing-style`, `telemetry-overlay`, and `vex-standards`)
* Security, TM7 threat-model generation, supply-chain security, privacy, accessibility, and Responsible AI planning and review
* Outcome hypotheses, business requirements, product requirements, architecture decisions, performance, proposal and RFP responses, and backlog workflows
* Azure DevOps, GitHub, GitLab, and Jira integrations
* Source-grounded engagement reporting, review, Council critique, and optional Outlook draft creation
* Design Thinking, UX, data science, experimentation, diagrams, voice-over, and demo media tooling
* Documentation authoring, release workflows, Git operations, and local telemetry foundations
* Session Log canvas for reading Copilot sessions, tool calls, and subagents as a live log
* RPI Workflow canvas for following and steering workspace RPI sessions phase by phase

### Membership Policy

`npm run plugin:sync` includes tracked package-scoped subagents, instructions, skills, and canvas extensions under `plugins/<topic>/`, excluding opt-in plugins such as `hve-experimentation` from root `plugin.json` and the VSIX. A skill is included when `plugins/<topic>/skills/<skill>/SKILL.md` is tracked and its top-level license has no noncommercial qualifier. The `plugins/<topic>/extensions` root is included when any tracked `plugins/<topic>/extensions/<extension>/extension.mjs` exists.

Extension folders placed directly under `.github/extensions/` are repository-only project extensions and stay out of the plugin. Repository-root artifacts without a package segment (including repository-only contributor skills directly under `.github/skills/<skill>/` such as `setup-local-dev`) are repository-specific and excluded from plugin manifests and the VSIX. The manifest is unique, ordinal-sorted, and declares no hooks. `npm run plugin:validate` checks this membership without writing.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
