---
title: Supply Chain Skill Security Model
description: STRIDE threat model for the supply-chain skill runtime (scripts/vex_gate.py) organized by assets, adversaries, and trust buckets (untrusted detection-issue body parsing, OpenVEX document parsing, gate decision with adjacent workflow-owned fetch) with in-code mitigations and acknowledged enterprise readiness gaps
author: microsoft/hve-core
ms.date: 2026-12-13
ms.topic: reference
estimated_reading_time: 7
keywords:
  - security
  - STRIDE
  - supply-chain
  - vex
  - openvex
  - threat model
---
<!-- markdownlint-disable-file -->
# Supply Chain Skill Security Model

This document records the STRIDE threat model for the `supply-chain` skill's executable runtime, `scripts/vex_gate.py`. The model is organized by trust bucket: untrusted detection-issue body parsing (B1), OpenVEX document parsing (B2), and the gate decision with its adjacent workflow-owned fetch (B3). Each bucket enumerates all six STRIDE categories with the in-code mitigations that address them. Assets and adversaries are enumerated first. Acknowledged enterprise readiness gaps are listed at the end.

All other files in the `supply-chain` skill (`SKILL.md`, `references/`, `assets/`) are non-executable markdown, JSON schemas, and YAML templates. `scripts/vex_gate.py` is a deterministic gate: it reads a detection-issue body from **stdin**, reads an OpenVEX JSON document from a **local path** passed as its first argument, decides whether automated VEX drafting should proceed, and returns an exit code (`0` proceed, `1` skip, or `2` when the path argument is missing). It handles no credentials, opens no network connection, spawns no subprocess, writes no files, and parses JSON with `json.loads` (never `pickle` or a YAML object loader). The upstream fetch of the issue body, the OpenVEX document, and this gate script itself — and the `GH_TOKEN` those calls use — is a separate, workflow-owned step (`gh issue view` and `gh api`) governed by read-only `contents` / `issues` permissions.

