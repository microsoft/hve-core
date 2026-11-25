---
title: Build Workflows
description: GitHub Actions CI/CD pipeline architecture for validation, security, and release automation
sidebar_position: 3
author: WilliamBerryiii
ms.date: 2026-12-10
ms.topic: overview
keywords:
  - github actions
  - workflows
  - ci/cd
---

HVE Core uses GitHub Actions for continuous integration, quality validation, security scanning, and release automation. The workflow architecture emphasizes reusable components and parallel execution for fast feedback.

## Pipeline Overview

```mermaid
flowchart TD
    accTitle: CI and Release Pipeline Architecture
    accDescr: Pull request validation gates merges, then managed PreRelease and Stable branch ladders create tags and publish packages, while scheduled and manual workflows handle maintenance and recovery.
    subgraph PR["Pull Request"]
        direction TB
        PR1[PR Opened/Updated] --> PV[pr-validation.yml]
        PV --> LINT[Linting Jobs]
        PV --> SEC[Security Jobs]
        PV --> TEST[Test Jobs]
    end

    subgraph PRE["PreRelease"]
        direction TB
        MERGE[Merge to main] --> PREP[Pre-Release Promotion Preparation]
        PREP --> PROMO[Review main to PreRelease Promotion]
        PROMO -->|merge, no tag| PRE_RP[Pre-Release Preparation PR-only mode]
        PRE_RP --> PRE_REL[Review managed PreRelease PR]
        PRE_REL -->|merge| PRE_DRAFT[Release-please Creates Tag and Draft]
        PRE_DRAFT -->|tag push| PRE_EVIDENCE[Sole Post-tag VSIX Producer]
        PRE_EVIDENCE --> PRE_PUBLISH[App-token Prerelease Publication]
        PRE_PUBLISH --> PRE_MARKET[Pre-Release Marketplace Publish]
    end

    subgraph STABLE["Stable"]
        direction TB
        PRE_PUBLISH --> ST_PREP[Stable Release Preparation]
        ST_PREP --> ST_PROMO[Review PreRelease to Stable Promotion]
        ST_PROMO -->|merge, no tag| ST_RP[Stable Release Preparation PR-only mode]
        ST_RP --> ST_REL[Review managed Stable PR]
        ST_REL -->|merge| ST_DRAFT[Release-please Creates Tag and Draft]
        ST_DRAFT -->|tag push| ST_EVIDENCE[Sole Post-tag VSIX Producer]
        ST_EVIDENCE --> ST_PUBLISH[App-token Stable Publication]
        ST_PUBLISH --> ST_MARKET[Stable Marketplace Publish]
    end

    subgraph SCHED["Scheduled"]
        direction TB
        CRON[Weekly Sunday 2AM] --> WEEKLY[weekly-security-maintenance.yml]
        WEEKLY --> SECCHECK[Security Checks]
    end

    subgraph MANUAL["Manual"]
        direction TB
        DISPATCH[Preparation or Marketplace Dispatch] --> PREP
        DISPATCH --> ST_PREP
        DISPATCH --> PUB[Channel Marketplace Workflow]
        PUB --> VSCE[Publish to Marketplace]
    end
```

## Workflow Inventory

| Workflow                             | Trigger                                                                    | Purpose                                                                                                 |
|--------------------------------------|----------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------|
| `pr-validation.yml`                  | Pull request, manual                                                       | Pre-merge quality gate for main, develop, and both release branches                                     |
| `release-prerelease-prepare.yml`     | Push to `main` (a merged PR), manual                                       | Open the reviewed `main` to `release/prerelease` promotion PR                                           |
| `release-prerelease.yml`             | Push to `release/prerelease` (a merged PR)                                 | Prepare metadata or create the exact odd-minor tag and draft                                            |
| `release-stable.yml`                 | Published PreRelease, manual                                               | Open the reviewed `release/prerelease` to `release/stable` promotion PR                                 |
| `release-stable-publish.yml`         | Push to `release/stable` (a merged PR)                                     | Prepare metadata or create the exact even-minor tag and draft                                           |
| `release-vsix-publish.yml`           | Push of `v*` or `prerelease-v*`                                            | Produce and publish the exact immutable channel release                                                 |
| `weekly-security-maintenance.yml`    | Sunday 2 AM UTC, manual                                                    | Scheduled security posture review                                                                       |
| `weekly-validation.yml`              | Schedule, manual                                                           | Weekly full validation sweep                                                                            |
| `security-scan.yml`                  | Push to main/develop                                                       | CodeQL security validation                                                                              |
| `release-marketplace-stable.yml`     | Published Stable release, manual                                           | VS Code extension Marketplace publishing                                                                |
| `release-marketplace-prerelease.yml` | Published PreRelease, manual                                               | VS Code extension pre-release publishing                                                                |
| `marketplace-release-watch.yml`      | Hourly schedule (at :17), manual                                           | Compares Marketplace versions with releases and verifies each new package's attestation                 |
| `publisher-toolchain-digest.yml`     | Pull request to main that changes the publisher toolchain                  | Checks the committed Marketplace publisher toolchain digest against a clean install                     |
| `copilot-setup-steps.yml`            | Manual                                                                     | Coding agent environment setup                                                                          |
| `devcontainer-change-log.yml`        | Push to main/develop                                                       | Logs devcontainer infrastructure file changes to the step summary                                       |
| `devcontainer-lockfile-check.yml`    | Reusable                                                                   | Validates devcontainer lockfile integrity and SHA-256 pinning                                           |
| `scorecard.yml`                      | Schedule, push, dispatch after a release is published                      | OpenSSF Scorecard security analysis                                                                     |
| `codeql-analysis.yml`                | Sunday 4 AM UTC                                                            | Weekly CodeQL security scan with threshold gate (also reusable)                                         |
| `dependency-review.yml`              | Push to main/develop, pull request                                         | PR vulnerability review; push/non-fork PR dependency submission; SBOM on main push only (also reusable) |
| `sha-staleness-check.yml`            | Manual                                                                     | SHA reference freshness check (also reusable)                                                           |
| `deploy-docs.yml`                    | Push to main, manual, dispatch from the backlog publisher or demo renderer | Docusaurus documentation site deployment                                                                |
| `create-stale-docs-issues.yml`       | Schedule                                                                   | Automated stale docs issue creation from ms.date freshness                                              |
| `msdate-freshness-check.yml`         | Schedule, manual                                                           | ms.date freshness validation across documentation                                                       |
| `label-sync.yml`                     | Push to main, manual                                                       | Repository label synchronization                                                                        |
| `workflow-permissions-scan.yml`      | Schedule, manual                                                           | GitHub Actions permissions audit                                                                        |
| `weekly-gh-code-scanning.yml`        | Monday 3 AM UTC, manual                                                    | Weekly code-scanning issue filing, including dismissed-still-detected alerts and exception follow-up    |
| `vex-detect.yml`                     | Schedule, release, manual                                                  | Dependency vulnerability scan and VEX triage issue; starts VEX Draft after default-branch scans         |

