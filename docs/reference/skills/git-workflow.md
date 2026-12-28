# git-workflow

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `plugins/delivery/skills/git-workflow`                                         |
| Invocation  | Invoked directly as `/git-workflow`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Manage Git configuration, Conventional Commits, merges/rebases, GitHub and Azure Repos PRs, Azure Pipelines builds, GitLab MRs/pipelines, and PR XML references. Invoke only when the user clearly asks for Git setup, commits, merges, PRs/MRs, or pipeline inspection; do not load for routine code edits or read-only git status.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/git-workflow` whenever setting up Git, authoring Conventional Commits, merging or rebasing branches, preparing GitHub or Azure Repos pull requests, inspecting Azure Pipelines builds, managing GitLab merge requests and pipelines, or generating XML PR references. All local-config, staging, commit, push, and remote PR/MR mutations enforce explicit confirmation gates.

## Example usage

Invoke `/git-workflow` for a targeted SCM or CI task, such as generating a structured pull request description from local commits, repairing an existing open GitHub pull request in place, or inspecting a GitLab merge request pipeline:

```text
/git-workflow mode=pr-github action=prepare base=origin/main
```

```text
/git-workflow mode=pr-github action=update base=main
Repair only the title and description of the existing open PR for this branch. Read the live PR, apply the repository template, preserve human edits, and show the proposed delta before writing.
```

### GitHub Pull Request Actions (`mode=pr-github`)

| Action    | No open PR matches                                                          | One verified open PR matches                                                                                             |
|-----------|-----------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------|
| `prepare` | Write local `.copilot-tracking/pr/pr.md` with zero remote lookups or writes | No remote lookup or write (local proposal only)                                                                          |
| `create`  | Propose creation only after confirmed absence and final write approval      | Return the existing PR URL and offer an in-place update preview instead of creating a duplicate                          |
| `update`  | Stop and report the missing target without creating a PR                    | Read the live PR, preserve human edits, return `Unchanged` when identical, or show the delta for approval before writing |
