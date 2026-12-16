---
title: Extension Scripts
description: PowerShell scripts for manifest-driven VS Code extension preparation and packaging
author: HVE Core Team
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - powershell
  - vscode
  - extension
  - packaging
  - vsix
estimated_reading_time: 5
---

This directory contains PowerShell scripts for preparing, packaging, verifying,
and publishing the HVE Core VS Code extension.

## Architecture

The extension packaging pipeline follows the one plugin manifest:

1. `Prepare-Extension.ps1` maps root `plugin.json` to one channel-neutral
   extension manifest and README, generating a VSIX-specific description that
   omits plugin-only canvases and separates non-user-invocable subagents from
   user-invocable agents
2. `Package-Extension.ps1` stages tracked contribution files and explicit
   shared resources, creates one `.vsix`, and verifies its archive membership
   through `Test-ExtensionArchiveMembership.ps1` before returning success
3. `Test-ExtensionArchiveMembership.ps1` independently recomputes expected
   VSIX files and SHA-256 hashes from the registered core plugins and explicit
   support files, rejecting experimentation, test, canvas, or unexpected extra
   entries and comparing Stable and PreRelease archives for parity
4. `extension-provenance-signer.yml` separates authorization, packaging, and
   attestation into three jobs (`authorize`, `package`, and `attest`) with
   fixed-name, digest-checked artifact transfers
5. `Resolve-VsixFile.ps1` requires exactly one VSIX for provenance workflows
6. `Export-AttestationBundle.ps1` writes Sigstore and in-toto sidecars from an
   attestation bundle (the signer workflow writes its own sidecars inline)

Membership comes from root `plugin.json`. Stable and PreRelease preparation use
the same component set and run without a channel parameter. Only
`Package-Extension.ps1` accepts `-PreRelease` to pass `--pre-release` to `vsce`.
Repository-relative `.github/...` declarations become extension contribution
paths without adding plugin-root README or license files.

## Scripts

### `Prepare-Extension.ps1`

Prepares channel-neutral extension contents from root `plugin.json`.

Purpose: Gather and filter artifacts for inclusion in the extension package.

#### Features

* Maps agents, prompts, instructions, and skills from plugin manifest membership
* Writes a VSIX-specific description that omits plugin-only live canvases and
  distinguishes non-user-invocable subagents (`user-invocable: false`) from
  user-invocable agents
* Writes the single `extension/package.json` and `extension/README.md`
* Produces identical channel-neutral component membership for both Stable and
  PreRelease before packaging
* Dry-run mode avoids writing `extension/package.json` and `extension/README.md`

#### Parameters

* `-DryRun` (switch) - Preview resolved counts without writing extension files

#### Usage

```powershell
# Prepare channel-neutral extension resources
./scripts/extension/Prepare-Extension.ps1

# Dry run without writing extension/package.json or extension/README.md
./scripts/extension/Prepare-Extension.ps1 -DryRun
```

### `Package-Extension.ps1`

Packages the VS Code extension into a `.vsix` file using `vsce` and verifies
the produced archive.

Purpose: Produce a verified, distributable extension package from prepared
contents.

#### Features

* Sets the package version from `-Version` or the prepared `extension/package.json`
* Supports dev patch (`-dev.<number>`) builds
* Copies an optional changelog into the package as `CHANGELOG.md`
* Accepts `-PreRelease` to mark the VSIX as a pre-release build (channel
  selection applies only at packaging, never during preparation)
* One-identity extension packaging
* Git-tracked path staging with explicit shared resources (`docs/templates` and
  `scripts/lib/Modules/CIHelpers.psm1`)
* Repository-pinned `vsce` only, with no installer fallback
* Independent post-packaging archive membership and hash verification via
  `Test-ExtensionArchiveMembership.ps1`
* Dry-run staging mode that copies tracked files into `extension/` to validate
  staging, skips `vsce` and VSIX creation, and removes staged directories on
  exit

#### Parameters

* `-Version` - Explicit version string (defaults to the version in `extension/package.json`)
* `-DevPatchNumber` - Development patch number, appended as `-dev.<number>`
* `-ChangelogPath` - Changelog to copy into the package as `CHANGELOG.md` (skipped when the file does not exist)
* `-PreRelease` (switch) - Pass `--pre-release` to `vsce` for a pre-release VSIX
* `-DryRun` (switch) - Stage and validate tracked inputs, skip `vsce`, and
  clean up staged directories without producing a `.vsix`

#### Usage

```powershell
# Package a Stable build
./scripts/extension/Package-Extension.ps1

# Package a PreRelease build
./scripts/extension/Package-Extension.ps1 -PreRelease

# Validate staging without invoking vsce
./scripts/extension/Package-Extension.ps1 -DryRun
```

### `Test-ExtensionArchiveMembership.ps1`

Independently verifies an unpacked `.vsix` archive against the repository's
registered core plugins and explicit shared support files.

Purpose: Prove that a packaged VSIX contains the exact expected component and
support bytes and no `experimentation`, test, canvas, or unexpected extra
entries, even when `extension/templates/vsix.vscodeignore` allows broad
directory globs.

#### Parameters

* `-VsixPath` - Path to the `.vsix` archive to verify
* `-RepoRoot` - Repository root used to recompute expected tracked inputs
* `-CompareVsixPath` - Optional second `.vsix` archive for Stable vs PreRelease
  channel parity verification
