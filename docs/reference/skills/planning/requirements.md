---
title: requirements
description: "Author and govern outcome hypotheses, meeting transcript extractions, Business Requirements Documents (BRDs), Product Requirements Documents (PRDs), traceable proposal/RFI/RFP responses, and qualitative risk registers. Use for requirements engineering, business analysis, product discovery, proposal evidence, or project risk planning."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - planning
  - requirements
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/planning/skills/planning/requirements`                        |
| Invocation  | Invoked directly as `/requirements`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Author and govern outcome hypotheses, meeting transcript extractions, Business Requirements Documents (BRDs), Product Requirements Documents (PRDs), traceable proposal/RFI/RFP responses, and qualitative risk registers. Use for requirements engineering, business analysis, product discovery, proposal evidence, or project risk planning.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/requirements` (or let an agent load it on demand) to author outcome hypotheses (`mode=hypothesis`), extract WorkIQ meeting transcripts (`mode=meeting-intake`), write Business Requirements Documents (`mode=brd`) or Product Requirements Documents (`mode=prd`), build traceable RFI/RFP proposal responses (`mode=proposal`), or maintain qualitative risk registers (`mode=risk-register`). For architecture decisions and system diagrams, use [`architecture`](architecture).

## Example usage

Invoke `/requirements` with a mode and context to draft a PRD or extract requirements from meeting notes:

```text
/requirements mode=prd context=self-service-onboarding define scope, user stories, and acceptance criteria
```
