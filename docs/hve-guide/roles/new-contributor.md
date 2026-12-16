---
title: New Contributor Guide
description: Guided onboarding path from first install through autonomous AI-assisted engineering with HVE Core
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - onboarding
  - getting started
  - new contributor
  - learning path
estimated_reading_time: 12
---

This guide helps you get started with HVE Core from your first install through independent, AI-assisted engineering. Follow the four milestones below to build fluency with HVE Core's consolidated skills and workflows.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-base` and `hve-delivery`) in VS Code or Copilot CLI.
>
> For a repository-owned copy, invoke `/hve-setup` (`/hve-core:hve-setup` or `/hve-base:hve-setup` in VS Code):
>
> ```text
> /hve-setup Help me copy HVE Core into this repository and set up .gitignore.
> ```
>
> Choose the complete manifest unless you already know which skills and instructions your repository needs.

## What HVE Core Does for You

1. Provides guided workflows that structure your first contributions
2. Teaches AI-assisted engineering patterns through progressive exposure
3. Offers `/rpi` for research, planning, implementation, review, and walkthroughs at every experience level
4. Preserves workflow state in durable `.copilot-tracking/` artifacts so work can resume across sessions
5. Applies workflow, Markdown, and repository-owned instructions automatically so you follow project conventions from the start

## Your Onboarding Path

Progress through four milestones at your own pace. Each milestone builds on the previous one and introduces new skills and workflows.

### Milestone 1: Setup and Exploration

Install HVE Core and run your first skill invocation.

1. Follow the [installation guide](../../getting-started/install) to set up your development environment.
2. Install the [HVE Core plugin](../../getting-started/methods/cli-plugins), the recommended method. It carries every core skill, instruction, guard-isolated subagent, and canvas, working across VS Code and Copilot CLI.
3. Open a chat and invoke `/rpi` (`/hve-core:rpi` or `/hve-base:rpi` in VS Code) to verify responsiveness.
4. Run `/rpi phase=research` against a file or concept in the codebase to see evidence-focused research output. In VS Code with All installed, the command is `/hve-core:rpi phase=research` (or `/hve-base:rpi phase=research` with `hve-base`).

Start with single-phase `/rpi phase=<phase>` runs so you can inspect each artifact, then move to `/rpi phase=full` as you gain confidence.

Checkpoint: You can invoke HVE Core skills, inspect their output, and understand the chat-based interaction model.

### Milestone 2: Guided Workflow

Complete a full research-plan-implement-review cycle step by step.

1. Pick a small, well-defined task (a bug fix or documentation update works well).
2. Research the task with `/rpi phase=research` when the available evidence has a demonstrated gap.
3. Plan the implementation with `/rpi phase=plan` to create a structured approach.
4. Implement the approved work with `/rpi phase=implement` following the plan.
5. Review your changes with `/rpi phase=review` (or `/code-review` for standalone diff review) before committing.
6. Commit using `/git-workflow mode=commit` for a Conventional Commits message.

Checkpoint: You have completed one full RPI cycle and understand how phases connect.

### Milestone 3: Independent Workflow

Use skills selectively and combine workflows for larger tasks.

1. Use `/rpi phase=full` for end-to-end coordination on a multi-file change, with the optional RPI Workflow canvas (`hve-core-rpi-workflow`).
2. Explore additional skills from the [Engineer Guide](engineer) or your role guide.
3. Explore the complete plugin inventory, or invoke `/hve-setup` to configure repository adoption or MCP servers (see the [Role Overview](./#role-overview)).
4. Resume longer workflows from their dated research, task-centered plan, changes, and review artifacts.

Checkpoint: You choose which skills and phases to run based on task needs.

### Milestone 4: Autonomous Engineering

Work fluently with HVE Core as an integrated part of your engineering practice.

1. Combine domain skills (`/rpi`, `/code-review`, `/git-workflow`, `/backlog`, `/documentation`, `/architecture`, `/security`) for multi-stage workflows.
2. Author custom instructions or skills tailored to your team's patterns using `/hve-builder`.
3. Contribute improvements back to HVE Core through pull requests.
4. Mentor other contributors on AI-assisted engineering practices.

Checkpoint: You use HVE Core skills consistently, customize workflows, and help others onboard.

## Starter Prompts

```text
/rpi phase=research Research how error handling works in this codebase. Look at
exception hierarchies in src/errors/, how validation errors propagate from API
handlers to responses, and logging patterns including structured logging and
correlation IDs.
```

```text
/rpi phase=plan Plan the implementation for adding CSV export to the reporting
API. The endpoint should accept date range parameters, stream results for large
datasets, and follow existing response format patterns in
src/api/handlers/reports.py.
```

```text
/rpi phase=implement Implement the approved plan in .copilot-tracking/plans/
and use the Goals, Requirements, Details, References, and Dependencies blocks
under each Pxx-Txx item. Run tests after each component.
```

```text
/rpi phase=review Review my implementation. Check for error handling gaps,
verify correctness against the plan, and validate compliance with coding
standards.
```

```text
/rpi phase=full Implement the input validation helpers for the user
registration form. Add email format checking, password strength rules matching
the policy in docs/security/password-policy.md, and unit tests for each
validator.
```

```text
/code-review Review my local changes before opening a PR.
```

```text
/git-workflow mode=commit Commit changes with a conventional message
```

```text
/git-workflow mode=pr-github Create a pull request for the current changes
```

## Key Skills and Workflows

| Skill          | How to Invoke                          | Purpose                                     | When to Use  |
|----------------|----------------------------------------|---------------------------------------------|--------------|
| `rpi`          | `/rpi phase=research`                  | Codebase and context research               | Milestone 1+ |
| `rpi`          | `/rpi phase=plan`                      | Structured implementation planning          | Milestone 2+ |
| `rpi`          | `/rpi phase=implement`                 | Evidence-led implementation                 | Milestone 2+ |
| `rpi`          | `/rpi phase=review`                    | Implementation review and outcome routing   | Milestone 2+ |
| `rpi`          | `/rpi phase=full`                      | Full RPI lifecycle coordination             | Milestone 3+ |
| `code-review`  | `/code-review`                         | Standalone PR, branch, or local diff review | Milestone 2+ |
| `git-workflow` | `/git-workflow mode=commit\|pr-github` | Conventional commits and pull requests      | Milestone 2+ |

## Tips

| Do                                                       | Don't                                                      |
|----------------------------------------------------------|------------------------------------------------------------|
| Follow the milestones in order for your first project    | Skip to Milestone 4 without understanding the fundamentals |
| Start with small, well-defined tasks                     | Tackle large refactors before completing Milestone 2       |
| Read skill output carefully to learn patterns            | Accept all suggestions without checking evidence           |
| Use `/git-workflow mode=commit` for Conventional Commits | Write commit messages manually until you know the format   |
| Ask for help in the repository discussions               | Struggle silently when stuck on tooling or workflow issues |

## Related Roles

* New Contributor to Engineer: After completing all four milestones, you have the skills and tooling fluency described in the [Engineer Guide](engineer). Transition to that guide for advanced engineering workflows.
* New Contributor to Any Role: The onboarding milestones build foundational skills applicable to every role. After Milestone 2, explore the role guide that matches your work (TPM, Data Scientist, SRE, and more).

## Next Steps

> [!TIP]
> Start with installation: [Install Guide](../../getting-started/install)
> Run your first workflow: [First Workflow Guide](../../getting-started/first-workflow)
> Explore the RPI methodology: [RPI Documentation](../../rpi/)
> Find your role: [Role Guides Overview](./)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
