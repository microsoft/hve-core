---
title: Using RPI Together
description: Complete walkthrough of an evidence-led RPI lifecycle from planning and on-demand research through Follow-up
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - rpi workflow
  - rpi skill
  - rpi research
  - rpi plan
  - rpi implement
  - rpi review
  - rpi refine
  - complete workflow
  - follow-up
  - automatic mode
estimated_reading_time: 8
---

Walk through an evidence-led RPI lifecycle for a complex task using the consolidated `/rpi` skill. Invoke `/rpi phase=<phase>` for individual phases, or `/rpi phase=full` to coordinate phases across one session, isolated subagents, or dedicated sessions under one task identity.

## The Complete Workflow

```text
  [Optional: phase=challenge]
              │
              ▼
┌─────────────────────┐    on demand    ┌────────────────────┐
│ 1. Plan             │ ◄─────────────► │ Optional:          │
│    phase=plan       │   for unknowns  │ phase=research     │
│    Optional:        │                 └────────────────────┘
│    phase=critique   │
└──────────┬──────────┘
           ▼
┌─────────────────────┐     ┌──────────────────────┐     ┌──────────────────────┐
│ 2. Implement        │ ──→ │ 3. Review            │ ──→ │ 4. Follow-up         │
│    phase=implement  │     │    phase=review      │     │    New Pxx phases,   │
│    Changes & checks │     │    (fresh context)   │     │    new session, or   │
└─────────────────────┘     │    + opt. refine     │     │    clean closeout    │
                            └──────────────────────┘     └──────────────────────┘
```

## Critical Rule: Manage Context Deliberately

Use `/clear` or start a new chat when a long lifecycle has accumulated context, when switching tasks, or when a fresh context will improve the next responsible action. A reset does not require new research or a full lifecycle restart.

Why this matters:

* Accumulated context can obscure evidence, decisions, and the next owner.
* Durable task artifacts carry context through a reset or a later session.
* Stable IDs and markers locate the relevant scope when surrounding prose changes.

For the deeper explanation of how LLM context affects agent behavior, see [Context Engineering](context-engineering).

## Walkthrough: Adding Azure Blob Storage

Follow the steps below to add Azure Blob Storage to a Python data pipeline.

> [!NOTE]
> The examples below use Copilot CLI syntax (`/rpi phase=...`). With a plugin installed in VS Code, include the plugin prefix: `/hve-core:rpi phase=...` for All (`hve-core`) or `/hve-base:rpi phase=...` for the focused `hve-base` plugin.

### Research Readiness

1. Assess the available task context, acceptance criteria, decisions, dependencies, and completed research. For this Azure Blob Storage example, external SDK choices, authentication, and large-file streaming demonstrate a research gap.

2. Invoke `/rpi phase=research` for that bounded gap:

   ```text
   /rpi phase=research Azure Blob Storage integration for Python data pipeline
   ```

3. Provide additional context in your message:

   ```text
   I need to add Azure Blob Storage integration to our Python data pipeline.
   The pipeline currently writes to local disk in src/pipeline/writers/.

   Research:
   - Azure SDK for Python blob storage options
   - Authentication approaches (managed identity vs connection string)
   - Streaming uploads for files > 1GB
   - Error handling and retry patterns

   Focus on approaches that match our existing patterns in the codebase.
   ```

4. `/rpi phase=research` executes read-only discovery:

   * Searches your codebase for existing patterns
   * Researches Azure SDK documentation
   * Evaluates authentication options
   * Creates a research document with recommendations

5. Review the output:

   ```text
   ## 🔬 Research: Azure Blob Storage Integration

   ✅ Research document created at:
   .copilot-tracking/research/2025-01-28/blob-storage-research.md

   Key findings:
   - Recommended: azure-storage-blob SDK with async streaming
   - Authentication: Managed identity for production, connection string for dev
   - Existing pattern: WriterBase class in src/pipeline/writers/base.py
   ```

