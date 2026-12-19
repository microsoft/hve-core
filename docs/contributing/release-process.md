# Release Process

HVE Core promotes releases across a one-way reviewed branch ladder from `main` to `release/prerelease` to `release/stable`, producing SLSA-attested VS Code VSIX packages, SPDX SBOM attestations, and Stable-only OpenVEX evidence.

## Overview

This project uses a one-way reviewed branch ladder:
`main` to `release/prerelease` to `release/stable`. Each hop uses two pull
requests. A target-based promotion PR moves source changes into the release
branch and creates no tag. Its merge runs release-please in PR-only mode. The
later release-please managed PR owns version and changelog metadata. Its merge
creates `prerelease-v<version>` for PreRelease or `v<version>` for Stable.

`main` is not a release-please target and is not a release channel. The default
Copilot CLI plugin registration `microsoft/hve-core` tracks `main`, while
Copilot CLI (`1.0.124-3` and later) can also register
`microsoft/hve-core#<ref>` (`#release/stable`, `#release/prerelease`, or a
published tag such as `#v4.0.0`). Pin to a published release tag for a fixed,
reviewed plugin set; branch refs move. Copilot CLI installs content changes by
commit (verified with CLI `1.0.128`), so `copilot plugin marketplace update`
and `copilot plugin update` pick up new `main` content without a version
change. Check `.github/plugin/marketplace.json` on a release branch or tag
before switching, because older release refs predate the flat plugin layout
until promoted.

`main` carries the development line after the last Stable release,
`X.<Y+1>.0-dev` (for example `4.1.0-dev` after Stable `4.0.0`), in every file
`Set-RepositoryVersion.ps1` writes, and receives no changelog updates. It does
not track later PreRelease versions, and content pull requests never change
it. After each Stable `vX.Y.0` publishes, one pull request on `main` runs
`pwsh -File scripts/release/Set-RepositoryVersion.ps1 -Version X.<Y+1>.0-dev`;
the script verifies every file it writes. Promotion normalizes the `-dev`
version to the exact channel version.

A dependency snapshot from `main` cannot establish provenance for an installed
plugin, and a plugin installed from `main`, a release branch, or a tag carries
no release gate, published artifact SBOM, or release attestation. Release
branches, tags, and published GitHub releases own release state and history.
The Dependency Review workflow keeps the GitHub dependency graph current for
vulnerability and dependency review, which is continuous inventory rather than
published release evidence. Reviewed VSIX releases through exact
`prerelease-v<version>` or `v<version>` tags are the release-gated,
SBOM-covered, attested artifacts (with OpenVEX published for Stable only).

### Continuous Main SBOM

Every successful push to `main` generates an unattested SPDX JSON SBOM and
uploads it as `main-dependencies-<sha>` for 30 days. The archive contains
`main-dependencies-<sha>.spdx.json`. The workflow run summary provides the
authenticated direct download link and artifact digest.

