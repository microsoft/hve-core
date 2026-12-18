# Build Workflows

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
        CRON[Weekly Sunday 2AM UTC] --> WEEKLY[weekly-security-maintenance.yml]
        WEEKLY --> SECCHECK[Security Checks]
        EVAL_CRON[Weekly Monday 10AM UTC] --> EVALS[evals.yml<br/>weekly-live-evals on main]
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

| Workflow                             | Trigger                                                                            | Purpose                                                                                                         |
|--------------------------------------|------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| `pr-validation.yml`                  | Pull request, merge group, manual                                                  | Pre-merge quality gate for main, develop, and both release branches, calling offline evals for relevant changes |
| `release-prerelease-prepare.yml`     | Push to `main` (a merged PR), manual                                               | Open the reviewed `main` to `release/prerelease` promotion PR                                                   |
| `release-prerelease.yml`             | Push to `release/prerelease` (a merged PR)                                         | Prepare metadata or create the exact odd-minor tag and draft                                                    |
| `release-stable.yml`                 | Published PreRelease, manual                                                       | Open the reviewed `release/prerelease` to `release/stable` promotion PR                                         |
| `release-stable-publish.yml`         | Push to `release/stable` (a merged PR)                                             | Prepare metadata or create the exact even-minor tag and draft                                                   |
| `release-vsix-publish.yml`           | Push of `v*` or `prerelease-v*`, dispatch from `main`                              | Produce and publish the exact immutable channel release, or rebuild an existing draft on dispatch from `main`   |
| `weekly-security-maintenance.yml`    | Sunday 2 AM UTC, manual                                                            | Scheduled security posture review                                                                               |
| `weekly-validation.yml`              | Schedule, manual                                                                   | Weekly full validation sweep                                                                                    |
| `evals.yml`                          | Monday 10 AM UTC on `main`, `workflow_call` for relevant changes, manual on `main` | Offline Vally `0.23.0` PR contract gate, weekly live evals on `main`, and maintainer-only funded pilot          |
| `security-scan.yml`                  | Push to main/develop                                                               | CodeQL security validation                                                                                      |
| `release-marketplace-stable.yml`     | Published Stable release, manual                                                   | VS Code extension Marketplace publishing                                                                        |
| `release-marketplace-prerelease.yml` | Published PreRelease, manual                                                       | VS Code extension pre-release publishing                                                                        |
| `marketplace-release-watch.yml`      | Hourly schedule (minute 17 UTC), manual                                            | Compares Marketplace versions with releases and verifies each new package's attestation                         |
| `copilot-setup-steps.yml`            | Manual                                                                             | Coding agent environment setup                                                                                  |
| `devcontainer-change-log.yml`        | Relevant pushes to `main` or `develop`, manual                                     | Logs devcontainer infrastructure file changes to the step summary                                               |
| `devcontainer-lockfile-check.yml`    | Reusable                                                                           | Validates devcontainer lockfile integrity and SHA-256 pinning                                                   |
| `scorecard.yml`                      | Schedule, push, dispatch after a release is published                              | OpenSSF Scorecard security analysis                                                                             |
| `codeql-analysis.yml`                | Sunday 4 AM UTC                                                                    | Weekly CodeQL security scan with threshold gate (also reusable)                                                 |
| `dependency-review.yml`              | Push to main/develop, pull request                                                 | PR vulnerability review, push/non-fork PR dependency submission, and SBOM on main push only (also reusable)     |
| `sha-staleness-check.yml`            | Manual                                                                             | SHA reference freshness check (also reusable)                                                                   |
| `deploy-docs.yml`                    | Push to main, manual, dispatch from the backlog publisher or demo renderer         | Docusaurus documentation site deployment                                                                        |
| `label-sync.yml`                     | Push to main, manual                                                               | Repository label synchronization                                                                                |
| `workflow-permissions-scan.yml`      | Reusable                                                                           | GitHub Actions permissions audit                                                                                |
| `weekly-gh-code-scanning.yml`        | Monday 3 AM UTC, manual                                                            | Weekly code-scanning issue filing, including dismissed-still-detected alerts and exception follow-up            |
| `vex-detect.yml`                     | Schedule, release, manual                                                          | Dependency vulnerability scan and VEX triage issue, starting VEX Draft after default-branch scans               |

