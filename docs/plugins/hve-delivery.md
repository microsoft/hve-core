# Git Workflows, Multi-Platform Backlogs, Documentation, and Investigation

The `hve-delivery` plugin covers repository operations, tracker backlogs, documentation quality, and incident investigation.

Use `/git-workflow` for Git setup, Conventional Commits, merges and rebases, GitHub and Azure DevOps pull requests, Azure Pipelines inspection, GitLab merge requests and pipelines, and PR XML references. Use `/backlog` across Azure DevOps, GitHub, and Jira, `/documentation` for documentation audits and authoring, and `/investigation` for incident triage and falsifiable root cause analysis.

## Install

Register `microsoft/hve-core` (on `main` for the current flat catalog, or inspect a `#ref` catalog before installing focused plugins by name), then install `hve-delivery`:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-delivery@hve-core
```

In GitHub Copilot App (**Customize**) or VS Code (**Chat: Open Customizations**), add `microsoft/hve-core` and choose `hve-delivery`. See [Copilot Plugin](../getting-started/methods/cli-plugins) for branch and tag refs in Copilot CLI and source switching.

Do not combine `hve-delivery` with [All (`hve-core`)](hve-core), because All already includes every component in `hve-delivery`.

## Compose with Other Focused Plugins

Pair `hve-delivery` with [`hve-base`](hve-base) when you want `/rpi` planning and `/code-review` alongside `/git-workflow` and `/backlog`. Add [`hve-planning`](hve-planning) for upstream requirements and architecture or [`hve-trust-and-safety`](hve-trust-and-safety) for security and accessibility gates. You can add opt-in [`hve-experimentation`](hve-experimentation) to either focused setups or All. No companion install is required.

## Included Components

| Kind               | Entries                                                                                                                                                                                              |
|--------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skills             | [Git Workflow](../reference/skills/git-workflow), [Backlog](../reference/skills/backlog), [Documentation](../reference/skills/documentation), and [Investigation](../reference/skills/investigation) |
| Instructions       | `backlog-guardrails`, `markdown`, and `writing-style`                                                                                                                                                |
| Delegated subagent | `evidence-collector` (read-only log and telemetry collector dispatched by `/investigation`)                                                                                                          |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
