---
title: Accessibility Skill Security Model
description: STRIDE threat model for the accessibility skill scanners, runtime browser harness, generated evidence, and design-intent verification boundary
author: microsoft/hve-core
ms.date: 2026-12-14
ms.topic: reference
estimated_reading_time: 18
keywords:
  - security
  - STRIDE
  - accessibility
  - SSRF
  - browser automation
  - threat model
---
<!-- markdownlint-disable-file -->
# Accessibility Skill Security Model

This model covers the Path A axe CLI wrapper (`scripts/scan.py`), the Path B Playwright and Guidepup/NVDA runtime (`scripts/runtime_a11y/` and its Node runner), generated evidence, and offline design-intent verification. The trust buckets are Path A targets (B1), Path A toolchain supply chain (B2), target-derived output (B3), caller and filesystem authority (B4), design-intent verification (B5), Path B configuration and navigation (B6), Playwright, endpoint-managed Chrome, and NVDA desktop control (B7), and Path B evidence and child environment (B8). Each bucket enumerates all six STRIDE categories with the implemented mitigations and residual risks.

> **See also: repo-wide STRIDE model.** The [HVE Core skill security model registry](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md#skill-security-models) places this skill in the repository-wide threat model.

## Executive Summary

The accessibility skill has two browser-backed scanning paths. Path A accepts explicitly authorized HTTP(S) targets or operator-selected local files and invokes the locked axe CLI without a shell. Path B validates project configuration, authorizes its HTTP(S) base target, runs same-origin probes through Playwright's system Chrome channel, and writes bounded evidence beneath controlled run roots.

The skill controls initial destinations, configured routes and triggers, one direct-request redirect chain, machine identifiers, launch arguments, and evidence paths. It does not claim complete Chromium egress control or DNS-rebinding resistance. Endpoint application control owns system Chrome identity and patch posture, while browser-derived requests, inherited child environments, upstream parsers, and Path A remote redirects remain explicit residual risks.

### Security Posture Overview

| Dimension          | Value                                                                                                                                                                            |
|--------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Python CLI and configuration guard; Node/Playwright runners; system Chrome; axe CLI; local evidence writers; offline design-intent adapter                                       |
| Trust buckets      | B1 Path A targets, B2 Path A supply chain, B3 output, B4 caller/filesystem, B5 design intent, B6 Path B navigation, B7 browser, B8 evidence/environment                          |
| Credentials        | No first-party credential store; child processes inherit the caller environment (G-INF-3)                                                                                        |
| Network egress     | Authorized Path A HTTP(S), npm only during the explicit scanner install (`npm ci --ignore-scripts`), Path B HTTP(S) browser/direct requests, and target-derived browser requests |
| Open residual gaps | 8; highest per-skill residuals are Medium                                                                                                                                        |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: Path A remote and local targets](#bucket-b1-path-a-remote-and-local-targets)
* [Bucket B2: Path A scanner toolchain supply chain](#bucket-b2-path-a-scanner-toolchain-supply-chain)
* [Bucket B3: Target-derived output](#bucket-b3-target-derived-output)
* [Bucket B4: Caller process and filesystem authority](#bucket-b4-caller-process-and-filesystem-authority)
* [Bucket B5: Design-intent verification](#bucket-b5-design-intent-verification)
* [Bucket B6: Path B configuration and navigation](#bucket-b6-path-b-configuration-and-navigation)
* [Bucket B7: Playwright, endpoint-managed Chrome, and NVDA](#bucket-b7-playwright-endpoint-managed-chrome-and-nvda)
* [Bucket B8: Path B evidence and child environment](#bucket-b8-path-b-evidence-and-child-environment)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. `scripts/scan.py` classifies a Path A target, authorizes non-loopback HTTP(S), invokes the locked axe CLI from the `scripts/scanner_npm` install with `node` and an operator-provided ChromeDriver from PATH, normalizes JSON, and writes output.
2. `scripts/runtime_a11y/_config.py` loads Path B JSON configuration, enforces schema and URL semantics, and authorizes the base host.
3. `scripts/runtime_a11y/__main__.py` selects surfaces and probes, then starts Node/npm/PowerShell children with the caller environment.
4. `scripts/runtime_a11y/runner/*.mjs` validates navigation and identifiers, launches Playwright, drives probes, and emits evidence.
5. Playwright 1.61.1 and `@axe-core/playwright` 4.12.1 are installed from the skill-local lockfile.
6. Endpoint-managed system Chrome is selected by Playwright `channel: 'chrome'` with fixed launch arguments and an ephemeral automation profile.
7. Guidepup 0.34.0 starts the manifest-selected NVDA asset, applies isolated settings, synthesizes allowlisted input, binds the foreground Chrome window, captures bounded speech, and verifies cleanup.
8. `_intent.py` and `_projection.py` perform offline design-intent verification and rendering.
9. `runtime_a11y/evidence_bundle/` validates downstream catalogs and evidence, verifies artifact integrity, reconciles privacy-minimized reviewer supplements, and atomically composes non-attestation bundles.

### Data Flow

```mermaid
accTitle: Accessibility scanner and runtime data flow
accDescr: Operator input passes through Path A or Path B validation to browser-backed scanners and bounded local evidence.
flowchart TD
    subgraph HOST["Operator Workstation / Runner"]
        ACLI["Path A scan.py"]
        PCFG["Path B Python config guard"]
        NODE["Path B Node runner"]
        PW["Playwright 1.61.1"]
        CHROME["Endpoint-managed system Chrome"]
        NVDA["Guidepup-managed NVDA"]
        OUT["Normalized reports, traces, screenshots"]
        INTENT["Design-intent verifier"]
    end
    subgraph LOCAL["Operator-selected local filesystem"]
        FILE["Existing regular local file"]
        RECORD["Authored intent and local results"]
    end
    subgraph NPM["Locked scanner install"]
        AXE["@axe-core/cli@4.12.1 from package-lock.json"]
    end
    subgraph TARGET["Untrusted HTTP(S) target"]
        WEB["Authorized initial origin and target content"]
    end
    ACLI -->|"classify + authorize"| FILE
    ACLI -->|"node entry point, no shell"| AXE
    AXE -->|"HTTP(S) fetch and render"| WEB
    AXE -->|"JSON stdout"| ACLI
    ACLI -->|"normalized JSON write"| OUT
    PCFG -->|"validated config + inherited environment"| NODE
    NODE -->|"Playwright API"| PW
    PW -->|"channel: chrome"| CHROME
    NODE -->|"bounded commands + lifecycle"| NVDA
    NVDA -->|"OS-level input and speech capture"| CHROME
    CHROME -->|"HTTP(S) navigation and browser requests"| WEB
    NODE -->|"bounded direct request"| WEB
    NODE -->|"reports, traces, screenshots"| OUT
    RECORD -->|"YAML/JSON read"| INTENT
    INTENT -->|"digest-bound verification output"| OUT
```

## Trust Boundaries

### Boundary Diagram

```text
┌───────────────────────────────────────────────────────────────────┐
│ TRUST BOUNDARY: Operator Workstation / Runner                     │
│  Path A CLI ── axe CLI       Path B Python ── Node ── Playwright  │
│       │                            │                    │           │
│       └────────────── evidence writers ────────────────┘           │
│                               │                     system Chrome  │
└──────────┬────────────────────┼──────────────────────────┬─────────┘
           │ npm                │ local file/evidence      │ HTTP(S)
   ┌───────▼────────┐   ┌───────▼────────────────┐   ┌─────▼──────────┐
   │ npm registry  │   │ Operator filesystem    │   │ Untrusted web  │
   │ package input │   │ selected files/output  │   │ target/content │
   └────────────────┘   └────────────────────────┘   └────────────────┘
```

### Boundary Descriptions

| Boundary                                           | Assets Protected                                            | Controls Enforced                                                                                                                                                                                                                      |
|----------------------------------------------------|-------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Path A CLI target to classifier                    | Host network position, local filesystem, argument semantics | Reject leading dash, credentials, unsupported/ambiguous schemes, network shares, remote file authorities, missing files, and directories. Classify before the scanner starts                                                           |
| Path A remote HTTP(S) target                       | Internal services reachable from the workstation            | Loopback permitted by default; other hosts require `--allow-host` or `--allow-external`; residual redirect, DNS, subresource, and browser egress remains G-INF-1                                                                       |
| Path A local filesystem                            | Operator-selected local content                             | Accept an explicit existing regular local path or local `file:` URI; reject network-shaped resolved paths before any filesystem probe; reject non-local authority; access runs as the operator and is not repository-confined          |
| npm registry                                       | Path A scanner integrity                                    | Exact axe CLI version and transitive versions in the scanner-local `package-lock.json`, with public registry URLs and `sha512` integrity. `npm ci --ignore-scripts` installs without lifecycle scripts. Registry trust remains G-SUP-1 |
| Path B config and CLI to Python guard              | Browser destination and host network position               | JSON Schema; absolute credential-free HTTP(S); host authorization; external authorization never overrides scheme validation                                                                                                            |
| Path B config/environment to JavaScript navigation | Navigation and artifact identity                            | Reassert and reauthorize the effective HTTP(S) base URL after CLI overrides; route paths and trigger destinations remain same-origin; portable path-bearing identifiers are rejected before writes                                     |
| Python to Node/npm/PowerShell child                | Caller environment and execution context                    | Argument-list spawning; full inherited environment is explicit residual G-INF-3                                                                                                                                                        |
| Playwright and Guidepup to system Chrome and NVDA  | Browser/AT identity, foreground input target, desktop state | Fixed Chrome channel; manifest-selected NVDA asset; exact journey selection; allowlisted commands; foreground-window binding; partial-start ownership; bounded teardown; endpoint owns binary identity and patching (G-SUP-2, G-EOP-1) |
| Browser and direct requests to web content         | Host network position and target-derived data               | Broken-link direct requests retry GET after unsupported HEAD responses and use at most five validated same-origin redirect hops; no complete browser redirect, DNS, worker, socket, download, or process-egress control                |
| Browser/runner to evidence                         | Artifact integrity and confidentiality                      | Portable identifiers, run-root containment, bounded normalized shape, hashes where supported, and target-derived content treated as untrusted                                                                                          |
| Design-intent record to verifier                   | Human decision integrity                                    | Safe YAML loading, schema/semantic validation, digest binding, contained atomic writes, and no generator-authored override                                                                                                             |

## Assets

| Id | Asset                                 | Lifetime                | Notes                                                                                                                                                     |
|----|---------------------------------------|-------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| A1 | Authorized remote target              | Invocation              | Initial HTTP(S) target and same-origin configured navigation                                                                                              |
| A2 | Operator-selected local file          | Invocation              | Explicit existing regular file; readable with operator permissions; not repository-confined                                                               |
| A3 | Path A and Path B toolchains          | Installation/invocation | axe CLI and its scanner-local dependencies, skill-local Node dependencies, Python environment, operator-managed ChromeDriver from PATH, and system Chrome |
| A4 | Runtime configuration and environment | Invocation              | Project config, CLI values, and inherited child environment                                                                                               |
| A5 | Browser and AT execution context      | Invocation              | Ephemeral Playwright context/profile, endpoint-managed Chrome, Guidepup-managed NVDA, and foreground window binding                                       |
| A6 | Reports and runtime evidence          | Run lifetime            | JSON, traces, screenshots, measurements, transcripts, and hashes                                                                                          |
| A7 | Design-intent record                  | Repository lifetime     | Human-authored committed source that the skill reads but does not rewrite                                                                                 |
| A8 | Verification artifact                 | CI/run lifetime         | Digest-bound result generated beside the authored record                                                                                                  |

## Adversaries

| Id    | Adversary                                                                     | In-scope mitigations                                                                                                         |
|-------|-------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Caller supplying a hostile target, route, trigger, identifier, or output path | URL and host authorization, same-origin navigation, portable identifiers, containment, and argument-list execution           |
| ADV-b | Hostile target or page content                                                | Browser isolation properties, bounded direct redirects, defensive normalization, target-derived content treated as untrusted |
| ADV-c | Compromised scanner, dependency, or browser                                   | Version/lock pins, endpoint application control, fixed Chrome channel, and explicit residual gaps                            |
| ADV-d | Repository contributor tampering with config, intent, or evidence paths       | Schema/semantic validation, no-follow containment where implemented, atomic writes, and digest binding                       |
| ADV-e | Less-trusted process observing inherited environment or generated evidence    | No first-party secret handling; explicit environment and evidence residuals; operators control deployment trust              |

## Bucket B1: Path A remote and local targets

### Spoofing

* The classifier parses HTTP(S) authority before host authorization and rejects credentials. The skill does not authenticate target identity beyond URL and endpoint transport behavior.

### Tampering

* Target text is classified before subprocess execution. Local targets become canonical file URIs; remote targets retain their authorized HTTP(S) form.
* Target content remains untrusted browser input and can influence accessibility results.

### Repudiation

* The normalized result records the resolved target. The skill does not provide durable network-request non-repudiation.

### Information Disclosure

* Loopback HTTP(S) is allowed by default. Non-loopback hosts require a repeated host allowlist value or explicit external confirmation.
* Initial authorization does not bind later DNS answers or constrain every redirect and browser-derived request (G-INF-1).
* Local-file access is intentional operator authority. Existing regular files are not limited to the repository, and the skill avoids claiming confinement that it does not enforce.

### Denial of Service

* Hostile pages and large local files can consume browser CPU or memory. Invocation remains operator-scoped and upstream browser limits apply.

### Elevation of Privilege

* Network shares, non-local file authorities, leading-dash targets, and shell interpretation are rejected. Network-shaped targets are rejected before any filesystem probe: the raw target is checked with separators normalized, so mixed forms such as `/\server\share` and Windows NT-namespace paths such as `\??\UNC\server\share` are caught, and the parsed, home-expanded path is checked as well. Network-shaped paths are also rejected at the filesystem boundary on the resolved path, so a `file:` URI cannot decode into a UNC path and elicit an outbound request before the scan starts. Reads still occur with the invoking user's filesystem permissions.

### Risk Rating

| Threat                                                                            | Likelihood | Impact | Residual Risk | Status                        |
|-----------------------------------------------------------------------------------|------------|--------|---------------|-------------------------------|
| Remote target reaches unintended internal service after authorization or redirect | Med        | High   | Med           | Partially Mitigated (G-INF-1) |
| Operator selects a sensitive local regular file                                   | Low        | High   | Low           | Accepted operator capability  |
| Hostile target exhausts local browser resources                                   | Low        | Med    | Low           | Partially Mitigated           |

## Bucket B2: Path A scanner toolchain supply chain

### Spoofing

* The axe CLI version is exact in the scanner-local `package-lock.json`, which records public registry URLs and `sha512` integrity values for every installed package. A scanner-local npm project prevents npm from inheriting project configuration from an adopting repository. A registry compromise that alters a release before it is locked remains G-SUP-1.

### Tampering

* `node <scanner-local install>/node_modules/@axe-core/cli/dist/src/bin/cli.js --chromedriver-path=<PATH driver> --stdout -- <target>` runs from the scanner-local install and uses an argument list and parser boundary without a shell.
* The scanner does not resolve the axe package at scan time. `npm ci --ignore-scripts` skips the ChromeDriver package's download script, so Path A drives endpoint-managed system Chrome through the ChromeDriver executable that the operator supplies on PATH, resolved to an absolute path before changing the subprocess working directory. The operator owns Chrome and ChromeDriver patch posture.

### Repudiation

* npm install logs are external to the skill. Path A generates no package-resolution audit record at scan time.

### Information Disclosure

* The subprocess receives the resolved target and inherited environment. The wrapper adds no credential material.

### Denial of Service

* A missing Node.js, an uninstalled scanner, or an absent ChromeDriver produces a typed exit `2` before the scanner starts. Scanner failure produces exit `1`. Neither degrades silently.

### Elevation of Privilege

* Shell injection through the target is mitigated by argument-list invocation and leading-dash rejection. System Chrome and ChromeDriver parser exploitation driven by Path A remains G-TAM-1.

### Risk Rating

| Threat                                             | Likelihood | Impact | Residual Risk | Status                       |
|----------------------------------------------------|------------|--------|---------------|------------------------------|
| Substituted pinned scanner package                 | Low        | High   | Low           | Mitigated (G-SUP-1 residual) |
| Target argument command injection                  | Low        | High   | Low           | Mitigated                    |
| Path A Chrome and ChromeDriver parser exploitation | Low        | High   | Med           | Operator-patched (G-TAM-1)   |

## Bucket B3: Target-derived output

### Spoofing

* Output does not establish an identity. Target-reported text and metadata are data, not authority.

### Tampering

* Path A requires valid JSON holding a single result object, unwrapping the one-element array that `--stdout` prints, and emits a fixed normalized shape: each violation's `id`, `impact`, and `description` are strings capped at 1,024 characters, non-string values become empty strings, and `nodes` is counted only when it is a list. Path B validates and contains generated artifacts according to each evidence writer's contract.

### Repudiation

* Run metadata, artifact hashes where present, target identifiers, and intent digests support traceability. The skill does not claim cryptographic non-repudiation.

### Information Disclosure

* Target-controlled rule descriptions, URLs, DOM snapshots, screenshots, traces, announcements, and metadata can enter evidence (G-INF-2).
* Traces and screenshots can preserve page content. Operators must avoid targets containing personal or secret data unless the owning workflow permits that evidence.

### Denial of Service

* Normalized Path A results bound propagated structure. Path B limits specific collections and artifact sizes where configured, but browser-generated evidence can still be large.

### Elevation of Privilege

* Evidence is never interpreted as instructions by the runtime. Downstream agents and users must retain the untrusted-content boundary.

### Risk Rating

| Threat                                        | Likelihood | Impact | Residual Risk | Status                        |
|-----------------------------------------------|------------|--------|---------------|-------------------------------|
| Target-derived content leaks through evidence | Med        | Med    | Med           | Partially Mitigated (G-INF-2) |
| Malformed scanner output changes control flow | Med        | Low    | Low           | Mitigated                     |
| Oversized browser evidence consumes disk      | Low        | Med    | Low           | Partially Mitigated           |

## Bucket B4: Caller process and filesystem authority

### Spoofing

* The CLIs run as the invoking OS user and do not assert a separate identity.

### Tampering

* Argument parsers, typed configuration, path containment, regular-file checks, and portable identifiers constrain caller-selected values at their owning boundaries.

### Repudiation

* Deterministic exit codes and run metadata identify success, usage failure, and runtime failure, but caller identity is not independently attested.

### Information Disclosure

* The caller can direct output to paths writable by that user. The skill does not elevate permissions or protect data from the invoking user.

### Denial of Service

* The caller controls invocation frequency and target selection. The skill runs no shared network listener.

### Elevation of Privilege

* Output and local-file operations execute with caller privileges. Existing no-follow and containment controls protect runtime-owned paths; arbitrary caller-owned output remains operator authority.

### Risk Rating

| Threat                                               | Likelihood | Impact | Residual Risk | Status                                |
|------------------------------------------------------|------------|--------|---------------|---------------------------------------|
| Operator overwrites an unintended writable output    | Low        | Med    | Low           | Accepted operator authority           |
| Repository path redirection targets runtime evidence | Low        | High   | Low           | Mitigated where runtime owns the path |

## Bucket B5: Design-intent verification

### Spoofing

* The adapter evaluates local authored input against local results and does not assert external identity.

### Tampering

* Duplicate-key rejection, safe YAML loading, authored schema and semantic validation, boolean-only blocking, identifier validation, and deterministic digest binding protect the verification contract.
* The verifier reads human override outcome only to derive effective gate behavior; it does not rewrite the observed outcome or authored record.

### Repudiation

* Verification output records intent and expectation identities plus a digest of the authored revision. Human override metadata remains in the authored record.

### Information Disclosure

* Verification artifacts echo authored identifiers and selected rationale-adjacent metadata but are not designed to carry credentials.

### Denial of Service

* Malformed structures fail with typed errors before partial verification output is accepted.

### Elevation of Privilege

* Directory handles, no-follow checks, regular-file enforcement, exclusive temporary files, and handle-relative atomic rename mitigate repository-controlled output redirection on supported platforms.

### Risk Rating

| Threat                                                  | Likelihood | Impact | Residual Risk | Status                       |
|---------------------------------------------------------|------------|--------|---------------|------------------------------|
| Consuming project skips equivalent authoring validation | Med        | Med    | Med           | Accepted repository boundary |
| Symlink redirects verification output                   | Low        | High   | Low           | Mitigated                    |
| Malformed record creates ambiguous outcome              | Low        | Med    | Low           | Mitigated                    |

## Bucket B6: Path B configuration and navigation

### Spoofing

* The Python guard requires an absolute credential-free HTTP(S) base URL with a host, then permits loopback, a configured host allowlist, or explicit external authorization. A CLI base-URL override re-enters this guard before `run-all` or `probe` can start browser work.
* The JavaScript runner reasserts the HTTP(S) invariant before browser launch.

### Tampering

* JSON Schema and Python semantic validation reject invalid configuration before child execution. Configured route paths remain relative to the base origin.
* Navigate and visit triggers resolve relative or absolute HTTP(S) against the authorized origin and reject origin changes before permissive action handling.

### Repudiation

* Selected probe, surface, state, target, and result metadata provide run attribution. No remote server identity attestation is claimed.

### Information Disclosure

* External authorization controls the configured initial host, not every browser-derived request. Route and trigger same-origin checks reduce explicit navigation authority but do not create a network firewall.

### Denial of Service

* Invalid targets and identifiers fail before browser work. Authorized pages can still stall or consume resources within probe-specific timeouts and browser behavior.

### Elevation of Privilege

* Protocol-relative, unsupported-scheme, credential-bearing, malformed, and off-origin configured navigation is rejected. Explicit external authorization never overrides scheme or trigger-origin policy.

### Risk Rating

| Threat                                                             | Likelihood | Impact | Residual Risk | Status              |
|--------------------------------------------------------------------|------------|--------|---------------|---------------------|
| Configured navigation escapes the authorized origin                | Low        | High   | Low           | Mitigated           |
| Authorized target causes browser resource exhaustion               | Low        | Med    | Low           | Partially Mitigated |
| External authorization is mistaken for browser-wide egress control | Med        | Med    | Med           | Documented residual |

## Bucket B7: Playwright, endpoint-managed Chrome, and NVDA

### Spoofing

* Playwright selects `channel: 'chrome'`; launch-bound preflight records the browser-reported version. Guidepup selects the manifest-owned NVDA asset and records its version and effective settings. Binary signature, installation provenance, and patch posture are owned by endpoint controls (G-SUP-2).
* The one-time Guidepup setup package name, version, and canonical public registry are fixed. Both setup commands run from the isolated `scripts/runtime_a11y` npm project so an adopting repository cannot select their registry.

### Tampering

* Playwright, axe, and Guidepup dependencies are locked in the skill-local package lock. Chrome receives fixed hardening arguments; NVDA receives isolated settings and allowlisted commands; generic caller arguments are not accepted.
* Target content reaches independent Playwright/system-Chrome parser and rendering surfaces (G-TAM-2).

### Repudiation

* Readiness records Chrome, Guidepup, NVDA asset, profile, and foreground-window evidence. It does not attest binary hashes or signatures.

### Information Disclosure

* Browser requests originate from the workstation network position. NVDA speech can contain target-derived text and remains restricted evidence. No complete interception policy constrains redirects, subresources, Service Workers, WebSockets, downloads, DNS changes, peer IPs, or browser-internal connections.
* The broken-link direct-request helper is narrower: it disables automatic redirects, retries with GET when HEAD returns 405 or 501, and follows at most five validated same-origin HTTP(S) hops.

### Denial of Service

* Browser or NVDA launch, foreground binding, and cleanup failures fail readiness. Partial NVDA starts retain cleanup ownership, failed-start retries require proven cleanup, and browser teardown is bounded. Hostile content or endpoint instability can still exhaust, crash, or stall an authorized run.

### Elevation of Privilege

* Playwright creates an ephemeral automation profile and does not receive a caller-controlled user-data directory or generic launch arguments. NVDA commands synthesize OS-level input only after foreground binding, but focus can still change between verification and dispatch (G-EOP-1). Browser sandbox and endpoint policy remain external controls.

### Risk Rating

| Threat                                                  | Likelihood | Impact | Residual Risk | Status                        |
|---------------------------------------------------------|------------|--------|---------------|-------------------------------|
| Substituted or stale system Chrome                      | Low        | High   | Med           | Endpoint-owned (G-SUP-2)      |
| Browser/parser exploitation by target content           | Low        | High   | Med           | Partially Mitigated (G-TAM-2) |
| Browser-derived request reaches unintended destination  | Med        | High   | Med           | Accepted workstation residual |
| Synthesized NVDA input reaches the wrong foreground app | Low        | High   | Med           | Partially Mitigated (G-EOP-1) |

## Bucket B8: Path B evidence and child environment

### Spoofing

* Probe, route, surface, state, journey, and visual-review machine identifiers use one portable grammar and are validated before path construction. The grammar rejects trailing-dot aliases and Windows reserved device names, including device names followed by an extension.
* Configuration-supplied aliases do not override a schema-validated identifier. The calibration journey identifier is taken from the validated `id` and re-asserted before any path is composed.
* Reviewer and approver claims complete evidence only when stable pseudonymous identifiers and record digests match a current downstream-produced registry snapshot for the declared method scope.

### Tampering

* Runtime-owned evidence uses contained roots, regular-file checks, atomic patterns, and hashes where supported. Invalid identifiers are rejected rather than normalized into collisions.
* Calibration evidence paths are asserted to remain beneath the resolved run root before any directory is created, so a configured identifier cannot steer a write outside that root.
* Visual-review artifact paths carry route, surface, and state as separate validated segments, so distinct routes sharing a surface and state cannot overwrite each other's evidence.
* Evidence composition validates closed schemas, domain-separated digests, artifact bytes, expected/deferred obligation partitions, and prior-bundle continuity before atomic finalization.

### Repudiation

* Evidence records probe, surface, state, timestamps, browser metadata, source and bundle hashes, and reviewer-history continuity where available. It is traceability evidence, not a non-repudiation guarantee.

### Information Disclosure

* Python-spawned Node/npm/PowerShell children inherit the complete caller environment (G-INF-3). The skill does not claim secret filtering.
* Traces, screenshots, transcripts, and measurements can include target content as described in B3.
* Ordinary composed bundles reject raw speech, transcript paths, credential-shaped values, and unrestricted reviewer identity. A downstream registry producer remains responsible for minimizing its snapshot before invocation.

### Denial of Service

* Artifact limits and bounded collections constrain selected outputs. Child tools and browser evidence can still consume local process, disk, and memory resources.
* Large caller catalogs and evidence histories can consume memory during pure composition; downstream workflows own input size and retention policy.

### Elevation of Privilege

* Child commands use argument lists and fixed runner modules. Environment inheritance can alter tool behavior, but no untrusted caller-to-command-string boundary is introduced.

### Risk Rating

| Threat                                                   | Likelihood | Impact | Residual Risk | Status                        |
|----------------------------------------------------------|------------|--------|---------------|-------------------------------|
| Ambient secret exposed to a child process                | Low        | High   | Med           | Accepted residual (G-INF-3)   |
| Identifier collision or path traversal corrupts evidence | Low        | High   | Low           | Mitigated                     |
| Target content leaks through trace or screenshot         | Med        | Med    | Med           | Partially Mitigated (G-INF-2) |

## Enterprise Readiness Gaps

The following limitations let operators choose an appropriate execution environment. Severity values are project assessments, not CVSS scores.

| Id      | Gap                                                                                                                                                                                                                                                                                                                                             | Severity        | Status                                                                                                                                              |
|---------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| G-SUP-1 | Path A installs `@axe-core/cli@4.12.1` and its transitive packages from the committed scanner-local `package-lock.json`, with `sha512` integrity checked by `npm ci --ignore-scripts`. The lock records what the registry served when it was generated, so a release compromised before it was locked is accepted by the lock. (audit: A-SUP-1) | SupplyChain-Low | Accepted residual: review lockfile diffs against the upstream release before merging, and rerun `npm ci --ignore-scripts` after each upgrade        |
| G-INF-1 | Path A authorizes the initial remote HTTP(S) host, but browser redirects, DNS rebinding/address changes, subresources, Service Workers, WebSockets, downloads, and browser-internal requests can still use the workstation network position. (audit: A-SSRF-1)                                                                                  | InfoDisc-Med    | Run only against intended targets from a network position with matching trust; use network-level egress policy for stronger isolation               |
| G-TAM-1 | Path A drives operator-managed system Chrome through an operator-supplied ChromeDriver on PATH, exposing browser and WebDriver parser and rendering surfaces to untrusted target content. (audit: A-BRWS-1)                                                                                                                                     | Tampering-Med   | Operator owns system Chrome and ChromeDriver patching, keeps the locked axe CLI current, and isolates hostile targets                               |
| G-INF-2 | Reports, traces, screenshots, transcripts, and metadata from both paths can reproduce target-controlled content. (audit: A-INF-1)                                                                                                                                                                                                               | InfoDisc-Med    | Treat evidence as untrusted and avoid secret or personal-data targets unless the workflow permits retention                                         |
| G-SUP-2 | Path B selects endpoint-managed system Chrome but does not authenticate its binary, signature, installation source, or patch posture                                                                                                                                                                                                            | SupplyChain-Med | Endpoint application control and patch management own Chrome trust                                                                                  |
| G-TAM-2 | Playwright and system Chrome expose an independent parser, rendering, and automation surface to target content                                                                                                                                                                                                                                  | Tampering-Med   | Keep locked dependencies and Chrome patched; use controlled workstations for untrusted content                                                      |
| G-INF-3 | Node/npm/PowerShell children inherit the caller environment, which may contain ambient secrets or behavior-changing settings                                                                                                                                                                                                                    | InfoDisc-Med    | Run in a least-privilege environment and avoid unrelated secrets; filtering awaits a supported cross-platform contract                              |
| G-EOP-1 | Guidepup/NVDA sends OS-level input after foreground-window verification, but another application or system dialog can steal focus between verification and command dispatch                                                                                                                                                                     | EoP-Med         | Reserve an unlocked interactive desktop, bind Chrome before and after action boundaries, use exact journey selection, and stop on focus uncertainty |

Path A local-file scanning is not folded into G-INF-1. It is an explicit operator-authorized capability to read any selected existing regular local file with the operator's permissions, without repository confinement. A separate local-file disclosure gap is warranted only if a less-trusted caller or confinement requirement becomes supported.

## References

* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)
* [OWASP Server-Side Request Forgery Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html)
* [Playwright BrowserType launch options](https://playwright.dev/docs/api/class-browsertype#browser-type-launch)
* [Playwright request routing](https://playwright.dev/docs/network#handle-requests)
* [Python URL parsing security](https://docs.python.org/3/library/urllib.parse.html#url-parsing-security)
* [Accessibility skill](SKILL.md)
* [Repository security model](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md)

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.