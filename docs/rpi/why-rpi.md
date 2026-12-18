# Why the RPI Workflow Works

A change can compile and still break a caller. Separating planning, implementation, and review keeps each step grounded in files inspected on disk.

## The Core Problem

Before editing a Terraform module, check whether it already uses `resource_prefix` across `variables.tf`. When Copilot writes code immediately from one prompt without inspecting existing modules first, it can introduce a mismatched variable name such as `prefix`, duplicate an existing helper, or target the wrong API version.

## How Phase Boundaries Change Output

`/rpi` separates planning from editing and review using a Plan-first core flow (`Plan -> Implement -> Review -> Follow-up`), optional phases (`challenge`, `research`, `critique`, `refine`) on demand, and standalone `/rpi phase=walkthrough`.

### Evidence Before Code

Inspect existing modules before editing them, and record the verified name (`resource_prefix`) in the plan so the reviewer can check it against the diff.

* Plan (`/rpi phase=plan`): inspect local files directly, record open policy decisions before edits start, and pull in optional Research (`/rpi phase=research`) when local files do not answer a question.
* Critique (`/rpi phase=critique`, optional): inspect complex or multi-phase plans in fresh context before code changes land.
* Implement (`/rpi phase=implement`): implement the approved tasks (`Pxx` and `Pxx-Txx`) and record unrelated work under `## Follow-Up Items`.
* Review (`/rpi phase=review`): review the diff against the plan, requirements, and validation evidence in fresh context by default. Optional Refine (`/rpi phase=refine`) removes unnecessary code or revises the design.
* Follow-up: send unresolved questions back to Research and scope changes back to Plan, or close out when acceptance criteria hold.

## Single-Turn Coding vs. RPI

| Aspect           | Single-Turn Approach                | RPI Approach                                                        |
|------------------|-------------------------------------|---------------------------------------------------------------------|
| Pattern matching | Guesses unverified names and shapes | Uses verified local patterns and on-demand research evidence        |
| Scope control    | Blends core edits and side tangents | Separates approved `Pxx` tasks from follow-up items                 |
| Traceability     | Reasoning stays buried in chat      | Links decisions, changes, and review findings to saved files        |
| Verification     | Self-review in the same context     | Fresh-context acceptance review with separate status and outcome    |
| Validation       | Unverified claims or manual checks  | Recorded pass/fail evidence or explicit skipped/unavailable reasons |

## When to Use Each Entry Mode

Use `phase=full` to resume work later across phases or sessions and open the [RPI Workflow canvas](rpi-workflow-canvas). Choose **Plan with me** (or pass `mode=manual`) when you want Copilot to stop before implementation. Use a single phase (`/rpi phase=<phase>`) when you want Copilot to stop after that step. For standalone pull request, branch, or local diff reviews outside an RPI plan, use `/code-review`, which opens the Code Review canvas (`hve-core-code-review`) when supported.

The saved files in `.copilot-tracking/` give teammates a readable record of decisions, validation evidence, and remaining follow-up work.

See [Understanding the RPI Workflow](./) for the phase matrix and [Using RPI Together](using-together) for a full walkthrough.

## Next Steps

* [Your First Full Workflow](../getting-started/first-workflow): Hands-on README policy decision tutorial
* [Using RPI Together](using-together): Full Plan-first lifecycle walkthrough and follow-up routing
* [Context Engineering](context-engineering): How `/clear` and fresh sessions keep tasks isolated
* [RPI Overview](./): Core phases, optional levers, and entry modes

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
