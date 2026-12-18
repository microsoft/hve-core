# Security Finding Verifier

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                    |
|-------------|--------------------------------------------------------------------------|
| Kind        | agent                                                                    |
| Source      | `plugins/trust-and-safety/agents/security-verifier.agent.md`             |
| Invocation  | Delegated subagent, dispatched by a parent agent (not selected directly) |
| Interactive | No                                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Explicit-dispatch only (invoked by the security, responsible-ai, or supply-chain skill; do not invoke autonomously): independent fresh-context read-only verification of candidate findings against repository controls and call paths to confirm, downgrade, or clear each item. Complexity: high (prefer flagship family model, high or xhigh reasoning, and long_context for cross-file mitigation tracing).
<!-- END AUTO-GENERATED: overview -->

## When to use it

You do not invoke this subagent directly. The [`security`](../skills/security), [`responsible-ai`](../skills/responsible-ai), and [`supply-chain`](../skills/supply-chain) skills dispatch `Security Finding Verifier` for independent, fresh-context, read-only verification of candidate findings against repository controls and call paths to confirm, downgrade, or clear each item.

## Example usage

Invoke `/security`, `/responsible-ai`, or `/supply-chain` to review or triage findings, and the owning skill dispatches `Security Finding Verifier` to verify candidate findings:

```text
/security mode=code-scanning scope=all verify open code-scanning alerts against repository mitigations
```
