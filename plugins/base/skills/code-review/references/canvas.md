---
description: 'Code Review canvas lifecycle, cross-session viewing, feedback collection, reviewer toggles, and preference persistence directives.'
---

# Code Review Canvas Directives

Read this reference when the `hve-core-code-review` canvas is available in the host session. A missing or unavailable canvas never blocks chat output or `review.md` delivery.

## Opening, Providers, and Cross-Session Viewing

1. Inspect `hve-core-code-review` capabilities with `list_canvas_capabilities`.
2. Open the canvas with `{ "state": "<workspace-relative review-state.json>" }` using a stable `instanceId` and the host-reported provider. Prefer the project provider over the plugin provider when both exist, and never invent an `extensionId`.
3. Opening `hve-core-code-review` before `.copilot-tracking/` or `review-state.json` exists enters a calm waiting state and connects automatically once capture writes `review-state.json`.
4. Coordinators can view another local session via `{ "session": "<session ID>", "state": "<state path>" }`, populate the session switcher via `sessions` or `set_sessions`, and pass optional model suggestions via `models` or `set_models`.
5. Use `get_state` for live status and warnings (refreshes from disk even when no page is connected), `focus_item` to highlight an area, reason, file, hunk, finding, comment, or reviewer, and `show_review` to reconnect or switch sessions.

## Feedback Collection Checkpoints

Call `take_feedback` with `checkpoint: true` at dispatch and completion boundaries, before material decisions, and before closeout. Apply each collected item within review authority, then call `record_interpretation` summarizing what changed.

## Handling Reviewer Requests (`add-reviewer` and `disable-reviewer`)

Keep functional and non-functional perspectives distinct, matching `scripts/lib/model.mjs` and the canvas model (`REVIEW_PERSPECTIVES`, `FUNCTIONAL_PERSPECTIVES`, and `NON_FUNCTIONAL_PERSPECTIVES`):

* **Functional perspectives (`functional`, `standards`, `readiness`):** Part of the functional review suite (`FUNCTIONAL_PERSPECTIVES`). An unscheduled functional perspective can be requested through `add-reviewer`, and functional perspectives cannot be disabled through `disable-reviewer`.
* **Non-functional perspectives (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`):** Strictly opt-in (`NON_FUNCTIONAL_PERSPECTIVES`). They can be requested through `add-reviewer`, either for specific areas (`item.areaIds` non-empty) or all areas (`item.areaIds` omitted or `null`), and only these six opt-in perspectives can be disabled through `disable-reviewer`.

When processing collected reviewer items:

1. **`add-reviewer`:** Accepts any recognized perspective in `REVIEW_PERSPECTIVES` (unscheduled functional perspectives or opt-in non-functional perspectives) for `item.areaIds` when scoped or all areas when omitted or `null`. Call `node scripts/review.mjs schedule` with the existing `scope`, `perspectives: [perspective]`, and `areaIds` when scoped. Update `reviewers` via `node scripts/review.mjs context` with `decision: "selected"`, read only that perspective's reference file, and dispatch the parent-owned worker or guard-isolated subagent for the newly scheduled work items (returning `unavailable` if the companion plugin is absent). If the review had already completed, state that its outcome is reopened until the requested work completes, then re-render `review.md`.
2. **`disable-reviewer`:** Restricted to the six opt-in non-functional perspectives (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`). Update `reviewers` via `node scripts/review.mjs context` with `decision: "not-needed"` and omit scheduling that opt-in perspective without mutating already-required coverage.
3. Call `record_interpretation` summarizing which areas were scheduled or updated.

## Ephemeral Preferences vs. Explicit Save

* **`review-pref` (ephemeral):** Applies to this session or coordinator only (`{ scope, target?, subagents?, model?, note? }`). Persist into `reviewPreferences` in `review-state.json` via `node scripts/review.mjs context` without modifying repository files, honor those preferences when dispatching work for that vector or stage, and read back via `record_interpretation`.
* **`save-instructions` (explicit persistence):** Only when the user explicitly clicks Save in the canvas (`destination: "agents-md" | "code-review-skill"`), update the repository's `AGENTS.md` (for `"agents-md"`) or create or update a repository-level skill loaded during code review (for `"code-review-skill"`) with concise plain-language preferences, and read back the updated path via `record_interpretation`. Keep Save separate from ephemeral session preferences and from review publication authority. Never require the canvas or agent to parse `AGENTS.md` or repo skills.
