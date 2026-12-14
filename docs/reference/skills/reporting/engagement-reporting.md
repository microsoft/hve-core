---
title: engagement-reporting
description: "Draft source-grounded internal or external weekly engagement status reports with WorkIQ/board research, review, Council validation, and Outlook draft creation. Invoke only when the user clearly asks to author, review, or distribute an engagement status report; do not load for routine engineering summaries or ad-hoc emails."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - reporting
  - engagement-reporting
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                  |
|-------------|----------------------------------------------------------------------------------------|
| Kind        | skill                                                                                  |
| Source      | `.github/plugins/planning/skills/reporting/engagement-reporting`                       |
| Invocation  | Invoked directly as `/engagement-reporting`, or loaded on demand by referencing agents |
| Interactive | No                                                                                     |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Draft source-grounded internal or external weekly engagement status reports with WorkIQ/board research, review, Council validation, and Outlook draft creation. Invoke only when the user clearly asks to author, review, or distribute an engagement status report; do not load for routine engineering summaries or ad-hoc emails.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/engagement-reporting` to generate source-grounded weekly engagement reports (`mode=report`), run an isolated independent review (`mode=review`), run multi-critic Council validation (`mode=council`), or create an approved HTML Outlook draft via [`Engagement Report Outlook Drafter`](../../agents/reporting/subagents/outlook-drafter) (`mode=distribute`).

External WorkIQ queries and draft-only Outlook creation enforce explicit approval gates and isolated tool boundaries.

## Example usage

Invoke `/engagement-reporting` with a mode, report type, and reporting period to draft a weekly status report:

```text
/engagement-reporting mode=report internal weekly status 2026-12-07..2026-12-13
```