> **See also: repo-wide STRIDE model.** The [HVE Core skill security model registry](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md#skill-security-models) places this runtime in the repository-wide threat model.

## Executive Summary

The `supply-chain` skill's highest-risk executable behavior is **parsing an externally authorable GitHub issue body** (the VEX detection issue) to decide whether an AI drafting workflow spends credits. Finding IDs are extracted only from the first cell of each markdown table row and only when they match an anchored vulnerability-ID allowlist (`^(?:CVE|GHSA|PYSEC|OSV|RUSTSEC|GO|GMS|GLSA|DSA|USN|ALSA|ELSA|RHSA)-[0-9A-Za-z._:-]+$`), so header rows, separator rows, and injected free-text cannot register as findings. The regex has no nested quantifiers, preventing catastrophic backtracking. The OpenVEX document is read with `json.loads` and walked for statement `status` values only; a corrupt or unreadable document is caught and treated as absent, making the gate **proceed** (favoring triage over a silent skip). Residual risk concentrates in gate-decision tampering by a party with issue-edit access and AI-credit consumption from a forced proceed.

### Security Posture Overview

| Dimension          | Value                                                                                                                                               |
|--------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Local Python CLI (`scripts/vex_gate.py`); anchored-regex parse of untrusted issue body (stdin); `json.loads` of a local OpenVEX doc; exit code only |
| Trust buckets      | B1 detection-issue body parsing, B2 OpenVEX document parsing, B3 gate decision + adjacent workflow fetch                                            |
| Credentials        | None handled or persisted (upstream `GH_TOKEN` is workflow-owned)                                                                                   |
| Network egress     | None (upstream `gh api` / `gh issue view` fetch is workflow-owned)                                                                                  |
| Open residual gaps | 2 (Tamper-Low gate-suppression; DoS-Low forced-proceed AI-credit consumption)                                                                       |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: Untrusted detection-issue body parsing](#bucket-b1-untrusted-detection-issue-body-parsing)
* [Bucket B2: OpenVEX document parsing](#bucket-b2-openvex-document-parsing)
* [Bucket B3: Gate decision and adjacent workflow fetch](#bucket-b3-gate-decision-and-adjacent-workflow-fetch)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. `scripts/vex_gate.py` — reads the detection-issue body from stdin, extracts finding IDs with an anchored allowlist regex (`parse_finding_ids`), reads the OpenVEX document from `argv[1]` with `json.loads`, walks its `statements` for terminal statuses (`_iter_statement_ids` / `all_terminal`), and returns `0` (proceed), `1` (skip), or `2` (missing argument). No network, credentials, subprocess, or file writes.
2. `SKILL.md`, `references/**`, `assets/**` — non-executable knowledge, schemas, and templates; no runtime surface.

### Data Flow

```mermaid
flowchart TD
    subgraph WF["vex-draft workflow (separate, workflow-owned boundary)"]
        FETCH["gh issue view / gh api<br/>(GH_TOKEN; contents+issues: read)"]
    end
    subgraph RUNNER["CI pre-activation job (trust zone)"]
        BODY["Detection-issue body<br/>(untrusted, via stdin)"]
        DOC["hve-core.openvex.json<br/>(repo file, via argv path)"]
        GATE["vex_gate.py"]
        CODE["Exit code 0=proceed / 1=skip"]
    end
    FETCH -.->|"pipes issue body on stdin"| BODY
    FETCH -.->|"writes fetched doc to temp path"| DOC
    BODY -->|"anchored allowlist regex parse"| GATE
    DOC -->|"json.loads + statement-status walk"| GATE
    GATE -->|"exact-match terminal check"| CODE
```

## Trust Boundaries

### Boundary Diagram

```text
┌───────────────────────────────────────────────────────────┐
│ TRUST BOUNDARY: vex-draft workflow (pre-activation)       │
│  ┌──────────────────────────────────────────────────────┐ │
│  │ gh issue view / gh api  (GH_TOKEN; read-only scopes) │ │
│  └──────────────────────────────────────────────────────┘ │
└───────────────────────────┬───────────────────────────────┘
                            │ issue body on stdin + fetched doc at temp path
        ┌───────────────────▼─────────────────────────────┐
        │ TRUST BOUNDARY: CI pre-activation job           │
        │  ┌────────────┐  ┌─────────────┐  ┌───────────┐ │
        │  │ vex_gate.py│  │ issue body +│  │ exit code │ │
        │  │            │  │ OpenVEX doc │  │ 0 / 1     │ │
        │  └────────────┘  └─────────────┘  └───────────┘ │
        └─────────────────────────────────────────────────┘
```

### Boundary Descriptions

| Boundary              | Assets Protected                      | Controls Enforced                                                                                                            |
|-----------------------|---------------------------------------|------------------------------------------------------------------------------------------------------------------------------|
| vex-draft workflow    | Fetch integrity, `GH_TOKEN`           | Read-only `contents` / `issues` scopes; deterministic detection issue (bot-owned, `automated`-labelled); credit budgets      |
| CI pre-activation job | Gate-decision integrity, host process | Anchored allowlist regex (no ReDoS); `json.loads` only (no gadget); caught decode errors fail toward proceed; exit code only |

## Assets

| Id | Asset                     | Lifetime                | Notes                                                                              |
|----|---------------------------|-------------------------|------------------------------------------------------------------------------------|
| A1 | Detection-issue body      | Read-only via stdin     | Untrusted; GitHub issue body that external parties may be able to edit             |
| A2 | OpenVEX document          | Read-only via argv path | `security/vex/hve-core.openvex.json`; repo-controlled; parsed with `json.loads`    |
| A3 | Gate decision (exit code) | Ephemeral               | Governs whether the AI drafting workflow spends credits                            |
| A4 | vex-draft workflow fetch  | External                | Owns the `gh api` / `gh issue view` call and `GH_TOKEN`; governed by its own model |

## Adversaries

| Id    | Adversary                                                      | In-scope mitigations                                                                                                                                |
|-------|----------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Party with issue-edit access crafting the detection-issue body | Anchored allowlist regex reads only first-cell IDs; injected non-ID rows cannot add findings; detection issue is bot-owned and `automated`-labelled |
| ADV-b | Corrupt or malformed OpenVEX document                          | `json.loads` (no `pickle`/YAML gadget); `JSONDecodeError` / `OSError` caught and treated as absent (gate proceeds toward triage)                    |
| ADV-c | Attacker targeting the upstream fetch or `GH_TOKEN`            | Fetch is delegated to the vex-draft workflow and bounded by its read-only permissions and credit budgets (adjacent boundary)                        |

## Bucket B1: Untrusted detection-issue body parsing

### Spoofing

* Not applicable. The issue body carries no identity claim; it is treated as opaque data.

### Tampering

* `parse_finding_ids` inspects only the first cell of each `|`-delimited row and accepts a token only when it matches the anchored vulnerability-ID allowlist. Header rows, separator rows, and free-text cells are ignored. Tampering can at most suppress drafting via malformed rows (G-TAM-1) or force a proceed via injected valid IDs (G-DOS-1); neither writes state.

### Repudiation

* Not applicable. The parser claims no attribution over input content.

### Information Disclosure

* Only first-cell tokens are read; output is an exit code plus a generic proceed/skip message that echoes no body content.

### Denial of Service

* The anchored allowlist regex has no nested quantifiers (no ReDoS); parsing is a single linear pass bounded by GitHub issue-length limits.

### Elevation of Privilege

* No `eval`, dynamic import, or subprocess exists; text is only matched and compared.

### Risk Rating

| Threat                                           | Likelihood | Impact | Residual Risk | Status                                                     |
|--------------------------------------------------|------------|--------|---------------|------------------------------------------------------------|
| Crafted issue body forces skip (suppress draft)  | Low        | Low    | Low           | Bounded (bot-owned issue; manual triage remains) (G-TAM-1) |
| Crafted issue body forces proceed (burn credits) | Low        | Med    | Low           | Bounded (workflow credit budgets) (G-DOS-1)                |

## Bucket B2: OpenVEX document parsing

### Spoofing

* Not applicable. The document asserts no identity to the gate.

### Tampering

* Parsed read-only with `json.loads` (never `pickle` or YAML object loader); `_iter_statement_ids` validates container types with `isinstance` guards.

### Repudiation

* Not applicable. No attribution is claimed over the document.

### Information Disclosure

* Only statement statuses and vulnerability identifiers are inspected; document contents never appear in output.

### Denial of Service

* Single linear scan over `statements`; `JSONDecodeError` and `OSError` are caught and treated as absent rather than crashing.

### Elevation of Privilege

* Parsing performs no execution and no file writes.

### Risk Rating

| Threat                                        | Likelihood | Impact | Residual Risk | Status                                            |
|-----------------------------------------------|------------|--------|---------------|---------------------------------------------------|
| Malformed JSON crashes or subverts the gate   | Low        | Low    | Low           | Mitigated (`json.loads`; decode errors → proceed) |
| Corrupt document silently suppresses drafting | Low        | Low    | Low           | By design (fail-open toward triage)               |

## Bucket B3: Gate decision and adjacent workflow fetch

### Spoofing

* Not applicable to the script. Upstream authentication uses workflow-owned `GH_TOKEN`.

### Tampering

* Exit code (`0` proceed / `1` skip) governs AI workflow execution; forced proceeds are bounded by workflow daily/max credit budgets and `skip-if-match: is:pr` (G-DOS-1).

### Repudiation

* The gate prints its proceed/skip decision and reason to stdout, attributable through GitHub Actions logs.

### Information Disclosure

* Emits only an exit code and generic decision message; persists nothing.

### Denial of Service

* `O(findings)` runtime in a short-lived non-privileged job; fallback proceed on fetch failure is bounded by workflow credit budgets and `skip-if-match` (G-DOS-1).

### Elevation of Privilege

* No subprocess, no credential access, and no repository writes.

### Risk Rating

| Threat                             | Likelihood | Impact | Residual Risk | Status                                              |
|------------------------------------|------------|--------|---------------|-----------------------------------------------------|
| Forced proceed consumes AI credits | Low        | Med    | Low           | Bounded (credit budgets; `skip-if-match`) (G-DOS-1) |
| Gate decision unattributable       | Low        | Low    | Low           | Mitigated (stdout reason + Actions logs)            |

## Enterprise Readiness Gaps

The following are known limitations recorded so operators can make informed deployment decisions. Severity ratings are the project's own assessment and are not equivalent to a CVSS score.

| Id      | Gap                                                                                                                                           | Severity   | Status                                                                                                                           |
|---------|-----------------------------------------------------------------------------------------------------------------------------------------------|------------|----------------------------------------------------------------------------------------------------------------------------------|
| G-TAM-1 | A party with edit access to the detection issue can malform its finding rows to suppress auto-drafting (forced skip) (audit: vex G-TAM-1).    | Tamper-Low | Bounded: detection issue is created by the deterministic `vex-detect` bot and `automated`-labelled; manual triage still applies. |
| G-DOS-1 | A well-formed injected finding row (with no terminal OpenVEX statement) forces a proceed, consuming AI drafting credits (audit: vex G-DOS-1). | DoS-Low    | Bounded: workflow enforces daily/max AI-credit budgets and `skip-if-match: is:pr` to pause drafting.                             |

## References

* [Repository-wide security model](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md)
* [OpenVEX v0.2.0 specification](https://github.com/openvex/spec/blob/main/OPENVEX-SPEC.md)
* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
