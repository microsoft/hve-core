---
description: 'Comprehensive coding guidelines and instructions for hve-core'
---

# General Instructions

Items in the Highest Priority Rules section from attached instructions files override any conflicting guidance.

<!-- <highest-priority-rules> -->
## Priority Rules

* Conventions and styling from the codebase take precedence for all changes.
* Instructions files not already attached are read before deciding on edits.
* Breaking changes are acceptable.
* Backward-compatibility layers or legacy support are added only when explicitly requested.
* Tests, scripts, and one-off markdown docs are created or modified only when the requested change or its directly required support work needs them.
* Before a dependency-backed npm command, establish the relevant package root with `npm ci` when no successful installation for its current lockfile is known. Treat the repository root and `docs/docusaurus` independently; do not substitute `npm install` or reinstall a known-current root.
* Generic validation uses local-safe commands and does not select `ci:*` commands. A command in a plan, README, template, prior log, catalog, or error is a reference, not an execution request. A task that specifically asks to run or reproduce a named CI lane may use its ordinary `ci:*` command.
* Browser installation, model or moderation environments, service startup, credentials, execution outside the sandbox, interactive UI, and adjacent CI lanes are separate actions. Do not infer them from generic validation or a failed command.

Rules for comments:

* Remain brief and factual, describing behavior, intent, invariants, and edge cases.
* Thought processes, step-by-step reasoning, and narrative comments do not appear in code.
* Comments that contradict current behavior are removed or updated.
* Temporal markers (phase references, dates, task IDs) are removed from code files during any edit.

Rules for markdown frontmatter:

* When editing any Markdown file whose frontmatter already contains an `ms.date` field, update that field to today's date.
* Format the date using ISO 8601 (`YYYY-MM-DD`), matching the existing `ms.date` convention.

Rules for human review checkboxes:

* Agents never check or mark complete any human review checkbox (for example, `- [ ] Reviewed and validated by a qualified human reviewer`). Only a human may convert `[ ]` to `[x]` on review checkboxes.
* Backlog managers must verify that all human review checkboxes are checked before processing artifacts into a backlog. If any checkbox is unchecked, halt processing and inform the user that human review is required first.

Rules for fixing errors:

* Fix directly blocking or in-scope problems. Record unrelated problems without widening source changes or command execution silently.
* Root-cause fixes are preferred over symptom-only patches.
* Further investigation of the codebase or through tools is always allowed.
<!-- </highest-priority-rules> -->

<!-- <project-structure> -->
## Project Structure

This repository contains documentation, scripts, and tooling for the HVE (Hyper Velocity Engineering) Core project.

### Directory Organization

The project is organized into these main areas:

* Documentation (`docs/`) - Getting started guides, templates, RPI workflow documentation, and contribution guidelines.
* Scripts (`scripts/`) - Automation for linting, security validation, extension packaging, and development tools.
* Skills (`SKILL.md`) - Self-contained skill directories grouped by package.
* Extension (`extension/`) - VS Code extension source and packaging.
* GitHub Configuration (`.github/`) - Workflows, instructions, agents, skills, composite actions, and issue templates, typically organized into `{package-id}` subdirectories.
* Root plugin manifest (`plugin.json`) - Complete inventory for `hve-core` (All) and the source of the VS Code extension's contributions.
* Marketplace catalog (`.github/plugin/marketplace.json`) - Maps installable plugin names to their manifest directories.
* Logs (`logs/`) - Output from validation and analysis scripts.

### Scripts Organization

Scripts are organized by function:

* Shared artifact libraries (`scripts/lib/Modules/`) - Reusable artifact and validation helpers.
* Extension (`scripts/extension/`) - Extension packaging and preparation.
* Linting (`scripts/linting/`) - Markdown validation, link checking, frontmatter validation, model reference validation, and PowerShell analysis.
* Devcontainer (`scripts/devcontainer/`) - Lockfile integrity validation and infrastructure change log generation.
* Security (`scripts/security/`) - Dependency pinning validation, SHA staleness checks, and action version consistency.
* Library (`scripts/lib/`) - Shared utilities such as verified downloads.
* Plugins (`scripts/plugins/`) - Plugin manifest synchronization and validation.

