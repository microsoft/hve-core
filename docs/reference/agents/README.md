---
title: Agents
description: Reference documentation for HVE Core agents.
sidebar_position: 0
author: Microsoft
ms.date: 2026-12-13
ms.topic: overview
keywords:
  - reference
  - agents
---

<!-- BEGIN AUTO-GENERATED: index -->
This page lists the generated reference documentation for HVE Core agents.

| Asset                                                                             | Description                                                                                                                                                                                                                                                                                                                                                                                                           |
|-----------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [Investigation Evidence Collector](investigation/subagents/evidence-collector.md) | Explicit-dispatch only (invoked by the investigation skill; do not invoke autonomously): read-only bounded log, telemetry, and artifact evidence extraction returning redacted structured observations. Complexity: low to medium (use fast family model, low or medium reasoning, and long_context only for large log bundles).                                                                                      |
| [Privacy Control Assessor](privacy/subagents/privacy-control-assessor.md)         | Explicit-dispatch only (invoked by the privacy or code-review skill; do not invoke autonomously): read-only architecture, configuration, and code review for data-minimization, retention, consent, and privacy-by-design technical controls. Complexity: medium to high (use medium reasoning for diff/single-principle checks; high reasoning with long_context for full-repo or multi-document data-flow reviews). |
| [RAI Governance Assessor](rai/subagents/rai-governance-assessor.md)               | Explicit-dispatch only (invoked by the responsible-ai or code-review skill; do not invoke autonomously): read-only technical governance evaluation of AI system architecture, code, or design plans against one assigned Responsible AI framework reference. Complexity: high (prefer flagship family model, high reasoning, and long_context for cross-component AI governance reviews).                             |
| [Engagement Report Outlook Drafter](reporting/subagents/outlook-drafter.md)       | Explicit-dispatch only (invoked by the engagement-reporting skill; do not invoke autonomously): create one approved HTML Outlook draft through a constrained draft-only boundary. Complexity: low (use fast family model and low reasoning).                                                                                                                                                                          |
| [CVE Reachability Assessor](security/subagents/cve-reachability-assessor.md)      | Explicit-dispatch only (invoked by the supply-chain skill or VEX triage workflow; do not invoke autonomously): read-only OpenVEX component-presence and code-path reachability assessment for one vulnerability identifier against repository dependencies and source. Complexity: high (prefer flagship family model, high or xhigh reasoning, and long_context for transitive call-graph tracing).                  |
| [Security Framework Assessor](security/subagents/security-assessor.md)            | Explicit-dispatch only (invoked by the security or code-review skill; do not invoke autonomously): read-only defensive security checklist evaluation for one assigned framework against source, diff, or design plans. Complexity: medium to high (use medium reasoning for single-checklist diff scans; high reasoning with long_context for full-repo audits).                                                      |
| [Security Finding Verifier](security/subagents/security-verifier.md)              | Explicit-dispatch only (invoked by the security, responsible-ai, or supply-chain skill; do not invoke autonomously): independent fresh-context read-only verification of candidate findings against repository controls and call paths to confirm, downgrade, or clear each item. Complexity: high (prefer flagship family model, high or xhigh reasoning, and long_context for cross-file mitigation tracing).       |
<!-- END AUTO-GENERATED: index -->
