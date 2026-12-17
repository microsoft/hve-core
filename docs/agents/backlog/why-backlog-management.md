# Why Backlog Management Works

Backlog work often stalls when exploration, classification, iteration planning, and external mutations all happen inside one undifferentiated chat session. The `/backlog` skill separates those activities into focused workflows so each stage carries a single responsibility and writes durable handoff files.

## Separating Cognitive Modes

Discovering work, classifying it, organizing an iteration, and applying tracker updates require different mental models. Discovery is exploratory and divergent. Triage is analytical and convergent. Sprint planning balances capacity and dependencies. Execution is mechanical and deterministic.

Combining all of those steps in one pass causes inconsistent field assignments, missed duplicates, and sprints that drift from team priorities. Running one focused workflow per session keeps decisions visible in Markdown handoff files rather than hidden in chat history.

## Read-Only Planning Versus Mutating Execution

The `/backlog` skill divides modes along one boundary: whether they change your tracker.

`mode=plan` and `mode=decompose` are strictly read-only, so you can explore, re-query, and revise plans without facing confirmation prompts on every read. Risk and approval gates concentrate in `mode=execute` (and confirmed writeback paths for `mode=groom` and `mode=jira`), where destination binding, dry-run previews, human-review checks, and content sanitization run before any external API call.

Gating every read the same way as a write trains reviewers to approve prompts without reading them. Concentrating approvals at the mutation boundary keeps review meaningful.

## One Skill Across Supported Trackers

Earlier per-platform workflows duplicated discovery, triage, and planning logic across Azure DevOps, GitHub, and Jira, differing mainly in field names and API calls. Maintaining separate commands led to drift whenever a classification rule changed on one platform and forced teams switching trackers to relearn familiar steps.

Runtime platform resolution keeps one shared workflow definition in `/backlog` while pushing tracker-specific bindings into platform reference files. Genuine capability differences, such as GitHub's missing native effort field or milestone start date, are surfaced explicitly rather than hidden behind silent approximations.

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

Platform capabilities vary across trackers, and `/backlog` uses what each tracker supports rather than flattening them to a lowest common denominator.

| Capability      | Azure DevOps                          | GitHub                      | Jira                              |
|-----------------|---------------------------------------|-----------------------------|-----------------------------------|
| Hierarchy depth | Multi-level hierarchy with type rules | Issues plus sub-issues      | Epic, story, sub-task             |
| Categorization  | Hierarchical Area Paths               | Flat label namespace        | Components plus labels            |
| Effort tracking | Story Points and Effort per type      | None native                 | Story Points (instance-specific)  |
| Query language  | WIQL                                  | Search qualifiers           | JQL                               |
| Content format  | Markdown or HTML, host-dependent      | Markdown                    | Markdown or ADF                   |
| Workflow states | Process-template states               | Open and closed plus reason | Configurable workflow transitions |

## Progressive Adoption

Teams can adopt the pipeline incrementally:

1. Start with `/backlog mode=plan discover` to survey your backlog read-only.
2. Add `/backlog mode=plan triage` when you want consistent field classification and duplicate checks.
3. Introduce `/backlog mode=plan sprint` when iteration capacity and hierarchy coverage matter.
4. Adopt `/backlog mode=execute` once your team trusts the handoff files produced by earlier stages.

Each workflow delivers value on its own without requiring the entire pipeline up front.

## Next Steps

* [Discovery](discovery): Start with a read-only survey.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.
* [Backlog skill reference](../../reference/skills/backlog): Complete skill reference and guardrails.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