### Skills Organization

Keep each skill's `SKILL.md`, scripts, references, and assets together in its owning package. Use the manifest's `skills` paths to find the distributable skill directories.

### Cross-Kind Artifact References

Generic authoring guidance uses portable paths such as `.github/skills/<skill>/SKILL.md` and does not assume a package directory. HVE-Core packaging may add a `{package-id}` layer as an optional host packaging convention.

The Copilot agent harness does not load `#file:` directives, so artifacts reach each other by name:

* An agent that needs a skill's rules when it starts lists the skill in its `skills:` frontmatter, which preloads the skill body.
* An agent that needs a skill later activates it by name and lists `skill` in its `tools`.
* An agent that depends on a path-specific instruction reads that instruction file by name first. Copilot applies path-specific instructions only after a matching file is read or edited.
* Subagents receive no custom instructions. A subagent gets its rules from its own body, a preloaded skill, or its parent's dispatch prompt.
* Inside a skill, link bundled files with paths relative to the skill root.
* Ensure every distributable cross-kind target is included by the plugin manifest's tracked path-and-license classification.

### Documentation Structure

* HVE Guide (`docs/hve-guide/`) - Project lifecycle stages and role-specific guides.
  * Lifecycle (`docs/hve-guide/lifecycle/`) - AI-assisted project lifecycle stage documentation.
  * Roles (`docs/hve-guide/roles/`) - Role-specific guides for engineers, leads, architects, and other contributors.
* Getting Started (`docs/getting-started/`) - Installation and first workflow guides with multiple setup methods.
* RPI (`docs/rpi/`) - Research, Plan, Implement, Review, and Follow-up workflow documentation.
* Contributing (`docs/contributing/`) - Guidelines for instructions, skills, agents, and AI artifacts.
* Templates (`docs/templates/`) - Output, plan, and record templates that agents and skills use.

### Documentation Templates

Common output formats live in `docs/templates/`; domain templates ship with their owning skills:

* `docs/templates/full-review-output-format.md` - Code review full output format.
* `docs/templates/standards-review-output-format.md` - Standards review output format.
* `docs/templates/engineering-fundamentals.md` - Engineering fundamentals reference.
* `docs/templates/user-journey-template.md` - User journey template.
* `.github/plugins/project-planning/skills/project-planning/adr-author/templates/adr-template-solutions.md` - Architecture decision record template.
* `.github/plugins/sdlc-security/skills/security/incident-response/assets/templates/rca-template.md` - Root cause analysis template.

The `requirements-author` skill owns the canonical Business Requirements Document template at `templates/brd/brd-full.md`.

### Copilot Tracking

The `.copilot-tracking/` directory (gitignored) contains AI-assisted workflow artifacts:

* Work Items (`.copilot-tracking/workitems/`) - ADO work item discovery and planning.
* Pull Requests (`.copilot-tracking/pr/`) - PR reference generation, handoff, and review tracking.
* Changes (`.copilot-tracking/changes/`) - Implementation changes, amendments, and divergences.
* Plans (`.copilot-tracking/plans/`) - Ordinary plan checklists.
* Research (`.copilot-tracking/research/`) - Technical research findings and subagent research outputs.
* Reviews (`.copilot-tracking/reviews/`) - Completed review evidence.
  * Architecture reviews (`.copilot-tracking/reviews/architecture/`) - System Architecture Reviewer records that preserve review analysis while linked ADRs retain decision authority.
