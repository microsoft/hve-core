---
description: 'Jira platform bindings, bundled Python CLI commands, credential setup safety boundary, field discovery, JQL/parsing deltas, triage, and sprint planning.'
---

<!-- markdownlint-disable-file -->
# Jira Platform & CLI Reference

Jira platform bindings and bundled Python CLI documentation for the `backlog` skill (`scripts/jira/scripts/jira.py`, Python 3.12+). Supports Jira Cloud (email + API token, unscoped or scoped Cloud mode) and Jira Server / Data Center (PAT).

Prefer `--fields` on read commands (`search`, `get`, `comments`) with dot-notation (such as `fields.status.name`) to keep output bounded.

## Authentication & Operational Variables

| Variable                | When required             | Purpose                                                                                             |
|-------------------------|---------------------------|-----------------------------------------------------------------------------------------------------|
| `JIRA_BASE_URL`         | Always                    | Jira base URL, for example `https://company.atlassian.net`                                          |
| `JIRA_USER_EMAIL`       | Jira Cloud                | Account email for HTTP Basic authentication                                                         |
| `JIRA_API_TOKEN`        | Jira Cloud                | Expiring API token paired with `JIRA_USER_EMAIL`                                                    |
| `JIRA_PAT`              | Jira Server / Data Center | Personal access token for Bearer authentication                                                     |
| `JIRA_CLOUD_TOKEN_MODE` | Jira Cloud optional       | `unscoped` (default) or `scoped` (routes to fixed `https://api.atlassian.com/ex/jira/{cloudId}`)    |
| `JIRA_CLOUD_ID`         | Scoped Jira Cloud token   | Atlassian Cloud resource identifier (confirm association with `JIRA_BASE_URL` out of band)          |
| `JIRA_AUDIT_LOG`        | Optional                  | Fail-closed, write-ahead JSON Lines audit log path (records `attempt` before send, `outcome` after) |
| `JIRA_AUDIT_ACTOR`      | Optional                  | Overrides recorded actor identity in audit log                                                      |
| `JIRA_DEBUG`            | Optional (inherited only) | `1` prints redacted traceback on failure; never disables redaction                                  |
| `JIRA_ALLOW_INSECURE`   | Optional                  | `1` permits loopback HTTP development endpoints only                                                |
| `JIRA_CONFIRM_WRITES`   | Optional (inherited only) | `1` satisfies CLI write confirmation gate without `--confirm` or `--yes`                            |

Mixed Cloud and Data Center credentials fail closed. Scoped Cloud tokens require `read:jira-work` for reads and `write:jira-work` for writes.

## Credential Setup Safety Boundary

When credentials are missing or failing, follow these non-negotiable rules:

* **NEVER ask for, accept, or echo a token or PAT in chat.** Display:
  ```text
  ⚠️ NEVER paste your API token or PAT into this chat.
     Tokens entered here are sent through the AI model and are not secure.
     Edit the credentials file directly in the editor instead.
  ```
* Write ONLY non-secret values (`JIRA_BASE_URL`, `JIRA_USER_EMAIL`) and placeholder tokens to `~/.jira.env` (outside any repository, mode `0600` on POSIX via `umask 077; touch ~/.jira.env; chmod 0600 ~/.jira.env`, user-only ACL on Windows). The CLI reads `~/.jira.env` in-process as literal data without shell evaluation and never overwrites inherited environment variables.
* NEVER run `printenv | grep -i JIRA` or print any credential value/prefix. Audit inherited variables strictly as set/missing:
  ```sh
  for v in JIRA_BASE_URL JIRA_USER_EMAIL JIRA_API_TOKEN JIRA_PAT JIRA_CLOUD_TOKEN_MODE JIRA_CLOUD_ID JIRA_AUDIT_LOG JIRA_AUDIT_ACTOR; do
    if printenv "$v" >/dev/null 2>&1; then echo "$v: set"; else echo "$v: missing"; fi
  done
  ```
* Never modify a shell profile without explicit user confirmation, and send nothing over the network until the user confirms credentials are saved and requests connectivity validation via one read-only call.

## Command Surface (`scripts/jira/scripts/jira.py`)

