---
title: Six-Phase Planner Scaffold
description: Shared state-file, six-step turn protocol, resume/recovery sequence, question cadence, disclaimer cadence, and error-handling conventions for security planning.
---

# Six-Phase Planner Scaffold

## State File Convention

* Persist state at `.copilot-tracking/security-plans/{project-slug}/state.json`, where `{project-slug}` is the kebab-case project identifier.
* Use ISO-8601 UTC timestamps (`YYYY-MM-DDTHH:MM:SSZ`).
* Never renumber stable identifiers (threat IDs, control IDs, evidence IDs, work-item IDs) once written.
* Append every displayed disclaimer, sanitization event, handoff disclaimer, or exit reminder to `noticeLog` (`noticeType`, `shownAt`, `source`, optional `details`).
* Write `state.json` before every user-facing response.

## Six-Step State Protocol (Every Turn)

1. **READ** `state.json` from the project directory.
2. **VALIDATE** against the skill's JSON schema; follow Error Handling if invalid.
3. **DETERMINE** the current phase from `currentPhase` and identify pending work.
4. **EXECUTE** only activities permitted in the active phase.
5. **UPDATE** state progressively without renumbering stable IDs; advance `currentPhase` only when exit criteria are met (`confirmedAt` recorded for hard gates).
6. **WRITE** `state.json` to disk before replying.

## Resume and Post-Summarization Recovery

1. Read `state.json` to recover `projectSlug`, `currentPhase`, and gate states.
2. If `disclaimerShownAt` is `null`, display the verbatim session-start CAUTION notice, set `disclaimerShownAt`, and append `noticeLog` before proceeding.
3. Read existing plan artifacts from disk and reconstruct context from artifacts rather than chat history.
4. Present an emoji checklist summarizing completed (✅), pending (❓), and blocked (❌) work, then continue at the first unmet gate.

## Question Cadence

Ask **3–5 grouped questions per turn**, explaining why each matters:

* Mark answers ✅, pending ❓, blocked/skipped ❌.
* Lead with open-ended discovery before offering bounded choices.
* Accept partial answers and record deferrals in `nextActions`.
* Confirm understanding before advancing phases.

## Error Handling Defaults

* **Missing state file:** Initialize Phase 1 defaults and start scoping.
* **Corrupted state file:** Attempt reconstruction from surviving plan artifacts; if impossible, restart at Phase 1 retaining salvageable files by reference and never inferring prior gate approvals.
* **Missing artifacts:** Log the gap in `nextActions` and continue with available data.
* **Contradictory information:** Flag with ❌, present both conflicting sources, and request user clarification before proceeding.

## Cross-Planner Cross-Links

* Store workspace-relative paths to sibling `state.json` files (`raiPlannerLink`, `securityPlanRef`, etc.).
* Never rename or renumber identifiers originating in another planner's state; preserve ownership fields (`frameworkId`, `controlId`, `bucketId`, `threatId`).
