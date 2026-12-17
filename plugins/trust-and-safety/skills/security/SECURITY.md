<!-- markdownlint-disable-file -->
# Security Skill Security Model

This document records the unified STRIDE threat model for the `security` skill's shipped executables: the TM7 threat-model generation and native Windows feedback runtime (`scripts/generate_tm7.py`, `scripts/generate_markdown.py`, `scripts/generate_tb7.py`, `scripts/populate_tm7_threats.py`, `scripts/validate_gap_citations.py`, `scripts/validate_tm7_with_tmt.py`, `scripts/tm7_visual_feedback.py`, `scripts/Deserialize-Tm7.ps1`), the OWASP Threat Dragon export (`scripts/generate_threat_dragon.py`, `scripts/validate_threat_dragon.py`), and the GitHub code-scanning alert CLI twins (`scripts/code-scanning/Get-CodeScanningAlerts.ps1`, `scripts/code-scanning/get-code-scanning-alerts.sh`). The model is organized by trust bucket: TMT process automation and UI Automation (B1), local screenshots and evidence capture (B2), overlay manifest and output path handling (B3), CLI to gh/GitHub API subprocess (B4), untrusted alert-data rendering (B5), and CLI caller process and credentials (B6). Each bucket covers every STRIDE category with in-code mitigations and risk ratings. Assets and adversaries are enumerated first, and all acknowledged enterprise readiness gaps appear in the gap register at the end.