GitHub Agentic Workflow markdown files (`issue-triage.md`, `backlog-groom.md`, `issue-implement.md`, `pr-review.md`, `dependency-pr-review.md`, `doc-update-check.md`, `demo-material-author.md`, and `vex-draft.md`) compile to `*.lock.yml` workflows and are documented in [Agentic Workflows](agentic-workflows).

### Reusable Workflows

Individual validation workflows called by orchestration workflows:

| Workflow                              | Purpose                                                                                              | npm Script                                                                             |
|---------------------------------------|------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------|
| `markdown-lint.yml`                   | Markdown and MDX markdownlint validation                                                             | `npm run lint:md`                                                                      |
| `spell-check.yml`                     | cspell dictionary check across Markdown, MDX, code, and config                                       | `npm run spell-check`                                                                  |
| `frontmatter-validation.yml`          | Typed-artifact frontmatter schemas (`-EnableSchemaValidation`) and Markdown footers                  | `npm run lint:frontmatter`                                                             |
| `adr-consistency-validation.yml`      | ADR consistency checks (switches to a full ADR scan when an ADR is deleted or renamed)               | `npm run lint:adr-consistency`                                                         |
| `markdown-link-check.yml`             | Broken link detection across Markdown and MDX                                                        | `npm run lint:md-links`                                                                |
| `link-lang-check.yml`                 | Link language validation                                                                             | `npm run lint:links`                                                                   |
| `workflow-validation-scan.yml`        | Workflow and composite action validation                                                             | `npm run lint:workflows`                                                               |
| `zizmor-scan.yml`                     | zizmor `pedantic` audit of workflows and actions, gated by exceptions                                | `npm run lint:zizmor`                                                                  |
| `ps-script-analyzer.yml`              | PowerShell static analysis                                                                           | `npm run lint:ps`                                                                      |
| `table-format.yml`                    | Markdown and MDX table formatting                                                                    | `npm run format:tables`                                                                |
| `typescript-check.yml`                | TypeScript type checking                                                                             | `npm run lint:ts`                                                                      |
| `pester-tests.yml`                    | PowerShell unit tests                                                                                | `npm run test:ps`                                                                      |
| `skill-validation.yml`                | Skill structure validation                                                                           | `npm run validate:skills`                                                              |
| `dependency-pinning-scan.yml`         | Dependency pinning validation                                                                        | N/A (PowerShell direct)                                                                |
| `sha-staleness-check.yml`             | SHA reference freshness*                                                                             | N/A (PowerShell direct)                                                                |
| `codeql-analysis.yml`                 | CodeQL security scanning and threshold gate*                                                         | `npm run security:codeql-gate` (gate only)                                             |
| `dependency-review.yml`               | Dependency vulnerability review*                                                                     | N/A (GitHub native)                                                                    |
| `gh-code-scanning.yml`                | Code scanning alert and exception status retrieval                                                   | N/A (PowerShell direct)                                                                |
| `create-gh-code-scanning-issues.yml`  | File code scanning issues and follow up on tracked exceptions                                        | N/A (bash + gh CLI direct)                                                             |
| `extension-provenance-signer.yml`     | Split VSIX packaging, attestation, and upload                                                        | N/A                                                                                    |
| `copyright-headers.yml`               | Copyright header validation                                                                          | `npm run validate:copyright`                                                           |
| `gitleaks-scan.yml`                   | Secret detection scanning                                                                            | N/A (gitleaks direct)                                                                  |
| `plugin-validation.yml`               | Plugin manifest, locator, and hook validation                                                        | `npm run plugin:validate`                                                              |
| `extension-marketplace-publish.yml`   | Extension marketplace publishing                                                                     | N/A                                                                                    |
| `publisher-toolchain-digest.yml`      | Verify committed Marketplace publisher toolchain digest on Linux x64                                 | `bash scripts/extension/publisher-toolchain-digest.sh`                                 |
| `python-lint.yml`                     | Python lint and format checks (ruff)                                                                 | `npm run lint:py`                                                                      |
| `pytest-tests.yml`                    | Python unit tests                                                                                    | `npm run test:py`                                                                      |
| `pip-audit.yml`                       | Python dependency auditing                                                                           | N/A (pip-audit direct)                                                                 |
| `fuzz-tests.yml`                      | Python fuzz testing                                                                                  | N/A (pytest direct)                                                                    |
| `docusaurus-tests.yml`                | Docusaurus lint, typecheck, unit tests, build, and Playwright E2E on docs or plugin manifest changes | `npm run validate:docs`, `npm run docs:build`, `npm run ci:docs:test:e2e`              |
| `ai-artifact-validation.yml`          | AI artifact structure, notice, and path portability validation                                       | `npm run lint:artifact-portability`, `npm run lint:artifact-notices`                   |
| `asset-docs-validation.yml`           | Asset reference documentation sync and coverage validation                                           | `npm run lint:asset-docs`                                                              |
| `evals.yml`                           | Offline Vally `0.23.0` contract checks, weekly live evals on `main`, and funded pilot*               | `npm --prefix evals run lint:eval-specs`, `npm --prefix evals run test:eval-contracts` |
| `devcontainer-lockfile-check.yml`     | Devcontainer lockfile integrity                                                                      | `npm run validate:devcontainer-lockfile`                                               |
| `action-version-consistency-scan.yml` | Action version consistency                                                                           | `npm run lint:version-consistency`                                                     |
| `tool-version-consistency-scan.yml`   | Tool, runtime, and tool-lock versions against the manifest                                           | `npm run lint:tool-version-consistency`                                                |
| `action-pin-provenance-scan.yml`      | Action pin comments and commits against upstream tags                                                | `npm run lint:action-pin-provenance`                                                   |

