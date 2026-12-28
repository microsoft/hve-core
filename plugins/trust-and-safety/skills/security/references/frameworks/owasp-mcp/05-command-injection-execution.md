---
title: 'MCP05: Command Injection and Execution'
description: OWASP MCP Top 10 reference for command injection vulnerabilities including shell execution and unsanitized input patterns
---

# 05 Command Injection and Execution

Identifier: MCP05:2025
Category: Injection

## Description

Command injection in MCP environments occurs when an AI agent constructs and executes system
commands, shell scripts, API calls, or code snippets using untrusted input without proper
validation or sanitization.
Unlike traditional command injection where attackers directly control input fields, MCP-based
injection is mediated through the model layer.
The agent interprets natural language instructions and translates them into executable operations,
creating a unique attack surface where prompt-driven execution, dynamic command construction,
tool-mediated execution, and chained execution converge.
Agents operate autonomously and often with elevated privileges, so successful injection can lead to
complete system compromise, data exfiltration, or lateral movement.

## Impact

* Arbitrary code execution with agent privileges.
* Unauthorized disclosure of sensitive files, databases, or environment variables.
* Host or container compromise and unauthorized persistent access.
* Privilege escalation via misconfigured elevated binaries, sudo rules, or over-scoped service accounts.
* Denial of service through unbounded process spawning, infinite loops, or unexpected shutdowns.
* Lateral movement using compromised MCP servers as pivot points.
* Supply chain compromise of build pipelines, CI/CD systems, or deployment artifacts.
* Regulatory violations from unauthorized system modifications or data access.

## Vulnerability checklist

* Agents construct shell commands by concatenating untrusted input without escaping or allowlisting.
* Tool implementations pass agent outputs directly to `exec()`, `system()`, `eval()`, or `shell=True`.
* No input validation exists for parameters before system calls.
* Model-generated code is automatically executed without sandboxing or human review.
* File path operations accept unnormalized input allowing directory traversal outside the workspace.
* API or database calls use string interpolation rather than parameterized queries.
* Agent outputs are not constrained to allowlists of permitted commands and fixed argument schemas.
* Shell control characters and substitution tokens are not rejected before invocation.
* Environment variables or secrets are accessible to child tool processes.
* No runtime sandboxing isolates tool execution from the host system.
* Tools run with excessive privileges (root, admin, or broad service accounts).

## Prevention controls

1. Use strict allowlists for permitted commands, arguments, and workspace-confined file paths.
2. Reject shell metacharacters and command-substitution operators at input validation boundaries.
3. Normalize and canonicalize all file paths and confirm containment within an approved root.
4. Never use `shell=True`, `eval()`, `exec()`, or string-concatenated command invocations.
5. Invoke subprocesses using structured argument vectors (for example, `subprocess.run(["ls", "logs"], shell=False)`).
6. Disable direct execution of model-generated code unless manually reviewed and approved.
7. Run tools inside containers, micro-VMs, gVisor/Kata, or unprivileged isolated accounts.
8. Enforce timeouts, resource limits, and read-only file systems.
9. Run tools as non-root with minimal filesystem, API, and database permissions.
10. Require human approval for destructive, privileged, or system-modifying operations.

## Structural vulnerability patterns

### Pattern A — Shell metacharacter chaining in tool wrappers

A tool wrapper constructs a single shell string by interpolating a model-supplied directory argument
and runs it through a shell interpreter (`shell=True`). When unvalidated separator characters appear
in the argument, the shell interprets subsequent tokens as additional commands outside the intended
tool operation.

### Pattern B — Unparameterized downstream API or database queries

An MCP tool interpolates model-supplied arguments directly into a database query string or raw API
expression instead of binding typed parameters, allowing unintended data modification or disclosure.

## Detection signals

* Shell metacharacters or unexpected command separators detected in tool parameters or audit logs.
* Unexpected elevation attempts or invocation of administrative binaries by agent tool processes.
* Outbound network connections from agent hosts to unapproved destinations.
* Access attempts targeting system account, credential, or kernel-runtime paths outside the
  approved workspace directory.
* Abnormal syscall patterns detected by runtime monitoring (such as Falco, auditd, or osquery).
* CPU spikes, memory exhaustion, or unexpected process-count growth from tool subprocesses.

## Remediation

* Terminate active sessions where injection is detected.
* Revoke compromised agent credentials.
* Audit all recent tool executions for unauthorized commands.
* Patch tool implementations to use parameterized execution.
* Deploy sandboxing and least-privilege enforcement.
