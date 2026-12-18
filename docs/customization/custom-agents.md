# Creating Custom Agents

Define custom agents and guard-isolated subagents (`.agent.md`) when a workflow needs explicit tool restrictions, preloaded skills, or an isolated execution context.

## Agent Architecture

An agent file (`.agent.md`) pairs YAML frontmatter with a Markdown body that specifies a role, tool allowlist, preloaded skills, and operating protocol. Prefer skills for user-facing workflows and reserve `.agent.md` files for roles that require isolation, restricted tools, or distinct persona boundaries.

In HVE Core itself, published agents declare `user-invocable: false` and act as narrowly delegated subagents (for example, `evidence-collector` reads logs and telemetry for `/investigation`, `outlook-drafter` creates an approved HTML Outlook draft through a constrained boundary, and trust-and-safety assessors run read-only reviews).

A minimal agent declares `name` and `description`:

```yaml
---
name: Code Review Assistant
description: "Reviews pull request changes for style, correctness, and security concerns"
---
```

In a consumer repository, place agent files under `.github/agents/`. Copilot discovers `.github/agents` at any depth without extra settings. (Inside `microsoft/hve-core`, distributable subagents live in flat package directories under `plugins/<pkg>/agents/`, while repository-maintainer-only agents live directly under `.github/agents/`.)

```text
.github/agents/
├── code-reviewer.agent.md
└── security-checker.agent.md
```

## Loading Skills and Instructions

The Copilot harness does not load `#file:` directives, so an agent reaches skills and instructions by name:

* List skills under `skills:` in frontmatter when the agent needs their `SKILL.md` bodies at startup. Supporting files linked by a skill load only when read.
* Activate other skills by name during execution by including `skill` in `tools:`.
* Read path-scoped instruction files explicitly by name if the agent needs their rules before touching a matching file.

```markdown
---
name: Contoso Release Planner
description: "Plans Contoso service releases against the release checklist"
tools:
  - read
  - search
  - edit
  - skill
  - ask_user
skills:
  - contoso-release-conventions
---

# Contoso Release Planner

Before editing a release plan, read `contoso-release.instructions.md` and
activate `contoso-risk-register` when risk scoring is requested.
```

## Authoring and Improving with HVE Builder

Use `/hve-builder` to author, improve, review, or refactor `.agent.md` files while preserving capability-bearing frontmatter and tool boundaries:

```text
/hve-builder mode=improve targets=plugins/trust-and-safety/agents/security-assessor.agent.md requirements="Preserve its read-only tool scope and structured findings contract"
```

Run a read-only quality review before committing:

```text
/hve-builder mode=review targets=.github/agents/security-checker.agent.md
```

Consolidate overlapping agents without changing supported behavior:

```text
/hve-builder mode=refactor targets=.github/agents/contoso-*.agent.md requirements="Merge overlapping review agents into one orchestrator"
```

> [!TIP]
> Use `mode=review` when you want a read-only check. Reserve `mode=improve` and `mode=refactor` for approved edits.

## Subagent Patterns

Parent skills and agents dispatch subagents through the `task` tool using each subagent's `name` value. A parent with an explicit `tools:` list must include `agent` to dispatch subagents.

Set `disable-model-invocation: true` on a user-selected orchestrator so other agents cannot invoke it as a subagent. That setting still allows the orchestrator to dispatch its own subagents:

```yaml
---
name: Full Stack Reviewer
description: "Orchestrates frontend and backend code review"
disable-model-invocation: true
tools:
  - read
  - search
  - agent
  - ask_user
---
```

Set `user-invocable: false` on subagent files to keep them out of the user-facing picker:

```yaml
---
name: Contoso Security Checker
description: "Scans code for common security vulnerabilities"
user-invocable: false
tools:
  - read
  - search
  - skill
skills:
  - contoso-security-rules
---
```

Subagents receive no repository custom instructions automatically. Provide their rules through the subagent body, preloaded `skills:`, or the parent's dispatch prompt. Subagents never receive `ask_user`, so instruct them to return open questions to the parent.

### Choosing Subagents vs. Inline Execution