> **See also: repo-wide STRIDE model.** The [HVE Core skill security model registry](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md#skill-security-models) places this runtime in the repository-wide threat model.

## Executive Summary

The `security` skill ships local CLI runtimes for TM7 generation, Threat Dragon export, and GitHub code-scanning alerts with no local network listeners:

1. **TM7 generation and native feedback runtime (B1–B3):** Parses YAML/JSON threat-model specs, optional overlay inputs, template profiles, and local `.tm7` models, and optionally drives Microsoft Threat Modeling Tool `7.3.51110.1` via Windows UI Automation with pinned versions, deterministic manifests, text redaction, bounded timeouts, window-handle-isolated capture, and pending-approval overlays. The same spec also drives a one-way Threat Dragon v2.6.2 JSON export that is schema-validated before it atomically replaces the caller-selected output.
2. **GitHub code-scanning alert CLI twins (B4–B6):** Read-only PowerShell and bash wrappers over `gh api` that validate caller inputs against strict allowlists, delegate credentials and TLS entirely to `gh`, group returned alerts by tool and rule, and render output as data to stdout only.

### Security Posture Overview

| Dimension          | Value                                                                                                                                                                            |
|--------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Local Python TM7 and Threat Dragon generators/validators + PowerShell TMT fidelity probe + Windows UIA/screenshot capture; local PowerShell/bash `gh` CLI wrappers (stdout only) |
| Trust buckets      | B1 TMT process/UIA; B2 local screenshots/evidence; B3 overlay/path handling; B4 CLI→gh/GitHub API; B5 untrusted alert-data rendering; B6 CLI caller process/credentials          |
| Credentials        | None handled or persisted in-script; `gh` owns the GitHub token (keyring or `GH_TOKEN`, `security_events` scope) for B4–B6                                                       |
| Network egress     | None for TM7 runtime (B1–B3); read-only HTTPS GET to GitHub REST API via `gh` for code-scanning scripts (B4–B6)                                                                  |
| Open residual gaps | Highest residual severity: High (Spoofing-High, Repudiation-High). See [Enterprise Readiness Gaps](#enterprise-readiness-gaps)                                                   |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: TMT process automation and UI Automation](#bucket-b1-tmt-process-automation-and-ui-automation)
* [Bucket B2: Local screenshots and evidence capture](#bucket-b2-local-screenshots-and-evidence-capture)
* [Bucket B3: Overlay manifest and output path handling](#bucket-b3-overlay-manifest-and-output-path-handling)
* [Bucket B4: CLI → gh/GitHub API subprocess](#bucket-b4-cli--ghgithub-api-subprocess)
* [Bucket B5: Untrusted alert-data rendering](#bucket-b5-untrusted-alert-data-rendering)
* [Bucket B6: CLI caller process and credentials](#bucket-b6-cli-caller-process-and-credentials)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. `scripts/generate_tm7.py`, `scripts/generate_markdown.py`, `scripts/generate_tb7.py`, `scripts/populate_tm7_threats.py`, `scripts/validate_gap_citations.py`: load and validate YAML/JSON specs, check gap citations against per-skill `SECURITY.md` registers, and emit deterministic `.tm7`, `.tb7`, and Markdown artifacts.
2. `scripts/validate_tm7_with_tmt.py` and `scripts/tm7_visual_feedback.py`: discover local TMT executable, enforce pinned version and Authenticode signature, drive Windows UI Automation, capture window-handle-isolated screenshots, write redacted evidence bundles (`manifest.json`, `status.json`, `feedback-manifest.json`, `agent-review-request.json`), and emit pending layout overlays.
3. `scripts/Deserialize-Tm7.ps1`: standalone PowerShell fidelity probe that verifies Authenticode signatures and loads TMT assemblies in-process under 32-bit Windows PowerShell to validate `DataContractSerializer.ReadObject`.
4. `assets/schemas/`: publishes `security-state`, `tm7-layout-overlay`, `tm7-visual-feedback-manifest`, and `tm7-agent-review-request` JSON schemas.
5. `scripts/generate_threat_dragon.py` and `scripts/validate_threat_dragon.py`: reuse the TM7 spec loading, validation, and layout to emit an OWASP Threat Dragon v2.6.2 JSON model, validate it in a sibling temporary file against the vendored schema in `assets/threat-dragon/` and semantic graph rules, and atomically replace the caller-selected output; the validator also checks any hand-supplied model through a bounded read without modifying it.
6. `scripts/code-scanning/Get-CodeScanningAlerts.ps1` and `scripts/code-scanning/get-code-scanning-alerts.sh`: PowerShell and POSIX twins that validate `Owner`, `Repo`, `Branch`, format, and severity inputs, invoke `gh api` read-only GETs, group alerts by tool and rule, and emit table or JSON to stdout.

### Data Flow

```mermaid
flowchart TD
    subgraph INPUT["Local and Untrusted Inputs (trust zone)"]
        SPEC["Threat-model spec / overlay / .tm7"]
        ARGS["Owner / Repo / Branch CLI args"]
    end
    subgraph TM7["TM7 Generation & Feedback Runtime (local trust zone)"]
        GEN["generate_tm7.py / markdown / tb7"]
        VAL["validate_tm7_with_tmt.py + UIA"]
        PROBE["Deserialize-Tm7.ps1 (standalone)"]
        TD["generate_threat_dragon.py / validate_threat_dragon.py"]
        TD_OUT["Validated Threat Dragon JSON"]
        EVID["Redacted evidence + pending overlay"]
    end
    subgraph CS["Code-Scanning CLI Runtime (local trust zone)"]
        CLI["Get-CodeScanningAlerts.ps1 / .sh"]
        GHAUTH["gh auth token store (keyring / GH_TOKEN)"]
        OUT["Grouped stdout (table / JSON)"]
    end
    subgraph GH["GitHub REST API (network boundary)"]
        API["code-scanning/alerts endpoint"]
    end
    SPEC -->|"local file read"| GEN
    GEN -->|"local .tm7"| VAL
    GEN -. "generated .tm7, standalone" .-> PROBE
    VAL -->|"window capture + UIA"| EVID
    SPEC -->|"local file read"| TD
    TD -->|"atomic local write"| TD_OUT
    ARGS -->|"allowlist validated"| CLI
    CLI -->|"subprocess args"| GHSUB["gh CLI subprocess"]
    GHSUB -->|"reads token"| GHAUTH
    GHSUB -->|"GET (HTTPS/TLS)"| API
    API -->|"alert JSON (untrusted data)"| GHSUB
    GHSUB -->|"stdout"| CLI
    CLI -->|"renders as data"| OUT
```

## Trust Boundaries

### Boundary Diagram

```text
┌────────────────────────────────────────────────────────────────┐
│ TRUST BOUNDARY: Operator Workstation / Runner                  │
│  ┌──────────────────────┐        ┌──────────────────────────┐  │
│  │ TM7 Generator, TMT   │        │ CodeScanning CLI twins   │  │
│  │ UIA & Evidence Root  │        │ + gh token (keyring/env) │  │
│  └──────────────────────┘        └─────────────┬────────────┘  │
└────────────────────────────────────────────────┼───────────────┘
                                                 │ HTTPS/TLS (via gh)
                             ┌───────────────────▼───────────────────┐
                             │ TRUST BOUNDARY: GitHub REST API       │
                             │  ┌─────────────────────────────────┐  │
                             │  │ code-scanning/alerts (read-only)│  │
                             │  └─────────────────────────────────┘  │
                             └───────────────────────────────────────┘
```

### Boundary Descriptions

| Boundary                        | Assets Protected                                    | Controls Enforced                                                                                                       |
|---------------------------------|-----------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| Local TM7 executable runtime    | Integrity of local TMT process and desktop UI state | Version pinning, Authenticode publisher check, harness-owned process tracking, bounded timeouts, no network egress      |
| Evidence and overlay files      | Integrity of screenshots, manifests, and overlays   | Path confinement, text redaction, deterministic manifests/fingerprints, pending approval, human review before promotion |
| Code-scanning CLI / workstation | `gh` token and stdout report integrity              | Strict argument allowlists, no in-script token handling, stdout-only output                                             |
| GitHub REST API                 | Request integrity and token confidentiality         | TLS and auth delegated to `gh`, read-only GET, endpoint built from validated inputs                                     |

## Assets

| Id  | Asset                               | Lifetime                          | Notes                                                                              |
|-----|-------------------------------------|-----------------------------------|------------------------------------------------------------------------------------|
| A1  | Threat-model spec                   | Ephemeral                         | YAML or JSON input driving TM7 generation and overlay invalidation                 |
| A2  | TM7 model and candidate models      | Ephemeral to persistent           | Baseline `.tm7` plus iteration-scoped candidate models                             |
| A3  | Overlay payload                     | Ephemeral to persistent           | Versioned layout replay rule that remains `pending` until human review             |
| A4  | TMT executable and UIA context      | Runtime                           | Local Windows executable and desktop session used for validation                   |
| A5  | Screenshots and UIA traces          | Persistent within evidence bundle | Local-only evidence that may contain model content and layout details              |
| A6  | Manifest and status files           | Persistent                        | Redacted evidence summaries recording status, stop reason, and iteration data      |
| A7  | GitHub auth token                   | Managed by `gh`                   | Never read by scripts; `gh` reads keyring or `GH_TOKEN` (`security_events` scope)  |
| A8  | Owner / Repo / Branch CLI arguments | Command lifetime                  | Caller-supplied; validated against strict allowlists before endpoint interpolation |
| A9  | Code-scanning alert data            | Command lifetime                  | Returned by GitHub API; rendered as data, never executed                           |
| A10 | `gh` / `jq` binaries                | External, PATH-resolved           | Unpinned host dependencies (see G-SUP-1)                                           |

## Adversaries

| Id    | Adversary                                                                             | In-scope mitigations                                                                                                            |
|-------|---------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Attacker supplies a forged or spoofed TMT executable path                             | Absolute installation roots, Authenticode publisher check, pinned version, harness-owned process tracking                       |
| ADV-b | Attacker causes UI Automation to select an unintended window or pane                  | Explicit surface identity checks, fail-closed selection, bounded timeouts                                                       |
| ADV-c | Attacker triggers a hang, modal loop, or resource exhaustion in TMT or the harness    | Bounded timeouts, modal detection, clean shutdown, bounded iterations, evidence flush on exit                                   |
| ADV-d | Sensitive model content disclosed through screenshots or UIA traces                   | Text-evidence redaction, window-handle-isolated capture, local-only storage, no network egress                                  |
| ADV-e | Attacker tampers with overlay manifests, fingerprints, or output paths                | Deterministic manifest fingerprints, path confinement, strict schema validation, pending approval                               |
| ADV-f | Operator over-trusts visual scores or pending overlays without semantic review        | Semantic regression checks, no automatic promotion, mandatory human review gate                                                 |
| ADV-g | Caller supplies adversarial Owner/Repo/Branch/severity arguments to code-scanning CLI | Allowlist validation (`^[a-zA-Z0-9._-]+$`, `^[a-zA-Z0-9._/-]+$`, `[ValidateSet]`, severity enum) blocks injection into `gh api` |
| ADV-h | Malicious content in GitHub alert fields (crafted rule text, path, URL)               | Alert fields emitted strictly as data (`Format-Table`, `ConvertTo-Json`, `jq`); never evaluated or executed                     |
| ADV-i | Network attacker on CLI ↔ GitHub channel                                              | TLS and certificate validation delegated to `gh`; no plaintext fallback                                                         |

## Bucket B1: TMT process automation and UI Automation

### Spoofing

* Not applicable. The harness does not authenticate the discovered executable as an authority; it treats the local path and version as a runtime target and validates them before use.

### Tampering

* The runtime validates executable path, Authenticode publisher, and pinned version before launch and records discovered metadata in `manifest.json`. Operator overrides (`--pinned-version`, `--diagnostic-override`) do not relax the Authenticode publisher filter and are recorded in `manifest.json`.

### Repudiation

* Not applicable. The runtime does not claim an operator identity, but records a redacted action log and manifest per run.

### Information Disclosure

* The runtime performs no network egress and stores only local evidence bundles and redacted status records.

### Denial of Service

* The runtime enforces bounded timeouts, detects unexpected modal dialogs as failures, and caps refinement iterations.

### Elevation of Privilege

* The runtime grants no code execution from input specs or `.tm7` models; it interacts only with local desktop processes available to the operator.

### Risk Rating

| Threat                                                      | Likelihood | Impact | Residual Risk | Status                                                                   |
|-------------------------------------------------------------|------------|--------|---------------|--------------------------------------------------------------------------|
| Executable discovery or path spoofing launches wrong binary | Low        | High   | Medium        | Mitigated (absolute roots, Authenticode check, pinned version) (G-SPF-1) |
| UI Automation selects an unrelated window or pane           | Medium     | Medium | Medium        | Mitigated (surface identity checks, fail-closed) (G-TAM-1)               |
| TMT hangs, modal loops, or resource exhaustion              | Medium     | Medium | Medium        | Mitigated (timeouts, modal handling, bounded iterations) (G-DOS-1)       |

## Bucket B2: Local screenshots and evidence capture

### Spoofing

* Not applicable. Screenshots and UIA traces are observational local artifacts, never identity proofs.

### Tampering

* The runtime writes redacted evidence bundles with deterministic manifest and status records under a confined local evidence root.

### Repudiation

* Not applicable. Machine-readable evidence bundles and action logs do not assert human identity.

### Information Disclosure

* Screenshots capture the full TMT window; text evidence is redacted while pixel buffers are not. Capture requires a single native window handle and fails closed when isolation is unavailable. Evidence stays local-only.

### Denial of Service

* Capture is bounded by surface count, iteration limit, and local evidence directory confinement.

### Elevation of Privilege

* Screenshots and UIA traces are read-only observational data and execute no code.

### Risk Rating

| Threat                                                   | Likelihood | Impact | Residual Risk | Status                                                                              |
|----------------------------------------------------------|------------|--------|---------------|-------------------------------------------------------------------------------------|
| Screenshots or UIA traces expose sensitive model content | Medium     | Medium | Medium        | Partially mitigated (text redaction, window-handle isolation, local-only) (G-INF-1) |
| Evidence files replaced or tampered with after capture   | Medium     | Medium | Medium        | Mitigated (deterministic manifests, local ownership) (G-TAM-2)                      |

## Bucket B3: Overlay manifest and output path handling

### Spoofing

* Not applicable. Overlays and manifests validate structure and fingerprints without establishing identity.

### Tampering

* Strict schema validation (`validate_layout_overlay`, `validate_feedback_manifest`), full invalidation fingerprints, and `approval_state: pending` prevent replaying stale or unreviewed overlays.
* The Threat Dragon generator writes to a sibling temporary file, validates it, and only then replaces the output with `os.replace`, so a failed or interrupted run leaves an existing model intact and a symlinked destination is swapped rather than written through.

### Repudiation

* Not applicable. Promotion from `pending` to `approved` requires explicit human action outside the runtime.

### Information Disclosure

* Overlays and manifests are local-only artifacts containing redacted provenance and deterministic layout metadata.

### Denial of Service

* Output paths are confined to local evidence directories; absolute and traversal references are rejected.
* The Threat Dragon validator reads a model only when it fits the 64 MiB model ceiling, implements every schema keyword it relies on in-module, fails closed on any other keyword, and reports parse and read failures as exit code 2 rather than an unhandled traceback.

### Elevation of Privilege

* Overlay content does not execute code; recursive workspace deletion is restricted to harness-created, marker-verified directories.

### Risk Rating

| Threat                                                                 | Likelihood | Impact | Residual Risk | Status                                                               |
|------------------------------------------------------------------------|------------|--------|---------------|----------------------------------------------------------------------|
| Overlay or manifest tampering alters replay contract or metadata       | Medium     | Medium | Medium        | Mitigated (schema, fingerprints, pending approval) (G-TAM-3)         |
| Path traversal writes evidence or overlay outside local evidence root  | Low        | Medium | Low           | Mitigated (path confinement validation) (G-EOP-1)                    |
| Visual scores or pending overlays treated as semantic approval         | Medium     | High   | Medium        | Mitigated (semantic checks, no auto-promotion, human gate) (G-REP-1) |
| A crafted Threat Dragon model exhausts memory or crashes the validator | Low        | Low    | Low           | Mitigated (bounded read, in-module schema check, fail-closed errors) |

## Bucket B4: CLI → gh/GitHub API subprocess

### Spoofing

* Authentication and endpoint identity are delegated to `gh`, which validates the GitHub API's TLS certificate. Endpoints are constructed from a fixed template with validated path segments.

### Tampering

* Caller inputs are validated before interpolation: `Owner` and `Repo` against `^[a-zA-Z0-9._-]+$`, `Branch` against `^[a-zA-Z0-9._/-]+$`, `OutputFormat` against `[ValidateSet]`, and severity against a fixed enum. Disallowing `&`, `?`, and whitespace blocks query/path injection. `Branch` still allows `.`, `..`, and `/` inside the `ref=` query value (tracked as G-TAM-4).

### Repudiation

* Not applicable. Read-only reporting tool with no state mutations.

### Information Disclosure

* No secret is handled in-script; `gh` manages the token and `GH_PAGER` is cleared for non-interactive execution.

### Denial of Service

* Queries cap page size (`per_page=100`) and use `gh --paginate`; runtime scales linearly with open alerts.

### Elevation of Privilege

* Subprocess inherits caller privileges and requests no additional scopes beyond existing `gh` authorization.

### Risk Rating

| Threat                                                 | Likelihood | Impact | Residual Risk | Status                                             |
|--------------------------------------------------------|------------|--------|---------------|----------------------------------------------------|
| Argument/query injection into `gh api`                 | Low        | Med    | Low           | Mitigated (allowlist validation)                   |
| `Branch` allowlist permits `.`/`..`/`/` in query value | Low        | Low    | Low           | Accepted (confined to `ref=` query value; G-TAM-4) |

## Bucket B5: Untrusted alert-data rendering

### Spoofing

* Not applicable. Alert content carries no identity claim and is processed strictly as data.

### Tampering

* Scripts group and sort alert fields without mutating upstream state.

### Repudiation

* Not applicable.

### Information Disclosure

* Alert fields originate from the operator's repository scanning and are printed as data to stdout; downstream consumers enforce their own handling policies.

### Denial of Service

* In-memory grouping is proportional to alert count with no amplification.

### Elevation of Privilege

* Rendered alert fields are never evaluated as code or shell commands.

### Risk Rating

| Threat                                  | Likelihood | Impact | Residual Risk | Status                               |
|-----------------------------------------|------------|--------|---------------|--------------------------------------|
| Hostile alert field rendered downstream | Low        | Low    | Low           | Mitigated (emitted strictly as data) |

## Bucket B6: CLI caller process and credentials

### Spoofing

* Not applicable. No local identity surface.

### Tampering

* Code-scanning scripts write no files; output goes exclusively to stdout.

### Repudiation

* Not applicable. Local read-only CLI wrapper.

### Information Disclosure

* GitHub tokens are never read, logged, or echoed by either script; only grouped alert data reaches stdout.

### Denial of Service

* Resource usage is bounded by the `gh` API call and in-memory grouping.

### Elevation of Privilege

* Runs strictly under the caller's privileges with no elevation or setuid behavior.

### Risk Rating

| Threat                            | Likelihood | Impact | Residual Risk | Status                                         |
|-----------------------------------|------------|--------|---------------|------------------------------------------------|
| Token leakage via script handling | Low        | High   | Low           | Mitigated (token owned by `gh`, never touched) |

## Enterprise Readiness Gaps

The following residual gaps combine all tracked limitations from the TM7 runtime and code-scanning CLI runtimes. Severity ratings are the project's own assessment and are not equivalent to CVSS scores.

| Id      | Gap                                                                                                                                                                                                                                                                          | Severity         | Status                                                                |
|---------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------|-----------------------------------------------------------------------|
| G-SPF-1 | Executable discovery selects from absolute installation roots and requires a valid Authenticode signature from the accepted publisher, but the harness still trusts the local TMT installation it finds, so operators must confirm the discovered binary and pinned version. | Spoofing-High    | Open; requires operator review and a trusted installation path        |
| G-SPF-2 | The PowerShell fidelity probe loads a signed .NET assembly from the discovered TMT installation in-process to deserialize a model, executing publisher code in-process.                                                                                                      | Spoofing-Med     | Open; requires a trusted installation and operator confirmation       |
| G-TAM-1 | UI Automation can still target an unintended window or pane when surface identity is ambiguous, so strict mode must remain fail-closed.                                                                                                                                      | Tampering-Med    | Open; requires surface identification discipline and human inspection |
| G-TAM-2 | Evidence files can still be modified or replaced after capture if the local environment is compromised, so bundle integrity checks remain important.                                                                                                                         | Tampering-Med    | Open; requires integrity and access controls                          |
| G-TAM-3 | Overlay and manifest tampering remain a practical risk when untrusted files are replayed, so strict schema and fingerprint validation must stay mandatory.                                                                                                                   | Tampering-Med    | Open; requires review of overlay provenance and path origin           |
| G-TAM-4 | The code-scanning `Branch` allowlist permits `.`, `..`, and `/` inside the `ref=` query segment (confined so it cannot inject query parameters or traverse the REST path, but not canonicalized) (audit: gh-code-scanning G-TAM-1).                                          | Tampering-Low    | Accepted (defense-in-depth)                                           |
| G-INF-1 | Screenshots capture the whole Threat Modeling Tool window and UIA traces carry model text. Text evidence is redacted; captured pixels are not, so retention and handling of screenshots is a policy control rather than a runtime one.                                       | InfoDisc-Med     | Open; requires retention and handling controls for pixel evidence     |
| G-EOP-1 | Output-path handling must remain confined to the runtime-owned evidence directory and reject traversal or escape attempts.                                                                                                                                                   | EoP-Med          | Open; requires path-confinement validation and monitoring             |
| G-EOP-2 | Recursive workspace deletion is restricted to a harness-created, marker-verified directory beneath `--workspace-root`; the marker is a local file and offers no protection against a compromised host.                                                                       | EoP-Med          | Open; requires local file-system integrity                            |
| G-REP-1 | Visual scores and pending overlays are not semantic approval signals, so the workflow must continue to require human review before any promotion.                                                                                                                            | Repudiation-High | Open; requires explicit review and promotion process                  |
| G-DOS-1 | TMT or UI Automation can still hit a modal or resource exhaustion state, so the runtime must continue to enforce bounded timeouts and stop conditions.                                                                                                                       | DoS-Med          | Open; requires runtime monitoring and operator response               |
| G-SUP-1 | `gh` and `jq` are external, unpinned dependencies resolved from `PATH`; the code-scanning CLI inherits their integrity and CVE posture (audit: gh-code-scanning G-SUP-1).                                                                                                    | SupplyChain-Med  | Accepted (operator keeps `gh`/`jq` patched)                           |
| G-TLS-1 | No certificate pinning for the GitHub API; TLS validation is delegated to `gh` and the system trust store (audit: gh-code-scanning G-TLS-1).                                                                                                                                 | InfoDisc-Low     | Accepted (operator-acceptable for a managed GitHub endpoint)          |

## References

* [Repository-wide security model](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md)
* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)
* [Microsoft Threat Modeling Tool](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool)
* [OWASP Top 10](https://owasp.org/www-project-top-ten/)
* [GitHub CLI (`gh`) manual](https://cli.github.com/manual/)
* [GitHub code scanning alerts REST API](https://docs.github.com/rest/code-scanning/code-scanning)

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
