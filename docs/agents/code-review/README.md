# Code Review

Code Review runs through the consolidated `/code-review` skill (`hve-base` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:code-review` or `/hve-base:code-review`. The workflow prioritizes functional review so changed code meets the codebase contribution bar, catches unintended side effects and regressions, reuses existing APIs, SDKs, and abstractions, and removes unneeded edge-case checks.

Keep `/code-review` distinct from RPI acceptance review (`/rpi phase=review`), which evaluates an RPI implementation pass against its approved plan.

Each review captures the target once as an immutable snapshot. Functional review runs first by default, while non-functional vectors (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`) and external BRD, PRD, or ADR alignment remain unloaded unless you request them for specific areas or the whole review.

Findings and discussion comments carry vector pills alongside severity, and `review.md` remains yours to edit before anything reaches a pull request. See the [Code Review skill reference](../../reference/skills/code-review) for full arguments and rules.

## Why Use Code Review

Code Review focuses reviewer attention on functional contribution quality first while keeping evidence traceable:

| Need                        | How Code Review handles it                                                                                                                          |
|-----------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| Review the change you mean  | Reviews a PR or MR, a named branch comparison, a commit, staged or unstaged local changes, or selected code, asking when the target is ambiguous    |
| Functional review first     | Checks codebase requirements, standards, unintended side effects, refactored paths, missed APIs or SDKs, missed abstractions, and unneeded branches |
| Zero non-functional clutter | Security, RAI, SSSC, performance, privacy, accessibility, and BRD, PRD, or ADR alignment stay unloaded unless you explicitly request them           |
| Vector-tagged findings      | Findings and comments carry vector pills (`functional`, `security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`) alongside severity    |
| Human control               | You edit `review.md`, and staging or posting to a pull request from an interactive review requires your explicit consent                            |

> [!TIP]
> To try the workflow, stage a small change and run `/code-review staged changes`. Read the generated `review.md` before acting on any finding.

## Start a Review

Invoke `/code-review` in Copilot Chat (or `/hve-core:code-review` / `/hve-base:code-review` in VS Code), optionally naming a target and options:

```text
/code-review [target] [vectors=functional|security,rai,sssc,performance,privacy,accessibility] [depth=basic|standard|comprehensive] [mode=sweep|guided]
```

Example invocations:

```text
/code-review PR #482
/code-review feature/search compared with main
/code-review staged changes depth=comprehensive
/code-review src/auth/ vectors=functional,security mode=guided
```

Code Review supports these targets:

| Target                        | What Code Review captures                                                                                                                      |
|-------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| Pull request or merge request | Provider identity, base and head revisions, description, required checks, template checkboxes, linked issues, and inline and timeline comments |
| Branch comparison             | The named base and head, compared from their merge base unless you ask for a direct comparison                                                 |
| Commit                        | The commit against its parent, or against a base you name (a merge commit requires an explicit base)                                           |
| Local changes                 | Staged, unstaged, or combined working-tree changes                                                                                             |
| Selected code                 | The paths and line ranges you name                                                                                                             |

Code Review never guesses a base branch, fetches, or checks out branches. It asks when target identity is ambiguous. A PR review never mixes in uncommitted local edits. If you request a local overlay, Code Review treats it as a separate review that cannot produce PR inline comments. When provider reads are partial or unavailable, the review records the gap rather than treating discussion as empty.

## Choose the Scope

Independent options shape a review: mode decides when Code Review pauses for input, vectors pick perspectives, and depth sets how far each perspective traces the change.

### Sweep and Guided Modes

| Mode              | Behavior                                                                                  |
|-------------------|-------------------------------------------------------------------------------------------|
| `sweep` (default) | After the target is clear, Code Review shows a compact scope summary and continues        |
| `guided`          | Code Review waits for your choice of areas, perspectives, or depth at each decision point |

In both modes the chosen scope remains visible and you can override it. Material ambiguity, such as an unclear target, always pauses for your input.

### Functional Default and Opt-In Non-Functional Vectors

| Category                  | Perspectives and vectors                                             | When it runs                                                                                                                                      |
|---------------------------|----------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| Functional (default)      | `functional`, `standards`, `readiness` (vector: `functional`)        | Runs by default on every review to verify contribution quality, standards, bugs and side effects, API or SDK reuse, abstractions, and clean paths |
| Opt-in non-functional     | `security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility` | Runs only when explicitly requested by you (in chat, arguments, or the Code Review canvas) for specific areas or across all areas                 |
| Opt-in plan/doc alignment | BRD, PRD, ADR alignment and Security Plan Drift                      | Loaded only when explicitly requested by you and never scanned or preloaded during a default functional review                                    |

