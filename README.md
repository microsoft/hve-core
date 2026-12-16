---
title: HVE Core
description: Agentic SDLC framework for context management, governance, shift-left engineering, reusable organizational knowledge, and consistent practices across teams
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - hypervelocity engineering
  - prompt engineering
  - github copilot
  - ai workflows
  - custom agents
  - copilot instructions
  - rpi methodology
estimated_reading_time: 3
---

## Hypervelocity Engineering (HVE) Core

<!-- markdownlint-disable MD013 -->
[![CI Status](https://github.com/microsoft/hve-core/actions/workflows/release-stable.yml/badge.svg)](https://github.com/microsoft/hve-core/actions/workflows/release-stable.yml)
[![Main SBOM](https://github.com/microsoft/hve-core/actions/workflows/dependency-review.yml/badge.svg?branch=main)](https://github.com/microsoft/hve-core/actions/workflows/dependency-review.yml?query=branch%3Amain)
[![CodeQL](https://github.com/microsoft/hve-core/actions/workflows/codeql-analysis.yml/badge.svg)](https://github.com/microsoft/hve-core/actions/workflows/codeql-analysis.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/microsoft/hve-core/badge)](https://scorecard.dev/viewer/?uri=github.com/microsoft/hve-core)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/11795/badge)](https://www.bestpractices.dev/projects/11795)
[![License](https://img.shields.io/github/license/microsoft/hve-core)](./LICENSE)
[![Documentation](https://img.shields.io/badge/docs-microsoft.github.io%2Fhve--core-blue)](https://microsoft.github.io/hve-core/)
<!-- markdownlint-enable MD013 -->

HVE Core is a highly opinionated agentic software development lifecycle (SDLC) framework. Its core value lies in context management, governance, reusable organizational knowledge, and consistent engineering practices across teams

HVE Core encodes engineering patterns into the workflow itself so they become part of the development process. Skills and workflows make expertise reusable by systematically bringing security requirements, approximately 80 standards, compliance processes, architecture reviews, and organizational practices into engineering work.

The central principle driving HVE Core is **"AI carries the rules, humans keep the judgment."** AI carries relevant context, standards, and process guidance through the workflow. People remain responsible for judgment, tradeoffs, review, and decision-making.

HVE Core provides structured workflow building blocks:

* Consolidated domain skills that add reusable workflows, slash commands, and tool capabilities (`/rpi`, `/code-review`, `/hve-setup`, `/hve-builder`, and domain skills across delivery, planning, and trust and safety)
* Guard-isolated specialist subagents invoked by owning skills for read-only security, privacy, Responsible AI, supply-chain, and evidence workflows
* Eight distributable workflow, documentation, and governance instructions that apply automatically to matching files (`markdown`, `writing-style`, `backlog-guardrails`, `copilot-tracking`, `copilot-tracking-location`, `hve-builder`, `telemetry-overlay`, and `vex-standards`)
* Interactive canvases (`hve-core-rpi-workflow`, `hve-core-code-review`, and `hve-core-session-log`) bundled in the plugin

> [!CAUTION]
> HVE Core is a highly opinionated, rapidly evolving agentic SDLC framework. It is best treated as a source of patterns and learning rather than a stable platform, foundation, or production dependency.
> Workflows, interfaces, architecture, and recommended practices may change substantially, including in ways that are not backward compatible, as the technology landscape evolves. Evaluate all materials for your own requirements and risk tolerance.
> The HVE Builder skill (use with `/hve-builder`) and GitHub Copilot can help you adapt or copy relevant patterns into an agentic SDLC that you own and maintain independently.
> To build an independent implementation, start with [Forking and Extending HVE Core](docs/customization/forking.md) and review the [HVE Core documentation](docs/README.md) before adopting any component.

## Where to Start

1. Choose [All (`hve-core`) or core focused plugins](docs/plugins/hve-core.md#choose-a-plugin). All (`hve-core`) includes the four core plugins (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), and can be paired with opt-in `hve-experimentation`. Do not combine All with core focused plugins. In VS Code, open **Chat: Open Customizations**, select **Browse**, add `microsoft/hve-core` through **Configure Marketplaces**, and install your choice. In Copilot CLI, install All with:

   ```bash
   copilot plugin marketplace add microsoft/hve-core
   copilot plugin install hve-core@hve-core
   ```

2. Open any project and launch GitHub Copilot Chat (`Ctrl+Alt+I`) or Copilot CLI.
3. Run your first command:
   * Research a topic: `/rpi phase=research <topic>` in Copilot CLI, or `/hve-core:rpi phase=research <topic>` in VS Code (replace `hve-core` with your focused plugin prefix such as `hve-base` if you installed focused plugins).
   * Start a full RPI session with the RPI Workflow canvas: `/rpi phase=full <task>` (or `/hve-core:rpi phase=full <task>` in VS Code).
   * Review local changes or a pull request: `/code-review` (or `/hve-core:code-review` in VS Code).
   * Install, upgrade, or validate HVE Core in a repository: `/hve-setup` (or `/hve-core:hve-setup` in VS Code).

> [!TIP]
> Prefer the VS Code Marketplace? Install the
> [HVE Core extension](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core).
> It delivers the agents and skills, but its instructions may not reach Copilot
> sessions and it has no canvases. [Installing HVE Core](docs/getting-started/install.md)
> compares every route. Use one route at a time so agents don't appear twice.

<!-- markdownlint-disable MD013 -->
[![Install HVE Core](https://img.shields.io/badge/VS%20Code-Install%20HVE%20Core-007ACC?logo=visualstudiocode&logoColor=white)](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core)
<!-- markdownlint-enable MD013 -->

## Choose Your Path

* New to HVE-Core: Start with [Start Here](docs/getting-started/README.md) to complete your first workflow quickly.
* Leading a team: Use the [Team Adoption Guide](docs/customization/team-adoption.md) to roll out standards and onboarding.
* Contributing to this repo: Follow the [Contributing Guide](CONTRIBUTING.md) to add or improve agents, instructions, and skills, and use `/setup-local-dev` or `npm run plugin:local:*` ([Live Directory Marketplace](docs/getting-started/methods/cli-plugins.md#live-directory-marketplace)) to test local plugin changes live across hosts.

## Navigate This Repository

| Goal                         | Go here                                                                        |
|------------------------------|--------------------------------------------------------------------------------|
| Getting Started              | [docs/getting-started/README.md](docs/getting-started/README.md)               |
| Understand all setup options | [docs/getting-started/install.md](docs/getting-started/install.md)             |
| Learn the core methodology   | [docs/rpi/README.md](docs/rpi/README.md)                                       |
| Browse docs by topic         | [docs/README.md](docs/README.md)                                               |
| Explore focused plugins      | [docs/plugins/hve-core.md](docs/plugins/hve-core.md)                           |
| Explore agents               | [docs/reference/agents/README.md](docs/reference/agents/README.md)             |
| Explore instructions         | [docs/reference/instructions/README.md](docs/reference/instructions/README.md) |
| Explore skills               | [docs/reference/skills/README.md](docs/reference/skills/README.md)             |

## Documentation

Full documentation is available at **<https://microsoft.github.io/hve-core/>**.

| Guide                                                            | Description                                      |
|------------------------------------------------------------------|--------------------------------------------------|
| [Getting Started](docs/getting-started/README.md)                | Setup and first workflow tutorial                |
| [HVE Core Identity](docs/getting-started/packages.md)            | Distribution channels and lifecycle disclosure   |
| [Plugin Inventory](docs/plugins/hve-core.md)                     | Install names and capabilities by topic          |
| [Package Migration](docs/getting-started/package-migration.md)   | Move from retired distribution identities        |
| [RPI Workflow](docs/rpi/README.md)                               | Deep dive into Research, Plan, Implement, Review |
| [RPI Workflow Canvas](docs/rpi/rpi-workflow-canvas.md)           | Follow and steer an RPI session beside the chat  |
| [Contributing](docs/contributing/README.md)                      | Create custom agents, instructions, and skills   |
| [Agents Reference](docs/reference/agents/README.md)              | All available agents                             |
| [Instructions Reference](docs/reference/instructions/README.md)  | All coding instructions                          |
| [AI Artifacts Architecture](docs/architecture/ai-artifacts.md)   | Prompt engineering framework and artifact types  |
| [Validation Standards](docs/contributing/ai-artifacts-common.md) | CI/CD validation pipeline and quality gates      |

## Contributing

We appreciate contributions! Whether you're fixing typos or adding new components:

1. Read our [Contributing Guide](CONTRIBUTING.md) and [Local Development Setup](CONTRIBUTING.md#local-development-setup) to test focused plugins live from your clone with `/setup-local-dev` or `npm run plugin:local:*`.
2. Check out [open issues](https://github.com/microsoft/hve-core/issues).
3. Join the [discussion](https://github.com/microsoft/hve-core/discussions).

## Responsible AI

Microsoft encourages customers to review its Responsible AI Standard when developing AI-enabled systems to ensure ethical, safe, and inclusive AI practices. Learn more at [Microsoft's Responsible AI](https://www.microsoft.com/ai/responsible-ai).

## Legal

This project is licensed under the [MIT License](./LICENSE).

### Licensing

Most content in this repository is covered by the MIT License. Certain skill content
derived from OWASP Foundation publications is licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Each affected
skill identifies its license in frontmatter and includes a Third-Party Attribution
section. See [THIRD-PARTY-NOTICES](./THIRD-PARTY-NOTICES) for full details.

See [SECURITY.md](./SECURITY.md) for the security policy and vulnerability reporting.

See [GOVERNANCE.md](./GOVERNANCE.md) for the project governance model.

See [TRANSPARENCY-NOTE.md](./TRANSPARENCY-NOTE.md) for the Responsible AI Transparency Note covering intended uses, limitations, and the responsibility boundary between HVE Core and the host platform.

## Trademark Notice

> This project may contain trademarks or logos for projects, products, or services. Authorized use of Microsoft
> trademarks or logos is subject to and must follow Microsoft's Trademark & Brand Guidelines. Use of Microsoft trademarks or logos in
> modified versions of this project must not cause confusion or imply Microsoft sponsorship. Any use of third-party trademarks or
> logos are subject to those third-party's policies.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
