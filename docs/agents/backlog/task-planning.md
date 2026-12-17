# Task Planning Workflow

Task planning turns your assigned work into an ordered, implementation-ready plan. Separating retrieval from enrichment keeps refreshing your assigned set cheap and repeatable while making deeper enrichment explicit and reviewable.

Invoke `/backlog mode=plan my-work` to retrieve assigned items, then `/backlog mode=plan task-plan` to enrich them. In VS Code with a plugin installed, use `/hve-core:backlog` or `/hve-delivery:backlog`. See the [Backlog skill reference](../../reference/skills/backlog) for details.

## When to Use

* Starting your day and deciding what to pick up
* Holding several assigned items and needing a justified order
* Turning an assigned item into an implementation-ready handoff

## Stage 1: Retrieve

Retrieval queries the tracker for work assigned to you, captures each item's current field values, and writes them to a planning file. Re-running retrieval refreshes the file without discarding enrichment already recorded against items that still exist.

## Stage 2: Enrich

Enrichment reads the retrieved set and builds an implementation handoff:

1. Hydrates each item with full field values and its comment history
2. Establishes parent and child context so an item is not planned in isolation
3. Orders items by priority, state, blocking relationships, and iteration proximity
4. Selects a top recommendation and records why it ranks first
5. Writes an implementation-ready handoff

Comment history is retained rather than summarized away. A decision recorded in a comment weeks earlier often explains why an item is shaped the way it is.

## Platform Differences

| Aspect            | Azure DevOps                       | GitHub                 | Jira                           |
|-------------------|------------------------------------|------------------------|--------------------------------|
| Assignment query  | `wit_my_work_items`                | `assignee:@me`         | JQL `assignee = currentUser()` |
| Hydration         | Required batch follow-up           | Included in issue read | Included in issue read         |
| Comment retrieval | Work item comments API             | Issue comments         | Issue comments                 |
| Ordering inputs   | Priority, Severity, Iteration Path | Labels, Milestone      | Priority, Sprint, Rank         |

> [!NOTE]
> Azure DevOps returns identifiers from the assignment query and requires a second batched call for field values. GitHub and Jira return fields in the initial read.

## Output Artifacts

Task planning writes into the standard planning structure under planning type `current-work` and scope name `my-assigned-work-items`. Analysis and plan filenames follow the platform bindings resolved by `/backlog` (`artifact-analysis.md` and `work-items.md` for Azure DevOps, or `issue-analysis.md` and `issues-plan.md` for GitHub and Jira).

```text
<tracking-root>/current-work/my-assigned-work-items/
├── planning-log.md         # Retrieval results, progress, and discoveries
├── <analysis-file>.md      # Hydrated items and their field values
├── <plan-file>.md          # Planned operations for the selected work
└── task-planning-logs.md   # Per-item enrichment, context, and the top recommendation
```

`task-planning-logs.md` is append-only across runs: a subsequent pass adds missing item sections and updates the progress summary rather than rewriting earlier notes.

## Next Steps

* [Sprint Planning](sprint-planning): See how your slice fits the wider iteration.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
