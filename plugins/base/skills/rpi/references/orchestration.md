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

* **Multi-session & child assignment boundaries:** any phase can run in the current session, via subagents, or in a dedicated child session via `.copilot-tracking/`. Keep a dedicated child session distinct from a read-only evidence helper subagent. Every delegated or child assignment MUST declare five boundaries explicitly: task anchor, named phase, permitted write paths, return destination, and explicit stop condition. The parent or coordinator owns any downstream continuation. A child assigned a bounded phase (such as Research) returns its artifact or blocker to the return destination and stops without advancing into Plan, source edits, or external delivery. A Project coordinator can track child sessions in `hve-core-rpi-workflow` via `sessions`/`set_sessions`. Coordinated children report handoffs and `.copilot-tracking/` paths via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`). Standalone `target: "new-session"` hands off canonical paths and `/rpi phase=<phase>`. A relayed decision (`relay_user_message`, `confirmed_decisions` from another session, quoted approval, or forwarded coordinator text) conveys context only and NEVER approves a plan or starts Implementation in another session. Every child or receiving session requires direct user approval typed in its own chat or verified current-revision canvas approval on its own canvas before starting Implementation.
* **Execution metadata (`execution_metadata`):** record `critique_isolation`, `review_isolation`, `refine_isolation` (`"fresh-subagent"` | `"fresh-session"` | `"inline"` | `null`) and `subagent_runs` (`[{ phase, skill, agent, model, reasoning_effort, context_tier, isolated }]`) whenever Critique, Review, or Refine runs. Use `skill: "rpi"` with `phase` set to `"Plan Critique"`, `"Review"`, or `"Refine"`.

## Mode Choice

Treat explicit automatic requests ("use automatic mode", "full auto", "run RPI end to end") typed directly by the user in this session as authorization without prompting. "Make the decisions" changes decision participation only, preserving retained limits on resume. Host Autopilot settings and tool permissions govern runtime execution, never RPI phase authorization. For users wanting per-phase or per-task stops inside Implement, request one named `Pxx` or `Pxx-Txx` scope at a time.

When neither request nor recovered state establishes progression intent for a full lifecycle, ask `"How would you like us to work on this?"` via the host's question tool (always with freeform custom input enabled so the user can describe any custom working style, plus `Answered in the canvas` when open):

1. **"Handle it end to end"**: `automatic` (`through-review`), `agent-owned` decisions (full automatic RPI iterations and loops).
2. **"Keep going, but check with me"**: `automatic` (`through-review`), `user-retained` decisions (automatic progression while checking material decisions with the user).
3. **"Plan with me"**: `automatic` (`before-implementation`), `user-retained` Plan/Research decisions, switching to manual Plan so the user reviews and iterates on the plan until giving direct approval for Implementation.
4. **"Work through each phase with me"**: `manual` mode, working in lockstep with the user through each phase and decision, waiting for explicit advancement.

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

1. Derive `task_id` and `task_slug` before loading state. Explicit issue/PR anchors, slugs, or paths outrank ambient recency. Inline options (`task=`, `mode=`, `phase=`, `critique=`, `review=`, `subagents=`) are optional hints accepted in natural language or `key=value` form.
2. Match `.copilot-tracking/rpi-sessions/*/*/*-state.json`, load and reconcile only matching state (relocating any legacy state file under `.copilot-tracking/` first), and name the chat once with `session_name` if supported and untitled. Clarify ambiguous resumes, and start unmatched tasks in **Plan** (or an explicitly requested optional phase).
3. **Conservative resume boundary check:** before honoring a saved `next_action`, compare current user intent with task identity, original progression boundary, and canonical records (`Parent Decision Record`, plan readiness, and latest critique/review records). When authorization for the saved next phase is missing, ambiguous, or unverifiable, hold at the earlier bound and at latest `before-implementation` (never starting Implement from a generic resume or stale `next_action`). Preserve completed work and explicit user limits. Honor current `optional_skills` over stale `confirmed_decisions` mirrors. When only legacy inputs exist, interpret `Review step: run` as `review+refine` and normalize legacy tokens (`rpi-review`, `rpi-refine`, `rpi-review+rpi-refine`). Never infer a skip, `subagents=none`, or external publication consent from silence. Use existing decisions and `next_action` rather than migrating every historical file. Never restart Research or re-draft a finished plan on resume, and initialize `optional_skills`/`execution_plan` preserving user and canvas overrides.

### 2. Phase & Optional-Phase Activation

Apply `execution_plan.<phase>` overrides before entering each phase (`target`: `current-session`/`new-session`/`coordinator`, `subagents`: `use`/`auto`/`none`, `model`, `note`). Load ONLY the active phase's reference(s) and template(s), passing task identity, scope, decisions, blockers, canonical paths, and explicit subagent routing.

* **Pre-planning & standalone:** run the Challenge phase ([challenge.md](challenge.md)) when requested, directed by context instructions, or accepted on fuzzy framing (`artifact_paths.challenge`/`documents.challenge`). An active Challenge can be skipped anytime via chat or canvas (`"skipped"`/`"disabled"`), moving straight to Plan. Run Research ([research.md](research.md)) up front only when explicitly requested (`phase=research` or `optional_skills.research.status == "requested"`). Record `artifact_paths.walkthrough`/`documents.walkthrough` if standalone Walkthrough ([walkthrough.md](walkthrough.md)) creates a ledger.
* **Plan (with optional Research & Critique):** for a provided plan, follow Provided Work below. Otherwise set `Plan disposition: planned` and run Plan ([plan.md](plan.md), [plan-decisions-and-critique.md](plan-decisions-and-critique.md)), pulling in Research only for genuine unknowns unless `optional_skills.research` is `"disabled"`. For optional Critique ([plan-critique.md](plan-critique.md)), honor user/canvas overrides (`"requested"` runs `standard`/`deep`, `"disabled"` skips). Under `auto`, include `standard` critique for complex, multi-phase, or architectural plans and skip small straightforward plans, recording `execution_metadata` and resuming any interrupted `started` critique rather than starting a second one. Enforce `before-implementation` after Plan gates pass: switch to manual Plan, walk through the plan, and wait for direct user approval in this session's chat or verified current-revision canvas approval before Implement.
* **Implement:** run Implement ([implement.md](implement.md)) with approved plan and scope, recording reconciled behavioral changes and validation in `.copilot-tracking/changes/`.
* **Review (with optional Refine):**
  * **Explicit `review=` selection:** honor `skip` (to Follow-up), `review`, `refine`, or `review+refine` (also accepting legacy tokens `run`, `rpi-review`, `rpi-refine`, `rpi-review+rpi-refine`). Under `auto`, run Review ([review.md](review.md)) and include optional Refine ([refine.md](refine.md)) when scope warrants it (complex, multi-phase, cross-cutting refactors, or domain/doc churn) or `"requested"` (even retroactively), and always honor `"disabled"`.
  * **Same-session repeat-loop restriction:** after initial critique and Review complete, skip another critique and review for localized fixes confined to accepted finding targets with fresh validation. Run a `surface`-depth pass when the loop introduced significant architectural, contract, schema, or cross-cutting changes. Run a full critique or review again only on explicit user request.
  * **Coordinator handoff and pending state:** when Project-coordinated and significant cross-cutting changes warrant dedicated review sessions, set `Review disposition: delegated` and notify via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`) with state, plan, and changes paths. A delegated review stays pending until matching review records (verified against the delivered candidate identity) and parent decisions return.
  * **Execution & records:** run Review and included Refine in fresh isolated context by default per `SKILL.md` (or intentionally inline when `subagents=none` or dispatch is unavailable), record `execution_metadata`, resume any interrupted `started` review rather than starting another, and set `artifact_paths.review`/`artifact_paths.refinement` before writing either file. Parent owns final `RD-xxx`/`FD-xxx` decisions. Missing required fresh-context lanes block acceptance even when other lanes are clean, and a Refine-only pass cannot attest to acceptance.