### Plan

1. Open or reference the research artifact. If the conversation has accumulated unrelated detail, begin a fresh context.
2. Invoke `/rpi phase=plan` with the available evidence:

   ```text
   /rpi phase=plan
   ```

3. Provide additional planning guidance:

   ```text
   /rpi phase=plan
   Focus on:
   - The streaming upload approach recommended in the research
   - Phased rollout: storage client first, then writer class, then integration
   - Include error handling and retry logic
   ```

4. Review the output. `/rpi phase=plan` creates one task-centered plan and an independent critique (or run `/rpi phase=critique` directly):

   ```text
   .copilot-tracking/plans/2025-01-28/blob-storage-plan.md
   .copilot-tracking/reviews/plans/2025-01-28/blob-storage-plan-critique.md
   ```

5. Verify the plan structure. The plan opens with an executive summary and a `## Phase Checklist` that starts with the change map: an After diagram of the result, grouped by where changes land, with each change tagged by its phases, and a Before only when the plan changes how parts connect. Supporting sections such as decisions, readiness, requirements, and sources follow it:

````markdown
## Phase Checklist

### After

```mermaid
flowchart LR
    accTitle: After: pipeline output streams to Azure Blob Storage
    accDescr: The factory builds a blob writer that uploads through a new storage client, beside the file writer it already builds.
    subgraph pipeline["`<code>src/pipeline/</code>`"]
        factory["`**<code>factory.py</code>**
        builds the configured writer
        changed · P03`"]
        files["`<code>writers/file_writer.py</code>`"]
        writer["`**<code>writers/blob_writer.py</code>**
        streams output to blobs
        new · P02`"]
    end
    subgraph storage["`<code>src/storage/blob_client.py</code>
    new file · P01`"]
        client["`**<code>BlobStorageClient</code>**
        uploads to a container
        new · P01`"]
    end
    factory -->|constructs| files
    factory -->|constructs| writer
    writer -->|uploads through| client
    classDef new stroke-dasharray: 6 4,stroke-width:2px
    classDef changed stroke-width:3px
    class storage,client,writer new
    class factory changed
```

Key: arrows point from a part to what it uses. Dashed border means new. Thick border means changed. Each tag names the phases that make the change.

The factory now builds the writer the configuration names (P03): the existing file writer or a new blob writer (P02), which uploads through the new `BlobStorageClient` (P01). The plan removes nothing, so the map has no Before.

<!-- rpi:phase id=P01 -->
### [ ] P01: Storage Client Setup

Goals:
* Establish a storage boundary that can upload pipeline output through the supported Azure Blob interface.

Dependencies:
* None

Changes in the map: the new `src/storage/blob_client.py` file and its `BlobStorageClient`.

<!-- rpi:task id=P01-T01 -->
#### [ ] P01-T01: Create BlobStorageClient class

Goals:
* Pipeline code can stream content to Azure Blob Storage without depending directly on SDK client construction.

Requirements:
* FR-001, NFR-002
* Upload failures surface as the pipeline's existing error types, not raw SDK exceptions.
* A caller can upload a stream through the storage boundary and receive a clear success or failure result.

Details:
* Research found no existing storage abstraction. `WriterBase` is the only contract writers share today.
* Follow the async client pattern already used by the queue integration rather than introducing a second style.
* Add unit tests for successful upload and SDK error translation alongside the existing writer tests.

References:
* [src/pipeline/writers/base.py](../../../src/pipeline/writers/base.py): existing writer contract
* [.copilot-tracking/research/2025-01-28/blob-storage-research.md](../../research/2025-01-28/blob-storage-research.md):
  * Q1 under `## Findings` recommends `azure.storage.blob.aio.BlobClient.upload_blob` for streaming uploads.

Dependencies:
* None

<!-- rpi:phase id=P02 -->
### [ ] P02: Writer Implementation

