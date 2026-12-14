---
description: 'Responsibility-based artifact architecture, load-timing routing, delegation analysis, and explicit same-family subagent model selection for hve-builder.'
---
<!-- markdownlint-disable-file -->
# Artifact Architecture and Routing

Use this reference during intake to choose artifact types by responsibility, place rules at the right load timing, and design subagent delegation and model routing.

## Choose by Responsibility and Load Timing

Use the responsibility table in `hve-builder.instructions.md` as the canonical mapping. Reuse an existing artifact before creating a new one; split responsibilities only when activation, authority, or load timing differs materially. Selecting an agent's `tools:` list stays outside HVE Builder scope under the Tool-configuration boundary in [requirements-catalog.md](requirements-catalog.md).

| Load timing   | Placement                                                | Content                                                        |
|---------------|----------------------------------------------------------|----------------------------------------------------------------|
| Always loaded | Root instructions (`copilot-instructions` / `AGENTS.md`) | Short, durable, non-inferable repo commands and invariants     |
| Path-scoped   | `.instructions.md` (`applyTo`)                           | Conventions limited to specific languages or file patterns     |
| On demand     | `SKILL.md`                                               | Recurring workflows, slash commands, and domain playbooks      |
| Deferred      | Skill `references/`, `assets/`, `scripts/`               | Deep schemas, examples, templates, and deterministic utilities |
| Delegated     | Subagent (`.agent.md` under `subagents/`)                | Parallel, high-volume, or fresh-context verification work      |

Pair advisory prose with enforced controls (hooks, schemas, permissions, CI checks) whenever a boundary must hold regardless of model judgment.

## Delegation Analysis and Static Frontmatter Defaults

Apply the rare-subagent criteria, `disable-model-invocation` harness distinction, and explicit same-family `model`, `reasoning_effort`, and `context_tier` routing rules from `hve-builder.instructions.md` and [requirements-catalog.md](requirements-catalog.md) (Sections 4–5) during intake:

* **Delegate** independent parallel lanes, high-volume discovery/scanning, mechanical checks, and fresh-context verification via `general-purpose` subagents; **keep inline** single-file edits, low-volume lookups, and tightly coupled changes.
* **Keep skills consolidated (`<30` skills):** prefer adding a mode or on-demand reference inside an existing domain skill (such as `rpi`, `hve-builder`, or `code-review`) over spawning a new standalone skill.
* **Define the dispatch contract:** exact inputs, read/write boundaries, structured return fields, consuming step, and nested-dispatch policy.
* **Static `.agent.md` frontmatter:** set `user-invocable: false` and **omit** `disable-model-invocation` on background subagents (setting `disable-model-invocation: true` on `.agent.md` blocks parent invocation). Omit `model` on reusable subagents so parents from any model family can select a family-matched model from live subagent tool options at dispatch time; set a scalar `model` only when the role requires a pinned model. Report an unsupported model or tier explicitly rather than silently substituting another.

## Extending an Existing Workflow

When extending workflows such as `rpi` (research, plan, critique, implement, review, refine, challenger, or walkthrough phases) or `code-review`, read the target workflow's skill first and match its discovery and handoff contract rather than forking it:

* Author a **skill** (or an extension reference/mode) when reusable knowledge or scripts should load into the workflow's own context.
* Author a dedicated `.agent.md` **subagent** only when consistent cross-caller instructions, explicit `tools:` scoping, or hidden `skills:` preload is required; otherwise document a `general-purpose` subagent dispatch contract.
* Author **both** only when a thin dedicated subagent preloads a hidden internal skill (`disable-model-invocation: true`, `user-invocable: false`).

See [extending-hve-builder.md](extending-hve-builder.md) for the full extension checklist.

## Reuse Before Authoring

Classify known targets and supplied references inline without running exploration. Activate the `rpi` skill's research phase through [stage-dispatch.md](stage-dispatch.md) only when open-ended workspace exploration or non-obvious reuse discovery is needed. Prefer adjusting an existing artifact over duplicating it.
