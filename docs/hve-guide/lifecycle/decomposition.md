# Stage 4: Decomposition

## Overview

Use `/backlog` to turn PRD requirements into work items across Azure DevOps, GitHub Issues, or Jira.

## When You Enter This Stage

You enter Decomposition after completing [Stage 3: Product Definition](product-definition) with finalized PRDs and ADRs. TPMs who skipped Product Definition enter directly from [Stage 2: Discovery](discovery) with a sufficient BRD.

> [!NOTE]
> Prerequisites: PRD or BRD finalized with clear acceptance criteria. Azure DevOps, GitHub, or Jira project configured.

## Available Tools

| Skill     | How to Invoke                  | Purpose                                                                    |
|-----------|--------------------------------|----------------------------------------------------------------------------|
| `backlog` | `/backlog mode=decompose`      | Plan a work item hierarchy from a PRD across Azure DevOps, GitHub, or Jira |
| `backlog` | `/backlog mode=plan my-work`   | Review your assigned work items before sprint planning                     |
| `backlog` | `/backlog mode=plan task-plan` | Enrich assigned work into an implementation handoff                        |
| `backlog` | `/backlog mode=execute run`    | Apply a reviewed handoff to Azure DevOps, GitHub, or Jira                  |
| `backlog` | `/backlog mode=groom`          | Assess GitHub issue health and prepare bounded writeback after review      |

## Role-Specific Guidance

TPMs own Decomposition, defining acceptance criteria and estimating effort. Engineers review their assignments before sprint planning.

* [TPM Guide](../roles/tpm)

## Starter Prompts

### Azure DevOps Work Items

```text
/backlog mode=decompose platform=ado Convert the PRD at
docs/project-planning/customer-onboarding-v2.md into an Azure DevOps work item
hierarchy plan. Create epics for each major feature area, user stories for
individual capabilities, and tasks for implementation steps. Tag all items with
"onboarding-v2".
```

Decomposition is read-only. Review the generated handoff, then apply it with `/backlog mode=execute run`:

```text
/backlog mode=execute run
```

Retrieve the work already assigned to you and enrich it into an ordered handoff:

```text
/backlog mode=plan my-work
```

```text
/backlog mode=plan task-plan
```

### GitHub Issues

```text
/backlog mode=decompose platform=github Convert the PRD at
docs/project-planning/customer-onboarding-v2.md into a GitHub issue hierarchy.
Create tracking issues for each major feature area, task issues for
implementation steps, and apply the "onboarding-v2" label to all items.
```

Review the handoff, then apply it with `/backlog mode=execute run`.

### Jira Issues

```text
/backlog mode=decompose platform=jira Convert the PRD at
docs/project-planning/customer-onboarding-v2.md into a Jira epic and story
hierarchy plan. Map functional requirements to stories with testable acceptance
criteria and label all items "onboarding-v2".
```

Review the handoff, then apply it with `/backlog mode=execute run`. On GitHub, use `/backlog mode=groom` for issue staleness and backlog health checks.

## Stage Outputs and Next Stage

Decomposition produces work item hierarchies in Azure DevOps, GitHub Issues, or Jira, with acceptance criteria traced to PRD requirements. Transition to [Stage 5: Sprint Planning](sprint-planning) when work items are created and prioritized.

## Coverage Notes

> [!NOTE]
> Teams on Azure DevOps, GitHub Issues, and Jira all use `/backlog` (`/hve-core:backlog` or `/hve-delivery:backlog` in VS Code) for decomposition, grooming, and guarded execution. The skill resolves the backing tracker at runtime or from `platform=ado|github|jira`.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
