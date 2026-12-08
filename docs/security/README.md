---
title: Security Documentation
description: Index of security documentation including security model and assurance case for HVE Core
sidebar_position: 1
sidebar_label: Overview
sidebar_custom_props:
  accessibleName: "Overview: Security Documentation"
pagination_label: Security Documentation
author: Microsoft
ms.date: 2026-12-07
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
| [Branch Protection](branch-protection.md)                                  | Main branch protection requirements and repository controls                                                               |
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

| Skill                                           | Runtime surface                                                                                                                                                        | Security model                                                                                                                                     |
|-------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| **jira**                                        | REST CLI; environment credentials                                                                                                                                      | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/project-planning/skills/project-planning/jira/SECURITY.md)           |
| **gitlab**                                      | REST CLI; environment credentials; git-remote subprocess                                                                                                               | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/project-planning/skills/project-planning/gitlab/SECURITY.md)         |
| **mural** (experimental)                        | REST CLI; embedded MCP server; OAuth token store                                                                                                                       | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/mural/SECURITY.md)                                       |
| **tts-voiceover** (experimental)                | Azure Speech egress; key/Entra credentials; SSML + YAML parsing                                                                                                        | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/tts-voiceover/SECURITY.md)                               |
| **accessibility**                               | Arbitrary-URL scan egress; `npx @axe-core/cli` subprocess                                                                                                              | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/sdlc-security/skills/accessibility/accessibility/SECURITY.md)        |
| **video-to-gif** (experimental)                 | Local CLI (bash + PowerShell); FFmpeg/ffprobe subprocess                                                                                                               | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/video-to-gif/SECURITY.md)                                |
| **copilot-otel-metrics** (experimental)         | Diff-approved global settings write; loopback OTLP ingest into a container stack; local-API query helpers; generated Azure collector and infrastructure templates      | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/copilot-otel-metrics/SECURITY.md)                        |
| **gh-code-scanning**                            | GitHub code-scanning read via `gh` CLI subprocess                                                                                                                      | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/sdlc-security/skills/security/gh-code-scanning/SECURITY.md)          |
| **customer-card-render** (experimental)         | Local Python CLI; DT markdown to `content.yaml` emission                                                                                                               | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/customer-card-render/SECURITY.md)                        |
| **security-planning**                           | Local Python generator; native TMT validation harness; PowerShell fidelity probe; Windows UI Automation; screenshot capture; overlay and evidence handling             | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/sdlc-security/skills/project-planning/security-planning/SECURITY.md) |
| **vex**                                         | Local Python gate; untrusted issue-body + OpenVEX doc parsing                                                                                                          | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/sdlc-security/skills/security/vex/SECURITY.md)                       |
| **hve-core-installer**                          | Local PowerShell + Bash file copy into a target repository; `jq`, `git`, VS Code CLI subprocesses                                                                      | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/installer/hve-core-installer/SECURITY.md)                             |
| **session-log-canvas-update** (repository only) | Local Node.js CLI; installed or operator-named session event schema parsing; operator-selected `--indexer` module import; one fixed baseline write                     | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/session-log-canvas-update/SECURITY.md)                                |
| **setup-local-dev** (repository only)           | Local Node.js CLI; marketplace manifest and JSONC settings parsing; atomic user `~/.copilot/settings.json` and repo `settings.local.json` writes; `copilot` CLI verify | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/setup-local-dev/SECURITY.md)                                          |
| **hve-demo-material** (experimental)            | GitHub REST and Pages client with `GITHUB_TOKEN`; deck and video render writes; `node`, `npm`, `ffmpeg`, `git` subprocesses                                            | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/hve-demo-material/SECURITY.md)                           |
| **code-review**                                 | Local Node CLI; bounded Git/JSON evidence capture and contained revision-checked review persistence                                                                    | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/base/skills/coding-standards/code-review/SECURITY.md)                |

HVE Slides uses one packaged skill for authoring and render-only delivery:

| Skill                     | Runtime surface                                                                       | Security model                                                                                                    |
|---------------------------|---------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------|
| hve-slides (experimental) | Caller-owned scaffolding, trusted workspace Node builds and standalone HTML rendering | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/experimental/hve-slides/SECURITY.md) |

## Security Posture

HVE Core is an enterprise prompt engineering framework that:

* Contains no runtime services or user data storage
* Operates as development-time tooling consumed by GitHub Copilot
* Relies on defense-in-depth with 20+ automated security controls

The [security model](security-model.md) documents:

* 36 threats across STRIDE, AI-specific, and Responsible AI categories
* Security controls mapped to each threat
* MCP server trust analysis
* Quantitative security metrics
* GSN-style assurance argument

## Related Resources

* [Branch Protection](branch-protection.md): Repository protection configuration
* [MCP Configuration](../getting-started/mcp-configuration.md): MCP server setup and trust guidance
* [GOVERNANCE.md](https://github.com/microsoft/hve-core/blob/main/GOVERNANCE.md): Project governance and maintainer roles

---

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
