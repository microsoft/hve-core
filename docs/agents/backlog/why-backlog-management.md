# Why Backlog Management Works

Discovery finds items. Triage checks for duplicates. Sprint planning accounts for capacity and dependencies. Review the handoff before execution updates your tracker.

## Separating Cognitive Modes

Combining discovery, triage, sprint planning, and execution in one chat session leads to inconsistent field assignments, missed duplicates, and sprints that drift from team priorities. Running one focused `/backlog` workflow per session keeps decisions visible in Markdown handoff files rather than hidden in chat history.

## Read-Only Planning Versus Mutating Execution

The `/backlog` skill divides modes along one boundary: whether they change your tracker.

Planning reads the tracker. `mode=plan` and `mode=decompose` never mutate external items, so you can explore, re-query, and revise plans without confirmation prompts on every read. Risk and approval gates concentrate in `mode=execute` (and confirmed writeback paths for `mode=groom` and `mode=jira`), where destination binding, dry-run previews, human-review checks, and content sanitization run before any external API call.

Concentrating approvals at the mutation boundary keeps review focused on actual writes.

## One Skill Across Supported Trackers

`/backlog` loads field names and operations for your platform from platform reference files while keeping one shared workflow across Azure DevOps, GitHub, and Jira. Genuine capability differences, such as GitHub's missing native effort field or milestone start date, are surfaced explicitly rather than hidden behind silent approximations.

## How Each Workflow Contributes

| Workflow        | What it contributes                                                                                               |
|-----------------|-------------------------------------------------------------------------------------------------------------------|
| Discovery       | Narrows the backlog into a structured inventory so triage starts from organized records rather than raw queries   |
| Triage          | Applies one classification model in a single pass, making batch duplicate detection consistent across items       |
| Sprint Planning | Maps already-classified work into an iteration with capacity checks and hierarchy coverage analysis               |
| Task Planning   | Hydrates full comment history and parent-child context so historical decisions stay visible during implementation |
| Execution       | Processes reviewed checkboxes in dependency order inside an isolated single-tracker subagent with resumable logs  |

## Quality Comparison

| Aspect               | Manual Process                              | Managed Pipeline                                    |
|----------------------|---------------------------------------------|-----------------------------------------------------|
| Field consistency    | Varies by who triages and when              | Same classification model applied in every pass     |
| Duplicate detection  | Relies on memory and search skills          | Systematic comparison across similarity dimensions  |
| Iteration assignment | Often deferred or forgotten                 | Structured recommendations with capacity checks     |
| Hierarchy coverage   | Orphaned items go unnoticed                 | Coverage matrix flags gaps at every level           |
| Audit trail          | Item history only                           | Planning files, handoff logs, and dry-run previews  |
| Recovery from errors | Undo individual changes manually            | Re-run execution because live checkpoints are saved |
| Time per item        | Decreases with fatigue during long sessions | Consistent because each workflow stays bounded      |
| Cross-tracker moves  | Relearn the process per platform            | Same `/backlog` workflow with platform bindings     |

## Platform Capabilities

`/backlog` loads field names and operations for your platform rather than flattening trackers to a lowest common denominator.

| Capability      | Azure DevOps                          | GitHub                      | Jira                              |
|-----------------|---------------------------------------|-----------------------------|-----------------------------------|
| Hierarchy depth | Multi-level hierarchy with type rules | Issues plus sub-issues      | Epic, story, sub-task             |
| Categorization  | Hierarchical Area Paths               | Flat label namespace        | Components plus labels            |
| Effort tracking | Story Points and Effort per type      | None native                 | Story Points (instance-specific)  |
| Query language  | WIQL                                  | Search qualifiers           | JQL                               |
| Content format  | Markdown or HTML, host-dependent      | Markdown                    | Markdown or ADF                   |
| Workflow states | Process-template states               | Open and closed plus reason | Configurable workflow transitions |

## Progressive Adoption

1. Start with `/backlog mode=plan discover` to survey your backlog read-only.
2. Add `/backlog mode=plan triage` when you want consistent field classification and duplicate checks.
3. Introduce `/backlog mode=plan sprint` when iteration capacity and hierarchy coverage matter.
4. Adopt `/backlog mode=execute` once your team trusts the handoff files produced by earlier stages.

## Next Steps

* [Discovery](discovery): Start with a read-only survey.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.
* [Backlog skill reference](../../reference/skills/backlog): Complete skill reference and guardrails.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