Requesting an opt-in vector on one area (for example, `security` on an auth area and `sssc` plus `rai` on a dependency or prompt area) schedules work only on those areas. Adding a vector to a finished review reopens the review until that work finishes, then re-renders `review.md`.

### Depth

Depth sets how far each selected perspective traces the change, independently of selected vectors:

| Depth                | What each perspective checks                                              |
|----------------------|---------------------------------------------------------------------------|
| `basic`              | The changed path and its immediate contract                               |
| `standard` (default) | Relevant consumers, error paths, and validation evidence                  |
| `comprehensive`      | Demonstrated high-risk interactions and deeper missing-evidence walkbacks |

Code Review uses `standard` unless you choose another depth or concrete risk in the change justifies a different recommendation. No depth authorizes source edits or a repository-wide audit.

## Vectors, References, and Parallel Task Orchestration

All review guidance lives inside `plugins/base/skills/code-review/` and its on-demand `references/` directory:

:::table{caption="Review phases, perspectives, vector pills, and on-demand references"}

| Phase or perspective | Vector pill     | Reference (loaded only when active) | Focus                                                                                                                  |
|----------------------|-----------------|-------------------------------------|------------------------------------------------------------------------------------------------------------------------|
| `functional`         | `functional`    | `references/functional.md`          | Contribution bar, bugs and side effects, refactored paths, missed APIs or SDKs, missed abstractions, unneeded branches |
| `standards`          | `functional`    | `references/standards.md`           | Applicable repository instructions and language or domain skills with cited provenance                                 |
| `readiness`          | `functional`    | `references/readiness.md`           | PR description, linked issues, checklists, required checks, validation evidence, and changed documentation             |
| `context`            | n/a (phase)     | `references/context.md`             | Factual overview of changed areas, `reasons`, `changeMap`, and symbol or call-path explanations                        |
| `investigation`      | n/a (phase)     | `references/investigation.md`       | Bounded walkback answering a specific evidence gap without restarting the review                                       |
| `security`           | `security`      | `references/security.md`            | Opt-in: trust-boundary weaknesses, auth, secrets, injection, and requested Security Plan Drift (`/security`)           |
| `rai`                | `rai`           | `references/specialist.md`          | Opt-in: model calls, prompts, human oversight, disclosure, and misuse paths (`/responsible-ai`)                        |
| `sssc`               | `sssc`          | `references/specialist.md`          | Opt-in: dependencies, lockfiles, SHA pinning, workflow permissions, and provenance (`/supply-chain`)                   |
| `performance`        | `performance`   | `references/specialist.md`          | Opt-in: complexity growth, blocking I/O, memory retention, and stated SLO budgets (`/architecture` `mode=slo`)         |
| `privacy`            | `privacy`       | `references/specialist.md`          | Opt-in: personal data collection, logging, storage, minimization, retention, and deletion (`/privacy`)                 |
| `accessibility`      | `accessibility` | `references/accessibility.md`       | Opt-in: interaction, keyboard, focus, semantics, and WCAG or ARIA barriers (`/accessibility`)                          |

:::

Parallel orchestration keeps every worker directly under the parent session with zero nested subagents:

* Small or tightly coupled changes run inline in the parent session.
* Multi-area or multi-perspective functional work dispatches parallel `general-purpose` tasks, each reading `references/review-contract.md` plus only its assigned reference file and writing only its assigned result JSON.
* Opt-in specialist vectors dispatch published guard-isolated subagents directly from the parent (`Security Framework Assessor`, `Privacy Control Assessor`, `RAI Governance Assessor`, `CVE Reachability Assessor`, and `Security Finding Verifier`) when `hve-trust-and-safety` or All `hve-core` is installed.
* On focused installs (such as `hve-base` without `hve-trust-and-safety` or `hve-planning`), if a requested specialist subagent or owning criteria skill is absent, `/code-review` records `execution: "unavailable"` with a blocking limitation and leaves `outcome: null` rather than substituting an unguarded worker.

