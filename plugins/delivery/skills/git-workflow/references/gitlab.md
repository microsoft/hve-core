---
description: 'Manage GitLab merge requests, notes, pipelines, and job logs with the bundled Python CLI.'
---

# GitLab CLI Reference

## Overview

Inspect and update GitLab merge requests, notes, pipelines, and job logs against GitLab.com or self-managed GitLab instances using the repository-local Python CLI at `scripts/gitlab/scripts/gitlab.py` (not the official GitLab MCP server). Prefer `--fields` on read operations to keep output concise.

GitLab uses project-scoped MR IIDs such as `!42`; pass the numeric IID (`42`), not the global merge request ID.

## Prerequisites

Requires Python 3.11 or later. Set environment variables before running any command:

| Variable                 | Required    | Example              | Purpose                                                                         |
|--------------------------|-------------|----------------------|---------------------------------------------------------------------------------|
| `GITLAB_URL`             | Yes         | `https://gitlab.com` | GitLab instance URL                                                             |
| `GITLAB_AUTH_MODE`       | Optional    | `oauth`              | `oauth` or explicit `legacy-token` compatibility mode                           |
| `GITLAB_OAUTH_CLIENT_ID` | OAuth       | Application ID       | Non-confidential OAuth application ID; no client secret                         |
| `GITLAB_TOKEN`           | Legacy mode | `glpat-...`          | PAT accepted only with `GITLAB_AUTH_MODE=legacy-token`                          |
| `GITLAB_PROFILE`         | No          | `default`            | Named OAuth profile                                                             |
| `GITLAB_TOKEN_STORE`     | No          | path                 | OAuth store override; parent must be owner-only on POSIX                        |
| `GITLAB_ALLOW_INSECURE`  | No          | `1`                  | Permit explicit loopback HTTP development endpoints only                        |
| `XDG_DATA_HOME`          | No          | path                 | POSIX data root used for the default OAuth store                                |
| `LOCALAPPDATA`           | No          | path                 | Reserved Windows data root; OAuth persistence currently fails closed on Windows |
| `GITLAB_PROJECT`         | No          | `group/project`      | Project path or numeric project ID                                              |

If `GITLAB_PROJECT` is unset, the CLI detects the project from `git remote get-url origin`. Set `GITLAB_PROJECT` explicitly outside a git repository or when targeting another project.

### Operational Variables

| Variable             | Required | Purpose                                                                                 |
|----------------------|----------|-----------------------------------------------------------------------------------------|
| `GITLAB_AUDIT_LOG`   | No       | Path to a JSON Lines audit log. When set, every request is audited (see Audit Logging). |
| `GITLAB_AUDIT_ACTOR` | No       | Overrides the recorded actor identity (for example, a CI service principal).            |
| `GITLAB_DEBUG`       | No       | Set to `1` to print a redacted traceback on failure. Never disables redaction.          |

### Audit Logging

When `GITLAB_AUDIT_LOG` is set, the CLI writes a fail-closed, write-ahead JSON Lines audit trail for every REST API and OAuth form request:

* An `attempt` record is written **before** the request is sent; if writing fails, the operation aborts before sending.
* An `outcome` record (`success` or `error`, with HTTP status on failure) is written after completion.

REST records include UTC timestamp, actor, auth mode, normalized origin, operation, HTTP method, and event. OAuth records use bounded operation and failure kinds without actor, origin, client, profile, code, body, or free-form error fields. Tokens and authorization headers are never written. Place the audit log at an access-controlled path.

### Credential Rotation & Storage

OAuth is the default. Register a non-confidential application with redirect URI `http://127.0.0.1:8766/callback` and `api` scope. Set `GITLAB_URL` and `GITLAB_OAUTH_CLIENT_ID`, then run `auth login` (PKCE with rotating refresh tokens) or human-assisted `auth device-login`.

Default POSIX store: `$XDG_DATA_HOME/hve-core/gitlab/gitlab-token.json` (fallback `~/.local/share/hve-core/gitlab/gitlab-token.json`) with mode `0600` files in an owner-only directory. Windows OAuth persistence fails closed; use `GITLAB_AUTH_MODE=legacy-token` on Windows until a protected backend exists.

## Quick Start

```bash
export GITLAB_URL="https://gitlab.com"
export GITLAB_OAUTH_CLIENT_ID="your-application-id"
export GITLAB_PROJECT="group/project"

python scripts/gitlab/scripts/gitlab.py auth login
python scripts/gitlab/scripts/gitlab.py mr-list opened --fields iid,title,author.name
python scripts/gitlab/scripts/gitlab.py pipeline-jobs 12345 --fields id,name,status,stage
```

## Parameters & Commands

### Common Option

| Parameter  | Applies To                                                       | Example                    | Description                                                                             |
|------------|------------------------------------------------------------------|----------------------------|-----------------------------------------------------------------------------------------|
| `--fields` | `mr-list`, `mr-get`, `mr-notes`, `pipeline-get`, `pipeline-jobs` | `--fields iid,title,state` | Extract specific fields with dot notation and print concise tabular or key-value output |