<!-- rpi:task id=P02-T01 -->
#### [ ] P02-T01: Create BlobWriter extending WriterBase

<!-- rpi:phase id=P03 -->
### [ ] P03: Integration
````

Use `Pxx` and `Pxx-Txx` IDs, headings, and markers to navigate the plan. They remain stable when surrounding text changes. Code, commands, and symbols use backticks, and existing files are Markdown links relative to the plan so you can open them from the editor.

`/rpi phase=plan` owns the complete plan and drafts every phase itself, inspecting local context first and pulling in Research (`phase=research`) on demand only when unknowns appear.
Every RPI phase uses subagents when a dispatch tool is available and your direction allows them, specifying explicit `model`, `reasoning_effort`, and `context_tier` matched to each subtask's complexity and context size (defaulting to the latest models in the calling model's family). Pass `subagents=none` to work inline.
Optional Critique (`phase=critique`) runs in fresh context for complex or multi-phase plans and is skipped for small straightforward plans unless you request or disable it via chat or the canvas (`critique=standard|deep|skip`).

### Implement

1. Open or reference the plan and critique artifacts. Use a fresh context only when accumulated conversation detail would impede the approved work.
2. Invoke `/rpi phase=implement` to execute directly within the approved scope:

   ```text
   /rpi phase=implement plan=.copilot-tracking/plans/2025-01-28/blob-storage-plan.md task=P01-T01
   ```

3. Review change evidence as each approved task completes. The changes record uses descriptive headings tied to plan markers rather than per-entry IDs. After `P01` completes:

   ```text
   ### Add BlobStorageClient behind the writer contract

   * Related phase or task: P01-T01
   * Files: src/storage/blob_client.py
   * Validation: Passed

   P01-T01 and P01-T02 have completion evidence. P01 is checked.
   ```

   Check the code and validation evidence, then continue to the next approved `Pxx` or `Pxx-Txx` item.

   If implementation requires a significant departure from the approved plan, record the discovery in the changes record, obtain any required decision, and update the affected plan tasks before dependent work resumes. Preserve the existing critique as historical evidence. A follow-up critique runs only when you ask for one. Ordinary local judgment and non-material updates remain in Implement.

   When a completed task creates something a later task needs, such as a new class or contract path the plan did not name, implementation adds a `Guidance:` block to that later task so the next agent does not have to rediscover it.

4. When the in-scope implementation is ready for review, hand off the plan, critique disposition, and changes record:

   ```text
   Implementation complete!

   Changes record: .copilot-tracking/changes/2025-01-28/blob-storage-changes.md

   Files created (3):
   - src/storage/blob_client.py
   - src/pipeline/writers/blob_writer.py
   - tests/integration/test_blob_writer.py

   Files modified (2):
   - src/config/schema.py
   - src/pipeline/factory.py

   Ready for review.
   ```

### Review

1. Run Review in a fresh isolated context (isolated subagent or dedicated session) by default using `.copilot-tracking/` artifacts, `git diff`, and `git status` as the handoff so an agent does not review its own work.
2. Invoke `/rpi phase=review` and optional `/rpi phase=refine` to evaluate acceptance conformance and subtractive simplification:

   ```text
   /rpi phase=review task=blob-storage
   /rpi phase=refine task=blob-storage
   ```

3. `/rpi phase=review` creates the acceptance record (`-review.md`), while optional `/rpi phase=refine` creates the subtractive refinement record (`-refinement.md`):

   * `/rpi phase=review` compares each `Pxx` and `Pxx-Txx` item against completion, business alignment, and validation evidence in fresh isolated context by default, recording severity-graded `RV-xxx` findings and `RD-xxx` parent decisions
   * Optional `/rpi phase=refine` runs in a fresh isolated subagent or fresh session by default during Review (falling back to inline when dispatch is unavailable or `subagents=none`), inspecting touched code, tests, docs, domain language, SDKs, assumptions, error boundaries, performance, language versions, and configuration across four subtractive lenses (with optional targeted lookup helpers) to identify what can be removed, consolidated, or redesigned (`RF-xxx` findings and `FD-xxx` parent decisions)
   * Both records appear together in the RPI Workflow canvas Review view and route accepted work into planning (as new `Pxx` follow-up phases or a separate RPI session), implementation, research, or follow-up

