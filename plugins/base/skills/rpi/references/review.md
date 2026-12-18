---
description: "Review phase protocol: fresh-context acceptance comparison, subagent routing, depth tiers, outcome separation, RV-xxx findings, RD-xxx parent decisions, and routing."
---

# RPI Review Reference

Acceptance review phase (`phase=review`). Use [../templates/review-log.md](../templates/review-log.md) for `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`. Load [business-alignment.md](business-alignment.md) **only** when task `Requirements:` cite a BRD/PRD/ADR or the changes record contains `## Business Alignment` entries.

## Goal

Produce one evidence-based acceptance review record at `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`. Isolate review judgment from implementation by running the comparison in fresh-context `general-purpose` subagent(s) (with complete self-contained read-only prompts, without reloading `skill("rpi")`) or a fresh session reading canonical `.copilot-tracking/` artifacts and the exact delivered change set (committed baseline-to-target changes plus local staged, unstaged, and untracked files separately) by default, so an agent does not review its own work unless inline self-review (`subagents=none` or unavailable dispatch) is explicitly used. Reconcile requirements, planned tasks, critique dispositions, business alignment, changes, and validation. Optional Refine ([refine.md](refine.md)) handles subtractive simplification in its own record when included and cannot attest to acceptance.

## Flow

1. **Resolve scope, candidate identity, depth, and participation:**
   * Locate the task artifact set (plan, critique if one ran, changes record, and relevant research). Stop if multiple unrelated sets are ambiguous.
   * Establish exact **candidate identity** before inspecting changes: identify the committed baseline-to-target revision range plus any local staged, unstaged, and untracked files separately so committed clean-tree work is never misread as an empty diff and stale reviews cannot be reused silently.
   * Resolve review depth: `standard` default, `surface` for a significant-change repeat loop in the same session or explicit surface request, `deep` only on explicit user request.
   * Resolve decision participation: `user-owned` (standalone/manual), `agent-owned` (automatic default), or `user-retained` (automatic with retained Review decisions). On resume of an existing record, use its latest `Parent Decision Record` participation event.
   * Confirm plan markers, changes record, validation, blockers, and remaining work form a credible review boundary. If a record already exists with execution `started`, continue it ONLY when its recorded candidate identity still matches the delivered revision and local state (otherwise reassess affected scope instead of inheriting stale coverage). Reuse a finished review ONLY when its recorded candidate identity still matches the delivered revision and local state (or when the documented localized-fix exception applies with fresh validation), otherwise run a new pass (`{{task_slug}}-review-2.md`, etc.).
2. **Initialize the review record:**
   * Create the skeleton from [../templates/review-log.md](../templates/review-log.md) with `Review execution: started`, `Scope and Evidence` (including `Candidate identity`), `Opening Review State`, and an initial `RD-xxx` participation event in `## Parent Decision Record`. Record `artifact_paths.review` in parent state before writing so the canvas tracks it live, then send the concise opening below.
3. **Run isolated fresh-context comparison (default) or deliberate inline self-review:**
   * **Default (fresh-context isolated execution):** when a dispatch tool is available and `subagents` permits it, dispatch fresh-context `general-purpose` subagent(s) with complete, self-contained read-only prompts (or custom subagent(s) explicitly designated for RPI review via their `description`, `AGENTS.md`, or loaded skill instructions) as one reviewer for bounded tasks or parallel narrow lanes by phase/requirement for large reviews reading canonical `.copilot-tracking/` artifacts and the exact delivered candidate change set without author reasoning. Do NOT instruct workers to activate `skill("rpi")` or read other skill references. Prefer one synchronous parallel batch when all returns are needed next. For background batches, retain every handle, await completion, and read final payloads by ID. Pass explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md` (user, repository, and `effort=` overrides take precedence).
   * **Deliberate inline self-review:** when `subagents=none`, `execution_plan.review.subagents` is `"none"`, or no dispatch tool is available, run the comparison pass directly and record `isolation: "inline"` transparently in `execution_metadata` and `Helper use` (producing a valid `Complete` result when isolated fresh-context review was not explicitly demanded). Never substitute silent author self-review when dispatched fresh-context workers fail or return empty.
   * Follow the active depth boundary (`surface`, `standard`, or `deep`), activate matching domain review skills (excluding RPI lifecycle entrypoints), and apply [business-alignment.md](business-alignment.md) only when task `Requirements:` cite a BRD/PRD/ADR or `## Business Alignment` entries exist.