Workflows marked with `*` are dual-purpose: they accept `workflow_call` for reuse by orchestration workflows and also run independently via their own triggers.

### Composite Actions

Composite actions package reusable step sequences that workflows invoke directly. Unlike reusable workflows (called via `uses:` at the job level with `workflow_call`), composite actions are referenced as steps within a job.

| Action             | Purpose                                                     | Reference                                  |
|--------------------|-------------------------------------------------------------|--------------------------------------------|
| `setup-ps-modules` | Cached PowerShell module install with retry                 | `uses: $/.github/actions/setup-ps-modules` |
| `setup-uv`         | Checksum-verified uv install from the tool manifest         | `uses: $/.github/actions/setup-uv`         |
| `setup-shellcheck` | Checksum-verified shellcheck install from the tool manifest | `uses: $/.github/actions/setup-shellcheck` |
| `setup-zizmor`     | Checksum-verified zizmor install from the tool manifest     | `uses: $/.github/actions/setup-zizmor`     |

The `setup-ps-modules` action caches modules keyed on
`scripts/security/ps-module-versions.json` and retries installation with
exponential backoff on PSGallery failures. Its `enable-cache` input defaults to
`auto`, mirroring `setup-uv`: it skips caching on tag pushes and `release`,
`workflow_run`, and `pull_request_target` events, restores without saving on
`merge_group`, and accepts `enable-cache: 'false'` on release-critical callers.
Each pinned module is verified against its recorded lowercase SHA-256 content
hash via `scripts/security/Modules/PSModuleHash.psm1` after both fresh
installation and cache restore, before import. Workflows that need PowerShell
modules must use `uses: $/.github/actions/setup-ps-modules` instead of inline
`Install-Module` steps, consistent with
`.github/instructions/workflows.instructions.md`.

The `setup-uv` action installs the uv version and per-architecture SHA-256 recorded in `scripts/security/tool-checksums.json`, fails when the download or the installed version does not match, and caches the uv cache directory with `actions/cache`.
Its default `enable-cache: auto` caches on GitHub-hosted runners except for `release`, tag `push`, `pull_request_target`, and `workflow_run` events, and `merge_group` runs restore without saving. Workflows must use it instead of `astral-sh/setup-uv`, because `Test-ToolVersionConsistency.ps1` fails PR validation on any `astral-sh/setup-uv` step.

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