* `-RequireChangelog` (switch) - Require `extension/CHANGELOG.md` in the archive

#### Usage

```powershell
# Verify one VSIX against the current repository tree
./scripts/extension/Test-ExtensionArchiveMembership.ps1 `
  -VsixPath ./extension/hve-core-4.0.0.vsix `
  -RepoRoot .

# Verify Stable and PreRelease archives carry identical component sets
./scripts/extension/Test-ExtensionArchiveMembership.ps1 `
  -VsixPath ./stable/hve-core-4.0.0.vsix `
  -CompareVsixPath ./prerelease/hve-core-4.1.0.vsix `
  -RepoRoot .
```

### `Resolve-VsixFile.ps1`

Resolves the single `.vsix` file within a directory.

Purpose: Return the one VSIX path in a directory, failing when zero or multiple
`.vsix` files are present. The `package` job of the `extension-provenance-signer.yml`
reusable workflow uses it to find the VSIX it just packaged in `./extension` before
checking its name and generating SBOMs.

#### Parameters

* `-DirectoryPath` - Directory to search for a `.vsix` file (defaults to `$env:VSIX_DIRECTORY`)

#### Usage

```powershell
# Resolve the VSIX in a directory
./scripts/extension/Resolve-VsixFile.ps1 -DirectoryPath ./extension
```

### `Export-AttestationBundle.ps1`

Exports attestation files from an attestation bundle.

Purpose: Extract the Sigstore and in-toto attestation files from a bundle to
local paths: the bundle is copied to the Sigstore path and its DSSE envelope is
written to the in-toto path. No workflow calls this script. The signer's
`attest` job writes the same two sidecars inline in its "Export fixed provenance
sidecars" step.

#### Parameters

* `-BundlePath` - Path to the attestation bundle (defaults to `$env:BUNDLE_PATH`)
* `-SigstorePath` - Output path for the Sigstore attestation (defaults to `$env:SIGSTORE_PATH`)
* `-IntotoPath` - Output path for the in-toto attestation (defaults to `$env:INTOTO_PATH`)

#### Usage

```powershell
# Export attestation files from a bundle
./scripts/extension/Export-AttestationBundle.ps1 -BundlePath ./bundle.json -SigstorePath ./out.sigstore.json -IntotoPath ./out.intoto.jsonl
```

## `marketplace-publisher/`

A private npm package that pins the Marketplace publication toolchain
(`@vscode/vsce` and its overrides). `extension-marketplace-publish.yml` installs
it with `npm ci --prefix scripts/extension/marketplace-publisher` in an
unprivileged job and runs its `vsce publish`. `npm run audit:npm:publisher`
audits its dependencies.

## npm Scripts

| npm Script                     | Description                                                                         |
|--------------------------------|-------------------------------------------------------------------------------------|
| `extension:prepare`            | Prepare channel-neutral resources, then run `extension:postprocess`                 |
| `extension:prepare:prerelease` | Prepare the same resources for the PreRelease entry point                           |
| `extension:postprocess`        | Run `markdownlint-cli2 --fix` and `markdown-table-formatter` on `extension/**/*.md` |
| `extension:package`            | Package extension                                                                   |
| `extension:package:prerelease` | Package pre-release extension                                                       |

## GitHub Actions Integration

`release-vsix-publish.yml` is the sole post-tag release producer. A push of an
exact `v<version>` or `prerelease-v<version>` tag invokes a pinned snapshot of
`extension-provenance-signer.yml` after the producer validates the protected tag,
source commit, channel branch, committed versions, and exact draft release.

The `extension-provenance-signer.yml` signer path separates authorization,
packaging, and attestation across three jobs:

1. `authorize` runs in the `release-governance` environment, authenticates the
   Release App principal, validates the exact draft release and channel branch
   containment, and verifies both active tag rulesets
   (`release-tags-creation-by-release-app` and `release-tags-immutable`).
2. `package` depends on `authorize` and holds only `contents: read`. It checks
   out the immutable tag commit, installs dependencies with `npm ci`, runs
   channel-neutral `Prepare-Extension.ps1`, packages and verifies one `.vsix`
   with `Package-Extension.ps1` (passing `-PreRelease` only for PreRelease),
   generates the per-VSIX and dependency SPDX SBOMs, and uploads a fixed
   digest-manifested attestation input artifact.
3. `attest` depends on `authorize` and `package`, holds the signing and
   attestation write scopes, never checks out source or installs dependencies,
   downloads the fixed attestation input with digest verification, attests
   build provenance and both SBOMs, and exports fixed-name Sigstore and in-toto
   sidecars. No job both packages and signs. Writes to the draft
   release happen in `release-vsix-publish.yml`, not in the signer.

Marketplace workflows do not build another VSIX. They consume only the VSIX
from the matching published GitHub release after provenance verification.
`extension-marketplace-publish.yml` publishes it with the pinned `vsce` in
`marketplace-publisher/`.

See [Build Workflows](../../docs/architecture/workflows.md) for pipeline
details.

## Related Documentation

* [PACKAGING.md](../../extension/PACKAGING.md) for packaging conventions
* [Scripts README](../README.md) for overall script organization

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
