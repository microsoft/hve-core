# Build System and Validation

Reference for fork owners and maintainers customizing HVE Core plugin manifest sync, frontmatter schemas, and local validation scripts. For repository contributor setup, narrow test runners, and CI-owned lanes, see [Validation Commands and CI-Owned Lanes](../contributing/validation) and the [Contributing Guides](../contributing/).

## Plugin Manifest Synchronization

Root `plugin.json` is the deterministic manifest for the `hve-core` (All) plugin and VS Code VSIX. Component paths are repository-relative and discovered from flat focused directories under `plugins/<pkg>/` (excluding opt-in `plugins/experimentation/` from root `plugin.json`).

`npm run plugin:sync` invokes `scripts/plugins/Sync-PluginManifest.ps1`, deriving `agents`, `rules`, `skills`, and `extensions` from git-tracked plugin paths. `commands` stays empty because HVE Core ships no prompt files. Metadata is preserved, version comes from root `package.json`, and no `hooks` field is emitted.

`npm run plugin:validate` runs `lint:plugin-manifest` and `lint:hooks` in read-only mode to verify root membership, `.github/plugin/marketplace.json` metadata parity, source containment, tracked coverage, and hook manifests.

```bash
npm run plugin:sync
npm run plugin:validate
```

> [!IMPORTANT]
> The repository root is the Copilot plugin root. Keep distributable artifacts in canonical flat `plugins/<pkg>/` directories rather than creating copied plugin trees or ZIP bundles.

## Schema Validation System

YAML frontmatter in typed AI artifacts and structured ADR records validates against JSON schemas stored in `scripts/linting/schemas/` and `plugins/planning/skills/architecture/assets/schemas/`. Ordinary documentation Markdown files carry no YAML frontmatter and receive no frontmatter schema.

### Schema Files

:::table{caption="Frontmatter schemas and the files they validate"}

| Schema                                | Applies To                                                                 |
|---------------------------------------|----------------------------------------------------------------------------|
| `adr-frontmatter.schema.json`         | `docs/planning/adrs/[0-9][0-9][0-9][0-9]-*.md`                             |
| `adr-consistency-rules.schema.json`   | `scripts/linting/rules/adr-consistency-rules.json`                         |
| `instruction-frontmatter.schema.json` | `plugins/*/instructions/*.instructions.md`, `.github/**/*.instructions.md` |
| `agent-frontmatter.schema.json`       | `plugins/*/agents/*.agent.md`, `.github/**/*.agent.md`                     |
| `prompt-frontmatter.schema.json`      | `plugins/*/prompts/*.prompt.md`, `.github/**/*.prompt.md`                  |
| `skill-frontmatter.schema.json`       | `plugins/*/skills/*/SKILL.md`, `.github/skills/**/SKILL.md`                |
| `chatmode-frontmatter.schema.json`    | `.github/**/*.chatmode.md`                                                 |

:::

Because the Copilot harness does not load prompt files and HVE Core ships no prompt or chat mode files, the `prompt-frontmatter` and `chatmode-frontmatter` mappings match nothing. `agent-frontmatter.schema.json` rejects `handoffs`, `agents`, and `argument-hint`.

### Pattern Mapping

`scripts/linting/schemas/schema-mapping.json` maps path globs to schema files from most specific to least specific. `Validate-MarkdownFrontmatter.ps1 -EnableSchemaValidation` runs schema validation as an advisory overlay while enforcing required frontmatter and Markdown footer rules.

### Planner State Schemas

`scripts/linting/schemas/` also stores JSON Schemas for planner session `state.json` files persisted under `.copilot-tracking/`:

| Schema                            | Validates                                                    |
|-----------------------------------|--------------------------------------------------------------|
| `accessibility-state.schema.json` | `.copilot-tracking/accessibility/{project-slug}/state.json`  |
| `rai-state.schema.json`           | `.copilot-tracking/rai-plans/{project-slug}/state.json`      |
| `security-state.schema.json`      | `.copilot-tracking/security-plans/{project-slug}/state.json` |
| `sssc-state.schema.json`          | `.copilot-tracking/sssc-plans/{project-slug}/state.json`     |

Each schema is authoritative for required keys, field types, enums, and defaults. These schemas are validated in VS Code via `json.schemas` in `.vscode/settings.json` and tested by Pester (`npm run test:ps -- -TestPath "scripts/tests/linting/"`).

### Adding Custom Schemas in a Fork

1. Add a JSON schema file under `scripts/linting/schemas/`.
2. Register the glob pattern, scope name, and schema filename in `scripts/linting/schemas/schema-mapping.json`.
3. Run `npm run lint:frontmatter` to confirm validation passes.

## Common npm Scripts

Consult `package.json` for the complete script inventory and [Validation Commands and CI-Owned Lanes](../contributing/validation) for command taxonomy and CI-owned lanes.

| Category  | Representative Scripts                                                                                                                                                |
|-----------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Linting   | `validate:local`, `lint:md`, `lint:tables`, `lint:md-links`, `lint:frontmatter`, `lint:ps`, `lint:py`, `lint:ts`, `lint:workflows`, `lint:zizmor`, `lint:permissions` |
| Skills    | `validate:skills`, `lint:artifact-portability`, `lint:artifact-notices`, `lint:asset-docs`                                                                            |
| Plugins   | `plugin:sync`, `plugin:validate`, `extension:prepare`, `extension:package`, `extension:package:prerelease`                                                            |
| Testing   | `test:ps -- -TestPath <dir>`, `test:py`, `test:extensions`, `test:code-review`, `test:setup-local-dev`                                                                |
| Docs site | `validate:docs`, `docs:build`, `docs:generate`, `docs:generate:check`                                                                                                 |

## Customizing Validation in a Fork

* Edit `.markdownlint.json` to adjust Markdown linting rules or custom regex checks.
* Edit `scripts/linting/PSScriptAnalyzer.psd1` to change PowerShell static analysis rules (`npm run lint:ps` writes outputs under `logs/`).
* Add custom scripts under `scripts/linting/`, write structured outputs to `logs/`, register npm scripts in `package.json`, and include local-safe checks in `validate:local`.

Run targeted checks for fast feedback during development, and run `npm run validate:local` before pushing:

```bash
npm run lint:md -- docs/customization/packages.md
npm run lint:frontmatter
npm run validate:local
```

## Related Contributor Documentation

* [Validation Commands and CI-Owned Lanes](../contributing/validation): Local-safe validation defaults, narrow test runners, and CI-owned lanes
* [Eval Contracts and CI](../contributing/evals-ci): Offline Vally `0.23.0` spec linting, deterministic contracts, and scheduled live evals
* [Testing Architecture](../architecture/testing): Modular validation layers and Pester test suites
* [GitHub Actions Workflows](../architecture/workflows): PR validation, release automation, and scheduled lanes

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
