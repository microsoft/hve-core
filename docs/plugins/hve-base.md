# Base Workflow, Builder, Setup, Code Review, and Canvases

The `hve-base` plugin delivers core planning, review, authoring, and setup workflows along with interactive canvases. Use `/rpi` for a single phase (research, plan, challenge, critique, implement, review, refine, or walkthrough) or a full resumable RPI lifecycle, `/code-review` to review a captured change, `/hve-builder` to author, review, or test an artifact, `/hve-setup` to install or configure HVE Core, and `/rpi-tracking-audit` to check where RPI work stands without changing a tracking file.

## Install

Register `microsoft/hve-core` (on `main` for the current flat catalog, or inspect a `#ref` catalog before installing focused plugins by name), then install `hve-base`:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-base@hve-core
```

In GitHub Copilot App (**Customize**) or VS Code (**Chat: Open Customizations**), add `microsoft/hve-core` and choose `hve-base`. See [Copilot Plugin](../getting-started/methods/cli-plugins) for branch and tag refs in Copilot CLI and source switching.

Do not combine `hve-base` with [All (`hve-core`)](hve-core), because All already includes every component in `hve-base`.

## Compose with Other Focused Plugins

| Companion plugin                               | Why pair it with `hve-base`                                                                                  |
|------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| [`hve-delivery`](hve-delivery)                 | Add `/git-workflow`, `/backlog`, `/documentation`, and `/investigation` for end-to-end delivery              |
| [`hve-planning`](hve-planning)                 | Add `/requirements`, `/architecture`, `/design-thinking`, `/ux-design`, data, reporting, and media workflows |
| [`hve-trust-and-safety`](hve-trust-and-safety) | Add `/security`, `/supply-chain`, `/privacy`, `/responsible-ai`, and `/accessibility` checks                 |
| [`hve-experimentation`](hve-experimentation)   | Add opt-in experimental skills alongside either `hve-base` or All                                            |

No companion plugin is required to use `hve-base`.

## Included Components

* Skills: [RPI](../reference/skills/rpi), [Code Review](../reference/skills/code-review), [HVE Builder](../reference/skills/hve-builder), [HVE Setup](../reference/skills/hve-setup), and [RPI Tracking Audit](../reference/skills/rpi-tracking-audit)
* Instructions: `copilot-tracking`, `copilot-tracking-location`, and `hve-builder`
* Canvases: RPI Workflow (`hve-core-rpi-workflow`), Code Review (`hve-core-code-review`), and Session Log (`hve-core-session-log`)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
