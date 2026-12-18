# Team Adoption and Governance

Roll out HVE Core across a repository or engineering organization using shared plugin defaults, owned repository copies, or a managed fork, with clear ownership and review standards.

## Recommended Starting Point

Start with a shared plugin default in `.github/copilot/settings.json`. Commit the file to your repository so Copilot offers the same plugins to everyone who opens it. Choose either All (`hve-core`) or a set of focused plugins (`hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`), never both at once. Opt-in `hve-experimentation` can accompany either choice.

All (`hve-core`) repository default:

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

Focused plugin repository default (for example, RPI plus delivery workflows):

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
    "hve-base@hve-core": true,
    "hve-delivery@hve-core": true
  }
}
```

Each developer can still disable an offered plugin from the Plugins view. [Offer the Plugin to Your Team](../getting-started/install#offer-the-plugin-to-your-team) explains how settings resolve, and [Install the Plugin](../getting-started/install#install-the-plugin) covers direct installation in Copilot App, Copilot CLI, and VS Code.

When your repository should own and edit its HVE Core files directly, run `/hve-setup` to [copy HVE Core into your repository](../getting-started/install#copy-hve-core-into-your-repository). The setup skill copies agents, instructions, and complete skill directories into `.github/` and records installed components in `.hve-tracking.json`. Teams that need a custom distribution channel or structural changes can [work from a clone](../getting-started/install#work-from-a-clone) or [fork HVE Core](forking).

The [VS Code extension](../getting-started/install#use-the-vs-code-extension) installs HVE Core from the Visual Studio Marketplace, though it omits canvases and `hve-experimentation` and its instructions may not reach Copilot sessions. Settle on one delivery route across the team. Copilot loads copies that arrive through separate routes side by side, which duplicates skills and makes slash-command names ambiguous.

## Source Refs and Release Evidence

In Copilot CLI (`1.0.124-3` and later), teams can point a marketplace registration at `main`, `release/stable`, `release/prerelease`, or a published tag with `owner/repo#ref` (for example, `copilot plugin marketplace add microsoft/hve-core#release/stable`). Verify the target ref's `.github/plugin/marketplace.json` before switching, because older release branches and tags may still carry earlier plugin names until promotion.

A plugin loaded from any branch or tag carries no published VSIX attestations. Organizations that require verifiable SLSA provenance, SPDX SBOM attestations, and Stable OpenVEX evidence should review [SBOM Verification](../security/sbom-verification) and [VEX Verification](../security/vex-verification) alongside the VS Code extension route.

## Adoption Strategy

Adopt customizations incrementally so the team validates each layer before expanding scope.

### Phase 1: Team Defaults and Instructions

Commit `.github/copilot/settings.json` for your chosen HVE Core plugins, then add repository instructions under `.github/copilot-instructions.md` and `.github/instructions/`. Give each `.instructions.md` file an explicit `applyTo` pattern so guidance loads only on matching files rather than every session.

### Phase 2: Reusable Slash Commands and Custom Skills

