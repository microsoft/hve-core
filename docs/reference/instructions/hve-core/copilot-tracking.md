---
title: Hve Core/Copilot Tracking
description: "Shared .copilot-tracking conventions for RPI, HVE Builder, proposal response, and compatibility workflow evidence"
sidebar_position: 2
author: Microsoft
ms.date: 2026-11-24
ms.topic: reference
keywords:
  - instruction
  - hve-core
  - hve-core/copilot-tracking
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                                                                                                                                                                                                                                                                                            |
|-------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                                                                                                                                                                                                                                                                                      |
| Source      | `.github/plugins/base/instructions/hve-core/copilot-tracking.instructions.md`                                                                                                                                                                                                                                                                                    |
| Invocation  | Applied automatically to `.copilot-tracking/research/**, .copilot-tracking/plans/**, .copilot-tracking/changes/**, .copilot-tracking/reviews/**, .copilot-tracking/rpi-sessions/**, .copilot-tracking/challenges/**, .copilot-tracking/prompts/**, .copilot-tracking/walkthroughs/**, .copilot-tracking/hve-builder/**, .copilot-tracking/proposal-responses/**` |
| Interactive | No                                                                                                                                                                                                                                                                                                                                                               |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Shared .copilot-tracking conventions for RPI, HVE Builder, proposal response, and compatibility workflow evidence
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply these conventions when RPI, HVE Builder, or compatibility workflows
persist intermediate evidence under the listed `.copilot-tracking/` roots.
Use the canonical dated paths and stable task identity there, but keep tracking
references out of production code, documentation strings, and commit messages.

## Example usage

When creating an RPI plan and changes log for a feature task:

```text
Write the implementation plan and changes record for the report-export task under .copilot-tracking/.
```

With `copilot-tracking.instructions.md` applied, Copilot writes `.copilot-tracking/plans/2026-12-10/report-export-plan.md` and `.copilot-tracking/changes/2026-12-10/report-export-changes.md` with `<!-- markdownlint-disable-file -->`, stable `Pxx`/`Pxx-Txx` markers, relative Markdown links to workspace files, and no `.copilot-tracking/` references leaked into production source or commit messages.
