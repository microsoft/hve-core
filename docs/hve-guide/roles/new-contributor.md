# New Contributor Guide

Install the plugin and try `/rpi` on a small task, then move to full multi-phase workflows as you get comfortable.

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

1. Provides structured workflows for planning, implementation, review, and commits
2. Offers `/rpi` for single-phase runs, full cycles, and code walkthroughs
3. Saves plans and review records in `.copilot-tracking/` so you can resume in a later chat
4. Applies workflow, Markdown, and repository-owned instructions automatically on matching files

## Your Onboarding Path

Work through these milestones at your own pace.

### Milestone 1: Setup and Exploration

Install the plugin and run your first skill command.

1. Follow the [installation guide](../../getting-started/install) to set up your development environment.
2. Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) in VS Code, GitHub Copilot app, or Copilot CLI. You can use chat even if your host does not support canvases.
3. Open a chat and complete [First Interaction](../../getting-started/#first-interaction) with `/rpi` (`/hve-core:rpi` or `/hve-base:rpi` in VS Code).
4. Run `/rpi phase=plan` on a small task (or `/rpi phase=walkthrough` to explore an unfamiliar file). In VS Code with All installed, add the plugin prefix: `/hve-core:rpi phase=plan` (or `/hve-base:rpi phase=plan` with `hve-base`).

Start with single-phase `/rpi phase=<phase>` runs so you can inspect each artifact, then move to `/rpi phase=full` when you want coordinated runs.

Checkpoint: You can invoke HVE Core skills, inspect their output, and understand the chat workflow.

### Milestone 2: Guided Workflow

Complete a Plan-Implement-Review cycle step by step.

1. Pick a small task, such as a bug fix or documentation update.
2. Plan the change with `/rpi phase=plan` (run `/rpi phase=research` if local files cannot answer a question).
3. Implement the approved tasks with `/rpi phase=implement`.
4. Review the diff against the plan with `/rpi phase=review` (or `/code-review` for a standalone review) before committing.
5. Commit using `/git-workflow mode=commit` for a Conventional Commits message.

Checkpoint: You have completed one full RPI cycle and understand how phases connect.

### Milestone 3: Independent Workflow

Use skills selectively and combine workflows for larger tasks.

1. Use `/rpi phase=full` for end-to-end coordination on a multi-file change, with the optional RPI Workflow canvas (`hve-core-rpi-workflow`).
2. Explore additional skills in the [Engineer Guide](engineer) or your role guide.
3. Explore the complete plugin inventory, or invoke `/hve-setup` to configure repository adoption or MCP servers (see the [Role Overview](./#role-overview)).
4. To resume, open the saved plan and related records (optional research, changes, and review files).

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
/rpi phase=plan Plan the implementation for adding CSV export to the reporting
API. The endpoint should accept date range parameters, stream results for large
datasets, and follow existing response format patterns in
src/api/handlers/reports.py.
```

```text
/rpi phase=research Research how error handling works in this codebase. Look at
exception hierarchies in src/errors/, how validation errors propagate from API
handlers to responses, and logging patterns including structured logging and
correlation IDs.
```

```text
/rpi phase=implement Implement the approved plan in .copilot-tracking/plans/
and use the Goals, Requirements, Details, References, and Dependencies blocks
under each Pxx-Txx item. Run tests after each component.
```

```text
/rpi phase=review Review my implementation. Check for error handling gaps,
verify correctness against the plan, and validate compliance with repository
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

| Skill          | How to Invoke                          | Purpose                                      | When to Use  |
|----------------|----------------------------------------|----------------------------------------------|--------------|
| `rpi`          | `/rpi phase=plan`                      | Structured implementation planning           | Milestone 1+ |
| `rpi`          | `/rpi phase=research`                  | Research questions local files cannot answer | Milestone 1+ |
| `rpi`          | `/rpi phase=implement`                 | Evidence-led implementation                  | Milestone 2+ |
| `rpi`          | `/rpi phase=review`                    | Review the diff against the plan             | Milestone 2+ |
| `rpi`          | `/rpi phase=full`                      | Full RPI lifecycle coordination              | Milestone 3+ |
| `code-review`  | `/code-review`                         | Standalone PR, branch, or local diff review  | Milestone 2+ |
| `git-workflow` | `/git-workflow mode=commit\|pr-github` | Conventional commits and pull requests       | Milestone 2+ |

## Tips

| Do                                                       | Don't                                                      |
|----------------------------------------------------------|------------------------------------------------------------|
| Follow the milestones in order for your first project    | Skip to Milestone 4 without understanding the fundamentals |
| Start with small, well-defined tasks                     | Tackle large refactors before completing Milestone 2       |
| Read skill output carefully to learn patterns            | Accept all suggestions without checking evidence           |
| Use `/git-workflow mode=commit` for Conventional Commits | Write commit messages manually until you know the format   |
| Ask for help in the repository discussions               | Struggle silently when stuck on tooling or workflow issues |

## Related Roles

* [Engineer Guide](engineer): Move here after completing these milestones for day-to-day engineering workflows.
* [Role Guides Overview](./): After Milestone 2, open the guide for your role (TPM, Data Scientist, SRE, and more).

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
