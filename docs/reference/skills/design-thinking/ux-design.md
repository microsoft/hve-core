---
title: ux-design
description: "Coach UX practitioners through focused moments (problem framing, design critique, stakeholder advocacy) and produce evidence-labelled UX assets (user needs, journeys, surface structure/wireframes, concept-stage inclusion, engineering handoff) with optional Figma or Mural destination mapping. Operates independently of the Design Thinking 9-method progression."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - design-thinking
  - ux-design
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                       |
|-------------|-----------------------------------------------------------------------------|
| Kind        | skill                                                                       |
| Source      | `.github/plugins/planning/skills/design-thinking/ux-design`                 |
| Invocation  | Invoked directly as `/ux-design`, or loaded on demand by referencing agents |
| Interactive | No                                                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Coach UX practitioners through focused moments (problem framing, design critique, stakeholder advocacy) and produce evidence-labelled UX assets (user needs, journeys, surface structure/wireframes, concept-stage inclusion, engineering handoff) with optional Figma or Mural destination mapping. Operates independently of the Design Thinking 9-method progression.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/ux-design` (or let an agent load it on demand) for focused UX coaching moments (`mode=coach` with `moment=problem-framing`, `critique`, or `stakeholder-advocacy`) or to produce evidence-labelled UX artifacts (`mode=artifact` with `op=frame-needs`, `map-journey`, `sketch-structure`, `decide-inclusion`, or `prepare-handoff`). It operates independently of the 9-method [`design-thinking`](./) progression.

## Example usage

Invoke `/ux-design` with a mode, operation or moment, and project slug to produce a UX artifact or run a coaching session:

```text
/ux-design mode=artifact op=map-journey project=checkout-redesign subject=guest-checkout map pain points and evidence
```