4. Review the findings:

   ```text
   ## ✅ Review: Blob Storage Integration

   | Summary           |                                                                  |
   |-------------------|------------------------------------------------------------------|
   | Review Record     | .copilot-tracking/reviews/logs/2025-01-28/blob-storage-review.md |
   | Execution Status  | Complete                                                         |
   | Outcome           | Defects found                                                    |
   | Critical Findings | 0                                                                |
   | Medium Findings   | 1                                                                |
   | Low Findings      | 1                                                                |
   | Residual Work     | 1                                                                |

   RV-001 [Medium]: Missing docstring on BlobStorageClient.upload_stream().
   Destination: /rpi phase=implement

   RV-002 [Low]: Consider adding retry count to configuration schema.
   Destination: distinct follow-up

   Follow-up item:
   - Add performance benchmarks for large file uploads (deferred from research)

   Return RV-001 to a later /rpi phase=implement invocation.
   ```

5. Address findings through their recorded next owner:

   * Address each `RV-xxx` finding through its recorded next owner
   * Return the implementation defect in `RV-001` to a later `/rpi phase=implement` invocation
   * Resolve or explicitly accept material findings before committing
   * Track residual work as a distinct follow-up item

For standalone code reviews of a pull request, branch diff, commit, or local changes outside an RPI plan, use `/code-review` (`/hve-core:code-review` or `/hve-base:code-review` in VS Code), which supports the Code Review canvas (`hve-core-code-review`).

### Follow-up

Review routes work rather than silently looping it through a generic chain:

* Defects return to `/rpi phase=implement`.
* Decision gaps return to `/rpi phase=plan`.
* Evidence gaps return to `/rpi phase=research`.
* Residual work becomes a distinct next item.

## Artifact Summary

After completing RPI, you have:

| Artifact                  | Location                                                                        | Purpose                                                             |
|---------------------------|---------------------------------------------------------------------------------|---------------------------------------------------------------------|
| Challenge, when it runs   | `.copilot-tracking/challenges/{{YYYY-MM-DD}}/{{task_slug}}-challenge.md`        | Assumption interrogation and scope framing before planning          |
| Research, when it runs    | `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md`           | Evidence and recommendations for unknowns                           |
| Plan                      | `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md`                  | Goals, task context, requirements, decisions, and status            |
| Critique, when it runs    | `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md` | Independent fresh-context planning credibility assessment           |
| Changes                   | `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`             | Implementation, validation, and handoff evidence                    |
| Acceptance review         | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`         | Requirement reconciliation, `RV-xxx` findings, outcome, and routing |
| Refinement review         | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`     | Subtractive simplification, `RF-xxx` findings, outcome, and routing |
| Walkthrough, when created | `.copilot-tracking/walkthroughs/{{YYYY-MM-DD}}/{{task_slug}}-decisions.md`      | Optional standalone walkthrough decisions and change-request ledger |
| Code                      | Your source directories                                                         | Working implementation                                              |

## Common Patterns

### Returning to Research

If implementation or review reveals a demonstrated evidence gap:

1. Record the gap and its affected task scope.
2. Return to `/rpi phase=research` for the bounded investigation.
3. Update planning only when the evidence changes the approved scope, decision, or acceptance criteria.
4. Resume the earliest affected lifecycle phase from the durable artifacts.

### Handling Complex Tasks

For very large tasks:

1. Break work into distinct task identities where the outcomes are independently reviewable.
2. Reuse adequate research from prior work rather than repeat it.
3. Keep each plan, critique, changes, and review artifact set dated and task-specific.
4. Build incrementally.

