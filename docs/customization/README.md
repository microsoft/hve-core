# Customizing HVE Core

Share plugin defaults through repository settings. Create a skill for a custom workflow, copy HVE Core into your repository, or maintain a fork to change HVE Core itself.

## Before You Customize

Your adoption route determines which files you control and how updates arrive.

| Customization Level     | Plugin or Team Default | Owned Repository Copy | Fork or Clone |
|-------------------------|:----------------------:|:---------------------:|:-------------:|
| VS Code Settings        |          Yes           |          Yes          |      Yes      |
| copilot-instructions.md |          Yes           |          Yes          |      Yes      |
| .instructions.md files  |    Yes (your repo)     |          Yes          |      Yes      |
| Custom repo skills      |    Yes (your repo)     |          Yes          |      Yes      |
| Modify HVE Core skills  |           No           |          Yes          |      Yes      |
| Modify HVE Core agents  |           No           |          Yes          |      Yes      |
| Build system changes    |           No           |          No           |      Yes      |

Start with the [plugin](../getting-started/install#install-the-plugin), choosing either All (`hve-core`) or a set of focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), with opt-in `hve-experimentation` added when needed. Commit `.github/copilot/settings.json` as a [team default](../getting-started/install#offer-the-plugin-to-your-team) so everyone who opens the repository gets the same plugin selection automatically.

When your repository should own and modify its HVE Core files directly, run `/hve-setup` to [copy HVE Core into your repository](../getting-started/install#copy-hve-core-into-your-repository). The setup skill copies agents, instructions, and complete skill directories into `.github/` with repository-relative paths, omits hooks, and can also recommend an install route or configure MCP servers.

The [VS Code extension](../getting-started/install#use-the-vs-code-extension) installs the core bundle from the Marketplace, though it omits canvases and `hve-experimentation` and its instructions may not reach Copilot sessions. To change HVE Core itself or run a custom distribution channel, [work from a clone](../getting-started/install#work-from-a-clone) or [fork the repository](forking).

## Adoption and Customization Spectrum

Start with the lightest layer that solves your problem, then move deeper only when your team needs direct ownership.

```mermaid
graph LR
  accTitle: HVE Core Adoption and Customization Spectrum
  accDescr: Adoption moves from team defaults in repository settings, to repository instructions and custom skills authored with HVE Builder, to owned repository copies, and finally to an independent fork.
    A["Team Defaults<br/>.github/copilot/settings.json"] --> B["Repo Instructions<br/>& Custom Skills"]
    B --> C["Owned Repo Copy<br/>via /hve-setup"]
    C --> D["Independent Fork<br/>& Custom Distribution"]
```

| Layer               | What You Control                                                                                                                               | Best For                                                                             |
|---------------------|------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------|
| Team defaults       | `.github/copilot/settings.json` naming the marketplace and enabled plugins                                                                     | Standardizing plugin selection across a repository while taking upstream updates     |
| Repo instructions   | `.github/copilot-instructions.md` and scoped `.instructions.md` files                                                                          | Encoding coding standards, review rules, and workspace layout with minimal overhead  |
| Custom repo skills  | `.github/skills/<name>/SKILL.md`, authored and validated with `/hve-builder`                                                                   | Reusable slash commands, domain protocols, and team scripts alongside upstream HVE   |
| Custom repo agents  | `.github/agents/<name>.agent.md`                                                                                                               | Guard-isolated subagents or custom personas requiring explicit tool restrictions     |
| Owned repo copy     | Full local copies of HVE Core components under `.github/` tracked by `.hve-tracking.json`                                                      | Teams that modify HVE Core assets in place without maintaining a full fork           |
| Fork and adaptation | Full repository copy including `plugins/<pkg>/`, root `plugin.json`, `.github/plugin/marketplace.json`, validation scripts, and release config | Organizations running a private marketplace, custom validation, or divergent catalog |

## Authoring and Validating with HVE Builder

Use `/hve-builder` to create, improve, refactor, replace, review, or validate instructions, agents, subagents, and skills. HVE Builder confirms the write boundary, applies edits, runs local validation, and dispatches a fresh-context review subagent against its requirements catalog and rubric before reporting a verdict.

```text
/hve-builder mode=create targets=.github/skills/api-review/SKILL.md requirements="Create an API design review skill with OpenAPI schema validation"
```

Use `mode=review` or `mode=validate` for read-only assessments without modifying files. Each artifact guide in this section includes type-specific `/hve-builder` examples.

## Guides in This Section

### Core Adoption and Authoring

* [Team Adoption and Governance](team-adoption): Roll out `.github/copilot/settings.json` defaults, owned repository copies, naming conventions, and review workflows
* [Customizing with Instructions](instructions): Configure `copilot-instructions.md` and path-scoped `.instructions.md` files
* [Authoring Custom Skills](skills): Build domain knowledge bundles, progressive disclosure references, and reusable slash commands
* [Creating Custom Agents](custom-agents): Define guard-isolated subagents and custom agents with tool restrictions and preloaded skills
* [Forking and Extending](forking): Fork HVE Core, distribute a private marketplace, and sync with upstream

### Distribution, Environment, and Internals

* [Managing the HVE Core Plugin Manifest](packages): Understand `plugins/<pkg>/plugin.json`, root `plugin.json`, `.github/plugin/marketplace.json`, and repository adoption
* [Environment Customization](environment): Customize DevContainers, VS Code settings, MCP servers, and the coding agent environment
* [Build System and Validation](build-system): Overview of manifest sync, frontmatter schemas, and local validation, linked to full contributor references

### Optional Setups

* [Enterprise Artifact Hub](enterprise-artifact-hub): Optional setup for redirecting package registries, GitHub releases, PowerShell galleries, and base images behind corporate firewalls or air-gapped networks
* [Copilot OpenTelemetry Metrics](copilot-otel-metrics): Optional setup from the opt-in `hve-experimentation` plugin (`copilot-otel-metrics`) for exporting Copilot metrics, traces, and events to a local Grafana stack or Azure Monitor

## Related Resources

* [Getting Started](../getting-started/): Installation routes, client setup, and your first workflow
* [Contributing Guides](../contributing/): Repository contributor rules, validation lanes, and artifact syntax schemas
* [Architecture](../architecture/): Distribution pipeline, plugin manifest architecture, and CI workflows

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