* ADRs (`.copilot-tracking/adrs/`) - Architecture Decision Record drafts.
* BRD Sessions (`.copilot-tracking/brd-sessions/`) - Business requirements document session state.
* PRD Sessions (`.copilot-tracking/prd-sessions/`) - Product requirements document session state.
* GitHub Issues (`.copilot-tracking/github-issues/`) - GitHub issue search, triage, and workflow tracking.
* HVE Builder (`.copilot-tracking/hve-builder/`) - Prompt-engineering discovery, authoring, review, and validation evidence.
* Documentation (`.copilot-tracking/documentation/`) - Documentation workflow session tracking.
* Challenges (`.copilot-tracking/challenges/YYYY-MM-DD/`) - Challenge session Q&A logs, unresolved items, and scope records from `rpi-challenger` sessions.

RPI and HVE Builder records follow `copilot-tracking.instructions.md`; ADO, Jira, and GitHub use their own backlog tracking instructions. `copilot-tracking-location.instructions.md` explains how each workflow locates and searches its gitignored tracking directory.

### Agents and Subagents

Group agents by package, with subagents in the package's `subagents/` directory beneath its agents.
Parent agents name subagents by their `name` value, such as Codebase Profiler. The Copilot subagent tool dispatches by name, so nesting depth does not matter.

When dispatching subagents for parallel speedup, fresh-context isolation, or token efficiency, explicitly specify `model`, `reasoning_effort`, and `context_tier` for each subagent task rather than leaving them unset (which inherits the calling model). Default to the latest models in the **same model family** as the calling model unless user or repository instructions override that choice:

* **Google Gemini 4:** `gemini-4-hydrogen` (`low`/`medium` effort) for fast, high-volume, or well-defined tasks; `gemini-4-neon` (`medium`/`high` effort) for higher-reasoning tasks; `gemini-4-carbon` (`long_context`) when available for long, deeply complex reasoning.
* **Anthropic Claude 5.5:** `claude-haiku-5.5` for fast/well-defined tasks; `claude-sonnet-5.5` for standard/higher-reasoning tasks; `claude-opus-5.5` (`long_context`) for complex reasoning.
* **OpenAI GPT-6:** `gpt-6-luna` for fast/well-defined tasks; `gpt-6.2-sol` for standard/higher-reasoning tasks; `gpt-6.2-astra` (`long_context`) for complex reasoning.
* **Microsoft MAI Code 2:** `mai-code-2-flash` for fast/high-volume tasks; `mai-code-2` for higher-reasoning tasks.

### Plugin and Extension Packaging

Each installable plugin has a manifest and one matching catalog entry. The entry's repository-relative `source` points to the manifest directory. The manifest, not the catalog, lists components using paths inside that directory. When plugins share an artifact, their manifests reference the same tracked source.

The root `plugin.json` includes all distributable components and supplies the supported contributions to the VS Code extension. Adding a marketplace choice does not create another VSIX. Hooks remain outside plugin membership.

* After a distributable artifact changes, run `npm run plugin:sync`, then `npm run plugin:validate`. Check that entries match manifests by name and metadata, paths stay within their roots, and the manifests cover the eligible tracked components.
* Run `npm run extension:prepare` or `npm run extension:prepare:prerelease` to refresh the single `extension/package.json` and `extension/README.md`. Stable and PreRelease contain the same component set.
* After adding, changing, moving, or removing a documentable agent, instruction, or skill, run `npm run docs:generate` and commit the matching page under `docs/reference/`. The generator owns page frontmatter and the prefix through `<!-- END AUTO-GENERATED: overview -->`; edit only the preserved `When to use it`, applicable `How to use it`, and `Example usage` tail. Do not edit generated regions or catalog indexes by hand.
<!-- </project-structure> -->

<!-- <script-operations> -->
## Script Operations

* Scripts follow instructions provided by the codebase for convention and standards.
* Scripts used by the codebase have an `npm run` script for ease of use.
* Plugin synchronization writes manifest metadata. The marketplace distributes the checked-in files directly, without a generated `plugins/` tree or ZIP archive.
* Artifacts at the root of `.github/agents/`, `.github/instructions/`, or `.github/skills/` (without a package subdirectory) are repo-specific and excluded from plugin membership and extension packaging. Validation enforces this rule.

