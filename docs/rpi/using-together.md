# Using RPI Together

Walk through a Plan-first RPI lifecycle for a multi-file task using `/rpi`. Invoke `/rpi phase=<phase>` for individual phases, or `/rpi phase=full` to coordinate phases across one session, isolated subagents, or dedicated sessions under one task identity.

## The Core Workflow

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
│ 2. Implement        │ --> │ 3. Review            │ --> │ 4. Follow-up         │
│    phase=implement  │     │    phase=review      │     │    New Pxx phases,   │
│    Approved scope   │     │    (fresh context)   │     │    new session, or   │
└─────────────────────┘     │    + opt. refine     │     │    clean closeout    │
                            └──────────────────────┘     └──────────────────────┘
```

## Manage Context Deliberately

Use `/clear` or start a new chat when a long lifecycle has accumulated context, when switching tasks, or when a fresh context will improve the next responsible action. A reset does not require repeating completed phases because canonical state lives under `.copilot-tracking/`.

See [Context Engineering](context-engineering) for token budget tradeoffs and artifact resumption paths.

## Walkthrough: Adding Azure Blob Storage

Follow the steps below to add Azure Blob Storage to a Python data pipeline.

> [!NOTE]
> The examples below use Copilot CLI syntax (`/rpi phase=...`). With a plugin installed in VS Code, include the plugin prefix: `/hve-core:rpi phase=...` for All (`hve-core`) or `/hve-base:rpi phase=...` for the focused `hve-base` plugin.

### Plan (Pulling in Optional Research for Unknowns)

1. Start in Plan by describing the goal and constraints:

   ```text
   /rpi phase=plan Add Azure Blob Storage output to our Python data pipeline in src/pipeline/writers/
   ```

2. Planning inspects local files first (finding `WriterBase` in `src/pipeline/writers/base.py` and existing async queue patterns). Because Azure SDK streaming APIs, managed identity authentication, and retry handling for files over 1 GB are genuine unknowns, planning pulls in optional Research (`/rpi phase=research`), or you can invoke it directly up front:

   ```text
   /rpi phase=research Azure Blob Storage integration for Python data pipeline

   The pipeline currently writes to local disk in src/pipeline/writers/.
   Research:
   - Azure SDK for Python blob storage options
   - Authentication approaches (managed identity vs connection string)
   - Streaming uploads for files > 1GB
   - Error handling and retry patterns
   ```

3. `/rpi phase=research` stays read-only, gathers codebase (`C#`) and external (`W#`) evidence, and writes:

   ```text
   .copilot-tracking/research/2025-01-28/blob-storage-research.md
   ```

4. With the unknowns resolved, `/rpi phase=plan` produces one task-centered plan (and for complex or multi-phase work, runs optional fresh-context `/rpi phase=critique` to produce `PC-xxx` findings):

   ```text
   .copilot-tracking/plans/2025-01-28/blob-storage-plan.md
   .copilot-tracking/reviews/plans/2025-01-28/blob-storage-plan-critique.md
   ```

5. Review the plan structure. It opens with an executive summary and a `## Phase Checklist` starting with the change map: an After diagram grouped by where changes land, with each change tagged by its phases, and a Before view only when the plan rewires existing connections. Supporting sections (decisions, readiness, requirements, and sources) follow:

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

Use `Pxx` and `Pxx-Txx` IDs, headings, and `<!-- rpi:... -->` markers to navigate the plan. Every RPI phase dispatches subagents when available and allowed (pass `subagents=none` to work inline). Optional Critique runs in fresh context for complex or multi-phase plans and is skipped by default for small straightforward plans unless overridden via chat or canvas (`critique=standard|deep|skip`).

### Implement Approved Scope

1. Open or reference the plan and critique artifacts. Only your own words typed in the session chat or confirmed canvas items approve a plan to start Implementation.
2. Invoke `/rpi phase=implement` for the approved scope (`full plan`, `Pxx`, or `Pxx-Txx`):

   ```text
   /rpi phase=implement plan=.copilot-tracking/plans/2025-01-28/blob-storage-plan.md task=P01-T01
   ```