| Job                             | Reusable Workflow                     | Validates                                                                                                             |
|---------------------------------|---------------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| change-range                    | Inline (`Select-ChangedWork.ps1`)     | Immutable change range and project/job selection for changed-file lanes                                               |
| osv-lockfile-gate               | Inline (`Test-OsvLockfileGate.ps1`)   | Malicious-package advisories (`MAL-`) in lockfiles before any dependency install                                      |
| publisher-toolchain-digest      | `publisher-toolchain-digest.yml`      | Committed Marketplace publisher toolchain digest against clean Linux x64 install                                      |
| spell-check                     | `spell-check.yml`                     | Spelling across all files                                                                                             |
| markdown-lint                   | `markdown-lint.yml`                   | Markdown formatting rules                                                                                             |
| table-format                    | `table-format.yml`                    | Markdown table structure                                                                                              |
| typescript-check                | `typescript-check.yml`                | TypeScript type checking                                                                                              |
| psscriptanalyzer                | `ps-script-analyzer.yml`              | PowerShell code quality                                                                                               |
| discover-node-projects          | Inline                                | Enumerates Node project directories (skills and slide decks)                                                          |
| eval-contracts                  | `evals.yml`                           | Offline Vally 0.23.0 spec lint and behavioral contract tests                                                          |
| python-lint                     | `python-lint.yml`                     | Python code quality, per project                                                                                      |
| copyright-headers               | `copyright-headers.yml`               | Copyright header compliance                                                                                           |
| workflow-validation-scan        | `workflow-validation-scan.yml`        | Workflow parser, custom checks, and shellcheck                                                                        |
| pester-tests                    | `pester-tests.yml`                    | PowerShell unit tests                                                                                                 |
| pytest                          | `pytest-tests.yml`                    | Python unit tests, per project                                                                                        |
| copilot-otel-runtime-tests      | `pytest-tests.yml`                    | Copilot OTEL runtime tests                                                                                            |
| node-tests                      | `node-tests.yml`                      | Node unit tests, per project (skills and slide decks)                                                                 |
| accessibility-browser-smoke     | Inline                                | Accessibility runner contract tests, browser smoke test                                                               |
| fuzz-tests                      | `fuzz-tests.yml`                      | Fuzz harness runs, per project                                                                                        |
| pip-audit                       | `pip-audit.yml`                       | Python dependency vulnerabilities                                                                                     |
| docusaurus-tests                | `docusaurus-tests.yml`                | Documentation site lint, tests, build, and Playwright E2E (triggers on docs or plugin manifest changes and deletions) |
| frontmatter-validation          | `frontmatter-validation.yml`          | Typed-artifact frontmatter schemas (`-EnableSchemaValidation`) and Markdown footers                                   |
| adr-consistency-validation      | `adr-consistency-validation.yml`      | ADR consistency (switches to a full scan when an ADR is deleted or renamed)                                           |
| ai-artifact-validation          | `ai-artifact-validation.yml`          | AI artifact structure                                                                                                 |
| asset-docs-validation           | `asset-docs-validation.yml`           | Asset documentation                                                                                                   |
| plugin-validation               | `plugin-validation.yml`               | Plugin manifest, locator, hooks                                                                                       |
| skill-validation                | `skill-validation.yml`                | Skill directory structure                                                                                             |
| link-lang-check                 | `link-lang-check.yml`                 | Link accessibility                                                                                                    |
| markdown-link-check             | `markdown-link-check.yml`             | Broken links                                                                                                          |
| dependency-pinning-check        | `dependency-pinning-scan.yml`         | Dependency pinning                                                                                                    |
| devcontainer-lockfile-check     | `devcontainer-lockfile-check.yml`     | Devcontainer lockfile integrity                                                                                       |
| workflow-permissions-check      | `workflow-permissions-scan.yml`       | Workflow permission scopes                                                                                            |
| workflow-runner-check           | `workflow-runner-scan.yml`            | Workflow runner labels                                                                                                |
| dangerous-workflow-check        | `dangerous-workflow-scan.yml`         | Dangerous workflow patterns                                                                                           |
| action-version-consistency-scan | `action-version-consistency-scan.yml` | Action version consistency                                                                                            |
| tool-version-consistency-scan   | `tool-version-consistency-scan.yml`   | Tool, runtime, and tool-lock versions                                                                                 |
| action-pin-provenance-scan      | `action-pin-provenance-scan.yml`      | Action pins against upstream tags and history                                                                         |
| zizmor-scan                     | `zizmor-scan.yml`                     | zizmor `pedantic` workflow audit                                                                                      |
| gitleaks-scan                   | `gitleaks-scan.yml`                   | Secret detection                                                                                                      |
| npm-audit                       | Inline                                | npm dependency vulnerabilities                                                                                        |
| codeql                          | `codeql-analysis.yml`                 | Code security patterns                                                                                                |
| gate-completeness-check         | Inline                                | That the gate's `needs:` list covers every job                                                                        |
| pr-validation-success           | Inline                                | Aggregates every validation job into one required check                                                               |

