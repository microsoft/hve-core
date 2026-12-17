# Contributing Skills to HVE Core

This guide defines the requirements, standards, and best practices for contributing skill packages and reusable slash commands to the HVE Core library.

See [AI Artifacts Common Standards](ai-artifacts-common) for shared requirements (XML blocks, markdown quality, RFC 2119 directives, validation, and testing).

## What is a Skill?

A **skill** is a self-contained package that provides guidance and optional utilities for specific tasks. Skills can be purely documentation-driven or bundle cross-platform scripts for automated task execution. A user-invocable skill is also how HVE Core ships a reusable slash command.

## Skill vs Agent vs Instruction

| Artifact    | Purpose                                  | Includes Scripts | User Interaction                                 |
|-------------|------------------------------------------|------------------|--------------------------------------------------|
| Skill       | Task execution with utilities            | Optional         | Minimal after invocation                         |
| Agent       | Guard-isolated delegated subagent        | No               | Dispatched via `task` with scoped tools          |
| Instruction | Conventions for files matching `applyTo` | No               | Automatic when a matching file is read or edited |

HVE Core does not accept `.prompt.md` files. Contribute reusable slash commands as user-invocable skills as described in [Reusable Slash Commands](#reusable-slash-commands).

## Use Cases for Skills

Create a skill when you need to:

* Package structured knowledge and instructions for a specific task domain
* Bundle documentation with executable scripts for automated task execution
* Provide cross-platform utilities (PowerShell required, bash recommended)
* Standardize common development tasks
* Share reusable tooling across projects
* Provide a reusable slash command for a repeatable workflow

## Skills Not Accepted

The following skill types will likely be rejected:

| Reason                     | Details                                                                                                                                                                                                |
|----------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Duplicate Skills           | Skills that replicate functionality of existing tools or skills                                                                                                                                        |
| Missing PowerShell Scripts | Skills that include a `scripts/` directory without a `.ps1` file when the skill targets PowerShell or cross-platform execution (Python skills can instead package executable modules under `scripts/`) |
| Undocumented Utilities     | Scripts without complete `SKILL.md` documentation                                                                                                                                                      |
| Untested Skills            | Skills that lack unit tests or fail to achieve 80% code coverage                                                                                                                                       |

## File Structure Requirements

### Location

Distributable skill packages live directly under `plugins/<pkg>/skills/<skill-name>/` using a flat layout with no category subdirectory. Repository-maintainer-only skills live directly under `.github/skills/<skill-name>/`:

```text
plugins/<pkg>/skills/<skill-name>/
├── SKILL.md                    # Main skill definition (required)
├── SECURITY.md                 # STRIDE model (required for executable runtimes)
├── scripts/                    # Executable scripts or Python package entry points (optional)
│   ├── <pkg>/                  # Python package directory (optional for Python skills)
│   │   └── __init__.py
│   ├── <action>.ps1            # PowerShell script (required for PowerShell/cross-platform skills)
│   └── <action>.sh             # Bash script (recommended)
├── references/                 # Additional documentation (optional)
│   └── REFERENCE.md            # Detailed technical reference
├── assets/                     # Static resources (optional)
├── templates/                  # Document or configuration templates (optional)
├── examples/
│   └── README.md               # Usage examples (recommended)
└── tests/
    ├── <action>.Tests.ps1      # Pester unit tests (required for PowerShell)
    └── fuzz_harness.py         # Atheris fuzz harness (required for Python)
```

> [!NOTE]
> Tracked skills under `plugins/<pkg>/skills/<skill-name>/` are included automatically when `npm run plugin:sync` derives focused `plugins/<pkg>/plugin.json` manifests and root `plugin.json` (excluding opt-in `plugins/experimentation/` and any skill whose top-level license has a noncommercial qualifier). Repository-only contributor skills directly under `.github/skills/<skill-name>/` (such as `setup-local-dev`) stay excluded from plugin manifests and VSIX packaging.

The `scripts/` directory is **optional**. When present, it **MUST** contain at least one PowerShell script (and a `.sh` twin for Bash) for PowerShell/cross-platform skills, or executable modules for Python (`scripts/<package>/__init__.py`) or Node.js (`scripts/**/*.mjs`, `.cjs`, or `.js`, paired with `tests/*.test.mjs` unit tests). Skills without scripts are valid and function as documentation-driven knowledge packages.

### Skill Security Model

A skill that ships an executable runtime **MUST** include `SECURITY.md` next to
`SKILL.md` when it performs network egress, handles credentials, starts subprocesses,
or parses untrusted documents or content. Purely instructional skills and local
validation scripts without an external runtime surface do not require a dedicated model.

Follow the [skill security model guidance](https://github.com/microsoft/hve-core/blob/main/.github/instructions/skill-security-model.instructions.md)
and start from the [skill security model template](../templates/skill-security-model-template).
The repository security model lists existing examples and the complete inclusion rule
under [Skill Security Models](../security/security-model#skill-security-models).

### Naming Convention

* Use lowercase kebab-case for directory names: `video-to-gif`
* Main definition file MUST be named `SKILL.md`
* Script names should describe their action: `convert.sh`, `validate.ps1`
* Only recognized subdirectories are allowed: `scripts`, `references`, `assets`, `examples`, `tests`, `templates` (the `tests` directory is excluded from extension and CLI outputs)

## Frontmatter Requirements

### Required Fields

**`name`** (string, MANDATORY)

| Property | Value                                            |
|----------|--------------------------------------------------|
| Purpose  | Unique identifier for the skill                  |
| Format   | Lowercase kebab-case matching the directory name |
| Example  | `video-to-gif`                                   |

**`description`** (string, MANDATORY)

| Property | Value                                                               |
|----------|---------------------------------------------------------------------|
| Purpose  | Concise explanation of skill functionality                          |
| Format   | Single sentence describing the skill without an attribution suffix  |
| Example  | `'Video-to-GIF conversion skill with FFmpeg two-pass optimization'` |

### Frontmatter Example

```yaml
---
name: video-to-gif
description: 'Video-to-GIF conversion skill with FFmpeg two-pass optimization'
---
```

### Optional Fields

**`user-invocable`** (boolean, optional)

| Property   | Value                                                                                                                                                                                  |
|------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Purpose    | Controls whether the skill appears as a slash command in the `/` menu                                                                                                                  |
| Default    | `true`                                                                                                                                                                                 |
| When true  | Skill appears in the `/` menu for manual invocation via `/skill-name`                                                                                                                  |
| When false | Skill does not appear in the `/` menu, while Copilot can still load it by semantic matching, an agent can preload it with `skills:`, and an agent with `skill` can activate it by name |
| Use case   | Set `false` for background skills that support other workflows without direct user invocation                                                                                          |

**`disable-model-invocation`** (boolean, optional)

| Property   | Value                                                                                                                                                                              |
|------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Purpose    | Controls whether Copilot can invoke the skill via the `skill()` tool                                                                                                               |
| Default    | `false`                                                                                                                                                                            |
| When false | Copilot loads the skill via semantic matching, `skill()` calls from parent/coordinator sessions or `general-purpose` subagents, or `/slash` commands                               |
| When true  | Strictly blocks `skill()` for both parent/coordinator sessions and `general-purpose` subagents, permitting only direct human `/slash` input and `.agent.md` `skills:` preload      |
| Use case   | Reserve for strictly human-triggered skills (`investigation` and opt-in `hve-experimentation` skills) or internal `.agent.md`-preloaded skills. Keep all other core skills `false` |

**`argument-hint`** (string, optional)

| Property    | Value                                                                                                                                |
|-------------|--------------------------------------------------------------------------------------------------------------------------------------|
| Purpose     | Shows the expected arguments when a user invokes the skill as a slash command                                                        |
| Format      | Brief text with required arguments first, then optional arguments                                                                    |
| Conventions | Use `[]` for positional arguments, `key=value` for named parameters, `{option1\|option2}` for enumerations, `...` for free-form text |
| Example     | `"input=video.mp4 [--fps={5\|10\|15\|24}] [--width=1280]"`                                                                           |

**`license`** (string, optional)

| Property | Value                                                                                         |
|----------|-----------------------------------------------------------------------------------------------|
| Purpose  | SPDX license identifier for the skill content                                                 |
| Default  | Repository license when omitted                                                               |
| Use case | Skills that incorporate third-party content under a specific license (e.g. CC-BY-SA-4.0, MIT) |
| Example  | `MIT`                                                                                         |

**`compatibility`** (string, optional)

| Property | Value                                                                                     |
|----------|-------------------------------------------------------------------------------------------|
| Purpose  | Runtime requirements or prerequisites for the skill                                       |
| Use case | Skills that depend on interpreters, CLI tools, credentials, or other runtime dependencies |
| Example  | `"Requires Python 3.11+, uv package manager, and network access for API calls"`           |

**`metadata`** (object, optional)

| Property | Value                                                                              |
|----------|------------------------------------------------------------------------------------|
| Purpose  | Provenance and versioning metadata for the skill                                   |
| Use case | Skills that track authorship, upstream framework versions, or source documentation |

Recognized metadata fields:

| Field                | Type   | Description                                                  |
|----------------------|--------|--------------------------------------------------------------|
| `authors`            | string | Author or organization responsible for the skill content     |
| `spec_version`       | string | Version of the skill specification format                    |
| `framework_revision` | string | Version of the upstream framework the skill is based on      |
| `last_updated`       | string | Date the skill was last updated in ISO 8601 format           |
| `skill_based_on`     | string | URL of the specification the skill structure is based on     |
| `content_based_on`   | string | URL of the upstream content the skill references derive from |

### Invocation Control Matrix

| `user-invocable` | `disable-model-invocation` | `/` Menu | `skill()` / Semantic Loading | Invocation Method                                                                                                   |
|------------------|----------------------------|----------|------------------------------|---------------------------------------------------------------------------------------------------------------------|
| `true` (default) | `false` (default)          | Yes      | Yes                          | Automatic, `skill()` from parent/coordinator or `general-purpose` subagents, and manual `/skill-name`               |
| `true`           | `true`                     | Yes      | No (blocked)                 | Direct human `/skill-name` or `.agent.md` `skills:` preload only (`investigation` and opt-in `hve-experimentation`) |
| `false`          | `false`                    | No       | Yes                          | Semantic match, `skills:` preload, or `skill()` activation by name                                                  |
| `false`          | `true`                     | No       | No (blocked)                 | Hidden internal skill loaded only via `.agent.md` `skills:` preload, unreachable from `/` or `skill()`              |

> [!NOTE]
> Because `disable-model-invocation: true` blocks the `skill()` tool for both parent/coordinator sessions and `general-purpose` subagents, leave it omitted (or `false`) on general core skills. When a `disable-model-invocation: true` skill (such as `investigation`) dispatches a `general-purpose` subagent, pass exact absolute file paths resolved from `<skill-context>` `Base directory` so the subagent reads references via `view` rather than calling `skill()`.

In VS Code, plugin installs prefix the plugin name to the slash command, so HVE Core's RPI skill appears as `/hve-core:rpi` (or `/hve-base:rpi` for `hve-base`). Skills copied into a project's own `.github/skills` folder appear without the prefix, as `/rpi`.

### Frontmatter Example with Optional Fields

```yaml
---
name: release-notes
description: 'Drafts release notes from commits and merged pull requests between two refs. Use when preparing a release summary.'
user-invocable: true
disable-model-invocation: false
argument-hint: "[from=<tag>] [to=HEAD] [format={markdown|text}]"
---
```

This example demonstrates a skill configured for both automatic semantic loading and manual `/release-notes` invocation, with an argument hint for its slash command.

## Reusable Slash Commands

HVE Core does not accept `.prompt.md` prompt files. The Copilot agent harness (which runs Copilot CLI, Copilot App, and VS Code's default agent runtime) does not load prompt files, so HVE Core ships reusable slash commands exclusively as user-invocable skills under `plugins/<pkg>/skills/<skill-name>/SKILL.md` (or `.github/skills/<skill-name>/SKILL.md` for repository-maintainer-only contributor commands such as `setup-local-dev`).

Legacy prompt and chat mode frontmatter schemas remain in `scripts/linting/schemas/` until separately retired, and the manifest `commands` array remains empty.

### Map a Prompt File to a Skill

| Legacy Prompt Feature               | User-Invocable Skill Counterpart                                                   |
|-------------------------------------|------------------------------------------------------------------------------------|
| File under `.github/prompts/`       | `SKILL.md` under `plugins/<pkg>/skills/<skill-name>/`                              |
| Slash command named after filename  | Slash command named after frontmatter `name` matching the skill folder             |
| `argument-hint`                     | `argument-hint` in `SKILL.md` frontmatter using the same argument conventions      |
| `${input:...}` placeholders         | Documented parameters and defaults in an `Inputs` section in the skill body        |
| `#file:` directives                 | Skill-root-relative links to bundled files or explicit workspace paths in the body |
| `agent` field running a named agent | Mode workflow in `SKILL.md` (add a `.agent.md` subagent only for strict isolation) |
| `model` field                       | Not supported on skills. Route model choice on subagent dispatch instead           |

Name each argument and its default in an `Inputs` section:

```markdown
## Inputs

* `from` (optional): Tag or commit to start after. Defaults to the latest tag.
* `to` (optional): Commit to end at. Defaults to `HEAD`.
* `format` (optional): `markdown` (default) or `text`.
```

A user then invokes `/release-notes from=v3.1.0 format=text`, and Copilot reads the parameter values directly from the message.

### Authoring and Converting Slash Commands with HVE Builder

Use `/hve-builder` to author a new skill, convert an existing `.prompt.md` file, or run read-only review and validation passes:

```text
/hve-builder mode=create targets=plugins/delivery/skills/release-notes/SKILL.md requirements="Create a user-invocable release notes skill following existing delivery skill conventions"
```

HVE Builder supports `create`, `improve`, `refactor`, `replace`, `review`, `validate`, and `conformance-tests` modes, applying `plugins/base/instructions/hve-builder.instructions.md` and dispatching a fresh-context review subagent before reporting a verdict. See [hve-builder](../reference/skills/hve-builder) for full mode details.

### Frontmatter Example with License and Metadata

```yaml
---
name: owasp-llm
description: 'OWASP Top 10 for LLM Applications (2025) vulnerability knowledge base'
license: CC-BY-SA-4.0
user-invocable: false
metadata:
  authors: "OWASP LLM Applications Security Initiative"
  spec_version: "1.0"
  framework_revision: "1.0.0"
  last_updated: "2026-02-13"
  content_based_on: "https://genai.owasp.org/resource/owasp-top-10-for-llm-applications-2025/"
---
```

This example demonstrates a skill incorporating third-party content with provenance tracking. Skills referencing external frameworks should include `license` to identify the content license and `metadata` to track source attribution.

## Plugin Manifest Registration

Distributable skills must use the canonical path `plugins/<pkg>/skills/<skill>/SKILL.md`, and the directory name must equal the skill `name`. Skills whose top-level license contains a noncommercial qualifier are not distributed, and opt-in `plugins/experimentation/` skills appear only in `plugins/experimentation/plugin.json`.

Run `npm run plugin:sync` to add the repository-relative `plugins/<pkg>/skills/<skill>` directory to the `skills` array in root `plugin.json` and `skills/<skill>` to `plugins/<pkg>/plugin.json`. Update `docs/plugins/hve-core.md` when the user-visible skill surface changes, then run `npm run plugin:validate`, `npm run validate:skills`, and `npm run docs:generate:check`.

## SKILL.md Content Structure

### Required Sections

#### 1. Title (H1)

Clear, descriptive heading matching skill purpose:

```markdown
# Video-to-GIF Conversion Skill
```

#### 2. Overview

Explains what the skill does and its approach:

```markdown
This skill converts video files to optimized GIF animations using FFmpeg two-pass palette optimization.
```

#### 3. Prerequisites

Lists installation requirements for each platform:

The resulting `SKILL.md` uses `##` for the level-two `Prerequisites` heading and
`###` for each level-three platform subsection. The following block shows the
literal Markdown source.

````markdown
## Prerequisites

FFmpeg MUST be installed and available in your system PATH.

### macOS

```bash
brew install ffmpeg
```

### Linux

```bash
sudo apt install ffmpeg
```

### Windows

```powershell
choco install ffmpeg
```
````

#### 4. Quick Start

Shows basic usage with default settings:

In the resulting `SKILL.md`, `## Quick Start` renders as a level-two heading.
The following block shows the literal Markdown source.

````markdown
## Quick Start

```bash
./scripts/convert.sh input.mp4
```
````

#### 5. Parameters Reference (when scripts are included)

Documents all configurable options with defaults. Include this section when the skill contains scripts with configurable parameters.

In the resulting `SKILL.md`, `## Parameters` renders as a level-two heading.
The following block shows the literal Markdown source.

````markdown
## Parameters

| Parameter | Default | Description  |
|-----------|---------|--------------|
| --fps     | 10      | Frame rate   |
| --width   | 480     | Output width |
````

#### 6. Script Reference (when scripts are included)

Documents both bash and PowerShell usage. Include this section when the skill contains a `scripts/` directory.

In the resulting `SKILL.md`, `## Script Reference` renders as a level-two
heading and each `###` script heading renders as level three. The following
block shows the literal Markdown source.

````markdown
## Script Reference

### convert.sh (Bash)

```bash
./convert.sh --input video.mp4 --fps 15
```

### convert.ps1 (PowerShell)

```powershell
./convert.ps1 -InputPath video.mp4 -Fps 15
```
````

#### 7. Troubleshooting

Common issues and solutions:

In the resulting `SKILL.md`, `## Troubleshooting` renders as a level-two
heading and `### Tool not found` renders as level three. The following block
shows the literal Markdown source.

````markdown
## Troubleshooting

### Tool not found

Verify the dependency is in your PATH...
````

#### 8. Attribution Footer

Do not add the standard Copilot attribution footer to `SKILL.md`. Skill definition files under `plugins/*/skills/*/SKILL.md` and `.github/skills/*/SKILL.md` must remain free of the attribution footer, and the footer should be omitted from skill documentation entirely.

## Script Requirements

Scripts are **optional** for skills. A skill can function purely as a documentation-driven knowledge package without any scripts. When a skill includes a `scripts/` directory, a PowerShell implementation is **required** and a bash implementation is **recommended** for cross-platform support.

### Bash Scripts

Bash scripts MUST:

* Use `#!/usr/bin/env bash` shebang
* Enable strict mode: `set -euo pipefail`
* Follow main function pattern
* Include usage function with `--help` support
* Check for required dependencies
* Handle platform differences (macOS vs Linux)

Validate Bash scripts with ShellCheck (`npm run lint:workflows` / repository shell checks) and mirror the behavior of the companion PowerShell script.

### PowerShell Scripts

PowerShell scripts MUST:

* Use `#Requires -Version 7.4` after the copyright header
* Use `[CmdletBinding()]` attribute
* Include comment-based help (`.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`)
* Validate parameters with `[ValidateScript()]`, `[ValidateRange()]`, or `[ValidateSet()]`
* Check for required dependencies
* Use proper error handling

Validate PowerShell scripts with PSScriptAnalyzer (`npm run lint:ps`) and Pester (`npm run test:ps`).

## Unit Testing Requirements

All skill scripts MUST include unit tests that achieve a minimum of 80% code coverage. Tests are co-located inside the skill directory to keep each skill self-contained.

### Test File Location

Place test files in a `tests/` subdirectory within the skill directory:

```text
plugins/<pkg>/skills/<skill-name>/
└── tests/
    └── <script-name>.Tests.ps1
```

### PowerShell Tests

PowerShell skill scripts require Pester 6.x tests:

* Use `.Tests.ps1` suffix matching the source script name
* Follow the same conventions as `scripts/tests/` (see [Testing Architecture](../architecture/testing))
* Pester configuration is defined at `scripts/tests/pester.config.ps1`. Co-located skill tests run when their `tests/` directories are passed to `npm run test:ps -- -TestPath <dir>` (inspect `logs/pester-summary.json` and `logs/pester-failures.json` afterward)

Minimal example:

```powershell
Describe 'Convert-VideoToGif' {
    It 'Validates input file exists' {
        { ./convert.ps1 -InputPath 'nonexistent.mp4' } | Should -Throw
    }
}
```

### Python Tests

Python skill scripts require pytest:

* Use `test_<script_name>.py` naming convention
* Place tests in the `tests/` subdirectory alongside PowerShell tests
* Configure pytest and ruff in a `pyproject.toml` at the skill root
* When a Python skill has a `tests/` directory, `[tool.ruff.lint].select` in `pyproject.toml` MUST include `"I"` so isort enforcement is active for test files
* Commit `uv.lock` alongside `pyproject.toml` at the skill root so Dependabot can resolve and patch Python dependencies under `plugins/*/skills/**`
* `npm run validate:skills` warns when `pyproject.toml` is present without `uv.lock`, and it fails when the validation run is executed with `-WarningsAsErrors`
* To suppress a pip-audit finding that has no available fix or that the supplier disputes, add a `pip-audit-known-vulnerabilities.txt` file at the skill root, next to `pyproject.toml`
  * The `pip-audit.yml` workflow runs with the skill root as its working directory and reads the file from there, so a file in any other location is ignored
  * List one vulnerability ID per line (for example `PYSEC-2025-183`). Blank lines and lines starting with `#` are skipped, and each remaining ID is passed to pip-audit as `--ignore-vuln`
  * Precede each ID with a `#` comment that names the advisory, explains why it is suppressed, and states the condition for removing the entry, such as an upstream fix or a changed disposition
  * See `plugins/planning/skills/presentation-media-production/scripts/voiceover/pip-audit-known-vulnerabilities.txt` for a worked example

<!-- cspell:ignore conftest mktemp -->
Do not commit opaque binary test fixtures such as `.pptx` or `.xlsx` files. Binary
fixtures can conceal macros, OLE objects, or other content that is difficult to audit. Generate them
from reviewable Python code in `conftest.py` and write them to pytest's temporary
directory at test time:

```python
from pathlib import Path

import pytest

from tests.fixture_factory import generate_minimal_fixture


@pytest.fixture(scope="session")
def minimal_fixture(tmp_path_factory: pytest.TempPathFactory) -> Path:
  fixture_path = tmp_path_factory.mktemp("fixtures") / "minimal.pptx"
  generate_minimal_fixture(fixture_path)
  return fixture_path
```

Keep the generator deterministic and minimal so reviewers can audit every element it
creates. If generation depends on library internals, such as bundled layout names,
declare a compatible lower-bound dependency version and explain that fixture dependency
in the dependency manifest.

### Fuzz Harness (Python Skills)

Python skills with a `tests/` directory **MUST** include a fuzz harness for OSSF Scorecard Fuzzing compliance:

* Create `tests/fuzz_harness.py` as a polyglot file that runs as both a pytest test and an Atheris fuzz target
* Add a `fuzz` dependency group with `atheris>=3.0` in `pyproject.toml`
* Add `python_files = ["test_*.py", "fuzz_harness.py"]` to `[tool.pytest.ini_options]` for pytest discovery
* The harness uses `try: import atheris` to detect availability and degrade gracefully when not installed
* Validation enforces this convention: builds fail when a Python skill has tests but no fuzz harness

### Node.js Tests

Node.js skill scripts (`.mjs`, `.cjs`, or `.js` under `scripts/`) require `node:test` unit tests:

* Place `*.test.mjs` (or `*.spec.*`) modules under the skill's `tests/` directory so `npm run validate:skills` (`Test-NodeSkillConfig`) and the PR validation `node-tests` lane discover them automatically
* Prefer Node.js built-in `node:*` modules to avoid adding third-party dependencies

### Packaging Note

Co-located `tests/` directories are automatically excluded from the VSIX extension package. No additional contributor action is needed.

## Supported Languages

Skills may include scripts in any of these supported languages. Each language has specific tooling and CI expectations.

| Language   | Script Extension    | Test Framework | Linter / Analyzer                           | CI Coverage        |
|------------|---------------------|----------------|---------------------------------------------|--------------------|
| Bash       | `.sh`               | N/A            | shellcheck                                  | Lint only          |
| Node.js    | `.mjs`/`.cjs`/`.js` | `node:test`    | `validate:skills` (`Test-NodeSkillConfig`)  | Test + coverage    |
| PowerShell | `.ps1`              | Pester 6.x     | PSScriptAnalyzer                            | Full (lint + test) |
| Python     | `.py`               | pytest         | ruff (line-length=88, target-version=py311) | Full (lint + test) |

### Requesting New Language Support

To request support for a new programming language:

1. Open a [Skill Request](https://github.com/microsoft/hve-core/issues/new?template=skill-request.yml) issue
2. Select the desired language in the Programming Language dropdown (choose "Other" if unlisted)
3. Describe the tooling requirements: test framework, linter, CI integration needs
4. A maintainer will evaluate feasibility and update this table when support is added

## Examples Directory

The `examples/` subdirectory **SHOULD** include:

* Quick usage examples for common scenarios
* Test data generation instructions
* Quality comparison guides
* Batch processing patterns

## Path Portability

Skill packages are self-contained and relocatable. The skill root directory varies by distribution context:

| Context                         | Skill Root Example                                                                               |
|---------------------------------|--------------------------------------------------------------------------------------------------|
| In-repo                         | `plugins/<pkg>/skills/<skill>/`                                                                  |
| Plugin (VS Code or Copilot CLI) | `<plugin-root>/skills/<skill>/` (focused) or `<plugin-root>/plugins/<pkg>/skills/<skill>/` (All) |
| VS Code extension               | `<extension-root>/plugins/<pkg>/skills/<skill>/`                                                 |

A workspace-root path such as `plugins/<pkg>/skills/...` or `.github/skills/...` resolves against the consumer's workspace, not against the installed plugin or extension. All file references and script paths within a skill must be relative to the skill root, never repo-root-relative.

* Use `./scripts/<script-name>.sh` instead of `./plugins/<pkg>/skills/<skill>/scripts/<script-name>.sh`
* Use `references/<reference-name>.md` instead of `plugins/<pkg>/skills/<skill>/references/<reference-name>.md`
* From files in subdirectories (such as `references/`), use `../scripts/` to reach sibling directories

This rule applies to all files in the skill: SKILL.md, reference documents, assets, and code examples in documentation. Repo-root-relative paths break portability and will fail validation.

## Semantic Skill Loading

VS Code Copilot uses progressive disclosure to load skills efficiently. Understanding this model helps authors write effective `description` fields and helps callers invoke skills correctly.

### How Skills are Discovered

Copilot reads the `name` and `description` fields from all SKILL.md files at startup. This lightweight metadata (~100 tokens per skill) enables relevance matching without loading full skill content.

### How Skills are Loaded

When a user request or caller description semantically matches a skill's `description`:

1. Level 1 (Discovery): Copilot matches the task against `name` and `description` frontmatter (always loaded, ~100 tokens per skill).
2. Level 2 (Instructions): The full SKILL.md body loads into context with script usage, parameters, and troubleshooting (under 5000 tokens recommended).
3. Level 3 (Resources): Scripts, examples, and references in the skill directory load on-demand during execution.

### Writing Effective Descriptions

The `description` field is the semantic key for automatic loading. Craft descriptions that are:

* Specific enough for accurate matching (include the primary action verb and artifact type)
* Broad enough to cover all use cases (avoid narrowing to one scenario)
* Containing searchable terms that callers naturally use

### How Callers Invoke Skills

Agents and instructions should describe the task intent rather than referencing script paths. Copilot matches task descriptions against skill `description` fields and loads the skill on demand.

An agent can also load a skill by name:

* An agent that needs a skill's rules from its first turn lists the skill in its `skills:` frontmatter. Copilot injects the `SKILL.md` body at session start, but not the files it links to.
* An agent that needs a skill later lists `skill` in its `tools` and names the skill in its body, so the agent activates it by name.

The Copilot harness does not load `#file:` directives, and `npm run lint:artifact-portability` flags any `#file:` directive outside inline code. See [Contributing Agents](custom-agents) for the agent side of these mechanisms.

Avoid hardcoded script paths, platform detection logic, or extension fallback code in caller files.

For explicit invocation, use the `/skill-name` slash command in chat.

## Validation Checklist

Before submitting your skill, verify:

### Structure

* [ ] Distributed skill directory at `plugins/<pkg>/skills/<skill-name>/` (or `.github/skills/<skill-name>/` strictly for repository-maintainer-only skills excluded from plugins and VSIX)
* [ ] `SKILL.md` present with valid frontmatter
* [ ] If `scripts/` directory exists: at least one `.ps1` file present for PowerShell/cross-platform skills (`.sh` recommended), or executable Python/Node.js modules with matching tests
* [ ] Only recognized subdirectories used (`scripts`, `references`, `assets`, `examples`, `tests`, `templates`)
* [ ] Examples README (recommended)

### Frontmatter

* [ ] Valid YAML between `---` delimiters
* [ ] `name` field present and matches directory name
* [ ] `description` field present and descriptive
* [ ] Optional: `user-invocable` set appropriately (default `true` works for most skills)
* [ ] Optional: `disable-model-invocation` set appropriately (default `false` works for most skills)
* [ ] Optional: `argument-hint` provides useful input guidance if set
* [ ] Optional: `license` set when skill content uses a specific license
* [ ] Optional: `compatibility` describes runtime requirements when applicable
* [ ] Optional: `metadata` includes provenance fields when skill references external content

### Scripts (when included)

* [ ] `scripts/` directory contains at least one `.ps1` file for PowerShell/cross-platform skills (or valid Python/Node.js modules)
* [ ] PowerShell script passes PSScriptAnalyzer
* [ ] If bash scripts are included: uses strict mode (`set -euo pipefail`) and passes ShellCheck
* [ ] When both exist, scripts implement equivalent functionality
* [ ] Help and usage documentation included

### Testing

* [ ] Unit tests present in `tests/` subdirectory
* [ ] PowerShell tests use `.Tests.ps1` naming convention
* [ ] Tests pass locally via `npm run test:ps -- -TestPath <dir>` (checking `logs/pester-summary.json` and `logs/pester-failures.json`) or `npm run test:py` / `node --test`
* [ ] Python skills include `tests/fuzz_harness.py` (required for Scorecard compliance)
* [ ] Fuzz harness passes in pytest mode: `uv run pytest tests/fuzz_harness.py -v`

### Documentation

* [ ] All required `SKILL.md` sections present
* [ ] Prerequisites documented per platform
* [ ] Parameters fully documented
* [ ] Troubleshooting section included
* [ ] Attribution footer absent

## Automated Validation

Run these commands before submission:

```bash
npm run plugin:sync                # Sync root plugin.json and plugins/<pkg>/plugin.json
npm run plugin:validate            # Validate plugin manifest drift, locators, and hooks
npm run lint:frontmatter           # Validate SKILL.md frontmatter
npm run lint:ps                    # Validate PowerShell scripts (when present)
npm run lint:md                    # Validate markdown formatting
npm run validate:skills            # Validate skill directory structure
npm run lint:artifact-portability  # Flag workspace-root paths and #file: directives
npm run test:ps -- -TestPath <dir> # Run targeted PowerShell unit tests
npm run test:py                    # Run Python unit tests (when present)
npm run docs:test                  # Run Docusaurus tests
npm run docs:generate              # Scaffold reference page under docs/reference/skills/ (new skills)
npm run lint:asset-docs            # Validate asset reference pages and AUTO-GENERATED regions
```

When a skill contains `SECURITY.md`, `npm run validate:skills` also enforces its canonical heading structure: trust buckets use `## Bucket Bn` headings, and STRIDE categories plus Risk Rating use H3 headings.

All checks **MUST** pass before merge.

## Related Documentation

* [AI Artifacts Common Standards](ai-artifacts-common): Shared standards for all contributions
* [Contributing Agents](custom-agents): Agent file guidelines
* [Contributing Instructions](instructions): Instructions file guidelines
* [Asset Reference Documentation](asset-docs): Reference page generation and authored sections
* [Agent Skills Specification](https://agentskills.io/specification): Core specification for skill structure and metadata
* [Agent Skills in VS Code](https://code.visualstudio.com/docs/agent-customization/agent-skills): VS Code integration, progressive disclosure, and frontmatter controls

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
