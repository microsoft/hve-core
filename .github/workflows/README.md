---
title: GitHub Actions Workflows
description: Modular CI/CD workflow architecture for validation, security scanning, and automated maintenance
author: HVE Core Team
ms.date: 2026-12-15
ms.topic: reference
keywords:
  - github actions
  - ci/cd
  - workflows
  - security scanning
  - automation
  - reusable workflows
  - validation
  - security
estimated_reading_time: 25
---

This directory contains GitHub Actions workflows for continuous integration, security scanning, and automated maintenance of the `hve-core` repository.

## Overview

Workflows run automatically on pull requests, pushes to protected branches, and scheduled intervals. They enforce code quality standards, validate documentation, perform security scans, and ensure consistency across the codebase.

## Architecture

Modular reusable workflows following Single Responsibility Principle. Each workflow handles one specific tool or validation task.

## Workflow Organization

### Naming Conventions

| Pattern       | Purpose                          | Example                   |
|---------------|----------------------------------|---------------------------|
| `*-scan.yml`  | Security scanning, SARIF outputs | `codeql-analysis.yml`     |
| `*-check.yml` | Validation, compliance checking  | `markdown-link-check.yml` |
| `*-lint.yml`  | Code quality, formatting         | `markdown-lint.yml`       |
| Orchestrators | Compose multiple workflows       | `pr-validation.yml`       |

### Workflow Types

**Reusable** (`workflow_call`): Called by other workflows, accept inputs, expose outputs, single-task focused.

**Standalone** (`schedule`/`push`/`pull_request`): Run on events, may compose reusable workflows.

## Orchestrator Workflows

Compose multiple reusable workflows for comprehensive validation and security scanning.

| Workflow                          | Triggers                                                                     | Mode                          | Purpose                                                                              |
|-----------------------------------|------------------------------------------------------------------------------|-------------------------------|--------------------------------------------------------------------------------------|
| `pr-validation.yml`               | PR to main, develop, or either release branch; merge group to main; dispatch | Strict validation             | Pre-merge quality gate with the `PR Validation Success` required-check aggregator    |
| `release-prerelease-prepare.yml`  | Push to `main` (a merged PR); dispatch                                       | Reviewed PreRelease promotion | Open the target-based `main` to `release/prerelease` promotion PR                    |
| `release-prerelease.yml`          | Push to `release/prerelease` (a merged PR)                                   | Managed PreRelease release    | Prepare the managed release PR or create the exact odd-minor tag and draft           |
| `release-stable.yml`              | Published PreRelease; dispatch                                               | Reviewed Stable promotion     | Open the target-based `release/prerelease` to `release/stable` promotion PR          |
| `release-stable-publish.yml`      | Push to `release/stable` (a merged PR)                                       | Managed Stable release        | Prepare the managed release PR or create the exact even-minor tag and draft          |
| `release-vsix-publish.yml`        | Push of `v*` or `prerelease-v*`                                              | Post-tag release producer     | Validate, package, attest, verify, and publish the exact immutable release           |
| `backlog-groom-orchestrator.yml`  | First-Monday schedule; manual dispatch                                       | Advisory multi-run sweep      | Assess one immutable backlog snapshot and retain a complete final aggregate          |
| `backlog-groom-publisher.yml`     | Dispatched by the sweep, or manual replay with `sweep-run-id`                | Authenticated publication     | Update the compact trusted tracker and optionally publish immutable Pages history    |
| `weekly-security-maintenance.yml` | Schedule (Sun 2AM UTC)                                                       | Soft-fail warnings            | Weekly security posture                                                              |
| `scorecard.yml`                   | Push to main, post-tag release, schedule (Sun 3AM UTC)                       | SARIF upload                  | OpenSSF Scorecard security posture                                                   |
| `marketplace-release-watch.yml`   | Hourly schedule (minute 17 UTC) and manual dispatch                          | Fail and alert                | Compare Marketplace versions with releases and verify each new package's attestation |

The validation jobs in `pr-validation.yml` feed the `pr-validation-success` aggregator, which is the required merge signal. The `gate-completeness-check` job verifies that every validation job appears in that gate's `needs:` list. Changed-file routing is driven by `scripts/ci/Select-ChangedWork.ps1` in the `change-range` job.

`osv-lockfile-gate` runs before every job that installs or restores dependencies.
It installs a checksum-verified OSV-Scanner from `scripts/security/tool-checksums.json`,
reads lockfiles only, and holds no credentials. `scripts/security/Test-OsvLockfileGate.ps1`
validates the JSON output structure and exit code, failing on any `MAL-` advisory
identifier, alias, or group ID as well as scanner errors, malformed documents, or
contradictory exit codes. Valid ordinary vulnerabilities pass and keep their existing
audit and VEX owners. Every installing or restoring job, including `eval-contracts`,
`skill-validation`, and the reusable `publisher-toolchain-digest` check, lists
`osv-lockfile-gate` in `needs`, enforced by
`scripts/tests/security/Test-MergeQueueWorkflowContract.Tests.ps1`. Both
`osv-lockfile-gate` and `publisher-toolchain-digest` are members of
`pr-validation-success`.

### Merge Queue Contract

`pr-validation.yml` owns both pull-request validation and the `merge_group`
`checks_requested` event for candidates targeting `main`. Reusable workflows do
not subscribe to merge-group events independently. The aggregate resolves one
immutable base and head pair, then passes that decision to every changed-file
selector.

Range mode validates the exact resolved commits. The resolver picks a base per
event and verifies it before use:

* Pull requests use the first parent of the checked-out test-merge commit after
  verifying that its second parent is the pull request head.
* Merge groups use the merge-group base and head commits.
* Manual dispatch uses the merge base of the checked-out commit and
  `origin/<default branch>`.

Every range requires a base that is an ancestor of the head and distinct from
it, a head equal to the checked-out commit, and a pair Git can diff. Any failed
check, or an event without a range rule, selects full mode with empty commit
IDs. A manual dispatch from the default-branch tip, or from a branch with no
commits ahead of it, therefore selects full mode rather than an empty range.

Every range-capable reusable workflow runs `actions/checkout` with no `ref`
or `repository`, so it checks out the trusted event commit (`github.sha`)
instead of a caller-supplied ref. Each job then fails before it runs
repository code unless `HEAD` equals the resolved head commit in range mode,
or `github.sha` in full mode.

Full mode runs each owning validation across its complete scope instead of
skipping it:

* ms.date freshness checks every markdown file but reports stale files as an
  advisory warning for the aggregate's changed-files caller, because staleness
  accrues with time rather than with the change. The weekly repository-wide run
  stays blocking.
* Gitleaks scans every commit reachable from the checked-out commit instead of
  every fetched ref, keeping its default history and diff filters and adding
  first-parent merge patches.

Gitleaks passes `--diff-merges=first-parent` in both modes, so content that
exists only in a merge commit, such as a conflict resolution, is scanned
against the merge's first parent.

`PR Validation Success` is the sole stable required status context for hosted
branch and queue policy. Do not require individual validation or matrix-job
contexts because those names and cardinalities can change. The aggregate gate
must continue to depend on every non-gate job, as enforced by
`npm run lint:pr-gate`.

Offline Vally `0.23.0` behavioral contract checks run via `evals.yml`
(`eval-contracts` in `pr-validation.yml`) with `contents: read` and zero model
credentials. Scheduled weekly live model evals run on `main` Mondays at `10:00 UTC`
after offline contracts pass (and can be paused by setting repository variable
`WEEKLY_LIVE_EVALS_ENABLED` to `false`), while the bounded funded pilot runs only
on maintainer `workflow_dispatch` from `main` (see `docs/contributing/evals-ci.md`
for contract coverage and the fork-PR credential boundary). Gitleaks scans the
resolved commit range in range mode.

Merge-group runs execute in the base-repository context, including for pull
requests that originated in a fork. Their jobs can reach `id-token: write` for
Codecov OIDC uploads and `security-events: write` for SARIF uploads. No
repository eval secrets are passed by `pr-validation.yml`. The merge-queue
contract test pins each job's write scopes and the workflow's secret references
so that a new grant fails until it is reviewed.

Pull requests and merge groups share a concurrency group per ref and cancel
superseded runs. Each manual dispatch run gets its own concurrency group, so
manual runs do not cancel each other.

Workflow compatibility must reach `main` before maintainers activate or change
the hosted ruleset. The confirmed initial hosted policy is intentionally
serial:

| Hosted setting           | Confirmed value         |
|--------------------------|-------------------------|
| Merge method             | Squash                  |
| Build concurrency        | `1`                     |
| Minimum merge group size | `1`                     |
| Maximum merge group size | `1`                     |
| Strict branch freshness  | Disabled                |
| Required status context  | `PR Validation Success` |

These values describe the activation target, not evidence that Merge Queue is
active. Before applying the hosted policy, administrators confirm that no
federated identity credential, in Azure, Entra ID, or elsewhere, trusts a
wildcard branch subject that matches `refs/heads/gh-readonly-queue/main/*`.
After the compatible workflow is on `main`, apply the hosted policy and
queue one pull request to prove that the merge-group run reports the stable
context and completes a squash merge.

release-stable.yml jobs: prepare-promotion, open-promotion-pr

release-stable-publish.yml jobs: resolve-merge, validate-trigger,
release-please, sync-release-pr

release-prerelease-prepare.yml jobs: prepare-promotion, open-promotion-pr

release-prerelease.yml jobs: resolve-merge, validate-trigger, release-please,
sync-release-pr

release-vsix-publish.yml jobs: validate-release, extension-provenance,
vex-attest, verify-provenance, sbom-diff, append-verification-notes,
publish-release, close-milestone, refresh-scorecard

### Release App Key Governance

Every job that mints a release GitHub App token reads `RELEASE_APP_PRIVATE_KEY`
from the `release-governance` environment, declared as
`environment: { name: release-governance, deployment: false }`. The
environment admits only `main`, `release/prerelease`, `release/stable`, and the
`v*` and `prerelease-v*` tags, so a workflow on any other ref, including a pull
request's `refs/pull/N/merge`, cannot read the key, and no deployment record is
created. The signer's `authorize` job uses the same environment and records one
deployment per signing.

For that reason `release-prerelease-prepare.yml`, `release-prerelease.yml`, and
`release-stable-publish.yml` start on the push a reviewed merge produces, not on
the pull request event. `release-prerelease.yml` and `release-stable-publish.yml`
first run a read-only `resolve-merge` job that finds the pull request the pushed
commit merged (`commits/{sha}/pulls`, matched on merge commit and base branch)
and passes its merged state, base, head branch, head repository, and head SHA to
the existing checks. A push that is not a pull request merge, such as creating
the branch, resolves to `merged=false` and releases nothing.

