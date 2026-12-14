---
title: Your First Full Workflow
description: Hands-on tutorial using Research, Plan, Implement, and Review to create a validation script
sidebar_position: 6
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - getting started
  - rpi workflow
  - github copilot
  - tutorial
  - powershell script
estimated_reading_time: 12
---

> [!NOTE]
> Step 3 of 4 in the [Getting Started Journey](./).

Build a validation script using the Research → Plan → Implement → Review
workflow. You will create a PowerShell script that checks whether the Getting
Started journey contains its four required pages.

> [!TIP]
> This tutorial uses a PowerShell script as the example task. The RPI
> methodology works identically with any language. If PowerShell is not
> relevant to you, substitute your own small task: a utility function,
> a configuration validator, or a documentation checker. The prompts
> adapt to whatever you describe.

## Prerequisites

* VS Code with GitHub Copilot Chat (or Copilot CLI) and HVE Core installed (see [Installing HVE Core](install))
* This repository cloned locally
* Basic familiarity with GitHub Copilot
* About 20 minutes to complete

## The Task

You will create:

* `scripts/linting/Test-GettingStartedJourney.ps1`: validation script
* npm script entry in `package.json`

Multiple unknowns make RPI a good fit for this task: existing script patterns, PowerShell conventions, npm integration, and output format. Researching first reduces guesswork.

> [!IMPORTANT]
> Complex changes can produce plausible code that misses repository conventions.
> RPI separates evidence gathering, planning, implementation, and acceptance so
> each stage has a clear responsibility. [Learn more about why RPI works](../rpi/why-rpi).

## Before You Start

> [!TIP]
> Steps 1 and 2 ([Your First Interaction](first-interaction) and
> [Your First Research](first-research)) cover the basics. If you have
> already completed them or have experience with HVE Core skills, continue
> below.

The `/clear` command resets Copilot's conversational context between phases.
Each phase can start fresh because dated RPI artifacts carry evidence and
decisions forward. This tutorial invokes the four phases separately with
`/rpi phase=<phase>` so you can inspect each responsibility and artifact.

In Copilot CLI (or with a repository copy in VS Code), invoke `/rpi` directly.
With the plugin installed in VS Code, include the plugin prefix:
`/hve-core:rpi` for All (`hve-core`) or `<installed-focused-plugin>:rpi` such
as `/hve-base:rpi` for `hve-base`.

> [!NOTE]
> A context reset is useful when a long conversation stops serving the active
> task. It is not required between every phase. See
> [Context Engineering](../rpi/context-engineering) for the full explanation.

## Phase 1: Research

### Invoke Research

1. Open Copilot Chat (`Ctrl+Alt+I` on Windows and Linux or
   `Control+Command+I` on macOS) or Copilot CLI.
2. Invoke `/rpi phase=research` (or `/hve-core:rpi phase=research` in VS Code
   with All installed, `/hve-base:rpi phase=research` with `hve-base`).

### Your Research Prompt

Copy and paste this prompt:

```text
/rpi phase=research Research what is needed to create a PowerShell script for
this repository that validates the required Getting Started journey pages exist.

Consider:
* Existing PowerShell script patterns in scripts/linting/
* PSScriptAnalyzer conventions and settings
* How npm scripts are structured in package.json
* The journey pages linked from docs/getting-started/README.md
* Expected output format (exit codes, messages)
```

### What You Will Get

`/rpi phase=research` analyzes the codebase and returns findings about:

* Existing PowerShell scripts and their patterns
* PSScriptAnalyzer settings and conventions
* Current npm scripts structure
* Current Getting Started journey page paths
* Recommended output format

### Key Findings to Note

From the research output, identify:

| Finding                 | Example                                                    |
|-------------------------|------------------------------------------------------------|
| Script location pattern | `scripts/linting/*.ps1`                                    |
| Naming convention       | `Verb-Noun.ps1`, such as `Test-GettingStartedJourney.ps1`  |
| npm script pattern      | `"name": "pwsh scripts/path.ps1"`                          |
| Required pages          | Overview, First Interaction, First Research, Full Workflow |
| Exit codes              | `exit 0` = success, `exit 1` = failure                     |

## Phase 2: Plan

### Clear and Invoke Plan

1. Type `/clear` if the research conversation has accumulated unrelated context.
2. Invoke `/rpi phase=plan` (or `/hve-core:rpi phase=plan` in VS Code).

### Your Planning Prompt

Copy the research artifact path from Phase 1, then use it in this prompt:

```text
/rpi phase=plan Create an implementation plan to add a Getting Started journey
validation script.

Research evidence:
* .copilot-tracking/research/<date>/<task-slug>-research.md

Requirements:
* Script location: scripts/linting/Test-GettingStartedJourney.ps1
* Follow PowerShell conventions (Verb-Noun naming, comment-based help)
* Add npm script "check:getting-started" to package.json
* Exit 0 on success, exit 1 on failure
* Check README.md, first-interaction.md, first-research.md, and first-workflow.md
* Output the path of each missing journey page
```

### Plan Output

`/rpi phase=plan` creates a structured plan with:

* A sequenced phase checklist
* Checkable requirements and dependencies
* A critique disposition unless you explicitly skip it (or you can run standalone `/rpi phase=critique` on complex plans)
* Validation expectations for implementation

