---
title: GitHub Code Scanning Alerts
description: Retrieves GitHub code scanning alerts and groups them by tool and rule ID using bundled scripts over the gh CLI.
---

# GitHub Code Scanning Alerts

## Overview

GitHub code scanning alerts are produced by static analysis tools such as CodeQL and Scorecard and surfaced in the GitHub Security tab. Because the GitHub Security tab is not accessible through the default MCP toolset, this skill ships PowerShell and POSIX scripts for read-only alert retrieval and grouping.

## Prerequisites

| Requirement | Details                                                                 |
|-------------|-------------------------------------------------------------------------|
| `pwsh`      | PowerShell 7+; install from <https://learn.microsoft.com/powershell>    |
| `gh` CLI    | Installed and on `PATH`; install from <https://cli.github.com>          |
| Auth        | Run `gh auth login` or set `GH_TOKEN`; requires `security_events` scope |
| Scope       | `security_events` for private repos; `public_repo` for public-only      |

The `repo` scope also satisfies `security_events`. The `gh` CLI handles authentication automatically; no explicit token passing is needed in commands.

`Get-CodeScanningAlerts.ps1` validates both prerequisites at startup and aborts with a targeted error message if either check fails.

## Quick Start

Resolve `<security-skill-root>` from the loaded skill location, then run:

```bash
pwsh "<security-skill-root>/scripts/code-scanning/Get-CodeScanningAlerts.ps1" -Owner "{owner}" -Repo "{repo}" -OutputFormat Json
```

This returns a JSON array of alert groups sorted by occurrence count, descending. Always use `-OutputFormat Json` when consuming results programmatically.

## Parameters Reference

| Parameter                        | Type   | Required | Default | Description                                                                                                                 |
|----------------------------------|--------|----------|---------|-----------------------------------------------------------------------------------------------------------------------------|
| `-Owner`                         | String | Yes      |         | GitHub organization or user that owns the repository                                                                        |
| `-Repo`                          | String | Yes      |         | Repository name                                                                                                             |
| `-OutputFormat`                  | String | No       | Table   | Output format: agents must always use `Json` for programmatic consumption; `GroupedJson` is accepted as an alias for `Json` |
| `-Branch`                        | String | No       | `main`  | Branch to scope alert results                                                                                               |
| `-IncludeDismissedStillDetected` | Switch | No       |         | Also report dismissed alerts that are still detected on the branch, as groups with `Kind` set to `dismissed-still-detected` |

> These parameters apply to `Get-CodeScanningAlerts.ps1`. For bash script flags including `-s {severity}` and `-d`, see Script Reference below.

## Script Reference

### Get-CodeScanningAlerts.ps1

```bash
# JSON output for programmatic consumption
pwsh "<security-skill-root>/scripts/code-scanning/Get-CodeScanningAlerts.ps1" -Owner "{owner}" -Repo "{repo}" -OutputFormat Json

# Scope to a specific branch
pwsh "<security-skill-root>/scripts/code-scanning/Get-CodeScanningAlerts.ps1" -Owner "{owner}" -Repo "{repo}" -Branch "{branch}" -OutputFormat Json

# Also report dismissed alerts that are still detected
pwsh "<security-skill-root>/scripts/code-scanning/Get-CodeScanningAlerts.ps1" -Owner "{owner}" -Repo "{repo}" -OutputFormat Json -IncludeDismissedStillDetected
```

### get-code-scanning-alerts.sh

Groups and sorts open code scanning alerts by occurrence count, descending. Requires `jq`.

```bash
# JSON output for programmatic consumption
bash "<security-skill-root>/scripts/code-scanning/get-code-scanning-alerts.sh" -o "{owner}" -r "{repo}"

# Scope to a specific branch
bash "<security-skill-root>/scripts/code-scanning/get-code-scanning-alerts.sh" -o "{owner}" -r "{repo}" -b "{branch}"

# Filter by severity
bash "<security-skill-root>/scripts/code-scanning/get-code-scanning-alerts.sh" -o "{owner}" -r "{repo}" -s critical

# Also report dismissed alerts that are still detected
bash "<security-skill-root>/scripts/code-scanning/get-code-scanning-alerts.sh" -o "{owner}" -r "{repo}" -d
```

## Usage Contract

Use `scripts/code-scanning/Get-CodeScanningAlerts.ps1` (or `get-code-scanning-alerts.sh`) for listing and grouping code scanning alerts. Do not use `gh api` as a fallback for listing or grouping.

When the GitHub MCP server is configured with the `code_security` toolset, read-only access to code scanning alerts is available without `gh api`.

### JSON Output Shape

`-OutputFormat Json` returns an array of group objects containing: `RuleDescription`, `RuleId`, `Tool`, `SecuritySeverity`, `Severity`, `Count`, `AffectedPaths` (unique, sorted file paths), `HasFilePaths`, `AlertUrl`, and `FindingDescription`.

With `-IncludeDismissedStillDetected` (or `-d` in bash), dismissed alerts whose most recent instance on the branch is not `fixed` are appended as separate groups with `Kind: "dismissed-still-detected"` and `DismissedReason`. A dismissal does not resolve an alert; present these as alerts to reopen and fix.

### Single Alert Detail and Recent Analyses

Single-record and analysis-metadata queries do not conflict with the alert-listing restriction:

```bash
gh api repos/{owner}/{repo}/code-scanning/alerts/{alert_number}

gh api repos/{owner}/{repo}/code-scanning/analyses \
  -f tool_name=CodeQL \
  -f ref=refs/heads/main \
  -f per_page=10
```

### Resolution Policy

Resolve alerts in code or configuration. Never dismiss an alert, and never suggest dismissing one, including for false positives or test code. When a finding cannot be fixed yet, a maintainer can add a reviewed, expiring tracked exception while the alert stays open.

## Backlog Issue Creation

Search for an existing issue using the title and an embedded automation marker (`<!-- automation:security-scan:{tool}:{rule_id} -->`) before creating a new issue so repeated scans deduplicate cleanly.

## Troubleshooting

| Symptom                            | Likely cause                    | Fix                                                                |
|------------------------------------|---------------------------------|--------------------------------------------------------------------|
| `gh CLI not found`                 | `gh` CLI not on `PATH`          | Install from <https://cli.github.com> and reopen terminal          |
| `gh CLI is not authenticated`      | `gh` auth not completed         | Run `gh auth login` with `security_events` scope                   |
| `HTTP 403 Resource not accessible` | Missing `security_events` scope | Run `gh auth refresh -s security_events` or configure `GH_TOKEN`   |
| Empty results `[]`                 | Wrong `ref` format or no alerts | Omit `-f ref=` or use `refs/heads/<branch>`                        |
| `bash: jq: command not found`      | `jq` not installed              | Install `jq` via package manager or <https://jqlang.github.io/jq/> |
