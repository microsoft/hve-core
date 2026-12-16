---
title: Your First Interaction
description: Invoke an HVE Core skill in Copilot Chat or Copilot CLI and see it respond in under 60 seconds
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - getting started
  - first interaction
  - rpi skill
  - github copilot
estimated_reading_time: 2
---

> [!NOTE]
> Step 1 of 4 in the [Getting Started Journey](./).

Before starting a multi-phase workflow, confirm that your installation works by
running one slash command that produces a visible response.

## Run Your First `/rpi` Command

1. Open GitHub Copilot Chat in VS Code (`Ctrl+Alt+I` on Windows and Linux or
   `Control+Command+I` on macOS), or start a Copilot CLI session.
2. Invoke the `rpi` skill using the syntax for your client:
   * **Copilot CLI** (or a repository copy in VS Code): `/rpi`
   * **VS Code with All (`hve-core`) plugin:** `/hve-core:rpi`
   * **VS Code with focused `hve-base` plugin:** `/hve-base:rpi`
3. Send this prompt with the command:

   ```text
   /rpi I am learning HVE Core. Explain when I should use /rpi phase=full,
   when a single phase such as phase=research or phase=plan is enough, and
   when to use /code-review instead. Do not start a task yet.
   ```

4. Copilot explains the full resumable lifecycle (`phase=full`), the
   single-phase commands (`phase=research`, `phase=plan`, `phase=implement`,
   `phase=review`, `phase=refine`, `phase=critique`, `phase=challenge`, and
   `phase=walkthrough`), and standalone `/code-review` for reviewing pull
   requests, branches, or local changes.

You have confirmed that HVE Core is installed, its consolidated skills resolve
in your Copilot session, and slash-command invocations reach the intended
workflow.

## How Workflow Context Persists

HVE Core workflows produce durable artifacts when work spans phases or
sessions. RPI stores research, plan, critique, change, and review records under
`.copilot-tracking/`. Backlog, planning, and documentation skills maintain
their own state and handoff files. Resume from those workflow-owned artifacts
instead of relying on chat history alone.

This artifact-first pattern keeps decisions and evidence reviewable and lets a
new session continue from recorded files on disk.

## Next Step

Now that you have verified your setup, run a focused investigation against your
own codebase in [Your First Research](first-research).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