3. Review change evidence in `.copilot-tracking/changes/2025-01-28/blob-storage-changes.md` as each approved task finishes:

   ```text
   ### Add BlobStorageClient behind the writer contract

   * Related phase or task: P01-T01
   * Files: src/storage/blob_client.py
   * Validation: Passed

   P01-T01 and P01-T02 have completion evidence. P01 is checked.
   ```

   If implementation hits a significant departure from the approved plan, record the discovery in the changes record, settle any required decision, and update the affected plan tasks before dependent work resumes. When a completed task creates a new contract or helper that a later task needs, implementation adds a `Guidance:` block to that later task.

4. Keep out-of-scope discoveries separate from approved work. If you notice unrelated cleanup or future enhancements while implementing `P01` through `P03`, `/rpi phase=implement` logs them under `## Follow-Up Items` rather than expanding the active task scope.

### Review in Fresh Context

1. Invoke `/rpi phase=review` (and optional `/rpi phase=refine` when scope warrants subtractive simplification):

   ```text
   /rpi phase=review task=blob-storage
   /rpi phase=refine task=blob-storage
   ```

2. Both run in a fresh isolated subagent or separate session by default, reading `.copilot-tracking/` artifacts, `git diff`, and `git status` without inheriting implementation reasoning:

   * `/rpi phase=review` creates `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`, comparing each `Pxx` and `Pxx-Txx` item against completion, business alignment, and validation evidence. It records severity-graded `RV-xxx` findings and `RD-xxx` parent decisions while keeping execution status (`Complete`, `Partial`, `Blocked`) separate from outcome (`Conformant`, `Defects found`).
   * Optional `/rpi phase=refine` creates `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`, evaluating touched code, tests, docs, error boundaries, and abstractions across subtractive lenses to surface `RF-xxx` simplification findings and `FD-xxx` parent decisions.

3. Review the findings and their recorded destinations:

   ```text
   ## Review: Blob Storage Integration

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
   ```

### Keep `/rpi phase=review` Distinct From `/code-review`

`/rpi phase=review` and `/code-review` serve different review boundaries:

| Aspect | `/rpi phase=review`                                                      | `/code-review`                                                                |
|--------|--------------------------------------------------------------------------|-------------------------------------------------------------------------------|
| Scope  | Acceptance reconciliation against an approved RPI plan and changes log   | Standalone review of any PR, branch diff, commit, or local changes            |
| Inputs | `.copilot-tracking/` plan, critique, changes, alignment, and `git diff`  | Immutable diff snapshot outside any RPI plan                                  |
| Focus  | Plan conformance (`RV-xxx`) plus optional `/rpi phase=refine` (`RF-xxx`) | Functional behavior first, with strictly opt-in non-functional review vectors |
| Canvas | Review view inside `hve-core-rpi-workflow`                               | Dedicated Code Review canvas (`hve-core-code-review`)                         |

Use `/code-review` (`/hve-core:code-review` or `/hve-base:code-review` in VS Code) whenever you want an independent code review of a pull request or local diff without an RPI plan.

### Approved Planned Work vs. Follow-up Items

RPI keeps approved scope strictly separate from follow-up work so tasks do not drift silently:

| Category              | Where it lives                                     | How RPI handles it                                                                  |
|-----------------------|----------------------------------------------------|-------------------------------------------------------------------------------------|
| Approved planned work | `Pxx` / `Pxx-Txx` tasks in the active plan         | Executed directly by `/rpi phase=implement` and reconciled by `/rpi phase=review`   |
| Implementation fixes  | `RV-xxx` / `RF-xxx` findings routed to Implement   | Addressed as localized fixes or appended as new `Pxx` phases on the active plan     |
| Evidence or plan gaps | Findings routed to Research or Plan                | Sent back to `/rpi phase=research` or `/rpi phase=plan` before resuming downstream  |
| Follow-up items       | `## Follow-Up Items` in changes or residual review | Kept out of the active task and tracked as distinct follow-up work or a new session |