GitHub Agentic Workflow markdown files (`issue-triage.md`, `issue-implement.md`, `pr-review.md`, `dependency-pr-review.md`, `doc-update-check.md`, and `vex-draft.md`) compile to `*.lock.yml` workflows and are documented in [Agentic Workflows](agentic-workflows).

### Reusable Workflows

Individual validation workflows called by orchestration workflows:

| Workflow                              | Purpose                                                               | npm Script                                                       |
|---------------------------------------|-----------------------------------------------------------------------|------------------------------------------------------------------|
| `markdown-lint.yml`                   | Markdownlint validation                                               | `npm run lint:md`                                                |
| `spell-check.yml`                     | cspell dictionary check                                               | `npm run spell-check`                                            |
| `frontmatter-validation.yml`          | AI artifact frontmatter schemas                                       | `npm run lint:frontmatter`                                       |
| `markdown-link-check.yml`             | Broken link detection                                                 | `npm run lint:md-links`                                          |
| `link-lang-check.yml`                 | Link language validation                                              | `npm run lint:links`                                             |
| `workflow-validation-scan.yml`        | Workflow and composite action validation                              | `npm run lint:workflows`                                         |
| `zizmor-scan.yml`                     | zizmor `pedantic` audit of workflows and actions, gated by exceptions | `npm run lint:zizmor`                                            |
| `ps-script-analyzer.yml`              | PowerShell static analysis                                            | `npm run lint:ps`                                                |
| `table-format.yml`                    | Markdown table formatting                                             | `npm run format:tables`                                          |
| `typescript-check.yml`                | TypeScript type checking                                              | `npm run lint:ts`                                                |
| `pester-tests.yml`                    | PowerShell unit tests                                                 | `npm run test:ps`                                                |
| `skill-validation.yml`                | Skill structure validation                                            | `npm run validate:skills`                                        |
| `dependency-pinning-scan.yml`         | Dependency pinning validation                                         | N/A (PowerShell direct)                                          |
| `sha-staleness-check.yml`             | SHA reference freshness*                                              | N/A (PowerShell direct)                                          |
| `codeql-analysis.yml`                 | CodeQL security scanning and threshold gate*                          | `npm run security:codeql-gate` (gate only)                       |
| `dependency-review.yml`               | Dependency vulnerability review*                                      | N/A (GitHub native)                                              |
| `gh-code-scanning.yml`                | Code scanning alert and exception status retrieval                    | N/A (PowerShell direct)                                          |
| `create-gh-code-scanning-issues.yml`  | File code scanning issues and follow up on tracked exceptions         | N/A (bash + gh CLI direct)                                       |
| `extension-provenance-signer.yml`     | Split VSIX packaging, attestation, and upload                         | N/A                                                              |
| `copyright-headers.yml`               | Copyright header validation                                           | `npm run validate:copyright`                                     |
| `gitleaks-scan.yml`                   | Secret detection scanning                                             | N/A (gitleaks direct)                                            |
| `plugin-validation.yml`               | Plugin manifest, locator, and hook validation                         | `npm run plugin:validate`                                        |
| `extension-marketplace-publish.yml`   | Extension marketplace publishing                                      | N/A                                                              |
| `python-lint.yml`                     | Python lint and format checks (ruff)                                  | `npm run lint:py`                                                |
| `pytest-tests.yml`                    | Python unit tests                                                     | `npm run test:py`                                                |
| `pip-audit.yml`                       | Python dependency auditing                                            | N/A (pip-audit direct)                                           |
| `fuzz-tests.yml`                      | Python fuzz testing                                                   | N/A (pytest direct)                                              |
| `docusaurus-tests.yml`                | Docusaurus test suite                                                 | N/A (npm test)                                                   |
| `model-validation.yml`                | Model reference validation                                            | `npm run lint:models`                                            |
| `ai-artifact-validation.yml`          | AI artifact structure validation                                      | `npm run lint:ai-artifacts`, `npm run lint:artifact-portability` |
| `devcontainer-lockfile-check.yml`     | Devcontainer lockfile integrity                                       | `npm run validate:devcontainer-lockfile`                         |
| `action-version-consistency-scan.yml` | Action version consistency                                            | `npm run lint:version-consistency`                               |
| `tool-version-consistency-scan.yml`   | Tool, runtime, and tool-lock versions against the manifest            | `npm run lint:tool-version-consistency`                          |
| `action-pin-provenance-scan.yml`      | Action pin comments and commits against upstream tags                 | `npm run lint:action-pin-provenance`                             |