The repository holds no copy of the release key. `RELEASE_APP_PRIVATE_KEY` appears only in the `release-governance` environment secret list, and that environment permits only the reviewed branch and release-tag refs. Rotation remains a separately owned operation described in the [supply chain response runbook](../../docs/security/security-model.md#supply-chain-response-runbook).

### Marketplace Publishing Controls

`extension-marketplace-publish.yml` publishes from the `marketplace` environment. A live read confirms required reviewers and the `main`, `v*`, and `prerelease-v*` deployment refs, providing an approval gate and ref boundary. The intended independent-review configuration remains administrator-verified work: confirm full release-owner coverage, disable self-review, and enforce administrator bypass policy before treating those properties as enforced.

The `prepare-publisher` job installs the minimal locked publisher toolchain
(`scripts/extension/marketplace-publisher/`) with lifecycle scripts disabled
(`npm ci --ignore-scripts`). Before `azure/login`, the no-checkout `publish` job
verifies the extracted toolchain tree digest against
`scripts/extension/marketplace-publisher/toolchain.sha256` read from the resolved
protected `main` commit, confirms the installed `vsce` version, and authenticates
without requiring an Azure subscription (`allow-no-subscriptions: true`).

`publisher-toolchain-digest.yml` is a reusable read-only workflow invoked by `pr-validation.yml` after `osv-lockfile-gate`. It runs on full validation and on changes to the publisher toolchain, digest helper, runtime pin, or consuming workflows, and fails when the committed digest is stale.

`marketplace-release-watch.yml` runs hourly (minute 17 UTC) and on manual dispatch. Its read-only `verify-marketplace` job compares all listed Marketplace versions against published releases and attestations, then hands off a completed mismatch report to the separate `open-mismatch-issue` job (`issues: write`) when the run was not cancelled.

### Release Channel Contract

The reviewed branch ladder is `main` to `release/prerelease` to
`release/stable`. Each hop has two review boundaries: a promotion pull request
and a release-please managed pull request. Promotion preparation writes exact
release intent but creates no tag or release.

After release-please opens the managed pull request, `sync-release-pr`
synchronizes committed versions and removes the consumed `release-as`. Merging
the reviewed managed pull request runs release-please in tag-only mode.
Release-please is the sole tag writer and creates the exact immutable tag and
draft:

* PreRelease creates `prerelease-v<version>`.
* Stable creates `v<version>`.

The tag push starts `release-vsix-publish.yml`, the sole post-tag producer. It
validates the protected exact tag, source commit, channel, expected branch, and
committed release state. It then performs bounded exact draft discovery with 12
attempts separated by 10 seconds. A draft is packaged, attested, verified, and
published. A matching published release is verified without rebuilding.

Recovery is state-specific because forced tag creation precedes the draft
request. A matching draft or published release uses the original immutable
tag-push workflow. A tag with no release first requires release-please to
create the exact draft, followed by the original producer rerun if its bounded
discovery expired. A draft with no tag first requires release-please to
materialize the tag; its duplicate-release result may be red, but the new tag
event can independently consume the validated draft. Partial draft assets may
be restored only before publication. The producer has no default
`workflow_dispatch` recovery path, and no recovery moves, deletes, or recreates
a tag or converts a published release back to draft. Bounded discovery is a
fail-closed safety control, not a draft-visibility guarantee.

The Copilot CLI plugin has one registration, `microsoft/hve-core`, which tracks `main`. Release channels apply to the VSIX only; there are no release-channel plugin registrations.

Publication does not synchronize release metadata or changelog history back to `main`. An explicit marketplace refresh and plugin update are required for the `main` registration, which has no release gate or release attestation. Each push to `main` publishes an unattested dependency SBOM, described in [Continuous Main SBOM](../../docs/contributing/release-process.md#continuous-main-sbom). Release-channel VSIX assets remain release-gated, SBOM-covered, and attested.

Both release channels preserve one VSIX, its SPDX, Sigstore, and in-toto
sidecars, `dependencies.spdx.json`, provenance verification, and Azure OIDC
publication. Stable additionally preserves `hve-core.openvex.json`, its
attestations, verification notes, and a best-effort dependency diff when a
previous dependency SBOM is available.

The pinned `extension-provenance-signer.yml` signer has separate `authorize`,
`package`, and `attest` jobs. The `package` job runs with only `contents: read`,
installs the locked publisher toolchain with lifecycle scripts disabled, verifies
its toolchain digest, disables PowerShell module caching, packages the VSIX, and
verifies archive membership and committed source bytes with
`scripts/extension/Test-ExtensionArchiveMembership.ps1` bound to the event SHA
before SBOM generation. The privileged `attest` job receives the fixed-name VSIX
and dependency SBOM through digest-checked transfers and never installs or
packages. No job both packages and signs. Production `release-vsix-publish.yml`
keeps the immutable signer pin `a2f0596280bff57996c534091194cbc92e73a472` until a
reviewed follow-up pin rotation after an eligible signer commit lands on `main`.

Release verification is cryptographic first and semantic second. GitHub CLI
verification authenticates the exact subject digest, signer workflow and
revision, source ref and revision, and hosted-runner constraint. Fail-closed
policy then requires the exact subject and digest, SLSA provenance v1, GitHub
Actions `workflow/v1`, the `push` event, a GitHub-hosted runner, the expected
external parameters, one resolved source dependency, and the expected builder
identity.

`extension-marketplace-publish.yml` has four jobs: `validate-inputs`, `verify`,
`prepare-publisher`, and `publish`. Input validation resolves immutable release
and protected-main commits plus the committed publisher toolchain digest before
Marketplace environment activation. Verification downloads the one VSIX and checks
its lane-specific attestation. Publisher preparation builds the minimal locked
`vsce` toolchain from protected `main` with lifecycle scripts disabled. The
protected no-checkout publish job verifies the toolchain digest and `vsce`
version, re-verifies provenance, obtains subscription-free Azure OIDC, and
invokes `vsce` directly.

Tag governance is a mandatory activation prerequisite. Both rulesets are
active: `release-tags-creation-by-release-app` restricts tag creation, and
`release-tags-immutable` restricts updates, deletion, and force pushes. The
intended bypass policy is a creation bypass only for the Release App and no
bypass for the immutable ruleset, but the maintainer role cannot read the
hidden actor lists. `extension-provenance-signer.yml` checks the visible rules
before packaging, and a repository administrator verifies both hidden bypass
lists before each release. Marketplace environment reviewers and Azure OIDC
claim policy remain external controls.

This architecture does not establish SLSA Build Level 3. Future Stable and
PreRelease releases still require successful runtime evidence, active
governance evidence, platform assurance mapping, and qualified human review
before making that claim.

### Release Version Allocation

Ordinary version allocation is branch-owned and does not classify commits or
select an automatic patch, minor, or major release class. PreRelease reads its
current `release/prerelease` version and returns the same major, minor plus
two, and patch zero. Stable reads the promoted PreRelease version and returns
the promoted major, promoted minor plus one, and patch zero. Current Stable
state only rejects a candidate that does not advance it.

The ordinary sequence is `3.3.101` to `3.5.0` to `3.6.0`. The plugin manifest
and VSIX use the identical channel version. A major-line transition is an
explicit maintainer input: `target-major` on the `release-stable.yml` dispatch
promotes the selected PreRelease to `<target-major>.0.0`. PreRelease preparation also reads the current
`release/stable` version, so after a Stable major transition the next
PreRelease steps above it (`4.1.0` after `4.0.0`). The first Stable release
uses a one-time `bootstrap` dispatch of `release-stable.yml` that promotes
`main` directly while `release/stable` sits at its seed. A Stable patch or
hotfix still requires a separate explicit manifest and release-state decision.
Odd/even minor parity remains repository policy aligned with VS Code
Marketplace guidance and behavior, rather than a requirement of
`MAJOR.MINOR.PATCH` syntax.

Reviewed, release-gated VSIX assets from release branches and exact tags remain SBOM-covered, attested, and immutable. The Copilot CLI plugin registration instead sources current root `plugin.json` and canonical `.github` artifacts from `main` and has no published-release assurance.

Final publication in `release-vsix-publish.yml` mints a release GitHub App
token and atomically runs the channel-specific `gh release edit` command with
`--draft=false`. The resulting published event triggers the matching
Marketplace workflow. Main remains a ref-less development-tip channel and is
not updated by release completion. Release branches, immutable tags, and
published releases own release state and history.

Hosted branch, tag, release, asset, workflow, and installed-client checks are
authorized manual actions. Local validation does not execute or verify them.

## Backlog Grooming Sweep

`backlog-groom-orchestrator.yml` runs a dispatcher-managed sweep over one
immutable snapshot of the open issue inventory. An initiation captures the
ordered issue IDs, cursor order, capacity constants, source revision, and
content digest. Each nonempty run assesses one wave through at most two
read-only worker shards, invokes the PowerShell wave validator, and uploads one
immutable aggregate and checkpoint. An empty snapshot skips model workers and
still produces a validated empty aggregate. A successful nonterminal
checkpoint dispatches only the next wave. The terminal run authenticates the
snapshot, every checkpoint, each manifest, and every aggregate against GitHub
artifact and workflow-run metadata before reconstructing the complete snapshot
in capture order.

The AW assessment worker is repository-only at
`.github/agents/backlog-grooming.agent.md`. The worker owns the bounded JSON
response contract used by `backlog-groom.md`, including deferred-row fields,
while deterministic workflow code owns provenance, digests, and result
publication. Root scope intentionally excludes this worker from plugin,
extension, and generated reference distribution.

Interactive grooming does not dispatch the AW worker. Backlog Manager applies
`github-backlog-grooming.instructions.md` directly to ordinary issue inventory
and repository evidence, then returns a compact advisory issue index with
labeled per-issue details. Only an explicitly approved `Update` or `Comment`
handoff can proceed to GitHub Backlog Executor, and `Close` remains prohibited.

The reducer retains detailed JSON and Markdown for 30 days and writes the exact
terminal artifact identity to its job summary. It does not mutate the tracker.
Its final `dispatch-publisher` job, which holds only `actions: write`, starts
`backlog-groom-publisher.yml` on the default branch with the sweep run ID.
Continuation waves run at the pinned `backlog-grooming-sweep/<sweep-id>`
execution tag, so the final run may come from that tag. The publisher waits for
the run to complete and requires it to have succeeded. It then resolves the
terminal artifact, authenticates its producer and source revision, revalidates
the final aggregate, and compares the trusted tracker state before any
persistence.

Discovery skips runs from any other ref without failing. A tag-origin run must
name the final artifact's sweep, the tag must still pin the run's commit, and
the sweep's single retained snapshot must come from a default-branch
orchestrator run at that same commit. Every terminal run's source revision must
be contained in the current default branch.

Core publication revalidates the aggregate and updates or reopens the compact
bot-owned tracker without report-history or Pages permissions, wording, or
links. The snapshot records the trusted tracker's aggregate digest at capture
time. Publication is a compare-and-swap: an idempotent replay may use the same
final digest, otherwise the current tracker digest must equal the final
aggregate's predecessor digest. A stale or ambiguous aggregate fails before
tracker mutation.

Optional report publication is disabled unless the repository variable
`BACKLOG_GROOM_PUBLISH_GH_PAGES` equals the exact lowercase value `true`. When
enabled, a downstream non-blocking job stores escaped HTML, `aggregate.json`,
`history.json`, and `latest.json` on `backlog-grooming-reports`. A separate
job, holding only `actions: write`, dispatches `deploy-docs.yml` with the publisher
run ID. The deploy waits for that run to complete and revalidates its Pages
provenance. The existing Docusaurus deployment stages that history at
`/backlog-grooming/`, so production retains one GitHub Pages deployment.
History or deployment failures do not roll back the completed core tracker
publication.

The production orchestrator starts on schedule and also supports manual
initiation or recovery. Its `workflow_dispatch` inputs form a versioned
continuation protocol; operators leave the continuation fields at their
defaults when initiating a sweep. The coordinator passes only artifact
identities, digests, run identities, the sweep identity, and the next wave
number between runs. Candidate issue IDs remain inside retained artifacts.
Production executes
`scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomWaveValidator.ps1`
before checkpoint creation.

### Production inputs

Initial dispatch leaves every continuation identity empty and keeps
`wave-number` at `1`. Continuation inputs are an all-or-none internal tuple;
only `github-actions[bot]` may supply it. Partial tuples, human-supplied
continuation state, unknown protocol versions, and moved source refs fail before
worker execution.

| Orchestrator input       | Type     | Default                     | Valid value or range                            | Applies to   | Permission effect                       |
|--------------------------|----------|-----------------------------|-------------------------------------------------|--------------|-----------------------------------------|
| `protocol-version`       | `string` | `backlog-grooming-sweep/v1` | Exact supported version                         | Both         | None                                    |
| `source-ref`             | `string` | Empty                       | Empty initially; initiating fully qualified ref | Continuation | Binds concurrency and snapshot identity |
| `sweep-id`               | `string` | Empty                       | Empty initially; 64 lowercase hex characters    | Continuation | Binds artifact discovery                |
| `wave-number`            | `number` | `1`                         | `1` initially; `2..required_waves` afterward    | Both         | Controls one bounded wave               |
| `snapshot-run-id`        | `string` | Empty                       | Positive run ID from the accepted snapshot      | Continuation | Requires plan `actions: read`           |
| `snapshot-artifact-id`   | `string` | Empty                       | Positive immutable artifact ID                  | Continuation | Requires plan `actions: read`           |
| `snapshot-digest`        | `string` | Empty                       | 64 lowercase hex characters                     | Continuation | No added permission                     |
| `checkpoint-run-id`      | `string` | Empty                       | Positive predecessor run ID                     | Continuation | Requires plan `actions: read`           |
| `checkpoint-artifact-id` | `string` | Empty                       | Positive immutable artifact ID                  | Continuation | Requires plan `actions: read`           |
| `checkpoint-digest`      | `string` | Empty                       | 64 lowercase hex characters                     | Continuation | No added permission                     |

Publication takes one input, `sweep-run-id`, and derives the artifact, sweep,
and source identities only from that run after it completes. It refuses to run
from any ref other than the default branch, and it rejects a run that is not a
successful default-branch orchestrator run at the current default-branch commit.
If a publisher attempt fails while the exact final artifact remains retained,
rerun the failed jobs in that original publisher run, or start the publisher manually with
the same `sweep-run-id`. When the
artifact has expired or its source revision is no longer accepted, start a new
sweep instead of replaying publication from another ref.

A dispatch from `backlog-grooming-sweep/<sweep-id>` with continuation inputs
empty is recovery only. It resumes that sweep's retained snapshot, no-ops when
the sweep is already complete, and fails closed when the snapshot is missing,
expired, or invalid. It never captures a new snapshot.

### Permissions

| Job or workflow        | Permissions                                        | Responsibility                                               |
|------------------------|----------------------------------------------------|--------------------------------------------------------------|
| Plan                   | `actions: read`, `issues: read`                    | Capture or recover the snapshot and plan one wave            |
| Pin source             | `contents: write`                                  | Create or verify the execution tag before workers run        |
| Assess                 | `actions: write`, `contents: read`, `issues: read` | Run the bounded workers and upload shard evidence            |
| Validate and reduce    | `actions: read`                                    | Validate immutable artifacts and reconstruct results         |
| Checkpoint             | `actions: read`                                    | Persist one accepted checkpoint after exact wave validation  |
| Continue               | `actions: write`, `contents: read`                 | Verify the execution tag and dispatch one successor          |
| Dispatch publisher     | `actions: write`                                   | Start the default-branch publisher with this run's ID        |
| Core publisher         | `actions: read`, `issues: write`                   | Revalidate the aggregate and update the compact tracker      |
| Optional history       | `actions: read`, `contents: write`                 | Persist authenticated report history when explicitly enabled |
| Optional Pages request | `actions: write`, `contents: read`                 | Dispatch the existing docs deployment at the report head     |

No job combines `actions: write` with `issues: write`. Candidate issues are
read-only throughout assessment. The publisher is the only issue-write surface.
It runs only from the default branch, through the orchestrator's
`dispatch-publisher` job or a manual replay with a completed run's
`sweep-run-id`. It revalidates that run itself and publishes only an
authenticated terminal sweep; a run that is not the final wave is a no-op.

### Optional report publication rollout

Keep `BACKLOG_GROOM_PUBLISH_GH_PAGES` unset for the default tracker-only mode.
Before setting it to `true`, complete this checklist:

1. Enable GitHub Pages with GitHub Actions as its source.
2. Allow the default branch to deploy to the `github-pages` environment.
3. Confirm `deploy-docs.yml` succeeds for an ordinary documentation deployment.
4. Set `BACKLOG_GROOM_PUBLISH_GH_PAGES` to the exact lowercase value `true`.
5. Confirm the next terminal sweep publishes history, hands off a 40-character
  branch-head SHA, and requests the documentation deployment.

Rollback by unsetting the variable or changing it to any value other than
`true`. Tracker publication remains active. After an optional failure, inspect
the history or deployment job, correct the prerequisite, and rerun the failed
jobs in the original automatic publisher run while its authenticated artifacts
remain retained.

### Capacity and cost

The fixed wave capacity is:

```text
wave_capacity = shard_count * shard_width = 2 * 5 = 10 issues
required_waves = max(1, ceil(total_snapshot_count / wave_capacity))
planned_aic_per_wave = shard_count * per_worker_aic = 2 * 1,000 = 2,000
planned_sweep_aic = required_waves * planned_aic_per_wave
```

The workflow rejects capacity or AIC values that exceed safe integer
arithmetic. `max-parallel: 2` bounds concurrent model workers. gh-aw is pinned
at `v1.0.1`; its worker uses the Copilot engine, a 20-minute timeout, and at
most 1,000 AIC. The 2,000 planned AIC per nonempty wave is the sum of two
per-worker ceilings. gh-aw does not provide one shared runtime AIC pool across
the matrix. Planned AIC is a configuration ceiling, not measured use or a
currency estimate.

The worker artifact contract does not expose authoritative model usage. The
final aggregate and tracker report planned AIC only; they do not label a
synthetic zero as observed usage. Use provider billing telemetry for actual
consumption until measured usage is added to the signed shard envelope.

Artifacts needed to resume a sweep are retained for 30 days. The approximate
retention-limited inventory ceiling is:

```text
N_max ≈ retention_days * 24 * 60 / T_wave_minutes * wave_capacity
```

At an assumed 20 minutes per completed wave, 30-day retention and a capacity of
10 yield approximately 21,600 issues. Replace that assumption with measured
end-to-end wave time, including queue, worker, upload, and dispatch latency,
for operational planning. This is not a guaranteed limit. Throttling, failed
attempts, and artifact expiry reduce reachable inventory.

Actions minutes, artifact storage, API requests, and model usage all grow with
snapshot size. A nonempty wave creates one manifest, one or two shard results,
one aggregate, and one checkpoint. The sweep also creates one snapshot and one
terminal final artifact. Reruns add artifacts and billed runner time. Review
repository and account billing before approving a large snapshot.

### Platform limits

| Limit group         | Current bound and operational effect                                                                                                                           |
|---------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Matrix jobs         | GitHub permits 256 jobs per matrix; this workflow creates at most two worker jobs per wave                                                                     |
| Job duration        | A GitHub-hosted job may run for six hours; the model worker is further bounded to 20 minutes                                                                   |
| Workflow duration   | A workflow run may last 35 days, but this design starts one sequential run per wave                                                                            |
| Event rate          | GitHub limits workflow-triggering events to 1,500 per 10 seconds per repository                                                                                |
| Queued runs         | GitHub limits queued workflow runs to 500 per 10 seconds; account concurrency and larger-runner limits also apply                                              |
| Sweep concurrency   | One repository-wide concurrency group runs at a time with `cancel-in-progress: false`                                                                          |
| Primary REST rate   | `GITHUB_TOKEN` normally receives 1,000 requests per hour per repository; qualifying Enterprise Cloud resources may receive 15,000                              |
| Secondary REST rate | GitHub documents 100 concurrent requests and 900 REST points per minute, plus content-creation limits                                                          |
| Discovery metadata  | At most 500 snapshot and checkpoint candidates are authenticated by producer metadata per discovery pass                                                       |
| Discovery downloads | Only producer-authenticated snapshot and checkpoint candidates consume the shared 50-download budget per discovery pass                                        |
| Artifact retrieval  | Cross-run download requires an authenticated token and exact run ID; artifact ID, name, producer workflow, run, source SHA, schema, and digest are revalidated |
| Artifact retention  | Sweep-critical artifacts use 30-day retention; when enabled, accepted final reports persist on the report-history branch and Pages                             |
| Artifact storage    | Stored bytes count against repository or account quotas; artifact count grows per wave and with reruns                                                         |
| Dispatch inputs     | GitHub allows 25 top-level `workflow_dispatch` inputs and 65,535 characters; the orchestrator uses ten and the publisher uses one (`sweep-run-id`)             |
| Report size         | The tracker has a 65,000-character guard and excludes per-issue rows; enabled optional publication escapes detailed evidence for Pages                         |

See GitHub's [Actions limits](https://docs.github.com/en/actions/reference/limits),
[REST API rate limits](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api),
[workflow dispatch API](https://docs.github.com/en/rest/actions/workflows#create-a-workflow-dispatch-event),
and [artifact storage guidance](https://docs.github.com/en/actions/using-workflows/storing-workflow-data-as-artifacts)
for current platform and account-specific values. Any finite snapshot can be
partitioned without a fixed issue-count rejection, but completion still depends
on finite retention time, API capacity, runner availability, model capacity,
account concurrency, and billing limits.

### Failure and recovery

| Condition                                                                        | Detection                                                       | Tracker and cursor | Automatic behavior                                                | Operator recovery                                                                                | Reassessment                              |
|----------------------------------------------------------------------------------|-----------------------------------------------------------------|--------------------|-------------------------------------------------------------------|--------------------------------------------------------------------------------------------------|-------------------------------------------|
| Worker timeout, `noop`, no result call, or missing shard                         | Shared validator cannot find the exact result set               | Unchanged          | No aggregate, checkpoint, or successor                            | Start a trusted coordinator continuation; never use the rerun button                             | The failed wave may run again             |
| Malformed, stale, foreign, conflicting-provenance, or manifest-mismatched result | Shared schema, identity, digest, and coverage checks fail       | Unchanged          | Fails before checkpoint upload                                    | Correct the producer, then start a trusted coordinator continuation                              | The rejected wave may run again           |
| Aggregate or checkpoint upload fails                                             | Required upload step fails                                      | Unchanged          | No successor dispatch                                             | Resume through the trusted coordinator; duplicate detection prevents overlap                     | The unaccepted wave may run again         |
| Human rerun of a bot-authenticated continuation                                  | Worker caller gate rejects the changed `triggering_actor`       | Unchanged          | No trusted worker result is accepted                              | Start a trusted coordinator continuation; keep caller authentication                             | No issue is reassessed                    |
| Duplicate wave dispatch                                                          | One valid checkpoint already exists for the wave                | Unchanged          | Worker-free no-op                                                 | Resume from that accepted checkpoint                                                             | No accepted issue is reassessed           |
| Continuation API request fails                                                   | Dispatch step fails after checkpoint persistence                | Unchanged          | No successor starts                                               | Dispatch the coordinator from `backlog-grooming-sweep/<sweep-id>` with continuation inputs empty | Accepted waves are not reassessed         |
| Run stops after checkpoint and before dispatch                                   | Later initiation discovers a nonterminal contiguous chain       | Unchanged          | Active sweep resumes at the first missing wave                    | Dispatch the coordinator from the retained sweep tag                                             | Accepted waves are not reassessed         |
| Active sweep is found by a later initiation                                      | One valid nonterminal snapshot and chain are discovered         | Unchanged          | Coordinator resumes instead of capturing another snapshot         | Let the resumed wave continue                                                                    | Accepted waves are not reassessed         |
| Snapshot or checkpoint expires                                                   | Artifact metadata reports expiry or download fails              | Unchanged          | Resume and publication fail closed                                | Start a new snapshot after reviewing abandoned evidence                                          | A new snapshot reassesses eligible issues |
| Tag recovery finds no valid snapshot                                             | Tag dispatch finds no single valid retained snapshot            | Unchanged          | Fails before capture or worker execution                          | Start a new sweep from `main` after reviewing abandoned evidence                                 | A new snapshot reassesses eligible issues |
| Tag recovery targets a completed sweep                                           | Retained checkpoint chain is already complete                   | Unchanged          | Worker-free no-op                                                 | None; the original terminal run owns publication                                                 | No issue is reassessed                    |
| Publisher dispatch fails                                                         | The `dispatch-publisher` job fails after a successful reduce    | Unchanged          | No publisher run starts                                           | Start the publisher from the default branch with the terminal run's `sweep-run-id`               | No assessment rerun required              |
| API or concurrency throttling                                                    | GitHub rejects or delays metadata, download, or dispatch calls  | Unchanged          | Current job fails or remains queued; no partial tracker write     | Wait for limits to reset, then resume from the last accepted checkpoint                          | Only an unaccepted wave may repeat        |
| Multiple trusted trackers                                                        | Publisher re-resolves more than one trusted bot-owned marker    | Unchanged          | No issue write                                                    | Resolve tracker ambiguity manually, then rerun the failed publisher job                          | No assessment rerun required              |
| Final reducer fails                                                              | Chain, manifest, aggregate, or exact-set validation fails       | Unchanged          | No final accepted artifact or publication summary                 | Repair or rerun the first invalid or missing wave                                                | Only unaccepted work should repeat        |
| Terminal contract errors                                                         | Final aggregate contains one or more fixed candidate errors     | Already advanced   | Valid assessments and contract-error diagnostics publish together | Correct the producer or contract before the next scheduled sweep                                 | Normal cursor rotation reassesses issues  |
| Core publisher fails                                                             | Metadata, digest, compact report, or issue API validation fails | Unchanged          | Final artifacts remain retained; tracker is not advanced          | Correct the blocker, then rerun the failed job in the original publisher run                     | No assessment rerun required              |
| Optional history or Pages publication fails                                      | History write, SHA handoff, staging, or deployment fails        | Already advanced   | Core tracker remains published; optional job records failure      | Correct the prerequisite, then rerun the failed job in the original run                          | No assessment rerun required              |

### Monitoring and escalation

The final aggregate, retained final detail, shard results, checkpoint chain, job
summaries, compact tracker, and optional immutable report history form the audit
record. Workflow artifacts remain available for 30 days. The tracker retains
the latest compact state, contract-error count, and normalization count.
Optional history retains accepted reports, candidate-local contract errors, and
per-issue normalization codes beyond artifact expiry. Do not copy sensitive
issue details into monitoring notes.

The `@microsoft/edge-ai-core-dev` CODEOWNERS team owns review and escalation.
After each terminal sweep, a maintainer reviews the final aggregate and records
any overturned recommendation in the affected issue or pull request so the
decision remains linked to repository evidence.

| Measure              | Review threshold                                                                        | Required response                                                                                                                                                                     |
|----------------------|-----------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Contract errors      | Any value above zero                                                                    | Inspect the published candidate-local diagnostics. Publication continues with explicit candidate-local diagnostics. Correct the producer or contract before the next scheduled sweep. |
| Normalizations       | Any value above zero                                                                    | Review every normalized issue before using its recommendation. Escalate repeated normalization codes in two consecutive sweeps to the CODEOWNERS team.                                |
| Deferred rate        | At least 25% of the snapshot                                                            | Review deferral reasons before the next sweep. At 50% or more, suspend reliance on the report until repository access or evidence gaps are corrected.                                 |
| `Uncertain` rate     | At least 25% of assessed rows                                                           | Sample every `Uncertain` row and review evidence quality before maintainers act on adjacent dispositions.                                                                             |
| Disposition mix      | Any disposition changes by at least 20 percentage points from the prior accepted sweep  | Compare the two retained aggregates and investigate selection, evidence, or model changes before acting on the shift.                                                                 |
| Maintainer overturns | Two or more in one sweep, or the same evidence pattern overturned twice in three sweeps | Escalate the pattern to the CODEOWNERS team and update deterministic validation or worker guidance before the next scheduled sweep.                                                   |

Every disposition is advisory. A qualified human maintainer must review the
linked repository evidence before closing, relabeling, rewriting, or otherwise
changing a community issue. Contract errors publish only through the ordinary
authenticated aggregate path and never bypass provenance, exact-set, or digest
validation. Any alternate privileged recovery path requires a reviewed workflow
change with CODEOWNER approval; operators must not run publisher code from
another ref.

Start the publisher only for a completed sweep run, either through the sweep's
`dispatch-publisher` job or manually with that run's `sweep-run-id`, while its
authenticated artifact is retained. Expired or abandoned sweeps are replaced by a fresh snapshot.
GitHub removes ordinary artifacts according to the 30-day retention setting;
optional immutable history is removed only through a reviewed repository
maintenance change.

Residual risk remains because model assessments can be incomplete or
incorrect even when transport, identity, and provenance checks pass. Thresholds
detect shifts and evidence gaps but do not prove the advisory outcome. Human
review of community-facing decisions is the final control.

The production sweep starts on the first Monday of each month at 09:00 UTC. A
weekly Monday cron reaches the orchestrator, which exits as a calendar no-op
after the seventh day of the month so only the first Monday starts assessment.
Maintainers can also initiate or resume a sweep manually. The orchestrator's
`dispatch-publisher` job starts the publisher after each successful run, and
the publisher publishes only a terminal sweep. Maintainers can replay
publication manually with a completed run's `sweep-run-id`. The publisher
cannot start or continue a sweep.

## Reusable Workflows

### Validation Workflows

| Workflow                     | Tool                     | Purpose                              | Key Inputs                                                                                                                        | Artifacts                      |
|------------------------------|--------------------------|--------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------|--------------------------------|
| `spell-check.yml`            | cspell                   | Validate spelling across all files   | `soft-fail` (false)                                                                                                               | spell-check-results            |
| `markdown-lint.yml`          | markdownlint-cli         | Enforce markdown standards           | `soft-fail` (false)                                                                                                               | markdown-lint-results          |
| `table-format.yml`           | markdown-table-formatter | Verify table formatting (check-only) | `soft-fail` (false)                                                                                                               | table-format-results           |
| `typescript-check.yml`       | tsc (`npm run lint:ts`)  | Type-check TypeScript sources        | `soft-fail` (false)                                                                                                               | typescript-check-results       |
| `ps-script-analyzer.yml`     | PSScriptAnalyzer         | PowerShell static analysis           | `soft-fail` (false), `changed-files-only` (true)                                                                                  | psscriptanalyzer-results       |
| `frontmatter-validation.yml` | Custom PS script         | YAML frontmatter validation          | `soft-fail` (false), `changed-files-only` (true), `skip-footer-validation` (false), `warnings-as-errors` (true)                   | frontmatter-validation-results |
| `skill-validation.yml`       | Custom PS script         | Skill directory structure validation | `soft-fail` (false), `changed-files-only` (true)                                                                                  | skill-validation-results       |
| `link-lang-check.yml`        | Custom PS script         | Detect language-specific URLs        | `soft-fail` (false)                                                                                                               | link-lang-check-results        |
| `markdown-link-check.yml`    | markdown-link-check      | Validate internal and external links | `soft-fail` (false), `changed-files-only` (true, external links only), `external-links-as-warnings` (false), `throttle-limit` (8) | markdown-link-check-results    |

Parenthesized values are the defaults declared by each reusable workflow, not the values its callers pass. `pr-validation.yml` sets `soft-fail: false` and `external-links-as-warnings: true`, so internal failures block while external findings remain advisory. `weekly-validation.yml` sets `soft-fail: true` and `changed-files-only: false` for an advisory full-repository sweep.

All validation workflows use `permissions: contents: read`, publish PR annotations, and retain artifacts for 30 days.

Usage example:

```yaml
jobs:
  spell-check:
    uses: $/.github/workflows/spell-check.yml
    with:
      soft-fail: false
```

## Workflow Result Publishing Strategy

Each modular workflow implements comprehensive 4-channel result publishing:

1. PR Annotations: Warnings/errors appear on Files Changed tab
2. Artifacts: Raw output files retained for 30 days
3. SARIF Reports: Security tab integration (security workflows only)
4. Job Summaries: Rich markdown summaries in Actions tab

## Security Best Practices

All workflows in this repository follow security best practices:

### Dependency Pinning

* All GitHub Actions use full 40-character commit SHAs
* Comments include semantic version tags for human readability
* Example: `uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683 # v4.2.2`

### Minimal Permissions

* Workflows use minimal permissions by default (`contents: read`)
* Additional permissions granted only when required for specific jobs
* Example: `security-events: write` only for SARIF uploads

### Credential Protection

* `persist-credentials: false` used in checkouts to prevent credential leakage
* The reusable backlog worker receives only `COPILOT_GITHUB_TOKEN`,
  `GH_AW_GITHUB_MCP_SERVER_TOKEN`, and `GH_AW_GITHUB_TOKEN`; it does not inherit
  the caller's complete secret set
* No hardcoded tokens or credentials
* In `evals.yml`, `COPILOT_GITHUB_TOKEN` is bound only on `Run funded pilot` and `Run weekly live evals` (never at workflow or job level, never in offline contract checks, installs, dry runs, or artifact uploads)
* Jobs holding `id-token: write` or secrets do not restore `uv` or PowerShell module caches (`enable-cache: 'false'` or no cache step)

### Coverage Uploads

The five coverage-producing test jobs across `pytest-tests.yml`, `node-tests.yml`,
`docusaurus-tests.yml`, and `pester-tests.yml` (separate unit and integration
jobs) run with `contents: read` and no OIDC permission. Each job uploads its
coverage artifact and hands off to a dedicated upload job that holds
`id-token: write`. Those five isolated upload jobs check out with
`persist-credentials: false`, download the artifact, and invoke Codecov without
installing dependencies, restoring caches, or executing project code. Callers
(`pr-validation.yml` and `weekly-validation.yml`) grant `id-token: write` only on
workflow calls that include an upload job.

## Maintenance

### Updating SHA Pins

The repository includes PowerShell scripts in `scripts/security/` for SHA pinning maintenance:

* `Update-ActionSHAPinning.ps1` - Update GitHub Actions SHA pins
* `Update-DockerSHAPinning.ps1` - Update Docker image SHA pins
* `Update-ShellScriptSHAPinning.ps1` - Update shell script dependencies
* `Test-SHAStaleness.ps1` - Check for stale SHA pins
* `Test-DependencyPinning.ps1` - Validate dependency pinning compliance

### Dependabot Integration

Dependabot is configured to automatically create PRs for:

* GitHub Actions updates
* npm package updates
* Other dependency updates

Dependabot applies a seven-day version-update cooldown (`cooldown.default-days: 7`) across configured ecosystems. Security updates bypass the cooldown, and manual `uv lock --upgrade` runs are not age-gated so urgent fixes are never blocked.

The SHA staleness check workflow complements Dependabot by monitoring for stale pins between updates.

## Security Workflows

### Reusable Security Workflows

#### `codeql-analysis.yml`

Purpose: Performs comprehensive security analysis using GitHub CodeQL

Triggers: `schedule` (Sundays at 4 AM UTC), `workflow_call`

Features:

* Languages: `actions` (GitHub Actions workflows), `python` (Python scripts), and `javascript-typescript` (VS Code extension source)
* Generated slides: the `analyze-generated-slides` job scans the delivered `docs/slides/*.html` decks, including the inlined and bundler-patched reveal.js, with `.github/codeql/generated-slides.yml` under category `/language:javascript-typescript/generated-slides`. The authored-source categories keep ignoring those generated files, so third-party findings stay separate from the authored-source baseline
* Queries: security-extended and security-and-quality query suites
* Coverage: Detects SQL injection, XSS, command injection, path traversal, and 200+ other vulnerabilities
* Not analyzed: CodeQL does not analyze Markdown, generic YAML, PowerShell, shell, or PPTX content; markdownlint, the workflow validator, PSScriptAnalyzer, shellcheck, and the dependency and workflow security lints cover those formats
* Integration: Results appear in Security > Code Scanning tab
* Threshold gate: after each analysis uploads its SARIF, `scripts/security/Test-CodeQLSarifThreshold.ps1` fails the job on any result with `security-severity` of 4.0 or higher, or any error- or warning-level result from a rule without a security severity. Because the gate runs inside the job, it also blocks merge-queue groups, which ruleset code-scanning protection does not cover.
  A finding is excused only by a tracked entry in `security/code-scanning-exceptions.yml`; the alert stays open and the gate lists it.
  Alerts are never dismissed. See the [code-scanning alert lifecycle](../../docs/security/code-scanning-alert-lifecycle.md)
* Auto-build: Prepares compiled code where required for each language target; Actions analysis needs no compilation

Outputs: SARIF results uploaded to GitHub Security tab, job summary with analysis details and the threshold gate result

#### `dangerous-workflow-scan.yml`

Purpose: Combines a blocking workflow-injection gate with an advisory Poutine
supply-chain scan for GitHub Actions workflows.

Jobs:

* `dangerous-workflow-check`: Runs `Test-DangerousWorkflow.ps1` as the blocking homegrown gate and uploads SARIF under the `dangerous-workflow` category
* `poutine-scan`: Runs Poutine as an advisory scan by default and uploads SARIF under the `poutine` category

Rules enforced by the homegrown gate:

* `dangerous-workflow/template-injection`: attacker-controllable `github.event.*` and `github.head_ref` values interpolated into `run:` or `actions/github-script` bodies
* `dangerous-workflow/direct-input-interpolation`: caller-controlled `workflow_call` or `workflow_dispatch` inputs interpolated into the same bodies (control CQ-6). Inputs declared `type: boolean` are the only exception; an input whose declared type cannot be resolved is reported so the gate fails closed. Route every other input through a step-level `env:` mapping named `INPUT_<UPPER_SNAKE>` and read the native shell variable inside the block

Both rules scan `.github/workflows` and `.github/actions`. Composite action inputs have no `type` in the action metadata schema, so any action input reaching a `runs.steps[*].run` body is reported as `untyped` with no exception.

Inputs:

* `soft-fail` (boolean, default: false): Continue when the homegrown gate finds violations
* `poutine-soft-fail` (boolean, default: true): Keep Poutine findings advisory
* `upload-sarif` (boolean, default: true): Upload both scanners' SARIF results to the Security tab
* `upload-artifact` (boolean, default: true): Retain both scanners' result artifacts

Outputs:

* `violation-count`: Number of findings from the homegrown gate
* `is-compliant`: Whether the homegrown gate found no violations

`pr-validation.yml` calls this workflow as the blocking `dangerous-workflow-check`
required-check dependency. That call keeps the homegrown gate strict while explicitly
setting Poutine to advisory mode.

#### `dependency-review.yml`

Purpose: Reviews dependency changes in pull requests for known vulnerabilities

Triggers: `pull_request`, `workflow_call`

Features:

* Threshold: Fails on moderate or higher severity vulnerabilities
* PR Comments: Automatically comments on PRs with vulnerability summary
* Coverage: Checks npm packages against GitHub Advisory Database
* Integration: Works with Dependabot alerts and security advisories

Behavior: Blocks PRs introducing vulnerable dependencies (moderate+ severity)

#### `dependency-pinning-scan.yml`

Purpose: Validates dependency pinning across every rule type in `Test-DependencyPinning.ps1`. SARIF uses one rule per dependency type (`dependency-not-pinned/<type>`) and declares every scanned type, so a type-specific exception goes stale when its finding disappears.
The gate runs in every mode and fails on any unpinned dependency that no tracked exception in `security/code-scanning-exceptions.yml` excuses, or on a stale or malformed exception; `soft-fail` reports that result without failing the job.

Inputs:

* `threshold` (number, default: 100): Compliance percentage reported in `is-compliant`; it does not gate
* `dependency-types` (string, default: all nine types): Types to validate (`github-actions,npm,pip,workflow-npm-commands,shell-downloads,setup-action-versions,python-tool-runs,container-images,install-hints`)
* `soft-fail` (boolean, default: false): Report the gate result without failing the job
* `upload-sarif` (boolean, default: false): Upload to Security tab
* `upload-artifact` (boolean, default: true): Upload JSON results

Outputs:

* `compliance-score`: Percentage of dependencies properly pinned
* `unpinned-count`: Number of unpinned dependencies
* `is-compliant`: Boolean indicating threshold met
* `failing-count`: Unpinned dependencies that no tracked exception excuses
* `excepted-count`: Unpinned dependencies excused by a tracked exception
* `exception-error-count`: Stale, expired, mismatched, or malformed exception entries

#### SARIF-gated scans

Each of these reusable workflows runs one scanner to SARIF, uploads it to code scanning under its own category (skipped for fork pull requests, which never receive `security-events: write`), and then runs `Test-CodeQLSarifThreshold.ps1 -Threshold All`. Every finding fails unless a tracked exception excuses it, and a stale or malformed exception also fails. None takes inputs. `npm run validate:local` runs the first three through the same gate with `scripts/security/Invoke-ScannerGate.ps1`.

| Workflow                            | Scanner                                                                          | SARIF category             |
|-------------------------------------|----------------------------------------------------------------------------------|----------------------------|
| `workflow-validation-scan.yml`      | Workflow validator with GitHub's parser and the manifest-pinned ShellCheck       | `workflow-validation`      |
| `tool-version-consistency-scan.yml` | `Test-ToolVersionConsistency.ps1` against `scripts/security/tool-checksums.json` | `tool-version-consistency` |
| `zizmor-scan.yml`                   | Manifest-pinned zizmor, `pedantic` persona, `--no-ignores`                       | `zizmor`                   |
| `action-pin-provenance-scan.yml`    | `Test-ActionPinProvenance.ps1` against upstream tags and default branches        | `action-pin-provenance`    |

`zizmor-scan.yml` also runs on pushes to `main` that touch workflows, actions, `dependabot.yml`, the exception register, or the tool manifest, and weekly, so its alerts stay current on `main`. The other three run only from `pr-validation.yml` (pull requests, merge-queue groups, and manual runs), so `main` has no analysis for them; the weekly exception status reports their exceptions as not observed.

#### `action-version-consistency-scan.yml`

Purpose: Validates that every SHA-pinned GitHub Action reference carries an accurate version comment

Inputs:

* `soft-fail` (boolean, default: false): Continue on compliance violations
* `upload-sarif` (boolean, default: false): Upload SARIF results to the Security tab (skipped on fork pull requests and when no SARIF file was generated)
* `upload-artifact` (boolean, default: true): Upload JSON results

Outputs:

* `mismatch-count`: Number of version mismatches found
* `missing-comments`: Number of missing version comments found
* `is-compliant`: Whether repository meets compliance

Called by `pr-validation.yml` (blocking) and `weekly-security-maintenance.yml` (weekly and manual dispatch on `main`, with SARIF upload enabled).

#### `gitleaks-scan.yml`

Purpose: Scans git commit history for leaked secrets using the manifest-pinned Gitleaks binary (verified by SHA-256 digest in `${RUNNER_TEMP}` and configured via `.gitleaks.toml`)

Inputs:

* `change-mode` (string, default: `full`): Scan an exact verified commit range (`range`) or full reachable commit history (`full`)
* `base-sha` (string, default: empty): Immutable base commit used in range mode
* `head-sha` (string, default: empty): Immutable head commit used in range mode
* `soft-fail` (boolean, default: false): Continue on secret detection
* `upload-sarif` (boolean, default: false): Upload SARIF results to the Security tab (skipped on fork pull requests and when no SARIF file was generated)
* `upload-artifact` (boolean, default: true): Upload SARIF results as an artifact

Outputs:

* `leaks-found`: Whether Gitleaks detected any secrets

Called by `pr-validation.yml` (blocking, range mode) and `weekly-security-maintenance.yml` (weekly and manual dispatch on `main` in `full` mode, with SARIF upload enabled).

#### `sha-staleness-check.yml`

Purpose: Detects outdated GitHub Action SHA pins

Inputs:

* `max-age-days` (number, default: 30): Maximum age before stale

Outputs:

* `stale-count`: Number of stale SHA pins
* `has-stale`: Boolean indicating stale pins found

Severity Levels:

* Info: 0-30 days
* Low: 31-90 days
* Medium: 91-180 days
* High: 181-365 days
* Critical: >365 days

#### `scorecard.yml`

Purpose: Performs OpenSSF Scorecard analysis for security posture assessment

Triggers: `schedule` (Sundays at 3 AM UTC), `push` to main

Features:

* Analysis: Supply chain security, CI/CD best practices, code review practices
* Integration: Results published to OpenSSF Scorecard API and GitHub Security tab
* Badge: Live Scorecard badge available for README display
* Artifacts: SARIF results retained for 90 days

Outputs: SARIF results uploaded to GitHub Security tab, job summary with badge link

## Architecture Decisions

### CodeQL Execution Strategy

**Previous Behavior:** CodeQL previously ran as both a standalone workflow (on PR/push events) AND within orchestrator workflows, causing duplicate analyses on the same commits and wasting GitHub Actions minutes.

**Current Architecture:** CodeQL now runs through dedicated entrypoint workflows to prevent duplicate runs and ensure consistent security scanning:

* CodeQL PR validation: Runs via `pr-validation.yml` on all PR activity (open, push, reopen)
* Main branch: Runs via `security-scan.yml` on pushes to `main` and `develop`, which calls the reusable workflow `codeql-analysis.yml`
* Weekly scan: Standalone scheduled run every Sunday at 4 AM UTC for continuous security monitoring
* `release-stable.yml` does not run CodeQL

This architecture ensures:

* CodeQL does not run duplicate analyses on the same commit (previously executed both standalone and within orchestrators)
* Comprehensive security coverage across all code paths
* Clear ownership of when and why CodeQL executes
* Reduced GitHub Actions minutes consumption

Workflow Execution Matrix:

| Event                                | Workflows That Run                                       | CodeQL Included                                           |
|--------------------------------------|----------------------------------------------------------|-----------------------------------------------------------|
| Open PR to main/develop              | `pr-validation.yml`                                      | ✅ Yes                                                    |
| Push to PR branch                    | `pr-validation.yml`                                      | ✅ Yes                                                    |
| Merge to main                        | `release-prerelease-prepare.yml`, `security-scan.yml`    | ✅ Yes (via `security-scan.yml` -> `codeql-analysis.yml`) |
| Sunday 4AM UTC                       | `codeql-analysis.yml`, `weekly-security-maintenance.yml` | ✅ Yes (standalone)                                       |
| Feature branch push (no open PR)[^1] | None                                                     | ❌ No                                                     |

[^1]: Feature branches without an open PR are not validated. Open a PR to main or develop to trigger validation workflows.

## Adding New Workflows

To add a new workflow to the repository:

1. Create `{tool-name}.yml` following existing patterns
2. Implement 4-channel result publishing (annotations, artifacts, SARIF if security, summaries)
3. Use dependency pinning for all dependencies
4. Use minimal permissions
5. Add soft-fail input support
6. Update each applicable validation orchestrator to include the new job
7. Document in this README

## Using Reusable Workflows

### Basic Usage

Call a reusable workflow from another workflow using the `uses` keyword:

```yaml
jobs:
  security-scan:
    name: CodeQL Security Analysis
    uses: $/.github/workflows/codeql-analysis.yml
    permissions:
      contents: read
      security-events: write
      actions: read
```

### Passing Inputs

Provide inputs to reusable workflows using the `with` keyword:

```yaml
jobs:
  pinning-check:
    uses: $/.github/workflows/dependency-pinning-scan.yml
    with:
      threshold: 100
      dependency-types: 'github-actions,npm,pip,workflow-npm-commands,shell-downloads,setup-action-versions,python-tool-runs,container-images,install-hints'
      soft-fail: true
      upload-sarif: true
      upload-artifact: true
```

### Accessing Outputs

Access outputs from reusable workflows in downstream jobs:

```yaml
jobs:
  security-scan:
    uses: $/.github/workflows/dependency-pinning-scan.yml
    with:
      soft-fail: true

  summary:
    needs: security-scan
    runs-on: ubuntu-24.04
    steps:
      - name: Check compliance
        env:
          COMPLIANCE_SCORE: ${{ needs.security-scan.outputs.compliance-score }}
          UNPINNED_COUNT: ${{ needs.security-scan.outputs.unpinned-count }}
        run: |
          echo "Compliance: ${COMPLIANCE_SCORE}%"
          echo "Unpinned: ${UNPINNED_COUNT}"
```

## Common Patterns

### Workflow Structure

All workflows follow a consistent pattern:

```yaml
name: Workflow Name
on:
  pull_request:
    paths:
      - '**/*.ext'
  workflow_dispatch:

permissions:
  contents: read

jobs:
  validate:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@<sha>  # v4.2.2
        with:
          persist-credentials: false
      - name: Setup environment
        # Install dependencies
      - name: Run validation
        # Execute validation script
      - name: Upload artifacts
        if: always()
        uses: actions/upload-artifact@<sha>  # v4
```

### Artifact Handling

* Retention: 30 days for all artifacts
* Naming: `{workflow-name}-results`
* Contents: JSON results, markdown summaries, logs
* Condition: `if: always()` to upload even on failure

### GitHub Annotations

All workflows create annotations in the format:

```text
::error file={file},line={line}::{message}
::warning file={file},line={line}::{message}
```

These appear in:

* PR files changed view
* Workflow run summary
* Checks tab

### Step Summaries

Workflows generate markdown summaries displayed in the workflow run:

* Overall status (passed/failed)
* Statistics (files checked, issues found)
* Tables of violations with file paths
* Links to artifacts

## Local Testing

### Security Scripts

```powershell
# Dependency pinning validation
.\scripts\security\Test-DependencyPinning.ps1 -Path .github/workflows -Verbose

# SHA staleness check
.\scripts\security\Test-SHAStaleness.ps1 -MaxAge 30 -OutputFormat github

# Update stale SHA pins
.\scripts\security\Update-ActionSHAPinning.ps1 -Path .github/workflows -UpdateStale
```

### Validation Scripts

```powershell
# PowerShell analysis
.\scripts\linting\Invoke-PSScriptAnalyzer.ps1 -ChangedFilesOnly

# Frontmatter validation
.\scripts\linting\Validate-MarkdownFrontmatter.ps1 -ChangedFilesOnly

# Link validation
.\scripts\linting\Markdown-Link-Check.ps1

# Language path check
.\scripts\linting\Invoke-LinkLanguageCheck.ps1
```

```bash
# Markdown linting
npm run lint:md

# Spell checking
npm run spell-check

# Table formatting
npm run format:tables
```

## Best Practices

### When to Extract a Reusable Workflow

Extract workflow logic to a reusable workflow when:

* The logic is duplicated across multiple workflows (DRY principle)
* The workflow performs a focused, reusable task (single responsibility)
* The workflow needs to be tested or maintained independently
* The workflow could benefit other projects or teams

**Do NOT extract** when:

* The logic is highly specific to a single workflow
* The extraction would create more complexity than it solves
* The workflow is fewer than 20 lines and unlikely to be reused

### Input and Output Design

**Inputs:**

* Use descriptive names with clear documentation
* Provide sensible defaults for optional inputs
* Use appropriate types (`string`, `number`, `boolean`)
* Consider `required: false` with defaults over `required: true`

**Outputs:**

* Export key metrics and results for downstream jobs
* Use consistent naming conventions across workflows
* Include both raw values and computed flags (e.g., `count` and `has-items`)

Example:

```yaml
workflow_call:
  inputs:
    max-age-days:
      description: 'Maximum SHA age in days before considered stale'
      required: false
      type: number
      default: 30
  outputs:
    stale-count:
      description: 'Number of stale SHA pins found'
      value: ${{ jobs.check.outputs.stale-count }}
    has-stale:
      description: 'Whether any stale SHA pins were found'
      value: ${{ jobs.check.outputs.has-stale }}
```

### Permissions

* Set the workflow-level block to `contents: read` or `permissions: {}`; `Test-WorkflowPermissions.ps1` rejects any other workflow-level grant
* Declare each job's permissions on the job, and escalate only where necessary (e.g., `security-events: write` for SARIF upload)
* Use `permissions: {}` on a job that never uses `GITHUB_TOKEN`
* Never use `read-all` or `write-all`

Example:

```yaml
permissions:
  contents: read

jobs:
  scan:
    permissions:
      contents: read
      security-events: write  # Required for SARIF upload
```

### Security Considerations

* All actions MUST be pinned to SHA commits (not tags or branches)
* Include SHA comment showing the tag/version (e.g., `# v4.2.2`)
* Disable credential persistence when checking out code: `persist-credentials: false`

## Troubleshooting

### "Unable to find reusable workflow" error

This lint error appears in VS Code but workflows run correctly on GitHub. The editor cannot resolve local workflow files at edit time. Ignore this error if:

* The workflow file exists at the specified path
* The workflow has a `workflow_call` trigger
* The workflow runs successfully on GitHub

### Outputs not available in downstream jobs

Ensure outputs are defined at three levels:

1. Step outputs: `echo "key=value" >> $GITHUB_OUTPUT`
2. Job outputs: `outputs.key: ${{ steps.step-id.outputs.key }}`
3. Workflow outputs: `outputs.key: ${{ jobs.job-id.outputs.key }}`

### SARIF upload failures

SARIF uploads require:

* `security-events: write` permission (not granted to fork pull requests)
* A non-empty SARIF file generated by the scanner
* Valid SARIF format (JSON schema validation)

Guard `github/codeql-action/upload-sarif` with `hashFiles('<sarif-path>') != ''` and `(github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository)` so fork pull requests skip upload cleanly while genuine upload failures on `main` and same-repository pull requests remain visible.

### Workflow Fails But Local Test Passes

* Check environment differences (Node.js version, PowerShell version)
* Verify all dependencies are installed in workflow
* Review workflow logs for specific error messages

### Artifacts Not Uploading

* Ensure `if: always()` condition is present
* Verify artifact path exists before upload
* Check for file permission issues

### Annotations Not Appearing

* Verify annotation format: `::error file={file},line={line}::{message}`
* Ensure file paths are relative to repository root
* Check that workflow has write permissions

## Configuration Files

| File                                                                | Purpose                      | Used By                     |
|---------------------------------------------------------------------|------------------------------|-----------------------------|
| `scripts/linting/PSScriptAnalyzer.psd1`                             | PowerShell linting rules     | `ps-script-analyzer.yml`    |
| `.markdownlint.json`                                                | Markdown formatting rules    | `markdown-lint.yml`         |
| `scripts/linting/markdown-link-check.config.json`                   | Link checking configuration  | `markdown-link-check.yml`   |
| `.cspell.json`                                                      | Spell checking configuration | `spell-check.yml`           |
| `plugins/delivery/instructions/markdown.instructions.md`            | Markdown style guide         | All markdown workflows      |
| `plugins/delivery/skills/git-workflow/references/commit-message.md` | Commit message standards     | All workflows (informative) |

## Resources

* [GitHub Actions: Reusing workflows](https://docs.github.com/en/actions/using-workflows/reusing-workflows)
* [GitHub Actions: Workflow syntax](https://docs.github.com/en/actions/using-workflows/workflow-syntax-for-github-actions)
* [GitHub Actions: Security hardening](https://docs.github.com/en/actions/security-guides/security-hardening-for-github-actions)
* [SARIF specification](https://docs.oasis-open.org/sarif/sarif/v2.1.0/sarif-v2.1.0.html)