To avoid back-and-forth looping between Review and Implement in the same session, follow-up loops after the first Review skip another review for localized fixes, run a bounded `surface`-depth check when the loop introduces architectural or cross-cutting changes, and run another full review only when you request one.

## Artifact Summary

| Artifact                  | Location                                                                                  | Purpose                                                             |
|---------------------------|-------------------------------------------------------------------------------------------|---------------------------------------------------------------------|
| Session state             | `.copilot-tracking/rpi-sessions/{{YYYY-MM-DD}}/{{session_slug}}/{{task_slug}}-state.json` | Resumable phase state, `optional_skills`, and `execution_plan`      |
| Challenge, when it runs   | `.copilot-tracking/challenges/{{YYYY-MM-DD}}/{{task_slug}}-challenge.md`                  | Assumption interrogation and scope framing before planning          |
| Research, when it runs    | `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md`                     | Evidence and recommendations for unknowns                           |
| Plan                      | `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md`                            | Goals, task context, requirements, decisions, and status            |
| Critique, when it runs    | `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md`           | Independent fresh-context planning credibility assessment           |
| Changes                   | `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`                       | Implementation, validation, follow-up items, and handoff evidence   |
| Acceptance review         | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`                   | Requirement reconciliation, `RV-xxx` findings, outcome, and routing |
| Refinement review         | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`               | Subtractive simplification, `RF-xxx` findings, outcome, and routing |
| Walkthrough, when created | `.copilot-tracking/walkthroughs/{{YYYY-MM-DD}}/{{task_slug}}-decisions.md`                | Optional standalone walkthrough decisions and change-request ledger |

## Manual and Automatic Mode in `/rpi phase=full`

When neither your request nor a resumed session sets how to proceed, `/rpi phase=full` asks "How would you like us to work on this?" and offers these choices:

| Choice                          | How the skill proceeds                                                                                                |
|---------------------------------|-----------------------------------------------------------------------------------------------------------------------|
| Handle it end to end            | Makes the decisions and works through Plan, Implement, fresh-context Review, optional phases as needed, and Follow-up |
| Keep going, but check with me   | Works through the lifecycle automatically, pausing when material decisions or direction are unclear                   |
| Plan with me                    | Plans the work (pulling in research if needed), walks you through the plan, and stops before Implementation           |
| Work through each phase with me | Manual mode: walks through each phase's artifacts and waits for you to choose when to advance                         |

You can also specify your own boundary (such as keeping only Plan decisions or choosing follow-up items yourself), or pass `mode=automatic` or `mode=manual` explicitly.

* In manual mode, the session stays in the active phase until you ask to advance or invoke the next phase command.
* In automatic mode, the session progresses through phases without routine approval prompts up to your chosen boundary, while still pausing for blockers, required human review, and destructive or externally visible actions.
* You can toggle optional phases (Challenge, Research, Critique, Refine) and adjust per-phase session or subagent preferences (`execution_plan`) via chat or the [RPI Workflow canvas](rpi-workflow-canvas), and optionally save recurring preferences to `AGENTS.md` or a repository RPI skill.
* Coordinated child sessions notify their coordinator with their `*-state.json` details as soon as state is written, and opening `hve-core-rpi-workflow` before `.copilot-tracking/` exists enters a waiting state that connects automatically once state appears.

## Resuming and Team Handoffs

Because durable artifacts carry state independently of chat history, you can pause, reset context, or hand work off to a teammate:

1. Open or reference the dated artifact that establishes the next action.
2. Locate remaining scope using stable `Pxx`, `Pxx-Txx`, headings, and `<!-- rpi:... -->` markers.
3. Break very large efforts into separate task identities so each outcome stays independently reviewable.
4. Reuse adequate research instead of repeating discovery.

See the [rpi skill reference](../reference/skills/rpi) for the full session state contract, flags, and phase options.

## Related Guides

* [RPI Overview](./): Core phases, optional levers, and entry modes
* [Why the RPI Workflow Works](why-rpi): Rationale for phase separation
* [Context Engineering](context-engineering): Why context management matters
* [RPI Workflow Canvas](rpi-workflow-canvas): Follow and steer a session phase by phase beside the chat

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
