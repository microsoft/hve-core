# HVE Core

Hypervelocity Engineering (HVE) Core gives GitHub Copilot a way to apply your team's engineering standards to a change. You can ask for a plan, settle open questions before editing files and check the finished work against what you approved.

[Install HVE Core](#install-hve-core) · [Try a plan](#try-a-plan) · [Set up your team](docs/customization/team-adoption.md) · [Documentation](https://microsoft.github.io/hve-core/)

## A decision you might make during planning

Suppose you want the build to catch missing READMEs in top-level documentation folders. Some folders already lack a README. Should that block the next pull request?

| Your choice                 | What changes in the plan                                                                |
|-----------------------------|-----------------------------------------------------------------------------------------|
| Flag new gaps only          | Record the existing exceptions and remove each exception when its folder gets a README. |
| Require a README everywhere | Fill the existing gaps before turning on the check.                                     |

<!-- markdownlint-disable MD033 -->
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/rpi-workflow-canvas/readme-decision-dark.webp">
  <img src="docs/docusaurus/static/img/rpi-workflow-canvas/readme-decision-light.webp" alt="The Plan view shows folders missing a README beside the question about existing gaps." width="800">
</picture>
<!-- markdownlint-enable MD033 -->

Full-size capture: [Open the full Plan view](docs/docusaurus/static/img/rpi-workflow-canvas/plan-full-light.webp) · [Dark view](docs/docusaurus/static/img/rpi-workflow-canvas/plan-full-dark.webp)

[Answer a decision in the RPI Workflow canvas](docs/rpi/rpi-workflow-canvas.md#answer-a-decision). In a full session, you can send your choice to Copilot and check how it understood you before approving the plan.

## Install HVE Core

Use `main` to follow the examples here. The Stable and Prerelease branches currently have older plugin catalogs. If your team uses a release branch or tag, check which skills it includes before you start.

> [!IMPORTANT]
> HVE Core changes quickly. Review the workflows before relying on them in production. A plugin installed from source has no release attestation. For a verified release build, use the [VS Code extension](#vs-code-extension).

### Copilot CLI

Choose the source you want and run **only its marketplace command**. The branch sources pick up changes when you update. A tag keeps the catalog at that version.

**Main** · Current development

```bash
copilot plugin marketplace add microsoft/hve-core
```

**Stable** · Follow the Stable release branch

```bash
copilot plugin marketplace add microsoft/hve-core#release/stable
```

**Prerelease** · Follow the Prerelease branch

```bash
copilot plugin marketplace add microsoft/hve-core#release/prerelease
```

**Specific tag** · Replace `v4.0.0` with the exact [release tag](https://github.com/microsoft/hve-core/releases) you want. Stable tags use `v<version>` and prerelease tags use `prerelease-v<version>`.

```bash
copilot plugin marketplace add microsoft/hve-core#v4.0.0
```

Then install the `hve-core` plugin from your chosen marketplace:

```bash
copilot plugin install hve-core@hve-core
copilot plugin list
```

<details>
<summary>Switch an existing installation to another branch or tag</summary>

Every source above registers as `hve-core`. Removing that marketplace with `--force` **uninstalls all plugins you installed from it**. Run `copilot plugin list` and record the plugins you want to restore. Check your user and repository settings for shared defaults before you proceed.

Only when you're ready to remove that installation, run:

```bash
copilot plugin marketplace remove hve-core --force
```

Register the new source and reinstall your selections from its catalog. For updates on the same branch, keep the registration and [update the plugin](docs/getting-started/methods/cli-plugins.md).

</details>

### GitHub Copilot App

Open **Customize** in the sidebar. Select the marketplace settings control next to the marketplace dropdown and add `microsoft/hve-core`.

<!-- Capture pending.
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/copilot-app-add-dark.webp">
  <img src="docs/docusaurus/static/img/install/copilot-app-add-light.webp" alt="Copilot App marketplace settings with microsoft/hve-core entered as the source." width="720">
</picture>
-->

Search the marketplace for `hve-core` and select **Install**.

<!-- Capture pending.
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/copilot-app-install-dark.webp">
  <img src="docs/docusaurus/static/img/install/copilot-app-install-light.webp" alt="The hve-core plugin result in Customize with its Install button." width="720">
</picture>
-->

Open **Installed** to manage the plugin. Start a new session in your project.

### VS Code

Use **Copilot** as the chat session target. Run **Chat: Open Customizations** and select **Browse**. In the source menu, choose **Configure Marketplaces** and then **Add Marketplace**.

<!-- Capture pending.
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/vscode-add-dark.webp">
  <img src="docs/docusaurus/static/img/install/vscode-add-light.webp" alt="VS Code Add Marketplace input with microsoft/hve-core as the source." width="720">
</picture>
-->

Enter `microsoft/hve-core`. Return to **Browse**, choose that marketplace and install `hve-core`.

<!-- Capture pending.
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/docusaurus/static/img/install/vscode-install-dark.webp">
  <img src="docs/docusaurus/static/img/install/vscode-install-light.webp" alt="The hve-core entry in the VS Code plugin browser with Install selected." width="720">
</picture>
-->

The plugin name appears in the command prefix. Look for `/hve-core:rpi` in a new Copilot chat.

<details>
<summary>Install from VS Code chat instead</summary>

Send each line separately:

```text
/plugin marketplace add microsoft/hve-core
/plugin install hve-core@hve-core
```

</details>

### VS Code extension

Install [HVE Core from the Visual Studio Marketplace](https://marketplace.visualstudio.com/items?itemName=ise-hve-essentials.hve-core) for Stable. On the extension page, choose **Switch to Pre-Release Version** for prerelease builds. Both use the same extension ID.

The extension omits canvases and experimental skills. Its instructions may not reach Copilot sessions. Use a single installation route to avoid duplicate skills. [Compare setup options](docs/getting-started/install.md) or [verify a published build](docs/security/sbom-verification.md).

## Try a plan

Open a project with documentation. Add `.copilot-tracking/` to the project's `.gitignore` to keep local work notes out of commits.

In an interactive Copilot CLI session, enter:

```text
/rpi phase=plan Check how this project documents its folders. Propose a README policy that fits the existing layout. Show me an example from the repo and flag any exceptions. Stop before editing source files.
```

In Copilot App, choose the `rpi` skill and enter the request starting at `phase=plan`. With the VS Code plugin, use `/hve-core:rpi` or `/hve-base:rpi` for the focused Base plugin.

Open the plan under `.copilot-tracking/plans/`. Check the cited folder against the proposed rule. If the rule would reject a valid layout, tell Copilot which folders to exclude and why. The plan phase stops before implementation.

### Take a change through review

Start `/rpi phase=full` with your task for a resumable workflow.

| Phase     | What to expect                                                                                                       |
|-----------|----------------------------------------------------------------------------------------------------------------------|
| Plan      | Copilot proposes the work and asks about decisions that affect it. Review the scope before approving implementation. |
| Implement | Copilot makes the approved changes and records what it checked.                                                      |
| Review    | By default, a reviewer with fresh context compares the changes with the plan.                                        |
| Follow-up | Decide which findings to address now and which to leave for later.                                                   |

When information is missing, planning can pull in research. Ask for a challenge to an assumption or a critique of the plan before implementation. After review, ask for refinement to simplify the change.

You can also request a [single phase](docs/reference/skills/rpi.md). For example, `/rpi phase=walkthrough` explains a change you want to understand. For an independent review of an existing diff, use [`/code-review`](docs/reference/skills/code-review.md).

## Choose skills for your project

On `main`, `hve-core` includes the core workflows. If you already installed it, skip the focused plugins to avoid duplicates.

For a smaller installation, choose [focused plugins](docs/plugins/hve-core.md#choose-a-plugin) instead of `hve-core`. For example, install Base and Delivery together to plan a change with `/rpi` and work with issues through `/backlog`:

```bash
copilot plugin install hve-base@hve-core
copilot plugin install hve-delivery@hve-core
```

Add `hve-planning` to a focused setup for `/requirements` and `/architecture`, or `hve-trust-and-safety` for work such as `/accessibility`. You can add optional [experimental skills](docs/plugins/hve-experimentation.md) to either setup:

```bash
copilot plugin install hve-experimentation@hve-core
```

Skills can delegate limited work to a subagent. For example, `/investigation` can ask an evidence collector to read logs. You start the skill directly. The collector stays out of the agent picker.

In Copilot App, the plugin's **RPI Workflow** canvas shows decisions and progress. **Code Review** puts findings beside the captured changes. **Session Log** shows what happened during the session. You can use the skills in chat without opening a canvas.

## Team setup and contributions

Use [`/hve-setup`](docs/reference/skills/hve-setup.md) to check an installation or [offer the plugin to your team](docs/customization/team-adoption.md). [Instructions](docs/reference/instructions/README.md) apply to matching files. To adapt a skill to your own conventions, start with [`/hve-builder`](docs/reference/skills/hve-builder.md).

[Contributing guide](CONTRIBUTING.md) · [Report an issue](https://github.com/microsoft/hve-core/issues) · [Discussions](https://github.com/microsoft/hve-core/discussions)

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