| Category | Command      | Syntax                                                                                  | Description                                                  |
|----------|--------------|-----------------------------------------------------------------------------------------|--------------------------------------------------------------|
| Discover | `search`     | `python scripts/jira/scripts/jira.py search '<jql>' [max_results] [--fields ...]`       | Search issues with bounded JQL (default `max_results = 50`)  |
| Discover | `get`        | `python scripts/jira/scripts/jira.py get <ISSUE-KEY> [--fields ...]`                    | Read one issue                                               |
| Context  | `comments`   | `python scripts/jira/scripts/jira.py comments <ISSUE-KEY> [ISSUE-KEY ...] [--fields]`   | List comments across one or more issues                      |
| Context  | `fields`     | `python scripts/jira/scripts/jira.py fields <PROJECT-KEY> [issue-type-id]`              | Discover issue types or required create fields for a project |
| Mutate   | `create`     | `python scripts/jira/scripts/jira.py create ['<json>'] [--confirm]`                     | Create an issue from JSON argument or stdin                  |
| Mutate   | `update`     | `python scripts/jira/scripts/jira.py update <ISSUE-KEY> ['<json>'] [--confirm]`         | Update changed issue fields from JSON argument or stdin      |
| Mutate   | `transition` | `python scripts/jira/scripts/jira.py transition <ISSUE-KEY> '<name-or-id>' [--confirm]` | Move an issue between workflow states by name or numeric ID  |
| Mutate   | `comment`    | `python scripts/jira/scripts/jira.py comment <ISSUE-KEY> ['<body>'] [--confirm]`        | Add a comment from argument or stdin                         |

Do not assume issue-linking, sprint-planning, or board-capacity APIs exist; report unsupported operations rather than approximating them.

## Platform Bindings

| Binding                    | Jira value                                                                   |
|----------------------------|------------------------------------------------------------------------------|
| Platform tracking root     | `.copilot-tracking/jira-issues/`                                             |
| Reference-ID prefix        | `JI` (for example `JI001`)                                                   |
| Item vocabulary            | "issue"; item key is the Jira issue key (for example `PROJ-123`)             |
| Item types                 | Epic, Story, Task, Bug, Sub-task (project-dependent; validate with `fields`) |
| Priority scale             | Highest, High, Medium, Low, Lowest                                           |
| Action verbs               | Create, Update, Transition, Comment, No Change                               |
| Analysis file              | `artifact-analysis.md` (PRD paths) or `issue-analysis.md` (discovery paths)  |
| Plan file                  | `issues-plan.md`                                                             |
| Identity and assigned work | Resolved via JQL `currentUser()` (empty result is valid, not failed auth)    |

## Task Planning Delta

| Binding              | Jira resolution                                                                                                                                                                               |
|----------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Identity resolution  | `currentUser()` inside the assigned-work query (the CLI exposes no `myself` endpoint)                                                                                                         |
| Assigned-to-me query | `search 'project = "<KEY>" AND assignee = currentUser() ORDER BY updated DESC' --fields key,fields.summary,fields.status.name,fields.issuetype,fields.labels,fields.priority,fields.assignee` |
| Type / State / Scope | JQL `issuetype`, `status`, `project`, `component`, and `sprint` clauses                                                                                                                       |

## Field Vocabulary & Relationship Semantics

Map ONLY fields validated through `fields` or observed on existing issues (`project`, `summary`, `issuetype`, `description`, `labels`, `priority`, `assignee`, `parent`).

* Never invent Epic Link or custom field names — mark unconfirmed hierarchy fields as `needs_review` and flatten unconfirmed parent relationships.
* Jira descriptions may use Atlassian Document Format (ADF); read as data and do not assume Markdown round-trips cleanly.
* Always scope JQL with `project = "<KEY>"` plus a status or issue-type clause (see `references/jira/jql-reference.md`).
* Include `project` in `--fields` during Destination Binding (`get <ISSUE-KEY> --fields project`) to verify `fields.project.key`.

## Triage & Sprint Planning Deltas

* **Triage:** Send ONLY changed fields in `update` (never overwrite concurrent edits); re-read with `get` after human review before updating; move workflow states via `transition`, never via `status` in `update`. Flag unset/default priority, empty labels, unassigned in-progress issues, empty descriptions, orphan stories/tasks, and unavailable transitions for user review.
* **Sprint planning:** Sprint, story-points, and burndown fields are instance-specific custom fields — confirm each via `fields` discovery before use and report unavailable dimensions rather than guessing field IDs. Tracking root: `.copilot-tracking/jira-issues/sprint/{{sprint-kebab}}/`.

## Troubleshooting

| Symptom                    | Cause                                     | Resolution                                                                                    |
|----------------------------|-------------------------------------------|-----------------------------------------------------------------------------------------------|
| `JIRA_BASE_URL is not set` | Missing base URL                          | Export `JIRA_BASE_URL` or configure `~/.jira.env`                                             |
| Authentication error       | Wrong token or mixed Cloud/DC credentials | Verify `JIRA_PAT` (DC/Server) OR `JIRA_USER_EMAIL` + `JIRA_API_TOKEN` (Cloud); never mix both |
| `Invalid issue key`        | Malformed key                             | Use `PROJ-123` format                                                                         |
| Transition not found       | Target workflow transition unavailable    | Re-run using an available transition name from the error output                               |
| JSON payload error         | Invalid JSON passed to `create`/`update`  | Validate JSON syntax and retry                                                                |
