# HVE Core Agent Instructions

Repository-wide invariants for any AI coding agent operating in `microsoft/hve-core`. Read applicable file-scoped rules under `.github/instructions/` before editing matching files.

## Priority Rules

* Follow existing codebase conventions and styling for all changes.
* Breaking changes are acceptable. Add backward-compatibility layers only when explicitly requested.
* Create or modify tests, scripts, and standalone Markdown docs only when the requested change or directly required support work needs them.
* Establish dependencies with `npm ci` per package root (repository root and `docs/docusaurus` independently) when no installation for the current lockfile is known. Do not substitute `npm install` or reinstall a known-current root.
* Generic validation uses local-safe commands and never selects `ci:*` lanes. Do not infer browser installation, service startup, or credentials from generic checks.
* Keep code comments brief and factual (behavior, intent, invariants, edge cases). Omit narrative reasoning and remove temporal markers (phase references, dates, task IDs).
* Do not include inventory or section totals in documentation, including generated pages and UI copy. Name the items or link to the source list. This applies to digits, spelled-out numbers, and approximate totals. Keep numbers that define behavior, identify a step or version, record a historical fact, or explain an example.
* Never check or mark complete any human review checkbox (`- [ ] ...`). Only a human may convert `[ ]` to `[x]`.
* Fix directly blocking or in-scope root causes. Record unrelated issues without widening source changes silently.

## Repository Layout

* `plugins/<pkg>/` - Focused distributable plugin packages (`base`, `delivery`, `planning`, `trust-and-safety`, `experimentation`) with flat layout (`plugin.json`, `agents/`, `instructions/`, `skills/`, `extensions/`).
* `plugin.json` - Root `hve-core` ("All") manifest and sole component source for the VS Code extension (`extension/`). Opt-in plugins (such as `plugins/experimentation/`) are excluded from root `plugin.json` and VSIX packaging.
* `.github/plugin/marketplace.json` - Marketplace catalog and single metadata source of truth for focused plugins (`"source": "./plugins/<pkg>"`).
* `.github/{agents,instructions,skills,extensions}/` (root level, no package subdirectory) - Repository-maintainer-only artifacts excluded from plugin and VSIX distribution.
* `scripts/` - Automation by area (`plugins/`, `extension/`, `linting/`, `security/`, `docs/`, `devcontainer/`, `ci/`, `lib/Modules/`), with mirrored Pester tests under `scripts/tests/{category}/`.
* `docs/` - Docusaurus site (`docs/docusaurus/`), contributor guides (`docs/contributing/`), templates (`docs/templates/`), and flat generated reference pages (`docs/reference/{agents,instructions,skills}/<name>.md`).
* `logs/` - Gitignored validation and test outputs.

## Targeted Validation Commands

Run the narrowest local-safe read-only checks covering your changes:

* **Plugins & hooks (read-only):** `npm run plugin:validate` (`lint:plugin-manifest` + `lint:hooks`)
* **Skills & AI artifacts (read-only):** `npm run validate:skills`, `npm run lint:frontmatter`, `npm run lint:artifact-portability`, `npm run lint:asset-docs`
* **Workflows & security (read-only):** `npm run lint:pr-gate`, `npm run lint:workflows`, `npm run lint:permissions`, `npm run lint:workflow-runner`, `npm run lint:public-dependency-feeds`
* **Markdown & code (read-only):** `npm run lint:md`, `npm run lint:tables`, `npm run lint:md-links`, `npm run spell-check`, `npm run lint:ps`, `npm run lint:py`, `npm run lint:ts`
* **Tests (read-only):** `npm run test:ps -- -TestPath <dir>` (always invoke Pester through `npm run test:ps` and inspect `logs/pester-summary.json` and `logs/pester-failures.json`), `npm run test:py`, `npm run test:extensions`, `npm run test:code-review`, `npm run test:setup-local-dev`
* **Docs site (read-only checks and build):** `npm run validate:docs`, `npm run docs:build`

### File-Writing Generators and Formatters

Run these commands only when you intend to update generated manifests, extension staging files, formatted tables, or generated asset docs:

* **Plugins & extension writers:** `npm run plugin:sync`, `npm run extension:prepare`
* **Docs & Markdown writers:** `npm run docs:generate` (pass `-- -PruneOrphans` when removing retired assets, and edit only preserved human sections after `<!-- END AUTO-GENERATED: overview -->`), `npm run format:tables`, `npm run lint:md:fix`

## Conventional Commit Scopes

Use Conventional Commits with directory-aligned scopes:

* `(agents)`, `(instructions)`, `(skills)`, `(plugins)` - AI artifacts and plugin manifests
* `(workflows)`, `(ci)` - GitHub Actions workflows and CI configuration
* `(scripts)`, `(extension)`, `(docs)`, `(adrs)`, `(templates)`, `(settings)`, `(build)` - Repository tooling, packaging, documentation, and build config

## File-Scoped Instructions

Check `.github/instructions/` for domain-specific rules before editing matching files:

* `ci-owned-validation.instructions.md` - `package.json` command taxonomy and CI-owned lane conventions
* `content-policy-citation.instructions.md` - Content-policy and terms-of-service guardrails for public output and eval stimuli
* `dependency-feeds.instructions.md` - Public registry and lockfile integrity policy
* `docusaurus-edits.instructions.md` - Docusaurus structure, navigation, links, and authoring rules under `docs/`
* `licensing-posture.instructions.md` - Licensing, reproduction, and attribution posture for third-party standards in skills and tracking artifacts
* `pull-request.instructions.md` - PR template mapping, validation reporting, and plugin membership sections
* `python-skills.instructions.md` - `pyproject.toml`, `ruff`, `pytest`, and `uv.lock` requirements for Python skills
* `skill-security-model.instructions.md` - Per-skill STRIDE `SECURITY.md` requirements and classification
* `workflows.instructions.md` - GitHub Actions pinning, permissions, runners, PS modules, and devcontainer sync