Workflows marked with `*` are dual-purpose: they accept `workflow_call` for reuse by orchestration workflows and also run independently via their own triggers.

### Composite Actions

Composite actions package reusable step sequences that workflows invoke directly. Unlike reusable workflows (called via `uses:` at the job level with `workflow_call`), composite actions are referenced as steps within a job.

| Action             | Purpose                                                     | Reference                                  |
|--------------------|-------------------------------------------------------------|--------------------------------------------|
| `setup-ps-modules` | Cached PowerShell module install with retry                 | `uses: $/.github/actions/setup-ps-modules` |
| `setup-uv`         | Checksum-verified uv install from the tool manifest         | `uses: $/.github/actions/setup-uv`         |
| `setup-shellcheck` | Checksum-verified shellcheck install from the tool manifest | `uses: $/.github/actions/setup-shellcheck` |
| `setup-zizmor`     | Checksum-verified zizmor install from the tool manifest     | `uses: $/.github/actions/setup-zizmor`     |

The `setup-ps-modules` action caches modules keyed on `scripts/security/ps-module-versions.json` and retries
installation with exponential backoff on PSGallery failures. Its `enable-cache` input defaults to `auto`, which
mirrors `setup-uv`: it skips the cache on tag pushes and on `release`, `workflow_run`, and `pull_request_target`
events, and `merge_group` runs restore without saving. Each pinned module is checked against its recorded SHA-256
content hash after install and after a cache restore. Workflows that need PowerShell modules must use
`uses: $/.github/actions/setup-ps-modules` instead of inline `Install-Module` steps, consistent with the
convention recorded in `.github/copilot-instructions.md`.

The `setup-uv` action installs the uv version and per-architecture SHA-256 recorded in `scripts/security/tool-checksums.json`, fails when the download or the installed version does not match, and caches the uv cache directory with `actions/cache`.
Its default `enable-cache: auto` caches on GitHub-hosted runners except for `release`, tag `push`, `pull_request_target`, and `workflow_run` events, and `merge_group` runs restore without saving. Workflows must use it instead of `astral-sh/setup-uv`; `Test-ToolVersionConsistency.ps1` fails PR validation on any `astral-sh/setup-uv` step.

## PR Validation Pipeline

The `pr-validation.yml` workflow serves as the primary quality gate for all pull requests. It runs linting, security, and testing jobs in parallel, then funnels all of them into a single required check.

```mermaid
flowchart LR
    accTitle: Pull Request Validation Job Groups
    accDescr: Linting, analysis, and security validation groups run in parallel, then every job feeds the pr-validation-success aggregator gate that branch protection requires.
    subgraph "Linting"
        ML[markdown-lint]
        SC[spell-check]
        TF[table-format]
        TSC[typescript-check]
        WV[workflow-validation-scan]
        FV[frontmatter-validation]
        LLC[link-lang-check]
        MLC[markdown-link-check]
        CH[copyright-headers]
    end

    subgraph "Analysis"
        PSA[psscriptanalyzer]
        PT[pester-tests]
        PY[pytest]
        NT[node-tests]
        SV[skill-validation]
        PV[plugin-validation]
    end

    subgraph "Security"
        DPC[dependency-pinning-check]
        DCL[devcontainer-lockfile-check]
        NA[npm-audit]
        CQL[codeql]
        GLS[gitleaks-scan]
        ZZ[zizmor-scan]
    end

    Linting --> GATE[pr-validation-success]
    Analysis --> GATE
    Security --> GATE
    GCC[gate-completeness-check] --> GATE
```

### Jobs

