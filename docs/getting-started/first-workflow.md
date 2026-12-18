# Your First Full Workflow

> [!NOTE]
> Part of the [Getting Started Journey](./), following [First Interaction](./#first-interaction) and continuing in [New Contributor Milestones](../hve-guide/roles/new-contributor#milestone-3-independent-workflow).

Decide whether a missing README should block a pull request. Try the rule against a folder in your project before you approve it, then apply the approved changes and review the result in fresh context using `/rpi`.

## Prerequisites

* HVE Core installed from `main` in Copilot CLI, GitHub Copilot App, or VS Code (see [Installing HVE Core](install)). Stable and Prerelease branches currently carry older plugin catalogs until promotion.
* A repository with documentation folders you want to check.
* `.copilot-tracking/` added to the repository's `.gitignore` so local plans and review notes stay out of commits.
* About 15 to 20 minutes of hands-on time for the full workflow (about 5 minutes if you stop after Part 1).

## Invoke `/rpi` in Your Client

| Client                                 | Command form                                                                           |
|----------------------------------------|----------------------------------------------------------------------------------------|
| Copilot CLI                            | `/rpi phase=plan ...` or `/rpi phase=full ...`                                         |
| GitHub Copilot App                     | Choose the `rpi` skill and enter your request starting at `phase=plan` or `phase=full` |
| VS Code with All (`hve-core`) plugin   | `/hve-core:rpi phase=plan ...` or `/hve-core:rpi phase=full ...`                       |
| VS Code with focused `hve-base` plugin | `/hve-base:rpi phase=plan ...` or `/hve-base:rpi phase=full ...`                       |
| Repository copy in VS Code             | `/rpi phase=plan ...` or `/rpi phase=full ...`                                         |

## Part 1: Propose a Plan and Stop Before Edits

Start with `phase=plan` when you want to inspect the repository and review a proposed scope without modifying source files.

In Copilot CLI, enter:

```text
/rpi phase=plan Check how this project documents its folders. Propose a README policy that fits the existing layout. Show me an example from the repo and flag any exceptions. Stop before editing source files.
```

In Copilot App or VS Code, use the invocation form from the table above with the same request.

### Verify the Plan Output

1. Open the generated plan file under `.copilot-tracking/plans/`.
2. Check the folder Copilot cited against the proposed README rule.
3. Confirm Copilot flagged any top-level documentation folders that currently lack a README, or stated clearly that no gaps exist.
4. Confirm no repository source files were modified. `phase=plan` stops before implementation.
5. If the proposed rule would reject a valid folder layout, reply with which folders to exclude and why so Copilot updates the plan before any edits begin.

## Part 2: Settle the Policy Decision in a Full Workflow

Some folders already lack a README. Choose which gaps should fail the build:

| Your choice                 | What changes in the plan                                                                |
|-----------------------------|-----------------------------------------------------------------------------------------|
| Flag new gaps only          | Record the existing exceptions and remove each exception when its folder gets a README. |
| Require a README everywhere | Fill the existing gaps before turning on the check.                                     |

If your project has no existing gaps, Copilot reports that directly and lets you review the proposed scope instead of asking about exceptions.

Run `/rpi phase=full mode=manual` for a resumable workflow that stops for your approval at every phase transition:

```text
/rpi phase=full mode=manual Enforce a README policy for top-level documentation folders that matches this repository's layout. Flag any folders currently missing a README, confirm how to handle existing gaps before editing source files, apply the approved changes, and review the result against the plan.
```

If you run `/rpi phase=full` without `mode=manual`, choose **Plan with me** to stop before implementation. Check the proposed folders and exclusions, then tell Copilot when to begin. If you choose **Handle it end to end**, Copilot can continue through review without a separate plan approval prompt. For a plan only, run `/rpi phase=plan`.

### What Happens in Each Phase

| Phase     | Responsibility                                                                                                                                 | Durable artifact                                              |
|-----------|------------------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------|
| Plan      | Inspects the repository, surfaces folder evidence beside the open question, and stops for your approval with `mode=manual` or **Plan with me** | `.copilot-tracking/plans/<date>/<task-slug>-plan.md`          |
| Implement | Applies only the approved changes and records the checks it ran                                                                                | `.copilot-tracking/changes/<date>/<task-slug>-changes.md`     |
| Review    | Dispatches a reviewer with fresh context by default to compare the implementation and check evidence against every plan requirement            | `.copilot-tracking/reviews/logs/<date>/<task-slug>-review.md` |
| Follow-up | Presents findings so you decide which items to address now and which to leave for later                                                        | Recorded in the session state and follow-up summary           |

Ask for research if facts are missing, a challenge to an assumption (`phase=challenge`), or a critique of the plan (`phase=critique`). After review, use `phase=refine` to simplify the change.

### Answer Decisions in Chat or the Canvas

In Copilot App (and hosts with canvases enabled), `/rpi phase=full` opens the **RPI Workflow** canvas (`hve-core-rpi-workflow`) beside the chat. When stopped for your review (with `mode=manual` or **Plan with me**), you can read the folder evidence, pick your answer to the existing-gaps question, review the exact message before sending, and inspect how Copilot understood your choice before approving implementation. See [Answer a Decision in the RPI Workflow Canvas](../rpi/rpi-workflow-canvas#answer-a-decision).

The same workflow runs in plain chat without opening a canvas. You can answer open questions directly in your reply and confirm when the plan is ready for implementation.

## Run Single Phases or Standalone Reviews

You do not need the `phase=full` resumable workflow for every task. Use single phases when you want manual control or a narrow check:

| Command                            | When to use it                                                                                 |
|------------------------------------|------------------------------------------------------------------------------------------------|
| `/rpi phase=research <question>`   | Investigate an unknown area before planning ([Optional Research](first-research))              |
| `/rpi phase=plan <task>`           | Produce a reviewable plan and stop before edits                                                |
| `/rpi phase=implement <plan-path>` | Execute an already approved plan and record evidence                                           |
| `/rpi phase=review <plan-path>`    | Run a fresh-context acceptance review against an approved plan and change log                  |
| `/rpi phase=walkthrough <target>`  | Explain a change or subsystem you want to understand                                           |
| `/code-review`                     | Run an independent functional review of any existing PR, branch diff, commit, or local changes |

When running single phases manually, use `/clear` whenever accumulated chat context stops serving the next phase. To resume, give Copilot the saved plan and change log under `.copilot-tracking/`. Include the critique if one ran. Walkthrough saves a record only when you record a decision or request a change. See [Context Engineering](../rpi/context-engineering) and the [RPI Skill Reference](../reference/skills/rpi).

## Troubleshooting

| Issue                                      | Resolution                                                                                                                                                                              |
|--------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Copilot starts editing during `phase=plan` | Remind Copilot that `phase=plan` stops before implementation and point to the saved plan under `.copilot-tracking/plans/`                                                               |
| A later phase misses earlier decisions     | Name the exact `.copilot-tracking/plans/` or `.copilot-tracking/changes/` artifact path in your prompt                                                                                  |
| Canvas does not open                       | Confirm the `hve-core` or `hve-base` plugin is installed (not the VSIX) and canvases are enabled in your host. See [Troubleshooting](troubleshooting#rpi-workflow-canvas-not-available) |
| Wrong prefix in VS Code                    | Use `/hve-core:rpi` for All or `/hve-base:rpi` for the focused Base plugin                                                                                                              |

## Next Steps

* Investigate an unknown codebase question before planning in [Optional Research](first-research)
* Learn canvas controls in [RPI Workflow Canvas](../rpi/rpi-workflow-canvas)
* Continue toward independent workflows in [New Contributor Milestones](../hve-guide/roles/new-contributor#milestone-3-independent-workflow)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
