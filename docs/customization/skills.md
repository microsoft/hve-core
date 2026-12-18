# Authoring Custom Skills

Build self-contained skills that package domain workflows, reference files, helper scripts, and reusable slash commands for GitHub Copilot.

## What Skills Are

Skills are self-contained knowledge and workflow packages that Copilot loads on demand. Unlike instructions (file-matched conventions) or subagents (isolated roles with restricted tool lists), a skill activates either when a user types its `/slash` command or when Copilot matches the task against the skill's `description`.

Use a skill when the guidance you want to share is:

* Domain-specific and relevant to a focused task rather than every file edit
* Reference-heavy, carrying schemas, templates, checklists, or scripts
* Reusable across workflows and sessions without bloating baseline context
* Invoked directly by teammates as a repeatable slash command

Instructions work better for coding conventions and file-level rules that apply passively to matching edits. Skills work better for structured protocols that load selectively.

## Directory Structure

In a consumer repository, custom skills live under `.github/skills/<skill-name>/`. Copilot discovers `.github/skills` at any folder depth without extra settings. (Inside `microsoft/hve-core`, distributable skills live in flat plugin directories under `plugins/<pkg>/skills/<skill-name>/`, while repository-maintainer-only skills live directly under `.github/skills/<skill-name>/`.)

```text
.github/skills/
└── api-review/
    ├── SKILL.md
    ├── scripts/
    │   └── validate-openapi.sh
    └── references/
        └── error-codes.md
```

Each skill folder contains a `SKILL.md` file and optional supporting subdirectories:

* `scripts/` for automation scripts invoked by the skill
* `references/` for supplementary documentation, schemas, or checklists
* `templates/` for reusable starter structures
* `assets/` for images, schemas, or static data files

Keep folder names lowercase with hyphens (for example, `api-review`, `compliance-check`, `release-notes`) and match the `name` field in `SKILL.md` to the folder name.

## SKILL.md Anatomy

A `SKILL.md` file combines YAML frontmatter for discovery metadata with a Markdown body containing the workflow instructions.

### Frontmatter

```yaml
---
name: api-review
description: >-
  Reviews API designs against Contoso REST conventions, validates OpenAPI
  specifications, and checks for breaking changes.
argument-hint: "[spec=<path>] [baseline=<path>]"
user-invocable: true
---
```

Core frontmatter fields:

| Field                      | Required | Purpose                                                                                                                                |
|----------------------------|----------|----------------------------------------------------------------------------------------------------------------------------------------|
| `name`                     | Yes      | Lowercase kebab-case name matching the folder name (up to 64 characters), used as the slash command name                               |
| `description`              | Yes      | Concise summary describing what the skill does and when to use it, used by Copilot for automatic activation                            |
| `argument-hint`            | No       | Hint text showing expected arguments after the slash command                                                                           |
| `user-invocable`           | No       | Controls whether the skill appears in the `/` command menu (defaults to `true`)                                                        |
| `disable-model-invocation` | No       | Hides the skill from `<available_skills>` and blocks `skill()` calls when `true`, allowing only human `/slash` and `.agent.md` preload |

Skills also accept `license`, `compatibility`, and `metadata`. Skill frontmatter does not accept `tools`, `model`, `skills`, or `applyTo`, which belong to agents and instructions.

### Body

Structure the body as a concise router with concrete steps, an Inputs section with defaults, and relative links to supporting files:

````markdown
## Inputs

* `spec` (required): Path to the candidate OpenAPI file.
* `baseline` (optional): Previous version to diff for breaking changes.

## Review Protocol

1. Validate the OpenAPI specification against `references/api-schema.json`.
2. Check each endpoint for consistent naming, HTTP method usage, and standard
   error response shapes.
3. Run `./scripts/validate-openapi.sh --spec <spec> --baseline <baseline>` when
   a baseline is supplied.

## Naming Conventions

* Resource names use plural nouns (`/users`, `/orders`, `/products`).
* Query parameters and request body fields use camelCase.
* URL path segments use kebab-case.
````

## Reusable Slash Commands

HVE Core targets the Copilot agent harness, which runs Copilot CLI, Copilot App, and VS Code's default Copilot Chat runtime. That harness does not load prompt files (`.prompt.md`), and HVE Core ships none. Author every reusable slash command as a user-invocable skill instead.

### Prompt File to Skill Mapping

| Prompt File Feature                  | Skill Counterpart                                                 |
|--------------------------------------|-------------------------------------------------------------------|
| `.github/prompts/<name>.prompt.md`   | `.github/skills/<name>/SKILL.md`                                  |
| Command name from filename           | Command name from `name` field matching the folder                |
| `description` and `argument-hint`    | Same fields in `SKILL.md` frontmatter                             |
| `${input:name}` variables            | Inputs section in the body with defaults parsed from user message |
| `#file:` references                  | Skill-root-relative links or workspace paths named in the body    |
| `agent`, `tools`, and `model` fields | Not supported on skills. Pair with a custom agent when required   |

