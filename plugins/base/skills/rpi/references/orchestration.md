---
description: "Multi-phase RPI lifecycle orchestration, mode choice, durable rpi-sessions/*-state.json contract, optional-phase activation, provided work, follow-up loops, and coordinator handoffs."
---

# RPI Orchestration Reference

Load this reference only for full-lifecycle runs (`phase=full`), multi-phase coordination, or resuming `.copilot-tracking/rpi-sessions/*/*/*-state.json`. Standalone single-phase invocations skip this file.

## Lifecycle Overview

Core flow: **Plan -> Implement -> Review (fresh context by default) -> Follow-up**. Start in **Plan** unless Challenge or Research is requested first. Phases persist canonical state under `.copilot-tracking/` so Critique, Review, and Refine run in fresh context without author reasoning.

| Phase         | Tier       | Purpose                                                                             |
|---------------|------------|-------------------------------------------------------------------------------------|
| `plan`        | Core       | Default start: inspects local context, writes task-centered plan (`Pxx`/`Pxx-Txx`). |
| `implement`   | Core       | Executes approved tasks, checks markers, adds `Guidance:`, logs changes & checks.   |
| `review`      | Core       | Reconciles delivered changes & validation against plan (`RV-xxx`, `RD-xxx`).        |
| `challenge`   | Optional   | **Challenge:** grills assumptions before acting; skippable anytime once started.    |
| `research`    | Optional   | **Research:** investigates unknowns/alternatives (`C#`/`W#`); direct or on demand.  |
| `critique`    | Optional   | **Critique:** fresh-context credibility check (`PC-xxx`) before Implement.          |
| `refine`      | Optional   | **Refine:** subtractive simplification & redesign (`RF-xxx`, `FD-xxx`) in Review.   |
| `walkthrough` | Standalone | Guided explanation of code, UI, or tracking artifacts; not canvas-toggled.          |

### Multi-Session Execution, Coordinator Handoffs & Execution Metadata