PowerShell scripts follow PSScriptAnalyzer rules from `scripts/linting/PSScriptAnalyzer.psd1` and include proper comment-based help. Validation runs via `npm run lint:ps` with results output to `logs/`.

### Commit Message Scopes

The `git-commit` skill's `references/commit-message.md` defines the format for both `/git-commit` and VS Code commit message generation.

Commit message scopes map to repository directories:

* `(agents)` = `.github/agents/`
* `(instructions)` = `.github/instructions/`
* `(skills)` = `.github/skills/`
* `(templates)` = `.github/ISSUE_TEMPLATE/`
* `(workflows)` = `.github/workflows/`
* `(extension)` = `extension/`
* `(scripts)` = `scripts/`
* `(docs)` = `docs/`
* `(adrs)` = Architecture Decision Records
* `(settings)` = Configuration files (`.vscode/`, linter configs)
* `(build)` = Build system and dependencies
* `(ci)` = CI/CD configuration changes

### Frontmatter Schema Validation

Frontmatter schemas are stored in `scripts/linting/schemas/`. Schema-to-file mapping is defined in `scripts/linting/schemas/schema-mapping.json`. Run `npm run validate:frontmatter` or `pwsh scripts/linting/Validate-MarkdownFrontmatter.ps1` to validate.

### PowerShell Conventions

* Copyright header validation: `scripts/linting/Test-CopyrightHeaders.ps1` (also used by bash scripts).
* Shared CI helpers module: `scripts/lib/Modules/CIHelpers.psm1`.
* Test directories follow the pattern `scripts/tests/{category}/Test-*.Tests.ps1`.
* Test organization mirrors source: `scripts/linting/` tests live in `scripts/tests/linting/`, `scripts/security/` tests live in `scripts/tests/security/`.

### Documentation Operations

The Documentation agent scans these directories for documentation coverage analysis:

* `docs/` - Primary documentation tree.
* `scripts/` - Script-level markdown files and inline documentation.
* `extension/` - Extension packaging documentation.
* `.github/` - Agent, instruction, and skill documentation.

Validation commands for documentation quality:

* `npm run lint:md` - Markdown linting.
* `npm run lint:frontmatter` - Frontmatter validation.
* `npm run lint:md-links` - Markdown link checking.
* Parse JSON output from `logs/` when available for structured validation results.
<!-- </script-operations> -->

<!-- <coding-agent-environment> -->
## Coding Agent Environment

Copilot Coding Agent uses a cloud-based GitHub Actions environment, separate from the local devcontainer. The `.github/workflows/copilot-setup-steps.yml` workflow pre-installs tools to match devcontainer capabilities.

### Pre-installed Tools

* Node.js (version from `.node-version`) with npm dependencies from `package.json`
* Python (version from `.python-version`)
* uv and uvx for Python package management and skill dependency sync
* PowerShell 7 with PSScriptAnalyzer, PowerShell-Yaml, and Pester 6.2.0 modules
* shellcheck for bash script validation, pinned and checksum-verified from `scripts/security/tool-checksums.json`
* zizmor for GitHub Actions security auditing, pinned and checksum-verified from `scripts/security/tool-checksums.json`
* cosign for artifact manifest signing

### Using npm Scripts

Use package scripts for applicable validation. Start with the local-safe aggregate or a targeted check, and use [the validation guide](../docs/contributing/validation.md) for CI-owned lane prerequisites and direct local reproduction.

* `npm run validate:local` - Run the non-mutating, locally safe repository validation aggregate
* `npm run validate:docs` - Run non-mutating documentation lint, label, type, and component checks
* `npm run lint:tables` - Check Markdown table formatting without modifying files
* `npm run format:tables` - Markdown table formatting
* `npm run lint:md:fix` - Apply the explicit Markdown fixer
* `npm run lint:<area>` - Run the targeted non-mutating check that owns the changed area
* `npm run test:ps -- -TestPath <path>` - Run bounded PowerShell tests
* `npm run test:ps` - PowerShell tests
* `npm run test:py` - Python tests via pytest

