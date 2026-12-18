# Migrate to the HVE Core Identity

Keep `hve-core` for the complete plugin (All). The same marketplace also offers core [focused plugins](../plugins/hve-core#choose-a-plugin) (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`) plus opt-in `hve-experimentation`.

Do not combine All (`hve-core`) with the core focused plugins, because shared skills appear twice. Opt-in `hve-experimentation` is excluded from All and the VSIX and can coexist with either All or core focused plugins. The single VS Code extension remains `ise-hve-essentials.hve-core`. [HVE Core Identity and Channels](packages) explains how they relate.

Neither GitHub Copilot nor VS Code migrates automatically between different published identities, so follow the steps for your host below.

HVE Core also consolidated retired prompt files, standalone top-level agents, and per-phase micro-skills into distributable skills across these plugins. If a slash command or agent picker entry you relied on no longer resolves, [Retired Prompt Commands](#retired-prompt-commands) and [Retired Package Identities](#retired-package-identities) map each historical name to its current replacement.

## Replace Retired Identities

On `main` (the flat catalog), remove any retired focused plugin (`hve-sdlc`, `hve-sdlc-git`, `hve-sdlc-azure-devops`, `hve-project-planning`, `hve-sdlc-security`, or `hve-core-all`) and install its mapped replacement below, or install `hve-core` for All. Older catalogs such as the current `release/prerelease` branch still list `hve-core-all` as the full bundle. Remove any package-suffixed HVE Core VS Code extension before installing `ise-hve-essentials.hve-core`.

## GitHub Copilot Plugin Selection

### Normal Upgrades

Follow this sequence whenever you upgrade plugins from the `microsoft/hve-core` marketplace:

1. Inventory your existing marketplace aliases and installed plugin selections across both user scope (`~/.copilot/settings.json`) and repository scopes (`.github/copilot/settings.json` and `.github/copilot/settings.local.json`):

   ```bash
   copilot plugin marketplace list
   copilot plugin list
   ```

2. Refresh the marketplace catalog first, then update each installed plugin by its actual installed name:

   ```bash
   copilot plugin marketplace update hve-core
   copilot plugin update <installed-plugin>@hve-core
   ```

   For example, update `hve-core@hve-core` for All on `main`, Stable, or `v4.0.0`, `hve-core-all@hve-core` if installed from the current Prerelease branch, or each installed focused or experimental plugin (`hve-base@hve-core`, `hve-experimentation@hve-core`).

> [!WARNING]
> Never run `copilot plugin marketplace remove --force` as a normal upgrade. It uninstalls every plugin selection installed from that marketplace across your setup without creating a restoration plan.

### Switching Branches or Tags

Copilot CLI supports `owner/repo#ref` on `copilot plugin marketplace add` (`main` by default, `#release/stable`, `#release/prerelease`, or a published tag such as `#v4.0.0` or `#prerelease-v<version>`). Use `main` for the current flat plugin catalog. To pin, prefer a published release tag, which never moves; branch refs advance with each promotion. `v4.0.0` predates the current focused-plugin layout, so the first tag that carries it is the next release.

The Stable and Prerelease branches currently carry older plugin catalogs until promotion, and the current Prerelease branch still uses `hve-core-all` as the full bundle. A plugin installed from source carries no release attestation at any ref.

Every source registers under the `hve-core` marketplace alias. Removing that alias with `--force` uninstalls every plugin installed from it. Do not run `--force` during routine updates on the same branch.

<details>
<summary>Switch an existing registration to another branch or tag</summary>

1. Inventory every marketplace alias and plugin selection across user scope (`copilot plugin marketplace list`, `copilot plugin list`, `~/.copilot/settings.json`) and repository scopes (`.github/copilot/settings.json`, `.github/copilot/settings.local.json`), and write down the exact plugins to restore.
2. Before you remove your current marketplace, check `.github/plugin/marketplace.json` on the destination branch or tag. Match the plugins you need by description.
3. Only when you are ready to remove the existing installation, remove the old registration (this uninstalls **all plugins installed from `hve-core`**):

   ```bash
   copilot plugin marketplace remove hve-core --force
   ```

4. Register the new source ref and inspect its catalog. Replace `microsoft/hve-core` with `microsoft/hve-core#release/stable`, `microsoft/hve-core#release/prerelease`, or `microsoft/hve-core#<tag>` when targeting a release ref:

   ```bash
   copilot plugin marketplace add microsoft/hve-core
   copilot plugin marketplace browse hve-core
   ```

5. Reinstall your selections using the exact names from that catalog. For All on `main`, Stable, or `v4.0.0`, run:

   ```bash
   copilot plugin install hve-core@hve-core
   copilot plugin list
   ```

   If the catalog lists `hve-core-all` as the full bundle, as the current Prerelease branch does, run `copilot plugin install hve-core-all@hve-core` instead and check the result with `copilot plugin list`.

</details>

To update plugins on the same branch afterward, keep the registration and use the normal upgrade steps above with each actual installed plugin name, or see [Update the Plugin](install#update-the-plugin).

## VS Code Extension Selection

The sole extension identity is `ise-hve-essentials.hve-core`. Stable and PreRelease carry the same components and differ in version and cadence. Select the channel on the HVE Core extension page in VS Code. [VS Code Extension Channels](packages#vs-code-extension-channels) explains how channel releases are produced and the current state of the release branches.

## Repository Adoption

Copy HVE Core into your repository when the repository should own and review its HVE Core files.

1. Pin or clone the HVE Core source version you intend to adopt.
2. Invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code), which copies every manifest component declared by root `plugin.json`.
3. Review the components and collisions before allowing writes.
4. Review the resulting `.hve-tracking.json` manifest before committing adopted files.

The installer preserves repository-relative paths for every copied component. Each skill includes its complete distributable directory, excluding local tests, environments, and caches. The installer does not copy hooks, and HVE Core currently ships none.

Schema version 2 stores `selection.profile` and `selection.components`, and its file records identify component ownership without package identity. Existing schema version 1 tracking files are not upgraded in place: remove `.hve-tracking.json` and run a clean installation. New schema version 2 file records use the schema-default `stable` maturity, because the single plugin manifest no longer declares per-component maturity.

## Retired Package Identities

### Retired focused plugins

On `main` (the flat catalog), earlier focused Copilot plugins were consolidated into core focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`) plus optional `hve-experimentation`. Older catalogs such as the current `release/prerelease` branch still list `hve-core-all` as the full bundle. On `main`, install All (`hve-core`) or the mapped focused plugins below:

| Retired focused plugin  | Replacement focused plugin                                                                                                      |
|-------------------------|---------------------------------------------------------------------------------------------------------------------------------|
| `hve-core-all`          | `hve-core` (All on `main`, Stable, and `v4.0.0`. Older catalogs such as current `release/prerelease` still use `hve-core-all`)  |
| `hve-sdlc`              | `hve-base` (RPI, code review, HVE Builder, HVE Setup, canvases) or `hve-delivery` (Git, backlogs, docs, investigation), by task |
| `hve-sdlc-git`          | `hve-delivery`                                                                                                                  |
| `hve-sdlc-azure-devops` | `hve-delivery`                                                                                                                  |
| `hve-project-planning`  | `hve-planning` (and `hve-delivery` for work items and backlogs)                                                                 |
| `hve-sdlc-security`     | `hve-trust-and-safety`                                                                                                          |

### Retired extension identities

These VS Code extension identities are retired. Their capabilities now ship through the complete `hve-core` plugin and extension. The Marketplace offers no deprecation or tombstone signal, so an already-installed retired extension keeps surfacing commands that no longer resolve. Install `ise-hve-essentials.hve-core`, verify the replacement, then uninstall each retired extension listed below.

| If you installed                          | Install instead                                                                                          |
|-------------------------------------------|----------------------------------------------------------------------------------------------------------|
| `ise-hve-essentials.hve-ado`              | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-coding-standards` | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-data-science`     | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-design-thinking`  | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-experimental`     | `ise-hve-essentials.hve-core` (and `hve-experimentation@hve-core` plugin for opt-in experimental skills) |
| `ise-hve-essentials.hve-github`           | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-installer`        | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-jira`             | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-gitlab`           | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-core-all`         | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-project-planning` | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-rpi`              | `ise-hve-essentials.hve-core`                                                                            |
| `ise-hve-essentials.hve-security`         | `ise-hve-essentials.hve-core`                                                                            |

### Retired read-only backlog commands

Each replacement resolves your tracker from the workspace, so you no longer choose a platform variant. In VS Code with a plugin installed, add the plugin prefix such as `/hve-core:backlog` or `/hve-delivery:backlog`.

| Retired command                                | Replacement                    |
|------------------------------------------------|--------------------------------|
| `/ado-discover-work-items`                     | `/backlog mode=plan discover`  |
| `/github-discover-issues`                      | `/backlog mode=plan discover`  |
| `/jira-discover-issues`                        | `/backlog mode=plan discover`  |
| `/ado-triage-work-items`                       | `/backlog mode=plan triage`    |
| `/github-triage-issues`                        | `/backlog mode=plan triage`    |
| `/jira-triage-issues`                          | `/backlog mode=plan triage`    |
| `/ado-sprint-plan`                             | `/backlog mode=plan sprint`    |
| `/github-sprint-plan`                          | `/backlog mode=plan sprint`    |
| `/ado-get-my-work-items`                       | `/backlog mode=plan my-work`   |
| `/ado-process-my-work-items-for-task-planning` | `/backlog mode=plan task-plan` |
| `/github-suggest`                              | `/backlog mode=plan resume`    |
| `/backlog-plan`                                | `/backlog mode=plan`           |

### Retired mutation backlog commands

| Retired command           | Replacement                 |
|---------------------------|-----------------------------|
| `/ado-add-work-item`      | `/backlog mode=execute add` |
| `/github-add-issue`       | `/backlog mode=execute add` |
| `/ado-update-wit-items`   | `/backlog mode=execute run` |
| `/github-execute-backlog` | `/backlog mode=execute run` |
| `/jira-execute-backlog`   | `/backlog mode=execute run` |
| `/backlog-execute`        | `/backlog mode=execute`     |

### Commands absorbed elsewhere

| Retired command       | Replacement                                                       |
|-----------------------|-------------------------------------------------------------------|
| `/jira-prd-to-wit`    | `/backlog mode=decompose`                                         |
| `/jira-setup`         | `/backlog mode=jira` (credential setup guidance inside `backlog`) |
| `/hve-core-installer` | `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup`)     |
| `/rai`                | `/responsible-ai`                                                 |

### Retired RPI per-phase commands and installer skills

| Retired command or skill | Replacement                                                                              |
|--------------------------|------------------------------------------------------------------------------------------|
| `/rpi-research`          | `/rpi phase=research` (`/hve-core:rpi phase=research` or `/hve-base:rpi phase=research`) |
| `/rpi-plan`              | `/rpi phase=plan`                                                                        |
| `/rpi-plan-critique`     | `/rpi phase=critique`                                                                    |
| `/rpi-implement`         | `/rpi phase=implement`                                                                   |
| `/rpi-review`            | `/rpi phase=review`                                                                      |
| `/rpi-refine`            | `/rpi phase=refine`                                                                      |
| `/rpi-challenger`        | `/rpi phase=challenge`                                                                   |
| `/rpi-walkthrough`       | `/rpi phase=walkthrough`                                                                 |
| `hve-core-installer`     | `/hve-setup`                                                                             |

### Relocated skills within HVE Core

| Former standalone skill | Consolidated skill and plugin                              |
|-------------------------|------------------------------------------------------------|
| `jira`                  | `/backlog mode=jira` (`hve-delivery`)                      |
| `gitlab`                | `/git-workflow mode=gitlab` (`hve-delivery`)               |
| `gh-code-scanning`      | `/security mode=code-scanning` (`hve-trust-and-safety`)    |
| `video-to-gif`          | `/presentation-media-production mode=gif` (`hve-planning`) |

### Retired agents

Standalone top-level agents were consolidated into domain skills. Guard-isolated subagents (`evidence-collector`, `outlook-drafter`, `privacy-control-assessor`, `rai-governance-assessor`, `cve-reachability-assessor`, `security-assessor`, `security-verifier`) remain as `.agent.md` subagents dispatched automatically by their owning skills.

| Retired agent                                      | Where its capability went                                                                                    |
|----------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| `RPI Agent`                                        | `/rpi phase=full` (and `/rpi phase=<phase>` for single phases, with optional `hve-core-rpi-workflow` canvas) |
| `Task Researcher`                                  | `/rpi phase=research`                                                                                        |
| `Task Planner`                                     | `/rpi phase=plan`                                                                                            |
| `Task Implementor`                                 | `/rpi phase=implement`                                                                                       |
| `Task Reviewer`                                    | `/rpi phase=review`                                                                                          |
| `Code Review`                                      | `/code-review` (with optional `hve-core-code-review` canvas)                                                 |
| `Documentation`                                    | `/documentation` (`mode=audit`, `drift`, `validate`, `author`, `spell-check`)                                |
| `ADO Backlog Manager`                              | `/backlog` (`mode=plan`, `execute`, `decompose`, `groom`)                                                    |
| `GitHub Backlog Manager`                           | `/backlog` (`mode=plan`, `execute`, `decompose`, `groom`)                                                    |
| `Jira Backlog Manager`                             | `/backlog` (`mode=plan`, `execute`, `decompose`, `groom`, `jira`)                                            |
| `Backlog Manager`                                  | `/backlog`                                                                                                   |
| `ADO PRD to WIT`                                   | `/backlog mode=decompose` (read-only planning, then `/backlog mode=execute run`)                             |
| `Jira PRD to WIT`                                  | `/backlog mode=decompose` (read-only planning, then `/backlog mode=execute run`)                             |
| `Functional Planner`                               | `/backlog mode=decompose`                                                                                    |
| `Agile Coach`                                      | Work-item grooming and story quality references inside `/backlog mode=groom`                                 |
| `Product Manager Advisor`                          | Evidence-quality questioning and prioritization inside `/requirements`                                       |
| `BRD Builder` / `PRD Builder`                      | `/requirements` (`mode=brd`, `mode=prd`, `mode=proposal`, `mode=hypothesis`, `mode=meeting-intake`)          |
| `Meeting Analyst`                                  | `/requirements mode=meeting-intake`                                                                          |
| `ADR Creator`                                      | `/architecture mode=adr`                                                                                     |
| `DT Coach` / `DT Learning Tutor`                   | `/design-thinking` (`mode=coach`, `mode=learn`, `mode=export`, `mode=customer-cards`, `mode=rpi-handoff`)    |
| `UX/UI Designer`                                   | `/ux-design` (`mode=coach`, `mode=artifact`)                                                                 |
| `Data Science and Engineering Coach`               | `/data-science`, `/data-engineering`, and `/ai-evaluation`                                                   |
| `Experiment Designer`                              | `/data-science mode=experiment` and `/requirements mode=hypothesis`                                          |
| `Engagement Report Generator`                      | `/engagement-reporting` (`mode=report`, `mode=review`, `mode=council`, `mode=distribute`)                    |
| `Security Planner` / `Security Reviewer`           | `/security` (`mode=planning`, `mode=review`, `mode=drift`, `mode=tm7`, `mode=code-scanning`)                 |
| `SSSC Planner` / `SSSC Reviewer`                   | `/supply-chain` (`mode=posture`, `mode=planning`, `mode=vex`)                                                |
| `RAI Planner`                                      | `/responsible-ai` (`mode=planning`, `mode=review`, `mode=mural`)                                             |
| `Accessibility Planner` / `Accessibility Reviewer` | `/accessibility` (`mode=planning`, `mode=review`, `mode=coverage`, `mode=probe`, `mode=verify-intent`)       |

### Behavior that got wider

Runtime tracker resolution removed restrictions the platform-specific commands carried:

* `/github-suggest` resumed GitHub sessions only. `/backlog mode=plan resume` resumes on any supported tracker.
* `/ado-get-my-work-items` and the task-planning pair were Azure DevOps only. Both now work on any supported tracker through `/backlog mode=plan`.
* Single-item creation used a fixed list of Azure DevOps work item types. `/backlog mode=execute add` now discovers the types your tracker actually offers.

Autonomy tiers, content sanitization, dry-run preview, planning file locations and formats, and MCP server configuration are unchanged.

## Retired Prompt Commands

HVE Core no longer ships prompt files. Each workflow a former prompt started now lives in a consolidated skill, so behavior has a single source of truth. In Copilot CLI, invoke the skill name directly (for example `/rpi phase=plan`). In VS Code with a plugin installed, add the plugin prefix (for example `/hve-core:rpi phase=plan` for All or `/hve-base:rpi phase=plan` for `hve-base`).

> [!NOTE]
> Copilot can select skills automatically unless `disable-model-invocation: true` is set. Invoke manual skills by name (`investigation` plus the opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`). See [Invoking Skills](methods/cli-plugins#invoking-skills).

### Former prompt commands mapped to consolidated skills

| Retired command                       | Replacement                                                                                                                             |
|---------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| `/accessibility-coverage-matrix`      | `/accessibility mode=coverage`                                                                                                          |
| `/cspell-config`                      | `/documentation mode=spell-check`                                                                                                       |
| `/dt-figma-export`                    | `/design-thinking mode=export`                                                                                                          |
| `/engagement-report-council-critique` | `/engagement-reporting mode=council`                                                                                                    |
| `/git-commit`                         | `/git-workflow mode=commit`                                                                                                             |
| `/git-merge`                          | `/git-workflow mode=merge` (asks for the target branch)                                                                                 |
| `/git-setup`                          | `/git-workflow mode=setup`                                                                                                              |
| `/incident-response`                  | `/investigation mode=triage` or `/investigation mode=rca` (escalate confirmed security breaches to human-led security incident command) |
| `/risk-register`                      | `/requirements mode=risk-register`                                                                                                      |
| `/rpi`                                | `/rpi` (`phase=full` or `phase=<single-phase>`)                                                                                         |
| `/synth-data-generate`                | `/data-engineering mode=synth-data`                                                                                                     |

### Security and supply chain

| Retired command            | Replacement                                                                       |
|----------------------------|-----------------------------------------------------------------------------------|
| `/security-review`         | `/security mode=review` (accepts `scope`, framework target, and `plan` inputs)    |
| `/security-review-llm`     | `/security mode=review` targeting OWASP LLM and agentic frameworks                |
| `/security-review-web`     | `/security mode=review` targeting OWASP Top 10                                    |
| `/security-review-sbd`     | `/security mode=review` targeting Secure by Design                                |
| `/security-capture`        | `/security mode=planning` (start without a PRD or BRD for capture)                |
| `/security-plan-from-prd`  | `/security mode=planning` seeded from your PRD or BRD                             |
| `/sssc-capture`            | `/supply-chain mode=planning` (start without a PRD, BRD, or security plan)        |
| `/sssc-from-prd`           | `/supply-chain mode=planning` seeded from your PRD                                |
| `/sssc-from-brd`           | `/supply-chain mode=planning` seeded from your BRD                                |
| `/sssc-from-security-plan` | `/supply-chain mode=planning` extending a completed security plan                 |
| `/vex-implement`           | `/supply-chain mode=planning` focused on VEX backlog stand-up                     |
| `/vex-scan`                | `/supply-chain mode=vex` with optional `scope` and `product`                      |
| `/vex-triage`              | `/supply-chain mode=vex` targeting an existing Trivy, OSV-Scanner, or SPDX report |

### Responsible AI

| Retired command                | Replacement                                                            |
|--------------------------------|------------------------------------------------------------------------|
| `/rai`                         | `/responsible-ai`                                                      |
| `/rai-capture`                 | `/responsible-ai mode=planning` (start without a PRD or security plan) |
| `/rai-plan-from-prd`           | `/responsible-ai mode=planning` seeded from your PRD or BRD            |
| `/rai-plan-from-security-plan` | `/responsible-ai mode=planning` extending a completed security plan    |

### Design Thinking

| Retired command                    | Replacement                                                               |
|------------------------------------|---------------------------------------------------------------------------|
| `/dt-start-project`                | `/design-thinking mode=coach` describing the project                      |
| `/dt-resume-coaching`              | `/design-thinking mode=coach` asking to resume an existing project        |
| `/dt-method-next`                  | `/design-thinking mode=coach` asking which method comes next              |
| `/dt-method-04-ideation`           | `/design-thinking mode=coach method=4` for brainstorming ideation         |
| `/dt-method-04-convergence`        | `/design-thinking mode=coach method=4` to cluster ideas into themes       |
| `/dt-method-05-concepts`           | `/design-thinking mode=coach method=5` for user concepts                  |
| `/dt-method-05-evaluation`         | `/design-thinking mode=coach method=5` for stakeholder concept evaluation |
| `/dt-method-06-planning`           | `/design-thinking mode=coach method=6` to plan a low-fidelity prototype   |
| `/dt-method-06-building`           | `/design-thinking mode=coach method=6` to build the prototype             |
| `/dt-method-06-testing`            | `/design-thinking mode=coach method=6` to test the prototype              |
| `/dt-canonical-deck`               | `/design-thinking mode=customer-cards`                                    |
| `/dt-handoff-problem-space`        | `/design-thinking mode=rpi-handoff` for Problem Space handoff             |
| `/dt-handoff-solution-space`       | `/design-thinking mode=rpi-handoff` for Solution Space handoff            |
| `/dt-handoff-implementation-space` | `/design-thinking mode=rpi-handoff` for Implementation Space handoff      |

### Development workflow

| Retired command            | Replacement                                                                                                                            |
|----------------------------|----------------------------------------------------------------------------------------------------------------------------------------|
| `/pr-review`               | `/code-review` (reviews a named PR, open branch PR, branch diff, commit, or local changes with optional `hve-core-code-review` canvas) |
| `/git-commit-message`      | `/git-workflow mode=commit` asking for a message only without committing                                                               |
| `/vally-test-write`        | `/hve-builder mode=conformance-tests` with `targets=<path>` (in-repo evals follow current `hve-builder` guidance)                      |
| `/evals-import`            | `/hve-builder mode=conformance-tests` for corpus import (in-repo evals follow current `hve-builder` guidance)                          |
| `/vally-tests`             | `/hve-builder mode=conformance-tests` (in-repo evals follow current `hve-builder` guidance)                                            |
| `/pull-request`            | `/git-workflow mode=pr-github`                                                                                                         |
| `/ado-create-pull-request` | `/git-workflow mode=pr-ado`                                                                                                            |
| `/ado-pull-request`        | `/git-workflow mode=pr-ado`                                                                                                            |
| `/ado-get-build-info`      | `/git-workflow mode=build-ado`                                                                                                         |
| `/ado-build-info`          | `/git-workflow mode=build-ado`                                                                                                         |

## Historical Catalog Support

Previously issued `plugins-v` and `hve-core-v` catalogs and tags are immutable
historical records. They are not future publication targets or active
migration commands.

## Verify the Result

Confirm the plugin's skills, instructions, and guard-isolated subagents are available in the host (`copilot skill list` in Copilot CLI, or `/` in Copilot Chat in VS Code). For a repository copy, verify that `.hve-tracking.json` records the profile and components you expect. Review the [HVE Core identity and channels](packages) and [installation guide](install) for the current distribution contract.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
