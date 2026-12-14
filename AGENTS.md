---
title: HVE Core Agent Instructions
description: Cross-harness repository invariants, layout, validation commands, and commit conventions for microsoft/hve-core
---

Repository-wide invariants for any AI coding agent operating in `microsoft/hve-core`. Read applicable file-scoped rules under `.github/instructions/` before editing matching files.

## Priority Rules

* Follow existing codebase conventions and styling for all changes.
* Breaking changes are acceptable; add backward-compatibility layers only when explicitly requested.
* Create or modify tests, scripts, and standalone Markdown docs only when the requested change or directly required support work needs them.
* Establish dependencies with `npm ci` per package root (repository root and `docs/docusaurus` independently) when no installation for the current lockfile is known; do not substitute `npm install` or reinstall a known-current root.
* Generic validation uses local-safe commands and never selects `ci:*` lanes; do not infer browser installation, service startup, or credentials from generic checks.
* Keep code comments brief and factual (behavior, intent, invariants, edge cases); omit narrative reasoning and remove temporal markers (phase references, dates, task IDs).
* When editing any Markdown file whose frontmatter already contains `ms.date`, update it to today's ISO 8601 date (`YYYY-MM-DD`).
* Never check or mark complete any human review checkbox (`- [ ] ...`); only a human may convert `[ ]` to `[x]`.
* Fix directly blocking or in-scope root causes; record unrelated issues without widening source changes silently.

## Repository Layout

* `.github/plugins/<pkg>/` - Focused distributable plugin packages (`plugin.json`, `agents/`, `instructions/`, `skills/`, `extensions/`).
* `plugin.json` - Root `hve-core` ("All") manifest and sole component source for the VS Code extension (`extension/`). Opt-in plugins (such as `.github/plugins/experimentation/`) are excluded from root `plugin.json` and VSIX packaging.
* `.github/plugin/marketplace.json` - Marketplace catalog and single metadata source of truth for focused plugins.
* `.github/{agents,instructions,skills}/` (root level, no package subdirectory) - Repository-maintainer-only artifacts excluded from plugin and VSIX distribution.
* `scripts/` - Automation by area (`plugins/`, `extension/`, `linting/`, `security/`, `docs/`, `devcontainer/`, `ci/`, `lib/Modules/`), with mirrored Pester tests under `scripts/tests/{category}/`.
* `docs/` - Docusaurus site (`docs/docusaurus/`), contributor guides (`docs/contributing/`), templates (`docs/templates/`), and generated reference pages (`docs/reference/`).
* `logs/` - Gitignored validation and test outputs.

## Targeted Validation Commands

Run the narrowest local-safe checks covering your changes:

* **Plugins & extension:** `npm run plugin:sync`, `npm run plugin:validate`, `npm run extension:prepare`
* **Skills & AI artifacts:** `npm run validate:skills`, `npm run lint:frontmatter`, `npm run lint:artifact-portability`, `npm run lint:asset-docs`, `npm run lint:models`
* **Workflows & security:** `npm run lint:pr-gate`, `npm run lint:workflows`, `npm run lint:permissions`, `npm run lint:workflow-runner`, `npm run lint:public-dependency-feeds`
* **Markdown & code:** `npm run lint:md`, `npm run lint:tables`, `npm run lint:md-links`, `npm run spell-check`, `npm run lint:ps`, `npm run lint:py`, `npm run lint:ts`
* **Tests:** `npm run test:ps -- -TestPath <dir>` (always invoke Pester through `npm run test:ps` and inspect `logs/pester-summary.json` / `logs/pester-failures.json`), `npm run test:py`, `npm run test:extensions`
* **Docs site:** `npm run docs:generate` (pass `-- -PruneOrphans` when removing retired assets; edit only preserved human sections after `<!-- END AUTO-GENERATED: overview -->`), `npm run validate:docs`, `npm run docs:build`

## Conventional Commit Scopes

Use Conventional Commits with directory-aligned scopes:

* `(agents)`, `(instructions)`, `(skills)`, `(plugins)` - AI artifacts and plugin manifests
* `(workflows)`, `(ci)` - GitHub Actions workflows and CI configuration
* `(scripts)`, `(extension)`, `(docs)`, `(adrs)`, `(templates)`, `(settings)`, `(build)` - Repository tooling, packaging, documentation, and build config

## File-Scoped Instructions

Check `.github/instructions/` for domain-specific rules before editing matching files:

* `ci-owned-validation.instructions.md` - `package.json` command taxonomy and CI-owned lane conventions
* `dependency-feeds.instructions.md` - Public registry and lockfile integrity policy
* `docusaurus-edits.instructions.md` - Docusaurus frontmatter, links, and authoring rules under `docs/`
* `pull-request.instructions.md` - PR template mapping, validation reporting, and plugin membership sections
* `python-skills.instructions.md` - `pyproject.toml`, `ruff`, `pytest`, and `uv.lock` requirements for Python skills
* `skill-security-model.instructions.md` - Per-skill STRIDE `SECURITY.md` requirements and classification
* `workflows.instructions.md` - GitHub Actions pinning, permissions, runners, PS modules, and devcontainer sync
