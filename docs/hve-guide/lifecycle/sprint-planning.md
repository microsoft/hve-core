# Stage 5: Sprint Planning

## Overview

Set the sprint goal and capacity, then review proposed priorities and assignments across Azure DevOps, GitHub Issues, or Jira with `/backlog`.

## When You Enter This Stage

You enter Sprint Planning after completing [Stage 4: Decomposition](decomposition) with work items created and ready for prioritization.

> [!NOTE]
> Prerequisites: Work items exist in Azure DevOps, GitHub Issues, or Jira, with iterations, sprints, or milestones configured in the backing tracker.

## Available Tools

| Skill     | How to Invoke                 | Purpose                                                               |
|-----------|-------------------------------|-----------------------------------------------------------------------|
| `backlog` | `/backlog mode=plan discover` | Find candidate work items across Azure DevOps, GitHub, or Jira        |
| `backlog` | `/backlog mode=plan triage`   | Propose labels, priorities, and assignments across trackers           |
| `backlog` | `/backlog mode=plan sprint`   | Create a sprint plan from backlog priorities                          |
| `backlog` | `/backlog mode=plan resume`   | Recover planning context from saved planning files                    |
| `backlog` | `/backlog mode=groom`         | Assess GitHub issue health and prepare bounded writeback after review |
| `backlog` | `/backlog mode=execute run`   | Apply a reviewed handoff to Azure DevOps, GitHub, or Jira             |
| `backlog` | `/backlog mode=execute add`   | Add a single new item to the active tracker                           |

Planning modes (`mode=plan`) are read-only and never change your tracker.

## Role-Specific Guidance

TPMs lead Sprint Planning, balancing priorities across the backlog and coordinating with Tech Leads on technical sequencing. Tech Leads contribute capacity estimates and identify dependency chains.

* [TPM Guide](../roles/tpm)
* [Tech Lead Guide](../roles/tech-lead)

## Starter Prompts

### Work Item Discovery

Survey the backlog for candidate work across Azure DevOps, GitHub, or Jira. Planning is read-only and writes an analysis file you review before continuing:

```text
/backlog mode=plan discover
```

Supply search terms such as `authentication` and a target sprint, iteration, or milestone when prompted, or point it at a requirements document such as `docs/architecture/prd-notifications.md`.

### Backlog Triage

Triage is read-only. It proposes labels, priorities, and assignments, along with duplicate checks:

```text
/backlog mode=plan triage
```

Review the recommendations in `triage-plan.md`, then apply approved changes in a separate execution pass.

### Sprint Planning

Set the sprint goal and capacity, then review proposed priorities and assignments:

```text
/backlog mode=plan sprint
```

### Backlog Execution

Dry-run a reviewed handoff to preview item operations before committing changes to Azure DevOps, GitHub, or Jira:

```text
/backlog mode=execute run --dry-run
```

When the preview matches your intent, apply it:

```text
/backlog mode=execute run
```

Use `/backlog mode=plan resume` to recover planning context. To continue an interrupted update, rerun `/backlog mode=execute run` with the reviewed handoff. It skips successful operations recorded in `handoff-logs.md`.

Create a single new item conversationally, using repository or tracker templates where they exist:

```text
/backlog mode=execute add
```

### Backlog Grooming and Story Coaching

Invoke `/backlog mode=groom` for GitHub issue staleness and backlog health checks, or use `/backlog mode=plan` to draft or refine stories across Azure DevOps, GitHub Issues, and Jira:

```text
/backlog mode=plan platform=ado I need a story for adding webhook notifications
when deployment status changes. The platform team needs real-time alerts in
their monitoring dashboard.
```

```text
/backlog mode=plan platform=jira Help me refine this story: Title: Improve
error handling, Description: Handle errors better, AC: Errors are handled.
```

### Full Backlog Orchestration

Run triage and sprint planning read-only with `/backlog`, review the proposed priorities and assignments, and apply the reviewed handoff with `/backlog mode=execute run`:

```text
/backlog mode=plan Prepare Sprint 24 for sprint planning. Propose labels,
priorities, and assignments for unprocessed work items, then draft a sprint
plan with a 15-item capacity.
```

## Stage Outputs and Next Stage

Sprint Planning produces a scoped sprint with prioritized work items, assigned owners, and iteration or milestone targets. Transition to [Stage 6: Implementation](implementation) when the sprint is planned and work items are assigned.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