### Team Handoffs

RPI artifacts support handoffs:

* Research doc explains decisions
* The task-centered plan shows remaining `Pxx` and `Pxx-Txx` work and the context needed to implement it
* Changes record shows completed work, validation, and implementation-time plan updates with their rationale
* Review record shows separate execution status, outcome, findings, and routing

## Review Routing

Review routes findings to the earliest responsible lifecycle phase or a distinct Follow-up item.

### Iteration Paths

| Review result        | Action                             | Target phase or owner |
|----------------------|------------------------------------|-----------------------|
| Conformant           | Commit changes                     | Done                  |
| Defects found        | Fix implementation issues          | Implement             |
| Research-gap finding | Investigate missing context        | Research              |
| Decision-gap finding | Revise supported scope or decision | Plan                  |
| Residual work        | Create distinct follow-up work     | Follow-up owner       |

### Defect Flow

When `/rpi phase=review` or `/rpi phase=refine` identifies implementation findings:

1. Open the review or refinement log in your editor.
2. Feed accepted findings into `/rpi phase=plan` (as a new `Pxx` follow-up phase) or `/rpi phase=implement` for localized fixes.
3. Preserve the implementation and validation evidence. Localized fixes do not start another review unless you request one or introduce significant cross-cutting changes (`surface` depth).

### Research and Planning Flow

When `/rpi phase=review` or `/rpi phase=refine` identifies research or planning gaps:

1. Open the review log and the referenced task artifacts.
2. Choose the appropriate phase command:
   * `/rpi phase=research` for a demonstrated missing-evidence gap.
   * `/rpi phase=plan` for a decision gap or unsupported plan assumption.
3. Resume from the earliest affected lifecycle phase.

## Quick Reference

| Lifecycle phase       | Command                                       | Output                                                                |
|-----------------------|-----------------------------------------------|-----------------------------------------------------------------------|
| Research, when needed | `/rpi phase=research`                         | `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md` |
| Plan                  | `/rpi phase=plan` (optional `phase=critique`) | Task-centered plan and critique                                       |
| Implement             | `/rpi phase=implement`                        | Source changes and changes evidence                                   |
| Review                | `/rpi phase=review` and `/rpi phase=refine`   | Acceptance (`RV-xxx`) and refinement (`RF-xxx`) records and routing   |
| Follow-up             | Routed from review                            | New `Pxx` plan phases, a separate RPI session, or a distinct item     |

> [!TIP]
> `/rpi phase=full` coordinates the full lifecycle from one session state record. It starts in Plan by default, pulls in optional Research on demand for unknowns, and runs only the optional phases the task needs.

For a long lifecycle, resume with the stable task ID, `Pxx`, `Pxx-Txx`, headings, and `<!-- rpi:... -->` markers in the durable artifacts.

## RPI Modes

Choose the mode that best fits the task.

| Mode                 | Use it when                                          | Contract                                                                                                                |
|----------------------|------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------|
| `/rpi phase=full`    | You want multi-phase RPI session coordination        | User-invocable and model-discoverable skill managing session state, phase progression, and the canvas                   |
| `/rpi phase=<phase>` | The next responsible action is already known         | Bounded single-phase work (`research`, `plan`, `critique`, `implement`, `review`, `refine`, `challenge`, `walkthrough`) |
| `/code-review`       | You want standalone PR, branch, or local diff review | Functional-first review with opt-in non-functional vectors and optional Code Review canvas                              |

### Manual and Automatic Mode in `/rpi phase=full`

When neither your request nor a resumed session sets how to proceed, `/rpi phase=full` asks "How would you like us to work on this?" and offers four choices:

