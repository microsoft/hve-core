# Security Documentation

Defense-in-depth security controls, verification runbooks, threat models, and per-skill STRIDE documentation for HVE Core.

## Documents

| Document                                                                   | Description                                                                                                               |
|----------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------|
| [Branch Protection](branch-protection)                                     | Main branch protection, release tag signing decision, and repository controls                                             |
| [Security Model](security-model)                                           | Security threat model, controls, and assurance case                                                                       |
| [Dependency Pinning](dependency-pinning)                                   | Pinning strategies and CI enforcement for all dependency types                                                            |
| [SBOM Verification](sbom-verification)                                     | VSIX SBOM attestation verification and consumption guide                                                                  |
| [VEX Verification](vex-verification)                                       | Download, verify, and interpret the Stable-only published OpenVEX document                                                |
| [Fuzzing](fuzzing)                                                         | OSSF Scorecard fuzz harness convention and compliance                                                                     |
| [Dangerous Workflow Detection](dangerous-workflow-detection)               | Hybrid CI control: a homegrown template-injection gate plus the Poutine supply-chain scanner for GitHub Actions workflows |
| [Code-Scanning Alert Lifecycle](code-scanning-alert-lifecycle)             | How code-scanning alerts are detected, blocked, tracked, and resolved without dismissal                                   |
| [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/SECURITY.md) | Vulnerability disclosure and reporting process                                                                            |

## Skill Security Models

Skills whose shipped scripts make network requests, handle credentials, parse content from outside the operator's control, write outside `.copilot-tracking/` or their declared output location, or run an external program with input derived from those surfaces carry a per-skill STRIDE threat model in a `SECURITY.md` alongside their `SKILL.md`. Skills that meet none of those triggers are declared exempt, with a reason, in the skill security classification file described in the [security model](security-model#skill-security-models).

| Skill                                         | Runtime Surface                                                                                                                                                | Security Model                                                                                                                   |
|-----------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| `backlog` (Jira CLI)                          | REST CLI and environment credentials                                                                                                                           | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/backlog/SECURITY.md)                       |
| `git-workflow` (GitLab CLI)                   | REST CLI, environment credentials, and git-remote subprocess                                                                                                   | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/git-workflow/SECURITY.md)                  |
| `mural` (experimental)                        | REST CLI, embedded MCP server, and OAuth token store                                                                                                           | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/mural/SECURITY.md)                  |
| `copilot-otel-metrics` (experimental)         | Diff-approved global settings write, loopback OTLP ingest into a container stack, local-API query helpers, and generated Azure collector and IaC templates     | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/copilot-otel-metrics/SECURITY.md)   |
| `design-thinking` (customer cards CLI)        | Local Python CLI emitting `content.yaml` from Design Thinking Markdown                                                                                         | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/design-thinking/SECURITY.md)               |
| `presentation-media-production`               | Reveal.js slide bundling, GitHub REST/Pages client, Azure Speech TTS egress, Playwright capture, and FFmpeg video/GIF assembly                                 | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/presentation-media-production/SECURITY.md) |
| `security` (TM7 & GitHub code scanning)       | Local Python TM7 generator, native TMT validation harness, PowerShell fidelity probe, Windows UI Automation, and GitHub code-scanning read via `gh` subprocess | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/security/SECURITY.md)              |
| `supply-chain` (OpenVEX gate)                 | Local Python gate (`vex_gate.py`) parsing untrusted issue bodies and local OpenVEX documents                                                                   | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/supply-chain/SECURITY.md)          |
| `accessibility`                               | Arbitrary-URL scan egress, locked `@axe-core/cli` subprocess, Playwright/Chrome/NVDA runtime probes, and design-intent verification                            | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/accessibility/SECURITY.md)         |
| `hve-setup`                                   | Local PowerShell and Bash file copy into a target repository using `jq`, `git`, and VS Code CLI subprocesses                                                   | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/hve-setup/SECURITY.md)                         |
| `session-log-canvas-update` (repository only) | Local Node.js CLI parsing installed or operator-named session event schemas, operator-selected `--indexer` module import, and one fixed baseline write         | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/skills/session-log-canvas-update/SECURITY.md)              |
| `code-review`                                 | Local Node CLI for bounded Git/JSON evidence capture and contained revision-checked review persistence                                                         | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/SECURITY.md)                       |
| `rpi-tracking-audit`                          | Local Python CLI parsing untrusted tracking files, with credential redaction                                                                                   | [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/rpi-tracking-audit/SECURITY.md)                |

## Security Posture

HVE Core operates as development-time Copilot tooling with no hosted runtime services or user data storage, relying on defense-in-depth across automated CI/CD checks, repository rulesets, release attestations, and administrator-verified governance controls.

The [security model](security-model) documents:

* Threats across STRIDE, DevContainer, AI-specific, Responsible AI, and runtime credential categories
* Security controls mapped to each threat
* MCP server trust analysis
* Quantitative security metrics
* GSN-style assurance argument
* A [supply chain response runbook](security-model#supply-chain-response-runbook) for suspected malicious dependencies or releases

## Related Resources

* [Branch Protection](branch-protection): Repository protection configuration
* [MCP Configuration](../getting-started/mcp-configuration): MCP server setup and trust guidance
* [GOVERNANCE.md](https://github.com/microsoft/hve-core/blob/main/GOVERNANCE.md): Project governance and maintainer roles

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
