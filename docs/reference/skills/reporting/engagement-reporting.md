---
title: engagement-reporting
description: "Create source-grounded internal or external weekly engagement status reports with WorkIQ and optional board research, inline or isolated review, optional multi-critic Council validation, and constrained HTML Outlook draft creation."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - reporting
  - engagement-reporting
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                               |
|-------------|-----------------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                               |
| Source      | `.github/plugins/planning/skills/reporting/engagement-reporting`                                    |
| Invocation  | Invoked directly as `/engagement-reporting`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                                  |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Create source-grounded internal or external weekly engagement status reports with WorkIQ and optional board research, inline or isolated review, optional multi-critic Council validation, and constrained HTML Outlook draft creation.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/engagement-reporting` to generate source-grounded weekly engagement reports (`mode=report`), run an isolated independent review (`mode=review`), run multi-critic Council validation (`mode=council`), or create an approved HTML Outlook draft via [`Engagement Report Outlook Drafter`](../../agents/reporting/subagents/outlook-drafter) (`mode=distribute`).

Because model invocation is disabled, invoke `/engagement-reporting` explicitly so external WorkIQ queries and Outlook draft creation happen only on request.

## Example usage

Invoke `/engagement-reporting` with a mode, report type, and reporting period to draft a weekly status report:

```text
/engagement-reporting mode=report internal weekly status 2026-12-07..2026-12-13
```