| Choice                          | How the skill proceeds                                                                                                |
|---------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| Handle it end to end            | Makes the decisions and works through Plan, Implement, fresh-context Review, optional phases as needed, and follow-up |
| Keep going, but check with me   | Works through the lifecycle automatically, pausing when material decisions or direction are unclear                   |
| Plan with me                    | Plans the work (pulling in research if needed), walks you through the plan, and stops before Implementation           |
| Work through each phase with me | Manual mode: walks through each phase's artifacts and waits for you to choose when to advance                         |

You can also type your own answer, for example to keep only the Plan decisions or to choose follow-up work yourself. A clear request such as "use automatic mode" or `mode=automatic` selects automatic mode without the question.

In manual mode, the session stays in the active phase until you ask for the next phase or run its command, such as `/rpi phase=plan`. When a phase finishes, the skill walks you through its artifacts and asks whether to refine the work or move on, and an answer that names the next phase is enough to advance.

In automatic mode, the session moves through the phases without routine approval prompts, up to the boundary you chose. It still stops for blockers and required human review, and it asks before destructive, hard-to-reverse, shared-system, or externally visible actions.

On the session's initial pass, Planning optionally runs fresh-context Critique (`phase=critique`) for complex plans, and Review runs fresh-context Review (`phase=review`) plus optional Refine (`phase=refine`) when work scope warrants it.
You can enable, disable, or skip the four optional phases (Challenge, Research, Critique, Refine) and adjust per-phase session or subagent preferences (`execution_plan`) for the active session via chat or the RPI Workflow canvas, and optionally save recurring preferences to `AGENTS.md` or a repository RPI skill.
Any phase can run in the current session, via subagents, or in a dedicated child session managed by a Project coordinator handing off through `.copilot-tracking/`.
Coordinated child sessions notify their coordinator with their `*-state.json` canvas details as soon as task state is written, and opening `hve-core-rpi-workflow` before `.copilot-tracking/` exists enters a waiting state that connects automatically once state appears.

After Review, an automatic session reconciles `RV-xxx` and `RF-xxx` findings. Accepted work that continues in the same session feeds into planning as new `Pxx` phases on the active plan and runs implementation. Broader redesigns can start a separate RPI session with standard RPI rules. When you retain follow-up selection, the session shows the ranked choices alongside **Stop automatic session** and **Switch to manual mode**.

To prevent back-and-forth looping between Review and Implement in the same session, follow-up loops after the session's first Review skip another review when fixes stay localized to accepted finding targets, run a bounded `surface`-depth check when the loop introduced significant architectural, contract, domain, or cross-cutting changes, and run another full review only when you ask for one.

Both modes persist one JSON state record with the task identity, mode, active phase, artifact pointers, decisions, blockers, and ranked follow-ups, so a later conversation can resume from the recorded phase.

When your host shows canvases, `/rpi phase=full` also opens the [RPI Workflow canvas](rpi-workflow-canvas) (`hve-core-rpi-workflow`) on the session. In either mode, you can read each phase there as it is written, answer the decisions left to you, and queue input for the next checkpoint.

## Resuming a Long Lifecycle

A long lifecycle can accumulate context. Resume from the durable RPI artifact set rather than relying on a conversation transcript:

1. Open or reference the dated artifact that establishes the next action.
2. Use the stable task ID, `Pxx`, `Pxx-Txx`, headings, and `<!-- rpi:... -->` markers to find the affected scope.
3. Start a fresh chat or use `/compact` only when it will improve the next responsible action.
4. Treat the durable artifact set, rather than the conversation transcript, as the source of truth.

> [!TIP]
> For the full explanation of how context affects the lifecycle, see [Context Engineering](context-engineering).

See the [rpi skill reference](../reference/skills/rpi/) for the session state contract, phases, and modes.

## Related Guides

* [RPI Overview](./): Understand the workflow
* [Why the RPI Workflow Works](why-rpi): Understand the rationale for phase separation
* [Context Engineering](context-engineering): Why context management matters
* [RPI Workflow Canvas](rpi-workflow-canvas): Follow and steer a session phase by phase beside the chat

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