Every job that installs or restores dependencies waits for `osv-lockfile-gate`,
enforced by `scripts/tests/security/Test-MergeQueueWorkflowContract.Tests.ps1`.
Apart from that pre-install gate, validation jobs run in parallel so feedback
stays fast. The `change-range` job runs `scripts/ci/Select-ChangedWork.ps1` to
preselect affected project directories for dynamic matrix jobs (`python-lint`,
`pytest`, `fuzz-tests`, `pip-audit`, `node-tests`), gate `eval-contracts` on
eval, plugin, or linting changes, and select `publisher-toolchain-digest` on
publisher, runtime, or consuming-workflow changes while failing safe to full
validation on invalid ranges or full-mode events.

Coverage uploads across `pytest-tests.yml`, `node-tests.yml`, `docusaurus-tests.yml`, and `pester-tests.yml` (separate unit and integration jobs) are isolated into dedicated upload jobs holding `id-token: write`. Test execution jobs run with `contents: read` and no OIDC permission, uploading coverage artifacts for those isolated upload jobs to forward to Codecov without running project code, installs, or caches.

For Node projects, discovery inspects skill directories under `.github/skills` and `plugins/*/skills`, extension directories under `.github/extensions` and `plugins/*/extensions`, `scripts/linting/workflow-validator`, and slide deck directories under `slides/*` containing unit or spec test files (`*.test.*` or `*.spec.*`).
While `node-tests` defaults to running only when JS-family files change, slide decks and `presentation-media-production` supply a custom `changed-paths-pattern` to also trigger on HTML, CSS, and JSON source changes.

The validation jobs are not the merge gate. Instead, `pr-validation-success`
lists every validation job in its `needs:` and is the single check branch
protection requires. Its verification step requires `change-range`,
`osv-lockfile-gate`, and every unconditional job to succeed, validates every
selector flag from `change-range` as a literal boolean, requires every
selected selector-gated job to succeed, and allows a skipped result only for
explicitly unselected selector-gated jobs or documented event exceptions.
`gate-completeness-check` runs `Test-PrValidationGate.ps1 -FailOnViolation` to
enforce that the `needs:` list stays in sync with the job set, so a newly added
job cannot silently bypass the gate.

## Release Promotion and Publication

Each preparation workflow defines these jobs:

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

`extension-provenance-signer.yml` provides the signer path and separates duties
across `authorize`, `package`, and `attest`. Its `authorize` job
runs under `release-governance` with `contents: read` to authenticate the exact
release-tag push event, Release App principal, channel grammar, and visible tag
rulesets. Its `package` job runs with `contents: read`, installs the locked
publisher toolchain with lifecycle scripts disabled, verifies the toolchain
digest, disables PowerShell module caching, packages the extension, and runs
unified `Test-ExtensionArchiveMembership.ps1` bound to the event SHA before
SBOM generation. Its dependent privileged `attest` job receives the fixed-name
VSIX and dependency SBOM through digest-checked transfers without installing
dependencies or packaging the extension. No job both packages and signs.
Production `release-vsix-publish.yml` pins immutable signer
`c9690686c886f925e614c781f5b8d1d937fb934b` (tagged `snapshot-20261216-4`) and passes it only
`RELEASE_APP_PRIVATE_KEY`.

Verification is cryptographic first, then semantic and fail closed. GitHub CLI
verification authenticates the exact subject digest, signer workflow and
revision, source ref and revision, and hosted-runner constraint. Policy then
requires the exact subject and digest, SLSA provenance v1, GitHub Actions
`workflow/v1`, the `push` event, a GitHub-hosted runner, the expected external
parameters, one resolved source dependency, and the expected builder identity.

If the producer sees a matching published release, it verifies the exact asset
set and provenance without rebuilding. Recovery depends on the observed state.
A tag-only state first requires release-please to complete the exact draft,
while a draft-only state first requires release-please to materialize the tag.
Once the tag and release both exist, rerun the original immutable tag-push
workflow when the failure was transient, or dispatch `release-vsix-publish.yml`
from protected `main` (`workflow_dispatch` with `release-tag`) after fixing and
re-pinning a defective signer snapshot to rebuild an existing App-authored draft
under the `recovery` provenance profile. Partial draft assets can be replaced
before publication, and every required job and provenance check must pass before
the one-way publish operation. Never move, delete, or recreate a release tag,
create a replacement release identity, or convert a published release back to
draft. The finite discovery window fails closed on uncertain state and does not
guarantee draft visibility.