| Job                             | Reusable Workflow                     | Validates                                                                         |
|---------------------------------|---------------------------------------|-----------------------------------------------------------------------------------|
| osv-lockfile-gate               | Inline (`Test-OsvLockfileGate.ps1`)   | Malicious-package advisories (`MAL-`) in lockfiles, before any dependency install |
| change-range                    | Inline                                | Immutable change range for changed-file lanes                                     |
| spell-check                     | `spell-check.yml`                     | Spelling across all files                                                         |
| markdown-lint                   | `markdown-lint.yml`                   | Markdown formatting rules                                                         |
| table-format                    | `table-format.yml`                    | Markdown table structure                                                          |
| typescript-check                | `typescript-check.yml`                | TypeScript type checking                                                          |
| psscriptanalyzer                | `ps-script-analyzer.yml`              | PowerShell code quality                                                           |
| discover-python-projects        | Inline                                | Enumerates Python project directories                                             |
| discover-node-projects          | Inline                                | Enumerates Node project directories (skills and slide decks)                      |
| python-lint                     | `python-lint.yml`                     | Python code quality, per project                                                  |
| copyright-headers               | `copyright-headers.yml`               | Copyright header compliance                                                       |
| workflow-validation-scan        | `workflow-validation-scan.yml`        | Workflow parser, custom checks, and shellcheck                                    |
| pester-tests                    | `pester-tests.yml`                    | PowerShell unit tests                                                             |
| pytest                          | `pytest-tests.yml`                    | Python unit tests, per project                                                    |
| copilot-otel-runtime-tests      | `pytest-tests.yml`                    | Copilot OTEL runtime tests                                                        |
| node-tests                      | `node-tests.yml`                      | Node unit tests, per project (skills and slide decks)                             |
| accessibility-browser-smoke     | Inline                                | Accessibility runner contract tests, browser smoke test                           |
| fuzz-tests                      | `fuzz-tests.yml`                      | Fuzz harness runs, per project                                                    |
| pip-audit                       | `pip-audit.yml`                       | Python dependency vulnerabilities                                                 |
| docusaurus-tests                | `docusaurus-tests.yml`                | Documentation site build and tests                                                |
| frontmatter-validation          | `frontmatter-validation.yml`          | AI artifact metadata                                                              |
| adr-consistency-validation      | `adr-consistency-validation.yml`      | ADR consistency                                                                   |
| ai-artifact-validation          | `ai-artifact-validation.yml`          | AI artifact structure                                                             |
| asset-docs-validation           | `asset-docs-validation.yml`           | Asset documentation                                                               |
| msdate-freshness                | `msdate-freshness-check.yml`          | `ms.date` freshness                                                               |
| plugin-validation               | `plugin-validation.yml`               | Plugin manifest, locator, hooks                                                   |
| skill-validation                | `skill-validation.yml`                | Skill directory structure                                                         |
| eval-validation                 | `eval-validation.yml`                 | Eval definitions                                                                  |
| link-lang-check                 | `link-lang-check.yml`                 | Link accessibility                                                                |
| markdown-link-check             | `markdown-link-check.yml`             | Broken links                                                                      |
| dependency-pinning-check        | `dependency-pinning-scan.yml`         | Dependency pinning                                                                |
| devcontainer-lockfile-check     | `devcontainer-lockfile-check.yml`     | Devcontainer lockfile integrity                                                   |
| workflow-permissions-check      | `workflow-permissions-scan.yml`       | Workflow permission scopes                                                        |
| workflow-runner-check           | `workflow-runner-scan.yml`            | Workflow runner labels                                                            |
| dangerous-workflow-check        | `dangerous-workflow-scan.yml`         | Dangerous workflow patterns                                                       |
| action-version-consistency-scan | `action-version-consistency-scan.yml` | Action version consistency                                                        |
| tool-version-consistency-scan   | `tool-version-consistency-scan.yml`   | Tool, runtime, and tool-lock versions                                             |
| action-pin-provenance-scan      | `action-pin-provenance-scan.yml`      | Action pins against upstream tags and history                                     |
| zizmor-scan                     | `zizmor-scan.yml`                     | zizmor `pedantic` workflow audit                                                  |
| gitleaks-scan                   | `gitleaks-scan.yml`                   | Secret detection                                                                  |
| npm-audit                       | Inline                                | npm dependency vulnerabilities                                                    |
| codeql                          | `codeql-analysis.yml`                 | Code security patterns                                                            |
| gate-completeness-check         | Inline                                | That the gate's `needs:` list covers every job                                    |
| pr-validation-success           | Inline                                | Aggregates every validation job into one required check                           |

Every job that installs or restores dependencies waits for `osv-lockfile-gate`, which runs first, and a contract test fails when one does not. Apart from that gate, the validation jobs run in parallel, so feedback stays fast. Dynamic test matrix jobs (`pytest`, `node-tests`) fan out across projects discovered by `discover-python-projects` and `discover-node-projects`.

For Node projects, discovery inspects both skill directories under `.github/skills` and slide deck directories under `slides/*` containing unit or spec test files (`*.test.*` or `*.spec.*`). While `node-tests` defaults to running only when JS-family files change, slide decks (and the `hve-slides` skill) supply a custom `changed-paths-pattern` to also trigger on HTML, CSS, and JSON source changes.

The validation jobs are not the merge gate: `pr-validation-success` lists every one of them in its `needs:` and is the single check branch protection requires, so it fails if any of them fails or is skipped. `gate-completeness-check` runs `Test-PrValidationGate.ps1 -FailOnViolation` to enforce that the `needs:` list stays in sync with the job set, so a newly added job cannot silently bypass the gate.

## Release Promotion and Publication

The preparation workflows each contain exactly two jobs:

| Workflow                         | Jobs                                     | Source and target                        |
|----------------------------------|------------------------------------------|------------------------------------------|
| `release-prerelease-prepare.yml` | `prepare-promotion`, `open-promotion-pr` | `main` to `release/prerelease`           |
| `release-stable.yml`             | `prepare-promotion`, `open-promotion-pr` | `release/prerelease` to `release/stable` |

