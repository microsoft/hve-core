# Extension Packaging Guide

This folder contains the VS Code extension configuration for HVE Core.

## Structure

```plaintext
extension/
├── plugins/              # Tracked package sources staged temporarily
├── docs/templates/       # Explicit shared resources staged temporarily
├── package.json          # Generated hve-core extension manifest
├── templates/            # Package metadata and VSIX ignore templates
│   └── vsix.vscodeignore # Controls what gets packaged into the .vsix
├── README.md             # Extension marketplace description
├── LICENSE               # Copy of root LICENSE
├── CHANGELOG.md          # Copy of root CHANGELOG
└── PACKAGING.md          # This file
```

## Extension Configuration

### Extension Kind

The extension is configured with `"extensionKind": ["workspace", "ui"]` in `package.json` to support multiple execution contexts:

* In workspace mode, the extension runs in the workspace (remote) extension host and accesses its bundled files from the extension installation directory in the remote/workspace context (for example, the packaged `plugins/` directories).
* In UI mode, the extension runs in the UI extension host on the user's local machine and accesses the same bundled extension files from the local installation directory.

Access to files in the user's project workspace always uses the standard VS Code workspace APIs and is independent of the extension kind. Both modes use the same packaged extension assets and differ only in execution context (local UI versus remote/workspace). This bundling approach ensures GitHub Copilot can reliably access instruction files and scripts regardless of cross-platform path resolution issues (for example, Windows/WSL environments).

This is a declarative extension: it contributes configuration and file paths, and VS Code (together with the GitHub Copilot extension) resolves those paths based on the selected extension host and the extension installation location, without implementing a custom runtime fallback mechanism between workspace and bundled files.

## Prerequisites

Install project dependencies (includes the VS Code Extension Manager CLI):

```bash
npm ci
```

Packaging scripts invoke the repository-pinned `vsce` executable. They do not
download or install a fallback version.
On Windows, packaging selects npm's `vsce.cmd` shim, while other platforms use the
`vsce` launcher. Non-signing package checks can use the locked dependencies with
lifecycle scripts disabled. Signing and protected Marketplace preparation have
separate prerequisites and are not part of local packaging validation.

Install the PowerShell-Yaml module (required for `Prepare-Extension.ps1`):

```powershell
Install-Module -Name PowerShell-Yaml -RequiredVersion 0.4.7 -Scope CurrentUser
```

## Automated CI/CD Workflows

The extension is automatically packaged and published through GitHub Actions:

| Workflow                                               | Trigger                                   | Purpose                                                 |
|--------------------------------------------------------|-------------------------------------------|---------------------------------------------------------|
| `.github/workflows/release-prerelease-prepare.yml`     | Push to `main` (merged PR), dispatch      | Opens the reviewed `main` to PreRelease promotion       |
| `.github/workflows/release-prerelease.yml`             | Push to `release/prerelease` (merged PR)  | Prepares metadata or creates the exact tag and draft    |
| `.github/workflows/release-stable.yml`                 | Published PreRelease, dispatch            | Opens the reviewed PreRelease to Stable promotion       |
| `.github/workflows/release-stable-publish.yml`         | Push to `release/stable` (merged PR)      | Prepares metadata or creates the exact tag and draft    |
| `.github/workflows/release-vsix-publish.yml`           | Push of `v*` or `prerelease-v*`, recovery | Produces and publishes the release assets from the tag  |
| `.github/workflows/extension-provenance-signer.yml`    | Reusable workflow                         | Packages, transfers, and attests the VSIX in split jobs |
| `.github/workflows/release-marketplace-stable.yml`     | Published Stable release, dispatch        | Publishes the release VSIX to VS Code Marketplace       |
| `.github/workflows/release-marketplace-prerelease.yml` | Published PreRelease, dispatch            | Publishes the release VSIX to VS Code Marketplace       |

`release-prerelease-prepare.yml` opens the reviewed, target-based `main` to
`release/prerelease` promotion. Its merge creates no tag and runs
`release-prerelease.yml` in PR-only mode. Release-please owns the later managed
PR. Merging that exact managed head selects tag-only mode. Release-please
creates the exact odd-minor tag and draft release at its merge commit.

The resulting tag push starts `release-vsix-publish.yml`, the sole post-tag
producer. It validates the protected exact tag, source commit, channel branch,
and committed release state, then discovers the exact draft through at most 12
attempts separated by 10 seconds. It packages one VSIX from the immutable tag,
attaches SPDX, Sigstore, and in-toto sidecars plus
`dependencies.spdx.json`, verifies provenance, and publishes the prerelease
with a release GitHub App token. That published event triggers PreRelease
Marketplace publication. Release branches, tags, and published GitHub releases
retain release state and history, and publication does not update `main`.

