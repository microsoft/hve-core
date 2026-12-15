---
title: presentation-media-production
description: "Build standalone reveal.js HTML slide decks, capture VS Code or Playwright clips, synthesize Azure Speech voice-overs, assemble MP4 demo videos, convert GIFs, and produce L100-L400 demo material. Invoke only when the user clearly asks to create or render slides, screen captures, voice-overs, videos, GIFs, or demo decks; do not load for text docs."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - media
  - presentation-media-production
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                           |
|-------------|-------------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                           |
| Source      | `.github/plugins/planning/skills/media/presentation-media-production`                           |
| Invocation  | Invoked directly as `/presentation-media-production`, or loaded on demand by referencing agents |
| Interactive | No                                                                                              |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Build standalone reveal.js HTML slide decks, capture VS Code or Playwright clips, synthesize Azure Speech voice-overs, assemble MP4 demo videos, convert GIFs, and produce L100-L400 demo material. Invoke only when the user clearly asks to create or render slides, screen captures, voice-overs, videos, GIFs, or demo decks; do not load for text docs.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/presentation-media-production` to build standalone HTML slide decks (`mode=slides`), capture VS Code screenshots or Playwright clips (`mode=capture`), synthesize Azure AI Speech voice-overs (`mode=voiceover`), assemble narrated MP4 demo videos (`mode=video`), convert videos to optimized GIFs (`mode=gif`), or orchestrate levelled L100–L400 demo material (`mode=demo-material`).

Browser capture, paid speech synthesis, and external file writes require explicit confirmation before running.

## Example usage

Invoke `/presentation-media-production` with a mode and target options, for example building a standalone HTML slide deck:

```text
/presentation-media-production mode=slides create an L200 architecture overview deck from docs/architecture/README.md
```
