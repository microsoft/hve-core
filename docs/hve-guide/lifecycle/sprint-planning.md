# Stage 5: Sprint Planning

## Overview

Sprint Planning organizes decomposed work items into actionable sprints. This stage covers backlog discovery, triage, grooming, priority assignment, and sprint scoping across Azure DevOps, GitHub Issues, and Jira using `/backlog`.

## When You Enter This Stage

You enter Sprint Planning after completing [Stage 4: Decomposition](decomposition) with work items created and ready for prioritization.

> [!NOTE]
> Prerequisites: Work items exist in Azure DevOps, GitHub Issues, or Jira, with iterations, sprints, or milestones configured in the backing tracker.

## Available Tools

| Skill     | How to Invoke                 | Purpose                                                                       |
|-----------|-------------------------------|-------------------------------------------------------------------------------|
| `backlog` | `/backlog mode=plan discover` | Find candidate work items across Azure DevOps, GitHub, or Jira, read-only     |
| `backlog` | `/backlog mode=plan triage`   | Classify, label, and route unprocessed items across trackers, read-only       |
| `backlog` | `/backlog mode=plan sprint`   | Create a sprint plan from backlog priorities, read-only                       |
| `backlog` | `/backlog mode=groom`         | Assess backlog health and refine stories across Azure DevOps, GitHub, or Jira |
| `backlog` | `/backlog mode=execute run`   | Apply a reviewed handoff to Azure DevOps, GitHub, or Jira                     |
| `backlog` | `/backlog mode=execute add`   | Add a single new item to the active tracker                                   |

## Role-Specific Guidance

TPMs lead Sprint Planning, balancing priorities across the backlog and coordinating with Tech Leads on technical sequencing. Tech Leads contribute capacity estimates and identify dependency chains.

* [TPM Guide](../roles/tpm)
* [Tech Lead Guide](../roles/tech-lead)

## Starter Prompts

### Work Item Discovery

Survey the backlog for candidate work across Azure DevOps, GitHub, or Jira. Discovery is read-only and writes an analysis file you review before continuing:

```text
/backlog mode=plan discover
```

The workflow resolves your tracker, runs its preflight, and asks which discovery path fits. Supply search terms such as `authentication` and a target sprint, iteration, or milestone when prompted, or point it at a requirements document such as `docs/architecture/prd-notifications.md`.

### Backlog Triage

Classify untriaged items with label, area, or priority suggestions, iteration assignment, and duplicate detection:

```text
/backlog mode=plan triage
```

Triage is read-only. It writes a triage plan with its recommendations, and a separate execution pass applies them.

### Sprint Planning

Build a prioritized sprint plan for a target iteration, sprint, or milestone with capacity constraints and a sprint goal:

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

Create a single new item conversationally, using repository or tracker templates where they exist:

```text
/backlog mode=execute add
```

### Backlog Grooming and Story Coaching

Invoke `/backlog mode=groom` to audit backlog health, create a story from a rough idea, or refine a vague existing work item in Azure DevOps, GitHub Issues, or Jira:

```text
/backlog mode=groom platform=ado I need a story for adding webhook notifications
when deployment status changes. The platform team needs real-time alerts in
their monitoring dashboard.
```

```text
/backlog mode=groom platform=jira Help me refine this story: Title: Improve
error handling, Description: Handle errors better, AC: Errors are handled.
```

### Full Backlog Orchestration

Coordinate triage and sprint planning end to end with `/backlog` on any supported tracker:

```text
/backlog mode=plan Prepare Sprint 24 for sprint planning. Triage unprocessed
work items first, then build a prioritized sprint plan with a 15-item capacity.
```

## Stage Outputs and Next Stage

Sprint Planning produces a scoped sprint with prioritized work items, assigned owners, and iteration or milestone targets. Transition to [Stage 6: Implementation](implementation) when the sprint is planned and work items are assigned.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