`release-stable.yml` starts from the published PreRelease event or a recovery
dispatch and opens the reviewed `release/prerelease` to `release/stable`
promotion. Its merge creates no tag and runs `release-stable-publish.yml` in
PR-only mode. Merging the later managed Stable PR lets release-please create the
exact even-minor tag and draft at its merge commit. The tag push starts the same
post-tag producer, which performs the shared validation, packaging, attestation,
and publication path. Stable additionally attaches OpenVEX from `vex-attest.yml`,
dependency-diff, and verification-note behavior. The published event triggers
Stable Marketplace publication.

If a tag-triggered run fails, classify the tag and release state first. A
matching draft or published release with a transient failure can rerun the
original immutable tag-push workflow. A tag-only state first requires
release-please to create the exact draft, while a draft-only state first
requires release-please to materialize the tag. If the tagged workflow or pinned
signer is defective, fix and re-pin the signer on `main` and then use the
protected `main` `workflow_dispatch` recovery path on `release-vsix-publish.yml`
with `release-tag` to rebuild the existing App-authored draft under the
`recovery` provenance profile (see
[Recovering the Post-Tag Producer](../docs/contributing/release-process.md#recovering-the-post-tag-producer)).
Partial assets may be restored while the release remains draft, and publication
waits for the complete dependency graph and provenance verification. Published
recovery verifies exact assets and provenance without rebuilding. Never move,
delete, or recreate a release tag, create a replacement release identity, or
convert a published release back to draft. Bounded discovery fails closed and
does not guarantee draft visibility.

Release VSIX assets built from release branches and exact tags are reviewed,
immutable, release-gated, SBOM-covered, and attested (with Stable-only OpenVEX).
The default Copilot CLI plugin registration `microsoft/hve-core` tracks `main`,
and Copilot CLI (`1.0.124-3` and later) can also register
`microsoft/hve-core#<ref>` (`#release/stable`, `#release/prerelease`, or a
published tag). Older release branches and tags predate the flat `plugins/`
layout until promoted. A plugin installed from `main`, a release branch, or a
tag carries no release gate or release attestation, and a dependency snapshot
from `main` cannot establish provenance for an installed plugin. Each push to
`main` publishes an unattested dependency SBOM, described in
[Continuous Main SBOM](../docs/contributing/release-process.md#continuous-main-sbom).

Tag governance is a mandatory activation prerequisite for this pipeline. Both
rulesets (`release-tags-creation-by-release-app` and `release-tags-immutable`)
are active, and a repository administrator audits their bypass actor lists
before each release (see
[Required Tag Governance](../docs/contributing/release-process.md#required-tag-governance)).

For ordinary promotions, PreRelease reads `release/prerelease` and returns the
same major, minor plus two, and patch zero. Stable reads the promoted
PreRelease version and returns its major, its minor plus one, and patch zero.
Current Stable state only rejects a non-advancing candidate. Neither channel
classifies commits or automatically selects a patch, minor, or major release
class. The plugin manifest and VSIX use the identical channel version. A
major-line transition or Stable patch or hotfix needs a separate explicit
manifest and release-state decision.

## Packaging Pipeline Overview

Extension packaging runs **Prepare** to map root `plugin.json` (`plugins/<pkg>/`
entries) into VS Code contributions, then **Package** to stage tracked files,
run the pinned `vsce`, and clean up.

```mermaid
flowchart LR
    accTitle: Extension Prepare and Package Pipeline
    accDescr: Prepare-Extension reads root plugin.json to map components and write extension package.json and README.md, then Package-Extension stages tracked files, invokes vsce, and cleans up temporary files.
    subgraph Prepare["Step 1: Prepare-Extension.ps1"]
        P1[Load root plugin.json] --> P2[Map plugins/ component kinds]
        P2 --> P3[Write extension/package.json]
        P3 --> P4[Write extension/README.md]
    end

    subgraph Package["Step 2: Package-Extension.ps1"]
        K1[Resolve Version] --> K2["Stage Tracked plugins/ Files<br/>to extension/"]
        K2 --> K3[vsce package]
        K3 --> K4[Cleanup & Restore]
    end

    Prepare --> Package --> VSIX[".vsix"]
```

### Manifest Projection

`scripts/extension/Prepare-Extension.ps1` reads root `plugin.json` as the sole
component authority and projects each repository-relative `plugins/<pkg>/...`
entry (`agents`, `commands`, `rules`, `skills`) into VS Code contribution points
(`chatAgents`, `chatPromptFiles`, `chatInstructions`, `chatSkills`). Canvas
`extensions`, opt-in `plugins/experimentation/`, and repository-only `.github/`
files are excluded, and hooks are omitted because VS Code has no declarative
hook contribution point. Root `README.md` and `LICENSE` serve plugin metadata,
while the VSIX retains `extension/README.md` (fed from the opening section of
`docs/plugins/hve-core.md`) and `extension/LICENSE`.

```mermaid
flowchart TB
    accTitle: Root Plugin Manifest to VS Code Contributions Projection
    accDescr: Root plugin.json entries for agents, commands, rules, and skills under plugins packages map directly into VS Code chatAgents, chatPromptFiles, chatInstructions, and chatSkills contributions.
    MANIFEST["Root Plugin Manifest<br/>plugin.json (plugins/&lt;pkg&gt;/...)"] --> AG[agents]
    MANIFEST --> PR["commands (empty)"]
    MANIFEST --> IN[rules]
    MANIFEST --> SK[skills]
    AG --> FINAL[Canonical Source Set]
    PR --> FINAL
    IN --> FINAL
    SK --> FINAL
    FINAL --> UPD["Write VS Code Contributions<br/>chatAgents · chatPromptFiles<br/>chatInstructions · chatSkills"]
```

## Packaging the Extension

### Using the Automated Scripts (Recommended)

#### Step 1: Prepare the Extension

First, prepare the extension manifest from the plugin manifest:

```bash
# Discover components and update package.json
pwsh ./scripts/extension/Prepare-Extension.ps1

# Or use npm script
npm run extension:prepare

# Channel-neutral alias of extension:prepare
npm run extension:prepare:prerelease
```

The preparation script automatically:

* Reads identity, description, and membership from root `plugin.json`
* Maps canonical source paths to VS Code contribution kinds
* Refreshes the HVE Core extension manifest and README
* Writes HVE Core's VS Code contribution paths
* Uses the existing template version without modifying its source

When invoked via the npm scripts (`extension:prepare` and `extension:prepare:prerelease`), a postprocess step also runs after preparation, auto-fixing markdown formatting in `extension/**/*.md`:

* `markdownlint-cli2 --fix`
* `markdown-table-formatter`

Running `pwsh ./scripts/extension/Prepare-Extension.ps1` directly skips this postprocess step.

#### Step 2: Package the Extension

Then package the extension:

```bash
# Package using version from package.json (Stable channel)
pwsh ./scripts/extension/Package-Extension.ps1

# Or use npm script
npm run extension:package

# Package for PreRelease channel
pwsh ./scripts/extension/Package-Extension.ps1 -PreRelease

# Or use npm script
npm run extension:package:prerelease

# Package with specific version
pwsh ./scripts/extension/Package-Extension.ps1 -Version "1.0.3"

# Package with dev patch number (e.g., 1.0.2-dev.123)
pwsh ./scripts/extension/Package-Extension.ps1 -DevPatchNumber "123"

# Package with version and dev patch number
pwsh ./scripts/extension/Package-Extension.ps1 -Version "1.1.0" -DevPatchNumber "456"
```

The packaging script automatically:

* Uses version from `package.json` (or specified version)
* Optionally appends dev patch number for pre-release builds
* Stages only git-tracked files beneath prepared contribution paths
* Adds the explicit shared resources required by the package
* Packages the extension using `vsce`
* Cleans up temporary files and restores all modified files

```mermaid
flowchart TB
    accTitle: Package-Extension Staging and Cleanup Flow
    accDescr: Package-Extension resolves version metadata, stages git-tracked plugins contribution files and shared templates, validates every contribution path, packages the VSIX with vsce, and restores temporary files afterward.
    PKG["package.json"] -->|"Read & validate"| VER[Resolve Version]
    VER --> TMPVER{"Version<br/>changed?"}
    TMPVER -->|Yes| WRITE["Temporarily update<br/>package.json version"]
    TMPVER -->|No| PREP
    WRITE --> PREP[Prepare Extension Directory]

    PREP --> STAGE["Stage git-tracked plugins/ contribution files<br/>+ explicit shared resources"]
    STAGE --> CHECK[Validate Every Contribution Path]
    CHECK --> RDM[Use Prepared README]
    RDM --> VSCE

    VSCE["vsce package --no-dependencies"] --> VSIX[".vsix output"]

    VSIX --> CLEAN["Finally: Cleanup"]
    CLEAN --> R1["Restore package.json.bak"]
    CLEAN --> R2[Restore README.md]
    CLEAN --> R3[Remove Staged Resources]
    CLEAN --> R4["Restore original version"]
```

## Publishing the Extension

Production channel publication is workflow-owned. Do not bypass the release
asset, attestation verification, or Azure OIDC path with a PAT-based direct
publish.

| Channel    | Release asset selector  | Attestation signer                | Marketplace mode                  |
|------------|-------------------------|-----------------------------------|-----------------------------------|
| PreRelease | `prerelease-v<version>` | `extension-provenance-signer.yml` | `vsce --pre-release` through OIDC |
| Stable     | `v<version>`            | `extension-provenance-signer.yml` | Stable publication through OIDC   |

The generic publisher receives the exact channel tag, downloads the one matching
VSIX release asset, verifies its provenance against `extension-provenance-signer.yml`
at the pinned signer revision (`c9690686c886f925e614c781f5b8d1d937fb934b`, tagged
`snapshot-20261216-4`), and publishes it with `--azure-credential`.

Release verification first authenticates the attestation cryptographically,
then applies fail-closed semantic policy. The policy checks the exact subject
name and digest, signer workflow and signer revision, source ref and revision,
SLSA provenance v1, GitHub Actions `workflow/v1`, the `push` event (or `recovery`
when explicitly dispatched for a recovered release), a GitHub-hosted runner, the
complete external-parameter shape, the resolved dependency, and builder identity.

This architecture does not establish SLSA Build Level 3. Future Stable and
PreRelease releases still need successful runtime evidence, active tag
governance evidence, platform assurance mapping, and qualified human review
before making that claim.

## What Gets Included

The prepared manifest and tracked staging allowlist control what gets packaged,
and `Package-Extension.ps1` passes `templates/vsix.vscodeignore` to `vsce`.
The archive can include:

* Subagent definitions, instruction files, and complete skill directories declared by root `plugin.json` at their tracked paths under `plugins/<pkg>/` (excluding co-located `tests/` directories and opt-in `plugins/experimentation/`)
* Declared prompt templates (the current manifest has none)
* Explicit shared resources such as `docs/templates/**`
* `package.json`: Extension manifest
* `README.md`: Extension description
* `LICENSE`: License file
* `CHANGELOG.md`: Version history

## Testing Locally

Install the packaged extension locally:

```bash
code --install-extension hve-core-*.vsix
```

## Version Management

### How Versions Are Managed

The Stable channel manifest is `.release-please-manifest.json` on
`release/stable`. The PreRelease channel manifest is
`.release-please-prerelease-manifest.json` on `release/prerelease`.
Promotion preparation writes an exact `release-as` for the intended even-minor
or odd-minor version. Release-please consumes that intent in its managed PR,
and postprocessing removes it before merge.

Ordinary release allocation uses the channel formulas rather than commit
classification. PreRelease advances from its current branch version by two
minor values and resets patch to zero. Stable advances from the promoted
PreRelease version by one minor value and resets patch to zero, while current
Stable state only guards against non-advancement. A major-line transition or
Stable patch or hotfix remains a separate explicit manifest and release-state
decision.

Each managed PR synchronizes `package.json`, `package-lock.json`,
`extension/templates/package.template.json`, root `plugin.json`, focused
`plugins/*/plugin.json`, `.github/plugin/marketplace.json`, the channel
manifest, and `CHANGELOG.md` on its release branch.
`Prepare-Extension.ps1` generates `extension/package.json` from the template
before artifact discovery, and release packaging supplies the verified release
version and release tag explicitly.

`Prepare-Extension.ps1` refreshes the tracked `extension/package.json` and `extension/README.md`. `Package-Extension.ps1` consumes those files and stages temporary shared resources during packaging.

### Development Builds

For pre-release or CI builds, use the dev patch number:

```bash
# Creates version like 1.0.2-dev.123
pwsh ./scripts/extension/Package-Extension.ps1 -DevPatchNumber "123"
```

This temporarily modifies the version during packaging but restores it afterward.

### Override Version at Package Time

You can override the version without modifying `package.json`:

```bash
# Package as 1.1.0 without updating package.json
pwsh ./scripts/extension/Package-Extension.ps1 -Version "1.1.0"
```

## Pre-Release Channel

The extension supports dual-channel publishing to VS Code Marketplace with separate stable and pre-release tracks.

### Even/Odd Versioning Policy

| Minor Version     | Channel    | Example      | Component Membership |
|-------------------|------------|--------------|----------------------|
| EVEN (0, 2, 4...) | Stable     | 1.0.0, 1.2.0 | Complete manifest    |
| ODD (1, 3, 5...)  | PreRelease | 1.1.0, 1.3.0 | Complete manifest    |

Odd/even minor parity is repository policy aligned with VS Code Marketplace
guidance and behavior, not a requirement of `MAJOR.MINOR.PATCH` syntax. Hosted
Marketplace selection and installed-client switching remain operator
observations, not results of local packaging or documentation validation.

### Pre-Release Packaging

Package for the pre-release channel with the `-PreRelease` switch:

```bash
# Prepare (channel-neutral)
pwsh ./scripts/extension/Prepare-Extension.ps1
# Or use npm script
npm run extension:prepare:prerelease

# Package for the PreRelease channel
pwsh ./scripts/extension/Package-Extension.ps1 -Version "1.1.0" -PreRelease
# Or use npm script for default version
npm run extension:package:prerelease
```

The `-PreRelease` switch adds `--pre-release` to the vsce command, marking the package for the Marketplace pre-release track.

### Pre-Release Workflow

Use the reviewed promotion and managed PR workflow for publishing pre-releases:

1. Review the target-based `main` to `release/prerelease` promotion PR from
    `release-promotion--main--to--release-prerelease`.
2. Confirm `PR Validation Success` passes and the exact intent is odd-minor.
3. Merge the promotion. It creates no tag and runs release-please in PR-only
    mode.
4. Review the managed PR from
    `release-please--branches--release/prerelease`, including synchronized
    version fields, changelog, plugin manifest, and marketplace version parity.
5. Merge the managed PR. Verify release-please creates the exact
    `prerelease-v<version>` tag and draft release at that merge commit.
6. Verify the tag push starts `release-vsix-publish.yml`, which proves the
    protected tag identity, source commit, target-branch ancestry, committed
    release state, and matching draft.
7. Verify extension packaging uses the release tag and attaches one VSIX, its
    SPDX, Sigstore, and in-toto sidecars, and `dependencies.spdx.json` for the
    same release SHA.
8. Verify the release GitHub App token publishes the prerelease. The
    Marketplace workflow passes the validated tag and
    `.github/workflows/extension-provenance-signer.yml` signer to the generic
    publisher for release-asset verification and OIDC publication.

### Content Parity

Stable and PreRelease package the same complete component set:

| Content               | Stable | PreRelease |
|-----------------------|--------|------------|
| Plugin manifest paths | Same   | Same       |
| Extension README      | Same   | Same       |
| VS Code contributions | Same   | Same       |

See [Plugin Membership](../docs/contributing/ai-artifacts-common.md#plugin-membership) for contributor guidance.

## Marketplace Build

Root `plugin.json` defines the complete extension membership from canonical
`plugins/<pkg>/` sources (excluding opt-in `plugins/experimentation/` and
repository-only `.github/` artifacts). `.github/plugin/marketplace.json`
provides locators for All (`"."`) and each focused plugin (`"./plugins/<pkg>"`).
Extension preparation consumes only manifest-declared `plugins/<pkg>/`
components (`agents`, `commands`, `rules`, and `skills`), omits canvas
`extensions`, and does not add root plugin metadata to contribution membership.

Prepare and package directly:

```powershell
pwsh ./scripts/extension/Prepare-Extension.ps1
pwsh ./scripts/extension/Package-Extension.ps1
```

Preparation consumes root `plugin.json`. Packaging stages only git-tracked
contribution paths under `plugins/` plus explicit shared resources and invokes
the repository-pinned `vsce`.

Remote release, asset, workflow, and installed-client checks in this guide are
authorized manual actions. Local packaging and documentation checks do not
execute or verify them.

To add a distributable component, place it under `plugins/<pkg>/`, run
`npm run plugin:sync`, update [HVE Core](../docs/plugins/hve-core.md), run
`npm run plugin:validate`, and check `npm run extension:prepare`.

## Notes

* Selected tracked `plugins/` source files and shared resources are staged temporarily and removed after packaging
* `LICENSE` and `CHANGELOG.md` are copied from root during packaging and excluded from git
* Only declared root `plugin.json` components and explicit shared resources are included
* Repository-maintainer-only files directly under `.github/{agents,instructions,skills,extensions}/` and opt-in `plugins/experimentation/` are excluded from VSIX builds
* Non-essential files are excluded (workflows, issue templates, tests, etc.)
* The root `package.json` contains development scripts for the repository

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
