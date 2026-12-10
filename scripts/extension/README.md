---
title: Extension Scripts
description: PowerShell scripts for manifest-driven VS Code extension preparation and packaging
author: HVE Core Team
ms.date: 2026-12-08
ms.topic: reference
keywords:
  - powershell
  - vscode
  - extension
  - packaging
  - vsix
estimated_reading_time: 5
---

This directory contains PowerShell scripts for preparing, packaging, and
publishing the HVE Core VS Code extension.

## Architecture

The extension packaging pipeline follows the one plugin manifest:

1. `Prepare-Extension.ps1` maps root `plugin.json` to one extension manifest and README
2. `Package-Extension.ps1` stages tracked contribution files and creates one `.vsix`
3. `extension-provenance-signer.yml` packages in a `contents: read` job, then transfers
  the VSIX to a separate privileged attestation job with digest checking
4. `Resolve-VsixFile.ps1` requires exactly one VSIX for provenance workflows
5. `Export-AttestationBundle.ps1` writes Sigstore and in-toto sidecars from an
  attestation bundle (the signer workflow writes its own sidecars inline)

Membership comes from root `plugin.json`. Stable and PreRelease preparation use the same component set. Repository-relative `.github/...` declarations become extension contribution paths without adding plugin-root README or license files.

## Scripts

### `Prepare-Extension.ps1`

Prepares extension contents from root `plugin.json`.

Purpose: Gather and filter artifacts for inclusion in the extension package.

#### Features

* Maps agents, prompts, instructions, and skills from plugin manifest membership
* Writes the single `extension/package.json` and `extension/README.md`
* Produces channel-neutral component membership before packaging
* Dry-run mode for previewing changes

#### Parameters

* `-DryRun` (switch) - Preview changes without modifying files

#### Usage

```powershell
# Prepare channel-neutral extension resources
./scripts/extension/Prepare-Extension.ps1

# Dry run to preview
./scripts/extension/Prepare-Extension.ps1 -DryRun
```

### `Package-Extension.ps1`

Packages the VS Code extension into a `.vsix` file using `vsce`.

Purpose: Produce a distributable extension package from prepared contents.

#### Features

* Sets the package version from `-Version` or the prepared `extension/package.json`
* Supports pre-release and dev patch (`-dev.<number>`) builds
* Copies an optional changelog into the package as `CHANGELOG.md`
* One-identity extension packaging
* Git-tracked path staging with explicit shared resources
* Repository-pinned `vsce` only, with no installer fallback
* Dry-run mode for validation

#### Parameters

* `-Version` - Explicit version string (defaults to the version in `extension/package.json`)
* `-DevPatchNumber` - Development patch number, appended as `-dev.<number>`
* `-ChangelogPath` - Changelog to copy into the package as `CHANGELOG.md` (skipped when the file does not exist)
* `-PreRelease` (switch) - Mark as pre-release build
* `-DryRun` (switch) - Preview changes without producing a package

#### Usage

```powershell
# Package the extension
./scripts/extension/Package-Extension.ps1

# Package a pre-release build
./scripts/extension/Package-Extension.ps1 -PreRelease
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

The `extension-provenance-signer.yml` signer path has three jobs. Its
`authorize` job checks that the expected Release App pushed the tag, that the
exact draft release and channel branch match it, and that the repository's
release-tag rulesets are in force.
Its `package` job checks out the immutable tag commit, installs dependencies,
prepares the complete HVE Core contributions, and packages one `.vsix` with
only `contents: read`. Its dependent `attest` job has the signing scopes
(`id-token: write`, `attestations: write`, `artifact-metadata: write`) and keeps
`contents: read`. It downloads the VSIX, its SBOM, and the dependency SBOM
through a fixed-name, digest-checked artifact transfer, and never installs
dependencies or packages the extension. No job both packages and signs. Writes
to the draft release happen in `release-vsix-publish.yml`, not in the signer.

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
