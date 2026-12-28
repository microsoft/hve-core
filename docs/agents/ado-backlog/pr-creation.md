# Pull Request Creation Workflow

Use `/git-workflow mode=pr-ado` to prepare or create a pull request in Azure Repos, `/git-workflow mode=pr-github` for GitHub pull requests, and `/git-workflow mode=gitlab` for GitLab merge requests. In VS Code with a plugin installed, include the plugin prefix such as `/hve-core:git-workflow` or `/hve-delivery:git-workflow`.

## Local Preparation Versus Remote Creation

When external write intent is ambiguous, `/git-workflow` defaults to local preparation (`action=prepare`):

| Action    | Platforms                                    | Remote calls | Behavior                                                                                                                                                                                                                     |
|-----------|----------------------------------------------|--------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `prepare` | GitHub (`pr-github`), Azure Repos (`pr-ado`) | None         | Uses local Git evidence only, applies content sanitization, and writes `.copilot-tracking/pr/new/<normalized-branch>/pr.md` (or `.copilot-tracking/pr/pr.md`)                                                                |
| `create`  | GitHub (`pr-github`), Azure Repos (`pr-ado`) | Gated writes | Runs mandatory preflight, confirms project and repository, checks push consent separately, and asks for final PR-write approval (on GitHub, offers an in-place update preview if an open PR already exists)                  |
| `update`  | GitHub (`pr-github`) only                    | Gated writes | Reads the live open PR, applies the repository template while preserving human edits, returns `Unchanged` when identical, or shows the delta for approval before updating (Azure Repos supports `prepare` and `create` only) |

For Azure Repos (`mode=pr-ado action=create`), the workflow confirms `adoProject` and `repository`, checks tool readiness, applies the content sanitization guards, discovers candidate work items and reviewers, and pauses for confirmation before writing. Its final summary distinguishes work items and reviewers that were actually linked or added from proposals or failures.

## Safety and Separation from Backlog Management

Pull request and merge request operations belong to `/git-workflow`, separate from `/backlog`. A local Git remote URL alone never confirms external hosting authority for remote creation, and the workflow never checks human-review, security-attestation, manual-test, or hosted-CI checkboxes on your behalf.

Earlier releases used standalone commands such as `/ado-pull-request` and `/pull-request` or legacy backlog agents. Those flows now run through `/git-workflow` with unified push-consent and write-approval gates.

## Where to Go Next

* [Git Workflow reference](../../reference/skills/git-workflow) covers setup, Conventional Commits, merges, PRs, MRs, Azure Pipelines, and PR XML references.
* [Build Monitoring](build-monitoring) covers read-only Azure Pipelines inspection via `/git-workflow mode=build-ado`.
* [Backlog Management overview](../backlog/) explains read-only backlog planning and guarded tracker execution.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