* Delegate to a dedicated `.agent.md` subagent when isolation requires consistent cross-caller rules, strict tool scoping, or preloaded hidden skills.
* Dispatch a standard `general-purpose` subagent when you need fresh context without custom tool restrictions.
* Keep logic inline in the skill or parent agent when the step is brief and does not benefit from isolation.
* Omit `agent` from a subagent's `tools:` list when it must not dispatch further subagents.

## Tool Restrictions

The `tools:` frontmatter field is an allowlist. Omitting `tools:` or passing an empty list grants every available tool. Listing specific entries restricts the agent to those tools alone:

```yaml
tools:
  - read
  - search
  - skill
```

Recognized tool aliases in the Copilot harness:

| Name                      | Grants                                               |
|---------------------------|------------------------------------------------------|
| `read`                    | Reading files                                        |
| `edit`                    | Creating and editing files                           |
| `search`                  | Searching the workspace                              |
| `execute`                 | Running shell commands                               |
| `web`                     | Web access                                           |
| `agent`                   | Dispatching subagents through the `task` tool        |
| `skill`                   | Activating skills by name                            |
| `ask_user`                | Asking the user questions (unavailable to subagents) |
| `server/tool`, `server/*` | One MCP tool or every tool from an MCP server        |

Copilot ignores unrecognized tool names. Legacy names from older VS Code harnesses (such as `read_file` or `runSubagent`) grant nothing and should be replaced with the names above.

> [!IMPORTANT]
> Leave `edit` and `execute` out of read-only assessors so they cannot modify files or run commands, and omit `agent` when an agent must not delegate further.

## Workflow Structure and Next Steps

Agents express conversational or autonomous workflows through body structure rather than a dedicated mode field. Conversational agents organize multi-turn checkpoints with `ask_user`, while bounded autonomous subagents follow deterministic steps and return a structured payload to their caller.

Because Copilot has no handoff buttons, state the next skill or agent explicitly in your completion instructions:

```markdown
## Completion

When the design is approved, run `/rpi phase=plan` to build an implementation
plan or `/release-notes` after changes ship.
```

## Frontmatter Reference

| Field                      | Type    | Required | Purpose                                                             |
|----------------------------|---------|----------|---------------------------------------------------------------------|
| `name`                     | string  | Yes      | Human-readable name shown in pickers and used for `task` dispatch   |
| `description`              | string  | Yes      | Single-sentence summary of what the agent does and when to use it   |
| `tools`                    | array   | No       | Allowed tool names. Omit to allow all available tools               |
| `skills`                   | array   | No       | Skill folder names whose `SKILL.md` bodies preload at startup       |
| `model`                    | string  | No       | Single preferred model string. Omit to inherit or route at dispatch |
| `reasoning-effort`         | string  | No       | `low`, `medium`, `high`, `xhigh`, or `max`                          |
| `user-invocable`           | boolean | No       | Set `false` for subagents excluded from user-facing pickers         |
| `disable-model-invocation` | boolean | No       | Set `true` to prevent other agents from dispatching this agent      |
| `target`                   | string  | No       | Host execution target (`vscode` or `github-copilot`)                |

Agents also accept `hooks` and `mcp-servers` (note that VS Code does not forward `mcp-servers` from agent frontmatter to Copilot sessions). The Copilot harness does not support `handoffs`, `agents`, or `argument-hint` on agents, and `npm run lint:frontmatter` rejects them.

### model and reasoning-effort

`model` takes a single string, matching the [custom agents configuration reference](https://docs.github.com/en/copilot/reference/custom-agents-configuration). Omit static `model` on reusable `.agent.md` subagents so callers route dynamically using host restrictions, live subagent tool options, and task complexity. Omit `reasoning-effort` unless a dedicated agent requires a fixed level.

### tools and skills

Use the tool names under [Tool Restrictions](#tool-restrictions) plus MCP entries such as `ado/wit_get_work_item` or `workiq/*`. Preload under `skills:` only the lowercase kebab-case skill folder names the agent needs on every run, and activate optional skills on demand with `skill` in `tools:`.

For full schema rules and contributor requirements, see [Contributing: Custom Agents](../contributing/custom-agents).

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
