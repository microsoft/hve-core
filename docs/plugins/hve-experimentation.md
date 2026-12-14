---
title: Experimental skills (opt-in)
description: Install opt-in experimental skills for Caveman prose mode, Copilot OpenTelemetry metrics, synthetic Design Thinking demo setup, and Mural board integration.
sidebar_position: 8
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - Copilot plugin
  - hve-experimentation
  - experimental
  - opt-in
  - caveman
  - copilot-otel-metrics
  - demo-setup
  - mural
---

The `hve-experimentation` plugin packages experimental skills that are **strictly opt-in** and excluded from the default [`hve-core`](hve-core) ("All") bundle and the VS Code extension. Every skill in this plugin requires explicit user invocation (`disable-model-invocation: true`) so none activate automatically.

## Install

Register the `microsoft/hve-core` marketplace once, then run:

```bash
copilot plugin install hve-experimentation@hve-core
```

In VS Code, choose `hve-experimentation` in the same marketplace. Because this plugin is opt-in, installing `hve-core` does not include it. Install `hve-experimentation` alongside either All (`hve-core`) or core focused plugins when you want these skills.

## Included Skills

| Skill                  | Purpose                                                                                               | Reference                                                                     |
|------------------------|-------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------|
| `caveman`              | Ultra-compressed prose mode that reduces output token count while preserving technical accuracy       | [Caveman](../reference/skills/experimental/caveman)                           |
| `copilot-otel-metrics` | Configure GitHub Copilot OpenTelemetry export, local Grafana stack, or Azure collector and dashboards | [Copilot OTEL Metrics](../reference/skills/experimental/copilot-otel-metrics) |
| `demo-setup`           | Simulate Design Thinking Coach sessions with a customer persona and scaffold a hi-fi prototype        | [Demo Setup](../reference/skills/experimental/demo-setup)                     |
| `mural`                | Read and write Mural workspaces, rooms, murals, and widgets via the Mural REST API CLI                | [Mural](../reference/skills/experimental/mural)                               |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
