# Backlog Management

Backlog management runs through the consolidated `/backlog` skill across Azure DevOps, GitHub, and Jira. In VS Code with a plugin installed, invoke it as `/hve-core:backlog` or `/hve-delivery:backlog`. You can pass `platform=ado`, `platform=github`, or `platform=jira` when you already know the tracker, or let the skill resolve the platform from your workspace context while keeping the same preview, confirmation, and sanitization rules for tracker writes.

> Each backlog workflow handles a bounded scope, limiting the decisions made in any single step and separating read-only exploration from external mutations.

## Mode Split

The `/backlog` skill separates read-only planning from operations that change a tracker. See the [Backlog skill reference](../../reference/skills/backlog) for full flags and reference files.

| Mode        | Mutates a tracker         | Covers                                                                                                  |
|-------------|---------------------------|---------------------------------------------------------------------------------------------------------|
| `plan`      | No                        | `discover`, `triage`, `sprint`, `my-work`, `task-plan`, and `resume`                                    |
| `decompose` | No                        | Turn a PRD into a validated work-item hierarchy across Azure DevOps, GitHub, or Jira                    |
| `groom`     | Advisory, gated writeback | GitHub issue grooming, staleness checks, backlog health, and bounded writeback after review             |
| `jira`      | Read-only or gated writes | Direct Jira CLI (`search`, `get`, `fields`, `comments`, and confirmed writes)                           |
| `execute`   | Yes                       | Single-item creation (`add`) and applying a reviewed handoff file (`run`) via a single-tracker subagent |

Read-only modes write planning files under `.copilot-tracking/` without modifying your tracker. Every create, update, transition, link, close, and comment runs through `execute` (or confirmed writeback for `groom` and `jira`). Earlier releases exposed these flows under separate commands (`/backlog-plan`, `/backlog-execute`, `/ado-backlog`, `/github-backlog`) and picker agents (`Backlog Manager`, `Functional Planner`), all of which now live under `/backlog`.

```mermaid
graph TD
    accTitle: Backlog skill mode dispatch
    accDescr: The backlog skill routes read-only discovery, triage, sprint planning, task planning, resume, and PRD decomposition separately from mutating execution and bounded writeback.
    A["/backlog"] --> P["mode=plan"]
    A --> DC["mode=decompose"]
    A --> GR["mode=groom"]
    A --> E["mode=execute"]
    P --> D["Discovery"]
    P --> T["Triage"]
    P --> S["Sprint Planning"]
    P --> M["My Work"]
    P --> K["Task Planning"]
    P --> R["Resume"]
    E --> AD["Add Item"]
    E --> RU["Run Handoff"]
```

## How the Platform Is Resolved

When you omit `platform=...`, `/backlog` resolves the tracker in precedence order before any platform call: explicit platform mention, active tracking root under `.copilot-tracking/`, item-key shape (`PROJ-123` for Jira, `#NNN` for GitHub, bare numeric `System.Id` for Azure DevOps), and a non-interactive readiness probe when one platform is reachable. When signals remain ambiguous, the skill asks rather than guessing.

| Platform     | Resolution signal                                                     | Access mechanism                                    |
|--------------|-----------------------------------------------------------------------|-----------------------------------------------------|
| Azure DevOps | Explicit mention, `.copilot-tracking/workitems/`, bare numeric ID     | Azure DevOps MCP server                             |
| GitHub       | Explicit mention, `.copilot-tracking/github-issues/`, `#NNN` item key | GitHub MCP server, or authenticated `gh` CLI        |
| Jira         | Explicit mention, `.copilot-tracking/jira-issues/`, `PROJ-123` key    | Bundled Python Jira CLI (`JIRA_BASE_URL` and token) |

Read-only planning may proceed on a readiness probe, while any mutating operation requires explicit Inferred-Platform Confirmation of both the platform and the destination (`project`, `owner/repo`, or Jira project key) before the first write. See [MCP Configuration](../../getting-started/mcp-configuration) for server setup.

Some hosts withhold GitHub MCP tools when the `gh` CLI is installed. In that case, GitHub workflows fall back to constrained `gh` commands using your existing `gh auth login` session, while every write still runs inside the single-tracker isolated execution subagent.

> [!NOTE]
> GitLab is handled as a delivery surface rather than a backlog tracker. Use `/git-workflow mode=gitlab` for GitLab merge requests, notes, pipelines, and job logs.

## The Workflows

### Discovery workflow

Finds and categorizes work from a user request, a set of documents, or a search. Discovery paths cover user-centric queries (work assigned to you), artifact-driven mapping (documents, branches, and commits mapped to existing items), and search-based queries. Discovery produces analysis files that feed triage.

See the [Discovery workflow guide](discovery).

### Triage workflow

Classifies existing items and recommends field, label, priority, and status changes. Duplicate detection compares items across multiple similarity dimensions (`Match`, `Similar`, `Distinct`, `Uncertain`) before noise accumulates.

See the [Triage workflow guide](triage).

### Sprint Planning workflow

Organizes items into the platform's iteration container with coverage analysis, capacity tracking, and gap detection. A hierarchy coverage matrix analyzes decomposition completeness across levels.

See the [Sprint Planning workflow guide](sprint-planning).

