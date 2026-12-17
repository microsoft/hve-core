# Understanding the RPI Workflow

RPI starts by inspecting your project and planning the change. It saves the plan in `.copilot-tracking/` so another session can review the work. Ask for research if local files don't answer a question.

In Copilot CLI (or with a repository copy in VS Code), invoke `/rpi` directly. In VS Code with a plugin installed, add the plugin prefix: `/hve-core:rpi` for All (`hve-core`) or `/hve-base:rpi` for `hve-base`.

* Core flow: Plan (`phase=plan`) -> Implement (`phase=implement`) -> Review (`phase=review`, fresh context by default) -> Follow-up
* Selectable optional phases (chat or RPI Workflow canvas): Challenge (`phase=challenge`), Research (`phase=research`), Critique (`phase=critique`), and Refine (`phase=refine`)
* Resumable workflow: `/rpi phase=full`
* Standalone on demand: Walkthrough (`phase=walkthrough`)

## Why Use RPI

Multi-file changes benefit from separating planning, execution, and independent review. Keeping saved plans, change logs, and review records under `.copilot-tracking/` lets an isolated subagent or a separate session critique a plan, implement changes, or review delivered code without inheriting earlier reasoning.

* Starts in Plan (`/rpi phase=plan`), inspecting local context first and invoking Research only when local files don't answer a question.
* Isolates Review (`/rpi phase=review`) and optional Critique (`/rpi phase=critique`) in fresh context by default so an agent does not review its own work.
* Runs phases in the current session, via subagents, or in dedicated child sessions coordinated by a Project (`execution_plan` in session state).
* Lets you adjust optional phases and per-phase preferences for the current session or explicitly save them to `AGENTS.md` or a repository RPI skill.

> [!TIP]
> See [Why the RPI Workflow Works](why-rpi) for the rationale behind phase boundaries and fresh-context review.

## Core Lifecycle Phases

### Plan with `/rpi phase=plan`

`/rpi phase=plan` writes a task-centered plan and stops before implementation. Starting a full workflow in Plan is different from running only `phase=plan`, because `phase=full` can continue automatically depending on the mode you choose. Plan inspects the local codebase, tests, docs, and supplied context directly to write:

```text
.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md
```

When local files don't answer a question, planning pulls in Research (`phase=research`) on demand.

The plan uses stable `Pxx` phase IDs and `Pxx-Txx` task IDs with matching `<!-- rpi:... -->` markers. It opens with an executive summary and a Phase Checklist containing a Mermaid change map (with a Before diagram when connections change). Each task carries `Goals:`, `Requirements:`, `Details:`, `References:`, and `Dependencies:` blocks.

For complex, multi-phase, or architectural plans, planning recommends and includes optional fresh-context Critique (`phase=critique`, `PC-xxx` findings). For small straightforward plans it skips critique by default, while honoring any chat or canvas override.

### Implement with `/rpi phase=implement`

`/rpi phase=implement` executes approved `Pxx` or `Pxx-Txx` tasks in plan order, parallelizing file-disjoint work when beneficial, updating checkboxes immediately after evidence exists, adding `Guidance:` pointers for later tasks, and logging behavioral changes and validation in:

```text
.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md
```

Out-of-scope discoveries stay outside the approved scope and are recorded under `## Follow-Up Items`.

### Review with `/rpi phase=review`

`/rpi phase=review` runs in a fresh isolated subagent or fresh session by default, reading `.copilot-tracking/` artifacts and `git diff` so the reviewer does not self-review its own reasoning. It reconciles requirements, task completion, critique dispositions, business alignment, changes, and validation into:

```text
.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md
```

Use Refine (`/rpi phase=refine`) to remove unnecessary code or revise the design (writing `{{task_slug}}-refinement.md`). The skill decides whether to include refinement from work scope and complexity, and you can request or disable it anytime via chat or the [RPI Workflow canvas](rpi-workflow-canvas). Both records keep execution status (`Complete`, `Partial`, `Blocked`) separate from outcome.

After a session's initial Review, repeated loops in the same session skip extra reviews for localized fixes and run a `surface`-depth check only for significant architectural or contract changes (unless you explicitly request a full review).

For standalone code reviews of any pull request, branch diff, commit, or local changes outside an RPI plan, use `/code-review` (`/hve-core:code-review` or `/hve-base:code-review` in VS Code). When your host supports canvases, `/code-review` opens the Code Review canvas (`hve-core-code-review`) beside the chat.

### Follow-up

In Follow-up, decide what to fix, investigate, or defer. Accepted `RV-xxx` and `RF-xxx` findings feed back into planning as new `Pxx` phases, route evidence gaps to Research, hand broader redesigns off to a separate RPI session, or close out cleanly once acceptance criteria hold.

## Optional Phases and Standalone Modes

Enable, request, skip, or disable optional phases anytime via slash commands, chat, or the RPI Workflow canvas (`optional_skills` in session state):