Each preparation starts from the target branch, merges the current source,
restores target-owned release metadata, writes the exact `release-as`, and
opens a reviewed PR. Promotion heads are stable per hop and are updated without
force. The promotion merge creates no tag.

The merge-driven (push) release workflows resolve the pull request merged by
each push and accept only the exact promotion or managed head for their
channel. A promotion merge selects PR-only mode. A managed PR merge
selects tag-only mode, and release-please creates
`prerelease-v<version>` for PreRelease or `v<version>` for Stable plus the
matching draft at that managed merge commit.

### Release Version Allocation

Ordinary version allocation is branch-owned. PreRelease reads the current
`release/prerelease` version and returns the same major, minor plus two, and
patch zero. Stable reads the promoted PreRelease version and returns the
promoted major, promoted minor plus one, and patch zero. Current Stable state
only rejects a candidate that does not advance it. The ordinary sequence is
`3.3.101` to `3.5.0` to `3.6.0`.

No commit classification or automatic patch, minor, or major release class
participates in ordinary allocation. The plugin manifest and VSIX use the same
channel version. A major-line transition is an explicit maintainer input:
dispatching `Stable Release Preparation` with `target-major` promotes the
selected PreRelease to `<target-major>.0.0`. PreRelease preparation also reads the current
`release/stable` version, so after a Stable major transition the next
PreRelease steps to the first odd minor above it, for example `4.1.0` after
`4.0.0`. The first Stable release uses a one-time `bootstrap` dispatch that
promotes `main` directly while `release/stable` sits at its seed. A Stable patch or hotfix still requires a separate explicit
manifest and release-state decision. Odd/even minor parity is repository policy
aligned with VS Code Marketplace guidance and behavior, not a requirement of
`MAJOR.MINOR.PATCH` syntax.

### Release Channel Jobs

`release-prerelease.yml` and `release-stable-publish.yml` each contain only
`resolve-merge`, `validate-trigger`, `release-please`, and `sync-release-pr`. They
start on the push a reviewed merge produces, and `resolve-merge` finds that pull
request read-only, so every release-app job runs on a ref the
`release-governance` environment admits. They remain
reviewed, pre-tag workflows. They validate the promotion or managed head,
synchronize committed release state, and let release-please create the exact
immutable tag and draft.

The resulting tag push starts `release-vsix-publish.yml`, the sole post-tag
producer for both channels. It validates the protected exact tag, source
commit, channel, expected release branch, and synchronized committed state. It
performs bounded exact-draft discovery through 12 attempts separated by 10
seconds. A matching draft proceeds through dependency SBOM generation,
packaging and attestation, provenance verification, publication, and milestone
closure. Stable additionally retains OpenVEX attestation, verification notes,
and a best-effort dependency diff when a previous dependency SBOM is available.

`extension-provenance-signer.yml` provides the signer path and separates duties. Its
`package` job installs dependencies and packages the extension with only
`contents: read`. Its dependent privileged `attest` job receives the fixed-name
VSIX and dependency SBOM through digest-checked transfers. It does not install
dependencies or package the extension. No job both packages and signs.

Verification is cryptographic first, then semantic and fail closed. GitHub CLI
verification authenticates the exact subject digest, signer workflow and
revision, source ref and revision, and hosted-runner constraint. Policy then
requires the exact subject and digest, SLSA provenance v1, GitHub Actions
`workflow/v1`, the `push` event, a GitHub-hosted runner, the expected external
parameters, one resolved source dependency, and the expected builder identity.

If the producer sees a matching published release, it verifies the exact asset
set and provenance without rebuilding. Recovery depends on the observed state.
A tag-only state first requires release-please to complete the exact draft; a
draft-only state first requires release-please to materialize the tag. Once the
tag and release both exist, rerun the original immutable tag-push workflow.
Partial draft assets can be replaced before publication, but every required job
and provenance check must pass before the one-way publish operation. The
producer has no default `workflow_dispatch` path. Never move, delete, or
recreate a release tag, create a replacement release identity, or convert a
published release back to draft. The finite discovery window fails closed on
uncertain state and does not guarantee draft visibility.

Both channels publish their draft with a release GitHub App token. The
resulting `published` event triggers a separate Marketplace workflow, which
consumes only the VSIX from that published GitHub release and does not rebuild.
Main is not part of either release completion graph. It remains a ref-less
development-tip channel sourced from canonical `.github` content and is not
updated by release completion. Release branches, immutable tags, and published
releases own release state and history.

Tag governance is a mandatory activation prerequisite. Both rulesets are
active: `release-tags-creation-by-release-app` restricts creation only and
grants a bypass to the Release App, and `release-tags-immutable` restricts
updates, deletion, and force pushes with no bypass. No release has run under
them yet. The signer cannot see bypass lists, so an administrator audits them
before each release (see the release process).

This architecture does not establish SLSA Build Level 3. Future Stable and
PreRelease releases still need successful runtime evidence, active governance
evidence, platform assurance mapping, and qualified human review before making
that claim.

