# backlog

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                     |
|-------------|---------------------------------------------------------------------------|
| Kind        | skill                                                                     |
| Source      | `plugins/delivery/skills/backlog`                                         |
| Invocation  | Invoked directly as `/backlog`, or loaded on demand by referencing agents |
| Interactive | No                                                                        |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Plan, decompose PRDs, groom issues, and execute guarded backlog work across Azure DevOps, GitHub, and Jira with autonomy tiers and sanitization. Invoke only when the user clearly asks to manage, triage, plan, decompose, groom, or update work items or issues. Do not load for general coding or local TODO lists.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/backlog` when discovering, planning, decomposing, grooming, or executing work items across Azure Boards, GitHub Issues, or Jira. Mutations require confirmed destinations, dry-run previews, and content sanitization guards before writing to external trackers.

## Example usage

Invoke `/backlog` with a mode and target tracker, for example decomposing a PRD into an issue hierarchy or running a dry-run sprint triage before writing any changes:

```text
/backlog mode=plan github triage open issues for the upcoming sprint
```
