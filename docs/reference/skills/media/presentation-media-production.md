---
title: presentation-media-production
description: "Create, update, review, and render standalone HTML slide decks; capture VS Code screenshots and offline browser animation clips via Playwright; synthesize Azure AI Speech TTS voice-overs; assemble narrated MP4 demo videos; convert videos to palette-optimized GIFs; and orchestrate levelled L100-L400 demo material."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - media
  - presentation-media-production
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                                        |
|-------------|--------------------------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                                        |
| Source      | `.github/plugins/planning/skills/media/presentation-media-production`                                        |
| Invocation  | Invoked directly as `/presentation-media-production`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                                           |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Create, update, review, and render standalone HTML slide decks; capture VS Code screenshots and offline browser animation clips via Playwright; synthesize Azure AI Speech TTS voice-overs; assemble narrated MP4 demo videos; convert videos to palette-optimized GIFs; and orchestrate levelled L100-L400 demo material.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/presentation-media-production` to build standalone HTML slide decks (`mode=slides`), capture VS Code screenshots or Playwright clips (`mode=capture`), synthesize Azure AI Speech voice-overs (`mode=voiceover`), assemble narrated MP4 demo videos (`mode=video`), convert videos to optimized GIFs (`mode=gif`), or orchestrate levelled L100–L400 demo material (`mode=demo-material`).

Because model invocation is disabled, invoke `/presentation-media-production` explicitly so media rendering and paid speech synthesis run only on request.

## Example usage

Invoke `/presentation-media-production` with a mode and target options, for example building a standalone HTML slide deck:

```text
/presentation-media-production mode=slides create an L200 architecture overview deck from docs/architecture/README.md
```
