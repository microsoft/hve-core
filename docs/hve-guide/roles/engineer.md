---
title: Engineer Guide
description: HVE Core support for engineers building features, fixing bugs, and shipping code with AI-assisted workflows
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - engineer
  - development
  - RPI
  - coding standards
estimated_reading_time: 10
---

This guide is for you if you write code, implement features, fix bugs, review pull requests, or maintain production systems. Engineers use consolidated HVE Core skills spanning research, planning, implementation, code review, and Git delivery, paired with your repository's own instructions and HVE Core's workflow rules.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-base` and `hve-delivery`) in VS Code or Copilot CLI. In VS Code with a plugin installed, add the plugin prefix such as `/hve-core:rpi` or `/hve-base:rpi`.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full set, including RPI, code review, Git workflows, and workflow instructions. See the [Installation Guide](../../getting-started/install).

1. Researches codebase patterns, external APIs, and architecture before you write code
2. Creates structured implementation plans with step-by-step task breakdowns
3. Implements features following plans with phase-based execution and progress tracking
4. Reviews code changes against functional correctness and repository standards with `/code-review` and `/rpi phase=review`
5. Generates Conventional Commits messages and pull request descriptions with `/git-workflow`
6. Applies workflow, Markdown, and repository-owned instructions automatically based on matching file paths
7. Manages Git workflows including merge, rebase, and conflict resolution

## Your Lifecycle Stages

> [!NOTE]
> Engineers primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research requirements, investigate codebase, gather context
> [Stage 3: Product Definition](../lifecycle/product-definition): Transform research into structured implementation plans
> [Stage 6: Implementation](../lifecycle/implementation): Build features, write code, execute plans
> [Stage 7: Review](../lifecycle/review): Review code, validate changes, ensure quality
> [Stage 8: Delivery](../lifecycle/delivery): Commit, create PRs, merge changes

## Stage Walkthrough

1. Stage 2: Discovery. Use `/rpi phase=research` to investigate requirements, explore codebase patterns, and gather evidence for your approach.
2. Stage 3: Product Definition. Use `/rpi phase=plan` to transform adequate evidence into a structured implementation plan with phases, tasks, and success criteria.
3. Stage 6: Implementation. Execute the approved plan with `/rpi phase=implement`, or run `/rpi phase=full` when you want full lifecycle coordination and the RPI Workflow canvas (`hve-core-rpi-workflow`).
4. Stage 7: Review. Run `/rpi phase=review` (and optional `/rpi phase=refine`) to validate implementation against the plan, and use `/code-review` (with the optional Code Review canvas `hve-core-code-review`) for standalone PR, branch, or local diff reviews.
5. Stage 8: Delivery. Use `/git-workflow mode=commit` for conventional commit messages, `/git-workflow mode=pr-github` (or `mode=pr-ado` / `mode=gitlab`) for PR/MR creation, and `/git-workflow mode=merge` for merge workflows.

## Starter Prompts

Run `/rpi phase=full` for coordinated multi-phase delivery:

```text
/rpi phase=full Implement the user notification preferences API endpoint from
work item #4523. Follow the REST conventions in src/api/handlers/ and add
integration tests covering email, SMS, and push notification channels.
```

Run a standalone research phase:

```text
/rpi phase=research Research the best approach for implementing a rate limiter
in the API gateway. Compare token bucket vs sliding window algorithms, evaluate
Redis vs in-memory storage for distributed deployments, and review existing
patterns in src/middleware/.
```

Run planning with the research artifact:

```text
/rpi phase=plan Create an implementation plan for the webhook delivery system.
Include phases for the event dispatcher, retry queue, and dead-letter handling.
Reference patterns in src/services/.
```

Execute an approved plan:

```text
/rpi phase=implement Implement the webhook delivery system following the
attached plan. Start with P01 and execute P02 second.
```

Verify against the plan and changes record:

```text
/rpi phase=review Review my webhook delivery system implementation. Check for
error handling gaps, verify retry logic correctness, and validate compliance
with coding standards.
```

Run a standalone code review of a PR or branch diff:

```text
/code-review Review the current branch diff against main for functional bugs,
missing edge cases, and adherence to repository standards.
```

```text
/git-workflow mode=commit Commit changes with a conventional message
```

```text
/git-workflow mode=pr-github Create a PR for the current changes
```

## Key Skills and Workflows

| Skill          | How to Invoke                                                 | Purpose                                                          | Docs                                                               |
|----------------|---------------------------------------------------------------|------------------------------------------------------------------|--------------------------------------------------------------------|
| `rpi`          | `/rpi phase=full` or `/rpi phase=<phase>`                     | Research, plan, critique, implement, review, refine, walkthrough | [RPI Overview](../../rpi/)                                         |
| `code-review`  | `/code-review`                                                | Standalone functional-first PR/diff review with optional canvas  | [Code Review](../../reference/skills/coding-standards/code-review) |
| `git-workflow` | `/git-workflow mode=commit\|merge\|pr-github\|pr-ado\|gitlab` | Commits, merges, PRs/MRs, and pipeline inspection                | [Git Workflow](../../reference/skills/git/git-workflow)            |
| `hve-builder`  | `/hve-builder`                                                | Author, review, validate, and test Copilot customizations        | [HVE Builder](../../reference/skills/hve-core/hve-builder)         |

Auto-activated HVE Core instructions cover workflow tracking, Markdown formatting, writing style, customization authoring, telemetry, and OpenVEX. Add repository-specific language rules under `.github/instructions/` when your codebase requires project-specific conventions.

## Tips

| Do                                                         | Don't                                                            |
|------------------------------------------------------------|------------------------------------------------------------------|
| Research before implementing multi-file changes            | Jump straight to coding complex features                         |
| Use `/rpi phase=full` for planned, multi-step work         | Carry unstructured state across phases manually                  |
| Use `/code-review` for standalone PR and branch reviews    | Confuse plan-bound `/rpi phase=review` with general PR review    |
| Capture repo-specific rules in `.github/instructions/`     | Repeat project conventions manually in every prompt              |
| Review the research doc before starting the planning phase | Skip research for unfamiliar codebases or APIs                   |
| Clear context between RPI phases with `/clear` when stale  | Carry stale context across research, plan, implement, and review |

## Related Roles

* Engineer + Tech Lead: Feature development benefits from architecture review and standards enforcement. The Tech Lead validates design decisions while the Engineer implements. See the [Tech Lead Guide](tech-lead).
* Engineer + Data Scientist: Analytics pipeline development pairs data specification and notebook prototyping with production-grade integration. See the [Data Scientist Guide](data-scientist).
* New Contributor to Engineer: Contributors progress from guided mode through autonomous engineering. See the [New Contributor Guide](new-contributor).

## Next Steps

> [!TIP]
> Run your first RPI workflow: [First Workflow Guide](../../getting-started/first-workflow)
> Explore the full RPI methodology: [RPI Documentation](../../rpi/)
> See how your stages connect: [AI-Assisted Project Lifecycle](../lifecycle/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
