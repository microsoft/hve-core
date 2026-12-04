---
title: disclaimer-language
description: "Verbatim CAUTION notices for Design Thinking Coaching and Data Science and Engineering Coaching, plus the session-state field that tracks display."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-01
ms.topic: reference
keywords:
  - skill
  - shared
  - disclaimer-language
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                       |
|-------------|---------------------------------------------|
| Kind        | skill                                       |
| Source      | `.github/skills/shared/disclaimer-language` |
| Invocation  | Loaded on demand by referencing agents      |
| Interactive | No                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Verbatim CAUTION notices for Design Thinking Coaching and Data Science and Engineering Coaching, plus the session-state field that tracks display.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Design Thinking Coaching and Data Science and Engineering Coaching agents
preload this skill so they can show their professional-review disclaimer
without reading another file. Pick the H2 block for the workflow and show it
verbatim. The agent's identity protocol decides when the disclaimer appears,
and only a human may check the review checkbox that goes with it.

Domain planners and reviewers load their disclaimers from domain-owned skills
instead: `security-disclaimers` (Security Planning, SSSC Planning,
Security-Review), `privacy-disclaimers` (Privacy Planning, Privacy Review),
`rai-disclaimers` (RAI Planning), `project-planning-disclaimers`
(Outcome-Hypothesis, ADR Planning, PRD Requirements Planning, BRD Requirements
Planning), `code-review` (Code-Review), and `accessibility`
(Accessibility-Review).

## Example usage

The DT Coach preloads this skill along with the untrusted-content boundary:

```yaml
skills:
  - disclaimer-language
  - untrusted-content-boundary
```

When you start a new Design Thinking coaching project, the coach shows the
`Design Thinking Coaching` CAUTION block word for word before asking
initialization questions or starting method work. It then records the ISO 8601
timestamp in `current.disclaimerShownAt` inside
`.copilot-tracking/dt/<project-slug>/coaching-state.md`. Resuming the project
in a later chat skips the full disclaimer because that timestamp is already
set. To confirm the first display, check that `current.disclaimerShownAt` holds
a timestamp after the coach's first response.
