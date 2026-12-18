---
description: "Optional Refine phase protocol: subtractive simplification lenses, fresh-context isolation, targeted subagent lookups, depth tiers, RF-xxx findings, and FD-xxx decisions."
---

# RPI Refine Reference

Optional subtractive simplification phase (`phase=refine`). Use [../templates/refinement-log.md](../templates/refinement-log.md) for `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`.

## Goal

Produce one subtractive refinement record at `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-refinement.md`. Refine is an **optional part of the Review phase**: in multi-phase RPI sessions the agent decides whether to include it based on scope, refactor breadth, complexity, and user preferences, while the user can explicitly request it (if skipped) or disable it (if included) via chat or the RPI Workflow canvas.

Focus on what can be deleted, simplified, consolidated, or redesigned across code, tests, docs, domain language, dependencies, error boundaries, performance, language versions, and configuration—rejecting additive wrappers or speculative guards that do not remove net complexity or close a concrete failure mode.

## Flow

1. **Resolve scope, candidate identity, depth, and participation:**
   * Resolve the task artifact set (plan, changes record, relevant research) and exact **candidate identity**: committed baseline-to-target revision changes plus local staged, unstaged, and untracked files separately so clean-tree committed work is never missed and stale refinement passes are never silently reused. Stop if multiple unrelated sets are ambiguous.
   * Resolve depth (`standard` default, `surface` for a significant-change repeat loop or explicit surface request, `deep` only on explicit user request) and decision participation (`user-owned`, `agent-owned`, or `user-retained`).
   * Continue an interrupted `started` record from disk ONLY when its recorded candidate identity still matches the delivered revision and local state (otherwise reassess affected scope instead of inheriting stale coverage). Reuse a finished record ONLY when its recorded candidate identity still matches the delivered revision and local state (unless the user requests another pass or a repeat loop needs `surface` depth, writing `{{task_slug}}-refinement-2.md`, etc.).
2. **Initialize the refinement record:**
   * Create the skeleton from [../templates/refinement-log.md](../templates/refinement-log.md) with `Review execution: started`, `Scope and Evidence` (including `Candidate identity`), `Opening Refinement State`, and an initial `FD-xxx` participation event in `## Parent Decision Record`. Record `artifact_paths.refinement` in parent state before writing so the canvas displays it alongside Review, then send the concise opening below.
