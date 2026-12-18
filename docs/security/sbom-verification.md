# SBOM Verification

Published Stable and PreRelease VS Code extension (VSIX) releases include Software Bill of Materials (SBOM) files in SPDX 2.3 JSON format attested over the VSIX subject. Plugins installed directly from source (`main`, a release branch, or a tag) carry no published VSIX release attestation.

## Published VSIX Releases vs. Source-Installed Plugins

| Distribution Path                                                  | Published Artifact SBOM | Attestation Status                                                                                                                        |
|--------------------------------------------------------------------|-------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| Stable VSIX (`v<version>`)                                         | Yes                     | SLSA provenance and SPDX 2.3 predicates via `extension-provenance-signer.yml`, plus Stable-only OpenVEX via `vex-attest.yml`              |
| PreRelease VSIX (`prerelease-v<version>`)                          | Yes                     | SLSA provenance and SPDX 2.3 predicates via `extension-provenance-signer.yml` (no OpenVEX)                                                |
| Source-installed plugins (`main`, `release/*`, or tag via CLI/App) | None                    | No release attestation. A dependency snapshot from `main` (`main-dependencies-<sha>`) cannot establish provenance for an installed plugin |

The per-artifact SBOM (`hve-core-<version>.vsix.spdx.json`) describes the packaged VSIX, and `dependencies.spdx.json` describes the dependency tree used during the release build. `release-vsix-publish.yml` produces these assets only after an exact protected tag push passes channel, source, branch, committed-state, and draft release validation.

## What Gets Published

Each VSIX channel release publishes:

| Asset                               | Channel               | Attestation Topology                 |
|-------------------------------------|-----------------------|--------------------------------------|
| `hve-core-<version>.vsix.spdx.json` | Stable and PreRelease | SPDX predicate over the VSIX subject |
| `dependencies.spdx.json`            | Stable and PreRelease | SPDX predicate over the VSIX subject |
| `hve-core.openvex.json`             | Stable only           | Separate VEX subject attestation     |

The SBOM files are predicate payloads in the channel package workflows rather than independently attested SPDX subjects. Stable additionally uses `dependencies.spdx.json` as the subject of an OpenVEX predicate from `vex-attest.yml`.

## Verifying the SBOM Attestation

SBOM attestation verification uses the GitHub CLI. Install it if you have not already:

```bash
# Windows (winget)
winget install GitHub.cli

# macOS (Homebrew)
brew install gh
```

Download assets from the exact channel tag:

```bash
# PreRelease
gh release download prerelease-v<version> -R microsoft/hve-core \
  -p '*.vsix' -p '*.vsix.spdx.json' -p 'dependencies.spdx.json'

# Stable
gh release download v<version> -R microsoft/hve-core \
  -p '*.vsix' -p '*.vsix.spdx.json' -p 'dependencies.spdx.json'
```

Verify SPDX predicates through their primary artifact subjects:

```bash
# Stable VSIX
TAG='v<version>'
SOURCE_SHA=$(gh api "repos/microsoft/hve-core/commits/$TAG" --jq '.sha')
gh attestation verify hve-core-<version>.vsix -R microsoft/hve-core \
  --signer-workflow microsoft/hve-core/.github/workflows/extension-provenance-signer.yml \
  --signer-digest c9690686c886f925e614c781f5b8d1d937fb934b \
  --source-digest "$SOURCE_SHA" --source-ref "refs/tags/$TAG" \
  --predicate-type https://spdx.dev/Document/v2.3

# PreRelease VSIX
TAG='prerelease-v<version>'
SOURCE_SHA=$(gh api "repos/microsoft/hve-core/commits/$TAG" --jq '.sha')
gh attestation verify hve-core-<version>.vsix -R microsoft/hve-core \
  --signer-workflow microsoft/hve-core/.github/workflows/extension-provenance-signer.yml \
  --signer-digest c9690686c886f925e614c781f5b8d1d937fb934b \
  --source-digest "$SOURCE_SHA" --source-ref "refs/tags/$TAG" \
  --predicate-type https://spdx.dev/Document/v2.3
```

These commands can match both the per-artifact and dependency SBOM
attestations because both use the SPDX 2.3 predicate type. Inspect the returned
attestation statements when you need to distinguish the predicate payloads.