The standards perspective resolves criteria from repository instructions and Workspace-origin skills matching the changed files. See [Language Skills](language-skills) to author custom standards checks.

## How a Review Runs

```mermaid
flowchart TD
  accTitle: Code Review workflow
  accDescr: Code Review resolves the target, captures one immutable snapshot, sets scope, reviews inline or with parallel workers, verifies findings, and renders an editable report. Posting to a pull request is a separate step that needs human consent.
  T["Resolve target"] --> C["Capture snapshot"]
  C --> S["Set scope:<br/>areas, perspectives, depth"]
  S --> D{"Fits one<br/>direct pass?"}
  D -- Yes --> I["Review inline"]
  D -- No --> P["Parallel workers"]
  I --> V["Verify findings and<br/>record dispositions"]
  P --> V
  V --> R["Render review.md"]
  R --> H["You review and edit"]
  H -.->|"explicit consent"| PUB["Stage or post to the PR"]
```

1. Code Review resolves the target and revisions, asking when anything is ambiguous.
2. The helper CLI (`scripts/review.mjs`) captures the change once. Code Review groups every captured file into areas with intent, before and after behavior, and entry points, accounting for lockfiles, config, renames, deletions, and omitted files.
3. Code Review records the scope and reviewer choices, assigning each acceptance criterion one owner (`functional` for behavior, `readiness` for deliverable-only criteria).
4. Selected perspectives run inline or through parent-dispatched parallel workers and guard-isolated subagents.
5. Code Review verifies returned claims against captured anchors and counter-evidence (dispatching `Security Finding Verifier` directly for opt-in `security`, `rai`, or `sssc` candidates), deduplicates overlaps, and records dispositions (`accepted`, `disputed`, `deferred`, or `rejected`) with reasons.
6. Explicitly requested integrations run when confirmed sources exist.
7. The helper CLI renders `review.md`, preserving human edits and the canonical CAUTION disclaimer.

| Integration         | Runs when                                                                                                           | Result                                                                                                        |
|---------------------|---------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------|
| Business alignment  | You explicitly request alignment and supply or confirm BRD, PRD, or ADR sources                                     | Drift findings rated with the shared alignment rubric against each source at the base revision                |
| Security Plan Drift | You explicitly request drift correlation against a confirmed security plan baseline with accepted security findings | Accepted security findings correlated with the baseline security plan                                         |
| Specialist referral | A broader audit beyond the diff is warranted for a domain not selected in the current run                           | A named follow-up to `/security`, `/privacy`, `/responsible-ai`, or `/supply-chain` without running it inline |

## Review Records and the Report

Every review persists under its own folder:

```text
.copilot-tracking/reviews/code-reviews/<date>/<review-id>/
├── snapshots/<snapshot-id>/
│   ├── snapshot.json
│   └── files/
├── review-state.json
├── results/<snapshot-id>/<work-id>.json
├── feedback.json
└── review.md
```

The `code-review` skill's [review contract](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/references/review-contract.md) defines each file:

| Record                                 | Owner              | Contents                                                                                |
|----------------------------------------|--------------------|-----------------------------------------------------------------------------------------|
| `snapshot.json` and `files/`           | Helper CLI         | Immutable capture of the target, changed files and hunks, discussion, and omissions     |
| `review-state.json`                    | Code Review        | Scope, reviewer choices, areas, work items, verified findings, limitations, and outcome |
| `results/<snapshot-id>/<work-id>.json` | Assigned worker    | One work item's coverage, findings, observations, and limitations                       |
| `feedback.json`                        | Code Review canvas | Feedback sent from the canvas, including requests to add or disable a reviewer          |
| `review.md`                            | You                | Human-editable review report                                                            |

Review IDs include a random identifier so a second review of the same branch gets its own folder. Resuming a review reuses its snapshot when repository and target match. When evidence changes, a new capture archives prior state and resets coverage while keeping earlier snapshots, feedback, and reports intact.

### Findings and Outcome

Each finding states a claim and consequence, anchors it to captured lines, cites the applied criterion when applicable, and suggests a remediation. Severity (`Critical`, `High`, `Medium`, or `Low`) reflects consequence, with no numeric confidence scores. Proposed findings remain unverified until the parent verifies them and records a disposition with a reason. Disputed and deferred findings stay visible in the report.

