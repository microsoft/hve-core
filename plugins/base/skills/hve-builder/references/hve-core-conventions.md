---
description: 'HVE Core plugin layout, consolidated skill architecture, rare subagent conventions, manifest sync, documentation generation, and targeted validation commands.'
---
<!-- markdownlint-disable-file -->
# HVE Core Authoring Conventions

Use this reference when creating, moving, refactoring, or retiring Copilot customization artifacts inside `microsoft/hve-core` (or matching its package and validation model).

## Repository and Plugin Layout

Distributable artifacts live inside focused topic plugin directories under `plugins/<pkg>/` with a flat layout (`plugin.json`, `agents/`, `instructions/`, `skills/`, `extensions/`):

* **Focused plugins:** each topic plugin (`base`, `delivery`, `planning`, `trust-and-safety`) owns its agents, instructions, skills, and extensions.
* **Opt-in plugins:** plugins such as `experimentation` are opt-in and excluded from root `plugin.json` and VSIX packaging.
* **Root `plugin.json`:** represents the `hve-core` ("All") bundle and serves as the sole component source for the VS Code extension (`extension/`).
* **Marketplace catalog:** the repository's `marketplace.json` catalog is the single metadata source of truth for focused plugins (`"source": "./plugins/<pkg>"`).
* **Repository-maintainer-only artifacts:** root-level `.github/{agents,instructions,skills,extensions}/` (outside any plugin directory) are excluded from plugin and VSIX distribution.

Keep every artifact and its bundled references, templates, scripts, and tests inside its owning plugin directory.

## Consolidated Skill Architecture

* Maintain a lean ambient catalog (`<30` skills across the ecosystem). Add new capabilities as a mode, reference, template, or script inside an existing domain skill before introducing a new skill directory.
* Keep each `SKILL.md` as a concise router with an explicit non-preload rule directing agents to read only references required for the active mode.
* Consolidate multi-phase workflows into one phase-based skill (such as `rpi` covering research, plan, critique, implement, review, refine, challenger, and walkthrough) rather than one skill per phase.
* Start from the matching bundled template when creating a brand-new artifact and strip unused sections:
  * [templates/agent-template.md](../templates/agent-template.md)
  * [templates/instruction-template.md](../templates/instruction-template.md)
  * [templates/skill-template.md](../templates/skill-template.md)

## Artifact Selection and Rare Subagents

| Artifact                         | Responsibility                                                | Activation                         |
|----------------------------------|---------------------------------------------------------------|------------------------------------|
| Agent (`.agent.md`)              | User-selected workflow or isolated subagent work              | Agent picker or parent dispatch    |
| Instruction (`.instructions.md`) | Conventions applied to matching paths                         | `applyTo` glob                     |
| Skill (`SKILL.md`)               | Reusable workflow, domain knowledge, references, or utilities | Semantic match or slash invocation |

* Keep reusable workflows and domain knowledge in a **skill**. The Copilot harness does not load `.prompt.md` files, so build repeatable entry points as user-invocable skills with `argument-hint`.
* Keep dedicated `.agent.md` subagent files rare: author one only when isolation requires consistent cross-caller instructions, explicit `tools:` scoping, or `skills:` preload of hidden internal skills (`disable-model-invocation: true`, plus `user-invocable: false` when not user-triggered). Otherwise dispatch a `general-purpose` subagent directly with explicit same-family `model`, `reasoning_effort`, and `context_tier` chosen from live tool options.
* Group dedicated package subagents under `plugins/<pkg>/agents/`, set `user-invocable: false`, omit `disable-model-invocation` (setting it to `true` on `.agent.md` blocks parent invocation), and omit static `model:` frontmatter on reusable `.agent.md` subagents so calling skills pass live models from the subagent tool with no static model-catalog allowlist.
* Never hardcode model tables in artifacts.

## Frontmatter and Security Model Gates

* Read [frontmatter-schemas.md](frontmatter-schemas.md) before selecting or modifying frontmatter fields.
* Add a per-skill `SECURITY.md` STRIDE threat model only when shipped scripts trigger external trust boundaries (network requests, credentials/keys, parsing external/untrusted content, writes outside `.copilot-tracking/` or declared outputs, or running external commands with such inputs). Simple local read-only helpers are exempt and recorded in `scripts/linting/skill-security-classification.json`.

## Synchronization and Documentation

After adding, moving, or removing distributable artifacts in `hve-core`:

1. Run `npm run plugin:sync` to synchronize focused plugin manifests and root `plugin.json`.
2. Run `npm run docs:generate` (pass `-- -PruneOrphans` when retiring assets) to refresh `docs/reference/` pages, and edit only preserved human sections after `<!-- END AUTO-GENERATED: overview -->`.
3. Run `npm run extension:prepare` when extension package metadata or README projections need updating.

## Tracking and Targeted Validation

Persist multi-turn workflow state under `.copilot-tracking/` and keep tracking paths out of production code, comments, and docstrings.

Run only the fast, targeted local-safe checks covering your changes:

| Command                                      | Ownership                                                |
|----------------------------------------------|----------------------------------------------------------|
| `npm run lint:frontmatter`                   | Frontmatter schema compliance                            |
| `npm run validate:skills`                    | Skill directory, Python/Node config, security            |
| `npm run lint:artifact-portability`          | No `#file:` or consumer-workspace artifact-tree refs     |
| `npm run lint:md`                            | Markdown syntax and style                                |
| `npm run lint:tables`                        | Markdown table formatting                                |
| `npm run plugin:validate`                    | Plugin membership and manifest consistency               |
| `npm run docs:generate:check`                | Generated reference-page drift                           |
| `npm run test:ps -- -TestPath <p>`           | Pester unit tests for changed scripts and skills         |
| `npm run lint:py` / `npm run test:py`        | Ruff and pytest for Python-enabled skills                |
| `npm --prefix evals run lint:eval-specs`     | Strict Vally `0.23.0` offline eval spec linting          |
| `npm --prefix evals run test:eval-contracts` | Offline eval coverage and synthetic trajectory contracts |
