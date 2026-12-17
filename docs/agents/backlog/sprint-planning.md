# Sprint Planning Workflow

The Sprint Planning workflow organizes work into the platform's iteration container with coverage analysis, capacity tracking, dependency review, and gap detection. Sprint planning is read-only and produces a reviewable plan without changing your tracker.

Invoke it with `/backlog mode=plan sprint` (or `/hve-core:backlog mode=plan sprint` in VS Code). See the [Backlog skill reference](../../reference/skills/backlog) for full mode details.

## When to Use

* Preparing an upcoming iteration
* Assessing whether planned scope fits available capacity
* Checking a work-item hierarchy for decomposition gaps
* Reviewing dependencies before committing to scope

## What It Does

1. Resolves the backing tracker and its iteration container
2. Discovers the target iteration and derives its window
3. Analyzes coverage across hierarchy levels
4. Assesses planned scope against capacity signals
5. Flags dependencies, gaps, and items that do not fit
6. Produces an iteration plan for review

Sprint planning coordinates discovery and triage inline when the backlog is not already prepared: discovery collects the candidate set, triage classifies it, and sprint planning organizes the result.

## The Iteration Container

Iteration containers represent the largest platform difference across supported trackers.

| Binding             | Azure DevOps                     | GitHub                       | Jira                                      | GitHub capability status |
|---------------------|----------------------------------|------------------------------|-------------------------------------------|--------------------------|
| Container           | Iteration Path                   | Milestone                    | Sprint                                    | Supported                |
| Window              | Start and end dates on iteration | Due date only, start derived | Start and end dates on sprint             | Configuration required   |
| Effort field        | Story Points                     | None native                  | Story Points (instance-specific field ID) | Capability gap           |
| Container discovery | Team iteration list              | Repository milestone list    | Board sprint list                         | Supported                |

### GitHub capability gaps

GitHub capability gaps are handled explicitly rather than approximated silently:

* GitHub has no native effort field. Capacity analysis reports item counts instead of effort totals unless you supply a size-label convention such as `size/S`, `size/M`, and `size/L`. When supplied, the mapping is recorded in the planning file.
* A GitHub milestone has no start date. The window start is derived and the derivation basis is written into the planning file so the assumption stays visible.

### Jira field discovery

Story points, sprint, and burndown are instance-assigned custom fields whose IDs differ per Jira instance. The workflow confirms them through field discovery before use so a hardcoded field name never misreads an instance.

### Azure DevOps hydration

Azure DevOps requires a hydration step: the iteration query returns identifiers, and full field values are retrieved in a follow-up batch. Skipping hydration would build a plan on partial data.

## Coverage Analysis

A hierarchy coverage matrix analyzes decomposition completeness across levels, surfacing where a parent has no children, where children do not sum to the parent's scope, and where items sit at a level their content does not match.

## Output Artifacts

Coverage and capacity live as sections inside the plan file rather than separate files.

```text
<tracking-root>/sprint/<iteration-name>/
├── planning-log.md       # Iteration discovery, derivation basis, dependency chains, and phase tracking
└── sprint-plan.md        # Reviewed iteration plan: Summary, Coverage, Capacity, Dependencies, Grooming Recommendations, Open Questions
```

`sprint-plan.md` is the reviewable contract that `/backlog mode=execute` consumes.

## Next Steps

* [Execution](execution): Apply the reviewed iteration plan.
* [Task Planning](task-planning): Turn your slice of the iteration into an ordered plan.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