| Completed review                      | Outcome                 |
|---------------------------------------|-------------------------|
| Any retained Critical or High finding | `request_changes`       |
| Only Medium or Low findings           | `approve_with_comments` |
| No retained findings                  | `approve`               |

When required work is blocked, unavailable, skipped, or stale, or a blocking limitation exists, execution status is `incomplete` and `outcome` stays empty. Complete coverage and an empty findings list are reported separately.

### The Report

`review.md` holds target and coverage metadata, verified findings, context and limitations, and the CAUTION disclaimer with an unchecked human-review checkbox. Pull request and merge request reports add a comment draft with its proposed event and unchecked posting checkbox. Only a human checks either box.

Your edits to `review.md` are authoritative. Rendering updates `review.md` only while the file matches its last generated output. If you edited `review.md`, rendering stops and reconciles edits with you.

## Code Review Canvas

When your host supports canvases and `hve-core-code-review` is available (via the `hve-core` or `hve-base` plugin), Code Review opens it beside chat to display captured changes, coverage, findings, PR discussion, and your feedback in a read-only panel.

| The canvas can                                               | The canvas cannot                                                        |
|--------------------------------------------------------------|--------------------------------------------------------------------------|
| Show captured changes, coverage, findings, and PR discussion | Change coverage, dispositions, or human sign-off                         |
| Queue and send your feedback to Code Review                  | Stage, post, approve, or merge anything                                  |
| Keep unsent drafts private                                   | Create another review or delete an earlier one                           |
| Request additional perspectives or disable opt-in ones       | Run a reviewer itself, since Code Review schedules it on feedback pickup |
| Dismiss unsent feedback with Undo                            | Take back an item already collected by Code Review                       |

Code Review collects canvas feedback at dispatch and completion boundaries, before material decisions, and at closeout. If the canvas is absent, the review continues in chat with the same evidence and records. See the [Code Review Canvas guide](canvas) for panel details.

## Publishing to a Pull Request

Saving `review.md`, staging a draft review on your Git host, and posting are separate steps. Neither the canvas nor `scripts/review.mjs` can stage or post. Before staging or posting:

1. Code Review displays retained Critical or High findings and any unopened areas, asking you to inspect them or explicitly acknowledge proceeding.
2. It links `review.md` and the PR comment draft, asking you to confirm target, event, and comments. Posting the general comment also requires its human checkbox.
3. Right before submission, it re-reads PR identity, open or closed state, base and head revisions, and inline anchors, stopping on any mismatch until you agree how to refresh.
4. It records staged or posted provider IDs separately from findings and coverage.

Code Review never resolves threads, approves, or merges as a side effect. Local working-tree or selected-code reviews cannot post PR inline comments, and local stakeholder notes are never published.

## Automated PR Review

The repository PR Review workflow activates `/code-review` in host-managed, non-interactive mode when a user with write access comments `/review`:

| Setting      | Value                                                              |
|--------------|--------------------------------------------------------------------|
| Perspectives | Functional by default, plus any vectors configured by the workflow |
| Depth        | `basic`                                                            |
| Execution    | Inline without interactive prompts                                 |
| Output       | Owned by the host workflow, including any review it submits        |

In host-managed runs, Code Review skips routine questions and keeps state in memory when tracking writes are disallowed while enforcing the same anchor, verification, and incomplete-coverage rules. See [Agentic Workflows](../../architecture/agentic-workflows) for trigger rules and maintainer advisory details.

## What You Need

| Requirement          | Details                                                                                                                    |
|----------------------|----------------------------------------------------------------------------------------------------------------------------|
| GitHub Copilot host  | VS Code (Copilot harness), GitHub Copilot app, or Copilot CLI                                                              |
| HVE Core             | The `hve-core` or `hve-base` plugin (add `hve-trust-and-safety` for opt-in security, RAI, SSSC, privacy, and a11y vectors) |
| Git                  | Target revisions must exist in your local clone because Code Review never fetches or checks out branches                   |
| Node.js              | Runs `scripts/review.mjs` to capture snapshots, update review state, and render `review.md`                                |
| Provider read access | Optional for PR metadata, checks, linked issues, and comments (missing access is recorded as unavailable)                  |
| Canvas support       | Optional and needed only for the `hve-core-code-review` panel                                                              |

Code Review works with any programming language. Standards and accessibility coverage depend on the instructions and skills available for the changed files. When none apply, the perspective records the gap rather than reporting a pass.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