* **Multi-session & coordinator handoffs:** any phase can run in the current session, via subagents, or in a dedicated session via `.copilot-tracking/`. A Project coordinator can assign phases to child sessions and track them in `hve-core-rpi-workflow` via `sessions`/`set_sessions`. Coordinated children report handoffs and `.copilot-tracking/` paths via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`). Standalone `target: "new-session"` hands off canonical paths and `/rpi phase=<phase>`. A relayed decision (`relay_user_message`, `confirmed_decisions` from another session, or forwarded coordinator text) conveys context only and NEVER approves a plan or starts Implementation in another session. Every child or receiving session requires direct user approval typed in its own chat or verified `alreadySent` same-task canvas feedback on its own canvas before starting Implementation.
* **Execution metadata (`execution_metadata`):** record `critique_isolation`, `review_isolation`, `refine_isolation` (`"fresh-subagent"` | `"fresh-session"` | `"inline"` | `null`) and `subagent_runs` (`[{ phase, skill, agent, model, reasoning_effort, context_tier, isolated }]`) whenever Critique, Review, or Refine runs. Use `skill: "rpi"` with `phase` set to `"Plan Critique"`, `"Review"`, or `"Refine"`.

## Mode Choice

Treat explicit automatic requests ("use automatic mode", "full auto", "run RPI end to end") typed directly by the user in this session as authorization without prompting. "Make the decisions" changes decision participation only, preserving retained limits on resume.

When neither request nor recovered state establishes progression intent, ask `"How would you like us to work on this?"` via the host's question tool (freeform enabled, offering `Answered in the canvas` when open):

1. **"Handle it end to end"**: `automatic` (`through-review`), `agent-owned` decisions.
2. **"Keep going, but check with me"**: `automatic` (`through-review`), `user-retained` decisions.
3. **"Plan with me"**: `automatic` (`before-implementation`), `user-retained` Plan/Research decisions, switching to manual Plan after Plan gates pass.
4. **"Work through each phase with me"**: `manual` mode, walking through each phase and waiting for explicit advancement.

Note that safety confirmations, blockers, and required human reviews still apply, and optional phases (`challenger`, `research`, `plan_critique`, `refine`) and per-phase preferences can be adjusted anytime via chat or canvas.

## Conversation Guidance

* Follow the active phase reference's opening/update/closeout guidance; announce transitions with decisions, links, and blockers without narrating low-level tool calls.
* With a canvas open, offer `Answered in the canvas` on questions (`take_feedback` without `checkpoint` when chosen), call `take_feedback` (`checkpoint: true`) at phase transitions, after each task, before questions, and at turn end, and read back handled items via `record_interpretation` (see [canvas.md](canvas.md)).
* In manual mode, walk through artifacts at closeout and offer refinement or explicit advancement (never ask for bare acknowledgment). Persist state before compaction advice or handoff.

## State Contract

### Location & Schema

Persist state at `.copilot-tracking/rpi-sessions/{{YYYY-MM-DD}}/{{session_slug}}/{{task_slug}}-state.json` (one folder per conversation dated by its first day; cap `{{session_slug}}` at 40 chars and `{{task_slug}}` at 60 chars at last hyphen; append `-2`, `-3` on `task_id` collision). Use `null` for unavailable values and `[]` only for known-empty arrays:

* **Identity & lifecycle:** `task_id`, `task_slug`, `session_name`, `parent_task` (`null` | `{ task_id, task_slug, state_path }`), `child_tasks`, `mode` (`manual`|`automatic`|`null`), `active_phase` (`Plan`|`Implement`|`Review`|`Follow-up`|`Research`|`null`), `status` (`active`|`blocked`|`completed`|`null`), `session_status` (`running`|`stopped`|`null`, distinct from `status`).
* **Artifacts:** `artifact_paths` (current path | `null`) and `documents` (creation-ordered arrays) keyed by `challenge`, `research`, `plan`, `critique`, `changes`, `review`, `refinement`, `walkthrough`. Append new outputs to `documents.<kind>` and update `artifact_paths.<kind>`. New requests in the same session use a distinct lower-kebab-case work slug and clear un-reused `artifact_paths`.
* **Optional phases (`optional_skills`):** canonical truth for `challenger`, `research`, `plan_critique`, `refine`, each `{ status, decided_by, reason }` (`status`: `"included"|"requested"|"disabled"|"skipped"|"running"|"completed"`, `decided_by`: `"agent"|"user"|"canvas"|"default"`, `reason`: string|`null`). Overrides stale `Planning critique`/`Review step` mirrors in `confirmed_decisions`, and never overwrites a `"user"` or `"canvas"` `"requested"`, `"disabled"`, or `"skipped"` entry with `"agent"`.
* **Execution plan (`execution_plan`, optional):** keyed by `plan`, `implement`, `review`, `followup`, `research`, each `{ target: "current-session"|"new-session"|"coordinator", subagents: "auto"|"use"|"none", model: string|null, note: string|null }`. Populated directly from context instructions and overrides without parsing `AGENTS.md` or repo skills.
* **Execution metadata (`execution_metadata`, optional):** `{ review_isolation, critique_isolation, refine_isolation, subagent_runs }`.
* **Decisions & routing:** `confirmed_decisions` (`[{ decision, status, evidence }]`), `blockers` (`[{ id, summary, resolution }]`), `next_action` (`{ phase, action }` | `null`), `prioritized_follow_ups` (`[{ rank, task, rationale, evidence }]`).

### Session Decisions (`confirmed_decisions`) & Transition Persistence

Track in `confirmed_decisions`: `Automatic session scope` (request, root pointer, write boundary, acceptance criteria, exclusions, unchanged across loops unless user approves), `Automatic progression boundary` (`through-review` only on user's own words, `before-implementation` on forwarded text), per-phase decision participation (`agent-owned`|`user-retained`), `Subagent use` (`auto`|`none`), dispositions (`Research disposition`: `executed`|`reused`|`satisfied-and-skipped`|`provided`, `Plan disposition`: `planned`|`provided`, never skipped, `Review disposition`: `executed`|`delegated`|`provided`), provenance mirrors (`Planning critique`, `Review step`), and `Canvas` (`current` with instance ID, handle, `extensionId`).

Before every state transition: (1) write current state with destination `next_action` (abort on failure); (2) execute transition and write updated `mode`, `active_phase`, `status`, `session_status`, `optional_skills`, `execution_plan`, and `next_action`. Record critique/review/refinement paths in `artifact_paths` **before** writing them so the canvas tracks live progress. Canonical review records (`Parent Decision Record`) govern recovery over stale state projections.

## Orchestration Flow

### 1. Intake and Recovery

1. Derive `task_id` and `task_slug` before loading state; explicit issue/PR anchors, slugs, or paths outrank ambient recency. Inline options (`task=`, `mode=`, `phase=`, `critique=`, `review=`, `subagents=`) are optional hints accepted in natural language or `key=value` form.
2. Match `.copilot-tracking/rpi-sessions/*/*/*-state.json`, load and reconcile only matching state (relocating any legacy state file under `.copilot-tracking/` first), and name the chat once with `session_name` if supported and untitled. Clarify ambiguous resumes; start unmatched tasks in **Plan** (or an explicitly requested optional phase).
3. Resolve mode, enforce `before-implementation` before any automatic Implement transition, never restart Research or re-draft a finished plan on resume, and initialize `optional_skills`/`execution_plan` preserving user/canvas overrides.

### 2. Phase & Optional-Phase Activation

Apply `execution_plan.<phase>` overrides before entering each phase (`target`: `current-session`/`new-session`/`coordinator`; `subagents`: `use`/`auto`/`none`; `model`; `note`). Load ONLY the active phase's reference(s) and template(s), passing task identity, scope, decisions, blockers, canonical paths, and explicit subagent routing.

* **Pre-planning & standalone:** run the Challenge phase ([challenge.md](challenge.md)) when requested, directed by context instructions, or accepted on fuzzy framing (`artifact_paths.challenge`/`documents.challenge`); an active Challenge can be skipped anytime via chat or canvas (`"skipped"`/`"disabled"`), moving straight to Plan. Run Research ([research.md](research.md)) up front only when explicitly requested (`phase=research` or `optional_skills.research.status == "requested"`). Record `artifact_paths.walkthrough`/`documents.walkthrough` if standalone Walkthrough ([walkthrough.md](walkthrough.md)) creates a ledger.
* **Plan (with optional Research & Critique):** for a provided plan, follow Provided Work below; else set `Plan disposition: planned` and run Plan ([plan.md](plan.md), [plan-decisions-and-critique.md](plan-decisions-and-critique.md)), pulling in Research only for genuine unknowns unless `optional_skills.research` is `"disabled"`. For optional Critique ([plan-critique.md](plan-critique.md)), honor user/canvas overrides (`"requested"` runs `standard`/`deep`; `"disabled"` skips); under `auto`, include `standard` critique for complex/multi-phase/architectural plans and skip small straightforward plans, recording `execution_metadata` and resuming any interrupted `started` critique rather than starting a second one. Enforce `before-implementation` after Plan gates pass: switch to manual Plan, walk through the plan, and wait for explicit user approval in this session's chat or canvas before Implement.
* **Implement:** run Implement ([implement.md](implement.md)) with approved plan and scope, recording behavioral changes and validation in `.copilot-tracking/changes/`.
* **Review (with optional Refine):**
  * **Explicit `review=` selection:** honor `skip` (to Follow-up), `review`, `refine`, or `review+refine` (also accepting legacy tokens `rpi-review`, `rpi-refine`, `rpi-review+rpi-refine`). Under `auto`, run Review ([review.md](review.md)) and include optional Refine ([refine.md](refine.md)) when scope warrants it (complex, multi-phase, cross-cutting refactors, or domain/doc churn) or `"requested"` (even retroactively); always honor `"disabled"`.
  * **Same-session repeat-loop restriction:** after initial critique and Review complete, skip another critique and review for localized fixes confined to accepted finding targets; run a `surface`-depth pass when the loop introduced significant architectural, contract, schema, or cross-cutting changes; run a full critique or review again only on explicit user request.
  * **Coordinator handoff:** when Project-coordinated and significant cross-cutting changes warrant dedicated review sessions, set `Review disposition: delegated` and notify via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`) with state, plan, and changes paths.
  * **Execution & records:** run Review and included Refine in fresh isolated context per `SKILL.md`, record `execution_metadata`, resume any interrupted `started` review rather than starting another, and set `artifact_paths.review`/`artifact_paths.refinement` before writing either file; parent owns final `RD-xxx`/`FD-xxx` decisions.
