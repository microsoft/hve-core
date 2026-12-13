---
description: "Reference protocol for isolated fresh-context RPI review, subagent routing, outcome separation, parent decision records, and follow-up routing."
---

# RPI Review Reference

## Artifact set

Review one piece of work's documents using these paths, where `{{task_slug}}` is the work's name: the task slug for a task's first work, or the name a later request's documents carry:

* `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md`
* `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md`
* `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md`
* `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md`

The plan critique is present only when one ran. Read research when it is relevant to an evidence or decision gap. Use markers and stable IDs rather than line references.

## Review document contract

Use `templates/review-log.md` for one record that a person can review and a later RPI stage can act on. Lead with Executive Summary, What You May Not Know, Findings and Proposed Routes, and Parent Decision Record. Put validation, risks, and the detailed Review Record afterward.

* Keep the Executive Summary concise and explicit about its assessed scope, assessed outcome, material findings, validation, and limits. Label the assessed outcome and routes as proposals until Parent Decision Record records the decisions.
* Use What You May Not Know for a material behavior change, justified divergence, or evidence limit that changes the reader's interpretation. State `None` rather than manufacturing additional concerns.
* Order findings by severity and impact. Give each a descriptive heading and plain-language explanation, then keep its requirement, expected behavior, observed evidence, consequence, resolution condition, and proposed route together. State when behavior is unassessed rather than implying a demonstrated defect.
* Describe the outcome or evidence needed to resolve a finding, not a mandatory patch recipe. Preserve local implementation judgment unless an accepted requirement or interface fixes the solution. Label non-binding examples as illustrative.
* Record acceptance and change coverage once in the Review Record. Group related markers only when each remains identifiable and shares the evidence and assessment. Assess material plan updates and confirmed decisions without duplicating the changes record or the finding body.
* Use prose and short lists for explanation, tables for compact coverage and decisions, and backticks for code, commands, and symbols. Keep paths plain-text and workspace-relative under the shared tracking convention. Include a Mermaid diagram only when it clarifies a material relationship or drift, distinguishing intended from observed behavior.
* When no substantive findings exist, say so within the assessed boundary. Retain validation limits and residual work without inventing `RV-xxx` entries or implying unassessed scope passed.

## Review method

The skill's Flow step 3 runs one comparison pass. The parent compares the portions it keeps itself and reconciles lane returns for the rest. The comparison pass:

1. Compare plan requirements and each task's `Requirements:` block with completed `Pxx` and `Pxx-Txx` evidence.
2. Reconcile implementation-time plan updates with current phase and task Goals, Requirements, Details, Guidance, References, triggering evidence, user decisions, and critique state.
3. Check critique finding dispositions when a critique ran, and whether significant changes preserved confirmed intent before affected work continued.
4. Assess every `## Follow-Up Items` entry for scope separation, rationale, owner, and changes-record parity.
5. Evaluate completed-work summaries, validation, blockers, remaining work, and intended behavior for material drift. When business sources are cited or Business Alignment entries exist, include the comparison in `business-alignment.md`.
6. Write one complete substantive `RV-xxx` finding set, assessed outcome, and proposed routes in the review record.

## Fresh-Context Isolated Review & Subagent Routing

Run the review comparison in a fresh-context `general-purpose` subagent with a complete, self-contained prompt (or a custom subagent explicitly designated for `rpi-review` via its `description`, `AGENTS.md`, or loaded skill instructions), or in a fresh session by default, so the reviewing agent reads canonical `.copilot-tracking/` artifacts, `git diff`, and `git status` / untracked new files without inheriting the author's reasoning trail. Fall back to inline comparison only when a dispatch tool is unavailable or `subagents=none`.

* For compact reviews, dispatch one fresh-context subagent over the full boundary. For larger reviews, split independent phases or requirement areas into narrow parallel lanes right after initializing the review record, before reading the full task bodies yourself.
* Pass each reviewer subagent its bounded question or comparison, what acceptance decision depends on it, the canonical workspace-relative paths to read (plan, critique, changes, `git diff`, `git status` and any untracked new files, validation evidence), scope/exclusions, what to ignore, and read-only / no-nested-dispatch / no-`RV-xxx`-ID constraints—never pass an expected outcome or author rationale so the reviewer evaluates independently.
* Expect candidate findings (expected vs. observed behavior, exact locations, impact, suggested severity and route), verified consistent requirements with exact locations, unassessed boundaries, and recorded validation seen.
* Always specify explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool rather than leaving them unset, matching them to the review scope's complexity and context size and defaulting to the latest models in the calling model's family. User, repository, and explicit `effort=` overrides always take precedence.

### Using Reviewer Returns

Treat returned candidates as suggestions: inspect the cited evidence yourself before assigning `RV-xxx` IDs, final severities, execution status, outcome, or routes. Count a requirement consistent only from a cited location you verified; treat uncited consistency claims as unassessed and check them directly. Record each reviewer lane's scope, model routing, and verified evidence under `### Scope and Evidence`.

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

Outcome says whether the result is acceptable:

* `Conformant`
* `Conformant with justified divergence`
* `Defects found`
* `Residual work`
* `Not accepted`

Do not use one vocabulary as a substitute for the other. A complete execution may have defects, and partial execution may still have conformant evidence for completed scope.

## Finding and routing rules

Each `RV-xxx` finding names severity, the binding requirement or accepted direction, expected versus observed behavior, evidence, impact, a checkable resolution condition, and proposed destination. Missing evidence is an explicit limitation or evidence gap, not proof of a defect. The review parent records one disposition for each route: accepted, rejected, deferred, or changed, with rationale and next action.

* Route implementation defects that fit the current accepted direction to a later `rpi-implement` invocation.
* Route significant or divergent decisions or invalid plan assumptions to `rpi-plan`.
* Route material evidence gaps to `rpi-research`.
* Route non-blocking residual work to a distinct follow-up item with a clear owner or next action.

Route an unresolved plan follow-up item to its distinct follow-up work owner or next action. It is not a defect or a new active plan task merely because review found it still open. Do not convert residual work into a defect merely to force implementation, and do not create a new active plan revision during review. When findings fall into more than one category, state each distinct destination rather than selecting one aggregate route.

## Validation evidence

Record relevant validation as passed, failed, skipped, or unavailable. Failed checks are review evidence, and skipped or unavailable checks need a reason. Do not claim unrun validation passed.

## Conversation protocol

The opening state that the skill's Flow step 2 persists records the interpreted review goal, scope, depth and provenance, evidence readiness, acceptance basis, comparison boundary, decision authority, and initial blockers. After persisting it, send one opening message:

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

For an alignment finding routed as residual work, offer to draft a note to the source owner only when the finding records meaningful drift or a confirmed divergence. Do not offer a note for a stale-source or source-gap alert without a separate demonstrated drift result. `business-alignment.md` defines the action text, how the user keeps the follow-up without the note, and what an accepted note contains.

Append each response as an `RD-xxx` event with its finding, route, owner, rationale, evidence need, and outcome effect before continuing. Suggested action accepts or changes the route as described. Gather more information defers the decision, or changes the route to the appropriate evidence owner, and assigns the smallest evidence action. Skip rejects the proposed route but preserves the finding and its final-outcome consequence. Finish stops the walkthrough and appends deferred events for all undecided findings. If a response is ambiguous, ask one clarification about that item rather than moving forward. Do not ask for acknowledgment when no actionable findings exist.

Record whether the walkthrough completed, finished early, or was skipped automatically, including decided and remaining finding IDs.