Add team-specific workflows as skills under `.github/skills/<skill-name>/SKILL.md` using `/hve-builder`. Because the Copilot harness does not load `.prompt.md` files, reusable slash commands are authored as user-invocable skills. See [Reusable Slash Commands](skills#reusable-slash-commands).

### Phase 3: Guard-Isolated Subagents or Owned Copies

Introduce custom `.agent.md` files under `.github/agents/` only when a task requires strict tool allowlists, distinct personas, or isolated context. If your organization needs to modify upstream HVE Core assets directly, either adopt an owned repository copy with `/hve-setup` or maintain a [fork](forking).

### Measuring Adoption Progress

Track adoption with observable signals:

* Frequency of `/rpi`, `/code-review`, and custom team skill invocations
* Pull request review consistency against repository instructions
* Reduction in recurring review defects targeted by team instructions
* Onboarding time for new team members completing their first planned change

## Naming and Directory Conventions

Consistent naming keeps repository customizations discoverable across Copilot CLI, Copilot App, and VS Code.

| Artifact Type               | Consumer Repository Path                       | HVE Core Upstream Path                                |
|-----------------------------|------------------------------------------------|-------------------------------------------------------|
| Repository baseline         | `.github/copilot-instructions.md`              | `.github/copilot-instructions.md`                     |
| Path-scoped instructions    | `.github/instructions/{topic}.instructions.md` | `plugins/<pkg>/instructions/{topic}.instructions.md`  |
| Custom skills               | `.github/skills/{skill-name}/SKILL.md`         | `plugins/<pkg>/skills/{skill-name}/SKILL.md`          |
| Guard-isolated agents       | `.github/agents/{workflow}.agent.md`           | `plugins/<pkg>/agents/{workflow}.agent.md`            |
| Repo-maintainer-only assets | `.github/{agents,instructions,skills}/`        | `.github/{agents,instructions,skills}/` (not shipped) |

Use lowercase kebab-case for all filenames and skill folder names. In consumer repositories, Copilot discovers `.github/agents/`, `.github/instructions/`, and `.github/skills/` at any folder depth without extra workspace settings.

## Governance Model

### Ownership

Assign clear ownership for each customization surface:

* A designated team or maintainer owns `.github/copilot/settings.json` and plugin source selection
* Domain owners maintain scoped `.instructions.md` files and team skills in their area
* Cross-cutting changes to `.github/copilot-instructions.md` receive broader engineering review

### Review and Approval

Treat Copilot customization files with the same rigor as production code:

* Require pull request review for changes to instructions, skills, agents, and `.github/copilot/settings.json`
* Use `CODEOWNERS` to route customization changes to domain owners
* Run `/hve-builder mode=review` on new or modified artifacts before merging
* In forks or HVE Core clones, run `npm run plugin:sync`, `npm run plugin:validate`, and `npm run validate:local` before merging

### Handling Conflicting Instructions

Instruction sources are additive rather than ranked. When overlapping `applyTo` patterns produce conflicting rules, resolve the conflict at the source by narrowing `applyTo` globs or removing duplicate rules through a pull request.

## Onboarding New Team Members

### Step-by-Step Onboarding

1. Confirm that `.github/copilot/settings.json` offers the team's plugins, or direct new members to [Installing HVE Core](../getting-started/install).
2. Walk through a planned change with `/rpi phase=plan` so new members see how planning decisions work before implementation.
3. Review an existing `.instructions.md` file together and inspect Copilot's References list to confirm it activates on matching files.
4. Introduce the team's custom skills and explain when to invoke each slash command.
5. Share naming conventions, `CODEOWNERS` routing, and `/hve-builder` review expectations.

### First Customization Walkthrough

Have new team members author a small scoped instruction file as an onboarding exercise:

1. Draft `.github/instructions/team-style.instructions.md` with `description` and a narrow `applyTo` glob.
2. Run `/hve-builder mode=create` pointing at that file and naming an existing repository instruction as a reference.
3. Inspect the HVE Builder review verdict and validation output.
4. In VS Code, run **Developer: Reload Window**, open a new chat session, and edit a matching file to verify the instruction applies.
5. Submit the change through the team's pull request workflow.

> [!TIP]
> Pair new team members with an experienced reviewer for their first customization. Walking through `/hve-builder` output builds intuition for scope, activation triggers, and conflict avoidance.

## Change Management

### Introducing New Artifacts

Follow a repeatable change flow when adding team instructions, skills, or agents:

1. Create a feature branch and draft the artifact with minimal frontmatter.
2. Run `/hve-builder mode=create` or `mode=improve` with relevant existing files as known references.
3. Address required review findings and run repository validation checks.
4. In a fork or HVE Core repository, run `npm run plugin:sync`, `npm run plugin:validate`, and `npm run docs:generate:check` when distributed membership changes.
5. Open a pull request explaining the workflow gap addressed and how teammates invoke or verify the artifact.

### Deprecation Workflow

When retiring a custom skill, agent, or instruction:

1. Update the artifact with a deprecation notice pointing to its replacement using `/hve-builder mode=improve`.
2. Announce the replacement and transition timeline to the team.
3. Remove the retired artifact from active paths once adoption shifts. In a fork or HVE Core repository, run `npm run plugin:sync` and `npm run plugin:validate` to update manifests cleanly.

## Feedback and Maintenance

Keep customization sets lean so context stays focused:

* Include Copilot customization quality in sprint retrospectives
* Maintain a shared issue template or channel for reporting missing or conflicting guidance
* Audit custom skills and instructions quarterly to consolidate overlapping rules with `/hve-builder mode=refactor` and retire unused files

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