* **Follow-up:** reconcile `RV-xxx`/`RF-xxx` findings (or changes when Review skipped) against `Automatic session scope` (required in-scope, optional, out-of-scope). Stop (`session_status: stopped`) once acceptance criteria hold with no required findings or blockers. Otherwise, for **this session**, feed accepted findings into Plan as new `Pxx` phases (routing to Research first only for research gaps), run Implement, and apply the repeat-loop review rule. For broader redesigns, hand off to a separate RPI session (`send_session_message` with `purpose: "handoff"` when Project-coordinated).

### 3. Provided Research, Plans, and Reviews

* **Copied RPI artifact from another session:** copy unchanged into this task's own tracking folder (never leave source-only), list in both `documents` and `artifact_paths`, and record `provided` disposition with exact evidence `Copied from session <session ID>, <path>, sha256 <hash>`. Do not re-draft or skip the plan. Run Plan to verify readiness and apply all normal Plan gates. Reuse a copied critique to skip running a new one ONLY when it has verified `Complete` execution matching the current plan revision (or the user explicitly skips critique). Otherwise rerun or hold. Without accompanying research, record `Research disposition: provided` with `Came with the provided plan: <plan's provided evidence>`. Supplying a plan never authorizes Implementation.
* **User notes or external material:** pass to Plan or Research as `user-notes` starting point preserving user decisions, list output in `documents` and `artifact_paths`, and record `provided` with exact evidence `Supplied by the user on <date>: <short description>`. Apply all normal Plan gates. Supplying a plan never authorizes Implementation.

## Orchestration Stop Rules & Closeout

* **Manual vs. automatic stops:** manual mode never infers advancement. `before-implementation` stops in manual Plan after Plan gates, and a standalone plan (`phase=plan`) always stops at the plan. Automatic mode stops for blockers, exceptional confirmations (destructive, hard-to-reverse, shared-system, or externally visible actions), no-progress loops, or required human-review checkboxes (only when named by an instruction, domain artifact, or explicit user requirement, and never checked by the agent).
* **Final handoff and workspace boundary:** RPI covers workspace delivery only and never authorizes external publication, version-control submission, or deployment on its own. A handoff for review may proceed when implementation is review-ready. Final delivery handoff requires reconciled scope, validation, selected assessments completed on the delivered candidate, and resolved required findings. Preserve explicit policy-permitted skip exceptions (`review=skip`) by visibly disclosing any skipped acceptance pass without claiming acceptance.
* **Scope discipline:** never widen scope for optional cleanup or relabel a required finding as optional.
* **Closeout:** follow the active phase's response contract (and Review or Refine during Follow-up). Lead with the plain-language outcome before session metadata, noting blockers, Review execution vs. outcome, active `optional_skills`, post-Review follow-up rankings, and whether a repeat loop validated changes without a repeat review. For trivial updates with no new or modified artifacts and no pending action, omit the artifact table and `## Next Steps` boilerplate while keeping machine markers and `state.json` records intact. Otherwise end with the two-column artifact table and `## Next Steps`.
