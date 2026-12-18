# Engagement Report Outlook Drafter

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                    |
|-------------|--------------------------------------------------------------------------|
| Kind        | agent                                                                    |
| Source      | `plugins/planning/agents/outlook-drafter.agent.md`                       |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly) |
| Interactive | No                                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the engagement-reporting skill; do not invoke autonomously): create one approved HTML Outlook draft through a constrained draft-only boundary. Complexity: low (use fast family model and low reasoning).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`engagement-reporting`](../skills/engagement-reporting) skill dispatches `Engagement Report Outlook Drafter` in `mode=distribute` after a report is approved and you explicitly confirm Outlook draft creation, isolating `CreateDraftMessage` access to a constrained draft-only boundary.

## Example usage

Invoke `/engagement-reporting` in distribution mode on an approved report, and the skill dispatches `Engagement Report Outlook Drafter` to create the HTML Outlook draft:

```text
/engagement-reporting mode=distribute external weekly status 2026-12-07..2026-12-13
```