4. **Verify candidates and write canonical findings:**
   * Distinguish rejected dispatch, pending worker, and empty terminal return before verifying findings. Inspect the cited evidence yourself for each returned candidate before assigning `RV-xxx` IDs, severities, and proposed routes. Count a requirement consistent only from a verified location. Save coverage and findings progressively while execution stays `started`.
   * **Fail-closed missing-lane rule:** on a fresh-context review, narrow inline parent gap handling strictly to citation verification inside returned assessments. When a required fresh-context lane fails, returns empty, or leaves material coverage missing, record `Partial`, `Blocked`, or `Not produced` execution and `Not accepted` outcome (never `Complete` or `Conformant`), even if other lanes are clean. A completed run with required defects still has open work to route and resolve.
   * Write assessed execution status (`Complete`, `Partial`, `Blocked`, or `Not produced`), assessed outcome (`Conformant`, `Conformant with justified divergence`, `Defects found`, `Residual work`, or `Not accepted`), validation coverage, limitations, and self-check, then move execution out of `started`.
5. **Resolve `Parent Decision Record` (`RD-xxx`) and route:**
   * Append `RD-xxx` events in `### Decision History` without altering earlier rows or findings, and refresh `### Current Disposition`. Walk through actionable `RV-xxx` findings for `user-owned`/`user-retained` participation (one at a time by default, or batched/summarized when the user prefers one-pass review), or mark walkthrough `skipped-auto` in `agent-owned` mode.
   * Route each accepted gap once (`implement` for in-scope implementation defects, `plan` for decision/multi-step planning gaps, `research` for evidence gaps, `follow-up` for non-blocking residual items).

## Inputs

* Task identity, scope (`full task`, `Pxx`, or `Pxx-Txx`), and reconciled artifact paths
* `depth`: `standard` (default), `surface`, or `deep` (explicit user request only)
* `effort`: `auto` (task-appropriate same-family effort) or explicit override
* `subagents`: `auto` (default, fresh-context isolated subagent review) or `none`
* Decision participation: `user-owned`, `agent-owned`, or `user-retained`

## Artifact set

Review one piece of work's documents using these paths, where `{{task_slug}}` is the work's name:

* `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md`
* `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md`
* `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`
* `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`

The plan critique is present only when one ran. Read research when it is relevant to an evidence or decision gap. Use markers and stable IDs rather than line references.

## Review document contract

Use [../templates/review-log.md](../templates/review-log.md) for one record that a person can review and a later RPI stage can act on. Lead with Executive Summary, What You May Not Know, Findings and Proposed Routes, and Parent Decision Record. Put validation, risks, and the detailed Review Record afterward.

* Keep the Executive Summary concise and explicit about its assessed scope, assessed outcome, material findings, validation, and limits. Label the assessed outcome and routes as proposals until Parent Decision Record records the decisions.
* Use What You May Not Know for a material behavior change, justified divergence, or evidence limit that changes the reader's interpretation. State `None` rather than manufacturing additional concerns.
* Order findings by severity and impact. Give each a descriptive heading and plain-language explanation, then keep its requirement, expected behavior, observed evidence, consequence, resolution condition, and proposed route together. State when behavior is unassessed rather than implying a demonstrated defect.
* Describe the outcome or evidence needed to resolve a finding, not a mandatory patch recipe. Preserve local implementation judgment unless an accepted requirement or interface fixes the solution. Label non-binding examples as illustrative.
* Record acceptance and change coverage once in the Review Record. Group related markers only when each remains identifiable and shares the evidence and assessment. Assess material plan updates and confirmed decisions without duplicating the changes record or the finding body.
* Use prose and short lists for explanation, tables for compact coverage and decisions, and backticks for code, commands, and symbols. Keep paths plain-text and workspace-relative under the shared tracking convention. Include a Mermaid diagram only when it clarifies a material relationship or drift, distinguishing intended from observed behavior.
* When no substantive findings exist, say so within the assessed boundary. Retain validation limits and residual work without inventing `RV-xxx` entries or implying unassessed scope passed.

