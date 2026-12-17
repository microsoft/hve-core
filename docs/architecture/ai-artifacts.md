# AI Artifacts Architecture

HVE Core customizes GitHub Copilot using consolidated skills, path-scoped instructions, guard-isolated subagents, and canvas extensions packaged under `plugins/<pkg>/`. Skills provide user-facing slash commands and workflow routers, instructions encode file-matched standards, and rare `.agent.md` subagents isolate specialized delegated work behind explicit tool boundaries.

> [!NOTE]
> HVE Core targets the Copilot agent harness across Copilot CLI, Copilot App, and VS Code. That harness does not load prompt files (`.prompt.md`) or `#file:` directives and provides no handoff buttons. HVE Core ships no prompt files, and the root manifest's `commands` array is empty.

## Artifact Type Hierarchy

### Skills

Skills (`plugins/<pkg>/skills/<name>/SKILL.md` in HVE Core, or `.github/skills/<name>/SKILL.md` when copied into a consumer repository) are the primary workflow surface. Each skill combines a concise `SKILL.md` router with one-level supporting subdirectories (`references/`, `templates/`, `assets/`, `scripts/`, `examples/`, and `tests/`).

* Run as slash commands (such as `/rpi`, `/code-review`, `/git-workflow`, or `/hve-builder`) that read parameters from the user's message.
* Load automatically by semantic match on `description` unless `disable-model-invocation: true` restricts invocation to direct human `/slash` commands or `.agent.md` `skills:` preload.
* Link supporting references and scripts using paths relative to the skill root.
* Bundle cross-platform PowerShell/Bash, Python, or Node.js utilities when automation is needed.

An opt-in manual-only skill example:

```yaml
---
name: caveman
description: 'Speak in terse caveman prose while preserving full technical accuracy'
user-invocable: true
disable-model-invocation: true
---
```

| Field                      | Effect                                                                                                                                                                                                   |
|----------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `name`                     | Lowercase kebab-case identifier matching the folder name                                                                                                                                                 |
| `description`              | Concise trigger description used by Copilot for semantic discovery                                                                                                                                       |
| `argument-hint`            | Hint showing expected arguments for the slash command                                                                                                                                                    |
| `user-invocable`           | `false` hides the skill from the `/` command menu                                                                                                                                                        |
| `disable-model-invocation` | `true` hides the skill from `<available_skills>` and blocks `skill()` calls from parent sessions and `general-purpose` subagents (reserved for `/investigation` and opt-in `hve-experimentation` skills) |

Skill frontmatter does not declare `tools`, `model`, `skills`, or `applyTo`.

### Instructions

Instructions (`plugins/<pkg>/instructions/<name>.instructions.md`) encode standards and conventions that activate automatically when a session reads or edits files matching their `applyTo:` glob patterns.

```yaml
---
description: 'Markdown formatting conventions'
applyTo: '**/*.md'
---
```

* Apply automatically on file read or edit matching `applyTo`.
* Stack additively when multiple instructions match the same file.
* Never load automatically into subagents, which receive rules from their own body, preloaded `skills:`, or the parent dispatch prompt.

Root-level files directly under `.github/instructions/` belong exclusively to repository maintainers in `microsoft/hve-core` and are excluded from plugin manifests and VSIX packaging.

### Guard-Isolated Subagents

Published `.agent.md` files under `plugins/<pkg>/agents/` declare
`user-invocable: false` and handle narrowly delegated tasks requiring consistent
cross-caller rules or strict tool scoping. For example, `evidence-collector`
reads logs and telemetry for `/investigation`, `outlook-drafter` creates an
approved HTML Outlook draft through a constrained draft-only boundary, and
trust-and-safety assessors (`security-assessor`, `security-verifier`,
`privacy-control-assessor`, `rai-governance-assessor`,
`cve-reachability-assessor`) evaluate code and architecture read-only. Because
`outlook-drafter` performs a constrained draft-creation action, delegated
subagents are scoped per contract rather than uniformly read-only.

```yaml
---
name: security-assessor
description: 'Explicit-dispatch only: read-only defensive security checklist evaluation'
user-invocable: false
tools:
  - read
  - search
---
```

Reusable `.agent.md` subagents omit static `model:` frontmatter so calling skills pass live same-family model parameters at dispatch time. The Copilot harness does not support `handoffs`, `agents`, or `argument-hint` on agents, and `npm run lint:frontmatter` rejects them.

### Key Distinction: Instructions vs. Skills

| Aspect     | Instructions                    | Skills                                          |
|------------|---------------------------------|-------------------------------------------------|
| Nature     | Passive file-matched rules      | On-demand workflows, protocols, and scripts     |
| Activation | `applyTo` match on read or edit | Slash command, semantic match, preload, or name |
| Subagents  | Not injected automatically      | Preloaded via `skills:` or read via path        |

## Delegation Flow

A request starts when a user types a slash command (such as `/rpi phase=plan` or `/code-review`) or describes a task matching a skill's description. Skills coordinate work inline, dispatch standard `general-purpose` subagents for fresh context, or dispatch guard-isolated `.agent.md` subagents by `name` through the `task` tool.

