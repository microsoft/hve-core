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

## Delegation Analysis

Decide during intake which steps earn subagent dispatch:

* **Delegate** independent parallel lanes, high-volume discovery/scanning, mechanical checks, and fresh-context verification (reading canonical disk artifacts and `git diff`).
* **Keep inline** single-file edits, low-volume lookups, and tightly coupled iterative changes.
* **Define the contract** for every subagent: exact inputs, read/write boundaries, structured return fields, consuming step, and whether nested dispatch is allowed. Remember subagents receive no custom instructions; carry required rules in their body, a preloaded skill, or the dispatch prompt.

## Subagent Model, Reasoning, and Context Selection

Always specify `model`, `reasoning_effort`, and `context_tier` explicitly on each subagent dispatch instead of leaving them unset (which inherits the calling model and wastes latency and tokens on routine tasks).

Default to the latest models in the **same model family** as the calling model, matched to the subtask's cognitive demand. User and repository instructions always override these defaults.

| Calling family           | Fast / well-defined / high-volume (`low`/`medium` effort) | Standard / higher-reasoning (`medium`/`high` effort) | Deep / long-context reasoning (`high`/`xhigh`, `long_context`) |
|--------------------------|-----------------------------------------------------------|------------------------------------------------------|----------------------------------------------------------------|
| **Google Gemini 4**      | `gemini-4-hydrogen` (`default`)                           | `gemini-4-neon` (`default` or `long_context`)        | `gemini-4-carbon` (`long_context`, when available)             |
| **Anthropic Claude 5.5** | `claude-haiku-5.5` (`default`)                            | `claude-sonnet-5.5` (`default` or `long_context`)    | `claude-opus-5.5` (`long_context`)                             |
| **OpenAI GPT-6**         | `gpt-6-luna` (`default`)                                  | `gpt-6.2-sol` (`default` or `long_context`)          | `gpt-6.2-astra` (`long_context`)                               |
| **Microsoft MAI Code 2** | `mai-code-2-flash` (`default`)                            | `mai-code-2` (`default`)                             | `mai-code-2` (`high`/`xhigh`)                                  |

* In static `.agent.md` frontmatter, omit `model` for reusable subagents so parents from any model family can pick the family-matched model at dispatch time. Set a scalar `model` in frontmatter only when the agent's role specifically requires a pinned model.
* Report an unsupported model or tier explicitly rather than silently substituting another.

## Extending an Existing Workflow

When extending workflows such as `rpi-research`, `rpi-plan`, or `code-review`, read the target workflow's skill first and match its discovery and handoff contract rather than forking it:

* Author a **skill** when reusable knowledge or scripts should load into the workflow's own context.
* Author a **subagent** when gathering or review is high-volume, parallelizable, or benefits from fresh context returning structured pointers/findings for the parent to verify.
* Author **both** when a thin subagent activates a shared domain skill.

See [extending-hve-builder.md](extending-hve-builder.md) for the full extension checklist.

## Reuse Before Authoring

Classify known targets and supplied references inline without running exploration. Activate `rpi-research` through [stage-dispatch.md](stage-dispatch.md) only when open-ended workspace exploration or non-obvious reuse discovery is needed. Prefer adjusting an existing artifact over duplicating it.
