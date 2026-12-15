---
title: Requirements, architecture, design thinking, data, reporting, and presentation media
description: Author requirements, ADRs, architecture reviews, UX and Design Thinking workstreams, data catalogs and DataOps, data science and AI evaluation, engagement reports, and presentation media with hve-planning.
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-13
ms.topic: how-to
keywords:
  - Copilot plugin
  - hve-planning
  - requirements
  - architecture
  - design-thinking
  - data-engineering
  - data-science
  - ai-evaluation
  - engagement-reporting
  - presentation-media-production
---

Use `/requirements` to author and review outcome hypotheses, BRDs, PRDs, and proposal responses, and `/architecture` for ADRs, architecture and C4 diagrams, ISA-95 network planning, performance SLOs, and architecture reviews. Use `/design-thinking` for coaching, curriculum modules, Figma export, customer cards, and UX artifacts.

Use `/data-engineering` for `DS_CATALOG_V1` data catalogs, DataOps tiers and pipeline invariants, DS/MLOps tests, drift observability, and preflight-gated synthetic data generation.
Use `/data-science` for feasibility studies, EDA notebooks and dashboards, ML experimentation, problem-class framing, and Minimum Viable Experiments, and `/ai-evaluation` to design and validate AI-system evaluation datasets.
Use `/engagement-reporting` for source-grounded engagement reports with optional Outlook drafts, and `/presentation-media-production` for standalone HTML slide decks, Playwright capture, Azure AI Speech voice-overs, FFmpeg video assembly, GIF conversion, and levelled demo material.

## Install

Register the `microsoft/hve-core` marketplace once, then run:

```bash
copilot plugin install hve-planning@hve-core
```

In VS Code, choose `hve-planning` in the same marketplace. Pair with [`hve-base`](hve-base) for RPI workflows and code review or [`hve-delivery`](hve-delivery) for Git workflows, backlogs, and documentation if useful; no companion install is required. If you already use [All](hve-core), it contains this topic.

See [Requirements](../reference/skills/planning/requirements), [Architecture](../reference/skills/planning/architecture), [Design Thinking](../reference/skills/design-thinking/), [UX Design](../reference/skills/design-thinking/ux-design), [Data Engineering](../reference/skills/data/data-engineering), [Data Science](../reference/skills/data/data-science), [AI Evaluation](../reference/skills/data/ai-evaluation), [Engagement Reporting](../reference/skills/reporting/engagement-reporting), or
[Presentation Media Production](../reference/skills/media/presentation-media-production) for an entry point.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
