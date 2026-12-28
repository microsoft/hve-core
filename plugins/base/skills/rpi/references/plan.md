---
description: "Plan phase protocol: workflow, artifact paths, section order, formatting conventions, markers, executive summary, implementation updates, and change-map rules."
---

# RPI Plan Reference

Read alongside [plan-decisions-and-critique.md](plan-decisions-and-critique.md) (phase/task blocks, BRD/PRD/ADR business-source citations, decision walkthroughs, openings, on-demand research, and independent critique). Copy [../templates/implementation-plan.md](../templates/implementation-plan.md) for the primary plan artifact.

## Goal

Produce one implementation-ready, human-readable Markdown plan at `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md` with no `applyTo` frontmatter. Lead with `## Executive Summary` and `## Phase Checklist` (including the change map) so readers immediately see what changes and in what order; keep decisions, readiness, requirements, risks, sources, and critique disposition below. Keep implementation context inside the task that consumes it.

## Flow

1. **Establish scope and inspect directly (Plan-first):**
   * Resolve task identity and build `## User Decisions and Requirements` from the user's request, workspace files, supplied drafts/issues, and any prior research. Inspect local code, configs, tests, and relevant BRD/PRD/ADR sources directly—do not require an up-front Research pass when local inspection answers the questions.
   * **Provided plans:** when the user supplies draft notes, build the plan around them preserving their decisions. When another session provides a canonical plan copy, keep its content and IDs, verify readiness and open decisions, apply the critique rule below, and revise it only if the user asks.
   * **New requests in an existing session:** create a new plan named with a distinct lower-kebab-case work slug (continuing `Pxx`, `Pxx-Txx`, `D#`, `FR-`, and `NFR-` numbering across the session) so earlier plans stay intact.
   * **Follow-up loops from Review/Refine:** append new `Pxx` phases to the active plan continuing `Pxx`/`Pxx-Txx` numbering, keep completed phases checked, cite originating `RV-xxx`/`RF-xxx` IDs in `Requirements:` and `References:`, and update the `After` change map tags.
2. **Pull in Research on demand (optional):**
   * Run the Research phase ([research.md](research.md), [research-waves.md](research-waves.md)) only when planning hits genuine unknowns: missing contracts/evidence for requirements or dependencies, speculative architectural trade-offs, or external specs/APIs that local inspection cannot settle. When coordinated by a Project (or `execution_plan.research.target == "coordinator"`), report the needed parallel research and canonical `.copilot-tracking/` paths to the coordinator via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`) so it can dispatch dedicated research session(s). In a standalone session when `execution_plan.research.target == "new-session"`, hand off canonical `.copilot-tracking/` paths and `/rpi phase=research` directly to the user.
   * If `optional_skills.research` is `disabled` by user/canvas override, do not run Research; record the evidence gap as a blocker or open risk instead.
3. **Draft the task-centered plan:**
   * Persist initial planning state in the plan sections, then send the concise `RPI Plan` opening from [plan-decisions-and-critique.md](plan-decisions-and-critique.md).
   * Structure phases and tasks with `<!-- rpi:phase id=Pxx -->` and `<!-- rpi:task id=Pxx-Txx -->` markers. Give every phase `Goals:`, `Dependencies:`, and `Changes in the map:`. Give every task `Goals:`, `Requirements:` (citing `FR-nnn`, `NFR-nnn`, `Research F#/D#`, and BRD/PRD/ADR sources per [plan-decisions-and-critique.md](plan-decisions-and-critique.md)), `Details:`, `References:`, and `Dependencies:`. Leave verification mechanics and local judgment to implementation; do not add per-task status/acceptance blocks.
   * Initialize `## Follow-Up Items` for out-of-scope discoveries.
   * When planning extensions or parallel lookups help and `subagents` permits them, dispatch independent `general-purpose` (or explicitly designated) subagents with explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md`. The primary planner authors the complete plan.
4. **Resolve material decisions:**
   * Apply clear confirmed direction directly. For unresolved rows in `Planning Decisions and Feedback` (`D1`, `D2`, ...):
     * `user-owned` / `user-retained`: present plan and evidence links, explain choices, trade-offs, and recommendation in plain language, and ask one related decision group at a time via the host question tool (offering `Answered in the canvas` while a canvas shows the session). Persist answers before continuing.
     * `agent-owned`: choose evidence-backed options from confirmed direction and trade-offs; record unsupported material choices as blockers rather than guessing.
5. **Add the Change Map:**
   * Once phases stabilize, add `### After` under `## Phase Checklist` (plus `### Before` only when connections change or parts are removed) following [Change map](#change-map), and align each phase's `Changes in the map:` line. Plans touching only one or two parts with no connection changes replace the diagram with one concise sentence.
