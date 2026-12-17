# Why the RPI Workflow Works

AI coding assistants handle isolated tasks quickly. Ask for a function that reverses a string, and you get working code in seconds. Ask for a change that spans multiple services and modules, and you often get output that compiles cleanly while breaking existing conventions and call paths.

If you have spent hours debugging AI-generated code that ignored project naming rules, missed existing abstractions, or called deprecated APIs, you have seen what happens when one turn tries to investigate, design, implement, and verify all at once.

## The Core Problem

When you ask an AI assistant to build a feature without boundaries, it optimizes for producing plausible code immediately. Plausible output and repository-correct output require different work.

> [!WARNING]
> Common failure mode:
>
> You: "Build me a Terraform module for Azure IoT"
>
> AI: immediately generates a large module from generic patterns
>
> Reality: missing dependencies, wrong variable names, outdated APIs, and broken conventions

When the model can edit files as soon as a prompt arrives, it writes code before checking existing module conventions, confirming whether a helper already exists, or verifying which API version the project targets.

## How Phase Boundaries Change Output

Restricting what the model does in each phase changes what it optimizes for. `/rpi` uses a Plan-first core flow (`Plan -> Implement -> Review -> Follow-up`), pulls in optional phases (`challenge`, `research`, `critique`, `refine`) on demand, and keeps `/rpi phase=walkthrough` standalone.

### Evidence Before Code

Without phase boundaries, the model guesses a variable name such as `prefix` because it looks plausible. With a read-only planning or research pass, it inspects existing modules first and finds that the repository uses `resource_prefix` across `variables.tf`.

* In Plan (`/rpi phase=plan`), the agent inspects local context directly, records open policy decisions before implementation starts, and pulls in optional Research (`/rpi phase=research`) only when genuine unknowns cannot be settled from local files.
* In optional Critique (`/rpi phase=critique`), a fresh-context subagent inspects complex or multi-phase plans before any code changes land.
* In Implement (`/rpi phase=implement`), the agent follows approved `Pxx` and `Pxx-Txx` tasks rather than improvising unrecorded design changes, logging out-of-scope discoveries under `## Follow-Up Items`.
* In Review (`/rpi phase=review`), a fresh isolated subagent or separate session checks delivered changes against the plan, requirements, and validation evidence so an agent does not grade its own reasoning. Optional Refine (`/rpi phase=refine`) strips avoidable complexity and dead scaffolding.
* In Follow-up, accepted findings route back to the earliest affected phase (new `Pxx` plan phases, localized implementation fixes, bounded research, or a separate RPI session) instead of disappearing into an unstructured chat loop.

## Single-Turn Coding vs. RPI

| Aspect           | Single-Turn Approach                | RPI Approach                                                        |
|------------------|-------------------------------------|---------------------------------------------------------------------|
| Pattern matching | Invents plausible patterns          | Uses verified local patterns and on-demand research evidence        |
| Scope control    | Blends core edits and side tangents | Separates approved `Pxx` tasks from follow-up items                 |
| Traceability     | Reasoning stays buried in chat      | Links decisions, changes, and review findings to durable files      |
| Verification     | Self-review in the same context     | Fresh-context acceptance review with separate status and outcome    |
| Validation       | Unverified claims or manual checks  | Recorded pass/fail evidence or explicit skipped/unavailable reasons |

## When to Use Each Entry Mode

Use `/rpi phase=full` when you want persisted session state, coordinated progression across phases, and the [RPI Workflow canvas](rpi-workflow-canvas). Use a single-phase command (`/rpi phase=<phase>`) when you already know the next responsible step and want the skill to stop cleanly after that phase. For standalone pull request, branch, or local diff reviews outside an RPI plan, use `/code-review`, which opens the Code Review canvas (`hve-core-code-review`) when supported.

See [Understanding the RPI Workflow](./) for the phase matrix and [Using RPI Together](using-together) for a full walkthrough.

## What to Expect as You Adopt It

Your first RPI run feels slower because you review a proposed plan and answer material decisions before implementation starts. After a few changes, planning tightens because you recognize which decisions matter upfront, research stays bounded to real unknowns, and implementation stays inside approved scope. Over time, the durable files in `.copilot-tracking/` give teammates a readable record of decisions, validation evidence, and remaining follow-up work.

## Next Steps

* [Your First Full Workflow](../getting-started/first-workflow): Hands-on README policy decision tutorial
* [Using RPI Together](using-together): Full Plan-first lifecycle walkthrough and follow-up routing
* [Context Engineering](context-engineering): How token budgets and `/clear` preserve instruction adherence
* [RPI Overview](./): Core phases, optional levers, and entry modes

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
