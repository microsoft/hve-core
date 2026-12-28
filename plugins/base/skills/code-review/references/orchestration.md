---
description: 'Parallel subagent orchestration, guard-isolated specialist dispatch, task prompting, and coordinator handoff rules for Code Review.'
---

# Code Review Orchestration

Read this reference when coordinating parallel `general-purpose` subagents, dispatching guard-isolated specialist subagents, or operating inside a coordinated Project session.

## Parent-Owned Dispatch Boundary

The orchestrating parent owns every subagent dispatch, merge, verification step, and final disposition. No subagent spawns another subagent.

* Use `general-purpose` subagents for `context`, `functional`, `standards`, `readiness`, `investigation`, `performance`, `accessibility`, and `sssc` posture checks.
* Dispatch guard-isolated specialist subagents directly from the parent for opt-in trust-and-safety vectors. Never route a guard-isolated vector through a `general-purpose` worker that tries to spawn a nested guard, and never substitute an unguarded `general-purpose` worker when a guard-isolated subagent is missing.
* Do not look for or dispatch legacy named `code-review-*` subagents.

### Guard-Isolated Specialist Dispatch Map

Resolve only the single dependency needed for the user's requested vector:

| Requested vector | Required companion plugin | Parent-dispatched worker or guard                                                                                                                                                                                                                                                    | Missing companion behavior                                                                 |
|------------------|---------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| `security`       | `hve-trust-and-safety`    | `Security Framework Assessor` (`<plugin>:security-assessor`), plus `Security Finding Verifier` (`<plugin>:security-verifier`) for candidate `FAIL` and `PARTIAL` verification                                                                                                        | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |
| `privacy`        | `hve-trust-and-safety`    | `Privacy Control Assessor` (`<plugin>:privacy-control-assessor`)                                                                                                                                                                                                                     | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |
| `rai`            | `hve-trust-and-safety`    | `RAI Governance Assessor` (`<plugin>:rai-governance-assessor`), plus `Security Finding Verifier` (`<plugin>:security-verifier`, `Domain=rai`) when verifying candidate gaps                                                                                                          | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |
| `sssc`           | `hve-trust-and-safety`    | `general-purpose` worker reading `supply-chain` posture references, plus parent-dispatched `CVE Reachability Assessor` (`<plugin>:cve-reachability-assessor`) for per-CVE OpenVEX reachability and `Security Finding Verifier` (`Domain=supply-chain`) when verifying candidate gaps | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |
| `accessibility`  | `hve-trust-and-safety`    | `general-purpose` worker (or inline parent run) activating the `accessibility` skill                                                                                                                                                                                                 | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |
| `performance`    | `hve-planning`            | `general-purpose` worker (or inline parent run) activating `architecture` (`mode=slo`) and checking stated project SLO budgets                                                                                                                                                       | Record `execution: "unavailable"` with a blocking limitation and leave coverage incomplete |

For every guard-isolated dispatch, supply the assigned `areaIds`, captured snapshot diff scope, required framework or focus, codebase or system profile, and a read-only write boundary. The guard returns bounded structured findings to the parent, and the parent writes the validated `results/<snapshot-id>/<work-id>.json` file and merges it.

## Scaling Tasks Across Vectors, Phases, and Areas

Choose inline execution, parallel subagents, or coordinator-delegated sessions from the actual diff size and user preferences:

* Review inline without subagents when the diff fits comfortably in one direct read with tightly coupled files.
* Fan out per area for `functional` review when changes span multiple independent subsystems. Allocate separate `functional` work items per area and launch parallel `general-purpose` tasks simultaneously, each focused on its assigned area's files, callers, SDKs, and abstractions.
* Batch independent functional phases in parallel, running `context`, `functional`, `standards`, and `readiness` side by side. `context` never blocks review tasks.
* Dispatch targeted non-functional work only when the user explicitly requests those vectors, scheduling area-scoped work items and dispatching only for those exact `(vector, area)` assignments.
* Launch bounded Phase 4 `investigation` tasks in parallel when verification uncovers distinct unresolved call-chain or contract questions.

## Required Contents of Every `general-purpose` Task Prompt

Subagents receive no parent custom instructions. Give every `general-purpose` task a self-contained prompt containing:

1. Skill and single-reference scope: instruct the worker to activate `code-review`, read `references/review-contract.md` plus only the single reference file for its assigned vector or phase, and forbid reading unrequested non-functional references or skills.
2. Assignment identity: repository absolute path, workspace-relative review root, `reviewId`, `snapshotId`, `workItemId`, assigned `areaIds`, `fileIds`, and `hunkIds`, `depth`, and exact output path (`results/<snapshot-id>/<work-id>.json`).
3. Concrete focus: specific questions, changed entry points, suspected side effects, candidate codebase APIs, SDKs, or abstractions to check, applicable acceptance criteria, or the bounded investigation question.
4. Write and authority boundary: keep reviewed source and Git state strictly read-only, write only the validated result via `node scripts/review.mjs result` (or return structured findings if running in memory), never touch `review-state.json` or `review.md`, never publish, and never spawn nested subagents.

## Model and Reasoning Precedence

Apply one precedence order whenever selecting subagent execution parameters:

1. Host constraints and explicit user restrictions first (including `reviewPreferences` and repository overrides).
2. Live options exposed by the subagent tool next, defaulting to the latest models in the calling model's family.
3. Subtask complexity and context size last.

Pass supported `model`, `reasoning_effort`, and `context_tier` fields explicitly when permitted. If an explicit setting is unsupported by the host, report the limitation instead of inferring an unavailable model or silently weakening isolation.

## Project Coordinator Integration

Adapt orchestration to whether the current session belongs to a coordinated Project:

* **Canvas-readiness handoff:** When coordinated by a Project or calling session, immediately notify the coordinator via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`) after initial capture writes `review-state.json`. Include `reviewId`, workspace-relative `state` path, target summary, and `session_id` (when known) so the coordinator can open or manage `hve-core-code-review`.
* **Session delegation:** Project children cannot spawn new app sessions directly. When review vectors, large subsystem areas, or user-requested non-functional reviews warrant dedicated agent sessions (or `reviewPreferences.<vector>.target` is `new-session` or `coordinator`), report the recommended breakdown (target, workspace-relative review root, `snapshotId`, vector or perspective, and areas of focus) to the Project coordinator via `send_session_message` (`purpose: "handoff"`, preserving `assignment_id`). Within your own session, continue orchestrating runtime subagents directly for local parallelism.
* **Standalone runs:** Without a Project coordinator, the main agent orchestrates all vectors, phases, and parallel subagents directly. If a vector's `reviewPreferences` requests `new-session`, hand off the canonical `.copilot-tracking/` review path and command cleanly.