### Invocation and Inputs

Type `/` in Copilot Chat or Copilot CLI to view available commands. A repository skill under `.github/skills/release-notes/` appears as `/release-notes`. Skills installed from an HVE Core plugin can appear with a plugin prefix depending on the client (for example, `/rpi` or `/hve-core:rpi`).

Pass arguments inline after the slash command:

```text
/release-notes since=v3.1.0 audience=public
```

Because skills have no `${input:...}` placeholders, document every accepted parameter and default in an Inputs section so Copilot extracts values from the message predictably.

### Controlling Who Can Start a Skill

Combine `user-invocable` and `disable-model-invocation` to match how the skill should be triggered:

| `user-invocable` | `disable-model-invocation` | Appears in `/` Menu | Loaded Automatically or via `skill()` |
|------------------|----------------------------|---------------------|---------------------------------------|
| `true` (default) | `false` (default)          | Yes                 | Yes                                   |
| `true`           | `true`                     | Yes                 | No (human `/slash` or agent preload)  |
| `false`          | `false`                    | No                  | Yes                                   |

Set `disable-model-invocation: true` only for strictly human-triggered skills (such as HVE Core's `/investigation` and opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`). Because `disable-model-invocation: true` also blocks `skill()` calls from `general-purpose` subagents, resolve exact file paths from `<skill-context>` `Base directory` whenever a manual-only skill delegates to a subagent.

### Converting an Existing Prompt File

1. Create `.github/skills/<name>/SKILL.md` and copy the prompt body into it.
2. Add a lowercase kebab-case `name` matching the folder, keeping `description` and `argument-hint`.
3. Replace `${input:...}` placeholders with an Inputs section specifying defaults.
4. Replace `#file:` directives with relative links to bundled files under `references/` or explicit workspace paths in the body.
5. Remove `agent`, `tools`, and `model` frontmatter fields. If the workflow needs tool restrictions, pair it with a custom `.agent.md` file (see [Creating Custom Agents](custom-agents)).
6. Set `disable-model-invocation: true` only if humans alone should start the command.
7. Delete the legacy `.prompt.md` file and verify the command appears in the `/` menu.

## Authoring with HVE Builder

Use `/hve-builder` to author, convert, review, or refactor custom skills with mechanical validation and fresh-context review:

```text
/hve-builder mode=create targets=.github/skills/api-review/SKILL.md requirements="Create an API design review skill with OpenAPI schema validation and references"
```

Convert a legacy prompt file with `/hve-builder`:

```text
/hve-builder mode=create targets=.github/skills/sprint-summary/SKILL.md requirements="Convert .github/prompts/sprint-summary.prompt.md into a manual-only slash command skill"
```

Run a read-only assessment before merging:

```text
/hve-builder mode=review targets=.github/skills/api-review/SKILL.md
```

Consolidate overlapping skills without changing supported behavior:

```text
/hve-builder mode=refactor targets=.github/skills/reporting-*/SKILL.md requirements="Merge overlapping reporting commands into one mode-based skill"
```

> [!TIP]
> Review the `description` findings in `/hve-builder` output closely. Precise domain terminology in `description` determines whether Copilot activates a skill on matching prompts without triggering false positives.

## Progressive Disclosure

Skills minimize context usage by loading information in layers:

1. Discovery metadata (`name` and `description` from frontmatter) tells Copilot whether the skill applies.
2. Core workflow instructions (`SKILL.md` body) load when the skill activates.
3. Supporting files under `references/`, `templates/`, or `scripts/` load only when the active mode or step calls for them.

HVE Core's [git-workflow skill](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/git-workflow/SKILL.md) applies this pattern: `SKILL.md` routes by task mode, and supporting references and scripts load only for the active operation.

## Including Reference Materials

Link supporting files from `SKILL.md` using paths relative to the skill root:

````markdown
For schema definitions and error shapes, read
[references/api-schema.md](references/api-schema.md).

Run the validation script to check for breaking changes:

```bash
./scripts/validate-openapi.sh --spec openapi.yaml --baseline v2.json
```
````

Keep supporting files easy to load selectively:

* Focus each reference file on one topic or mode
* Name files to match the sections or modes that call them
* Place executable scripts under `scripts/` with clear usage instructions
* Split large reference files when only one part applies to a given run

For full frontmatter schemas, directory conventions, and contributor validation rules, see [Contributing: Skills](../contributing/skills).

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
