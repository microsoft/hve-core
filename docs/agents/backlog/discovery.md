# Discovery Workflow

The Discovery workflow finds and categorizes work from multiple sources, producing structured analysis files that feed triage and planning. Discovery is read-only and never creates or modifies an item.

Invoke it with `/backlog mode=plan discover` (or `/hve-core:backlog mode=plan discover` in VS Code). See the [Backlog skill reference](../../reference/skills/backlog) for optional `platform=` overrides.

## When to Use

* Starting a new sprint and surveying open work
* Reviewing work assigned to you or your team before a planning session
* Checking code changes on a feature branch that may relate to existing backlog items
* Searching for items matching specific criteria
* Mapping documents or PRDs to existing items

## What It Does

1. Resolves the backing tracker and runs its readiness check
2. Identifies items through the selected discovery path
3. Retrieves full item metadata using the platform's field vocabulary
4. Categorizes items by type, area, and current state
5. Produces structured analysis files with summaries and recommendations
6. Flags items that may need triage attention, such as unclassified, stale, or incomplete entries

> [!NOTE]
> Discovery stays separate from triage because finding work and deciding how to classify it call for different modes of review. Running them in separate passes reduces misclassification.

```mermaid
flowchart TD
    accTitle: Discovery workflow paths
    accDescr: Discovery starts by resolving the platform, then branches into a user-centric, artifact-driven, or search-based path.
    Start["Start Discovery"] --> Resolve["Resolve platform"]
    Resolve --> Choice{"Discovery Path"}
    Choice --> UC["User-Centric"]
    Choice --> AD["Artifact-Driven"]
    Choice --> SB["Search-Based"]
    UC --> Output["Planning Files"]
    AD --> Output
    SB --> Output
    Output --> Hand["Handoff to Triage"]
```

## Discovery Paths

### User-Centric Discovery

Finds items assigned to or recently modified by a specific user. Use this before sprint preparation to inspect your current backlog before planning new work. When an iteration is specified, results narrow to that sprint.

### Artifact-Driven Discovery

Analyzes local documents, branches, and commits, then maps them to existing items. This surfaces work related to active changes so you avoid duplicate effort and identify items your branch may resolve. The workflow reads git diff output or document content and searches for matches by keyword, component area, and description overlap.

### Search-Based Discovery

Queries the tracker using criteria you define, including types, states, areas, and keywords. Use this for inventory checks such as finding unassigned items, bugs in one component, or new items missing categorization.

## Platform Differences

The discovery paths stay identical across trackers while the query surface underneath adapts to the resolved platform.

| Aspect                 | Azure DevOps                       | GitHub                      | Jira                                                 |
|------------------------|------------------------------------|-----------------------------|------------------------------------------------------|
| Assigned-work query    | `wit_my_work_items`                | `assignee:@me` issue search | Jira Query Language (JQL) `assignee = currentUser()` |
| Iteration-scoped query | `wit_get_work_items_for_iteration` | Milestone filter            | JQL `sprint in openSprints()`                        |
| Free-text search       | `search_workitem`                  | Issue search qualifiers     | JQL text operators                                   |
| Categorization read    | Area Path, Tags, Priority          | Labels                      | Components, Labels, Priority                         |

> [!NOTE]
> Jira field availability varies by instance. Custom fields such as story points carry instance-assigned IDs, so the workflow discovers them rather than assuming a fixed name.

## Output Artifacts

Discovery writes to the tracking root for the resolved platform: `.copilot-tracking/workitems/` for Azure DevOps, `.copilot-tracking/github-issues/` for GitHub, and `.copilot-tracking/jira-issues/` for Jira.

The analysis and plan filenames follow platform bindings resolved by `/backlog`:

| File             | Azure DevOps           | GitHub              | Jira                |
|------------------|------------------------|---------------------|---------------------|
| Progress log     | `planning-log.md`      | `planning-log.md`   | `planning-log.md`   |
| Analysis file    | `artifact-analysis.md` | `issue-analysis.md` | `issue-analysis.md` |
| Plan file        | `work-items.md`        | `issues-plan.md`    | `issues-plan.md`    |
| Reviewed handoff | `handoff.md`           | `handoff.md`        | `handoff.md`        |

These filenames apply to discovery runs. PRD decomposition (`mode=decompose`) resolves its own bindings under `<tracking-root>/prds/<scope-name>/`, so keep workflow directories separate.

Discovery writes under `<tracking-root>/discovery/<scope-name>/`:

* `planning-log.md` records search terms, resolved platform, discovered items, and phase tracking.
* The resolved analysis file records extracted requirements and field values (artifact-driven path only).
* The resolved plan file serves as the source of truth for planned operations (artifact-driven path only).
* `handoff.md` holds the reviewed summary that downstream workflows consume.

```text
<tracking-root>/discovery/<scope-name>/
├── planning-log.md       # Search terms, discovered items, and phase tracking
├── <analysis-file>.md    # Extracted requirements and field values (artifact-driven only)
├── <plan-file>.md        # Source of truth for planned operations (artifact-driven only)
└── handoff.md            # Reviewed summary for the next workflow
```

## Next Steps

* [Triage](triage): Classify the items discovery surfaced.
* [Sprint Planning](sprint-planning): Organize discovered work into an iteration.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
