# Using Workflows Together

Run each `/backlog` workflow separately or pass its reviewed Markdown output to the next.

## The Pipeline

```mermaid
flowchart LR
    accTitle: Backlog workflow sequences
    accDescr: Discovery feeds Triage, which feeds Sprint Planning, which feeds Execution. My Work feeds Task Planning, which also feeds Execution.
    D["Discovery"] --> T["Triage"]
    T --> S["Sprint Planning"]
    S --> E["Execution"]
    M["My Work"] --> K["Task Planning"]
    K --> E
```

Every arrow represents a handoff file you review before continuing. Nothing advances or writes to your tracker automatically.

## A Full Pass

### 1. Survey the backlog

```text
/backlog mode=plan discover
```

The skill resolves your tracker, runs its readiness check, and asks which discovery path fits. Choose the search-based path for a broad inventory, then review the analysis file before continuing.

### 2. Classify what you found

```text
/clear
/backlog mode=plan triage
```

Point triage at the discovery handoff. It classifies each item, flags duplicate candidates with per-dimension similarity reasoning, and writes `triage-plan.md`. Review duplicate candidates carefully because ambiguous pairs require human judgment regardless of autonomy tier.

### 3. Organize into an iteration

```text
/clear
/backlog mode=plan sprint
```

Sprint planning discovers the target iteration, derives its window, and maps classified items into it with coverage and capacity analysis. On GitHub, verify the derived window basis recorded in the planning file because milestones carry no start date.

### 4. Preview and apply the changes

```text
/clear
/backlog mode=execute run
```

Execution starts with destination confirmation, human-review checkbox checks, content sanitization, and a dry-run preview (`handoff-dryrun.md`). Once the preview matches your intent, confirm the live run to execute operations in dependency order and record checkpoints in `handoff-logs.md`.

> [!IMPORTANT]
> Clear context between workflows with `/clear`. Each stage operates independently, and mixing contexts degrades results.

## The Shorter Daily Loop

Most days need only your assigned work slice:

```text
/backlog mode=plan my-work
/backlog mode=plan task-plan
```

Retrieval refreshes your assigned items, and task planning includes parent and child items and comment history before writing an ordered recommendation.

## Resuming After an Interruption

```text
/backlog mode=plan resume
```

Planning is read-only. Use `/backlog mode=plan resume` to recover planning context and see where work stopped. To continue an interrupted update, rerun `/backlog mode=execute run` with the reviewed handoff. It skips successful operations recorded in `handoff-logs.md` and rebuilds temporary identifier mappings.

## Where Handoff Files Live

All artifacts sit under the tracking root for the resolved platform.

| Platform     | Tracking root                      |
|--------------|------------------------------------|
| Azure DevOps | `.copilot-tracking/workitems/`     |
| GitHub       | `.copilot-tracking/github-issues/` |
| Jira         | `.copilot-tracking/jira-issues/`   |

Edit the Markdown handoff file before running execution so changes are reviewed before they reach your tracker.

## Related Workflows

* PRD hierarchy decomposition runs through `/backlog mode=decompose`, converting a requirements document into a validated work-item hierarchy without touching a tracker until you run `/backlog mode=execute`. See [PRD Planning](../ado-backlog/prd-planning).
* Pull requests, merge requests, and pipeline inspection run through `/git-workflow` (`mode=pr-ado`, `mode=build-ado`, `mode=pr-github`, and `mode=gitlab`). See [Pull Request Creation](../ado-backlog/pr-creation) and [Build Monitoring](../ado-backlog/build-monitoring).

## Next Steps

* [Why Backlog Management Works](why-backlog-management): The reasoning behind read-only planning versus gated execution.
* [Execution](execution): The safety protocols that gate tracker changes.
* [Backlog skill reference](../../reference/skills/backlog): Complete mode and platform reference.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