Do not verify `dependencies.spdx.json` as an SPDX subject. On both channels it
is an SPDX predicate payload over the VSIX subject. Stable also uses it as a
subject for an OpenVEX predicate, whereas PreRelease does not.

A successful verification confirms:

* An SPDX predicate was attached to the selected primary artifact
* The predicate was produced by the specified channel workflow
* The attestation has not been modified since signing

The release gate verifies build provenance through cryptographic authentication
followed by semantic policy checks. It first uses the GitHub CLI to authenticate
the attestation, exact subject digest, signer workflow and signer revision,
source ref and source revision, and hosted-runner constraint. It then applies
fail-closed semantic policy to the authenticated statement. The policy requires
exactly one matching subject and digest, SLSA provenance v1, GitHub Actions
`workflow/v1`, the `push` event, a GitHub-hosted runner, the expected external
parameters, one resolved source dependency, and the expected builder identity.
Missing, additional, or mismatched policy fields fail verification.

The signer is `extension-provenance-signer.yml`. Its `contents: read` package job
installs and packages, while its separate privileged attestation job receives the
VSIX and dependency SBOM through fixed-name, digest-checked artifact transfers.
No job both installs or packages dependencies and signs the result.

> [!IMPORTANT]
> These controls do not establish SLSA Build Level 3. Future Stable and
> PreRelease releases still require successful runtime evidence, proof that the
> required tag governance is active, platform assurance mapping, and qualified
> human review before making that claim.

The tag rulesets are active. The `release-tags-creation-by-release-app`
ruleset restricts tag creation and gives the Release App its only bypass. The
separate `release-tags-immutable` ruleset restricts update, deletion, and force
pushes with no bypass. No release has run under them yet, and the signer
cannot see bypass lists, so an administrator audits them before each release.

> [!TIP]
> Build provenance and SPDX predicates are independent attestations. Omit
> `--predicate-type` to verify build provenance. Use
> `https://spdx.dev/Document/v2.3` to match SPDX predicates.

## Downloading and Inspecting

Inspect a downloaded per-artifact SBOM:

```bash
jq '{
  version: .spdxVersion,
  name: .name,
  created: .creationInfo.created,
  packages: (.packages | length)
}' hve-core-<version>.vsix.spdx.json

# Package list with versions
jq '.packages[] | {name, versionInfo}' hve-core-<version>.vsix.spdx.json

# License information
jq '.packages[] | {name, licenseConcluded, licenseDeclared}' hve-core-<version>.vsix.spdx.json
```

Inspect `dependencies.spdx.json` as data while verifying its SPDX content
through the primary VSIX subject:

```bash
jq '{
  version: .spdxVersion,
  name: .name,
  created: .creationInfo.created,
  packages: (.packages | length)
}' dependencies.spdx.json
```

## Key SPDX Fields

The SBOM follows the SPDX 2.3 specification. These fields are most relevant for security and compliance review:

| Field              | Description                                          |
|--------------------|------------------------------------------------------|
| `spdxVersion`      | Specification version (SPDX-2.3)                     |
| `name`             | Document name identifying the scanned artifact       |
| `creationInfo`     | Timestamp and tool that generated the document       |
| `packages`         | Array of components with name, version, and supplier |
| `licenseConcluded` | License determined through analysis                  |
| `licenseDeclared`  | License stated by the package author                 |
| `relationships`    | Dependency graph between components                  |

## Consuming the SBOM

You can feed the SPDX JSON file into security and compliance tooling:

| Use Case               | Description                                                                                                                   |
|------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| Vulnerability scanning | Import into tools like Grype, Trivy, or Dependabot to check for known CVEs in bundled components.                             |
| License compliance     | Parse `licenseConcluded` and `licenseDeclared` fields to validate that all included licenses meet your organization's policy. |
| Inventory tracking     | Use the package list to maintain an accurate record of third-party components in your environment.                            |

## Related Resources

* [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/SECURITY.md): Build provenance verification and vulnerability reporting
* [Security Model](security-model): Security controls including SBOM attestation (SC-7)
* [VEX Verification](vex-verification): Stable-only OpenVEX attestation and consumption

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
