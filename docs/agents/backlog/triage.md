# Triage Workflow

The Triage workflow classifies existing items and recommends field, label, priority, and status changes. Triage is read-only: it writes recommendations for review, and `/backlog mode=execute` applies approved updates in a separate pass.

Invoke it with `/backlog mode=plan triage` (or `/hve-core:backlog mode=plan triage` in VS Code). For GitHub issue staleness and backlog health reviews with bounded writeback, invoke `/backlog mode=groom`. See the [Backlog skill reference](../../reference/skills/backlog) for details.

## When to Use

* A backlog has accumulated unclassified items
* Duplicate reports are suspected
* Field consistency matters for reporting or filtering
* Preparing a backlog before sprint planning

## What It Does

1. Resolves the backing tracker and identifies triage candidates
2. Classifies each item across the platform's categorization dimensions
3. Evaluates potential duplicates qualitatively across similarity dimensions
4. Records recommendations with reasoning in a planning file
5. Produces a reviewable triage plan before any external write occurs

> [!NOTE]
> Triage recommends changes rather than writing them directly. Correcting a classification costs a line edit in `triage-plan.md` instead of undoing a tracker mutation.

## Classification Dimensions

Every platform classifies along the same conceptual axes while using its own native fields.

| Axis            | Azure DevOps         | GitHub                      | Jira                     |
|-----------------|----------------------|-----------------------------|--------------------------|
| Ownership area  | Area Path            | Label (area category)       | Component                |
| Urgency         | Priority             | Label (priority category)   | Priority                 |
| Defect severity | Severity (bugs only) | Label (severity convention) | Priority or custom field |
| Free tagging    | Tags                 | Label (type and lifecycle)  | Labels                   |
| Scheduling      | Iteration Path       | Milestone                   | Sprint                   |

> [!NOTE]
> GitHub expresses most axes through a single label namespace, so its taxonomy carries the weight that separate fields carry elsewhere. Triage applies the repository's existing label conventions rather than imposing a fixed set.

## Duplicate Detection

Duplicate candidates are evaluated using the Similarity Assessment Framework across summary overlap, item-type compatibility, status, label or field overlap, acceptance-criteria coverage, and hierarchy fit. Each comparison maps to `Match`, `Similar`, `Distinct`, or `Uncertain`, with reasoning recorded so you can verify the call.

Duplicates are never closed automatically. Any `Uncertain` result or one-to-many `Similar` fan-out raises a Human Review Trigger regardless of autonomy tier.

## Trigger Criteria

Triage candidates are identified from classification state rather than requiring a manual list: items missing categorization, items in an initial state past a staleness threshold, items labeled `needs-triage`, and items whose type and content disagree.

## Output Artifacts

```text
<tracking-root>/triage/<YYYY-MM-DD>/
├── planning-log.md      # Candidates, classification reasoning, phase tracking, and the plan path
└── triage-plan.md       # Reviewed recommendations, including duplicate candidates and similarity verdicts
```

Duplicate evidence lives in `triage-plan.md` alongside classification updates. After you review `triage-plan.md`, invoke `/backlog mode=execute run` against it to preview and apply changes. Triage itself issues no mutating calls.

## Next Steps

* [Sprint Planning](sprint-planning): Organize triaged work into an iteration.
* [Execution](execution): Apply the reviewed triage handoff.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
