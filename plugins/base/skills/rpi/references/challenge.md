---
description: "Optional Challenge phase protocol: stress-testing assumptions, scope edges, and unresolved decisions through adaptive, non-leading skeptical questions."
---

# RPI Challenge Reference

Optional assumption-grilling phase (`phase=challenge`). Use [../templates/challenge-session.md](../templates/challenge-session.md) for the durable record.

## Goal

Expose unstated assumptions, fuzzy boundaries, weak evidence, and unresolved decisions through sharp, adaptive skeptical questions—without turning the exchange into a solution, review, or coaching session. Persist a compact, factual record at `.copilot-tracking/challenges/{{YYYY-MM-DD}}/{{task_slug}}-challenge.md`.

## Flow

1. **Confirm scope briefly:** form a factual candidate scope from `subject=`, `artifacts=`, `focus=` (optional hints accepted in natural language or `key=value` form), or minimal targeted inspection. Present the scope and boundary concisely and confirm with the user before grilling.
2. **Initialize the record:** create or resume `.copilot-tracking/challenges/{{YYYY-MM-DD}}/{{task_slug}}-challenge.md` from [../templates/challenge-session.md](../templates/challenge-session.md). On same-day slug collision, resume the existing file if it belongs to the same challenge subject; otherwise append `-2`, `-3`, etc. (keeping `{{task_slug}}` within 60 characters) rather than overwriting another challenge.
3. **Ask one skeptical question per active turn (default):**
   * Adapt each question to the user's previous answer rather than walking a fixed checklist, probing the most material uncertainty (assumptions, scope edges, failure modes, reversibility, trade-offs, dependencies, constraints, or missing evidence) and moving on once an angle is clarified, skipped, or superseded.
   * Ask **one focused, open-ended, non-leading question per active turn** by default via chat or the host's question tool, or group closely related upfront questions into one pass when the user prefers answering together and drilling down on what remains unresolved. While running inside an active RPI session with `hve-core-rpi-workflow` open, also offer `Answered in the canvas` and collect canvas answers via `take_feedback` when chosen.
   * Update the challenge record after each material turn, preserving claim-bearing user language accurately and logging each unresolved item with the smallest missing evidence or decision needed plus a suggested advisory owner (`user`, `plan`, `research`, etc.).
4. **Conclude or skip cleanly:** stop when the user ends the session, skips the challenge, or questioning saturates. The user can skip or end a started Challenge anytime via chat or the RPI Workflow canvas (`status: "skipped"` or `"disabled"`), moving straight to the next phase without blocking. Summarize what was examined, list unresolved assumptions/decisions, link the challenge record, and offer advisory next options (`/rpi phase=plan`, `/rpi phase=research`, etc.) without treating the challenge as approval or chaining downstream phases automatically on a standalone call.

## Phase Constraints

* Self-contained and read-only on source/product files; create or update only `.copilot-tracking/challenges/{{YYYY-MM-DD}}/{{task_slug}}-challenge.md`.
* Stay strictly neutral and non-leading during active questioning: no solving, validating, praising, coaching, recommendations, or recap walls.
* Record missing evidence as an evidence gap rather than inferring failure or approval.
* Use plain-text workspace-relative paths inside the challenge record. In an active RPI session, return the record path so session state records `artifact_paths.challenge` and `documents.challenge`.