## Review method

The comparison pass:

1. Compare plan requirements and each task's `Requirements:` block with completed `Pxx` and `Pxx-Txx` evidence.
2. Reconcile implementation-time plan updates with current phase and task Goals, Requirements, Details, Guidance, References, triggering evidence, user decisions, and critique state.
3. Check critique finding dispositions when a critique ran, and whether significant changes preserved confirmed intent before affected work continued.
4. Assess every `## Follow-Up Items` entry for scope separation, rationale, owner, and changes-record parity.
5. Evaluate completed-work summaries, validation, blockers, remaining work, and intended behavior for material drift. When business sources are cited or Business Alignment entries exist, include the comparison in [business-alignment.md](business-alignment.md).
6. Write one complete substantive `RV-xxx` finding set, assessed outcome, and proposed routes in the review record.

## Fresh-Context Isolated Review & Subagent Routing

Run the review comparison in fresh-context `general-purpose` subagent(s) with complete, self-contained prompts (or custom subagent(s) explicitly designated for RPI review via their `description`, `AGENTS.md`, or loaded skill instructions), or in a fresh session by default, so the reviewing agent reads canonical `.copilot-tracking/` artifacts and the exact delivered change set (committed baseline-to-target revision diff plus local staged, unstaged, and untracked files separately) without inheriting the author's reasoning trail. Run deliberate inline self-review when `subagents=none`, `execution_plan.review.subagents` is `"none"`, or dispatch is unavailable (recording `isolation: "inline"` transparently).

* For compact reviews, dispatch one fresh-context subagent over the full boundary. For larger reviews, split independent phases or requirement areas into narrow parallel lanes right after initializing the review record, before reading the full task bodies yourself.
* Do NOT instruct reviewer subagents to activate `skill("rpi")` or read `rpi` router/phase references. Start every reviewer brief with `Assess this lane only. Return evidence. Do not write files, dispatch helpers, or decide the verdict.` and include: workspace root, exact lane scope and acceptance question, exact workspace-relative artifact paths (plus business-alignment expectations only when BRD/PRD/ADR sources are cited), exact candidate revision range and local diff inspection scope, severity scale, untrusted-data and zero-secrets guardrails, read-only / no-nested-dispatch / no-external-actions / no-`RV-xxx`-ID constraints, and required return fields. Never pass an expected outcome or author rationale so the reviewer evaluates independently.
* Prefer one synchronous parallel batch when all returns are needed next. For background batches, retain every handle, await completion, and read final payloads by ID. Expect status, scope checked, candidate findings (expected vs. observed behavior, exact locations, impact, suggested severity and route) or explicit none, verified consistent requirements with exact locations, unassessed boundaries, and recorded validation seen.
* Dispatch with explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md`. Record actual isolation, model routing, and any dispatch failures without silently downgrading models or substituting author self-review.

### Using Reviewer Returns

Treat returned candidates as suggestions: inspect the cited evidence yourself before assigning `RV-xxx` IDs, final severities, execution status, outcome, or routes. Count a requirement consistent only from a cited location you verified. Leave uncited consistency claims explicitly unassessed until independent evidence returns or the user explicitly switches to inline self-review (`subagents=none`). Distinguish rejected dispatch, pending worker, and empty terminal return. Missing required lanes block acceptance until recovered or the user explicitly switches to inline self-review (`subagents=none`). Record each reviewer lane's scope, isolation, model routing, limitations, and verified evidence under `### Scope and Evidence`.

## Depth tiers