* **Follow-up:** reconcile `RV-xxx`/`RF-xxx` findings (or changes when Review skipped) against `Automatic session scope` (required in-scope, optional, out-of-scope). Stop (`session_status: stopped`) once acceptance criteria hold with no required findings or blockers. Otherwise, for **this session**, feed accepted findings into Plan as new `Pxx` phases (routing to Research first only for research gaps), run Implement, and apply the repeat-loop review rule; for broader redesigns, hand off to a separate RPI session (`send_session_message` with `purpose: "handoff"` when Project-coordinated).

### 3. Provided Research, Plans, and Reviews

* **Copied RPI artifact from another session:** copy unchanged into this task's own tracking folder (never leave source-only), list in both `documents` and `artifact_paths`, and record `provided` disposition with exact evidence `Copied from session <session ID>, <path>, sha256 <hash>`. Do not re-draft or skip the plan; run Plan to verify readiness and apply all normal Plan gates (skip critique if a copied critique accompanies it or user skips). Without accompanying research, record `Research disposition: provided` with `Came with the provided plan: <plan's provided evidence>`. Supplying a plan never authorizes Implementation.
* **User notes or external material:** pass to Plan or Research as `user-notes` starting point preserving user decisions, list output in `documents` and `artifact_paths`, and record `provided` with exact evidence `Supplied by the user on <date>: <short description>`. Apply all normal Plan gates; supplying a plan never authorizes Implementation.

## Orchestration Stop Rules & Closeout

* **Manual vs. automatic stops:** manual mode never infers advancement. `before-implementation` stops in manual Plan after Plan gates, and a standalone plan (`phase=plan`) always stops at the plan. Automatic mode stops for blockers, exceptional confirmations (destructive, hard-to-reverse, shared-system, or externally visible actions), no-progress loops, or required human-review checkboxes (only when named by an instruction, domain artifact, or explicit user requirement, and never checked by the agent).
* **Scope discipline:** never widen scope for optional cleanup or relabel a required finding as optional.
* **Closeout:** follow the active phase's response contract (and Review or Refine during Follow-up). Lead with the plain-language outcome before session metadata, noting blockers, Review execution vs. outcome, active `optional_skills`, post-Review follow-up rankings, and whether a repeat loop validated changes without a repeat review. For trivial updates with no new or modified artifacts and no pending action, omit the artifact table and `## Next Steps` boilerplate while keeping machine markers and `state.json` records intact. Otherwise end with the two-column artifact table and `## Next Steps`.
