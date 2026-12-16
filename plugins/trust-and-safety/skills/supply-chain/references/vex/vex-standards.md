---
title: VEX Standards and Mutation Contract
description: Authoritative OpenVEX document governance, licensing posture, author-of-record accountability, and document mutation rules.
---

# VEX Standards and Mutation Contract

This reference defines the authoritative governance contract for OpenVEX documents under `security/vex/` and `.copilot-tracking/security/vex/`.

## Non-Negotiable Status Guard

The authoritative decision tree, evidence requirements, justification codes, confidence bands, and forbidden transitions live in [vex-status-logic.md](vex-status-logic.md).

> When component presence or code-path reachability cannot be determined from concrete repository evidence, the ONLY valid status is `under_investigation`. Both `not_affected` and `affected` require explicit supporting evidence. Vendor-disputed findings remain `under_investigation` with the dispute recorded in `status_notes` until verified.

## Data-Source Licensing Posture

| Source             | License                                                                                       | Usage Rule                                                                                                                                                  |
|--------------------|-----------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------|
| OSV.dev            | Mixed (by upstream prefix: `GHSA-` = CC-BY-4.0, `RUSTSEC-` = CC0, NVD `CVE-` = public domain) | Check record provenance first. Paraphrase only CC0/public-domain records; write original prose for CC-BY-4.0 or unclear sources and link to the record URL. |
| NVD                | US Government public domain                                                                   | Use for CVSS vectors and CWE classifications.                                                                                                               |
| GitHub Advisory DB | CC-BY-4.0                                                                                     | Cite advisory URLs and identifiers only; do not quote GHSA prose.                                                                                           |

Always write original remediation and impact descriptions rather than copying advisory prose.

## Author-of-Record Contract

* AI drafting prepares candidate OpenVEX statements, justifications, and code citations.
* A human reviewer validates the evidence and merges the pull request; the merge commit author is the accountable author of record.
* Published VEX documents are attested via the repository's Sigstore VEX attestation workflow.

## Document Mutation Contract

For any rolling OpenVEX document (such as `security/vex/hve-core.openvex.json`), every pull request that adds or updates a statement MUST:

1. Update `timestamp` (and `last_updated`, when present) to the current UTC ISO-8601 issuance time.
2. Increment the integer `version` field by 1.
3. Regenerate `@id` so it is unique per revision (for example, embedding the issuance date or version in the IRI).
4. Populate `tooling` to record document provenance (AI-drafted, human-reviewed, and attested at release).

Reject any statement-changing PR that leaves `version`, `timestamp`, or `@id` stale or removes `tooling`.