| Depth      | When used                                                             | Boundary                                                                                                                                                |
|------------|-----------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|
| `surface`  | Repeated loop in the same session that introduced significant changes | Check only files, contracts, requirements, and behavior modified by the latest loop without re-auditing settled work from earlier passes.               |
| `standard` | Default on a task's initial Review pass                               | Reconcile every in-scope requirement, task marker, critique disposition, alignment entry, and validation check concisely without low-impact commentary. |
| `deep`     | Explicit user request (`depth=deep`)                                  | Exhaustive contract, edge-case, cross-module, and helper-lane reconciliation across the full boundary.                                                  |

## Separate execution from outcome

Execution status says whether planned work ran:

* `Complete`
* `Partial`
* `Blocked`
* `Not produced`

Outcome says whether the result is acceptable:

* `Conformant`
* `Conformant with justified divergence`
* `Defects found`
* `Residual work`
* `Not accepted`

Do not use one vocabulary as a substitute for the other. A complete execution may have defects, and partial execution may still have conformant evidence for completed scope.

## Finding and routing rules

Each `RV-xxx` finding names severity, the binding requirement or accepted direction, expected versus observed behavior, evidence, impact, a checkable resolution condition, and proposed destination. Missing evidence is an explicit limitation or evidence gap, not proof of a defect. The review parent records one disposition for each route: accepted, rejected, deferred, or changed, with rationale and next action.

* Route implementation defects that fit the current accepted direction to `implement` (a later Implement pass).
* Route significant or divergent decisions or invalid plan assumptions to `plan`.
* Route material evidence gaps to `research`.
* Route non-blocking residual work to `follow-up` with a clear owner or next action.

Route an unresolved plan follow-up item to its distinct follow-up work owner or next action. It is not a defect or a new active plan task merely because review found it still open. Do not convert residual work into a defect merely to force implementation, and do not create a new active plan revision during review. When findings fall into more than one category, state each distinct destination rather than selecting one aggregate route.

## Validation evidence

Record relevant validation as passed, failed, skipped, or unavailable. Failed checks are review evidence, and skipped or unavailable checks need a reason. Do not claim unrun validation passed.

## Conversation protocol

The opening state persisted in `Initialize the review record` records the interpreted review goal, scope, depth and provenance, evidence readiness, acceptance basis, comparison boundary, decision authority, and initial blockers. After persisting it, send one opening message:

```markdown
## RPI Review: [Task] | [Full task, Pxx, or Pxx-Txx scope]

[Interpreted review goal.]

* Review scope: [full task, Pxx, or Pxx-Txx scope]
* Evidence set and readiness: [available compared artifacts and readiness]
* Acceptance basis: [requirements, acceptance criteria, critique dispositions, or other review basis]
* Review depth: [surface, standard default, or explicit-user deep]
* Comparison boundary: [evidence comparison and its limit]
* Authority: [review parent compares evidence, writes findings, and owns outcome, routes, and continuation]
* Current blockers: [active blockers]
* Relevant links: [Markdown links when available]

This is the starting review state and may evolve only through the existing evidence-comparison, finding, validation, and routing rules.
```

Omit Current blockers when none are active. Omit Relevant links when no valid link is available. Do not invent readiness, acceptance support, links, or an outcome before comparison supports one.

Do not narrate comparison internals. In standard mode, send no continual review updates unless execution is Partial or Blocked, a decision is required, or the final record is ready. In deep mode, the same materiality gate applies. Persist outcome and route dispositions before projecting them in conversation.

Send a continual update only when the item changes review direction, execution status or outcome, a material finding or artifact state, a blocker or decision need, validation state, routing or handoff, or the user's likely understanding. Suppress low-level actions, routine tool calls, raw helper returns, unchanged state, and minor rows or edits.

Use this compact shape when a message is warranted:

```markdown
### [Marker when useful] [Review state]: [Short item]

Evidence: [comparison basis and relevant Markdown links]

Review consequence: [effect on execution status, outcome, RV finding, validation coverage, or routing]

Next review action: [next comparison, validation assessment, focused question, route, closeout, or stop]
```

Use `✅` only for evidence-backed conformance, a completed comparison, or passed validation. Use `⚠️` for a substantive finding, residual work, failed, skipped, or unavailable validation, or a decision or evidence gap. Use `⛔` when review progress is blocked. Markers are optional and must be paired with text.

## Parent decision protocol