### Your Plan Should Include

1. Create `scripts/linting/Test-GettingStartedJourney.ps1` with:
   * Check the four required files under `docs/getting-started/`
   * Print missing page paths
   * Exit with appropriate code

2. Update `package.json`:
   * Add `"check:getting-started"` script

## Phase 3: Implement

### Clear and Invoke Implement

1. Type `/clear` if the planning conversation has accumulated unrelated context.
2. Invoke `/rpi phase=implement` (or `/hve-core:rpi phase=implement` in VS Code).

### Your Implementation Prompt

Copy the plan path from Phase 2, then use it in this prompt:

```text
/rpi phase=implement Implement the approved Getting Started journey validation plan.

Plan:
* .copilot-tracking/plans/<date>/<task-slug>-plan.md

Follow the plan, record implementation evidence, and run its targeted checks.
```

### Watch It Work

`/rpi phase=implement` executes the approved scope:

1. Follows dependency-ready plan tasks
2. Creates a dated changes record
3. Updates plan completion markers only after evidence exists
4. Runs and records the plan's validation checks

## Verify Your Work

### Run the Script

```powershell
npm run check:getting-started
```

### Expected Output (Success)

```text
Checking Getting Started journey pages...
Found docs/getting-started/README.md
Found docs/getting-started/first-interaction.md
Found docs/getting-started/first-research.md
Found docs/getting-started/first-workflow.md

All required Getting Started journey pages exist.
```

### Test Failure Detection

Temporarily rename one journey page to see the failure case:

```powershell
Rename-Item docs/getting-started/first-research.md first-research.md.bak
npm run check:getting-started
Rename-Item docs/getting-started/first-research.md.bak first-research.md
```

## Phase 4: Review

### Clear and Invoke Review

1. Type `/clear` if the implementation conversation has accumulated unrelated context.
2. Invoke `/rpi phase=review` (or `/hve-core:rpi phase=review` in VS Code).

### Your Review Prompt

Copy the plan and changes paths from the preceding phases, then use them in
this prompt:

```text
/rpi phase=review Review the completed Getting Started journey validation work.

Plan:
* .copilot-tracking/plans/<date>/<task-slug>-plan.md

Changes:
* .copilot-tracking/changes/<date>/<task-slug>-changes.md

Compare the implementation and validation evidence with every plan requirement.
```

### Review Output

`/rpi phase=review` dispatches a fresh-context review by default and writes a
dated acceptance record under `.copilot-tracking/reviews/logs/`. It reports
review execution separately from the outcome and routes any implementation,
decision, or evidence gaps to the appropriate next action. For subtractive
simplification after review, you can also run `/rpi phase=refine`.

For standalone code reviews of any pull request, branch diff, commit, or local
changes outside an RPI plan, use `/code-review` (`/hve-core:code-review` in VS
Code). When your host supports canvases, `/code-review` opens the Code Review
canvas (`hve-core-code-review`) beside the chat.

## Alternative: Full Lifecycle with `/rpi phase=full`

The four single-phase runs above separate research, planning, implementation,
and review so you can inspect the evidence each phase produces.

For day-to-day multi-phase work, invoke
[`/rpi phase=full`](../reference/skills/rpi/) (`/hve-core:rpi phase=full` in
VS Code with All, or `/hve-base:rpi phase=full` with `hve-base`). It
coordinates the complete resumable lifecycle (Plan, Implement, Review, and
Follow-up, plus optional Challenge, Research, Critique, and Refine) from one
session state record.

To compare the experience, try this prompt:

```text
/rpi phase=full Create a PowerShell script that validates the required Getting
Started journey pages exist. Place it at
scripts/linting/Test-GettingStartedJourney.ps1, add an npm script entry,
validate the result, and review it against the plan.
```

If your host shows canvases, `/rpi phase=full` opens the RPI Workflow canvas
(`hve-core-rpi-workflow`), where you can watch the task move through each phase
and answer decisions. The [RPI Workflow Canvas](../rpi/rpi-workflow-canvas)
guide shows this same task in the canvas from research through follow-up.

## What You Learned

* Use `/clear` when accumulated context stops serving the next phase.
* `/rpi phase=research` reduces unknowns by discovering patterns before coding.
* `/rpi phase=plan` gives `/rpi phase=implement` clear requirements as a contract.
* The changes record gives `/rpi phase=review` implementation and validation evidence.
* Durable artifacts bridge phases without depending on chat history.

## Troubleshooting

| Issue                 | Solution                                                                                   |
|-----------------------|--------------------------------------------------------------------------------------------|
| PowerShell not found  | Ensure `pwsh` is installed and in PATH                                                     |
| npm script not found  | Check `package.json` was saved                                                             |
| Wrong pages checked   | Verify the script targets the four `docs/getting-started/` journey pages                   |
| A phase lacks context | Name the preceding durable artifact. See [Context Engineering](../rpi/context-engineering) |

## Next Step

You have completed your first full RPI cycle. The methodology works the same
way for any task: research unknowns, plan the approach, implement from the
plan, and verify independently.

Continue your journey through the
[New Contributor Milestones](../hve-guide/roles/new-contributor#milestone-3-independent-workflow),
where Milestone 3 guides you through your first independent workflow on a
task you choose yourself.

---

*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