Both channels publish their draft with a release GitHub App token. The
resulting `published` event triggers a separate Marketplace workflow, which
consumes only the VSIX from that published GitHub release and does not rebuild.
Main is not part of either release completion graph and is not updated by
release completion. Release branches, immutable tags, and published releases own
release state and history.

Tag governance is a mandatory activation prerequisite. Both rulesets are
active: `release-tags-creation-by-release-app` restricts tag creation, and
`release-tags-immutable` restricts updates, deletion, and force pushes. The
intended bypass policy is a creation bypass only for the Release App and no
bypass for the immutable ruleset, but GitHub hides bypass actor lists from
non-administrators. The signer checks the visible rules before packaging, and
a repository administrator verifies both hidden bypass lists before each
release (see the release process).

This architecture does not establish SLSA Build Level 3. Future Stable and
PreRelease releases still need successful runtime evidence, active governance
evidence, platform assurance mapping, and qualified human review before making
that claim.

The default `microsoft/hve-core` plugin registration sources canonical content
from `plugins/` on `main`, and Copilot CLI (`1.0.124-3` and later) can also
register `microsoft/hve-core#<ref>` (`#release/stable`, `#release/prerelease`,
or a published tag). Older release branches and tags predate the flat plugin
layout until promoted. A plugin installed from `main`, a release branch, or a
tag carries no release gate or release attestation, and a dependency snapshot
from `main` cannot establish provenance for an installed plugin. Each push to
`main` publishes an unattested dependency SBOM, described in
[Continuous Main SBOM](../contributing/release-process#continuous-main-sbom).
PreRelease and Stable retain reviewed, release-gated, SBOM-covered, and attested
immutable VSIX delivery through exact tags (with Stable-only OpenVEX from
`vex-attest.yml`).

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
prove zero findings or successful analysis, so inspect its logs and retained SARIF.
See [Dangerous Workflow Detection](../security/dangerous-workflow-detection) for baseline
dispositions and acknowledgment removal conditions.

### Security Validation Tools

| Tool                     | Script                                         | Checks                                                                                                    |
|--------------------------|------------------------------------------------|-----------------------------------------------------------------------------------------------------------|
| Dependency Pinning       | `Test-DependencyPinning.ps1`                   | Actions use SHA refs and npm uses exact versions                                                          |
| SHA Staleness            | `Test-SHAStaleness.ps1`                        | SHAs reference recent commits                                                                             |
| Tool Version Consistency | `Test-ToolVersionConsistency.ps1`              | Hard-coded tool versions, runtime pins, and tool locks match the manifest                                 |
| Action Pin Provenance    | `Test-ActionPinProvenance.ps1`                 | Each pin comment names the release tag at the pinned commit, and the commit is on a tag or default branch |
| audit-ci                 | `audit-ci --config audit-ci.json`              | Known vulnerabilities in dependencies using the allowlist in `audit-ci.json`                              |
| CodeQL                   | GitHub native, `Test-CodeQLSarifThreshold.ps1` | Code patterns indicating security issues, failing at the code-scanning threshold                          |
| Gitleaks                 | `gitleaks`                                     | Secret detection in repository history                                                                    |
| Dependency Review        | GitHub native                                  | Dependency vulnerability analysis                                                                         |

The CodeQL threshold gate, the weekly code-scanning issue filer, and tracked exceptions follow the [code-scanning alert lifecycle](../security/code-scanning-alert-lifecycle). Alerts are resolved in code or configuration and never dismissed.

### Marketplace Release Watch

`marketplace-release-watch.yml` runs hourly at minute 17 UTC and on manual
dispatch. Its read-only `verify-marketplace` job (`contents: read`,
`attestations: read`) compares all listed Marketplace versions of
`ise-hve-essentials.hve-core` against published GitHub releases and verifies
each new package's attestation against `scripts/security/accepted-signers.json`
(with historical versions pinned by SHA-256 in
`scripts/security/marketplace-version-allowlist.json`). Verified versions are
cached so unchanged packages are not rechecked unnecessarily. On a completed
mismatch (when not cancelled), a separate `open-mismatch-issue` job holding
`issues: write` opens or updates one neutral issue.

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

Both channel workflows check the catalog version and call the generic publisher
for the single `hve-core` VSIX. The publisher validates inputs, downloads
`hve-core-<version>.vsix`, verifies its lane-specific attestation, prepares the
locked publisher toolchain from protected `main` with lifecycle scripts disabled
(`npm ci --ignore-scripts`), verifies the extracted tree digest against
`scripts/extension/marketplace-publisher/toolchain.sha256` on protected `main`
and checks the `vsce` version before Azure sign-in, and publishes through
subscription-free Azure OIDC (`allow-no-subscriptions: true`) and `vsce`.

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

| npm Script                       | Command                                                                           | Used By                           |
|----------------------------------|-----------------------------------------------------------------------------------|-----------------------------------|
| `lint:md`                        | `markdownlint-cli2`                                                               | markdown-lint.yml                 |
| `lint:md:fix`                    | `markdownlint-cli2 --fix`                                                         | Local                             |
| `spell-check`                    | `cspell`                                                                          | spell-check.yml                   |
| `spell-check:fix`                | `cspell --show-suggestions`                                                       | Local                             |
| `lint:frontmatter`               | `Validate-MarkdownFrontmatter.ps1 -WarningsAsErrors -EnableSchemaValidation`      | frontmatter-validation.yml        |
| `lint:adr-consistency`           | `Validate-AdrConsistency.ps1 -Paths docs/planning/adrs`                           | adr-consistency-validation.yml    |
| `lint:md-links`                  | `Markdown-Link-Check.ps1`                                                         | markdown-link-check.yml           |
| `lint:links`                     | `Invoke-LinkLanguageCheck.ps1`                                                    | link-lang-check.yml               |
| `lint:workflows`                 | `workflow-validator/validate-workflows.mjs`                                       | workflow-validation-scan.yml      |
| `lint:ps`                        | `Invoke-PSScriptAnalyzer.ps1`                                                     | ps-script-analyzer.yml            |
| `lint:plugin-manifest`           | `Sync-PluginManifest.ps1 -Check`                                                  | plugin-validation.yml             |
| `lint:version-consistency`       | `Test-ActionVersionConsistency.ps1`                                               | Local                             |
| `lint:tool-version-consistency`  | `Test-ToolVersionConsistency.ps1`                                                 | tool-version-consistency-scan.yml |
| `lint:action-pin-provenance`     | `Test-ActionPinProvenance.ps1`                                                    | action-pin-provenance-scan.yml    |
| `validate:local`                 | Local-safe repository validation aggregate                                        | Local-safe default                |
| `validate:docs`                  | Docusaurus lint, label registry, typecheck, and component tests                   | Local-safe docs default           |
| `ci:docs:test:e2e`               | Delegates to the Docusaurus Playwright E2E suite                                  | CI-owned browser lane             |
| `ci:docs:setup:e2e`              | Provisions Chrome for the Docusaurus browser lane                                 | CI-owned browser setup            |
| `lint:tables`                    | `Format-MarkdownTables.ps1 -Check`                                                | Local                             |
| `format:tables`                  | `Format-MarkdownTables.ps1`                                                       | table-format.yml                  |
| `test:ps`                        | `Invoke-PesterTests.ps1`                                                          | pester-tests.yml                  |
| `validate:skills`                | `Validate-SkillStructure.ps1`                                                     | skill-validation.yml              |
| `validate:copyright`             | `Test-CopyrightHeaders.ps1`                                                       | copyright-headers.yml             |
| `extension:prepare`              | `pwsh ./scripts/extension/Prepare-Extension.ps1 && npm run extension:postprocess` | Local                             |
| `extension:prepare:prerelease`   | `pwsh ./scripts/extension/Prepare-Extension.ps1 && npm run extension:postprocess` | Local (channel-neutral alias)     |
| `extension:postprocess`          | `markdownlint-cli2 + markdown-table-formatter (extension/**/*.md)`                | Local                             |
| `extension:package`              | `Package-Extension.ps1`                                                           | Local                             |
| `extension:package:prerelease`   | `Package-Extension.ps1 -PreRelease`                                               | Local                             |
| `plugin:sync`                    | `Sync-PluginManifest.ps1`                                                         | Local manifest update             |
| `plugin:validate`                | Plugin manifest check plus hook validation                                        | plugin-validation.yml             |
| `lint:py`                        | `ruff check` + `ruff format --check`                                              | python-lint.yml                   |
| `lint:artifact-portability`      | `Test-ArtifactPathPortability.ps1`                                                | ai-artifact-validation.yml        |
| `lint:asset-docs`                | `Validate-AssetDocs.ps1 -FailOnMissing -CheckSync`                                | asset-docs-validation.yml         |
| `lint:pr-gate`                   | `Test-PrValidationGate.ps1 -FailOnViolation`                                      | pr-validation.yml                 |
| `lint:permissions`               | `Test-WorkflowPermissions.ps1`                                                    | workflow-permissions-scan.yml     |
| `lint:ps-module-pins`            | `Test-PSModulePins.ps1`                                                           | Local                             |
| `lint:dependency-pinning`        | `Test-DependencyPinning.ps1`                                                      | dependency-pinning-scan.yml       |
| `audit:npm`                      | `audit-ci --config audit-ci.json` across every locked npm root                    | pr-validation.yml                 |
| `test:py`                        | `Invoke-PythonTests.ps1` (`uv run pytest`)                                        | pytest-tests.yml                  |
| `test:extensions`                | `node --test` for `.github/extensions` and `plugins/*/extensions`                 | node-tests.yml                    |
| `test:slides`                    | `node --test` for `presentation-media-production` slide tests                     | node-tests.yml                    |
| `test:code-review`               | `node --test` for `code-review` skill and canvas tests                            | node-tests.yml                    |
| `test:a11y:contracts`            | `node --test` for `accessibility` runtime runner contract tests                   | pr-validation.yml                 |
| `ci:test:a11y:smoke`             | `node --test` for `accessibility` browser smoke probes                            | CI-owned browser smoke lane       |
| `ci:test:rust-network-isolation` | `Invoke-RustUnitTestNetworkTrace.ps1`                                             | CI-owned network-isolation lane   |

Offline Vally `0.23.0` behavioral contract checks run through `evals.yml`
(`eval-contracts` in `pr-validation.yml`) with `contents: read` and zero model
credentials. Scheduled weekly live evals (`weekly-live-evals`) run Mondays at
`10:00 UTC` on `main` across active specs (`hve-base`, `hve-delivery`,
`hve-planning`, `hve-trust-and-safety`, `isolated-subagents`, and
`investigation`, excluding opt-in `hve-experimentation`) after offline contracts
pass, publishing only redacted aggregate summaries. The bounded maintainer-only
funded pilot remains restricted to `workflow_dispatch` on `main`. See
[Evals in CI](../contributing/evals-ci) for contract coverage, pause controls,
and authentication rules.

Extension preparation is channel-neutral: only `Package-Extension.ps1` accepts `-PreRelease`. Note also the dry-run difference between these scripts: `Prepare-Extension.ps1 -DryRun` avoids writing files, while `Package-Extension.ps1 -DryRun` still stages files before skipping the final archive write.

### Python Lint Parity

`npm run lint:py` runs the same command set as `python-lint.yml`: `ruff check` followed by the non-mutating `ruff format --check`. Execution conditions still differ across these dimensions:

* Provisioning: the hosted lane runs `uv sync --locked` itself. The local lint runner intentionally verifies rather than provisions, while `test:py` provisions before testing. A locked project without the exact ruff version fails before ruff executes and reports `uv sync --locked` as the setup action. Devcontainer and coding-agent setup synchronize every lint-eligible project with `uv sync --locked`.
* Project scope: local discovery covers directories containing a `pyproject.toml` under `plugins/*/skills/**` and `.github/skills/**` except dependency trees and the `scripts/tools/` locked tool environments, which hold no Python sources. The per-PR and weekly matrices also skip `scripts/tools/`.
* Execution gate: the hosted lane defaults to running only when a pull request changes `.py` or `.pyi` files, while the local lane always scans every discovered project.

## Related Documentation

* [Testing Architecture](testing) - PowerShell Pester test infrastructure
* [Scripts README](https://github.com/microsoft/hve-core/blob/main/scripts/README.md) - Script organization and usage
* [Validation Commands and CI-Owned Lanes](../contributing/validation) - Local-safe defaults, CI-owned lane prerequisites, and reproduction guidance
* [Evals in CI](../contributing/evals-ci) - Eval pipeline status, authentication contract, and fork-PR policy

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
