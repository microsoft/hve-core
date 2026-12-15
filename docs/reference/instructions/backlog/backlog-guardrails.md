---
title: Backlog/Backlog Guardrails
description: "Require the backlog skill destination, authorization, sanitization, and review controls before a tracker-bound mutation from a backlog tracking root"
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - instruction
  - backlog
  - backlog/backlog-guardrails
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                                                                    |
|-------------|------------------------------------------------------------------------------------------------------------------------------------------|
| Kind        | instruction                                                                                                                              |
| Source      | `.github/plugins/delivery/instructions/backlog/backlog-guardrails.instructions.md`                                                       |
| Invocation  | Applied automatically to `**/.copilot-tracking/workitems/**, **/.copilot-tracking/github-issues/**, **/.copilot-tracking/jira-issues/**` |
| Interactive | No                                                                                                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Require the backlog skill destination, authorization, sanitization, and review controls before a tracker-bound mutation from a backlog tracking root
<!-- END AUTO-GENERATED: overview -->

## When to use it

This instruction loads automatically whenever Copilot reads or edits files under `**/.copilot-tracking/workitems/**`, `**/.copilot-tracking/github-issues/**`, or `**/.copilot-tracking/jira-issues/**`. It enforces the [`backlog`](../../skills/backlog/) skill's destination, authorization, content sanitization, and dry-run review controls before any tracker-bound mutation occurs.

## Example usage

When you draft or edit a work item file under `.copilot-tracking/github-issues/` and ask Copilot to publish it to GitHub Issues, `backlog-guardrails` automatically requires destination confirmation and sanitization checks before any write executes:

```text
Review .copilot-tracking/github-issues/sprint-12-auth.md and prepare it for publishing to GitHub Issues
```
