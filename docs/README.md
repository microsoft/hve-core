# HVE Core Documentation

Hypervelocity Engineering (HVE) Core gives GitHub Copilot a structured way to apply your team's engineering standards to a change. Ask for a plan, settle open decisions before editing files, and review the finished result against what you approved.

## Install and Choose a Source

Start with the plugin (`hve-core` for All, or [focused plugins](plugins/hve-core#choose-a-plugin)) in Copilot CLI, GitHub Copilot App, or VS Code. Use `main` to follow the current examples while release branches carry older catalogs, or install the VS Code extension when you need a published VSIX with release attestations.

| Goal                             | Where to start                                                                 | What it covers                                                                                               |
|----------------------------------|--------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| Pick an install route            | [Installing HVE Core](getting-started/install)                                 | Plugin setup for Copilot CLI, Copilot App, and VS Code, extension, repository defaults, and copies           |
| Compare setup methods            | [Compare Setup Methods](getting-started/methods/#compare-setup-methods)        | Side-by-side matrix for plugins, extensions, repository copies, clones, and live local marketplaces          |
| Understand branches and channels | [HVE Core Identity and Channels](getting-started/packages)                     | CLI `#ref` sources, Stable and PreRelease VSIX channels, and release attestation boundaries                  |
| Choose focused plugins           | [Plugin Selection](plugins/hve-core#choose-a-plugin)                           | Combine `hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, and opt-in `hve-experimentation` |
| Replace retired names            | [Package Migration](getting-started/package-migration#retired-prompt-commands) | Map retired prompt commands, agents, extensions, and plugin names to consolidated skills                     |

## Plan and Take a Change Through Review

The `/rpi` skill coordinates Plan, Implement, Review, and Follow-up in a resumable session (`phase=full`) or runs a single phase on demand (`phase=plan`, `phase=research`, `phase=implement`, `phase=review`, `phase=refine`, `phase=critique`, `phase=challenge`, or `phase=walkthrough`).

| Task                             | Guide                                                      | What you get                                                                              |
|----------------------------------|------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| Verify your client setup         | [Getting Started](getting-started/#first-interaction)      | Confirm `/rpi` responds and understand `.copilot-tracking/` artifacts                     |
| Walk through a planning decision | [Your First Full Workflow](getting-started/first-workflow) | Run the README policy decision through Plan, Implement, Review, and Follow-up             |
| Investigate an unknown first     | [Optional Research](getting-started/first-research)        | Gather codebase evidence with `/rpi phase=research` before planning                       |
| Learn the methodology            | [RPI Workflow](rpi/)                                       | Phase responsibilities, context management, and durable handoffs                          |
| Steer decisions visually         | [RPI Workflow Canvas](rpi/rpi-workflow-canvas)             | Review findings, answer open questions, and approve scope beside chat                     |
| Review an existing diff or PR    | [Code Review Skill](reference/skills/code-review)          | Independent functional review with optional specialist vectors and the Code Review canvas |

## Run Domain Workflows

Domain skills apply standards across delivery, planning, architecture, data, design, and trust and safety. Each workflow starts from a slash command in chat rather than a separate agent picker entry.

| Area                             | Guide                                                                  | Skills included                                                                                            |
|----------------------------------|------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------|
| Workflows overview               | [Workflows](agents/)                                                   | Delivery, planning, security, supply chain, privacy, Responsible AI, accessibility, and code review guides |
| Role guides and lifecycle        | [HVE Guide](hve-guide/)                                                | Role-based onboarding milestones and project lifecycle routes                                              |
| Design Thinking                  | [Design Thinking](design-thinking/)                                    | Coaching, curriculum modules, Figma export, customer cards, and RPI handoffs through `/design-thinking`    |
| Accessibility and trust handoffs | [Cross-Planner Integration](getting-started/cross-planner-integration) | Share evidence across `/security`, `/responsible-ai`, `/accessibility`, and `/supply-chain`                |
| Optional MCP servers             | [MCP Configuration](getting-started/mcp-configuration)                 | Connect Azure DevOps, Microsoft Learn, Context7, Figma, and WorkIQ via `.mcp.json`                         |

## Customize and Adopt for a Team

Adopt HVE Core across a team through shared repository defaults, repository-owned copies, or custom skills built to match local conventions.

| Task                        | Guide                                             | Purpose                                                                                     |
|-----------------------------|---------------------------------------------------|---------------------------------------------------------------------------------------------|
| Roll out to a team          | [Team Adoption](customization/team-adoption)      | Commit `.github/copilot/settings.json` defaults, align governance, and onboard contributors |
| Adapt or fork HVE Core      | [Customization Guide](customization/)             | Progress from path-scoped instructions to owned copies and organization forks               |
| Validate or copy an install | [HVE Setup Skill](reference/skills/hve-setup)     | Inspect an installation, write `.mcp.json`, or copy components into `.github/`              |
| Author or review skills     | [HVE Builder Skill](reference/skills/hve-builder) | Create, refactor, review, and validate skills, instructions, and guard-isolated subagents   |

## Reference Skills, Instructions, and Subagents

Use the generated reference catalog to look up exact parameters, activation rules, and package membership.

| Catalog                  | Entry point                                       | Contents                                                                                  |
|--------------------------|---------------------------------------------------|-------------------------------------------------------------------------------------------|
| Skills                   | [Skills Reference](reference/skills/)             | User-invocable slash commands, modes, parameters, and workflow capabilities               |
| Instructions             | [Instructions Reference](reference/instructions/) | Path-scoped coding, documentation, tracking, and governance rules                         |
| Guard-isolated subagents | [Subagents Reference](reference/agents/)          | Delegated specialists invoked by owning skills when tool or context isolation is required |
| Plugin packages          | [Plugins](plugins/hve-core)                       | Exact install names, canvases, and composition guidance for All and focused plugins       |

## Contribute and Architecture

Maintain repository artifacts, test local plugin changes live across hosts, and inspect build and verification pipelines.

| Topic                        | Guide                                                                                        | Scope                                                                            |
|------------------------------|----------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------|
| Contribute artifacts         | [Contributing Guide](contributing/)                                                          | Authoring rules, validation gates, and pull request requirements                 |
| Test local plugin edits live | [Live Directory Marketplace](getting-started/methods/cli-plugins#live-directory-marketplace) | Run `/setup-local-dev` or `npm run plugin:local:*` without copying files         |
| System architecture          | [Architecture](architecture/)                                                                | Plugin manifests, artifact types, extension packaging, and CI workflows          |
| Security and verification    | [Security Documentation](security/)                                                          | SBOM and provenance verification, threat modeling, pinning, and release evidence |
| Document templates           | [Templates](templates/)                                                                      | Starting structures for ADRs, BRDs, PRDs, code reviews, and security models      |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