```mermaid
graph LR
    accTitle: AI Artifact Delegation Flow
    accDescr: A user invokes a skill by slash command or prompt match. The skill applies matching instructions on read or edit, loads bundled references on demand, and dispatches general-purpose tasks or guard-isolated subagents via the task tool.
    USER["User Request<br/>(/rpi, /code-review, etc.)"] --> SKILL["Skill<br/>plugins/&lt;pkg&gt;/skills/&lt;name&gt;/"]
    SKILL -->|"on-demand links"| REFS["Bundled references,<br/>templates & scripts"]
    SKILL -->|"matching files"| INSTR["Instructions<br/>plugins/&lt;pkg&gt;/instructions/"]
    SKILL -->|"task tool"| GP["general-purpose<br/>subagent"]
    SKILL -->|"task tool by name"| SUB["Guard-isolated subagent<br/>plugins/&lt;pkg&gt;/agents/"]
```

### Flow Mechanics

1. The user invokes a skill directly (such as `/rpi phase=plan` or `/code-review`) or triggers it via semantic match.
2. Copilot loads `SKILL.md` and reads bundled `references/`, `templates/`, or `scripts/` only for the active mode or step.
3. Reading or editing workspace files matching an instruction's `applyTo` glob activates those rules automatically.
4. When fresh context or tool isolation is needed, the skill dispatches either a `general-purpose` subagent or a named `.agent.md` subagent through the `task` tool. Because subagents receive no repository custom instructions, the dispatch prompt supplies all required rules and paths.

Because Copilot has no handoff buttons, workflows name the next slash command or phase explicitly (for example, moving between `/rpi phase=plan`, `/rpi phase=implement`, and `/rpi phase=review`, or handing off from `/design-thinking` to `/rpi phase=research`).

## Plugin Identity and Manifests

Root `plugin.json` is the component authority for All (`hve-core`) and the VS Code VSIX. Focused `plugins/<pkg>/plugin.json` manifests (`base`, `delivery`, `planning`, `trust-and-safety`, and opt-in `experimentation`) govern focused installs, and `.github/plugin/marketplace.json` stores locator metadata only.

`npm run plugin:sync` derives manifest membership deterministically from git-tracked flat canonical paths under `plugins/<pkg>/` (excluding opt-in `plugins/experimentation/` from root `plugin.json` and excluding any noncommercial-licensed skill):

* `plugins/<pkg>/agents/<name>.agent.md`
* `plugins/<pkg>/instructions/<name>.instructions.md`
* `plugins/<pkg>/skills/<skill>/SKILL.md`
* `plugins/<pkg>/extensions/<ext>/extension.mjs`

Root-level `.github/{agents,instructions,skills,extensions}/` files are repository-maintainer-only and never enter plugin manifests or VSIX packaging. `commands` stays empty, and manifests declare no `hooks`. Run `npm run plugin:validate` to check manifest parity, locator containment, component coverage, and hook manifests without mutating files.

## Host Delivery and Activation

| Host / Route           | Input Authority                                   | Notes                                                                                                                                |
|------------------------|---------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------|
| Copilot CLI            | `.github/plugin/marketplace.json` + `plugin.json` | Supports `microsoft/hve-core` and `#ref` selection (`#release/stable`, `#release/prerelease`, `#v<ver>`)                             |
| GitHub Copilot App     | `.github/plugin/marketplace.json` + `plugin.json` | Supports All, focused plugins, canvases, and opt-in `hve-experimentation`                                                            |
| VS Code Plugins        | `.github/plugin/marketplace.json` + `plugin.json` | Supports plugins and `.github/copilot/settings.json` team defaults                                                                   |
| VS Code Extension VSIX | Root `plugin.json` via `Prepare-Extension.ps1`    | Single `ise-hve-essentials.hve-core` VSIX. Omits canvases and `hve-experimentation`, and instructions may not reach Copilot sessions |
| Owned Repository Copy  | Root `plugin.json` via `/hve-setup`               | Copies components into consumer `.github/{agents,instructions,skills}/`, tracked in `.hve-tracking.json`                             |

In VS Code, run **Developer: Reload Window** after adding or editing `.instructions.md` files so new chat sessions observe updated globs.

## Deprecated Artifacts

Retired artifacts retained temporarily for migration traceability live under `.github/deprecated/{agents,instructions,skills}/`. `npm run plugin:sync` scans only active `plugins/<pkg>/` roots, so moving an artifact under `.github/deprecated/` removes it from plugin manifests, extension packaging, and VS Code contributions.

## Removed Artifacts

Delete a retired artifact from its active `plugins/<pkg>/` path and run `npm run plugin:sync`. Preserve migration history in `CHANGELOG.md` and documentation rather than leaving distribution tombstones.

## Related Documentation

* [Workflows Catalog](../agents/): Task-oriented workflow guides for HVE Core skills
* [AI Artifacts Common Standards](../contributing/ai-artifacts-common): Quality requirements for all artifacts
* [Reusable Slash Commands](../customization/skills#reusable-slash-commands): Building reusable slash commands as skills
* [Contributing Agents](../contributing/custom-agents): Subagent file specifications
* [Contributing Instructions](../contributing/instructions): Instruction file specifications
* [Contributing Skills](../contributing/skills): Skill package specifications

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
