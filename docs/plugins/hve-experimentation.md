# Experimental Skills (Opt-In)

The `hve-experimentation` plugin packages experimental skills that are strictly opt-in and excluded from the default [`hve-core`](hve-core) ("All") bundle and the VS Code extension. Every skill in this plugin sets `disable-model-invocation: true`, so none activate automatically and each requires explicit `/slash` invocation.

## Install

Register `microsoft/hve-core` (on `main` for the current flat catalog, or inspect a `#ref` catalog before installing focused plugins by name), then install `hve-experimentation`:

```bash
copilot plugin marketplace add microsoft/hve-core
copilot plugin install hve-experimentation@hve-core
```

In GitHub Copilot App (**Customize**) or VS Code (**Chat: Open Customizations**), add `microsoft/hve-core` and choose `hve-experimentation`. See [Copilot Plugin](../getting-started/methods/cli-plugins) for branch and tag refs in Copilot CLI and source switching.

Because this plugin is opt-in, installing `hve-core` does not include it. Install `hve-experimentation` alongside either All (`hve-core`) or core focused plugins when you want these skills.

## Included Skills

| Skill                  | Purpose                                                                                               | Reference                                                        |
|------------------------|-------------------------------------------------------------------------------------------------------|------------------------------------------------------------------|
| `caveman`              | Ultra-compressed prose mode that reduces output token count while preserving technical accuracy       | [Caveman](../reference/skills/caveman)                           |
| `copilot-otel-metrics` | Configure GitHub Copilot OpenTelemetry export, local Grafana stack, or Azure collector and dashboards | [Copilot OTEL Metrics](../reference/skills/copilot-otel-metrics) |
| `demo-setup`           | Simulate Design Thinking Coach sessions with a customer persona and scaffold a hi-fi prototype        | [Demo Setup](../reference/skills/demo-setup)                     |
| `mural`                | Read and write Mural workspaces, rooms, murals, and widgets via the Mural REST API CLI                | [Mural](../reference/skills/mural)                               |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