### Commands

Obtain explicit user confirmation before executing mutating commands (`mr-create`, `mr-update`, `mr-comment`, `pipeline-run`, `auth logout`).

| Command             | Arguments                  | Description                                                            |
|---------------------|----------------------------|------------------------------------------------------------------------|
| `auth login`        | None                       | Authenticate with Authorization Code and PKCE                          |
| `auth device-login` | None                       | Authenticate through human-assisted device authorization               |
| `auth status`       | None                       | Print secret-free local profile status                                 |
| `auth logout`       | None                       | Delete one local profile without revoking server authorization         |
| `mr-list`           | `[state] [max]`            | List merge requests, defaulting to all states and 20 results           |
| `mr-get`            | `<mr-iid>`                 | Get one merge request by project-scoped IID                            |
| `mr-create`         | `<json>` or stdin          | Create a merge request from a JSON payload                             |
| `mr-update`         | `<mr-iid> <json>` or stdin | Update merge request fields from a JSON payload                        |
| `mr-comment`        | `<mr-iid> <body>` or stdin | Add a comment to a merge request                                       |
| `mr-notes`          | `<mr-iid> [max]`           | List merge request notes, excluding system notes when using `--fields` |
| `pipeline-get`      | `<pipeline-id>`            | Get one pipeline by numeric ID                                         |
| `pipeline-run`      | `<branch-or-tag>`          | Trigger a pipeline for a branch or tag                                 |
| `pipeline-jobs`     | `<pipeline-id>`            | List all jobs for a pipeline across pages, up to 1,000 jobs            |
| `job-log`           | `<job-id>`                 | Print raw log output for a job (redacted and truncated)                |

## Examples

```bash
python scripts/gitlab/scripts/gitlab.py mr-list opened --fields iid,title,author.name,user_notes_count
python scripts/gitlab/scripts/gitlab.py mr-get 42 --fields iid,title,state,source_branch,target_branch

python scripts/gitlab/scripts/gitlab.py mr-create '{
  "source_branch": "feature/add-auth",
  "target_branch": "main",
  "title": "feat(auth): add OAuth login"
}'

echo "CI passed. Ready for review." | python scripts/gitlab/scripts/gitlab.py mr-comment 42

python scripts/gitlab/scripts/gitlab.py pipeline-get 12345 --fields id,status,web_url
python scripts/gitlab/scripts/gitlab.py pipeline-jobs 12345 --fields id,name,status,stage
python scripts/gitlab/scripts/gitlab.py job-log 67890
```

## Troubleshooting

| Symptom                                                   | Cause                                                                    | Resolution                                                                |
|-----------------------------------------------------------|--------------------------------------------------------------------------|---------------------------------------------------------------------------|
| `GITLAB_URL is not set`                                   | Required environment variable missing                                    | Export `GITLAB_URL` before running the script                             |
| `GITLAB_TOKEN is not set for legacy-token mode`           | Explicit legacy mode has no PAT                                          | Export a PAT only with `GITLAB_AUTH_MODE=legacy-token`                    |
| `GITLAB_TOKEN must not be set in oauth mode`              | Legacy PAT leaked into the OAuth configuration                           | Remove `GITLAB_TOKEN` or explicitly select legacy-token mode              |
| OAuth persistence is unavailable on Windows               | No protected Windows profile-store backend                               | Use explicit legacy-token mode or run OAuth from POSIX                    |
| `GITLAB_OAUTH_CLIENT_ID is not set`                       | OAuth application is not configured                                      | Set the public client ID, then run `auth login`                           |
| Callback listener cannot bind                             | Port 8766 is unavailable or not forwarded                                | Free the port or use `auth device-login`                                  |
| `timed out waiting for the GitLab OAuth token store lock` | Another process holds the profile-store lock                             | Wait for the other command to finish, then retry                          |
| `GitLab device response has invalid verification_uri`     | The verification URI is unsafe to display or does not match `GITLAB_URL` | Confirm `GITLAB_URL` matches the instance that serves device verification |
| `cannot parse git remote URL`                             | Project autodetection failed                                             | Set `GITLAB_PROJECT` explicitly                                           |
| `HTTP 401` or `HTTP 403`                                  | Credential is invalid or lacks access                                    | Re-login for OAuth; rotate the PAT in explicit legacy mode                |
| `HTTP 404`                                                | Wrong project, MR IID, pipeline ID, or job ID                            | Verify `GITLAB_PROJECT` and confirm the numeric identifiers               |
| `expected numeric ID`                                     | Non-numeric value passed to an ID argument                               | Use project MR IID values and numeric pipeline or job IDs                 |
| `python3 is required` or syntax errors on launch          | Unsupported interpreter                                                  | Run the script with Python 3.11 or later                                  |