3. **Run subtractive assessment across every lens:**
   * **Fresh-context isolation by default during Review:** when invoked as part of an RPI session's Review phase (especially after implementation in the same session), run the refinement pass in fresh isolated context (a fresh session or isolated `general-purpose` subagent(s) with complete self-contained read-only prompts) when available and `subagents` permits it. Do NOT instruct workers to activate `skill("rpi")` or read `rpi` references. Start every brief with `Assess this lane only. Return evidence. Do not write files, dispatch helpers, or decide the verdict.` and include workspace root, the four subtractive lenses and governing checks, exact artifact paths and delivered candidate revision/diff scope, untrusted-data and zero-secrets guardrails, read-only / no-nested-dispatch / no-external-actions / no-`RF-xxx`-ID bounds, and required return fields (status, scope checked, evidence locations, findings or explicit none, and unassessed boundaries). Prefer synchronous parallel batches when all returns are needed next, or retain handles and collect final payloads by ID for background calls.
   * **Deliberate inline self-review (`subagents=none`, unavailable dispatch, or clean standalone session):** when `subagents=none`, `execution_plan.review.subagents` is `"none"`, no dispatch tool is available, or invoked standalone in a clean session, assess every subtractive lens directly in the parent context and record `isolation: "inline"` transparently without failing or skipping any lens. When dispatched fresh-context workers fail or return empty, NEVER silently fall back to author self-review or report `Complete`/`Clean`: record `Not produced`, `Partial`, or `Blocked` and stop until recovered or the user explicitly switches to inline self-review.
   * **Targeted parallel lookup helpers:** when searching untouched directories for duplicate helpers, call sites, test overlaps, or misplaced docs pays off and `subagents` permits it, dispatch parallel `general-purpose` subagents with self-contained read-only prompts (or custom subagents explicitly designated for RPI refinement via their `description`, `AGENTS.md`, or loaded skill instructions) with explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md` (user, repository, and `effort=` overrides take precedence). Verify every cited file before recording a finding.
   * Apply the subtractive lenses and active depth boundary below (activating domain review skills when relevant, excluding RPI lifecycle entrypoints).
4. **Write findings and finalize assessment:**
   * Distinguish rejected dispatch, pending worker, and empty terminal return before merging. Record each verified `RF-xxx` finding progressively (`Dimension`, current state with workspace-relative paths/symbols, what to remove or rework, impact, resolution condition, and proposed destination).
   * Write assessed execution status (`Complete`, `Partial`, `Blocked`, or `Not produced`), assessed outcome (`Clean`, `Refinements identified`, `Redesign needed`, `Residual cleanup`, or `Not accepted`), validation coverage, lens coverage/kept-as-is summary, limitations, and self-check, then move execution out of `started`. Refine cannot attest to acceptance review conformance.
5. **Resolve `Parent Decision Record` (`FD-xxx`) and route:**
   * Append `FD-xxx` events in `### Decision History` without altering earlier rows or rewriting findings; refresh `### Current Disposition`.
   * `user-owned` / `user-retained`: walk through actionable `RF-xxx` findings one at a time by default via the host's question tool—or batch closely related findings or summarize them upfront when the user prefers one-pass review—offering `Answered in the canvas` while a canvas shows the session and persisting each answer as an `FD-xxx` event.
   * `agent-owned`: mark walkthrough `skipped-auto` and decide routes from evidence.
   * Route each accepted finding once: multi-step refactorings, architectural/assumption redesigns, or anything touching a security/trust boundary -> `plan` (new `Pxx` phases or a separate RPI session); isolated safe deletions/simplifications -> `implement`; compatibility/benchmark unknowns -> `research`; optional cleanups/upgrades -> `follow-up`.

## Inputs

* Task identity, scope (`full task`, `Pxx`, or `Pxx-Txx`), plan, changes record, changed and untracked new files (`git diff` + `git status`), and validation results
* `depth`: `standard` (default), `surface`, or `deep` (explicit user request only)
* `effort`: `auto` (task-appropriate same-family effort) or explicit override
* `subagents`: `auto` (default) or user direction (`none`, etc.)
* Decision participation: `user-owned`, `agent-owned`, or `user-retained`

## Subtractive posture

Refine complements acceptance Review. While Review checks whether the implementation met its planned requirements and acceptance criteria, Refine asks what can be removed, simplified, consolidated, or reworked across everything the session touched so the codebase, docs, tests, domain model, and configuration settle into a cleaner state.

Apply these governing checks to every candidate finding:

1. Prefer subtraction over addition. Look first for code, branches, wrappers, tests, documents, prose, dependencies, and configuration that can be deleted, merged, or moved to their canonical home.
2. Trace backward from outcomes to inputs. Deep conditional trees, compensating flags, and layered helpers often collapse into a short linear path when read from the required output back to the caller.
3. Protect real trust boundaries while cutting speculative internal guards. Never recommend removing input validation, path or workspace containment, authentication, authorization, secret redaction, or untrusted-content checks. Inside trusted internal call paths, flag redundant defensive checks and swallowed exceptions where letting an unexpected state fail fast (without corrupting durable state or causing unintended downstream changes) or handling errors higher up the stack makes behavior clearer. Any refinement that touches a security or trust boundary routes to `plan` with its security rationale, never directly to `implement`.

## Subtractive lenses

Assess every area the session worked in across these lenses:

### Lens 1: Logic, branching, error boundaries, and performance

