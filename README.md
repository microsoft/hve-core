<!-- markdownlint-disable MD033 MD041 -->
<div align="center">

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/readme/hve-core-banner-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/readme/hve-core-banner-light.svg">
    <img src="docs/docusaurus/static/img/readme/hve-core-banner-light.svg" alt="HVE Core: Hypervelocity Engineering. Engineered to accelerate · Grounded in open standards · Secure by default · Built in the open." width="100%">
  </picture>
</p>

<!-- markdownlint-disable MD013 -->
[![Stable Release](https://github.com/microsoft/hve-core/actions/workflows/release-stable.yml/badge.svg)](https://github.com/microsoft/hve-core/actions/workflows/release-stable.yml)
[![Deploy Docs](https://github.com/microsoft/hve-core/actions/workflows/deploy-docs.yml/badge.svg?branch=main)](https://github.com/microsoft/hve-core/actions/workflows/deploy-docs.yml?query=branch%3Amain)
[![Main SBOM](https://github.com/microsoft/hve-core/actions/workflows/dependency-review.yml/badge.svg?branch=main)](https://github.com/microsoft/hve-core/actions/workflows/dependency-review.yml?query=branch%3Amain)
[![Security Scan](https://github.com/microsoft/hve-core/actions/workflows/security-scan.yml/badge.svg?branch=main)](https://github.com/microsoft/hve-core/actions/workflows/security-scan.yml?query=branch%3Amain)
[![CodeQL](https://github.com/microsoft/hve-core/actions/workflows/codeql-analysis.yml/badge.svg)](https://github.com/microsoft/hve-core/actions/workflows/codeql-analysis.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/microsoft/hve-core/badge)](https://scorecard.dev/viewer/?uri=github.com/microsoft/hve-core)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/11795/badge)](https://www.bestpractices.dev/projects/11795)
[![License](https://img.shields.io/github/license/microsoft/hve-core)](./LICENSE)
[![Documentation](https://img.shields.io/badge/docs-microsoft.github.io%2Fhve--core-065ec0)](https://microsoft.github.io/hve-core/)
[![VS Code Marketplace](https://img.shields.io/badge/VS%20Code%20Marketplace-hve--core-065ec0)](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core)
<!-- markdownlint-enable MD013 -->

<br>

[How it fits together](#how-hve-core-fits-together) · [Install](#install-hve-core) · [Example prompts](#example-prompts-across-hve-core) · [Plan with RPI](#plan-a-change-with-rpi) · [Posters](#architecture-and-skill-migration-posters) · [Documentation](https://microsoft.github.io/hve-core/)

</div>

<br>
<!-- markdownlint-enable MD033 MD041 -->

> [!NOTE]
> **[HVE Core v4.0.0](https://github.com/microsoft/hve-core/releases/tag/v4.0.0)** is out on GitHub Releases. Review the [v4.0.0 release notes](https://github.com/microsoft/hve-core/releases/tag/v4.0.0) for verified VSIX downloads, or use the [Migration Guide](docs/getting-started/package-migration.md) when upgrading from an older package or prompt layout. The examples in this README follow `main`, which uses the newer flat `plugins/` catalog.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

# HVE Core

Use HVE Core in GitHub Copilot to draft requirements, plan changes, and review the results against your team's standards.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

| What you want to do                                  | Start here                                                                                                                           |
|------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------|
| Install HVE Core in Copilot CLI, App, or VS Code     | [Install HVE Core](#install-hve-core)                                                                                                |
| Share plugin defaults with a team                    | [Team Adoption Guide](docs/customization/team-adoption.md)                                                                           |
| Map retired agents or prompts to consolidated skills | [Skill Migration Poster](#architecture-and-skill-migration-posters) and [Migration Guide](docs/getting-started/package-migration.md) |
| Browse workflows by engineering task                 | [Workflows](docs/agents/README.md) and [Skills Reference](docs/reference/skills/README.md)                                           |
| Contribute skills, instructions, or canvases         | [Contributing Guide](CONTRIBUTING.md)                                                                                                |

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## How HVE Core fits together

On `main`, HVE Core groups capabilities into focused plugins under `plugins/` so teams can install the full `hve-core` bundle or pick only the domains they need.

<!-- markdownlint-disable MD033 -->
<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/readme/hve-core-workflow-map-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/readme/hve-core-workflow-map-light.svg">
  <img src="docs/docusaurus/static/img/readme/hve-core-workflow-map-light.svg" alt="End-to-end map of HVE Core plugins and consolidated skills across requirements, discovery and UX, architecture and data, trust and safety assurance, backlog and delivery, and engineering sprints." width="100%">
</picture>

<br>
<!-- markdownlint-enable MD033 -->

* On `main`, install `hve-core` for All core skills, or combine [focused plugins](docs/plugins/hve-core.md#choose-a-plugin) (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`). Avoid installing both All and core focused plugins, which duplicates skills.
* Add optional [`hve-experimentation`](docs/plugins/hve-experimentation.md) alongside either setup for explicit `/slash`-only experimental skills (`/caveman`, `/copilot-otel-metrics`, `/demo-setup`, and `/mural`).
* In supported hosts, matching files activate [instructions](docs/reference/instructions/README.md). Copilot CLI does not currently load plugin rules.
* Specialist [subagents](docs/reference/agents/README.md) stay hidden from the agent picker (`user-invocable: false`) even when dispatched by their owning skills, running with restricted tool allowlists.
* In Copilot App and VS Code, the plugin includes the **RPI Workflow**, **Code Review**, and **Session Log** [canvases](docs/plugins/hve-core.md#canvases). Every skill works in plain chat without opening a canvas.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## Install HVE Core

For OpenAI Codex, [install the experimental adapter](docs/getting-started/codex.md) for your account or one project.

Use `main` to follow the examples here. Stable and Prerelease branches currently have older plugin catalogs. Check `.github/plugin/marketplace.json` on your destination branch or tag before switching or picking focused plugins.

> [!IMPORTANT]
> HVE Core changes quickly. Review the workflows before relying on them in production. A plugin installed from source has no release attestation. For a verified release build, use the [VS Code extension](#vs-code-extension).

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### Copilot CLI

Run **one** marketplace command for the channel or [release tag](https://github.com/microsoft/hve-core/releases) you want. Branch sources update on refresh, while tags keep that exact catalog.

| Source       | Marketplace command                                                    | Notes                                                     |
|--------------|------------------------------------------------------------------------|-----------------------------------------------------------|
| Main         | `copilot plugin marketplace add microsoft/hve-core`                    | Current development with the flat plugin catalog          |
| Stable       | `copilot plugin marketplace add microsoft/hve-core#release/stable`     | Follows the Stable release branch                         |
| Prerelease   | `copilot plugin marketplace add microsoft/hve-core#release/prerelease` | Follows the Prerelease branch                             |
| Specific tag | `copilot plugin marketplace add microsoft/hve-core#v4.0.0`             | Pin a `v<version>` or `prerelease-v<version>` release tag |

Browse the registered catalog first so your install command matches that branch or tag:

```bash
copilot plugin marketplace browse hve-core
```

Run **only the install command** for your chosen catalog, then confirm with `copilot plugin list`:

```bash
# On main, Stable, and v4.0.0 (full bundle is hve-core)
copilot plugin install hve-core@hve-core
copilot plugin list
```

```bash
# On catalogs listing hve-core-all as All (such as current release/prerelease)
copilot plugin install hve-core-all@hve-core
copilot plugin list
```

<details>
<summary>Install focused plugins on main, switch channels, or share team defaults</summary>

#### Focused plugins on `main`

Install focused plugins instead of All (plus optional `hve-experimentation`):

```bash
copilot plugin install hve-base@hve-core
copilot plugin install hve-delivery@hve-core
copilot plugin install hve-experimentation@hve-core
```

#### Switch an existing installation to another branch or tag

Before removing your current marketplace, check `.github/plugin/marketplace.json` on the destination branch or tag and record your current plugins with `copilot plugin list`.

Every source registers as `hve-core`. Removing it with `--force` **uninstalls all plugins from that registration**. Only when ready, run:

```bash
copilot plugin marketplace remove hve-core --force
```

Register the new source, browse `hve-core`, and install `hve-core@hve-core` (on `main`, Stable, or `v4.0.0`) or `hve-core-all@hve-core` (when the catalog lists it as All). For routine updates on the same branch, keep the registration and run `copilot plugin marketplace update hve-core` followed by `copilot plugin update <installed-plugin>@hve-core`. See [Copilot Plugin](docs/getting-started/methods/cli-plugins.md).

#### Offer plugins to a team in `.github/copilot/settings.json`

Commit `.github/copilot/settings.json` in a repository so Copilot offers the same plugins to everyone who opens it (replace `"hve-core@hve-core": true` with focused plugin keys if preferred):

```json
{
  "extraKnownMarketplaces": {
    "hve-core": {
      "source": {
        "source": "github",
        "repo": "microsoft/hve-core"
      }
    }
  },
  "enabledPlugins": {
    "hve-core@hve-core": true
  }
}
```

See [Team Adoption Guide](docs/customization/team-adoption.md).

</details>

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### GitHub Copilot App

Open **Customize** in the sidebar, select **+ Add plugin**, then **Manage marketplaces...**, and add `microsoft/hve-core`. Then open **Browse**, search for `hve`, and select **+ Install** next to `hve-core` (or the focused plugins you want).

<!-- markdownlint-disable MD033 -->
<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/copilot-app-install-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/install/copilot-app-install-light.svg">
  <img src="docs/docusaurus/static/img/install/copilot-app-install-light.svg" alt="Install HVE Core in GitHub Copilot App: open Customize and select + Add plugin then Manage marketplaces, add microsoft/hve-core, then search hve in Browse and select + Install." width="100%">
</picture>

<br>
<!-- markdownlint-enable MD033 -->

Open **Installed** to manage your plugins, then start a new session in your project.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### VS Code

Use **Copilot** as the chat session target. Run **Chat: Open Customizations**, open **Plugins**, then **Add Marketplace**, and enter `microsoft/hve-core` (VS Code also accepts `#ref` suffixes such as `#release/stable`, `#release/prerelease`, or `#v4.0.0`). Return to **Browse**, search for `hve`, and select **Install**.

<!-- markdownlint-disable MD033 -->
<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/vscode-install-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/install/vscode-install-light.svg">
  <img src="docs/docusaurus/static/img/install/vscode-install-light.svg" alt="Install HVE Core in Visual Studio Code: open Customizations Plugins and click Add Marketplace, enter microsoft/hve-core in Add Plugin Marketplace, then search hve in Browse customizations and select Install." width="100%">
</picture>

<br>
<!-- markdownlint-enable MD033 -->

The installed plugin name appears in the command prefix. On `main` with `hve-core` installed, look for `/hve-core:rpi` in a new Copilot chat. If you installed a focused plugin (such as `hve-base`) or a different full bundle (such as `hve-core-all` on current `release/prerelease`), use that installed plugin name as the prefix.

<details>
<summary>Install from VS Code chat instead</summary>

Send each line separately:

```text
/plugin marketplace add microsoft/hve-core
/plugin install hve-core@hve-core
```

</details>

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### VS Code extension

Install [HVE Core from the Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core) for Stable, or select **Switch to Pre-Release Version** on the extension page. Both share the same extension ID.

The extension omits canvases, and its instructions may not reach Copilot sessions. Use one installation route at a time. [Compare setup options](docs/getting-started/install.md) or [verify a published build](docs/security/sbom-verification.md).

The currently published `v4.0.0` Stable VSIX was packaged before the `plugins/` consolidation on `main`, so it still ships experimental skills such as `caveman`, `mural`, and `copilot-otel-metrics`, pre-consolidation skill names, and `/hve-core-installer` instead of `/hve-setup`. Future VSIX releases built from `main` omit experimental skills and ship `/hve-setup` with the consolidated skill set.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## Example prompts across HVE Core

Most core skills start from plain language or direct slash commands. Invoke `/investigation` and experimental skills explicitly. In VS Code with a plugin installed, add the plugin prefix (such as `/hve-core:requirements` or `/hve-planning:requirements`).

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

| Example request                                                                                 | Skill triggered                                                | Plugin                                                      |
|-------------------------------------------------------------------------------------------------|----------------------------------------------------------------|-------------------------------------------------------------|
| "Draft a PRD from docs/brd-payments.md with FR/NFR IDs and acceptance criteria."                | [`/requirements`](docs/reference/skills/requirements.md)       | `hve-planning`                                              |
| "Write an ADR comparing Redis and Postgres caching with tradeoffs and consequences."            | [`/architecture`](docs/reference/skills/architecture.md)       | `hve-planning`                                              |
| "Coach our team through brainstorming for night-shift technicians and prep an RPI handoff."     | [`/design-thinking`](docs/reference/skills/design-thinking.md) | `hve-planning`                                              |
| "Run a defensive STRIDE threat model and OWASP review on src/auth/."                            | [`/security`](docs/reference/skills/security.md)               | `hve-trust-and-safety`                                      |
| "Map user data flows in src/profiles/ and check DPIA triggers and retention gaps."              | [`/privacy`](docs/reference/skills/privacy.md)                 | `hve-trust-and-safety`                                      |
| "Audit our modal dialog against WCAG 2.2 and ARIA APG and build a coverage matrix."             | [`/accessibility`](docs/reference/skills/accessibility.md)     | `hve-trust-and-safety`                                      |
| "Decompose docs/prd-auth.md into GitHub issues with a dry-run preview before writing."          | [`/backlog`](docs/reference/skills/backlog.md)                 | `hve-delivery`                                              |
| "Open a pull request for this branch and inspect the failing pipeline build."                   | [`/git-workflow`](docs/reference/skills/git-workflow.md)       | `hve-delivery`                                              |
| "Check docs/ for drift against recent code changes and validate Markdown links."                | [`/documentation`](docs/reference/skills/documentation.md)     | `hve-delivery`                                              |
| "Review my current branch diff with functional checks and opt into the security vector."        | [`/code-review`](docs/reference/skills/code-review.md)         | `hve-base` (add `hve-trust-and-safety` for security vector) |
| "Plan a change to check top-level docs folders for missing READMEs. Stop before editing files." | [`/rpi`](docs/reference/skills/rpi.md) (`phase=plan`)          | `hve-base`                                                  |

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### Explicit `/slash`-only skills

These skills set `disable-model-invocation: true`, so Copilot never starts them automatically. Invoke them by name when needed:

| Explicit command                                                                  | What it does                                                                  | Plugin                |
|-----------------------------------------------------------------------------------|-------------------------------------------------------------------------------|-----------------------|
| [`/investigation`](docs/reference/skills/investigation.md) `mode=rca scope=logs/` | Incident triage, falsifiable RCA, and postmortems using `evidence-collector`  | `hve-delivery`        |
| [`/caveman`](docs/reference/skills/caveman.md) `full`                             | Ultra-compressed response prose with automatic clarity pauses on code/safety  | `hve-experimentation` |
| [`/copilot-otel-metrics`](docs/reference/skills/copilot-otel-metrics.md)          | Configure Copilot OpenTelemetry export, local Grafana stack, or Azure capture | `hve-experimentation` |
| [`/demo-setup`](docs/reference/skills/demo-setup.md)                              | Build repeatable Design Thinking persona workshop demos and hi-fi prototypes  | `hve-experimentation` |
| [`/mural`](docs/reference/skills/mural.md)                                        | Automate Mural workspaces, boards, and sticky notes via the Python REST CLI   | `hve-experimentation` |

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## Plan a change with RPI

For multi-step engineering changes, [`/rpi`](docs/reference/skills/rpi.md) runs a Plan-first lifecycle (`Plan -> Implement -> Review -> Follow-up`). Ask for research when facts are missing, challenge an assumption, or request a critique of the plan. Use Refine to simplify the changes. Walkthrough (`/rpi phase=walkthrough`) explains existing work.

<!-- markdownlint-disable MD033 -->
<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/readme/rpi-lifecycle-rail-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/readme/rpi-lifecycle-rail-light.svg">
  <img src="docs/docusaurus/static/img/readme/rpi-lifecycle-rail-light.svg" alt="Plan-first RPI lifecycle rail showing Plan, Implement, Review, and Follow-up with Plan with me or manual approval gate, optional Challenge, Critique, Refine, and Research levers, standalone Walkthrough, and RPI Workflow Canvas live sync." width="100%">
</picture>

<br>
<!-- markdownlint-enable MD033 -->

### Example: settling a policy decision during planning

Suppose you want the build to catch missing READMEs in top-level documentation folders, while some folders already lack one. Add `.copilot-tracking/` to `.gitignore` and run:

```text
/rpi phase=plan Check how this project documents its folders.
Propose a README policy that fits the existing layout.
Show me an example from the repo and flag any exceptions.
Stop before editing source files.
```

In Copilot App, select the `rpi` skill and enter the request starting at `phase=plan`. In VS Code, use `/hve-core:rpi` (or `/hve-base:rpi`).

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

| Your choice                 | What changes in the plan                                                                |
|-----------------------------|-----------------------------------------------------------------------------------------|
| Flag new gaps only          | Record the existing exceptions and remove each exception when its folder gets a README. |
| Require a README everywhere | Fill the existing gaps before turning on the check.                                     |

<!-- markdownlint-disable MD033 -->
<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/rpi-workflow-canvas/readme-decision-dark.webp">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/rpi-workflow-canvas/readme-decision-light.webp">
  <img src="docs/docusaurus/static/img/rpi-workflow-canvas/readme-decision-light.webp" alt="The Plan view shows folders missing a README beside the question about existing gaps." width="800">
</picture>

<br>
<!-- markdownlint-enable MD033 -->

Full Plan view: [Light](docs/docusaurus/static/img/rpi-workflow-canvas/plan-full-light.webp) · [Dark](docs/docusaurus/static/img/rpi-workflow-canvas/plan-full-dark.webp) · [Answer a decision in the RPI Workflow canvas](docs/rpi/rpi-workflow-canvas.md#answer-a-decision)

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

For a resumable workflow across every phase, run `/rpi phase=full` and choose **Plan with me** to stop before implementation (or pass `mode=manual` to pause at each phase). Only direct user chat or sent canvas items count as approval. If you choose **Handle it end to end**, Copilot can continue through review without a separate plan approval prompt.

To resume an active full session, point Copilot to its saved state file under `.copilot-tracking/rpi-sessions/<date>/<session-slug>/<task-slug>-state.json`. To feed earlier outputs into another task or single phase, pass the saved plan and change log (plus the critique if one ran). See [Your First Full Workflow](docs/getting-started/first-workflow.md) and [RPI Workflow](docs/rpi/README.md).

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## Architecture and skill migration posters

Open either full-resolution SVG poster to zoom in on the plugin catalog, tool allowlists, canvases, and legacy-to-skill replacements.

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### Consolidated architecture block diagram

<!-- markdownlint-disable MD033 -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/posters/hve-core-architecture-poster-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/posters/hve-core-architecture-poster-light.svg">
  <img src="docs/docusaurus/static/img/posters/hve-core-architecture-poster-light.svg" alt="HVE Core Consolidated Architecture, Hardening, and Vally 0.23.0 Block Diagram Poster" width="100%">
</picture>
<!-- markdownlint-enable MD033 -->

Open full-size Architecture Poster SVG: [Light](docs/docusaurus/static/img/posters/hve-core-architecture-poster-light.svg) · [Dark](docs/docusaurus/static/img/posters/hve-core-architecture-poster-dark.svg) · [Architecture documentation](docs/architecture/README.md)

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

### Skill migration guide

Find the skill and mode that replace an older agent, prompt command, or platform-specific backlog command, with example prompts across every plugin.

<!-- markdownlint-disable MD033 -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/posters/hve-core-skill-migration-poster-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="docs/docusaurus/static/img/posters/hve-core-skill-migration-poster-light.svg">
  <img src="docs/docusaurus/static/img/posters/hve-core-skill-migration-poster-light.svg" alt="HVE Core Skill Migration Poster showing how consolidated skills replace legacy agents and prompts" width="100%">
</picture>
<!-- markdownlint-enable MD033 -->

Open full-size Skill Migration Poster SVG: [Light](docs/docusaurus/static/img/posters/hve-core-skill-migration-poster-light.svg) · [Dark](docs/docusaurus/static/img/posters/hve-core-skill-migration-poster-dark.svg) · [Package and Command Migration Guide](docs/getting-started/package-migration.md)

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

## Team setup and contributions

Use [`/hve-setup`](docs/reference/skills/hve-setup.md) to check an installation or [offer the plugin to your team](docs/customization/team-adoption.md). To adapt a skill to your own conventions or scaffold a new one, start with [`/hve-builder`](docs/reference/skills/hve-builder.md).

[Contributing guide](CONTRIBUTING.md) · [Getting Started](docs/getting-started/README.md) · [Report an issue](https://github.com/microsoft/hve-core/issues) · [Discussions](https://github.com/microsoft/hve-core/discussions)

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

---

<!-- markdownlint-disable MD033 -->
<br>
<!-- markdownlint-enable MD033 -->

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
