# Build Monitoring Workflow

Use `/git-workflow mode=build-ado` (or `/hve-core:git-workflow mode=build-ado` / `/hve-delivery:git-workflow mode=build-ado` in VS Code) to inspect an Azure Pipelines build. Supply the Azure DevOps project and a build ID, Azure Repos PR number, branch, or `latest`, along with the aspect you want (`status`, `logs`, or `changes`).

## How It Works

The workflow resolves the target build and queries Azure Pipelines through read-only MCP tools. Output can stay conversational in chat or save to `.copilot-tracking/pr/{{YYYY-MM-DD}}-build-{{buildId}}.md` when requested. Excerpted logs are checked for secrets and credentials before display, and findings point to actionable errors, line references, and suggested follow-up checks.

For GitHub Actions workflow runs, use GitHub tools directly. For GitLab pipelines and job logs, invoke `/git-workflow mode=gitlab`.

## Read-Only Authority Boundary

Build inspection is strictly read-only against remote pipeline services. The workflow reads build status, logs, changes, definitions, and run history, and never queues, retries, cancels, promotes, or modifies a pipeline stage.

Earlier releases exposed this check under `/ado-build-info` and older Azure DevOps backlog agents. Both are consolidated into `/git-workflow mode=build-ado`, keeping pipeline inspection separate from backlog item management.

To prepare or open an Azure Repos pull request, use `/git-workflow mode=pr-ado`. See [Pull Request Creation](pr-creation).

## Where to Go Next

* [Git Workflow reference](../../reference/skills/git-workflow) lists all `/git-workflow` modes, inputs, and safety gates.
* [Backlog Management overview](../backlog/) covers multi-platform work item planning and execution with `/backlog`.
* [Execution workflow](../backlog/execution) describes how reviewed backlog changes reach a tracker.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