### My Work and Task Planning workflow

Retrieves the work assigned to you, then enriches it into an implementation-ready handoff with an ordered recommendation and reasoning. Retrieval and enrichment run as sequential stages of one flow.

See the [Task Planning workflow guide](task-planning).

### Execution workflow

Consumes a reviewed handoff file and applies planned operations in dependency order inside an isolated subagent scoped to a single confirmed tracker. Dry-run previews, human-review checkbox verification, content sanitization guards, and live per-operation checkpoints protect every external write.

See the [Execution workflow guide](execution).

### Single Item and Resume workflows

Single-item creation (`/backlog mode=execute` with `add`) collects fields without running a full planning pipeline, discovering available types from your tracker rather than assuming fixed names. Resume (`/backlog mode=plan` with `resume`) rebuilds context from durable planning files and continues an interrupted run without duplicating completed writes.

## Platform Differences

The workflow steps stay consistent across trackers while field bindings and platform capabilities reflect each tracker's native model.

### Container and field bindings

| Concept             | Azure DevOps                   | GitHub                             | Jira                                      |
|---------------------|--------------------------------|------------------------------------|-------------------------------------------|
| Iteration container | Iteration Path                 | Milestone                          | Sprint                                    |
| Categorization      | Area Path, Tags                | Labels                             | Components, Labels                        |
| Effort              | Story Points                   | *No native field*                  | Story Points (instance-specific field ID) |
| Priority            | Priority, Severity (bugs)      | Label convention                   | Priority                                  |
| Tracking root       | `.copilot-tracking/workitems/` | `.copilot-tracking/github-issues/` | `.copilot-tracking/jira-issues/`          |

### Capability gaps worth knowing

* GitHub has no native effort field. Capacity analysis reports item counts unless you supply a size-label convention.
* GitHub milestones have no start date. The sprint window is derived and its basis is written into the planning file.
* Jira story points, sprint, and burndown fields use instance-assigned custom field IDs confirmed through field discovery rather than assumed.
* Azure DevOps content format varies by host. Azure DevOps Services uses Markdown, while Azure DevOps Server uses HTML, detected from the organization URL.

### Git and pipeline delivery workflows

Pull requests, merge requests, and pipeline inspection belong to `/git-workflow` rather than `/backlog`. See the [Git Workflow reference](../../reference/skills/git-workflow) for all modes:

* `/git-workflow mode=pr-ado` prepares or creates an Azure Repos pull request with local preparation, push consent, and work-item and reviewer discovery. See [Pull Request Creation](../ado-backlog/pr-creation).
* `/git-workflow mode=build-ado` inspects Azure Pipelines build status, logs, and changes strictly read-only. See [Build Monitoring](../ado-backlog/build-monitoring).
* `/git-workflow mode=pr-github` and `/git-workflow mode=gitlab` handle GitHub pull requests and GitLab merge requests and pipelines.

## Autonomy Levels

Autonomy tiers control which operations proceed automatically and which pause for approval during `mode=execute`. Read-only planning modes never mutate a tracker.

| Tier                | Field and label updates | Iteration assignment | Create | Transition and close |
|---------------------|-------------------------|----------------------|--------|----------------------|
| `full`              | Auto                    | Auto                 | Auto   | Auto                 |
| `partial` (default) | Auto                    | Gate                 | Gate   | Gate                 |
| `manual`            | Gate                    | Gate                 | Gate   | Gate                 |

`partial` is the default: validated low-risk non-state field updates proceed while creates, transitions, closes, links, comments, and ambiguous duplicates wait for confirmation. Autonomy controls per-operation gates only. It never waives Inferred-Platform Confirmation, destination binding, upstream human-review checkbox checks, Content Sanitization Guards, or Human Review Triggers.

## When to Use

| Use `/backlog` when...                          | Manage manually when...                  |
|-------------------------------------------------|------------------------------------------|
| Managing more than 20 open items                | Working with fewer than 10 items         |
| Multiple contributors need consistent triage    | Single contributor with full context     |
| Sprint planning requires iteration organization | No iteration-based planning process      |
| PRD-to-work-item decomposition is needed        | Requirements are already decomposed      |
| Field consistency matters for reporting         | Ad-hoc classification suits the workflow |

## Quick Start

1. Configure the MCP server or credentials for your tracker. See [MCP Configuration](../../getting-started/mcp-configuration).
2. Run `/backlog mode=plan my-work` to retrieve your assigned work.
3. Review the planning output, then run `/backlog mode=plan task-plan` to enrich it into a handoff.
4. Run `/backlog mode=execute run` against the reviewed handoff when you are ready to preview and apply changes.

> [!IMPORTANT]
> Clear context between workflows with `/clear`. Each workflow operates independently, and mixing contexts degrades classification accuracy.

## Next Steps

* [Discovery](discovery): Find and categorize work from requests, documents, or search.
* [Triage](triage): Classify fields and detect duplicates.
* [Sprint Planning](sprint-planning): Organize work into the platform's iteration container.
* [Task Planning](task-planning): Retrieve assigned work and enrich it into a handoff.
* [Execution](execution): Apply planned operations from a reviewed handoff file.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.
* [Why Backlog Management Works](why-backlog-management): Design rationale and quality comparison.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