Download the SBOM from a recent
[Dependency Review run on `main`](https://github.com/microsoft/hve-core/actions/workflows/dependency-review.yml?query=branch%3Amain).
For a specific commit, use:

```bash
gh run list --workflow dependency-review.yml --branch main --commit <sha> \
  --json databaseId,url
gh run download <run-id> --name main-dependencies-<sha>
```

The direct artifact URL requires GitHub access and expires with the artifact.
This SBOM is continuous inventory evidence, not an attested release SBOM.
Release workflows regenerate and attest their own dependency and VSIX SBOMs
from the immutable release tag.

Workflow ownership is explicit:

* `release-prerelease-prepare.yml` opens the reviewed `main` to
    `release/prerelease` promotion.
* `release-prerelease.yml` validates reviewed heads, synchronizes release
    preparation, and lets release-please create the PreRelease tag and draft.
* `release-stable.yml` opens the reviewed `release/prerelease` to
    `release/stable` promotion.
* `release-stable-publish.yml` validates reviewed heads, synchronizes release
    preparation, and lets release-please create the Stable tag and draft.
* `release-vsix-publish.yml` is the sole post-tag producer for both channels.

Every job that mints a release GitHub App token reads the app key from the
`release-governance` environment, which admits only `main`, `release/prerelease`,
`release/stable`, and the `v*` and `prerelease-v*` tags. The merge-driven
workflows therefore start on the push a reviewed merge produces rather than on
the pull request event, whose `refs/pull/N/merge` ref the environment rejects.

### Release Branch Gating

The `release-branches` ruleset protects `release/prerelease` and
`release/stable` against deletion and force pushes, and requires a pull
request with one approval, approval of the most recent push, and stale-review
dismissal. It deliberately does not require the `PR Validation Success` status
check. The release workflows are designed so that release-branch pull
requests carry only reviewed content:

* Promotion pull requests that the preparation workflows generate carry `main`
  content, and every change to `main` merged through a reviewed pull request
  that passed the required checks of its time. Since 2026-10-04 that is
  `PR Validation Success`, re-run in the merge queue. Both preparation
  workflows run `Merge-ReleasePromotion.ps1` and stop on any conflict outside
  the exact release-owned files (`CHANGELOG.md`, the channel
  release-please config and manifest, `package.json`, `package-lock.json`,
  `extension/templates/package.template.json`, `plugin.json`, and
  `.github/plugin/marketplace.json`) unless the conflict is in a focused plugin
  manifest (`plugins/<pkg>/plugin.json`) whose previous promotion copy
  differs from its own previous source strictly in its top-level `version`
  field and whose resulting membership or deletion is confirmed by the selected
  source's `.github/plugin/marketplace.json`. Any unrelated content conflict,
  unknown plugin owner, or moved head aborts the refresh. After version
  normalization and `Sync-PluginManifest.ps1 -Check`,
  `Assert-ReleasePromotionParity.ps1` verifies exact tree parity against the
  selected source outside those release-owned files and version-only focused
  manifests, and the workflow stages only those exact paths.
* Managed release pull requests that release-please opens carry release-please
  and version synchronization output.
* Every hop needs a human approval of the latest push, and auto-merge is never
  enabled.
* After each merge, `release-prerelease.yml` and `release-stable-publish.yml`
  revalidate the merged head identity and release intent before release-please
  can create a tag, and `release-vsix-publish.yml` proves the tag, source
  commit, channel branch, and committed release state (including both
  top-level `.version` and `packages[""].version` in `package-lock.json`)
  before packaging.

These properties describe workflow-generated pull requests rather than enforced
content rules. No ruleset restricts who can push to a
`release-promotion--*` or `release-please--*` head branch, merge-time
revalidation checks head identity and release intent rather than the merged
content, and the Stable promotion check accepts a head that is ahead of the
selected tag. Anyone with write access can add commits to a release head
branch, and the change can reach a tagged, signed release with only the
approval of someone other than the last pusher. Release-branch merges are not
gated by `PR Validation`.

`PR Validation` still runs on pull requests into both release branches.
Reviewing its result, and confirming that the pull request contains only the
expected promotion or release-please commits, is part of the review steps
below, functioning as a manual review step rather than an enforced gate.

## How Releases Work

```mermaid
flowchart TD
    accTitle: PreRelease and Stable Promotion Workflows
    accDescr: Each release channel uses a promotion pull request without a tag, followed by a managed release pull request that creates the channel tag before packaging and publication.
    subgraph PRE[PreRelease]
        P1[Review main to PreRelease promotion PR] -->|merge, no tag| P2[Review managed PreRelease PR]
        P2 -->|merge| P3[Release-please creates tag and draft]
        P3 -->|tag push| P4[Sole post-tag producer packages and attests]
        P4 --> P5[Publish prerelease with App token]
        P5 --> P6[Pre-Release Marketplace Publish]
    end
    subgraph STABLE[Stable]
        S1[Published PreRelease] --> S2[Review PreRelease to Stable promotion PR]
        S2 -->|merge, no tag| S3[Review managed Stable PR]
        S3 -->|merge| S4[Release-please creates tag and draft]
        S4 -->|tag push| S5[Sole post-tag producer packages and attests]
        S5 --> S6[Publish Stable release with App token]
        S6 --> S7[Stable Marketplace Publish]
    end
```

| Channel    | Promotion head                                                            | Managed head                                   | Promotion mode | Managed mode |
|------------|---------------------------------------------------------------------------|------------------------------------------------|----------------|--------------|
| PreRelease | `release-promotion--main--to--release-prerelease`                         | `release-please--branches--release/prerelease` | PR-only        | Tag-only     |
| Stable     | `release-promotion--release-prerelease--to--release-stable--<source-tag>` | `release-please--branches--release/stable`     | PR-only        | Tag-only     |

### PreRelease Flow

1. `Pre-Release Promotion Preparation` runs on each push to `main` (a merged
   PR), or through its input-free recovery dispatch.
2. It refreshes the target-based promotion head from `release/prerelease`,
   merges current `main`, restores channel-owned release state, writes the
   exact `release-as`, and opens a reviewed PR to `release/prerelease`.
3. Review `PR Validation Success`, the odd-minor intent, and the promoted tree.
   Merge the promotion PR. This merge creates no tag or GitHub release.
4. `Pre-Release Preparation` (`release-prerelease.yml`) runs release-please in PR-only mode with
   `release-please-prerelease-config.json` and
   `.release-please-prerelease-manifest.json`.
5. Review the managed PR. It carries the synchronized version fields,
   changelog, and manifest, and postprocessing removes the consumed `release-as`.
6. Merge the managed PR. Release-please creates the exact odd-minor
    `prerelease-v<version>` tag and draft at that merge commit.
7. The tag push starts `release-vsix-publish.yml`. It proves the protected
    exact tag, source commit, channel branch, and synchronized committed release
    state, then discovers the matching draft through at most 12 attempts
    separated by 10 seconds.
8. The producer packages one VSIX from the validated release SHA, attaches the
    VSIX SPDX, Sigstore, and in-toto sidecars plus `dependencies.spdx.json`, and
    verifies provenance against the immutable release identity.
9. A release GitHub App token publishes the prerelease with
   `gh release edit --prerelease --draft=false`. The event triggers
   `Pre-Release Marketplace Publish`.
10. Release publication does not update `main`. The release branch, immutable
    tag, and published GitHub release retain the channel release state and
    history.

### Stable Flow

1. A published PreRelease event runs `Stable Release Preparation`. A recovery
    dispatch must provide the published `prerelease-v<version>` tag. A
    dispatch may also set `target-major` to start a new major line, causing the
    promotion to propose `<target-major>.0.0`. The first Stable release
    uses the one-time bootstrap in
    [Starting the Release Channels](#starting-the-release-channels) instead.
2. The workflow derives a promotion head from the validated source tag,
    refreshes it from `release/stable`, validates the published source tag,
    version, and branch ancestry, and merges only that tag commit. It restores
    selected-source manifest and version content, projects Stable version
    fields, writes the exact `release-as`, and opens a reviewed PR. Newer
    `release/prerelease` commits and other selected tags are excluded.
3. Review `PR Validation Success`, the even-minor intent, and the promoted
    tree. Merge the promotion PR. This merge creates no tag or GitHub release.
4. `Stable Release Preparation` (`release-stable-publish.yml`) revalidates the tag-scoped merged head and current
    Stable intent in a read-only job, then runs release-please in PR-only mode
    and opens or updates the managed Stable PR.
5. Review the managed version, changelog, plugin manifest, and marketplace
    locator version. The future release tag does not exist yet by design.
    Postprocessing removes the consumed `release-as`.
6. Merge the managed PR. Release-please creates the exact even-minor
   `v<version>` tag and draft at that managed merge commit.
7. The tag push starts `release-vsix-publish.yml`. It proves the protected
   exact tag, source commit, channel branch, and synchronized committed release
   state, then performs the same bounded exact-draft discovery.
8. The producer packages one VSIX from the release tag and attaches its SPDX,
   Sigstore, and in-toto sidecars, `dependencies.spdx.json`, Stable OpenVEX,
    provenance, an optional best-effort dependency diff when a prior SBOM is
    available, and verification notes. The VSIX and VEX
   assurance are bound to the immutable release identity.
9. A release GitHub App token publishes the Stable release with
    `gh release edit --draft=false`. The event triggers
    `Stable Marketplace Publish`.

Published channels do not synchronize release metadata or changelog history to
`main`.

### Packaging and Verification Boundary

`extension-provenance-signer.yml` provides the signer path and separates
authorization, packaging, and attestation across dedicated jobs:

1. `authorize` runs in the `release-governance` environment, authenticates the
   Release App principal, confirms the exact draft release and channel branch
   containment, and validates the active tag rulesets.
2. `package` depends on `authorize` and holds only `contents: read`. It installs
   only the locked Marketplace publisher toolchain with lifecycle scripts disabled
   (`npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts`),
   verifies the extracted toolchain tree digest against
   `scripts/extension/marketplace-publisher/toolchain.sha256`, disables
   PowerShell module caching (`enable-cache: 'false'`), runs channel-neutral
   `Prepare-Extension.ps1`, builds one `.vsix` with `Package-Extension.ps1`
   (passing `-PreRelease` only for PreRelease) using the pinned `vsce`
   executable, and validates the archive in two passes with
   `Test-ExtensionArchiveMembership.ps1`. First, `Package-Extension.ps1` runs
   local archive membership verification during packaging before moving the
   `.vsix` into place. Second, `extension-provenance-signer.yml` resolves the
   packaged `.vsix` and runs release-mode SHA-bound
   `Test-ExtensionArchiveMembership.ps1` before SBOM generation, verifying a
   clean tracked checkout, committed blob bytes for the independently computed
   expected inventory, regenerated `package.json` and rendered README and
   changelog bytes, VSIX manifest XML, and `[Content_Types].xml`. The job then
   generates per-VSIX and dependency SPDX SBOMs and uploads a digest-manifested
   attestation input artifact.
3. `attest` depends on `authorize` and `package`, receives the fixed-name VSIX
   and dependency SBOM through digest-checked transfers, and writes build
   provenance and SBOM attestations without checking out source or installing
   dependencies. No job both packages and signs.

When running scripts locally, `Prepare-Extension.ps1` is channel-neutral and
`-DryRun` avoids writing `extension/package.json` or `extension/README.md`.
Only `Package-Extension.ps1` accepts `-PreRelease`, and `Package-Extension.ps1 -DryRun`
still stages tracked files into `extension/` to validate staging before cleaning
up the staged directories without invoking `vsce`.

`setup-ps-modules` gates its module cache by event, mirroring `setup-uv`. With
the default `enable-cache: auto`, it skips the cache on tag pushes and on
`release`, `workflow_run`, and `pull_request_target` events, restores without
saving on `merge_group`, and accepts `enable-cache: 'false'` to disable GitHub
Actions cache restore and save explicitly. `Install-PSModules.ps1` verifies
every pinned module copy against its lowercase SHA-256 content hash in
`scripts/security/ps-module-versions.json` before import, whether installed
fresh or restored locally.

`release-vsix-publish.yml` passes `enable-cache: 'false'` to `setup-ps-modules`
so release verification never restores or saves a module cache. Production
`release-vsix-publish.yml` pins the immutable signer
`c9690686c886f925e614c781f5b8d1d937fb934b` (tagged `snapshot-20261216-4`). A signer change takes
effect only after it lands on `main`, receives an annotated snapshot tag, and a
reviewed follow-up updates the pin across `release-vsix-publish.yml`,
`extension-marketplace-publish.yml`, `scripts/security/accepted-signers.json`
(retaining historical signers), extension tests, and verification guides.

Stable releases attach the maintainer-reviewed `security/vex/hve-core.openvex.json`
document alongside `dependencies.spdx.json` and attest OpenVEX via `vex-attest.yml`
against the immutable release identity. Before cutting a Stable release after catalog
reorganization, the VEX owner reconciles any `under_investigation` statements
citing moved or retired lockfile paths against the candidate dependency SBOM
while preserving historical `fixed` statements and following the OpenVEX
mutation contract. PreRelease channels carry SLSA provenance and SPDX SBOM
attestations without OpenVEX. Weekly and post-release sweeps in `vex-detect.yml` fail
closed on missing, empty, truncated, or malformed scanner output or VEX JSON
so invalid runs cannot report zero findings or close open triage issues.

The signer revision is pinned, and Dependabot ignores it. Update the caller in
`release-vsix-publish.yml`, the expected signer revisions in the release and
Marketplace publish workflows, the extension tests, and the `--signer-digest`
values in the SBOM verification guide together in one reviewed change.

Release verification is cryptographic first and semantic second. GitHub CLI
verification authenticates the exact subject digest, signer workflow and
revision, source ref and revision, and hosted-runner constraint. Fail-closed
policy then requires the exact subject and digest, SLSA provenance v1, GitHub
Actions `workflow/v1`, the `push` event, a GitHub-hosted runner, the expected
external parameters, one resolved source dependency, and the expected builder
identity. Missing, additional, or mismatched fields fail verification.

The published event starts a separate Marketplace workflow. That workflow
downloads and verifies only the VSIX from the matching published GitHub release
and does not rebuild the extension.

### Required Tag Governance

Tag governance is a mandatory activation prerequisite for post-tag production.
Both tag rulesets are active and target `refs/tags/v*` and
`refs/tags/prerelease-v*`. Their intended controls are:

* `release-tags-creation-by-release-app` restricts tag creation and grants a
    bypass only to the Release App.
* `release-tags-immutable` restricts updates, deletion, and force pushes with
    no bypass.

No release has run under these rulesets yet. The provenance signer checks
visible rules on both rulesets before packaging, but the maintainer role cannot
read `bypass_actors`, so API checks from non-administrators do not verify which
actors hold bypass permission. Before each release, a repository administrator
completes this audit:

1. Open **Settings → Rules → Rulesets** for `microsoft/hve-core`.
2. Confirm `release-tags-creation-by-release-app` is active and lists only the
    Release App as a bypass actor, with bypass mode **Always**.
3. Confirm `release-tags-immutable` is active and lists no bypass actors.
4. Stop the release if either check fails.

The `marketplace` environment must also allow the `prerelease-v*` and `v*`
tags, alongside `main`, as deployment refs. The Marketplace workflows run on the
release tag, so without these patterns automatic publication waits for the
[manual fallback](#manual-fallback).

> [!IMPORTANT]
> This release architecture does not establish SLSA Build Level 3. Future
> Stable and PreRelease releases still require successful runtime evidence,
> active governance evidence, platform assurance mapping, and qualified human
> review before making that claim.

## The Release PR

The release-please managed PR is not a deployment. Merging it is the reviewed
boundary that permits the channel's tag-only run. Both channel configs use
`draft: true`, `force-tag-creation: true`, and patch fallback. The managed PR
prepares channel version metadata and changelog changes on its release branch:

* Updated `package.json` and `package-lock.json` versions (both top-level
  `.version` and `packages[""].version`)
* Updated `extension/templates/package.template.json` version
* Updated root `plugin.json` and focused `plugins/*/plugin.json` versions
* Updated `.github/plugin/marketplace.json` metadata and plugin entry versions
* Updated channel manifest
* Updated `CHANGELOG.md`

The promoted code is already on the target release branch. The exact
promotion intent is consumed from the config and removed before the managed PR
merges, so tag-only publication does not depend on stale intent.

### Version Calculation

Promotion preparation determines the exact channel version before
release-please opens its managed PR:

| Channel    | Ordinary allocation input            | Exact result                                        |
|------------|--------------------------------------|-----------------------------------------------------|
| PreRelease | Current `release/prerelease` version | Same major, minor plus two, patch zero              |
| Stable     | Promoted PreRelease version          | Promoted major, promoted minor plus one, patch zero |

For example, after `4.0.0` the ordinary sequence is `4.1.0` to `4.3.0` to `4.4.0`.
PreRelease reads only `release/prerelease`. Stable derives its candidate from
the promoted PreRelease version, while the current Stable version only rejects a
candidate that does not advance it. The plugin manifest and VSIX use the
identical channel version.

> [!NOTE]
> Stable releases use an even minor version number (for example, `1.2.0`), and
> PreRelease releases use an odd minor version number (for example, `1.3.0`).
> This parity is repository policy aligned with VS Code Marketplace guidance
> and behavior. It is not a requirement of `MAJOR.MINOR.PATCH` syntax.

Ordinary release allocation has no commit classification and no automatic
patch, minor, or major release class. A Stable patch or hotfix requires a
separate explicit manifest and release-state decision.

### Major-Line Transitions

A new major line is an explicit maintainer input, never inferred from commits:

1. Publish the PreRelease to promote through the normal path, for example
    `prerelease-v4.5.0`.
2. Dispatch `Stable Release Preparation` with `prerelease-tag` set to that tag
    and `target-major` set to the new major, for example `5`. The promotion
    pull request proposes `5.0.0`. When the published event already opened a
    promotion for the ordinary candidate, the dispatch refreshes the same pull
    request. Confirm its `release-as` reads `5.0.0` before merging.
3. Merge the promotion and then the managed release pull request as usual.

PreRelease preparation reads the current `release/stable` version, so the next
PreRelease after a Stable `4.0.0` resolves to `4.1.0` without another input.

## For Contributors

Write commits using conventional commit format to support clear changelog
entries. Commit type does not select the release version.

```bash
# Feature changelog entry
git commit -m "feat: add new skill for code review"

# Fix changelog entry
git commit -m "fix: resolve parsing error in instruction files"

# Documentation changelog entry
git commit -m "docs: update installation guide"

# Breaking-change changelog entry
git commit -m "feat!: redesign configuration schema"
```

For more details, see the [commit message conventions in the `git-workflow` skill](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/git-workflow/references/commit-message.md).

## For Maintainers

The checks in this section are authorized manual operations against GitHub and
release clients. Local documentation validation does not execute or verify
them.

### Starting the Release Channels

The release branches are seeded by hand, each just before its first use, at
the `bootstrap-sha` in its channel configuration. The `release-branches`
ruleset blocks deleting or force-pushing either branch, so verify each commit
before pushing it and correct a wrong seed forward through a reviewed pull
request. The first Stable release comes from `main` directly. Complete these
steps in order and stop at the first failure:

1. Complete the tag ruleset audit and confirm the `marketplace` deployment refs
    in [Required Tag Governance](#required-tag-governance).
2. Create `release/stable` at the `bootstrap-sha` in `release-please-config.json`.
3. Dispatch `Stable Release Preparation` with `bootstrap` enabled, an empty
    `prerelease-tag`, and `target-major` when the release starts a new major.
    This one-time mode promotes the current `main` commit through the
    `release-promotion--main--to--release-stable--bootstrap` pull request. It
    runs only while `release/stable` sits at its seed and no `v<version>` tag
    exists, so it switches itself off once the first Stable release is tagged.
4. Confirm the promotion's `release-as`, merge it, and continue with the
    [Stable review steps](#reviewing-the-stable-release).
5. Once the Stable release is out, create `release/prerelease` at the
    `bootstrap-sha` in `release-please-prerelease-config.json` and run
    `Pre-Release Promotion Preparation`. The first PreRelease steps above the
    Stable line, for example `4.1.0` after `4.0.0`.

The first promotion from each seed takes the release configuration and plugin
catalog from the promoted source.

Merging a managed release pull request creates an immutable tag, and Marketplace
publication cannot be withdrawn. Use the recovery sections below rather than
moving or deleting a tag.

### Recovering the Post-Tag Producer

Bounded draft discovery is a fail-closed safety control, not a guarantee that
GitHub will create or expose the draft during the observation window. Before
recovery, classify the exact tag and release state and use only its matching
row:

1. Neither tag nor release: rerun the approved release-please path. No
    producer event exists yet.
2. Tag exists and release is absent: rerun release-please to create the exact
    draft. If the original producer exhausted discovery, rerun that original
    tag-push workflow afterward.
3. Draft exists and tag is absent: rerun release-please to materialize the tag.
    The pre-tag run may report a duplicate release, but the App-created tag can
    start the producer after it independently validates the existing draft.
4. Tag and matching draft exist:
    * If the tagged workflow definition is unchanged and the failure was
      transient, rerun the workflow created by the original immutable tag-push
      event.
    * If the tagged workflow or pinned signer is defective, do not keep rerunning
      it. Fix and review the source on `main`, create the annotated signer
      snapshot, and merge the matching pin-rotation PR first. Only after those
      steps, use the protected `main` recovery dispatch with the exact
      `release-tag` input.
5. Tag and published release exist: rerun the original tag workflow for
    asset-set and provenance verification only. Do not rebuild or change release
    state.
6. Draft contains partial assets: rerun the original tag workflow. It may
    replace or restore draft assets, but publication remains blocked until every
    required job and provenance check passes.

The normal producer remains a tag-push workflow. A source defect at that
immutable tag cannot be repaired by rerunning the failed run, because the run
continues to use the tagged workflow. The explicit recovery dispatch is
activated only with a reviewed signer snapshot and matching pin rotation.

Recovery uses a distinct provenance profile. The signer verifies:

* `workflow_dispatch` ran from protected `main`
* the requested tag is canonical and resolves to the supplied source commit
* the matching draft is authored by `hve-core-release-please[bot]`
* the channel contains the tag commit and the creation/immutability rulesets
  remain correct
* the attestation's signed predicate records the `main` workflow context, the
  `main` caller commit as its first resolved dependency, and the exact tag
  commit as its second

That recovery evidence is not an ordinary `push` provenance profile. Never
represent it as one or use it to claim SLSA Build Level 3.

Every verifier names the profile it expects instead of inferring it from the
attestation, and an attestation of the other profile fails:

| Profile    | Selected by                                                               | Certificate source identity                                     | Tag binding                                                                                                                          |
|------------|---------------------------------------------------------------------------|-----------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------|
| `push`     | The tag-push producer and every published-release Marketplace run         | The release tag ref and its commit                              | Certificate source                                                                                                                   |
| `recovery` | The producer's `main` recovery dispatch and a manual Marketplace dispatch | `refs/heads/main` and the recovery run's caller-supplied commit | The second signed resolved dependency must be the exact tag ref and commit. GitHub requires the first to be the `main` caller commit |

To recover, run **Release VSIX Publish** from `main` with the exact
`release-tag`. The run rebuilds, attests, verifies, and publishes the existing
App-authored draft without moving the tag.

Because a recovered release is signed from `main`, the automatic Marketplace
run that follows its publication fails closed. Publish it with a manual
Marketplace dispatch that selects `provenance-profile=recovery` and supplies
the recovery run's `main` commit (the dispatch run's head SHA) as
`recovery-caller-sha`.

Never move, delete, or recreate the tag. Never convert a published release back
to draft, create a replacement release identity, or treat a failed release-please
run as authority for post-tag work. Every producer attempt revalidates the
protected tag, source commit, channel branch, committed state, and exact
release target.

Stop without mutation if the ruleset aggregate is unclear, the state does not
match one row, release lookup is inaccessible or ambiguous, source or channel
identity differs, or required asset and provenance verification fails. Use an
approved disposable repository or canary namespace, not a production release
identity, when deliberate partial-state testing is required.

### Recovering from an Occupied Candidate

Promotion preparation stops before branch mutation when the calculated exact
channel release identity already exists. The calculation is
deterministic, so rerunning preparation without reconciling channel state
selects the same occupied version and fails again.

1. Inspect the tag, the GitHub release, its target commit, and available
    published release assets and provenance. Determine whether they belong to a completed HVE
    Core release or are unrelated, manual, or abandoned state.
2. Do not delete, move, or force-update the immutable tag. Do not republish a
    completed release to make branch metadata agree with it.
3. If the identities belong to a completed release, reconcile the channel
    branch manifest and synchronized release metadata with that released commit
    through a reviewed pull request. Continue with the next ordinary channel
    release instead of recreating the occupied version.
4. If the identities must remain reserved but do not represent a completed
    channel release, make an explicit reviewed release-state decision:
    * For PreRelease, advance the `release/prerelease` manifest and synchronized
      version metadata to the occupied odd-minor baseline. Then run the
      input-free **Pre-Release Promotion Preparation** workflow dispatch. It
      calculates the following odd-minor candidate from the reviewed baseline.
    * For Stable, publish the next valid odd-minor PreRelease through the normal reviewed path. Publication starts **Stable Release Preparation** automatically. Inspect that run's outcome, including any no-op notice. If the run did not start or failed, dispatch the workflow manually with the published `prerelease-v<version>` tag. A successful preparation calculates the following even-minor candidate from the selected source.

Record the provenance finding and reviewed state change with the release. An
authentication, transport, rate-limit, or ambiguous lookup failure is not an
occupied-candidate recovery case. Fix that failure and rerun the unchanged
preparation workflow.

### Reviewing the PreRelease

1. Review the target-based `main` to `release/prerelease` promotion PR and its
    `PR Validation Success` check.
2. Confirm the head is
    `release-promotion--main--to--release-prerelease`, the proposed version is
    odd-minor, and the source tree is the intended `main` state.
3. Merge the promotion and verify it creates no tag. Confirm the resulting
    `Pre-Release Preparation` (`release-prerelease.yml`) run opens the managed
    PR in PR-only mode.
4. Review the managed PR on `release/prerelease`, including synchronized
    versions, changelog, plugin manifest, and marketplace version parity.
5. Merge the managed PR and verify release-please creates the exact
   `prerelease-v<version>` tag and draft at that managed merge commit.
6. Verify the tag push starts `release-vsix-publish.yml` and passes protected
   tag, source, branch, committed-state, and exact-draft validation.
7. Verify packaging uses the release tag and attaches one VSIX, its SPDX,
    Sigstore, and in-toto sidecars, and `dependencies.spdx.json` for the same
    source SHA.
8. Verify App-token publication marks the GitHub release as a prerelease,
    and triggers `Pre-Release Marketplace Publish`.

### Reviewing the Stable Release

The promotion and managed release PR are separate review boundaries. When ready to release:

1. Review the `release/prerelease` to `release/stable` promotion PR and its
    `PR Validation Success` check. Auto-merge is intentionally disabled. For
    the first Stable release, review the `main` to `release/stable` bootstrap
    promotion PR instead.
2. Confirm the head is
    `release-promotion--release-prerelease--to--release-stable--<source-tag>`,
    the suffix matches the selected published PreRelease tag, the source commit
    has matching release provenance, and the proposed version is
    even-minor. A
    newer branch tip or another selected tag must not enter the promotion. A
    first-release head is `release-promotion--main--to--release-stable--bootstrap`,
    where you confirm `release/stable` was still at its `bootstrap-sha`, no `v<version>`
    tag existed, and the proposed version is the intended even-minor release.
3. Merge the promotion and verify it creates no tag. Confirm the resulting
    `Stable Release Preparation` (`release-stable-publish.yml`) run opens the
    managed PR in PR-only mode.
4. Review the managed PR on `release/stable`, including its changelog, version
    fields, plugin manifest, and marketplace version parity.
5. Merge the managed PR and verify release-please creates the exact tag and
    draft at that managed merge commit.
6. Verify the tag push starts `release-vsix-publish.yml` and passes protected
    tag, source, branch, committed-state, and exact-draft validation.
7. Verify the producer attaches one VSIX, its SPDX, Sigstore, and in-toto
    sidecars, `dependencies.spdx.json`, Stable OpenVEX, and provenance assets.
8. When a prior dependency SBOM is available, verify the best-effort Stable
    dependency diff. Always verify that the release notes retain the
    verification guidance.
9. Verify App-token publication triggers `Stable Marketplace Publish` for the
    same release tag.

### Release Cadence

Releases are on-demand. Merge the managed Stable release PR when:

* A meaningful set of changes has accumulated
* A critical fix needs immediate release
* A scheduled release milestone is reached

There is no requirement to release after every PR merge.

## Extension Publishing

VS Code extension publishing uses the channel Marketplace workflows. Both
channels are published by `release-vsix-publish.yml` with a release GitHub App
token, so each published event triggers its matching Marketplace workflow:

* [`release-marketplace-prerelease.yml`](https://github.com/microsoft/hve-core/blob/main/.github/workflows/release-marketplace-prerelease.yml)
* [`release-marketplace-stable.yml`](https://github.com/microsoft/hve-core/blob/main/.github/workflows/release-marketplace-stable.yml)

Both Marketplace workflows pass the validated exact release tag to the generic
publisher, which resolves the attesting workflow to the one constant both
channels sign from. The publisher downloads the release asset, verifies its
attestation against that signer, and publishes through Azure OIDC
authentication.

### Marketplace Approvals

The publish workflow uses the `marketplace` environment. Live reads confirm
required reviewers and the `main`, `v*`, and `prerelease-v*` deployment refs,
while independent-review controls remain administrator-verified governance work:

* Confirm the release-owner reviewer set is complete.
* Confirm self-review prevention is enabled.
* Confirm repository administrator bypass policy is enforced.

A repository administrator must apply and re-read those settings before
independent approval and admin bypass prevention are treated as enforced.

### Publish Identity and Toolchain

`extension-marketplace-publish.yml` authenticates to Azure without selecting a
subscription (`allow-no-subscriptions: true`), and both channel callers pass
only `AZURE_CLIENT_ID` and `AZURE_TENANT_ID`. Keep the legacy Azure Reader role
assignment and `AZURE_SUBSCRIPTION_ID` environment secret in place until an
approved subscription-free publish succeeds, then remove them after separate
owner verification.

`prepare-publisher` installs `scripts/extension/marketplace-publisher/` with
lifecycle scripts disabled (`npm ci --ignore-scripts`). Before `azure/login`,
the no-checkout `publish` job verifies the extracted toolchain tree digest
against `scripts/extension/marketplace-publisher/toolchain.sha256` read from the
resolved protected `main` commit and confirms the installed `vsce` version.
`toolchain.sha256` must exist on protected `main` before publishing with this
workflow. Pull requests that change the publisher lockfile, helper, runtime pin,
or consuming workflows fail the reusable `publisher-toolchain-digest` check in
`pr-validation.yml` until the digest is recomputed on Linux x64, as described in
the [validation guide](validation#dependency-audit-coverage).

### Release Key Governance

`RELEASE_APP_PRIVATE_KEY` exists only in the `release-governance` environment
secret list and never at repository level. Every job that mints a release App
token declares that environment. Key custody, rotation, and revocation of prior
keys remain separately owned administrator operations following the
[supply chain response runbook](../security/security-model#supply-chain-response-runbook).

### Marketplace Release Watch

`marketplace-release-watch.yml` runs hourly (minute 17 UTC) and on manual
dispatch. Its read-only `verify-marketplace` job compares every listed
Marketplace version of `ise-hve-essentials.hve-core` against published GitHub
releases and verifies each new package's attestation against
`scripts/security/accepted-signers.json`. Historical versions predating
attestations are pinned by SHA-256 and documented reason in
`scripts/security/marketplace-version-allowlist.json` after release-owner
reconciliation. On a completed mismatch (when not cancelled), the separate
`open-mismatch-issue` job (`issues: write`) opens or updates one neutral issue.
Keep manual simulated-version drills separate from active real alerts so a drill
never overwrites or closes a real incident issue. Escalate suspected real
compromises privately through
[SECURITY.md](https://github.com/microsoft/hve-core/blob/main/SECURITY.md).

### Manual Fallback

If an automated publish did not trigger or you need to republish, use the
matching channel workflow dispatch fallback:

1. Navigate to **Actions**, then select the matching PreRelease or Stable
    Marketplace workflow
2. Select **Run workflow**
3. Choose the workflow from its default branch
4. Optionally specify a version (an empty value auto-detects the latest
    published release for that channel)
5. Optionally enable dry-run mode to validate the version and catalog without
    publishing
6. Keep `provenance-profile` as `push` unless the release was rebuilt by the
    post-tag recovery dispatch, in which case select `recovery` and supply its
    `main` commit as `recovery-caller-sha`
7. Click **Run workflow**

### When to Publish

Publish the extension after merging a Release PR that includes extension-relevant changes:

* New skills, instructions, or custom agents
* Bug fixes affecting extension behavior
* Updated extension metadata or documentation

Documentation-only releases may not require an extension publish.

## Historical Release Identities

Because snapshot publication has stopped, tags and catalogs are supported only as historical records. Existing `hve-core-v<version>` and `plugins-v<version>` tags, releases, and catalogs are within that historical set. These tag names fall outside the `v*` and `prerelease-v*` tag rulesets, so no ruleset protects them. They are not active registration, publication, recovery, or compatibility namespaces. Current automation does not create, move, rewrite, delete, or migrate them.

## Version Quick Reference

| Action                                     | Result                                                            |
|--------------------------------------------|-------------------------------------------------------------------|
| Merge or dispatch PreRelease preparation   | Opens or refreshes the reviewed `main` to PreRelease promotion PR |
| Merge PreRelease promotion PR              | Opens the managed PreRelease PR without creating a tag            |
| Merge managed PreRelease PR                | Creates the draft tag and starts the odd-minor artifact pipeline  |
| Publish PreRelease with App token          | Starts PreRelease Marketplace publication                         |
| Publish PreRelease or dispatch Stable prep | Opens or refreshes the reviewed PreRelease to Stable promotion PR |
| Merge Stable promotion PR                  | Opens the managed Stable PR without creating a tag                |
| Merge managed Stable PR                    | Creates the draft tag and starts the even-minor artifact pipeline |
| Publish Stable with App token              | Starts Stable Marketplace publication                             |

## Extension Channels and Membership

The VS Code extension is published to Stable and PreRelease channels with identical component membership and different cadence, versioning, and source ownership.

### Extension Channels

| Channel    | Moving source        | Immutable source        | Component membership |
|------------|----------------------|-------------------------|----------------------|
| Stable     | `release/stable`     | `v<version>`            | Complete manifest    |
| PreRelease | `release/prerelease` | `prerelease-v<version>` | Complete manifest    |

### Membership Policy

Root `plugin.json` is identical in membership across Stable and PreRelease.
`npm run plugin:sync` derives it from tracked flat package directories under
`plugins/<pkg>/` (`base`, `delivery`, `planning`, and `trust-and-safety`,
excluding opt-in `plugins/experimentation/` and repo-maintainer-only `.github/`
assets). Hooks are not part of the manifest. Promotion and release validation
version root `plugin.json`, and each moving branch or exact tag resolves root
README and LICENSE from its selected snapshot. The VSIX packages
`extension/README.md` and `extension/LICENSE` from that immutable release source.

Channel selection changes version, source ownership, release assurance, and the VS Code Marketplace pre-release flag. It never filters components.

### Contributor Guidelines

| Guideline         | Action                                                                                                                                                                                        |
|-------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| New contributions | Place the artifact under `plugins/<pkg>/` and run `npm run plugin:sync`.                                                                                                                      |
| Validation        | Run `npm run plugin:validate` and applicable artifact, documentation, and extension checks.                                                                                                   |
| Deprecation       | Add migration guidance, then move the artifact under `.github/deprecated/` when it should leave both channels. See [Deprecated Artifacts](../architecture/ai-artifacts#deprecated-artifacts). |
| Removal           | Delete the retired artifact, sync the manifest with `npm run plugin:sync`, and document how to migrate in `CHANGELOG.md` and migration docs.                                                  |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
