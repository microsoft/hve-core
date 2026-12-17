# Contributing

Contribute code, documentation, scripts, or AI artifacts to HVE Core. Read the route that matches your change type before opening a pull request.

## Route by Change Type

| Change Type                              | Where to Start                                                                                                                            |
|------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| Report a bug or suggest an enhancement   | [Reporting Bugs](#reporting-bugs) or [Suggesting Enhancements](#suggesting-enhancements)                                                  |
| Contribute a skill or slash command      | [Contributing Skills](./docs/contributing/skills.md) and [Reusable Slash Commands](./docs/contributing/skills.md#reusable-slash-commands) |
| Contribute an instruction file           | [Contributing Instructions](./docs/contributing/instructions.md)                                                                          |
| Contribute a guard-isolated subagent     | [Contributing Custom Agents](./docs/contributing/custom-agents.md)                                                                        |
| Update scripts, tooling, or workflows    | [Your First Code Contribution](#your-first-code-contribution) and [Validation Commands](./docs/contributing/validation.md)                |
| Improve documentation or Docusaurus site | [Improving The Documentation](#improving-the-documentation)                                                                               |
| Prepare or verify a release              | [Release Process Guide](./docs/contributing/release-process.md)                                                                           |

## Build and Validation Requirements

### Required Tools

Point local environments to the pinned runtimes in [`.node-version`](./.node-version) (Node.js `26.13.1`) and [`.python-version`](./.python-version) (Python `3.12.16`).

| Tool                      | Purpose                                    |
|---------------------------|--------------------------------------------|
| Node.js `26.13.1`         | Root validation, Node tests, and docs site |
| Python `3.12.16` and `uv` | Python skill tests, linting, and audits    |
| markdownlint-cli2         | Markdown style and formatting checks       |
| cspell                    | Spell checking across repository files     |
| markdown-table-formatter  | Markdown table column alignment            |
| markdown-link-check       | Markdown link target validation            |
| PowerShell 7.4+           | Linting, manifest sync, and Pester tests   |
| PSScriptAnalyzer (module) | PowerShell static analysis                 |
| PowerShell-Yaml (module)  | YAML validation via PowerShell             |
| Pester 6.x (module)       | PowerShell test framework                  |

### Validation Commands

Run the narrowest local-safe command that covers your change. See [Validation Commands and CI-Owned Lanes](./docs/contributing/validation.md) for package-root setup (`npm ci` at repository root and `docs/docusaurus` independently), narrow test runners, and CI-owned lanes.

```bash
npm run validate:local                       # Local-safe validation aggregate
npm run lint:md                              # Markdown linting
npm run lint:tables                          # Markdown table format check
npm run lint:md-links                        # Markdown link check
npm run lint:frontmatter                     # Typed-artifact frontmatter and footer check
npm run lint:artifact-portability            # Skill and agent path portability check
npm run lint:asset-docs                      # Asset reference page sync check
npm run validate:skills                      # Skill structure check
npm run plugin:validate                      # Plugin manifest drift, locator, and hook check
npm run lint:ps                              # PowerShell static analysis
npm run lint:py                              # Python linting
npm run lint:ts                              # TypeScript check
npm run lint:workflows                       # Workflow and composite action validation
npm run spell-check                          # Spell check
npm run test:ps -- -TestPath <dir>           # Targeted Pester tests (logs/pester-summary.json)
npm run test:py                              # Python test suites
npm run test:extensions                      # Copilot extension and canvas tests
npm run test:code-review                     # Code review skill and canvas tests
npm run test:setup-local-dev                 # Setup Local Dev script tests
npm --prefix evals run lint:eval-specs       # Offline Vally 0.23.0 eval spec lint
npm --prefix evals run test:eval-contracts   # Offline deterministic eval contract tests
```

`lint:workflows` and `lint:workflows:gated` (part of `validate:local`) need the workflow validator's npm dependencies (`npm ci --prefix scripts/linting/workflow-validator --ignore-scripts`) and the exact ShellCheck version from `scripts/security/tool-checksums.json` on `PATH`. See [Workflow Validation](./scripts/linting/README.md#workflow-validation) for details.

`ci:*` names CI-owned lanes and is not selected by generic local validation. For AI artifact checks, see [AI Artifacts Common Standards](./docs/contributing/ai-artifacts-common.md).

### Development Environment

Use the repository [DevContainer](./.devcontainer/README.md) whenever possible so runtime versions, linters, and SHA-verified security tools match CI automatically.

## Label Management

Repository labels are declared in [`.github/labels.yml`](./.github/labels.yml) and synchronized by [`.github/workflows/label-sync.yml`](./.github/workflows/label-sync.yml) on pushes to `main` or through `workflow_dispatch`.

| Task           | How                                                                                                                                                          |
|----------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Add a label    | Add `name`, `color` (bare hex without `#`), and `description` to `.github/labels.yml`, then merge to `main`                                                  |
| Update a label | Edit the existing entry's `color` or `description`                                                                                                           |
| Rename a label | Add the old name to the canonical entry's `aliases` array so synchronization migrates existing assignments                                                   |
| Delete a label | Remove it in the [GitHub Labels UI](https://github.com/microsoft/hve-core/labels) because label synchronization is additive and does not delete removed keys |

## Code of Conduct

This project and everyone participating in it is governed by the [Code of Conduct](./CODE_OF_CONDUCT.md). For maintainer authority, decision-making processes, and role definitions, see [GOVERNANCE.md](./GOVERNANCE.md).

## I Have a Question

Check the [README](./README.md), [docs/](./docs/README.md), and existing [GitHub Issues](https://github.com/microsoft/hve-core/issues) first. If your question remains open, [file a new issue](https://github.com/microsoft/hve-core/issues/new) with reproduction context and your client or runtime versions.

## I Want To Contribute

> ### Legal Notice
>
> When contributing to this project, you must agree that you have authored 100% of the content, that you have the necessary rights to the content, and that the content you contribute may be provided under the project license.

### Reporting Bugs

#### Before Submitting a Bug Report

* Confirm you are testing against a current commit or release.
* Check [GitHub Issues](https://github.com/microsoft/hve-core/issues) for an existing report.
* Gather OS and platform details, runtime versions (Node.js, Python, PowerShell, Copilot client), exact commands, and observed output.

#### How Do I Submit a Good Bug Report?

Open an [Issue](https://github.com/microsoft/hve-core/issues/new) with expected behavior, actual behavior, and minimal reproduction steps. Maintainers triage reports with `needs-repro` when reproduction details are missing and `needs-fix` once confirmed.

### Suggesting Enhancements

#### Before Submitting an Enhancement

* Read the [README](./README.md) and [docs/](./docs/README.md) to confirm the capability does not already exist.
* Search existing [GitHub Issues](https://github.com/microsoft/hve-core/issues) and comment on an open proposal before opening a duplicate.
* Confirm the enhancement benefits HVE Core users broadly rather than a single internal workflow.

#### How Do I Submit a Good Enhancement Suggestion?

Open a [GitHub Issue](https://github.com/microsoft/hve-core/issues/new) with a clear title, current behavior, proposed behavior, concrete usage examples, and why alternatives fall short.

### Your First Code Contribution

* Open or claim a [GitHub Issue](https://github.com/microsoft/hve-core/issues/new) before starting substantial work.
* Reference related issues in commits and pull request bodies (for example, `Fixes #123` or `Relates to #456`).
* Use Conventional Commits with directory-aligned scopes as documented in [AGENTS.md](./AGENTS.md#conventional-commit-scopes).
* Pull requests targeting `main` require reviews from assigned Code Owners and must pass `PR Validation Success` (see [Branch Protection](./docs/contributing/branch-protection.md)).

### Improving The Documentation

Follow the documentation inventory rule in [AGENTS.md](./AGENTS.md#priority-rules) and the Docusaurus authoring rules in [`.github/instructions/docusaurus-edits.instructions.md`](./.github/instructions/docusaurus-edits.instructions.md). Name items or link to the source list rather than writing inventory totals.

For AI artifact documentation, see [AI Artifact Contributions](#ai-artifact-contributions) and [Asset Reference Documentation](./docs/contributing/asset-docs.md).

## AI Artifact Contributions

Distributable AI artifacts live in flat packages under `plugins/<pkg>/` (`base`, `delivery`, `planning`, `trust-and-safety`, and opt-in `experimentation`). Repository-maintainer-only artifacts live directly under `.github/{agents,instructions,skills,extensions}/` and stay excluded from plugin manifests and VSIX packaging.

> [!IMPORTANT]
> HVE Core Maintainers review [`TRANSPARENCY-NOTE.md`](./TRANSPARENCY-NOTE.md) at least every 180 days, and whenever intended uses, functionality, release stage, or reliability, safety, accuracy, or performance findings change.

### Getting Started with AI Artifacts

Start at the [AI Artifacts Contributing Hub](./docs/contributing/README.md) for artifact standards, manifest registration, and validation commands.

### Artifact Types

| Artifact Type  | Purpose                                                                                             | Guide                                                                            |
|----------------|-----------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------|
| Skills         | Self-contained workflow and knowledge bundles, including user-invocable reusable slash commands     | [Skills Guide](./docs/contributing/skills.md)                                    |
| Slash commands | Reusable slash commands authored as skills (HVE Core does not accept `.prompt.md` files)            | [Reusable Slash Commands](./docs/contributing/skills.md#reusable-slash-commands) |
| Instructions   | Path-scoped coding and workflow conventions matched by `applyTo` globs                              | [Instructions Guide](./docs/contributing/instructions.md)                        |
| Custom agents  | Rare guard-isolated subagents (`user-invocable: false`) requiring strict tool or persona boundaries | [Custom Agents Guide](./docs/contributing/custom-agents.md)                      |

### Essential Resources

* [Common Standards](./docs/contributing/ai-artifacts-common.md): Shared quality gates, path portability, and manifest workflow
* [Asset Reference Documentation](./docs/contributing/asset-docs.md): Generating and authoring `docs/reference/` pages
* [Evals in CI](./docs/contributing/evals-ci.md): Offline Vally `0.23.0` contracts, weekly live evals on `main`, and funded pilot boundaries
* [Release Process](./docs/contributing/release-process.md): Promotion ladder, VSIX attestation, OpenVEX, and post-tag recovery
* [Branch Protection](./docs/contributing/branch-protection.md): Ruleset checks, review requirements, and merge queue policy
* [Project Roadmap](./docs/contributing/ROADMAP.md): Historical roadmap snapshot pending maintainer refresh

### Quick Reference

* Distributable plugins: [`plugins/`](./plugins/) (`plugins/<pkg>/{agents,instructions,skills,extensions}/`)
* Repository-maintainer-only artifacts: [`.github/agents/`](./.github/agents/), [`.github/instructions/`](./.github/instructions/), [`.github/skills/`](./.github/skills/)

## Dependabot Pull Requests

[`.github/dependabot.yml`](./.github/dependabot.yml) groups weekly updates into the `plugins`, `devcontainer`, and `hve-core` multi-ecosystem groups, with one explicit `package-ecosystem: uv` entry per Python project directory.

Dependabot PRs are reviewed automatically by the `dependency-pr-review` workflow for most dependency manifests (`package.json`, `package-lock.json`, `pyproject.toml`, `uv.lock`, and `.devcontainer/**`). PRs that bump pinned action SHAs inside `.github/workflows/*.yml` are **not** covered by automated review because GitHub strips secrets from workflow-file PRs. Maintainers review and merge those workflow bumps manually after checking SHA pinning, upstream release notes, and license compatibility.

## Pull Request Inactivity Policy

Pull requests that remain inactive accumulate merge conflicts and delay feedback. For issue and discussion inactivity policy, see [Inactivity Closure Policy](./GOVERNANCE.md#inactivity-closure-policy).

### Active Pull Requests

The inactivity clock runs only while waiting on the author. Reviewer delays do not count against the author.

| Stage  | Trigger                                                           | Label                 | Action                  |
|:-------|:------------------------------------------------------------------|:----------------------|:------------------------|
| Active | Author activity within the past 14 days while `waiting-on-author` | (none)                | Normal review cycle     |
| Paused | PR is labeled `waiting-on-reviewer`                               | `waiting-on-reviewer` | Inactivity clock paused |
| Stale  | 14 days without author activity while `waiting-on-author`         | `stale`               | Reminder comment posted |
| Closed | 7 days after `stale` label without author activity                | `closed-stale`        | PR closed with summary  |

* Apply `waiting-on-author` when reviewers request changes or conflicts need resolution.
* Apply `waiting-on-reviewer` after addressing feedback and awaiting re-review.

### Draft Pull Requests

Draft PRs are exempt from inactivity closure. Marking a draft ready for review starts the active lifecycle.

### Exemptions

PRs in draft state, labeled `do-not-close`, or labeled `waiting-on-reviewer` are exempt from automatic closure. Authors can reopen a stale-closed PR at any time with updated changes.

## Style Guides

### Local Development Setup

Use the repository [DevContainer](./.devcontainer/README.md) for local development, or install the pinned runtimes from [`.node-version`](./.node-version) (`26.13.1`) and [`.python-version`](./.python-version) (`3.12.16`) alongside PowerShell 7.4 and `uv`.

Run `npm ci` independently at the repository root and in `docs/docusaurus/` when working on the documentation site.

To test local HVE Core plugins live from this clone across VS Code, VS Code
Agents App, GitHub Copilot App, and Copilot CLI without copying files or editing
manifests, use the repository-only `/setup-local-dev` contributor skill or the
`npm run plugin:local:*` commands (`npm run plugin:local:list`,
`npm run plugin:local:install -- <plugin>`, always placing `--` before flags
such as `--dry-run`, `--json`, or `--scope`). Keep `/setup-local-dev` distinct
from `/hve-setup`, which end users run in consumer repositories to install,
configure, upgrade, or validate HVE Core.

See [VS Code Workspace Settings](./.vscode/README.md#live-local-plugin-testing) and [Copilot Plugin Setup](./docs/getting-started/methods/cli-plugins.md#live-directory-marketplace) for details and host caveats.

### Coding Conventions

* Follow `plugins/delivery/instructions/markdown.instructions.md` and `plugins/delivery/instructions/writing-style.instructions.md` for Markdown and prose.
* Run `npm run lint:md`, `npm run lint:tables`, and `npm run spell-check` before committing documentation changes.
* Use `npm run format:tables` to align Markdown tables when needed.

### Copyright and License Headers

Source files require copyright and SPDX license headers to satisfy OpenSSF Best Practices badge criteria. See [Copyright Header Guidelines](./docs/contributing/copyright-headers.md) for format and placement rules by language.

## Testing Requirements

New functionality MUST include focused tests covering introduced or fixed behavior.

### When Tests Are Required

* New PowerShell scripts require corresponding `*.Tests.ps1` files.
* Bug fixes should include a regression test when feasible.
* Documentation-only or configuration-only changes do not require new tests.

CI reports PowerShell coverage at an 18% informational baseline. Focus on meaningful behavior coverage rather than chasing percentages.

### Test Conventions

| Item    | Convention                                                                            |
|---------|---------------------------------------------------------------------------------------|
| Scripts | `scripts/tests/` mirroring `scripts/` (`*.Tests.ps1`, Pester 6.x)                     |
| Skills  | Co-located `tests/` inside `plugins/<pkg>/skills/<skill-name>/tests/` (or `.github/`) |
| Node/JS | `node:test` modules (`*.test.mjs`) run via targeted `npm run test:*` scripts          |
| Python  | `pytest` suites (`test_*.py`) plus `tests/fuzz_harness.py` per Python skill           |

### Running Tests Locally

Run the narrowest runner matching your change:

```bash
npm run test:ps -- -TestPath scripts/tests/plugins/   # Check logs/pester-summary.json and logs/pester-failures.json
npm run test:py                                       # Python skill suites
npm run test:extensions                               # Copilot extension and canvas suites
npm run test:code-review                              # Code review skill and canvas tests
npm run test:setup-local-dev                          # Local plugin script tests
```

Always run Pester through `npm run test:ps` rather than raw `Invoke-Pester`, and inspect `logs/pester-summary.json` and `logs/pester-failures.json` afterward.

## Release Process

Releases use [release-please](https://github.com/googleapis/release-please) across a one-way promotion ladder from `main` to `release/prerelease` to `release/stable`.

### How Releases Work

1. Merge reviewed changes to `main` using Conventional Commits (see [commit message conventions](./plugins/delivery/skills/git-workflow/references/commit-message.md)).
2. Review and merge the `main` to `release/prerelease` promotion PR (creates no tag), then merge release-please's managed PreRelease PR to create `prerelease-v<version>` and trigger VSIX packaging and attestation via `release-vsix-publish.yml`.
3. Review and merge the `release/prerelease` to `release/stable` promotion PR (creates no tag), then merge the managed Stable PR to create `v<version>`, package and attest the VSIX, attach Stable OpenVEX via `vex-attest.yml`, and publish the release.

### Version Allocation

Release versions are branch-owned: PreRelease uses odd minor versions and Stable uses even minor versions. Commit types organize changelog sections without automatically selecting patch, minor, or major bumps.

### Commit Message Examples

```bash
git commit -m "feat(skills): add validation rule for skill manifests"
git commit -m "fix(workflows): correct frontmatter validation path"
git commit -m "docs(contributing): clarify local plugin testing"
```

See the [Release Process Guide](./docs/contributing/release-process.md) for signer pinning, SLSA provenance, SPDX attestations, Stable OpenVEX, and post-tag recovery runbooks.

### Release Validation

All releases must pass spell checking, Markdown linting, table formatting, dependency pinning, and full `PR Validation Success` checks.

## Attribution

This guide is based on **contributing.md**. [Make your own](https://contributing.md/)!

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
