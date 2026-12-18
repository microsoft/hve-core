# VEX Capability

HVE Core delivers Vulnerability Exploitability eXchange (VEX) through `/supply-chain mode=vex` (`hve-trust-and-safety` or `hve-core`) and the automated `vex-detect` and `vex-draft` workflows. In VS Code with a plugin installed, invoke `/hve-core:supply-chain mode=vex` or `/hve-trust-and-safety:supply-chain mode=vex`.

The workflow scans dependencies or ingests an existing vulnerability report, enriches each advisory from public sources, dispatches the read-only `CVE Reachability Assessor` (`cve-reachability-assessor`) per CVE to analyze component presence and code-path reachability, and drafts an [OpenVEX](https://openvex.dev/) v0.2.0 document plus a human-readable triage report. A human reviewer validates and merges every update, making the merge-commit author the accountable author of record.

> [!CAUTION]
> This capability is an assistive tool that drafts VEX status determinations for human review and does not replace professional security assessment, penetration testing, or qualified human judgment. Every drafted status, especially `not_affected`, must be independently verified by a CODEOWNERS-required reviewer before merging or publishing an OpenVEX document.

## Prerequisites

| Requirement                        | Notes                                                                                                                                                                    |
|------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Trivy CLI v0.63.0+                 | Required for Mode 1 (full scan). Mode 2 runs from an existing scan report instead.                                                                                       |
| Python 3.11+ and `uv`              | Required for `scripts/vex_gate.py` deterministic pre-activation gating and tests.                                                                                        |
| Network access to advisory sources | OSV.dev, NVD API 2.0, and the GitHub Advisory Database. Sandboxed workflows must allowlist these hosts in `network:` (GitHub Advisory Database is reachable by default). |
| An OpenVEX document                | `security/vex/hve-core.openvex.json`. A foundation document with an empty `statements` array is a valid starting point.                                                  |

## How It Works

`/supply-chain mode=vex` (and `vex-draft`) separates advisory enrichment in the parent session from isolated per-CVE code reachability analysis in [CVE Reachability Assessor](../../reference/agents/cve-reachability-assessor), which declares `user-invocable: false` and intentionally has no `web` tool:

```mermaid
flowchart LR
  accTitle: VEX Triage and OpenVEX Generation
  accDescr: The supply-chain skill scans dependencies or reads a report, enriches advisories in the parent session, dispatches the read-only CVE Reachability Assessor per CVE, drafts OpenVEX v0.2.0 and triage reports, and ends with human review and merge.
    A["Scan or ingest<br/>vulnerability report"] --> B["Parent enriches<br/>advisories (OSV/NVD/GHSA)"]
    B --> C["CVE Reachability Assessor<br/>(read-only, no web tool)"]
    C --> D["Draft OpenVEX v0.2.0<br/>+ triage report"]
    D --> E(["Human reviews<br/>and merges"])
```

1. Scan dependencies with Trivy (Mode 1) or ingest an existing scan report (Mode 2).
2. Enrich each finding in the parent session by collecting aliases and querying each public source with its native identifier (`GHSA-` or `PYSEC-` for GitHub Advisory Database and OSV.dev, and `CVE-` for NVD), falling back across aliases until resolved.
3. Supply a bounded advisory profile (package PURL, version range, CVSS/CWE, advisory URL, and vulnerable symbol when known) to one parallel `CVE Reachability Assessor` invocation per CVE so it verifies component presence, build inclusion, and call-path reachability with workspace-relative file and line citations.
4. Draft the OpenVEX v0.2.0 document and triage report using the document mutation contract (increment `version`, refresh UTC `timestamp`, regenerate `@id`, preserve `tooling` and unrelated statements) and run `scripts/vex_gate.py` for pre-activation checks.

## Usage

Invoke `/supply-chain mode=vex` (or `/hve-core:supply-chain mode=vex` in VS Code) and specify your request shape.

### Full Pipeline Scan (Mode 1)

Runs the full scan and reachability pipeline against the repository or a subdirectory:

```text
/supply-chain mode=vex
Run the full VEX pipeline for scripts/ with product pkg:npm/@microsoft/hve-core.
```

| Input     | Required | Description                                                                 |
|-----------|----------|-----------------------------------------------------------------------------|
| `scope`   | No       | Directory or path focus to limit the scan (defaults to the repository root) |
| `product` | No       | Product identifier in PURL format (inferred from manifest when omitted)     |

### Triage From a Report (Mode 2)

Triages an existing Trivy or OSV-Scanner JSON report without re-scanning, such as artifacts produced by the VEX Detection workflow:

```text
/supply-chain mode=vex
Triage the CVEs in osv-results.json and draft an OpenVEX v0.2.0 update.
```

| Input    | Required | Description                                               |
|----------|----------|-----------------------------------------------------------|
| `report` | Yes      | Path to a Trivy JSON, OSV-Scanner JSON, or SPDX-JSON file |

## Confidence Routing and Fail-Closed Guard

Each finding maps to a confidence band that constrains the status the workflow may draft. When component presence, code inclusion, or runtime reachability cannot be verified with concrete repository evidence, the only valid OpenVEX status is `under_investigation`. Drafting `not_affected` at low confidence or from missing analysis is prohibited.

| Confidence                     | Reachability evidence                    | Status the workflow may draft                             |
|--------------------------------|------------------------------------------|-----------------------------------------------------------|
| High                           | Vulnerable symbol provably unreachable   | `not_affected` with justification code and code citations |
| High                           | Vulnerable symbol on a reachable path    | `affected` with a remediation note                        |
| Medium / Low / Vendor-disputed | Reachability ambiguous or undeterminable | `under_investigation` only                                |

See the [Supply Chain skill reference](../../reference/skills/supply-chain) and [VEX generation rules](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/supply-chain/references/vex/vex-generation.md) for the authoritative decision tree and forbidden-transition rules.

## Output

* Updated OpenVEX v0.2.0 document at `security/vex/hve-core.openvex.json` validated against the OpenVEX v0.2.0 schema.
* Markdown triage report containing executive summary, per-CVE technical findings, and generated OpenVEX JSON.
* For automated runs, a pull request scaffolded from `assets/pr-body-scaffold.yml` listing each determination, evidence citations, confidence band, and reviewer questions.

## Related Resources

* [Supply Chain Security Review](sssc-reviewer): Posture reviews via `/supply-chain mode=posture`.
* [VEX Verification](../../security/vex-verification): How consumers download, verify, and interpret published VEX documents.
* [Security Model](../../security/security-model): VEX attestation control (SC-9).
* [OpenVEX specification](https://github.com/openvex/spec): The OpenVEX v0.2.0 format reference.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
