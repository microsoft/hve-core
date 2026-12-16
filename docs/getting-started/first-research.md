---
title: Your First Research
description: Use /rpi phase=research to investigate your own codebase
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - getting started
  - first research
  - rpi research
  - rpi workflow
  - github copilot
estimated_reading_time: 5
---

> [!NOTE]
> Step 2 of 4 in the [Getting Started Journey](./).

The RPI framework separates research from implementation. Before writing code,
you gather evidence about the codebase. This exercise introduces the
Research phase by itself, without planning or implementation.

## Pick a Research Question

Choose something you genuinely want to know about your codebase. Examples:

* "How are tests structured in this project?"
* "What patterns does this codebase use for error handling?"
* "What dependencies does the authentication module have?"

Use a question where the answer helps your real work. Contrived exercises teach
methodology, while real questions teach methodology and produce useful output.

## Run the Research

1. Open GitHub Copilot Chat (`Ctrl+Alt+I` on Windows and Linux or
   `Control+Command+I` on macOS) or Copilot CLI.
2. Invoke the Research phase using the command for your client:
   * **Copilot CLI** (or a repository copy in VS Code): `/rpi phase=research`
   * **VS Code with All (`hve-core`) plugin:** `/hve-core:rpi phase=research`
   * **VS Code with focused `hve-base` plugin:** `/hve-base:rpi phase=research`
3. Add your question after the command, for example:

   ```text
   /rpi phase=research How are tests structured in this project?
   ```

The skill creates a dated research document at
`.copilot-tracking/research/<YYYY-MM-DD>/<task-slug>-research.md` with findings,
source references, decisions, and planning readiness. Because you asked for a
single phase (`phase=research`), it stops cleanly after writing the research
document without starting planning or implementation.

## Read the Output

Open the research document. Start with the Executive Summary, then read the
findings. You will find:

* Source references backing each load-bearing fact.
* Conclusions traced to actual code through evidence-linked findings.
* Open questions listed explicitly wherever evidence was incomplete.

Material conclusions trace to sources, while gaps stay visible for follow-up.

> [!NOTE]
> Your first research document may feel verbose. Research outputs are reference
> material for planning, not finished prose. Over time, tighter questions
> produce more focused documents.

## What You Learned

* Researching before implementation reduces guesswork and rework.
* `/rpi phase=research` produces durable artifacts on disk, not chat messages alone.
* Recorded evidence lets a later planning phase start from verified facts
  rather than from scratch.

## Next Step

You have installed HVE Core, verified skill invocation, and completed your
first research document. Next, run a complete Research, Plan, Implement, and
Review cycle in [Your First Full Workflow](first-workflow).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