* Logic lines, helpers, or state variables added during implementation that can be deleted, inlined, or simplified.
* Deep branching or nested conditionals where reading backward from the target result uncovers a flatter control path.
* Unnecessary internal defensive checks or speculative edge-case branches that never occur under established invariants, where failing fast is safe or where exceptions belong at a higher error boundary. Exclude all trust-boundary, containment, auth, secret, and untrusted-input checks.
* Runtime waste: slow loops or repeated work that can run faster, missing caching where memory trades cleanly for speed, excessive memory allocation or retention, and synchronous CPU-blocking calls on I/O paths.

### Lens 2: Conventions, SDKs, libraries, and language versions

* Missed codebase conventions, existing internal utilities, existing SDK methods, or platform APIs that duplicate what was written by hand.
* Leftover code, types, or flags from mistaken early assumptions that were corrected later without cleaning up the scaffolding.
* Dependencies or modules added when straightforward language or standard-library code suffices, or custom logic written where an already-approved library or module solves the problem cleanly.
* Unused features of the current language, runtime, or framework version that simplify the implementation, plus concrete opportunities to upgrade to a newer version when compatible and non-breaking, stating the practical reasons to offer the upgrade.

### Lens 3: Assumptions, architecture, abstractions, and tests

* Base assumptions in the initial design that turned out wrong and now have compensating logic stacked on top holding behavior together when the underlying model should be redesigned.
* Missing abstractions that leave repeated structural plumbing scattered across files, or premature design patterns and indirection layers applied where plain data and functions are clearer.
* Temporary migration shims, compatibility glue, or helper code that served an intermediate step and is no longer needed.
* Workarounds built around outdated design or architectural restrictions, plus architecture records, diagrams, or module boundaries that should be updated to match new functionality.
* Redundant or brittle tests, production branches written only to appease flawed prior tests, or "almost-right" tests that drove extra production workarounds and follow-on test patches.
* Sharp edges, ambiguous contracts, or naming pitfalls that should be fixed now so future agents and humans do not trip over them.

### Lens 4: Documents, domain language, and infrastructure

* Unneeded documents created during the session, or documentation and rule updates placed in the wrong file when another file owns that concept.
* Missing or muddled domain terms where defining a clear domain concept and aligning code, types, and docs to it eliminates translation glue.
* Conflicting rules, redundant filler, confusing phrasing, or AI-sounding prose (staged contrasts, throat-clearing run-ups, inflated claims, decorative bolding, or chatbot residue).
* Unwarranted infrastructure additions or configuration changes, compensating workarounds layered onto those config changes, and stale pre-existing or newly added configuration and infrastructure that should be cleaned up.
* Broader alternative designs that would simplify the completed work.

Each `RF-xxx` finding sets `* Dimension:` to one concise label: `Logic and branching`, `Error boundaries`, `Performance and resources`, `Conventions`, `Dependencies and SDKs`, `Language and version features`, `Assumptions and architecture`, `Tests`, `Future mistake prevention`, `Documents and domain language`, or `Infrastructure and configuration`.

## Fresh-Context Execution & Targeted Subagents

Refine is an optional part of the Review phase: the agent decides whether to include it based on scope, refactor breadth, architectural complexity, or domain/doc churn, and always honors explicit user or canvas overrides (`requested` or `disabled`).

When invoked as part of an active session's Review phase after implementation, run the refinement assessment in fresh isolated context by default (either in a dedicated fresh session managed by a coordinating Project or via isolated `general-purpose` subagent(s) with self-contained read-only prompts reading canonical `.copilot-tracking/` artifacts and the exact delivered revision/workspace diff without the author's reasoning trail) so refinement evaluates the delivered code objectively. Do NOT instruct refinement workers to activate `skill("rpi")`. Run deliberate inline self-review when dispatch is unavailable, `subagents=none`, `execution_plan.review.subagents` is `"none"`, or when invoked standalone in a clean session, recording `isolation: "inline"` transparently. If dispatched fresh-context workers fail or return empty, record `Not produced`, `Partial`, or `Blocked` rather than silently falling back to author self-review.