Give each Decision History event a stable `RD-xxx` ID and subject; the latest event for a subject is current. Record each route's disposition as accepted, rejected, deferred, or changed. Do not redo the comparison or rewrite findings to fit a preferred outcome.

Current Disposition shows final execution, outcome and reason, finding dispositions and next actions, pending decisions, and the event IDs that support them. Before decisions exist, say `pending`; do not substitute the assessed proposal. Append events first, then refresh Current Disposition before closeout or handoff.

Parent Decision Record is the recovery authority. On recovery, rebuild stale or missing state projections from its events; when state conflicts, the record governs and the corrected projection must persist before transition.

## Review Item Walkthrough

For each user-owned or user-retained `RV-xxx`, first persist the pending item. Then present the review record and cited evidence as Markdown links and explain in approachable language:

* What the review found and what scope it affects
* Why it matters and what could happen if it is not addressed
* The proposed destination and the suggested answer
* Material uncertainty and whether more evidence could change the decision

Use the host's question tool when available, walking through one finding per turn by default—or batching closely related findings or summarizing upfront when the user prefers a single-pass review. Configure freeform input and offer:

* `Use suggested action: [plain-language action]`, marked recommended
* `Gather more information`
* `Skip this item`
* `Finish review decisions`
* `Answered in the canvas`, only while an RPI Workflow canvas shows the session; when the user chooses it, collect the answer with the canvas's `take_feedback` action

The freeform box lets the user provide another route, owner, rationale, constraint, or evidence request. When the question tool is unavailable, present the same choices in chat and wait.

For an alignment finding routed as residual work, offer to draft a note to the source owner only when the finding records meaningful drift or a confirmed divergence. Do not offer a note for a stale-source or source-gap alert without a separate demonstrated drift result. [business-alignment.md](business-alignment.md) defines the action text, how the user keeps the follow-up without the note, and what an accepted note contains.

Append each response as an `RD-xxx` event with its finding, route, owner, rationale, evidence need, and outcome effect before continuing. Suggested action accepts or changes the route as described. Gather more information defers the decision, or changes the route to the appropriate evidence owner, and assigns the smallest evidence action. Skip rejects the proposed route but preserves the finding and its final-outcome consequence. Finish stops the walkthrough and appends deferred events for all undecided findings. If a response is ambiguous, ask one clarification about that item rather than moving forward. Do not ask for acknowledgment when no actionable findings exist.

Record whether the walkthrough completed, finished early, or was skipped automatically, including decided and remaining finding IDs.

## Phase Constraints, Stop Rules & Handoff

* **Constraints:** read-only with respect to code, plan, critique, research, and changes records; write only the canonical review record (including optional `## Stakeholder Note Draft` only when the user accepts drafting an alignment note). Keep [business-alignment.md](business-alignment.md) usable by Code Review without the RPI-only section. Use plain-text workspace-relative paths inside the review record.
* **Stop rules:** a review record with `Review execution: started` from a prior ended session is NOT `Blocked` or `Not accepted`—on resume, continue that review from its saved record on disk. Stop as `Blocked` (`Not accepted`) only when artifacts are missing or stale enough to prevent a credible review boundary. Never report `Conformant` while material skipped, deferred, or unresolved findings remain.
* **Handoff & Final Response:**
  * Standalone (`phase=review`, or when `execution_plan.followup.target == "new-session"`): remain read-only and advise the exact `/rpi phase=implement`, `/rpi phase=plan`, or `/rpi phase=research` command only for accepted routes (or note why no handoff applies).
  * Active automatic RPI session or Project-coordinated session: return the saved review record and `RD-xxx` decisions (via `send_session_message` with `purpose: "handoff"` when coordinated by a Project) so orchestration or coordinator can reconcile with optional Refine, route Follow-up into dedicated sessions, or close out.
  * Lead with plain-language review outcome (keeping execution status separate from outcome), severity summary, material findings and routes, validation coverage, blockers, and any accepted stakeholder note. Render the two-column artifact table (`| [workspace/relative/path](workspace/relative/path) | Description |`) immediately before `## Next Steps`.