The `microsoft/hve-core` plugin registration sources canonical content from
`.github` through the main catalog. An explicit marketplace refresh and plugin
update are required for that catalog, which has no release gate or release
attestation. Each push to `main` publishes an unattested dependency SBOM,
described in
[Continuous Main SBOM](../contributing/release-process.md#continuous-main-sbom).
There are no release-channel plugin registrations; PreRelease and Stable retain
reviewed, release-gated, SBOM-covered, and attested immutable VSIX delivery
through exact tags.

## Security Workflows

### Weekly Security Maintenance

The `weekly-security-maintenance.yml` workflow runs every Sunday at 2AM UTC on the default branch, providing scheduled security posture review. Manual dispatch uses the selected ref.

| Job                     | Purpose                                       |
|-------------------------|-----------------------------------------------|
| validate-pinning        | Verify dependency pinning compliance          |
| check-staleness         | Detect outdated SHA references                |
| codeql-analysis         | Full CodeQL security scan with threshold gate |
| dangerous-workflow-scan | Advisory homegrown and Poutine scans          |
| summary                 | Aggregate execution and dependency status     |

The weekly caller reuses `dangerous-workflow-scan.yml` with both scanners advisory,
SARIF and artifact uploads enabled, and only read-content/SARIF-write permissions.
PR validation retains the blocking homegrown gate. A successful advisory job does not
prove zero findings or successful analysis; inspect its logs and retained SARIF.
See [Dangerous Workflow Detection](../security/dangerous-workflow-detection) for baseline
dispositions and acknowledgment removal conditions.

### Security Validation Tools

| Tool                     | Script                                         | Checks                                                                                                    |
|--------------------------|------------------------------------------------|-----------------------------------------------------------------------------------------------------------|
| Dependency Pinning       | `Test-DependencyPinning.ps1`                   | Actions use SHA refs; npm uses exact versions                                                             |
| SHA Staleness            | `Test-SHAStaleness.ps1`                        | SHAs reference recent commits                                                                             |
| Tool Version Consistency | `Test-ToolVersionConsistency.ps1`              | Hard-coded tool versions, runtime pins, and tool locks match the manifest                                 |
| Action Pin Provenance    | `Test-ActionPinProvenance.ps1`                 | Each pin comment names the release tag at the pinned commit; the commit is on a tag or the default branch |
| audit-ci                 | `audit-ci --config audit-ci.json`              | Known vulnerabilities in dependencies, using the allowlist in `audit-ci.json`                             |
| CodeQL                   | GitHub native; `Test-CodeQLSarifThreshold.ps1` | Code patterns indicating security issues; fails at the code-scanning threshold                            |
| Gitleaks                 | `gitleaks`                                     | Secret detection in repository history                                                                    |
| Dependency Review        | GitHub native                                  | Dependency vulnerability analysis                                                                         |

The CodeQL threshold gate, the weekly code-scanning issue filer, and tracked exceptions follow the [code-scanning alert lifecycle](../security/code-scanning-alert-lifecycle.md). Alerts are resolved in code or configuration and never dismissed.

### Marketplace Release Watch

`marketplace-release-watch.yml` runs at 17 minutes past every hour and on manual dispatch. It compares the
extension's Marketplace versions with published GitHub releases, and it verifies each new package's attestation
against the accepted signers in `scripts/security/accepted-signers.json`. Verified versions are recorded in an
Actions cache, so each package is checked once. A mismatch fails the run, and a separate job opens or updates
one neutral issue. The check job holds only `contents: read` and `attestations: read`, and the issue job adds
`issues: write`.

## Extension Publishing

Both Marketplace entry workflows publish release assets selected by a
validated exact channel tag.

```mermaid
flowchart LR
    accTitle: Extension Marketplace publication flow
    accDescr: PreRelease and Stable validate their exact release tags, then use one publisher to download the VSIX, verify its attestation, and publish through Azure OIDC and vsce.
    PRE[Validate prerelease-v tag and catalog] --> GENERIC[Generic Marketplace publisher]
    STABLE[Validate v tag and catalog] --> GENERIC
    GENERIC --> ASSET[Download VSIX release asset]
    ASSET --> VERIFY[Verify lane-specific attestation]
    VERIFY --> OIDC[Publish through Azure OIDC and vsce]
```

### Channel Tags and Attestation Signers

| Channel    | Exact release tag       | Attestation signer                |
|------------|-------------------------|-----------------------------------|
| PreRelease | `prerelease-v<version>` | `extension-provenance-signer.yml` |
| Stable     | `v<version>`            | `extension-provenance-signer.yml` |

Both callers pass the exact tag to the generic publisher, which resolves the
signer to the one constant both channels sign from. It downloads the matching
VSIX release asset, verifies the attestation, and then publishes through Azure
OIDC and `vsce`.

### Marketplace Build

Both channel workflows check the catalog version and call the generic publisher for the single `hve-core` VSIX. The publisher validates inputs, downloads `hve-core-<version>.vsix`, verifies its lane-specific attestation, prepares the locked publisher toolchain from protected `main` with lifecycle scripts disabled, checks its tree digest against the value committed on protected `main` before Azure sign-in, and publishes through Azure OIDC and `vsce`. Sign-in selects no subscription.

Stable and PreRelease package the same root `plugin.json` membership into the same extension identity. Each selected branch or exact-tag snapshot carries its own root manifest, README, and LICENSE. The channel controls version, release source, and the VS Code Marketplace pre-release flag, not component inclusion.

### Version Channels

| Channel     | Version Pattern    | Marketplace      |
|-------------|--------------------|------------------|
| Stable      | Even minor (1.2.0) | Main listing     |
| Pre-release | Odd minor (1.3.0)  | Pre-release flag |

Hosted Marketplace selection and installed-client switching remain operator
observations, not results of local workflow or documentation validation.

## npm Script Mapping

Workflows invoke validation through npm scripts defined in `package.json`:

| npm Script                      | Command                                                                                                    | Used By                                     |
|---------------------------------|------------------------------------------------------------------------------------------------------------|---------------------------------------------|
| `lint:md`                       | `markdownlint-cli2`                                                                                        | markdown-lint.yml                           |
| `lint:md:fix`                   | `markdownlint-cli2 --fix`                                                                                  | Local                                       |
| `spell-check`                   | `cspell`                                                                                                   | spell-check.yml                             |
| `spell-check:fix`               | `cspell --show-suggestions`                                                                                | Local                                       |
| `lint:frontmatter`              | `Validate-MarkdownFrontmatter.ps1`                                                                         | frontmatter-validation.yml                  |
| `lint:md-links`                 | `Markdown-Link-Check.ps1`                                                                                  | markdown-link-check.yml                     |
| `lint:links`                    | `Invoke-LinkLanguageCheck.ps1`                                                                             | link-lang-check.yml                         |
| `lint:workflows`                | `workflow-validator/validate-workflows.mjs`                                                                | workflow-validation-scan.yml                |
| `lint:ps`                       | `Invoke-PSScriptAnalyzer.ps1`                                                                              | ps-script-analyzer.yml                      |
| `lint:plugin-manifest`          | `Sync-PluginManifest.ps1 -Check`                                                                           | plugin-validation.yml                       |
| `lint:version-consistency`      | `Test-ActionVersionConsistency.ps1`                                                                        | Local                                       |
| `lint:tool-version-consistency` | `Test-ToolVersionConsistency.ps1`                                                                          | tool-version-consistency-scan.yml           |
| `lint:action-pin-provenance`    | `Test-ActionPinProvenance.ps1`                                                                             | action-pin-provenance-scan.yml              |
| `validate:local`                | Local-safe repository validation aggregate                                                                 | Local-safe default                          |
| `validate:docs`                 | Docusaurus lint, label registry, typecheck, and component tests                                            | Local-safe docs default                     |
| `ci:docs:test:e2e`              | Delegates to the Docusaurus Playwright E2E suite                                                           | CI-owned browser lane                       |
| `ci:docs:setup:e2e`             | Provisions Chrome for the Docusaurus browser lane                                                          | CI-owned browser setup                      |
| `format:tables`                 | `markdown-table-formatter`                                                                                 | table-format.yml                            |
| `test:ps`                       | `Invoke-PesterTests.ps1`                                                                                   | pester-tests.yml                            |
| `validate:skills`               | `Validate-SkillStructure.ps1`                                                                              | skill-validation.yml                        |
| `validate:copyright`            | `Test-CopyrightHeaders.ps1`                                                                                | copyright-headers.yml                       |
| `extension:prepare`             | `pwsh ./scripts/extension/Prepare-Extension.ps1 && npm run extension:postprocess`                          | Local                                       |
| `extension:prepare:prerelease`  | `pwsh ./scripts/extension/Prepare-Extension.ps1 -Channel PreRelease && npm run extension:postprocess`      | Local                                       |
| `extension:postprocess`         | `markdownlint-cli2 + markdown-table-formatter (extension/**/*.md)`                                         | Local                                       |
| `extension:package`             | `Package-Extension.ps1`                                                                                    | Local                                       |
| `extension:package:prerelease`  | `Package-Extension.ps1 -PreRelease`                                                                        | Local                                       |
| `plugin:sync`                   | `Sync-PluginManifest.ps1`                                                                                  | Local manifest update                       |
| `plugin:validate`               | Plugin manifest check plus hook validation                                                                 | plugin-validation.yml                       |
| `lint:py`                       | `ruff check` + `ruff format --check`                                                                       | python-lint.yml                             |
| `lint:models`                   | `Validate-ModelReferences.ps1`                                                                             | model-validation.yml                        |
| `lint:ai-artifacts`             | `Validate-PlannerArtifacts.ps1 -FailOnMissing`                                                             | ai-artifact-validation.yml                  |
| `lint:artifact-portability`     | `Test-ArtifactPathPortability.ps1`                                                                         | ai-artifact-validation.yml                  |
| `lint:permissions`              | `Test-WorkflowPermissions.ps1`                                                                             | workflow-permissions-scan.yml               |
| `lint:ps-module-pins`           | `Test-PSModulePins.ps1`                                                                                    | Local                                       |
| `lint:dependency-pinning`       | `Test-DependencyPinning.ps1`                                                                               | dependency-pinning-scan.yml                 |
| `audit:npm`                     | `audit-ci --config audit-ci.json`                                                                          | pr-validation.yml                           |
| `test:py`                       | `uv run pytest`                                                                                            | pytest-tests.yml                            |
| `ci:eval:lint:vally`            | `Build-AgentBehaviorSpec.ps1 -WhatIf && npm run lint:eval-grader-lineage && vally lint --eval-spec evals/` | CI-owned static lane                        |
| `ci:eval:lint:schema`           | `Test-EvalSpec.ps1`                                                                                        | CI-owned static lane                        |
| `ci:eval:lint:text`             | `Test-EvalSpecText.ps1`                                                                                    | CI-owned static lane                        |
| `ci:eval:lint:safety`           | `Test-VallyTestSafety.ps1`                                                                                 | CI-owned static lane                        |
| `ci:eval:lint:skills`           | `vally lint .github/skills/`                                                                               | CI-owned static lane                        |
| `ci:eval:run`                   | Runs all eval suites                                                                                       | CI-owned model-backed lane                  |
| `ci:eval:run:skills`            | `vally eval --suite skill-quality`                                                                         | CI-owned model-backed lane                  |
| `ci:eval:run:agents`            | `vally eval --suite agent-behavior`                                                                        | CI-owned model-backed lane                  |
| `ci:eval:run:scripts`           | `vally eval --suite script-validation`                                                                     | CI-owned model-backed lane                  |
| `ci:eval:equivalence`           | `Invoke-BaselineEquivalence.ps1`                                                                           | CI-owned model-backed comparison lane       |
| `ci:eval:presence`              | `Test-StimulusPresence.ps1` (changed-artifact eval-spec coverage gate)                                     | CI-owned manifest lane                      |
| `ci:eval:execute`               | `Invoke-VallyEvals.ps1` (run evals for changed artifacts)                                                  | CI-owned model-backed lane                  |
| `ci:eval:moderate`              | `Invoke-ContentModeration.ps1`                                                                             | CI-owned moderation lane                    |
| `ci:eval:moderate:corpus`       | `Invoke-CorpusModeration.ps1`                                                                              | CI-owned moderation lane                    |
| `ci:eval:moderate:artifacts`    | `Invoke-ArtifactModeration.ps1`                                                                            | CI-owned moderation lane                    |
| `ci:eval:moderate:test`         | Runs `Invoke-ContentModeration.Tests.ps1`                                                                  | CI-owned test lane                          |
| `ci:eval:dashboard`             | `New-EquivalenceDashboard.ps1`                                                                             | CI-owned noninteractive report lane         |
| `ci:eval:behavior-instructions` | `vally eval --eval-spec evals/behavior-conformance/instructions.eval.yaml`                                 | CI-owned model-backed lane                  |
| `ci:eval:behavior-skills`       | `vally eval --eval-spec evals/behavior-conformance/skill-behavior.eval.yaml`                               | CI-owned model-backed lane                  |
| `ci:eval:agent`                 | `Invoke-AgentMatrix.ps1` (agent behavior matrix)                                                           | CI-owned model-backed lane                  |
| `ci:eval:agent:matrix`          | `Invoke-AgentMatrix.ps1 -All -Tier nightly`                                                                | CI-owned model-backed lane                  |
| `ci:eval:agent:matrix:dryrun`   | `Invoke-AgentMatrix.ps1 -All -Tier nightly -WhatIf`                                                        | CI-owned dry-run lane                       |
| `ci:eval:agent:changed`         | `Invoke-AgentMatrix.ps1` for changed agents (PR tier)                                                      | CI-owned model-backed lane                  |
| `ci:eval:agent:dashboard`       | `New-AgentMatrixDashboard.ps1`                                                                             | CI-owned noninteractive report lane         |
| `ci:eval:agent:dashboard:open`  | `New-AgentMatrixDashboard.ps1 -Open`                                                                       | CI-owned interactive lane                   |
| `ci:eval:agent:report`          | Runs `ci:eval:agent:matrix` then `ci:eval:agent:dashboard`                                                 | CI-owned noninteractive report lane         |
| `ci:eval:agent:report:dryrun`   | Runs `ci:eval:agent:matrix:dryrun` then `ci:eval:agent:dashboard`                                          | CI-owned noninteractive dry-run report lane |

### Python Lint Parity

`npm run lint:py` runs the same command set as `python-lint.yml`: `ruff check` followed by the non-mutating `ruff format --check`. Execution conditions still differ in three ways:

* Provisioning: the hosted lane runs `uv sync --locked` itself. The local lint runner intentionally verifies rather than provisions, while `test:py` provisions before testing. A locked project without the exact ruff version fails before ruff executes and reports `uv sync --locked` as the setup action. Devcontainer and coding-agent setup synchronize every lint-eligible project, including the telemetry hook, with `uv sync --locked`.
* Project scope: local discovery covers directories containing a `pyproject.toml` except generated `plugins/` output, dependency trees, `scripts/evals/moderation`, and the `scripts/tools/` locked tool environments, which hold no Python sources.
  The moderation eval remains excluded from per-PR Python matrix jobs and local lint because its torch/detoxify environment belongs to the dedicated moderation lane. The per-PR and weekly matrices also skip `scripts/tools/`.
  Other eligible projects outside `.github/skills`, including `.github/hooks/shared/telemetry`, remain in local and hosted lint scope.
* Execution gate: the hosted lane defaults to running only when a pull request changes `.py` or `.pyi` files, while the local lane always scans every discovered project.

## Related Documentation

* [Testing Architecture](testing.md) - PowerShell Pester test infrastructure
* [Scripts README](https://github.com/microsoft/hve-core/blob/main/scripts/README.md) - Script organization and usage
* [Validation Commands and CI-Owned Lanes](../contributing/validation) - Local-safe defaults, CI-owned lane prerequisites, and reproduction guidance

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
