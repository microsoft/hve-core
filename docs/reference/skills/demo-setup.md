---
title: demo-setup
description: Repeatable HVE Core demo setup that simulates DT Coach sessions with a customer persona and scaffolds a hi-fi prototype - Brought to you by microsoft/hve-core
sidebar_position: 10
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - demo-setup
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                     |
|-------------|-------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                     |
| Source      | `plugins/experimentation/skills/demo-setup`                                               |
| Invocation  | Invoked directly as `/demo-setup`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                        |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Repeatable HVE Core demo setup that simulates DT Coach sessions with a customer persona and scaffolds a hi-fi prototype - Brought to you by microsoft/hve-core
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/demo-setup` (from the opt-in `hve-experimentation` plugin) when preparing a repeatable Design Thinking showcase or synthetic workshop demonstration with simulated persona sessions and a scaffolded hi-fi prototype. Do not use it for real customer Design Thinking facilitation; use Design Thinking coaching workflows instead.

## Example usage

Install `hve-experimentation@hve-core` and invoke `/demo-setup` to generate a repeatable synthetic Design Thinking walkthrough and prototype scaffold in a demo workspace:

```text
/demo-setup scaffold a manufacturing customer demo through Methods 1 to 6
```