* Challenge (`/rpi phase=challenge`): grill assumptions, boundaries, and unstated decisions with one sharp non-leading question per turn before planning or acting. Skippable anytime once started (`.copilot-tracking/challenges/`).
* Research (`/rpi phase=research`): gather and synthesize codebase (`C#`) and external (`W#`) evidence directly before planning or on demand from planning (`.copilot-tracking/research/`).
* Critique (`/rpi phase=critique`): optional fresh-context independent critique (`PC-xxx`) before Implementation (`.copilot-tracking/reviews/plans/`).
* Refine (`/rpi phase=refine`): remove unnecessary code or revise the design (`RF-xxx`) as an optional part of Review (`.copilot-tracking/reviews/logs/`).

You can also invoke Walkthrough (`/rpi phase=walkthrough`) directly whenever you want a guided explanation of code, UI flows, or `.copilot-tracking/` artifacts. Walkthrough writes a record under `.copilot-tracking/walkthroughs/` only if you make a decision or request a change. It is standalone and never canvas-toggled.

## RPI Entry Modes

Invoke `/rpi` in Copilot CLI (or `/hve-core:rpi` for All and `/hve-base:rpi` for `hve-base` in VS Code) with the entry mode that fits your work:

| Command                  | Tier               | Use it when                                                                               |
|--------------------------|--------------------|-------------------------------------------------------------------------------------------|
| `/rpi phase=full`        | Resumable workflow | You want resumable multi-phase state, multi-session handoffs, and the RPI Workflow canvas |
| `/rpi phase=plan`        | Core phase         | You want a plan only and a clean stop before implementation                               |
| `/rpi phase=implement`   | Core phase         | Execute approved `Pxx` / `Pxx-Txx` tasks and record changes                               |
| `/rpi phase=review`      | Core phase         | Run fresh-context acceptance reconciliation (`RV-xxx`)                                    |
| `/rpi phase=challenge`   | Optional phase     | Pressure-test assumptions and framing before acting                                       |
| `/rpi phase=research`    | Optional phase     | Investigate unknowns directly or on demand from planning                                  |
| `/rpi phase=critique`    | Optional phase     | Independently critique a complex plan before Implementation                               |
| `/rpi phase=refine`      | Optional phase     | Remove unnecessary code or revise the design as part of Review (`RF-xxx`)                 |
| `/rpi phase=walkthrough` | Standalone mode    | Understand existing code, UI, or tracking artifacts step by step                          |
| `/code-review`           | Separate skill     | Review any PR, branch comparison, commit, or local diff with optional Code Review canvas  |
| `/rpi-tracking-audit`    | Separate skill     | Check where each task stands and whether its tracking artifacts still agree, read-only    |

Run `/rpi phase=full` and choose **Plan with me** to stop before implementation. Check the proposed folders and exclusions, then tell Copilot when to begin. If you choose **Handle it end to end**, Copilot can continue through review without a separate plan approval prompt. Pass `mode=manual` to stop for approval at every phase transition. For a plan only, run `/rpi phase=plan`.

> [!TIP]
> When your host shows canvases, `/rpi phase=full` opens the [RPI Workflow canvas](rpi-workflow-canvas) (`hve-core-rpi-workflow`) beside the chat so you can follow phases across single or coordinated sessions, answer decisions, adjust optional phases and per-phase preferences for the current session, or save those preferences to `AGENTS.md` or a repository RPI skill.

## Managing Context Between Phases

Because plans, change logs, and review records live on disk under `.copilot-tracking/`, you can run `/clear`, start a fresh session, or dispatch isolated subagents without losing task identity, decisions, or progress:

```text
[optional challenge / research] -> plan [+ optional critique] -> changes -> fresh-context review [+ optional refine] -> follow-up
```

To resume, give Copilot the saved plan and change log. Include the critique if one ran. For details on context isolation, see [Context Engineering](context-engineering).

## Quick Start

1. Run `/rpi phase=full` and choose **Plan with me** (or pass `mode=manual`) to stop before implementation, or run `/rpi phase=plan` for a plan only.
2. Pull in `/rpi phase=challenge` or `/rpi phase=research` if framing or local files leave questions open.
3. Implement approved tasks with `/rpi phase=implement`.
4. Verify with fresh-context `/rpi phase=review` (plus optional `/rpi phase=refine` if the change could be simpler), then decide what to fix, investigate, or defer in Follow-up.

## Next Steps

* [Why the RPI Workflow Works](why-rpi): Understand why phase separation and fresh-context review improve reliability
* [Using RPI Together](using-together): Follow a complete end-to-end walkthrough
* [Context Engineering](context-engineering): Why context isolation matters
* [RPI Walkthrough](rpi-walkthrough): Explore code or artifacts through a guided explanation
* [RPI Workflow Canvas](rpi-workflow-canvas): Follow and steer a session phase by phase beside the chat
* [Skills Reference](../reference/skills/): All available consolidated skills
* [Agents Reference](../reference/agents/): Guard-isolated specialist subagents

## See Also

* [Engineer Guide](../hve-guide/roles/engineer): Role-specific guide for engineers using RPI
* [Tech Lead Guide](../hve-guide/roles/tech-lead): Architecture review and AI customization workflows
* [Stage 6: Implementation](../hve-guide/lifecycle/implementation): Where RPI fits in the project lifecycle

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
