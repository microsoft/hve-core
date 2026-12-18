# Execution Workflow

The Execution workflow applies reviewed backlog operations to your tracker or creates a single work item through guided field collection. Every external tracker mutation runs through `/backlog mode=execute` (or `/hve-core:backlog mode=execute` in VS Code) with mandatory destination confirmation, dry-run preview, human-review checks, and content sanitization.

Invoke `/backlog mode=execute run` for a reviewed handoff, or `/backlog mode=execute add` for a single item. See the [Backlog skill reference](../../reference/skills/backlog) for full mode options.

## When to Use

* A handoff file has been reviewed and is ready to apply
* You need to file a single item quickly with validated fields
* An interrupted execution needs to resume without duplicating completed items

## Safety Protocols

Every operation in `mode=execute` is externally visible, so these safeguards run on every path.

### Confirmed single destination

Execution verifies one platform and one target (`project` for Azure DevOps, `owner/repo` for GitHub, or Jira project key) before any write and never spans multiple trackers in one run. When the platform was inferred from a readiness probe, explicit user confirmation of the platform and destination is required before the first write regardless of autonomy tier.

### Single-tracker isolated execution

Mutations are delegated to a `general-purpose` subagent scoped to the single confirmed tracker. The subagent loads only that platform's execution references, validates destination binding (`System.TeamProject`, `owner/repo` with `gh` identity, or `fields.project.key`), and enforces platform-specific guardrails including freshness checks and comment-before-closure.

It appends live checkpoints to `handoff-logs.md` and stops instead of substituting another tracker or unapproved shell command if a write surface is unavailable.

### Autonomy gating

Autonomy tiers control which operations proceed without per-operation confirmation after destination binding and dry-run approval.

| Tier                | Field and label updates | Iteration assignment | Create | Transition and close |
|---------------------|-------------------------|----------------------|--------|----------------------|
| `full`              | Auto                    | Auto                 | Auto   | Auto                 |
| `partial` (default) | Auto                    | Gate                 | Gate   | Gate                 |
| `manual`            | Gate                    | Gate                 | Gate   | Gate                 |

Autonomy controls per-operation gates only. It never waives Inferred-Platform Confirmation, destination binding, upstream human-review checkbox verification, Content Sanitization Guards, or Human Review Triggers.

### Dry-run preview and confirmation

Before any live write runs, execution renders the exact sanitized payloads and operation order to `handoff-dryrun.md` (or a preview) and obtains explicit user confirmation. Simulated keys generated during dry-run preview never enter the live `{{TEMP-N}}` mapping.

### Upstream human review

A handoff produced by a planning workflow carries human-review checkboxes (`- [ ] ...`). Execution inspects the handoff before processing and halts on any unchecked checkbox, naming the blocking artifact and item. The skill never marks a human-review checkbox complete under any autonomy tier.

### Content sanitization

Every tracker-bound title, description, comment, and field value passes through the Content Sanitization Guards before confirmation prompts and API calls:

1. Local-Only Path Guard strips `.copilot-tracking/` paths and local planning filenames while keeping safe, useful committed repository paths.
2. Planning Reference ID Guard removes internal planning IDs (`WI001`, `IS002`, `JI003`, `WI-SEC-001`, `WI-RAI-001`, `WI-SSSC-001`, or any `<PREFIX>-<DOMAIN>-<NNN>` token) unless you explicitly ask to keep them.
3. Template ID Guard resolves `{{TEMP-N}}` and namespaced `{{<DOMAIN>-TEMP-N}}` placeholders from live `handoff-logs.md` mappings or replaces them with descriptive text, stopping to ask if a placeholder cannot be resolved safely.
4. Content Policy Public Output Guard applies neutral wording when public text touches content-policy or terms-of-service concerns, keeping classifications and raw snippets in local planning files only.
5. Inbound Markup Neutralization Guard neutralizes ingested issue or PR references, closing keywords, `@user` and `@team` mentions, and remote image embeds so rendered tracker markdown cannot auto-close items, create cross-references, notify bystanders, or leak reader activity.
6. Secret and Credential Guard checks outbound payloads for credential headers, credential keys, private-key delimiters, credentialed URIs, signed URLs, and adjacent high-entropy values, stopping and naming only the location and apparent secret type rather than silently redacting or echoing the value.

Under `partial` and `manual` autonomy, guard-modified outbound content is presented for your confirmation before sending.

### Resumable state

Execution appends each live operation's reference ID, action, surface, and returned key to `handoff-logs.md` before starting the next. On resume, completed operations are skipped and live `{{TEMP-N}}` mappings are rebuilt strictly from successful live Create entries in `handoff-logs.md`. Execution stops on missing keys or unresolvable placeholders.

## Operation Sequence

Operations run in dependency order rather than file order: parents before children, creates before updates, links, comments, and transitions or closes. If one operation fails, its error is logged while valid remaining operations are evaluated without stranding unrelated work.

## Platform Differences

| Aspect              | Azure DevOps                               | GitHub                       | Jira                               |
|---------------------|--------------------------------------------|------------------------------|------------------------------------|
| Item types          | User-confirmed and recorded as unvalidated | Repository issue types       | Discovered per project             |
| Body format         | Markdown or HTML, detected from host       | Markdown                     | Markdown or ADF                    |
| Hierarchy mechanism | Parent-child work item links               | Issue references, sub-issues | Issue links, epic link             |
| State change        | State field transition                     | Open and closed, plus reason | Workflow transition, name resolved |

> [!NOTE]
> Item types are discovered on GitHub and Jira because available types vary by organization and project. On Azure DevOps, no tool in the granted surface lists a project's process types, so the workflow confirms intended types with you and records them as unvalidated. Jira transitions are resolved by name against the project's workflow before use because transition IDs differ per workflow scheme.

## Output Artifacts

Execution consumes the reviewed handoff in place and writes its live per-operation record beside that handoff.

```text
<handoff-directory>/     # the discovery, PRD, or triage folder holding the reviewed handoff
├── handoff.md           # or triage-plan.md, the reviewed contract updated as operations complete
├── handoff-logs.md      # Live per-operation record, verified destination binding, and resume authority
└── handoff-dryrun.md    # Written only by a dry run and never read by a live run
```

When a handoff has no folder of its own, execution uses `<tracking-root>/execution/<YYYY-MM-DD>/`.

Each file owns one concern: `handoff.md` holds the approved operation set and human review, `handoff-logs.md` is the live resume authority holding destination binding and returned keys, and `handoff-dryrun.md` holds simulated output that never influences live runs.

## Next Steps

* [Discovery](discovery): Start a new read-only backlog survey.
* [Using Workflows Together](using-together): End-to-end pipeline walkthrough.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
