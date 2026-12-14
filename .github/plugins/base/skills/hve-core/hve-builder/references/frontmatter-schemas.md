---
description: 'Current frontmatter field reference for HVE Core agents, instructions, and skills'
---

# Frontmatter Schema Reference

Use the repository schemas as the validation authority. This reference summarizes the supported
field boundaries that most often affect artifact design.

## Shared Requirements

* Frontmatter is the first content in the file and uses `---` delimiters.
* `description` is required; treat it like agent instructions: state capability and routing trigger concisely without filler or marketing qualifiers.
* Fields belong only to the artifact types named below.
* Omit optional fields rather than adding empty placeholders.

## Agent Frontmatter

| Field                      | Required | Purpose                                                                         |
|----------------------------|----------|---------------------------------------------------------------------------------|
| `name`                     | Yes      | Human-readable picker and dispatch identity                                     |
| `description`              | Yes      | Capability and parent-routing metadata                                          |
| `tools`                    | No       | User-managed opaque tool configuration                                          |
| `skills`                   | No       | Skills preloaded into the agent's context at start                              |
| `model`                    | No       | Scalar model ID (omit on reusable subagents, no static model-catalog allowlist) |
| `reasoning-effort`         | No       | Default reasoning effort (`low`, `medium`, `high`, `xhigh`, `max`)              |
| `context-tier`             | No       | Default context tier (`default`, `long_context`)                                |
| `user-invocable`           | No       | Picker visibility (`false` for background-only subagents)                       |
| `disable-model-invocation` | No       | Blocks parent model invocation of the agent (omit on subagents)                 |
| `target`                   | No       | Host execution target                                                           |
| `mcp-servers`              | No       | MCP server declarations                                                         |
| `hooks`                    | No       | Lifecycle hook definitions                                                      |

The Copilot harness does not support `handoffs`, `agents`, or `argument-hint` on agents, and
`npm run lint:frontmatter` rejects them. Describe the next agent to switch to, or the subagents to
delegate to, in the body. Do not use an array for an agent or subagent `model` value. Reusable
`.agent.md` subagents omit static `model:` frontmatter and calling skills pass live models from the
subagent tool at dispatch time, with no static model-catalog allowlist.

Background subagents set `user-invocable: false` and **omit** `disable-model-invocation`: setting
`disable-model-invocation: true` on an `.agent.md` file blocks parent agents from invoking it.

For `tools`, Copilot recognizes the aliases `read`, `edit`, `search`, `execute`, `web`, `agent`, and `todo`,
MCP names in `server/tool` or `server/*` form, `skill`, and `ask_user`, and it ignores names it does
not recognize. An agent cannot activate a skill by name without `skill` in its list, subagents never
receive `ask_user`, and an empty list grants every tool.

## Prompt Files

The Copilot harness does not load prompt files (`.prompt.md`). Write a user-invocable skill instead:
set `user-invocable: true`, put the expected arguments in `argument-hint`, and describe each input
in the body.

## Instruction Frontmatter

| Field         | Required | Purpose                                 |
|---------------|----------|-----------------------------------------|
| `description` | Yes      | Convention and scope summary            |
| `applyTo`     | Yes      | Glob selecting files that receive rules |
| `name`        | No       | Optional display metadata               |

Keep durable project-wide facts in root instructions and path-specific conventions in scoped
instruction files.

## Skill Frontmatter

| Field                      | Required | Purpose                                                                                                                                                                                         |
|----------------------------|----------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `name`                     | Yes      | Lowercase kebab-case name matching the directory                                                                                                                                                |
| `description`              | Yes      | Capability and semantic activation metadata                                                                                                                                                     |
| `argument-hint`            | No       | User invocation guidance                                                                                                                                                                        |
| `license`                  | No       | SPDX license expression                                                                                                                                                                         |
| `user-invocable`           | No       | Slash-command visibility; set `false` for internal skills not directly user-triggered                                                                                                           |
| `disable-model-invocation` | No       | Hides from `<available_skills>` and blocks `skill()` for both parent/coordinator sessions and `general-purpose` subagents; permits only direct human `/slash` and `.agent.md` `skills:` preload |
| `compatibility`            | No       | Runtime or environment requirements                                                                                                                                                             |
| `metadata`                 | No       | Authors, specification version, and related facts                                                                                                                                               |

Skill frontmatter does not declare `tools`, `model`, `skills`, or `applyTo`. Put reusable
scripts, references, templates, and assets beneath the skill root and reference them with relative
paths. Reserve `disable-model-invocation: true` with `user-invocable: true` for strictly
human-triggered skills (`investigation` and the 4 opt-in `hve-experimentation` skills), or pair
`disable-model-invocation: true` with `user-invocable: false` to keep internal instructions and
templates out of the ambient catalog while allowing a dedicated `.agent.md` agent to preload them
through `skills:`. Leave `disable-model-invocation` omitted (or `false`) on all other core skills
that coordinators or `general-purpose` subagents invoke; when a `disable-model-invocation: true`
skill dispatches a `general-purpose` subagent, pass exact absolute file paths resolved from
`<skill-context>` `Base directory` so the subagent reads them via `view` instead of calling `skill()`.

## Validation

Run the applicable current repository checks:

* `npm run lint:frontmatter`
* `npm run validate:skills` for skill changes
* `npm run plugin:sync` and `npm run plugin:validate` for distributable membership changes
* `npm run docs:generate` and `npm run docs:generate:check` for documentable artifacts
