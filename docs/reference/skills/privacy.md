# privacy

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                     |
|-------------|---------------------------------------------------------------------------|
| Kind        | skill                                                                     |
| Source      | `plugins/trust-and-safety/skills/privacy`                                 |
| Invocation  | Invoked directly as `/privacy`, or loaded on demand by referencing agents |
| Interactive | No                                                                        |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Privacy engineering planning, data mapping, DPIA threshold gating, Privacy by Design technical control reviews, retention schedules, and cross-jurisdictional mappings. Invoke only when the user clearly requests privacy planning, DPIA analysis, or a privacy control review; do not load during routine feature coding or debugging.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/privacy` to run phase-gated privacy planning (`mode=planning`), dispatch [`Privacy Control Assessor`](../agents/privacy-control-assessor) for Privacy by Design code and configuration reviews (`mode=review`), evaluate DPIA thresholds (`mode=dpia`), or check retention and disposal schedules (`mode=retention`). Codebase and PRD reviews execute through the read-only isolated assessor subagent.

## Example usage

Invoke `/privacy` with a mode and scope to review code controls or assess DPIA thresholds:

```text
/privacy mode=review scope=src/analytics check PII minimization, consent gating, and retention controls
```
