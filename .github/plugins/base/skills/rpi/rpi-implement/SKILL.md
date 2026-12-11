---
name: rpi-implement
description: "Execute approved RPI plan tasks, update plan checkboxes and Guidance pointers, and record behavioral changes and validation in .copilot-tracking/changes/. Use when an approved plan is ready to implement or resume."
argument-hint: "[plan=...] [phase=...] [task=...] [subagents={auto|none}]"
license: MIT
user-invocable: true
---

# RPI Implement

## Goal

Deliver the approved outcome by executing the task-centered plan within the declared scope (`full plan`, `Pxx`, or `Pxx-Txx`). Keep plan checkboxes, `Guidance:` handoffs, and the condensed changes record current on disk so an isolated fresh-context reviewer can verify delivered behavior from `.copilot-tracking/` and `git diff`.

Read [references/implementation.md](references/implementation.md) for the changes-record contract, plan-update classification, Business Alignment rules, and conversation protocol. Use [templates/changes-log.md](templates/changes-log.md) for `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`.

## Flow

1. **Resolve plan and declared scope:**
   * Locate the supplied plan or `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md` and read each in-scope task's `Goals:`, `Requirements:`, `Details:`, `Guidance:`, `References:`, and `Dependencies:`, plus linked files and relevant decision/risk rows.
   * Check `Planning Readiness` and `Critique Disposition`. Implementation does not require a critique (a skipped or absent critique is not a blocker). If the plan is marked Not ready, has open blockers, or has unresolved blocking critique findings, surface them and confirm with the user before implementing affected tasks unless already directed.
   * An implementation-ready plan needs no redundant approval prompt on a direct `/rpi-implement` call; human-review checkboxes apply only when a named instruction, domain artifact, or explicit user requirement mandates one.
2. **Initialize tracking and open:**
   * Create or resume `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md` named like the plan. Bring plan/changes state current, then send the concise `RPI Implement` opening from [references/implementation.md](references/implementation.md).
3. **Execute dependency-ready tasks in plan order:**
   * Start with the first unchecked dependency-ready item in declared scope.
   * **Parallel subagents for file-disjoint work:** when multiple dependency-ready tasks touch disjoint files and `subagents` permits it, dispatch them in one parallel batch and verify each result before checking its marker. Explicitly specify `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to each task's complexity and context size and defaulting to the latest models in the calling model's family; user and repository instructions always override these defaults. Keep dependent or same-file work sequential.
   * After a task's `Requirements:` hold and its behavioral entry is recorded in the changes record, check `[x]` on `Pxx-Txx` immediately. Check `Pxx` only when in scope and every task inside it is checked. Never check markers outside declared scope.
4. **Handle discoveries cleanly:**
   * Classify new information using [references/implementation.md](references/implementation.md): local judgment, implementation-only annotation, follow-up-only item (logged in `## Follow-Up Items`), or plan update.
   * When completed work introduces an API, utility, contract, fixture, or path a later task needs that the plan omitted, add a concise `Guidance:` block directly after that task's `Details:`.
   * Reconcile the Change Map (`After`, `Before` if connections changed, and `Changes in the map:` lines) whenever a plan update adds, splits, merges, renumbers, or removes phases/tasks.
   * Record `## Business Alignment` entries whenever a plan update changes or delivered behavior differs from a cited BRD/PRD/ADR requirement.
   * Ask for the smallest decision-critical user input via the host question tool (offering `Answered in the canvas` while a canvas shows the session) only for unresolved significant or divergent choices, pausing only affected dependent work until recorded. Never trigger a critique from Implement. When coordinated by a Project (or when `execution_plan.<phase>.target == "new-session"`), report mid-implementation planning/research needs or review readiness to the coordinator via `send_session_message` (`purpose: "handoff"`) with canonical `.copilot-tracking/` paths so dedicated sessions can handle them.
5. **Validate and reconcile for fresh-context Review:**
   * Run the checks named in `Requirements:` / `Details:` and record exact commands and results (`Passed`, `Failed`, `Skipped`, or `Unavailable` with reason) in the changes record.
   * Before handoff, reconcile plan markers, completed-work entries, Business Alignment entries, validation results, blockers, remaining active-plan markers (including out-of-scope phases), and follow-up items so an isolated reviewer gets complete truth from disk.

## Inputs

* Approved plan path or task context, plus optional declared scope (`Pxx` or `Pxx-Txx`)
* Prior changes record, critique disposition, and linked references when available
* `subagents`: `auto` (default) or user direction (`none`, etc.)

## Success Criteria

* Dependency-ready tasks execute in plan order; `Pxx-Txx` markers are checked only after changes-record entries exist, and bounded scopes never claim full-plan completion.
* Changes entries describe behavioral/functional outcomes, affected files, and validation (not edit play-by-play) using descriptive headings tied to plan markers.
* Discoveries are properly classified; later tasks receive `Guidance:` pointers when earlier work adds unnamed dependencies; cited business-source divergences carry `Business Alignment` entries.
* Parallel subagent dispatches (when used) specify explicit tool-driven `model`, `reasoning_effort`, and `context_tier` and are verified before checking markers.

## Constraints

* Do not widen active scope; log unrelated discoveries in `## Follow-Up Items`.
* In plans and changes records, wrap code/commands/symbols and not-yet-created paths in backticks; link existing files with workspace-relative link text and paths relative to the artifact; never use `#file:` or line numbers.
* Keep `.copilot-tracking/` references out of production code, comments, docstrings, and commit messages.

## Stop Rules

* Stop as `Blocked` if missing plan details, unresolved dependencies, or an unavailable significant user decision prevent credible progress.
* Stop after a bounded `Pxx` or `Pxx-Txx` scope once its markers, changes entries, and remaining active-plan markers are current.

## Return to Caller

* Report implementation execution status separately from Review readiness, qualified by declared scope, with completed and remaining markers, validation results, blockers, plan updates, Business Alignment summary, and follow-ups.
* Standalone: do not invoke `rpi-review` or `rpi-refine`; advise `/rpi-review` (and `/rpi-refine` when subtractive simplification applies) once Review prerequisites hold, or state why Review is not ready.
* Active automatic `rpi` session: return current artifact paths and scope facts to the orchestrator.
* Render the two-column artifact table (`| [workspace/relative/path](workspace/relative/path) | Description |`) immediately before `## Next Steps`, naming the exact next command, parent action, or blocker step (and advising `/compact` only when stale context outweighs useful state).
