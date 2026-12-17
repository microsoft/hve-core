# security

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                      |
|-------------|----------------------------------------------------------------------------|
| Kind        | skill                                                                      |
| Source      | `plugins/trust-and-safety/skills/security`                                 |
| Invocation  | Invoked directly as `/security`, or loaded on demand by referencing agents |
| Interactive | No                                                                         |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Application security planning, STRIDE threat modeling, TM7 generation, OWASP Threat Dragon export, plan-drift correlation, defensive framework reviews, and GitHub code-scanning alert triage. Invoke only when the user clearly requests a security plan, threat model, defensive security review, or alert triage; do not load during routine coding or debugging.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/security` for application security planning (`mode=planning`), defensive framework reviews dispatching [`Security Framework Assessor`](../agents/security-assessor) and [`Security Finding Verifier`](../agents/security-verifier) (`mode=review`), plan-drift correlation (`mode=drift`), STRIDE/TM7 threat modeling (`mode=tm7`), OWASP Threat Dragon export from the same threat-model spec (`mode=threat-dragon`), or GitHub code-scanning alert triage (`mode=code-scanning`).

OWASP checklist evaluations and candidate-finding verifications run inside read-only isolated subagents.

## Example usage

Invoke `/security` with a mode and scope to run a checklist review, generate a TM7 threat model, or triage alerts:

```text
/security mode=review scope=src/api/payments assess input validation, authz, and secret handling
```