6. **Optional Independent Critique (`phase=critique`):**
   * Resolve critique disposition and record setting + provenance in `## Critique Disposition` and session `optional_skills.plan_critique`:
     * Honor explicit user or canvas overrides first: `requested` (`standard` or `deep`) runs critique; `disabled` (`skip`) skips it. A skipped critique leaves an otherwise complete plan `Ready` (`Critique: skipped`).
     * Under `auto` (default): include `standard` critique for complex, multi-phase, or architectural plans; skip critique for small, straightforward single-phase plans (recording rationale so the user can still request one via chat or canvas). Plan updates and new `Pxx` follow-up phases do not trigger another critique unless requested.
   * **Readiness and interruption recovery:** when critique runs, record status `started` and set `artifact_paths.critique` before running Critique ([plan-critique.md](plan-critique.md), in fresh isolated context by default per `SKILL.md`, or inline when `subagents=none` or dispatch is unavailable). `Planning Readiness` stays `Not ready` whenever a selected critique ends `started`, `Not produced`, `Partial`, `Blocked`, or with verdict `unavailable`, or while blocking findings remain open. Never relabel a failed critique as skipped or optional, and never substitute author self-review for failed fresh-context lenses. On resume, rerun an interrupted `started` critique once automatically rather than starting a second one (see [plan-decisions-and-critique.md](plan-decisions-and-critique.md#running-the-critique) for same-kind vs. different-kind rerun limits). Resume after missing lenses are recovered or the user explicitly changes the requirement (such as switching to `subagents=none` inline self-review or skipping critique where allowed).
   * Dispose of findings in `## Critique Disposition`: resolve every Critical and High finding one finding (or coupled group) at a time, apply small/simplifying Medium/Low fixes or accept as residual risk, and route significant/divergent user decisions through Resolve material decisions. Confirmed user direction outranks critique advice. Synchronize `## Executive Summary` before finalizing.
7. **Finalize and hand off:**
   * Ensure `Planning Readiness and Next Step`, `## Executive Summary`, and `## Critique Disposition` are reconciled and consistent. Implementation owns creating `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`.

## Inputs

* Task context, requirements, and any existing plan, research, draft, or decisions
* Decision participation: `user-owned`, `agent-owned`, or `user-retained`
* Critique setting: `auto` (default), `standard`, `deep`, or `skip` (plus optional `critique-effort` override)
* Subagent use: `auto` (default) or user direction (`none`, etc.)

## Artifact paths

Use one date and one lower-kebab-case name across a piece of work's durable artifacts (the task slug for initial work, or a distinct descriptive work slug for a later request in the same session):

* `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md`
* `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md`
* `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md`
* `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`
* `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`
* `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`

Planning creates or revises only the plan and critique artifacts unless on-demand research is needed. A follow-up critique of the same plan uses a numbered suffix (`{{task_slug}}-plan-critique-2.md`). When accepted `RV-xxx` or `RF-xxx` findings return in a repeated loop, append new `Pxx` phases continuing `Pxx`/`Pxx-Txx` numbering while keeping completed phases checked. For a new request in an existing session, create a new plan named for that work and continue `Pxx`, `Pxx-Txx`, `D#`, `FR-`, and `NFR-` numbering across the session so every ID stays unique.

## Artifact audience and order

Sections appear in this order so readers see what changes and how it is sequenced before supporting detail:

1. `## Task Metadata`
2. `## Executive Summary` with `### What You May Not Know`
3. `## Phase Checklist` (change map, then `Pxx` phases with `Changes in the map:` lines and `Pxx-Txx` tasks)
4. `## User Decisions and Requirements`
5. `## Planning Readiness and Next Step`
6. `## Goals`, `## Scope and Non-Goals`, `## Functional Requirements`, `## Non-Functional Requirements`, `## Risks and Open Questions`, `## Dependencies`, and `## Sources` (included when non-empty)
7. `## Critique Disposition`, `## Artifact Self-Check`, `## Follow-Up Items`, and `## Handoff`

Keep each fact in one canonical section. Each task's `Requirements:` block cites `FR-nnn`/`NFR-nnn` and business sources rather than restating them; open decisions, risks, and questions live in their tables naming affected `Pxx-Txx` tasks.

## Formatting conventions

* Wrap code, commands, symbols, options, and not-yet-created paths in backticks (`npm run lint:ps`, `--json`).
* Link existing files and folders with workspace-relative link text and paths relative to the plan file (from `.copilot-tracking/plans/{{YYYY-MM-DD}}/`, repository files are three levels up and sibling tracking files are two levels up). Convert backticked paths to links once created.
* Never use `#file:` directives or line-number references.

These formatting rules apply to both the plan and the changes record maintained by Implement.

## Identity and markers

Use one stable task ID throughout the artifact set, placing `<!-- rpi:phase id=Pxx -->` and `<!-- rpi:task id=Pxx-Txx -->` immediately before their headings:

```markdown
<!-- rpi:phase id=P01 -->
### [ ] P01: Establish the change

<!-- rpi:task id=P01-T01 -->
#### [ ] P01-T01: Update the primary artifact
```

Navigate by task ID, marker, and heading.

## Executive summary

Place `## Executive Summary` directly after `## Task Metadata` with plain-language bottom line, why it matters, execution status, readiness, confidence/uncertainty, and `### What You May Not Know` for non-obvious dependencies, risks, or constraints. Synchronize `## Executive Summary` after every material plan change, user decision, or critique revision; summary synchronization is a readiness condition.

## Implementation-time updates and follow-up items

When Implement updates the plan, reconcile Confirmed User Direction (only if intent changed), affected task blocks, markers, dependencies, the change map's tags and `Changes in the map:` lines, and `## Executive Summary`, removing superseded active text. A significant or divergent change to requirements, scope, architecture, safety, or dependencies requires a user decision before dependent work resumes.

Implementation may add a concise `Guidance:` block directly after a later task's `Details:` pointing to APIs, contracts, helpers, fixtures, or paths created by earlier work:

```markdown
Guidance:
* Consider using the contracts added under `scripts/plugins/contracts/`.
* Extend `Get-PluginSyncSummary` in `scripts/plugins/Sync-PluginManifest.ps1` rather than adding a second builder.
```

Initialize `## Follow-Up Items` before `## Handoff` with `* None`. Log out-of-scope discoveries there with rationale and owner; keep them outside active `Pxx`/`Pxx-Txx` completion claims.

## Change map

The change map is the picture of the plan under `## Phase Checklist`: an `### After` diagram of the result of all phases, and a `### Before` diagram only when the plan changes how parts connect. Draw it once the phases are stable, before the critique runs, so a reader sees what changes, where it lands, and how the changed parts connect without reading every task.

A plan that changes one or two parts and no connections needs no map. Under `## Phase Checklist`, write one sentence naming those parts instead, such as `No change map: this plan changes only Build-Manifest and its tests.`, and keep each phase's `Changes in the map:` line.

### What the map shows

* Answer one question: what the plan changes, and how the changed parts connect to the code around them.
* Show the parts the plan adds, changes, or removes, and only the unchanged parts they connect to directly. Leave out parts that neither change nor touch a change.
* Keep the map to at most about 10 parts and 4 boxes. When more would change, make each part coarser, such as one module or folder, and leave the detail to the phases and tasks.
* People, services, and input files that are not code may sit outside any box.

### Arrows

* Point each arrow from the part that acts to the part it acts on: a caller to what it calls, a reader to what it reads, a writer to what it writes.
* Label every arrow with an active verb phrase, such as `saves drafts to` or `reads`. A passive label, such as `read by`, means the arrow points the wrong way.
* Use solid arrows (`-->`) for code and data, and dotted arrows (`-.->`) only for tests and docs that check or describe a part.
* Do not give arrows IDs, as in `e1@-->`. Mermaid 11 accepts them, but Mermaid 10 rejects the whole diagram, GitHub does not publish which version it runs, and the RPI Workflow canvas does not read them.

### Boxes and direction

* Group parts in boxes for where each change lands: the folder, module, file, or document a reader would open. Title each box with its workspace-relative path in `<code>`; a class box names its file too. A long path may be shortened from the left to the part a reader would search for, such as `<code>rpi-workflow/ui/</code>`, as long as every box title in the map stays unique.
* Order boxes as layers, so arrows run from one box to the next: callers first, then what they use.
* Use `flowchart LR` by default, with callers to the left of what they use. Use `flowchart TB` only when the boxes form stacked layers, each holding several parts under a short title: Mermaid puts each box title at the top of its box, where top-to-bottom arrows and their labels arrive.
* When an arrow, a label, or a part covers a box title in the preview, try the other direction and keep whichever reads more clearly.
* Use one level of boxes by default. Use a second level, such as a folder holding files or a file holding classes, only when a complex plan reads better with it, and never a third.
* Declare each part inside its box, and write every arrow after the last box, so Mermaid and the RPI Workflow canvas place each part in the same box.

### Labels and tags

* In After, a new or changed part has a bold name, then one short clause saying what it does after the change, then a tag line. In Before, a changed or removed part has a bold name and its tag line, with no clause.
* A tag line names the change and the phases that make it: `new · P01`, `changed · P01, P03`, or `removed · P02`. A new box has a tag line under its title, such as `new file · P01`; write `class`, `module`, `folder`, or `document` in place of `file` when that fits.
* A part that stays the same has its plain name, with no bold, clause, or tag.
* Write code names, such as files, functions, classes, and settings, in `<code>`. Never put a backtick inside a label: Mermaid wraps formatted labels in backticks, so one inside ends the label early and stops the whole diagram from rendering.
* Keep each line to a few words, and leave explanation to the walk-through and the tasks.

### Before and After

* `### After` shows the intended result of all phases, not an intermediate state. Tag new and changed parts, keep the unchanged parts they connect to, and leave out removed parts and obsolete arrows.
* Add `### Before`, above After, only when the plan changes how parts connect: it removes a part or a connection, or replaces one path with another. Draw only the parts that change and the parts they connect to, in After's boxes with After's part IDs. Tag the parts the plan changes or removes, and leave out the parts it adds.
* When parts change in place and their connections stay the same, leave Before out: After's clauses and marks already show the difference. Greenfield work has After alone.
* Keep Before anchored to pre-change evidence; correct it only when evidence about that baseline or the approved comparison scope changes, not as tasks complete. Label unknown state and record any decision-critical evidence gap rather than inventing a baseline. Keep After and the tags current when phases or tasks change.

### Captions, key, and walk-through

* Start each diagram with an `accTitle:` line naming the view and what it covers, such as `After: drafts stay on the device and sync through an outbox`, then an `accDescr:` line with one sentence describing the picture. The RPI Workflow canvas uses them as the caption and description.
* Under After, add a one-line key naming the arrow rule and the marks the map uses, then two or three sentences that walk the main path in arrow order, naming the changed parts and the phases that make them. The RPI Workflow canvas shows the walk-through under the map.

The full key reads `Key: arrows point from a part to what it uses; dotted arrows, tests and docs; dashed border, new; thick border, changed; dotted border, removed, in Before only; each tag names the phases that make the change.` Leave out the words for anything the map does not use.

### Marks

Mark changes with borders, never colors, using exactly these classes:

```text
classDef new stroke-dasharray: 6 4,stroke-width:2px
classDef changed stroke-width:3px
classDef removed stroke-dasharray: 2 3,stroke-width:2px
```

Apply `new` to new parts and new boxes, `changed` to changed parts, and `removed` to removed parts in Before. Do not add fills, text colors, fonts, an `%%{init}%%` line, or front matter. Without fills, every part keeps the renderer's light, dark, or high-contrast theme colors, and a diagram-level `fontFamily` makes Mermaid 11 and 12 draw labels in a serif fallback font. The tag words carry each mark's meaning for screen readers and forced colors, where a border style alone may not show. Conversational decision diagrams follow the same marks and likewise set no fills or fonts.

### Check the map

Before the critique, check each diagram and fix it until every answer is yes:

1. Does it answer the one question its `accTitle` names?
2. Does it hold at most about 10 parts and 4 boxes, with unchanged parts only where a changed part connects to them?
3. Does every arrow have an active verb, and does every arrow point from the part that acts?
4. Do arrows run from box to box in one direction, apart from tests and docs?
5. In After, does every new and changed part have a bold name, one short clause, and a tag naming real phases? In Before, does every changed and removed part have a bold name and such a tag?
6. Does Before appear only because connections change?
7. Do the key and the walk-through follow After?
8. When a preview is available, such as the VS Code Markdown preview, do labels, box titles, marks, and arrows read in light and dark without overlapping? Otherwise record that rendering was not checked.

### Phase lines

Phases carry no diagram of their own. After each phase's `Dependencies:` block, add a `Changes in the map:` line that names, in plain words, the parts the phase adds, changes, or removes. Those are the parts whose tags name the phase; keep the line and the tags in step.

### Example change map

An illustrative map for a plan whose P01 adds a summary class in a new file and changes `Build-Manifest` to use it, and whose P02 removes the legacy summary writer and updates the sync tests. P02 removes a part and its connection, so the map has a Before:

```mermaid
flowchart LR
    accTitle: Before: plugin sync calls a legacy summary writer
    accDescr: The sync tests check the sync script, which writes the manifest and calls a legacy summary writer.
    subgraph tests["`<code>scripts/tests/plugins/</code>`"]
        test["`**<code>Sync-PluginManifest.Tests.ps1</code>**
        changed · P02`"]
    end
    subgraph sync["`<code>scripts/plugins/Sync-PluginManifest.ps1</code>`"]
        build["`**<code>Build-Manifest</code>**
        changed · P01`"]
        legacy["`**<code>Write-LegacySummary</code>**
        removed · P02`"]
    end
    manifest["`<code>plugin.json</code>`"]
    test -.->|checks| build
    build -->|writes| manifest
    build -->|calls| legacy
    classDef changed stroke-width:3px
    classDef removed stroke-dasharray: 2 3,stroke-width:2px
    class build,test changed
    class legacy removed
```

```mermaid
flowchart LR
    accTitle: After: plugin sync builds its summary with a new class
    accDescr: The sync tests check the sync script, which writes the manifest and builds its summary with a new PluginSyncSummary class.
    subgraph tests["`<code>scripts/tests/plugins/</code>`"]
        test["`**<code>Sync-PluginManifest.Tests.ps1</code>**
        covers the summary
        changed · P02`"]
    end
    subgraph sync["`<code>scripts/plugins/Sync-PluginManifest.ps1</code>`"]
        build["`**<code>Build-Manifest</code>**
        builds the summary
        changed · P01`"]
    end
    subgraph summary["`<code>scripts/plugins/PluginSyncSummary.psm1</code>
    new file · P01`"]
        cls["`**<code>PluginSyncSummary</code>**
        holds the summary
        new · P01`"]
    end
    manifest["`<code>plugin.json</code>`"]
    test -.->|checks| build
    build -->|writes| manifest
    build -->|builds the summary with| cls
    classDef new stroke-dasharray: 6 4,stroke-width:2px
    classDef changed stroke-width:3px
    class summary,cls new
    class build,test changed
```

Key: arrows point from a part to what it uses; dotted arrows, tests and docs; dashed border, new; thick border, changed; dotted border, removed, in Before only; each tag names the phases that make the change.

The sync tests check `Build-Manifest`, which writes `plugin.json` and now builds its summary with the new `PluginSyncSummary` class (P01). `Write-LegacySummary` goes, and the tests cover the summary instead (P02).

In this example, P01's line reads `Changes in the map: Build-Manifest, and the new PluginSyncSummary class in its own file`, and P02's reads `Changes in the map: removes Write-LegacySummary and updates the sync tests`. If the plan kept `Write-LegacySummary` and only changed `Build-Manifest` in place, the map would have After alone.

## Phase Constraints, Stop Rules & Handoff

* **Do not implement production changes in Plan.** Never auto-implement after planning on a standalone call.
* **Keep `## Follow-Up Items` outside active `Pxx`/`Pxx-Txx` completion claims.**
* **Stop rules:** stop as `Blocked` if requirements or a decision-critical evidence gap cannot be resolved responsibly without guessing; stop as `Revise` if blocking critique findings remain open, or if a reverted correction, oscillating findings, or recurring required findings show no material progress (even without a follow-up critique).
* **Handoff & Final Response:**
  * Standalone (or when `execution_plan.implement.target == "new-session"`): do not start Implement; advise `/rpi phase=implement` with the plan path and expected changes-record path when ready, or state the blocker/no-handoff reason.
  * Active automatic RPI session (or Project-coordinated session): return the ready plan and critique disposition so orchestration applies `before-implementation`, transitions to Implement, or hands off to a dedicated implementation session.
  * Summarize the plan outcome, readiness, key decisions/trade-offs, optional critique/research status, and open blockers plainly. Render the two-column artifact table (`| [workspace/relative/path](workspace/relative/path) | Description |`) immediately before `## Next Steps`. Advise `/compact` only when stale context outweighs useful state, naming retained pointers.
