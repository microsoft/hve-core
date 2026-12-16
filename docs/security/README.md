---
title: Security Documentation
description: Index of security documentation including security model and assurance case for HVE Core
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Security Documentation"
pagination_label: Security Documentation
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - security
  - documentation
  - index
estimated_reading_time: 2
---

## Overview

This directory contains security documentation for HVE Core, demonstrating defense-in-depth security practices.

## Documents

| Document                                                                   | Description                                                                                                               |
|----------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------|
| [Branch Protection](branch-protection.md)                                  | Main branch protection, release tag signing decision, and repository controls                                             |
| [Security Model](security-model.md)                                        | Comprehensive security model and security assurance case                                                                  |
| [Dependency Pinning](dependency-pinning.md)                                | Pinning strategies and CI enforcement for all dependency types                                                            |
| [SBOM Verification](sbom-verification.md)                                  | SBOM attestation verification and consumption guide                                                                       |
| [VEX Verification](vex-verification.md)                                    | Download, verify, and interpret the published OpenVEX document                                                            |
| [Fuzzing](fuzzing.md)                                                      | OSSF Scorecard fuzz harness convention and compliance                                                                     |
| [Dangerous Workflow Detection](dangerous-workflow-detection.md)            | Hybrid CI control: a homegrown template-injection gate plus the Poutine supply-chain scanner for GitHub Actions workflows |
| [Code-Scanning Alert Lifecycle](code-scanning-alert-lifecycle.md)          | How code-scanning alerts are detected, blocked, tracked, and resolved without dismissal                                   |
| [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/SECURITY.md) | Vulnerability disclosure and reporting process                                                                            |

## Skill Security Models

Skills whose shipped scripts make network requests, handle credentials, parse content from outside the operator's control, write outside `.copilot-tracking/` or their declared output location, or run an external program with input derived from those surfaces carry a per-skill STRIDE threat model in a `SECURITY.md` alongside their `SKILL.md`. Skills that meet none of those triggers are declared exempt, with a reason, in the skill security classification file described in the [security model](security-model.md#skill-security-models).

| Skill                                           | Runtime surface                                                                                                                                                   | Security model                                                                                                                   |
|-------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| **backlog** (Jira CLI)                          | REST CLI; environment credentials                                                                                                                                 | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/backlog/SECURITY.md)                       |
| **git-workflow** (GitLab CLI)                   | REST CLI; environment credentials; git-remote subprocess                                                                                                          | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/git-workflow/SECURITY.md)                  |
| **mural** (experimental)                        | REST CLI; embedded MCP server; OAuth token store                                                                                                                  | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/mural/SECURITY.md)                  |
| **copilot-otel-metrics** (experimental)         | Diff-approved global settings write; loopback OTLP ingest into a container stack; local-API query helpers; generated Azure collector and infrastructure templates | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/copilot-otel-metrics/SECURITY.md)   |
| **design-thinking** (customer cards CLI)        | Local Python CLI; DT markdown to `content.yaml` emission                                                                                                          | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/design-thinking/SECURITY.md)               |
| **presentation-media-production**               | Reveal.js slide bundling; GitHub REST/Pages client; Azure Speech TTS egress; Playwright capture; FFmpeg video/GIF assembly                                        | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/presentation-media-production/SECURITY.md) |
| **security** (TM7 & GitHub code scanning)       | Local Python TM7 generator; native TMT validation harness; PowerShell fidelity probe; Windows UI Automation; GitHub code-scanning read via `gh` CLI subprocess    | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/security/SECURITY.md)              |
| **supply-chain** (OpenVEX gate)                 | Local Python gate (`vex_gate.py`); untrusted issue-body + OpenVEX doc parsing                                                                                     | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/supply-chain/SECURITY.md)          |
| **accessibility**                               | Arbitrary-URL scan egress, locked `@axe-core/cli` subprocess, Playwright/Chrome/NVDA runtime probes, and design-intent verification                               | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/accessibility/SECURITY.md)         |
| **hve-setup**                                   | Local PowerShell + Bash file copy into a target repository; `jq`, `git`, VS Code CLI subprocesses                                                                 | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/hve-setup/SECURITY.md)                         |
| **session-log-canvas-update** (repository only) | Local Node.js CLI; installed or operator-named session event schema parsing; operator-selected `--indexer` module import; one fixed baseline write                | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/session-log-canvas-update/SECURITY.md)              |
| **code-review**                                 | Local Node CLI; bounded Git/JSON evidence capture and contained revision-checked review persistence                                                               | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/SECURITY.md)                       |

## Security Posture

HVE Core is an enterprise prompt engineering framework that:

* Contains no runtime services or user data storage
* Operates as development-time tooling consumed by GitHub Copilot
* Relies on defense-in-depth with automated CI/CD checks, repository rulesets, and administrator-verified governance controls

The [security model](security-model.md) documents:

* Threats across STRIDE, dev container, AI-specific, Responsible AI, and runtime credential categories
* Security controls mapped to each threat
* MCP server trust analysis
* Quantitative security metrics
* GSN-style assurance argument
* A [supply chain response runbook](security-model.md#supply-chain-response-runbook) for suspected malicious dependencies or releases

## Related Resources

* [Branch Protection](branch-protection.md): Repository protection configuration
* [MCP Configuration](../getting-started/mcp-configuration.md): MCP server setup and trust guidance
* [GOVERNANCE.md](https://github.com/microsoft/hve-core/blob/main/GOVERNANCE.md): Project governance and maintainer roles

---

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
