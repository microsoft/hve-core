---
description: 'Single-tracker execution contract, constrained gh fallback invocation shape, grooming allowlist, and freshness guardrails for GitHub backlog operations.'
---

# GitHub Backlog Execution Reference

Use this contract when executing a single-item `add`, a reviewed `run` handoff, or an approved `groom` writeback against one confirmed GitHub repository (directly or inside an isolated `general-purpose` subagent scoped exclusively to GitHub).

## Single-Tracker Isolation & Dispatch Contract

Every execution requires ALL of the following inputs — a missing field is a stop condition, never a value to infer:

* Confirmed destination: `owner/repo`.
* Pre-sanitized operation set carrying reference ID (`IS001`), action verb, target fields, labels, and any parent issue.
* Workflow classification and each operation's freshness precondition (`Expected Updated At`) when the workflow requires one (mandatory for Grooming).
* Active autonomy tier (`full`, `partial`, or `manual`).
* Tracking directory path for `handoff.md` and `handoff-logs.md`.
* Dry-run flag (`true` or `false`).
* Applicable content-policy rules (subagents receive no custom instructions automatically; block community-visible writes if those rules were not provided).

GitHub is the ONLY tracker reachable during this run. Stop and report any Azure DevOps or Jira request rather than attempting a workaround.

## Access Surface & Constrained `gh` Fallback Shape

Prefer the host's GitHub MCP tools whenever available. Use the `gh` CLI ONLY for an operation whose MCP tool is absent — an MCP call error never switches surfaces to `gh`.

When using `gh`, every terminal command MUST match one of the allowlisted shapes below. Commands that support `--repo` MUST use `--repo <owner>/<repo>` naming the confirmed destination. Account and API commands do not support `--repo`: use only the literal API paths listed below, with the confirmed owner and repository where applicable.

* **Reads:** `gh issue view`, `gh issue list`, `gh search issues`, `gh search prs`, `gh auth status` (NEVER `--show-token`), and `gh api --method GET` on a literal `user`, `orgs/<org>/issue-types`, or `repos/<owner>/<repo>/` path for the confirmed repository.
* **Writes:** `gh issue create`, `gh issue edit`, `gh issue comment`, `gh issue close`, and `gh pr edit`, limited to the documented flags in `references/github/platform.md`.

**Reject and stop** on ANY command that violates these bounds:

* Missing `--repo` on a command that supports it, a repository or organization outside the confirmed destination, or an unresolved `{owner}`/`{repo}`/`{branch}` placeholder.
* Inline `--body` or `--comment` text (always write sanitized text to a file in the tracking directory and pass `--body-file`), or `--body-file` outside the tracking directory / stdin.
* `gh api` without `--method GET`, or with `-f`, `-F`, `--raw-field`, `--field`, `--input`, or `graphql`.
* `gh pr edit --base`, reviewer/project/attach/editor/web/template flags, or `--add-assignee @copilot` outside an explicit Assign Copilot operation.
* Disallowed subcommands (`merge`, `delete`, `reopen`, `transfer`, `lock`, `pin`, or any `gh auth` subcommand other than `status`).
* Shell pipes, redirections, command substitutions, background execution, chaining (`;`, `&&`, `||`), wrapper interpreters (`sh`, `bash`, `env`, `sudo`), or inline credential variables.

## Required Execution Steps

Read `references/github/platform.md`, `references/github/operations.md`, and (for contributor-facing text) `references/github/community-interaction.md`. Stop immediately on any unchecked human-review checkbox — never mark it complete.

1. **Verify contract:** Confirm `owner/repo` and supported action verbs. For Grooming, permit ONLY `Update` or `Comment`, at most one operation per issue, and a valid RFC 3339 `Expected Updated At` on every operation.
2. **Verify `gh` identity (when using `gh`):** Confirm `gh api --method GET user` matches the identity recorded during Platform Resolution. Stop before the first write if it differs or was unrecorded.
3. **Validate before creating:** Discover valid repository issue types and labels; fetch any parent issue and verify sub-issue relationship rules in `references/github/hierarchy.md`.
4. **Execute in checkpoint order:**
   * **Grooming field allowlist:** Revalidate immediately before every Grooming API call — `Update` accepts ONLY `title` and `body`; `Comment` accepts ONLY `body`. Reject `labels`, `assignees`, `milestone`, `state`, `state_reason`, `type`, `duplicate_of`, and all other mutation fields.
   * **Freshness check (`Expected Updated At`):** Immediately before any freshness-guarded Update or Comment, re-fetch the issue and compare `updated_at` (`updatedAt` on `gh`) for exact equality. On mismatch, do NOT mutate: record `Skipped: stale approval` with expected and observed timestamps, then require rehydration and renewed approval.
   * **Comment-before-closure:** For any community-visible close, the explanatory comment MUST succeed before calling close; a failed comment stops the close.
   * **`gh` label updates:** Compute the full target label set and pass differences via `--add-label` / `--remove-label`.
   * **Checkpointing:** Write dry runs to `handoff-dryrun.md` only; for live runs, append each operation's reference ID, action, surface (`mcp` or `gh`), and returned issue/PR number to `handoff-logs.md` before starting the next.
5. **Re-sanitize executor-authored text:** Re-run every Content Sanitization Guard from `SKILL.md` on any text composed during execution. Neutralize ingested markup that could auto-close unrelated issues or notify uninvolved users. Never write `.copilot-tracking/` paths into GitHub fields or comments.

## Structured Result Format

```markdown
## GitHub Backlog Execution: [scope]

**Destination**: [owner/repo]
**Autonomy**: [full|partial|manual] | **Dry run**: [yes|no]

| Reference | Action | Target        | Surface | Outcome                    | Issue             |
|-----------|--------|---------------|---------|----------------------------|-------------------|
| [IS001]   | [verb] | [item or new] | [mcp|gh]| [succeeded|failed|skipped] | [number or blank] |

**Attempted**: [n] | **Succeeded**: [n] | **Failed**: [n] | **Skipped**: [n]
**Stopped because**: [condition, or "ran to completion"]
**Log**: [workspace-relative path to handoff-logs.md or handoff-dryrun.md]
```