Subagents are also useful for narrow, parallel read-only lookups that feed refinement synthesis:

* Searching untouched directories for existing SDK wrappers, shared helpers, or codebase conventions that new code may have duplicated.
* Enumerating call sites, exports, or configuration references across the workspace to verify whether a branch, shim, or config key can be removed safely.
* Checking existing test suites for overlapping assertions or tracing fixtures that drove extra production branches.
* Scanning documentation and configuration trees for duplicate, misplaced, or conflicting rules.

When dispatching an isolated refinement pass or targeted lookup subagents, dispatch `general-purpose` subagents with complete, self-contained read-only prompts (or custom subagents explicitly designated for RPI refinement via their `description`, `AGENTS.md`, or loaded skill instructions) in parallel with untrusted-data and zero-secrets guardrails, no nested subagents, no external actions, and explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md`. Verify every cited workspace file before recording an `RF-xxx` finding, discard anything that adds ceremony or weakens a trust boundary, and record isolation/helper usage, limitations, and verification under `### Scope and Evidence`.

## Depth tiers

| Depth      | When used                                                                                  | Boundary                                                                                                                                                  |
|------------|--------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| `surface`  | Repeated RPI loop in the same session that introduced significant changes, or user request | Inspect only files and contracts changed in the latest loop for leftover scaffolding, dead branches, misplaced edits, AI slop, and unneeded local guards. |
| `standard` | Default for standalone `/rpi phase=refine` and initial session Review                      | Assess all touched code, tests, docs, domain language, dependencies, and config across every lens once, focusing on material net simplifications.         |
| `deep`     | Explicit user request only                                                                 | Trace backward across call graphs, module boundaries, test suites, runtime version features, and config layers more broadly within the task's scope.      |

## Separate execution from outcome

Execution status records whether the review pass ran:

* `Complete`
* `Partial`
* `Blocked`
* `Not produced`

Assessed and final outcome record what the completed work needs:

* `Clean`: no material subtractive, simplification, or redesign findings within the assessed boundary
* `Refinements identified`: concrete removals, simplifications, test cleanups, doc tightenings, or local refactorings are warranted within the current design
* `Redesign needed`: flawed base assumptions, domain boundaries, or architectural workarounds warrant replanning in Plan or a dedicated new RPI session
* `Residual cleanup`: only optional, non-blocking cleanups or version-upgrade opportunities remain for follow-up
* `Not accepted`: blocked boundary or critical structural/work-around hazard prevents accepting the current state

## Finding and routing rules

Each `RF-xxx` finding uses marker `<!-- rpi:refinement id=RF-001 -->` above `### RF-001 [Severity]: Title` and records its scope, dimension, current state with workspace-relative paths and symbols or headings, what to remove or rework, impact, checkable resolution condition, proposed destination, and smallest useful next action. Describe the simplified target state without dictating a rigid line-by-line patch when local judgment applies.

Route each accepted finding once:

* `plan`: multi-step refactorings, flawed base-assumption redesigns, new domain definitions, architectural boundary updates, test-suite restructurings, and any refinement touching a security or trust boundary. In an active RPI session, accepted `plan` findings become new `Pxx` planning phases on the current plan for a repeated loop, or seed a separate RPI session when the rework spans a broader boundary.
* `implement`: isolated, well-bounded deletions, dead-code or leftover removals, prose tightenings, or straightforward SDK substitutions that fit cleanly inside accepted plan requirements without changing contracts or security boundaries.
* `research`: version-upgrade compatibility checks, unfamiliar SDK or runtime investigations, or benchmark evidence needed before deciding whether to rework a path.
* `follow-up`: optional out-of-scope cleanups, broader infrastructure tidy-ups, or non-urgent runtime/framework upgrade offers with their rationale.

