# PRD Planning Workflow

Use `/backlog mode=decompose` (or `/hve-core:backlog mode=decompose` / `/hve-delivery:backlog mode=decompose` in VS Code) to turn a Product Requirements Document into a validated work-item hierarchy for Azure DevOps, GitHub, or Jira.

## Read-Only Hierarchy Decomposition

Decomposing a PRD is strictly read-only. The `/backlog` skill resolves the target platform, loads the matching hierarchy rules and framework guidance (`generic`, `scrum`, or `kanban`), validates supported work-item types and required fields through read-only discovery, and writes a reviewable handoff under `.copilot-tracking/<platform-root>/prds/<scope-name>/`. Nothing changes in your tracker during decomposition.

Earlier releases used separate user-invocable agents (`ADO PRD to WIT`, `Jira PRD to WIT`, and `Functional Planner`). All platform-specific PRD planning now runs through `/backlog mode=decompose` across Azure DevOps, GitHub, and Jira.

## Applying the Reviewed Hierarchy

Creating items in your tracker is a separate, explicit step. After you review the handoff and complete any human-review checkboxes, invoke `/backlog mode=execute` (`run`) against the reviewed handoff. Execution enforces single-destination binding, dry-run preview (`handoff-dryrun.md`), autonomy tier gating, content sanitization guards, and resumable per-operation checkpoints (`handoff-logs.md`) inside an isolated single-tracker subagent.

Separating decomposition from execution lets your team revise titles, parent-child structure, and acceptance criteria in Markdown before any external work item is created.

## Where to Go Next

* [Backlog skill reference](../../reference/skills/backlog) lists all `/backlog` modes, platform signals, and sanitization guards.
* [Backlog Management overview](../backlog/) explains discovery, triage, sprint planning, task planning, grooming, and execution.
* [Execution workflow](../backlog/execution) details the preview, confirmation, and sanitization gates that protect tracker writes.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
