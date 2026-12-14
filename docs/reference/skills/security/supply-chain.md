---
title: supply-chain
description: "Software supply chain security (SSSC) posture assessment, OpenSSF Scorecard/SLSA/Sigstore/SBOM planning, and OpenVEX v0.2.0 vulnerability triage. Invoke only when the user clearly requests an SSSC posture audit, supply-chain hardening plan, or VEX triage; do not load for routine dependency installs or ordinary code edits."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - security
  - supply-chain
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/security/skills/security/supply-chain`                        |
| Invocation  | Invoked directly as `/supply-chain`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Software supply chain security (SSSC) posture assessment, OpenSSF Scorecard/SLSA/Sigstore/SBOM planning, and OpenVEX v0.2.0 vulnerability triage. Invoke only when the user clearly requests an SSSC posture audit, supply-chain hardening plan, or VEX triage; do not load for routine dependency installs or ordinary code edits.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/supply-chain` to evaluate software supply chain posture against OpenSSF Scorecard, SLSA, Sigstore, and SBOM controls (`mode=posture`), plan supply chain hardening (`mode=planning`), or triage vulnerabilities into OpenVEX v0.2.0 statements by dispatching [`CVE Reachability Assessor`](../../agents/security/subagents/cve-reachability-assessor) and [`Security Finding Verifier`](../../agents/security/subagents/security-verifier) (`mode=vex`).

Per-CVE reachability assessments execute through read-only isolated subagents with a fail-closed `under_investigation` guard.

## Example usage

Invoke `/supply-chain` with a mode and scope to assess CI/CD supply chain posture or triage a CVE:

```text
/supply-chain mode=posture scope=.github/workflows audit action pinning, provenance, and SBOM generation
```