### PowerShell Testing

PowerShell tests run exclusively through `npm run test:ps`. Never invoke Pester or test scripts directly.

Run specific tests by passing a `-TestPath` argument:

```bash
npm run test:ps -- -TestPath "scripts/tests/linting/"
npm run test:ps -- -TestPath "scripts/tests/security/Test-DependencyPinning.Tests.ps1"
```

Test results are always written to the `logs/` directory:

* `logs/pester-summary.json` - Overall pass/fail counts, duration, and result status.
* `logs/pester-failures.json` - Failure details including test name, file path, error message, and stack trace.

#### Inline execution protocol

Pipe output through `tail` to capture the summary:

```bash
npm run test:ps 2>&1 | tail -20
npm run test:ps -- -TestPath "scripts/tests/linting/" 2>&1 | tail -20
```

After the command completes, read `logs/pester-summary.json` to confirm overall status. If failures exist, read `logs/pester-failures.json` to identify which tests failed and why. If `logs/pester-summary.json` does not exist, review the terminal output for startup errors. Use tools that include ignored files when searching the `logs/` directory since it is gitignored.

### Python Skill Configuration

Python skills include a `pyproject.toml` validated by `validate:skills` via `Test-PythonSkillConfig`. Required and recommended sections:

* `[tool.ruff]` - Required. Enables `lint:py` compatibility across all Python skills.
* `[tool.ruff.lint]` - Recommended. Configures rule selection (e.g., `select = ["E", "F", "I", "W"]`; include `"I"` when `tests/` exists).
* `[tool.pytest.ini_options]` - Required when the skill contains a `tests/` directory.
* `tests/fuzz_harness.py` - Optional. When present for OSSF Scorecard fuzzing, pair it with a `fuzz` dependency group (`atheris>=3.0`, kept separate from `dev`) and `python_files = ["test_*.py", "fuzz_harness.py"]`.
* `ruff` in dev dependencies - Recommended. Ensures the linter is available in the skill's virtual environment.
* `uv.lock` - Recommended at the skill root when Python dependencies exist so Dependabot can resolve and patch vulnerable dependencies via `.github/skills/**`.

### PowerShell Module Installation in Workflows

Workflows install PowerShell modules via the composite action
`.github/actions/setup-ps-modules/action.yml`. This action caches modules
keyed on `scripts/security/ps-module-versions.json` and retries installation
with exponential backoff on PSGallery failures. The action always installs to
`CurrentUser` scope because the cache path is hardcoded to the CurrentUser
module location. Do not use inline `Install-Module` steps in workflows; use
the composite action instead. The `copilot-setup-steps.yml` workflow calls
`scripts/security/Install-PSModules.ps1` directly with `-Scope CurrentUser`
because the Copilot coding-agent runner is not elevated; `AllUsers` targets
`/usr/local/share/powershell/Modules` and fails with admin-rights errors that
retries cannot recover. `CurrentUser` installs to the same runner user's module
path the agent reads, so no caching or elevation is required.

### Environment Synchronization

The `copilot-setup-steps.yml` and `.devcontainer/scripts/on-create.sh` share most tools but differ intentionally: gitleaks is devcontainer-only (not needed during agent-driven development). When adding or removing tools in either environment, evaluate whether both need the change and update accordingly.
Every downloaded tool's version and checksums come from `scripts/security/tool-checksums.json`; register a new tool there first, because `scripts/security/Test-ToolVersionConsistency.ps1` fails PR validation when a hard-coded copy disagrees.
Workflows install uv with the `.github/actions/setup-uv` composite action, which reads the manifest and verifies the checksum; do not use `astral-sh/setup-uv`.
<!-- </coding-agent-environment> -->

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
