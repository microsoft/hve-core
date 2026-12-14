---
title: VEX Capability
description: HVE Core's VEX capability - triage dependency vulnerabilities and draft OpenVEX documents via the SSSC Reviewer, SSSC Planner, and the vex skill
sidebar_position: 10
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
keywords:
  - VEX
  - OpenVEX
  - vulnerability triage
  - exploitability
  - CVE
  - reachability
  - security agent
tags:
  - agents
  - security
estimated_reading_time: 7
---

HVE Core delivers VEX (Vulnerability Exploitability eXchange) through the consolidated
[`supply-chain` skill](https://github.com/microsoft/hve-core/blob/main/.github/plugins/trust-and-safety/skills/security/supply-chain/SKILL.md)
(`mode=vex`, dispatching `CVE Reachability Assessor` and `Security Finding Verifier`) and the
`vex-detect` and `vex-draft` workflows (automated detection and drafting). Together they turn scanner
noise into accountable answers: scanning dependencies for known vulnerabilities, enriching each from
public advisory sources, analyzing whether the vulnerable code is reachable in HVE Core, and drafting
an [OpenVEX](https://openvex.dev/) document plus a human-readable triage report. The tooling drafts,
and a human reviews and merges. The merge-commit author is the accountable author of record, never the AI.

> [!CAUTION]
> This capability is an assistive tool. It drafts VEX status determinations for human review and does not replace professional security assessment, penetration testing, or qualified human judgment. Every status it drafts, especially `not_affected`, must be independently validated by a CODEOWNERS-required reviewer before the OpenVEX document is merged or published.

## Prerequisites

| Requirement                        | Notes                                                                                                                                                                                  |
|------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Trivy CLI v0.63.0+                 | Required for Mode 1 (full scan). Mode 2 can run from an existing scan report instead.                                                                                                  |
| Network access to advisory sources | OSV.dev, NVD API 2.0, and the GitHub Advisory Database. In a sandboxed workflow these hosts must be in the `network:` allowlist; the GitHub Advisory Database is reachable by default. |
| An OpenVEX document                | `security/vex/hve-core.openvex.json`. A foundation document with an empty `statements` array is a valid starting point.                                                                |

## How It Works

The `vex-draft` workflow (and `/supply-chain mode=vex`) runs a four-phase pipeline and delegates per-CVE exploitability analysis to the read-only `CVE Reachability Assessor` subagent:

```mermaid
flowchart LR
  accTitle: VEX Triage and OpenVEX Generation
  accDescr: The workflow scans dependencies, enriches vulnerabilities, analyzes reachability, drafts OpenVEX and triage outputs, and ends with accountable human review and merge.
    A[Scan dependencies] --> B[Enrich each CVE]
    B --> C[Analyze reachability]
    C --> D[Draft OpenVEX + report]
    D --> E([Human reviews and merges])
```

1. **Scan** the dependency set with Trivy (Mode 1) or read an existing scan report (Mode 2).
2. **Enrich** each finding from public sources. Because each source is keyed by a different identifier, the workflow collects every alias and queries each source by the id it uses: the GitHub Advisory Database and OSV.dev by the `GHSA-` or `PYSEC-` id, and NVD by the `CVE-` id. It falls back across aliases until a source resolves.
3. **Analyze** reachability for each CVE through the `CVE Reachability Assessor` subagent, tracing the import path, confirming dead code, or identifying a mitigation, with file and line citations as evidence.
4. **Draft** the OpenVEX document and a triage report, applying the document mutation contract (version bump, timestamps, preserve unrelated statements).

## Usage

Invoke `/supply-chain mode=vex` (or `/hve-core:supply-chain mode=vex` in VS Code) and describe one of two request shapes:

### Full pipeline scan (Mode 1)

Runs the complete pipeline against the repository or a scoped subdirectory.

```text
Run the full VEX pipeline for this repository.
Run the full VEX pipeline for scripts/ with product pkg:npm/@microsoft/hve-core.
```

| Input     | Required | Description                                                                 |
|-----------|----------|-----------------------------------------------------------------------------|
| `scope`   | No       | Directory or path focus to limit the scan. Defaults to the repository root. |
| `product` | No       | Product identifier in PURL format. Inferred from the manifest when omitted. |

### Triage from a report (Mode 2)

Triages an existing Trivy or OSV-Scanner JSON report without re-scanning. Use this when a scanner has already run, for example from the VEX Detection workflow.

```text
Triage the CVEs in osv-results.json and draft an OpenVEX document.
```

| Input    | Required | Description                                                |
|----------|----------|------------------------------------------------------------|
| `report` | Yes      | Path to a Trivy JSON, OSV-Scanner JSON, or SPDX-JSON file. |

## Confidence Routing

The agent classifies each finding into a confidence band, and each band constrains the status it is allowed to draft. The non-negotiable rule: when reachability or exploitability cannot be determined, the only valid status is `under_investigation`. The agent is forbidden from drafting `not_affected` at low confidence.

| Confidence                     | Reachability evidence                    | Status the agent may draft                                  |
|--------------------------------|------------------------------------------|-------------------------------------------------------------|
| High                           | Vulnerable symbol provably unreachable   | `not_affected` with a justification code and code citations |
| High                           | Vulnerable symbol on a reachable path    | `affected` with a remediation note                          |
| Medium / Low / Vendor-disputed | Reachability ambiguous or undeterminable | `under_investigation` only                                  |

The authoritative routing rules and forbidden-transition list live in the `supply-chain` skill. See the [VEX generation rules](https://github.com/microsoft/hve-core/blob/main/.github/plugins/trust-and-safety/skills/security/supply-chain/references/vex/vex-generation.md).

## Output

* The updated OpenVEX document at `security/vex/hve-core.openvex.json`, validated against the OpenVEX v0.2.0 schema.
* A markdown triage report: executive summary, per-CVE technical findings, and the generated OpenVEX JSON.
* For automated runs, a single pull request whose body follows the VEX triage template, listing each determination with its evidence, confidence band, and reviewer questions.

Every `not_affected` and `affected` determination is surfaced for the human reviewer, along with structured questions for Medium and Low confidence findings.

## Related Resources

* [VEX Verification](../../security/vex-verification.md): How consumers download, verify, and interpret the published VEX document
* [Security Model](../../security/security-model.md): VEX attestation control (SC-9)
* [OpenVEX specification](https://github.com/openvex/spec): The OpenVEX v0.2.0 format reference

---

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
