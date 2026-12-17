# Planning, Architecture, Design, Data, and Presentation Media

The `hve-planning` plugin covers discovery, architecture, user experience, data engineering, data science, AI evaluation, engagement reporting, and media production. Use `/requirements` for outcome hypotheses, BRDs, PRDs, risk registers, and proposal responses, `/architecture` for ADRs, diagrams, ISA-95 networks, SLOs, and Well-Architected reviews, and `/design-thinking` and `/ux-design` for customer discovery and UX artifacts.

## Install

Register `microsoft/hve-core` (on `main` for the current flat catalog, or inspect a `#ref` catalog before installing focused plugins by name), then install `hve-planning`:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-planning@hve-core
```

In GitHub Copilot App (**Customize**) or VS Code (**Chat: Open Customizations**), add `microsoft/hve-core` and choose `hve-planning`. See [Copilot Plugin](../getting-started/methods/cli-plugins) for branch and tag refs in Copilot CLI and source switching.

Do not combine `hve-planning` with [All (`hve-core`)](hve-core), because All already includes every component in `hve-planning`.

## Compose with Other Focused Plugins

Pair `hve-planning` with [`hve-base`](hve-base) to move requirements and architecture artifacts into `/rpi`, or with [`hve-delivery`](hve-delivery) to decompose PRDs into tracker items via `/backlog`. Add [`hve-trust-and-safety`](hve-trust-and-safety) to feed BRDs and PRDs into security, privacy, Responsible AI, and accessibility planning. Opt-in [`hve-experimentation`](hve-experimentation) can accompany either focused setups or All. No companion install is required.

## Included Components

| Kind                           | Entries                                                                                                                                                                                                    |
|--------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Requirements and design skills | [Requirements](../reference/skills/requirements), [Architecture](../reference/skills/architecture), [Design Thinking](../reference/skills/design-thinking), and [UX Design](../reference/skills/ux-design) |
| Data and AI skills             | [Data Engineering](../reference/skills/data-engineering), [Data Science](../reference/skills/data-science), and [AI Evaluation](../reference/skills/ai-evaluation)                                         |
| Reporting and media skills     | [Engagement Reporting](../reference/skills/engagement-reporting) and [Presentation Media Production](../reference/skills/presentation-media-production)                                                    |
| Instructions                   | `telemetry-overlay`                                                                                                                                                                                        |
| Delegated subagent             | `outlook-drafter` (creates an approved HTML Outlook draft when dispatched by `/engagement-reporting`)                                                                                                      |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
