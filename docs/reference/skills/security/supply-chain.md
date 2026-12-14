---
title: supply-chain
description: "Software supply chain security (SSSC) posture assessment, OpenSSF Scorecard/SLSA/Sigstore/SBOM planning, and OpenVEX v0.2.0 vulnerability triage."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - security
  - supply-chain
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                       |
|-------------|---------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                       |
| Source      | `.github/plugins/security/skills/security/supply-chain`                                     |
| Invocation  | Invoked directly as `/supply-chain`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Software supply chain security (SSSC) posture assessment, OpenSSF Scorecard/SLSA/Sigstore/SBOM planning, and OpenVEX v0.2.0 vulnerability triage.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/supply-chain` to evaluate software supply chain posture against OpenSSF Scorecard, SLSA, Sigstore, and SBOM controls (`mode=posture`), plan supply chain hardening (`mode=planning`), or triage vulnerabilities into OpenVEX v0.2.0 statements by dispatching [`CVE Reachability Assessor`](../../agents/security/subagents/cve-reachability-assessor) and [`Security Finding Verifier`](../../agents/security/subagents/security-verifier) (`mode=vex`).

Because model invocation is disabled, invoke `/supply-chain` explicitly for supply chain audits and VEX triage.

## Example usage

Invoke `/supply-chain` with a mode and scope to assess CI/CD supply chain posture or triage a CVE:

```text
/supply-chain mode=posture scope=.github/workflows audit action pinning, provenance, and SBOM generation
```
