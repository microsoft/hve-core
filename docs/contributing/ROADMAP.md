# Roadmap

> [!NOTE]
> **Historical snapshot pending maintainer review.** This roadmap was originally published in January 2026 (`v1.1.0`), before HVE Core consolidated its catalog into flat plugin packages (`plugins/<pkg>/`), consolidated mode-based skills, and retired `.prompt.md` files and standalone per-task chat agents. Former agent-picker and prompt-file commitments below are retired pending maintainer prioritization.

## Current Baseline

Current HVE Core distribution is documented in [Installing HVE Core](../getting-started/install), [Plugin Packages](../plugins/hve-core), and the [Asset Catalog](../reference/). Key architectural shifts since the original January 2026 roadmap:

* Distributable workflows ship as flat focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), the combined `hve-core` bundle, and opt-in `hve-experimentation`, alongside the single VS Code Marketplace extension (`ise-hve-essentials.hve-core`).
* HVE Core no longer ships `.prompt.md` files or separate agent pickers per task. Reusable slash commands and phase workflows (such as `/rpi`, `/code-review`, `/git-workflow`, `/backlog`, and `/architecture`) ship as user-invocable skills, while published `.agent.md` files are guard-isolated subagents (`user-invocable: false`).
* Behavioral contracts live in the isolated `evals/` package pinning `@microsoft/vally-cli@0.23.0` (see [Evals in CI](evals-ci)).

## Retired January 2026 Commitments

The following items from the original January 2026 roadmap are retired or superseded and are no longer active commitments:

* Standalone `.prompt.md` templates (Hub-spoke prompts, code review prompts, incident response prompts, security audit prompts) are retired because the Copilot agent harness does not load prompt files. Reusable slash commands ship as skills instead.
* Proliferating standalone per-service or per-phase chat agents (separate `rpi-research` / `rpi-plan` pickers and dedicated per-Azure-service chat agents) are superseded by HVE Core's consolidated skill catalog and rare guard-isolated subagents.
* Describing the VS Code extension as the sole distribution mechanism is superseded by native Copilot plugin support across Copilot CLI, Copilot App, and VS Code.

## Historical January 2026 Snapshot (Pending Maintainer Review)

The sections below are preserved as historical context from the initial January 2026 roadmap while maintainers review updated priorities. They do not represent active delivery commitments.

### Out of Scope (Unchanged Guardrails)

* Non-Azure cloud providers (AWS, GCP customizations belong in separate projects)
* General-purpose coding assistance already provided by GitHub Copilot natively
* Model training or fine-tuning
* Proprietary or closed-source components (HVE Core remains MIT-licensed open source)
* Hosted backend services, runtime APIs, or language model hosting

### Historical Themes Under Review

* MCP integration patterns and standardized tool connections
* Governance, compliance, and audit guidance for enterprise adoption
* Scenario-based documentation, walkthroughs, and Architecture Decision Records
* Automated evaluation and quality gates for skills and subagents

## How to Influence Future Priorities

* Open a [GitHub Issue](https://github.com/microsoft/hve-core/issues) with the `enhancement` label for feature proposals.
* Join [GitHub Discussions](https://github.com/microsoft/hve-core/discussions) to discuss priorities with maintainers and other users.
* Review [Contributing to HVE Core](./) before submitting pull requests.

## Version History

| Version | Date       | Changes                                                                                  |
|---------|------------|------------------------------------------------------------------------------------------|
| 1.0     | 2026-01-21 | Initial roadmap publication                                                              |
| 1.1     | 2026-12-16 | Marked superseded prompt and agent commitments retired pending maintainer roadmap review |

*This roadmap satisfies OpenSSF Best Practices Badge Silver criterion `documentation_roadmap`.*

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