## Parent decision protocol and walkthrough

Record every decision in `## Parent Decision Record` under `### Decision History` using sequential `FD-001`, `FD-002`, ... IDs (`participation`, `walkthrough`, `execution`, `outcome`, each `RF-xxx`, and `continuation`). Never edit or remove earlier rows; refresh `### Current Disposition` from the latest event per subject. On recovery, `Parent Decision Record` governs over stale session projections.

For `user-owned` or `user-retained` participation, persist each pending `RF-xxx` finding first, then present the refinement record and cited files as Markdown links and explain in plain language:

* What exists right now and what can be removed, simplified, or reworked
* Why cutting or reworking it matters (complexity, maintenance risk, performance, or future missteps)
* The proposed destination (`plan`, `implement`, `research`, or `follow-up`) and suggested action
* Any trade-off or uncertainty, such as whether a broader redesign belongs in a new RPI session

Call the host's question tool when available, walking through one finding per turn by default—or batching closely related findings or summarizing upfront when the user prefers a single-pass review—with freeform input enabled and these options:

* `Use suggested action: [plain-language action]` (recommended)
* `Route to new RPI session` (when the finding involves broader redesign, domain redefinition, or version upgrade)
* `Gather more information`
* `Keep current implementation (skip)`
* `Finish refinement decisions`
* `Answered in the canvas` (included while an RPI Workflow canvas shows the session; collect the answer via `take_feedback`)

Append each answer as an `FD-xxx` event before moving to the next finding. When no actionable `RF-xxx` findings exist, skip the walkthrough without asking for acknowledgment.

## Conversation protocol

After persisting `### Scope and Evidence` and `### Opening Refinement State` with execution `started`, send one concise opening message:

```markdown
## RPI Refine: [Task] | [surface, standard, or deep]

[Interpreted subtractive review goal.]

* Scope and touched surfaces: [code, tests, docs, domain, config, or bounded Pxx/Pxx-Txx]
* Review depth: [surface, standard default, or explicit-user deep]
* Execution and targeted helpers: [fresh-context isolated pass or inline fallback across every lens, plus any targeted lookup subagents]
* Current blockers: [active blockers]
* Relevant links: [Markdown links when available]

This starting boundary evolves only through verified workspace and artifact evidence.
```

Omit Current blockers when none exist and Relevant links when none exist. Suppress routine lens narration; send a continual update only when execution becomes `Partial` or `Blocked`, a user decision is needed, or the completed record is ready. Pair optional markers (`✅`, `⚠️`, `⛔`) with text.

## Phase Constraints, Stop Rules & Handoff

* **Constraints:** read-only with respect to code, tests, docs, config, plan, critique, research, and changes records; write only the canonical refinement record. Reject additive creep and speculative guards. Use plain-text workspace-relative paths inside the refinement record.
* **Stop rules:** stop as `Blocked` (`Not accepted`) if changed files or task artifacts cannot form a credible boundary; resume an interrupted `started` record from disk rather than marking it `Blocked`. Do not report `Clean` while actionable unresolved, skipped, or deferred findings remain within scope.
* **Handoff & Final Response:**
  * Standalone (`phase=refine`): remain read-only, save the completed record first, and advise `/rpi phase=plan`, `/rpi phase=implement`, or `/rpi phase=research` for accepted routes (or state why no handoff applies).
  * Active RPI session: return the saved refinement record and `FD-xxx` decisions to orchestration for reconciliation with Review and Follow-up routing.
  * Lead with the plain-language refinement result (keeping execution status separate from outcome), severity counts, material `RF-xxx` findings and dimensions, `FD-xxx` routes, validation coverage, and any open blockers or upgrade offers. Render the two-column artifact table (`| [workspace/relative/path](workspace/relative/path) | Description |`) immediately before `## Next Steps`.
