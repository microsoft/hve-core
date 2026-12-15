---
title: Security Scripts
description: PowerShell scripts for dependency pinning validation, SHA staleness monitoring, supply chain security, and centralized PS module installation
author: HVE Core Team
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - powershell
  - security
  - dependency-pinning
  - sha-validation
  - supply-chain
estimated_reading_time: 8
---

This directory contains PowerShell scripts for validating dependency pinning
compliance, monitoring SHA staleness, and maintaining supply chain security in
the `hve-core` repository.

## Architecture

The security scripts share common modules and follow a consistent pattern:

* `SecurityClasses.psm1` defines shared data types for violation tracking and
  compliance reporting
* `SecurityHelpers.psm1` provides timestamped logging, CI annotations, and file
  output utilities
* `CIHelpers.psm1` (from `scripts/lib/`) provides CI platform detection and
  GitHub Actions output formatting
* `tool-checksums.json` is the single source for downloaded tool versions and
  checksums (see [tool-checksums.json schema](#tool-checksumsjson-schema))

## Scripts

* [`Test-DependencyPinning.ps1`](#test-dependencypinningps1): dependency pinning compliance
* [`Test-SHAStaleness.ps1`](#test-shastalenessps1): SHA freshness monitoring
* [`Test-ActionVersionConsistency.ps1`](#test-actionversionconsistencyps1): action version alignment
* [`Update-ActionSHAPinning.ps1`](#update-actionshapinningps1): auto-remediation of SHA pins
* [`Invoke-PipAudit.ps1`](#invoke-pipauditps1): Python dependency audit
* [`Test-PublicDependencyFeeds.ps1`](#test-publicdependencyfeedsps1): public dependency feed enforcement
* [`Test-WorkflowPermissions.ps1`](#test-workflowpermissionsps1): workflow permissions validation
* [`Test-DangerousWorkflow.ps1`](#test-dangerousworkflowps1): workflow template-injection detection
* [`Test-PrValidationGate.ps1`](#test-prvalidationgateps1): PR-validation gate completeness
* [`Test-CodeQLSarifThreshold.ps1`](#test-codeqlsarifthresholdps1): code-scanning SARIF threshold gate with tracked exceptions
* [`Get-CodeScanningExceptionStatus.ps1`](#get-codescanningexceptionstatusps1): tracked exception status for the weekly job
* [`Get-UpstreamWatchStatus.ps1`](#get-upstreamwatchstatusps1): upstream catch-up watches
* [`Test-ToolVersionConsistency.ps1`](#test-toolversionconsistencyps1): hard-coded tool versions against the manifest
* [`Test-ActionPinProvenance.ps1`](#test-actionpinprovenanceps1): action pin comments and commits against upstream
* [`Install-PSModules.ps1`](#install-psmodulesps1): centralized PS module install with retry and content-hash verification
* [`Test-PSModulePins.ps1`](#test-psmodulepinsps1): PS module version pin enforcement
* [`Get-PSModuleHash.ps1`](#get-psmodulehashps1): PS module content hashes and generation of recorded hashes
* [`Test-OsvLockfileGate.ps1`](#test-osvlockfilegateps1): malicious-package gate for OSV lockfile scans
* [`Test-MarketplaceReleaseProvenance.ps1`](#test-marketplacereleaseprovenanceps1): Marketplace versions against releases and attestations
* [`Sign-PlannerArtifacts.ps1`](#sign-plannerartifactsps1): planner artifact manifest and signing
* [`Modules/PSModuleHash.psm1`](#modulespsmodulehashpsm1): deterministic PS module tree hashing
* [`Modules/SecurityClasses.psm1`](#modulessecurityclassespsm1): shared data types
* [`Modules/SecurityHelpers.psm1`](#modulessecurityhelperspsm1): shared utilities

### `Test-DependencyPinning.ps1`

Verifies dependency pinning compliance across workflows, composite actions,
package manifests, container definitions, and scripts.

Purpose: Detect unpinned or improperly pinned dependencies to maintain
supply chain security.

#### Rule types

`-IncludeTypes` selects these rules; the default runs all of them.

| Type                    | Flags                                                                                                                                                                                          |
|-------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `github-actions`        | A `uses:` reference that is not a full commit SHA, including a reference with no `@ref`. `docker://` references belong to `container-images`                                                   |
| `npm`                   | A `package.json` dependency without an exact version                                                                                                                                           |
| `pip`                   | A Python requirement without `==`                                                                                                                                                              |
| `workflow-npm-commands` | `npm install` or `npm update` in a workflow instead of `npm ci`                                                                                                                                |
| `shell-downloads`       | A `curl` or `wget` download in any shell script or workflow without checksum verification within 10 lines, including downloads from variable URLs with an output flag                          |
| `setup-action-versions` | A setup or installer action with no version, a floating version, or an expression version, and any setup action missing from `$SetupActionVersionInputs`                                       |
| `python-tool-runs`      | `uvx`, `uv tool`, or `pipx` runs, which resolve transitive dependencies without a lock. Run tools from a locked uv project under `scripts/tools/` with `uv run --locked` or `uv sync --locked` |
| `container-images`      | A Dockerfile `FROM`, compose or workflow `image:`, `container:`, `docker://`, or registry image on a `docker pull` or `run` line without an `@sha256:` digest                                  |
| `install-hints`         | Messages, help, or comments that pipe a download into a shell or `Invoke-Expression`, install a floating latest tag, or name a pip package without a version                                   |

Floating runner labels and Node and Python versions are enforced by
`Test-WorkflowRunner.ps1` and `Test-ToolVersionConsistency.ps1`. The runner
check also rejects a dated Ubuntu label whose version is not a known
GitHub-hosted image (`22.04`, `24.04`, or `26.04`). Tests and fixtures are
excluded from the script-based rules.

#### Features

* Categorizes violations by type (Unpinned, Stale, VersionMismatch,
  MissingVersionComment)
* Outputs results in JSON, SARIF, CSV, Markdown, or table format
* Supports auto-remediation with `-Remediate`
* Configurable compliance threshold

#### Parameters

* `-Path` - Root path to scan (defaults to repository root)
* `-Recursive` (switch) - Scan subdirectories
* `-Format` - Output format: `json`, `sarif`, `csv`, `markdown`, `table`
* `-OutputPath` - File path for results output
* `-FailOnUnpinned` (switch) - Exit with non-zero code when violations exist
* `-ExcludePaths` - Paths to exclude from scanning
* `-IncludeTypes` - Dependency types to include
* `-Threshold` - Minimum compliance percentage
* `-Remediate` (switch) - Attempt automatic remediation

#### Usage

```powershell
# Scan all workflows with table output
./scripts/security/Test-DependencyPinning.ps1 -Recursive

# Export SARIF results
./scripts/security/Test-DependencyPinning.ps1 -Format sarif -OutputPath logs/pinning.sarif

# Fail CI when unpinned dependencies exist
./scripts/security/Test-DependencyPinning.ps1 -FailOnUnpinned -Recursive
```

### `Test-SHAStaleness.ps1`

Monitors SHA-pinned dependencies for staleness by checking whether newer
versions are available. Scans both `.github/workflows/` and
`.github/actions/` (composite actions) for SHA-pinned references.

Purpose: Identify pinned dependencies that have fallen behind upstream
releases.

#### Features

* Queries GitHub API for latest releases of pinned actions
* Checks pinned PowerShell modules (the `psModules` array in `tool-checksums.json`)
  against the PowerShell Gallery OData v2 API using `Get-PSModuleStaleness`, and
  reports stale modules alongside stale actions
* Honors `HVE_PSGALLERY_REPOSITORY` to query a PowerShell Gallery mirror or test
  double instead of the public Gallery
* Supports multiple output formats (JSON, Azure DevOps, GitHub, console)
* Configurable maximum age threshold
* Batch GraphQL queries for efficient API usage

#### Parameters

* `-OutputFormat` - Output format: `json`, `azdo`, `github`, `console`
* `-MaxAge` - Maximum age in days before a pin is considered stale
* `-LogPath` - Path for log file output
* `-OutputPath` - Path for structured results output
* `-FailOnStale` (switch) - Exit with non-zero code when stale pins exist
* `-GraphQLBatchSize` - Number of repositories per GraphQL batch query

#### Usage

```powershell
# Check for stale SHAs with console output
./scripts/security/Test-SHAStaleness.ps1 -OutputFormat console

# Export JSON results with 90-day threshold
./scripts/security/Test-SHAStaleness.ps1 -OutputFormat json -OutputPath logs/staleness.json -MaxAge 90

# Fail CI on stale dependencies
./scripts/security/Test-SHAStaleness.ps1 -FailOnStale
```

### `Test-ActionVersionConsistency.ps1`

Validates that GitHub Actions version comments match their corresponding SHA
pins across workflow files.

Purpose: Detect mismatches between version comments and pinned SHAs that
could indicate incomplete updates.

#### Features

* Compares version comment annotations with resolved SHA references
* Outputs results in table, JSON, or SARIF format
* Integrates with `lint:version-consistency` npm script

#### Parameters

* `-Path` - Root path containing workflow files
* `-Format` - Output format: `Table`, `Json`, `Sarif`
* `-OutputPath` - File path for results output
* `-FailOnMismatch` (switch) - Exit with non-zero code when mismatches exist
* `-FailOnMissingComment` (switch) - Fail when SHA pins lack version comments

#### Usage

```powershell
# Check version consistency
./scripts/security/Test-ActionVersionConsistency.ps1

# Fail on mismatches (used in CI)
./scripts/security/Test-ActionVersionConsistency.ps1 -FailOnMismatch

# Export JSON results
./scripts/security/Test-ActionVersionConsistency.ps1 -Format Json -OutputPath logs/version-consistency.json
```

### `Update-ActionSHAPinning.ps1`

Updates GitHub Actions workflow files to use SHA-pinned references. Supports
`WhatIf` via `SupportsShouldProcess`.

Purpose: Automate the process of resolving and updating SHA pins for GitHub
Actions dependencies.

#### Features

* Resolves current SHA for each action reference
* Supports dry-run via `-WhatIf`
* Updates stale pins with `-UpdateStale`
* Generates update reports

#### Parameters

* `-WorkflowPath` - Path to workflow file(s) to update
* `-OutputReport` - Path for the update report
* `-OutputFormat` - Report format
* `-UpdateStale` (switch) - Update only stale pins rather than all

#### Usage

```powershell
# Preview changes without modifying files
./scripts/security/Update-ActionSHAPinning.ps1 -WhatIf

# Update all SHA pins
./scripts/security/Update-ActionSHAPinning.ps1

# Update stale pins and generate report
./scripts/security/Update-ActionSHAPinning.ps1 -UpdateStale -OutputReport logs/sha-update-report.json
```

### `Invoke-PipAudit.ps1`

Audits Python project dependencies for known vulnerabilities using pip-audit.

Purpose: Detect vulnerable Python packages across all Python skills before they
reach production.

#### Features

* Discovers Python projects via `pyproject.toml` file search
* Exports locked dependencies via `uv export` before auditing
* Runs pip-audit from the locked `scripts/tools/pip-audit` project
  (`uv run --locked`), so pip-audit's own dependencies are hash-verified
* Writes JSON results to the `logs/` directory
* Configurable path exclusions

#### Parameters

* `-Path` - Root path to scan for Python projects (default: repository root)
* `-OutputPath` - Directory for JSON results (default: `logs/` under repository root)
* `-FailOnVulnerability` (switch) - Exit with error code if vulnerabilities are found
* `-ExcludePaths` - Path patterns to exclude from scanning

#### Usage

```powershell
# Scan all Python projects
./scripts/security/Invoke-PipAudit.ps1

# Fail if vulnerabilities found
./scripts/security/Invoke-PipAudit.ps1 -FailOnVulnerability

# Scan a specific skill directory
./scripts/security/Invoke-PipAudit.ps1 -Path "plugins/planning/skills/presentation-media-production/scripts/voiceover"
```

### `Test-PublicDependencyFeeds.ps1`

Validates that committed dependency metadata uses canonical public feeds.

Purpose: Prevent dependency-confusion and credential-leak vectors by rejecting
non-public hosts, plain HTTP, embedded credentials, and non-literal npm registry
values in committed manifests and lockfiles.

#### Features

* Scans npm, Python, and uv dependency manifests and lockfiles for source URLs
* Requires npm registry declarations to use the canonical public npm registry
* Flags plain HTTP sources and URLs carrying embedded credentials
* Writes structured results to `logs/public-dependency-feeds-results.json`
* Integrates with `npm run lint:public-dependency-feeds`

#### Parameters

* `-RepoRoot` - Repository root to scan (default: the repository containing this script)
* `-OutputPath` - JSON results path (default: `logs/public-dependency-feeds-results.json`)
* `-FailOnViolation` (switch) - Exit with non-zero code when a prohibited source is found

#### Usage

```powershell
# Report only
./scripts/security/Test-PublicDependencyFeeds.ps1

# Enforce in CI
./scripts/security/Test-PublicDependencyFeeds.ps1 -FailOnViolation
```

### `Test-WorkflowPermissions.ps1`

Validates that GitHub Actions workflow files declare permissions at the workflow
and job level.

Purpose: Ensure workflows explicitly declare token permissions to prevent
OpenSSF Scorecard Token-Permissions failures, and ensure each job declares the
scope it holds rather than inheriting the workflow grant implicitly.

#### Classification

| Workflow-level block | Job-level block | Effective scopes                   | Verdict   |
|----------------------|-----------------|------------------------------------|-----------|
| absent               | absent          | repository or organization default | violation |
| absent               | present         | job-declared                       | violation |
| `permissions: {}`    | absent          | none                               | pass      |
| populated            | absent          | inherits the workflow grant        | violation |
| `{}` or populated    | present         | job-declared                       | pass      |

A workflow with no workflow-level block is reported once at the file level
(`MissingPermissions`) whatever its jobs declare, because a job added later
without its own block would still inherit the repository or organization
default.

A job beneath an empty workflow-level block that declares no block of its own
inherits an empty set and therefore holds no scope, so that case passes. An empty
workflow-level block is a default, not a ceiling: a job that does declare its own
block still receives what it declares, because job-level permissions replace the
workflow-level set rather than being capped by it.

#### Features

* Scans `.github/workflows/*.yml` and `.yaml` files
* Parses each workflow with `ConvertFrom-Yaml`, so job indentation and the
  `permissions` value shape do not affect detection
* Reports workflow-level and job-level compliance as separate metrics
* Outputs results in JSON, SARIF, or console format
* Configurable workflow exclusions
* Integrates with `npm run lint:permissions`

#### Parameters

* `-Path` - Directory containing workflow YAML files (default: `.github/workflows`)
* `-Format` - Output format: `json`, `sarif`, or `console` (default: `json`)
* `-OutputPath` - Path for result output file (default: `logs/workflow-permissions-results.json`)
* `-FailOnViolation` (switch) - Exit with non-zero code if any workflow or job is missing permissions
* `-ExcludePaths` - Workflow filenames to exclude (default: `copilot-setup-steps.yml`)

#### Usage

```powershell
# Check all workflows
./scripts/security/Test-WorkflowPermissions.ps1

# Fail on missing permissions
./scripts/security/Test-WorkflowPermissions.ps1 -FailOnViolation

# Export SARIF results
./scripts/security/Test-WorkflowPermissions.ps1 -Format sarif -FailOnViolation
```

### `Test-DangerousWorkflow.ps1`

Detects template-injection patterns in GitHub Actions workflows.

Purpose: Catch direct interpolation of attacker-controllable GitHub event values
into `run` or script execution contexts. This is a narrowed single-rule gate that
emits the rule ID `dangerous-workflow/template-injection`. Broader
dangerous-workflow coverage, including untrusted checkout and unpinned actions, is
provided advisory-only by the Poutine scanner in CI.

#### Features

* Scans workflow YAML files for injected event-context expressions
* Outputs results in `console`, `json`, or `sarif` format
* Integrates with `npm run lint:dangerous-workflow`

#### Parameters

* `-Path` - Directory containing workflow YAML files (default: `.github/workflows`)
* `-Format` - Output format: `console`, `json`, or `sarif` (default: `console`)
* `-OutputPath` - Path for result output file (default: `logs/dangerous-workflow-results.json`, or the `.sarif` variant for SARIF output)
* `-FailOnViolation` (switch) - Exit with non-zero code when in-scope findings remain

#### Usage

```powershell
# Console report
./scripts/security/Test-DangerousWorkflow.ps1

# Enforce and export SARIF
./scripts/security/Test-DangerousWorkflow.ps1 -FailOnViolation -Format sarif
```

### `Test-PrValidationGate.ps1`

Validates that the PR-validation aggregator gate job depends on every other job.

Purpose: Prevent a job from silently bypassing required-check enforcement because
the gate job never waits on it.

#### Features

* Parses the workflow structurally with `ConvertFrom-Yaml` rather than regex
* Detects missing jobs, where a job exists but is absent from the gate's `needs:` list
* Detects stale needs, where `needs:` references a job ID that no longer exists
* Treats an absent gate job as a violation
* Writes JSON results under `logs/` and a readable summary to the console
* Integrates with `npm run lint:pr-gate`

#### Parameters

* `-WorkflowPath` - Workflow YAML file to validate (default: `.github/workflows/pr-validation.yml`)
* `-GateJobId` - Aggregator gate job ID (default: `pr-validation-success`)
* `-OutputPath` - JSON results path (default: `logs/pr-validation-gate-results.json`)
* `-FailOnViolation` (switch) - Exit with non-zero code and name the offending jobs

#### Usage

```powershell
# Report only
./scripts/security/Test-PrValidationGate.ps1

# Enforce in CI
./scripts/security/Test-PrValidationGate.ps1 -FailOnViolation
```

This validator requires the `PowerShell-Yaml` module at the version pinned in
`ps-module-versions.json`.

### `Test-CodeQLSarifThreshold.ps1`

Fails a code-scanning job when its SARIF, from CodeQL or any other tool, contains
a finding at the repository's threshold.

Purpose: Block new findings at merge time in pull requests and merge-queue groups,
where ruleset code-scanning protection does not apply, without dismissing or
hiding any alert. See the
[code-scanning alert lifecycle](../../docs/security/code-scanning-alert-lifecycle.md).

#### Features

* Fails a result whose rule has `security-severity` of 4.0 or higher, or whose
  rule has no security severity and whose effective level is `error` or `warning`;
  with `-Threshold All`, fails every result
* Attributes each result to its SARIF `tool.driver.name`
* Resolves the effective level from the result, then the rule's default, then the
  SARIF default of `warning`
* Resolves rules through `ruleId`, `ruleIndex`, and `toolComponent` across the
  driver and extensions; inline SARIF suppressions do not exempt a result
* Fails closed on a missing, unreadable, or run-less SARIF input
* Excuses results only through an entry in `security/code-scanning-exceptions.yml`
  with the same tool, rule, and path whose `count` equals the matching results,
  lists every excused result, and fails on expired, malformed, over-90-day,
  count-mismatched, or stale entries
* Writes a Markdown summary to `$GITHUB_STEP_SUMMARY` or `-SummaryPath`
* Integrates with `npm run security:codeql-gate`

#### Parameters

* `-SarifPath` - SARIF files or directories containing `*.sarif` files
* `-Threshold` - `Default` (severity and level contract) or `All` (every result fails)
* `-ExceptionsPath` - Tracked exceptions file (default: `security/code-scanning-exceptions.yml`)
* `-CheckDate` - Date used for expiry checks (default: current UTC date)
* `-SummaryPath` - Markdown summary destination (default: `$env:GITHUB_STEP_SUMMARY`)

#### Usage

```powershell
# Gate a downloaded analysis
./scripts/security/Test-CodeQLSarifThreshold.ps1 -SarifPath ./python.sarif

# Gate every SARIF file the CodeQL action wrote
npm run security:codeql-gate -- -SarifPath ../results

# Gate a zero-finding scanner
./scripts/security/Test-CodeQLSarifThreshold.ps1 -SarifPath ./zizmor.sarif -Threshold All
```

### `Get-CodeScanningExceptionStatus.ps1`

Reports each tracked code-scanning exception for the weekly code-scanning job.

Purpose: Keep each exception's issue current and show when an upstream report
closes, so an exception retires as soon as its reason does.

#### Features

* Reports tool, rule, path, pinned count, kind, upstream report and its state,
  issue, owner, expiry, and days left
* Counts open alerts on the branch for the same tool, rule, and path
* Looks up the upstream issue or pull request state with `gh`; other URLs report
  `unknown`
* Writes a JSON array that `create-gh-code-scanning-issues.yml` consumes

#### Usage

```powershell
./scripts/security/Get-CodeScanningExceptionStatus.ps1 -Owner microsoft -Repo hve-core
```

### `Get-UpstreamWatchStatus.ps1`

Evaluates the upstream catch-up watches in `security/upstream-watches.yml`.

Purpose: Open an issue when an upstream condition that a workaround or tracked
exception waits on is met.

#### Features

* Supports `issue-closed`, `release-newer`, and `probe-outcome` watches, and
  fails on an invalid watches file
* Reports each watch as `triggered`, `waiting`, or `unknown`; unknown is
  never treated as triggered
* Reads probe outcomes from an observations file
* In the weekly scan, the observations come from the unprivileged
  `capability-probes` job, which runs the workflow validator's
  `run-probes.mjs` against the newest `@actions/workflow-parser` release. When
  that job fails, no file is passed and every `probe-outcome` watch reports
  `unknown`

#### Usage

```powershell
./scripts/security/Get-UpstreamWatchStatus.ps1 -Owner microsoft -Repo hve-core
```

### `Test-ToolVersionConsistency.ps1`

Fails when a hard-coded tool version or checksum disagrees with
`tool-checksums.json`.

Purpose: Keep one verified version source for every downloaded tool so the
devcontainer, Copilot setup steps, and workflows cannot drift apart.

#### Features

* Validates every manifest entry, including its verification method and digests
* Compares `<PREFIX>_VERSION`, `<PREFIX>[_<ARCH>]_SHA256`, and `<PREFIX>_URL`
  values in workflows, composite actions, and devcontainer scripts with the tool
  whose `envPrefix` matches
* Flags a tool pinned with a version and checksum that the manifest does not
  register, and any `astral-sh/setup-uv` step, which bypasses the manifest; use
  the `.github/actions/setup-uv` composite instead
* Checks each gh-aw lock file's `compiler_version` and gh-aw-firewall image tags
  and digests
* For each PyPI tool with a `lockProject`, requires its `pyproject.toml` to pin
  `package==version` and its `uv.lock` to resolve that version and contain every
  manifest digest
* Requires `.node-version` and `.python-version` to hold one exact `X.Y.Z`
  version, every `actions/setup-node` and `actions/setup-python` step to read
  that file (or, without a checkout, use an equal literal), and the devcontainer
  runtime features to match (`runtime-invalid`, `runtime-mismatch`,
  `runtime-unpinned`)
* Writes SARIF (tool `hve-tool-version-consistency`) with `-SarifPath` and exits
  1 on any finding; `tool-version-consistency-scan.yml` runs it in PR validation and
  gates the SARIF with `Test-CodeQLSarifThreshold.ps1 -Threshold All`

#### Usage

```powershell
./scripts/security/Test-ToolVersionConsistency.ps1 -SarifPath logs/tool-version-consistency.sarif
```

This gate requires the `PowerShell-Yaml` module at the version pinned in
`ps-module-versions.json` when the exceptions file is present.

### `Test-ActionPinProvenance.ps1`

Verifies every SHA-pinned action against its upstream repository.

Purpose: Catch version comments that misdescribe a pin, and pins of commits
that no upstream tag or default-branch history contains, which is how an
impostor commit from a fork looks.

#### Features

* Scans `uses:` pins in `.github/workflows/` and `.github/actions/`, plus the
  `Update-ActionSHAPinning.ps1` remediation table
* Reads each upstream repository's tags and default branch once per run with
  `git ls-remote` (no API rate limit), peeling annotated tags to their commit
* Rules:
  * `action-pin/comment-mismatch`: the comment names a tag at another commit, a
    moving major or minor tag, a version that is not a tag at the commit, free
    text on a commit that has a release tag, or a remediation entry outside its
    key's major
  * `action-pin/comment-missing`: the pin has no comment
  * `action-pin/tag-object`: the pin names an annotated tag object, not a commit
  * `action-pin/unreachable-commit`: no tag points at the commit and the
    compare API shows it outside the default branch history, or the repository
    does not contain it
  * `action-pin/upstream-unavailable`: tags or history could not be read; the
    check fails closed
* Calls the compare API only for untagged commits; a free-text comment is
  allowed only for such a commit in the default branch history
* Writes SARIF (tool `hve-action-pin-provenance`) with `-SarifPath`;
  `action-pin-provenance-scan.yml` runs it in PR validation and gates the SARIF with
  `Test-CodeQLSarifThreshold.ps1 -Threshold All`

#### Usage

```powershell
./scripts/security/Test-ActionPinProvenance.ps1 -SarifPath logs/action-pin-provenance.sarif
```

### `Install-PSModules.ps1`

Installs PowerShell modules declared in `ps-module-versions.json` with
exponential-backoff retry for PSGallery transient failures and verifies the
lowercase SHA-256 content hash of every installed or reused copy.

Purpose: Provide a single, testable entry point for PS module provisioning
across CI workflows, devcontainers, and local development. Retry logic lives
here so the composite action (`.github/actions/setup-ps-modules/`) stays a
thin cache-then-call wrapper.

#### Colocation rationale

This script lives in `scripts/security/` because it
consumes `ps-module-versions.json` (the pinned-version manifest that the
security scanners enforce) and its correct operation is a supply-chain security
concern. If the scope later expands beyond security-module provisioning, move
it to `scripts/lib/`.

#### Contract

| Aspect       | Detail                                                                                                                                                                         |
|--------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Error mode   | `$ErrorActionPreference = 'Stop'`; throws on exhausted retries                                                                                                                 |
| Exit code    | 0 on success, 1 on any module install failure                                                                                                                                  |
| Logging      | Timestamped `Write-Host` (green success, yellow retry, red failure); emits `::warning::` annotations when `$env:GITHUB_ACTIONS -eq 'true'`                                     |
| Idempotent   | Skips modules already present at the required version (`Get-Module -ListAvailable`) unless `-Force` is specified; verifies default PSGallery registration before use           |
| Side effects | Imports requested modules; creates and removes a temporary canonical PSGallery alias when default registration is unavailable; cleanup also runs after an installation failure |

#### Parameters

| Parameter           | Type       | Default                                                                     | Description                                                             |
|---------------------|------------|-----------------------------------------------------------------------------|-------------------------------------------------------------------------|
| `-ConfigPath`       | `string`   | `scripts/security/ps-module-versions.json` (resolved relative to repo root) | Path to the JSON version manifest                                       |
| `-Scope`            | `string`   | `CurrentUser`                                                               | `Install-Module` scope (`CurrentUser` or `AllUsers`)                    |
| `-Repository`       | `string`   | `PSGallery`                                                                 | PowerShell repository name                                              |
| `-Module`           | `string[]` | Every pinned module                                                         | Pinned module names to install; an unpinned name is an error            |
| `-Import`           | `switch`   | `$false`                                                                    | Import each module after install                                        |
| `-Force`            | `switch`   | `$false`                                                                    | Re-install even if the module is already present at the correct version |
| `-MaxAttempts`      | `int`      | `3`                                                                         | Maximum retry attempts per module                                       |
| `-BaseDelaySeconds` | `int`      | `10`                                                                        | Initial backoff delay; doubles each retry                               |

#### Content hash verification

Each pinned module in `ps-module-versions.json` records a lowercase `sha256` content hash. `Install-PSModules.ps1` validates the selected hashes before any installation starts, then verifies every discovered copy of the pinned version (both fresh installs and restored or reused local copies) before importing. A missing or malformed recorded hash fails before anything installs, and a content mismatch fails before any module is imported.

#### Composite action and the `enable-cache` input

The `setup-ps-modules` composite action (`.github/actions/setup-ps-modules/`) restores or saves a GitHub Actions cache around `Install-PSModules.ps1`. Its `enable-cache` input accepts `auto` (default), `true`, or `false`:

| Value   | Behavior                                                                                                                   |
|---------|----------------------------------------------------------------------------------------------------------------------------|
| `auto`  | Caches on GitHub-hosted runners, except for tag pushes and the `release`, `workflow_run`, and `pull_request_target` events |
| `true`  | Restores and saves the cache for every event                                                                               |
| `false` | Neither restores nor saves the GitHub Actions cache                                                                        |

On `merge_group` runs the cache is restored but never saved. The cache key covers the OS, manifest hash, selected module set, and optional `cache-key-suffix`.

Disabling the Actions cache (`enable-cache: 'false'`) is distinct from forcing a
reinstall (`-Force` or `force: 'true'`). `enable-cache: 'false'` skips GitHub
Actions cache restore and save while still discovering and hash-verifying any
matching pinned module version already installed on the machine. Pass `-Force`
(or `force: 'true'`) when you want to reinstall from PSGallery even if the
version is already present locally. Release consumers
(`release-vsix-publish.yml` and `extension-provenance-signer.yml`) pass
`enable-cache: 'false'`.

#### Environment variable overrides

| Variable                | Overrides     | Purpose                                                                          |
|-------------------------|---------------|----------------------------------------------------------------------------------|
| `PS_MODULE_CONFIG_PATH` | `-ConfigPath` | Allows CI steps to point at an alternate manifest without changing the call site |
| `PS_MODULE_SCOPE`       | `-Scope`      | Allows `copilot-setup-steps.yml` to set `AllUsers` at the environment level      |

Parameters take precedence over environment variables.

#### Usage

```powershell
# Default: install all modules for current user, no import
./scripts/security/Install-PSModules.ps1

# CI composite action call (import after install)
./scripts/security/Install-PSModules.ps1 -Import

# copilot-setup-steps.yml (needs AllUsers for pre-installed runner)
./scripts/security/Install-PSModules.ps1 -Scope AllUsers -Import

# Local dev: ensure modules present, skip if satisfied
./scripts/security/Install-PSModules.ps1 -Import

# Force reinstall (troubleshooting)
./scripts/security/Install-PSModules.ps1 -Force -Import

# Targeted jobs: install only a specific module
./scripts/security/Install-PSModules.ps1 -Module PowerShell-Yaml
```

### `Test-PSModulePins.ps1`

Validates PowerShell module version pins against the canonical pin config.

Purpose: Keep every module pin in the repository aligned with
`ps-module-versions.json` so a single manifest governs the supply chain.

#### Features

* Scans tracked and untracked, non-ignored files for pins expressed as
  `Install-Module -RequiredVersion`, `Import-Module -RequiredVersion`, and
  `#Requires -Modules @{ ... RequiredVersion='...' }`
* Compares every pin for a managed module against the canonical version
* Allows a small fixture list of files that intentionally carry non-canonical literals
* Writes JSON results to `logs/ps-module-pins-results.json`
* Exits non-zero on violations
* Integrates with `npm run lint:ps-module-pins`

#### Parameters

* `-ConfigPath` - Path to the canonical pin config (default: `scripts/security/ps-module-versions.json`)

#### Usage

```powershell
./scripts/security/Test-PSModulePins.ps1
```

### `Get-PSModuleHash.ps1`

Computes the deterministic SHA-256 content hash of an installed PowerShell module version directory (`-Path`), or downloads pinned modules with `Save-Module` to generate reviewed hashes for `ps-module-versions.json` (`-Generate`).

Purpose: Share one canonical hashing method between maintainer pin updates and `Install-PSModules.ps1` through `Modules/PSModuleHash.psm1`.

#### Operations and side effects

* `-Path <dir>`: Read-only local operation. Hashes the specified module version directory and contacts no external services.
* `-Generate`: Contacts PSGallery (or `-Repository`) over the network via `Save-Module` and writes downloaded module trees into `-WorkingDirectory` (or an owned temporary scratch directory that is cleaned up automatically when `-WorkingDirectory` is omitted).

#### Usage

```powershell
# Hash an installed module version (read-only)
./scripts/security/Get-PSModuleHash.ps1 -Path (Get-Module -Name Pester -ListAvailable | Select-Object -First 1).ModuleBase

# Save every pinned module into a working folder and print its recorded hash (contacts PSGallery and writes files)
./scripts/security/Get-PSModuleHash.ps1 -Generate -WorkingDirectory logs/ps-module-hashes
```

Review each upstream version change before copying generated hashes into `ps-module-versions.json`, and regenerate recorded hashes on every pin bump. Directories containing symbolic links or empty module trees are rejected.

### `Test-OsvLockfileGate.ps1`

Decides whether an OSV-Scanner lockfile scan clears the repository for dependency installs. This script performs read-only evaluation of local JSON scan output and contacts no external services.

Purpose: Enforce a pre-install malicious-package gate in the `osv-lockfile-gate` job of `.github/workflows/pr-validation.yml`.

#### Validation rules and exit behavior

* Validates that `-ResultPath` exists, is non-empty, parses as one JSON root object, and contains an actual `results` array with typed package and advisory records, non-empty identifiers, and well-formed aliases and group IDs.
* Fails on any advisory whose identifier, alias, or group ID starts with `MAL-`.
* Fails on scanner exit codes other than `0` (clean with empty results) or `1` (findings with at least one actual advisory), on missing or unparsable output, and on contradictory exit code `1` with zero advisories.
* Passes valid ordinary (non-`MAL-`) advisories so existing npm audit, pip-audit, and VEX workflows retain ownership.

#### Parameters

* `-ResultPath` (default `logs/osv-results.json`): Path to the JSON output written by `osv-scanner scan source --format json`.
* `-ScannerExitCode` (default `-1`): Exit code returned by OSV-Scanner. Defaults to `-1` so an omitted value fails closed.

#### Usage

```powershell
./scripts/security/Test-OsvLockfileGate.ps1 -ResultPath logs/osv-results.json -ScannerExitCode 1
```

### `Test-MarketplaceReleaseProvenance.ps1`

Compares every VS Code Marketplace version of `ise-hve-essentials.hve-core` against published GitHub releases and verifies build-provenance attestations for each new package.

Purpose: Detect unauthorized, altered, or unattested Marketplace packages on an hourly schedule via `.github/workflows/marketplace-release-watch.yml`.

#### Checks performed

Versions listed in `marketplace-version-allowlist.json` are verified against their pinned historical SHA-256 package digests and documented reasons. Every other version must pass four checks in order:

1. `release-match`: A published canonical GitHub release exists (`v<version>` for Stable or `prerelease-v<version>` for PreRelease) on the matching channel with the `hve-core-<version>.vsix` asset.
2. `package-digest`: The downloaded Marketplace VSIX matches the SHA-256 digest reported by the Marketplace gallery (when present).
3. `content-match`: When Marketplace repackaging changes outer ZIP bytes relative to the GitHub release asset, both archives match entry-by-entry using ordinal names, sizes, and streamed SHA-256 hashes with duplicate entries rejected.
4. `attestation`: The GitHub release asset carries a verified build-provenance attestation from a signer workflow and digest listed in `accepted-signers.json`, bound to the release tag and a GitHub-hosted runner.

#### Exit codes

* `0`: Every Marketplace version is accounted for and verified.
* `2`: A completed comparison found at least one mismatch.
* `1`: Operational error (network, API, download, unreadable input, or write error). Operational errors never report a mismatch.

#### Prerequisites and external side effects

* **Prerequisites:** GitHub CLI (`gh`), `GH_TOKEN` with read access to repository releases and attestations, and outbound HTTPS access to the VS Code Marketplace Gallery API and GitHub APIs.
* **Network and filesystem writes:** Queries the VS Code Marketplace Gallery API and GitHub Releases/Attestations APIs, downloads VSIX packages into `-ReportDirectory`, writes `report.json` (and `issue-body.md` on mismatch), and saves verified versions into `-StatePath` only after a completed comparison. Passing `-SimulateUnknownVersion <MAJOR.MINOR.PATCH>` injects a synthetic unknown version to test mismatch detection without hiding real versions or overwriting an active real alert.

#### Usage

```powershell
# Run live comparison (contacts Marketplace and GitHub APIs, writes report and state files)
./scripts/security/Test-MarketplaceReleaseProvenance.ps1

# Exercise the mismatch path locally with a synthetic version
./scripts/security/Test-MarketplaceReleaseProvenance.ps1 -SimulateUnknownVersion 99.0.0
```

### `Sign-PlannerArtifacts.ps1`

Generates a SHA-256 manifest for planner artifacts and optionally signs it with cosign.

Purpose: Provide cryptographic provenance for RAI, SSSC, and other planner
session outputs.

#### Features

* Enumerates every file under a planner session directory and hashes it with SHA-256
* Resolves RAI sessions from `-ProjectSlug` under `.copilot-tracking/rai-plans/`
* Accepts any other planner session directory through `-SessionPath`
* Excludes the manifest itself and cosign signature files (`.sig`, `.bundle`) from the inventory
* Signs the manifest with Sigstore keyless signing when `-IncludeCosign` is set,
  and warns rather than fails when cosign is unavailable

#### Parameters

* `-ProjectSlug` - RAI session slug under `.copilot-tracking/rai-plans/` (mutually exclusive with `-SessionPath`)
* `-SessionPath` - Planner session directory, absolute or repository-relative (mutually exclusive with `-ProjectSlug`)
* `-ManifestName` - Manifest file name written inside the session directory (default: `artifact-manifest.json`)
* `-OutputPath` - Full manifest path; overrides `-ManifestName`
* `-IncludeCosign` (switch) - Sign the manifest with cosign keyless signing

#### Usage

```powershell
# RAI session manifest
./scripts/security/Sign-PlannerArtifacts.ps1 -ProjectSlug "contoso-ai"

# RAI session manifest with cosign signing
./scripts/security/Sign-PlannerArtifacts.ps1 -ProjectSlug "contoso-ai" -IncludeCosign

# SSSC session manifest
./scripts/security/Sign-PlannerArtifacts.ps1 -SessionPath '.copilot-tracking/sssc-plans/contoso-supply-chain' -ManifestName 'sssc-manifest.json'
```

The package scripts `npm run rai:sign`, `npm run sssc:sign`, and
`npm run security:sign` all invoke this script; pass parameters after `--`.

Under the `-SessionPath` parameter set, the manifest's `projectSlug` field is
populated from the session directory leaf. The field name is retained for
back-compatibility with existing RAI manifest consumers; callers that need to
distinguish project slug from session label should rely on `sessionPath`.

## Modules

### `Modules/PSModuleHash.psm1`

Shared deterministic module-tree hashing used by `Install-PSModules.ps1` and `Get-PSModuleHash.ps1`:

* Lists every file under a module version directory except root-level `PSGetModuleInfo.xml` (written by PowerShellGet at install time)
* Keys each file by its forward-slash relative path sorted ordinally, formats one UTF-8 LF-terminated `<path>:<sha256>` line per file, and returns the lowercase SHA-256 of those lines
* Rejects symbolic links and empty module trees

### `Modules/SecurityClasses.psm1`

Shared class definitions imported using `using module` syntax:

| Class                 | Purpose                                                                 |
|-----------------------|-------------------------------------------------------------------------|
| `DependencyViolation` | Tracks individual pinning violations with file location and remediation |
| `ComplianceReport`    | Aggregates violations and calculates compliance scores                  |

### `Modules/SecurityHelpers.psm1`

Shared utility functions used across security scripts:

| Function                  | Purpose                                                                                               |
|---------------------------|-------------------------------------------------------------------------------------------------------|
| `Write-SecurityLog`       | Outputs timestamped, color-coded log entries with optional CI annotations                             |
| `Get-PSGalleryApiBase`    | Returns the PowerShell Gallery OData v2 base URL, or the `HVE_PSGALLERY_REPOSITORY` override when set |
| `ConvertTo-SecuritySarif` | Builds a SARIF 2.1.0 document for a homegrown security control                                        |
| `Get-WorkflowActionStep`  | Returns matching workflow steps with their line, ref, and `with:` inputs                              |

## tool-checksums.json schema

`tool-checksums.json` is the single source of truth for every tool the
repository downloads. `Test-ToolVersionConsistency.ps1` fails when a hard-coded
copy disagrees, and `Test-SHAStaleness.ps1` reports newer releases.

Each `tools` entry has:

* `name`, `repo` (GitHub `owner/name`), and `version` (no `v` prefix)
* `verification`: how the digests were established
  * `published-checksums`: the project's published checksum file or API
  * `attestation`: `gh attestation verify` against `attestation.repo` and
    `attestation.signerWorkflow`, for releases without a checksum file
  * `release-digest`: the GitHub release asset digest, for projects that publish
    neither checksums nor attestations
  * `pypi`: PyPI wheel hashes for `package`
  * `oci-digest`: container image digests in `images`
* `sha256ByArch` and `assetTemplateByArch`, keyed `linux_amd64` and
  `linux_arm64`; `sha256` repeats the `linux_amd64` digest for staleness
  reports
* `envPrefix`: the prefix of the `<PREFIX>_VERSION` and `<PREFIX>_SHA256`
  variables that hard-code this tool
* Optional `registry` (`pypi` or `vscode-update`) for tools whose latest
  version is not a GitHub release, and `commit` for downloads pinned by commit
* Optional `lockProject` for a PyPI tool: the `scripts/tools/<name>` uv project
  whose committed `uv.lock` pins the tool and its transitive dependencies with
  hashes. Workflows run the tool with `uv run --locked` or `uv sync --locked`

Node.js and Python versions are not in the manifest. They live in the root
`.node-version` and `.python-version` files, which `actions/setup-node`,
`actions/setup-python`, uv, and the devcontainer read directly.

`psModules` lists pinned PowerShell modules for `Install-PSModules.ps1`.

## GitHub Actions Integration

Security scripts integrate with these workflows:

| Workflow                            | Script(s)                                                            | Trigger                                                          |
|-------------------------------------|----------------------------------------------------------------------|------------------------------------------------------------------|
| `dependency-pinning-scan.yml`       | `Test-DependencyPinning.ps1`, then the threshold gate                | PR, schedule                                                     |
| `tool-version-consistency-scan.yml` | `Test-ToolVersionConsistency.ps1`, then the threshold gate           | Called by `pr-validation.yml`                                    |
| `action-pin-provenance-scan.yml`    | `Test-ActionPinProvenance.ps1`, then the threshold gate              | Called by `pr-validation.yml`                                    |
| `zizmor-scan.yml`                   | zizmor, then `Test-CodeQLSarifThreshold.ps1 -Threshold All`          | Called by `pr-validation.yml`; also on push to `main` and weekly |
| `gh-code-scanning.yml`              | `Get-CodeScanningExceptionStatus.ps1`, `Get-UpstreamWatchStatus.ps1` | Weekly                                                           |
| `sha-staleness-check.yml`           | `Test-SHAStaleness.ps1`                                              | Schedule                                                         |
| `pr-validation.yml`                 | `Test-DependencyPinning.ps1`                                         | Pull request                                                     |
| `pip-audit.yml`                     | `Invoke-PipAudit.ps1`                                                | PR, schedule                                                     |
| `workflow-permissions-scan.yml`     | `Test-WorkflowPermissions.ps1`                                       | PR, schedule                                                     |
| `dangerous-workflow-scan.yml`       | `Test-DangerousWorkflow.ps1`                                         | Called by `pr-validation.yml`                                    |

`dangerous-workflow-scan.yml` is a reusable `workflow_call` workflow rather than a
directly triggered one. It runs `Test-DangerousWorkflow.ps1` as the blocking gate and
the Poutine scanner alongside it, with Poutine advisory by default through the
`poutine-soft-fail` input.

## Related Documentation

* [Scripts README](../README.md) for overall script organization
* [Build Workflows](../../docs/architecture/workflows.md) for CI pipeline
  details

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
