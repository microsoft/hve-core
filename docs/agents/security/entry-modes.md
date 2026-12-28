# Entry Modes

`/security mode=planning` supports `from-prd` and `capture` entry modes to control how Phase 1 scoping starts. The workflow selects the entry mode from your opening prompt and any attached artifacts, initializing `state.json` accordingly before beginning analysis.

## From-PRD Mode

`from-prd` seeds Phase 1 from PRD or BRD artifacts already present in the workspace under `.copilot-tracking/prd-sessions/` or `.copilot-tracking/brd-sessions/`.

### How From-PRD Works

1. The workflow scans `.copilot-tracking/prd-sessions/` and `.copilot-tracking/brd-sessions/` for planning artifacts, plus secondary filename matches (`prd-*.md`, `*-prd.md`, `brd-*.md`, `*-brd.md`, and `product-definition*.md`).
2. Discovered candidates are presented with ✅ and ❌ markers for confirmation. If neither scan finds an artifact, the workflow offers `capture` mode or asks for a file path instead of guessing.
3. Project scope, technology stack, deployment targets, data classification levels, compliance requirements, and stakeholder roles are extracted from confirmed documents. AI and ML component detection runs later in Phase 1.
4. `state.json` initializes with `entryMode: "from-prd"` and records confirmed sources in `referencesProcessed`.
5. Phase 1 begins with pre-filled checklist items and 3 to 5 clarifying questions targeting remaining gaps.

### Starting From-PRD Mode

Invoke `/security mode=planning` (or `/hve-core:security mode=planning` in VS Code) and name your PRD or BRD:

```text
/security mode=planning
Start security planning in from-prd mode using our PRD for the contoso-api project.
```

### When to Choose From-PRD Mode

| Situation                                                           | Fit |
|---------------------------------------------------------------------|-----|
| PRD or BRD artifacts exist under `prd-sessions/` or `brd-sessions/` | ✅  |
| Product requirements are well-documented                            | ✅  |
| Early-stage project without formal docs                             | ❌  |
| Quick exploration of the workflow                                   | ❌  |

## Capture Mode

`capture` starts with a blank Phase 1 interview when no formal requirements documents exist or when you want to build scope directly through conversation.

### How Capture Works

1. The workflow creates `.copilot-tracking/security-plans/{project-slug}/`.
2. `state.json` initializes with `entryMode: "capture"` and an empty `referencesProcessed` list.
3. Phase 1 walks through structured scoping questions, asking 3 to 5 questions per turn.
4. Scope accumulates across turns until you confirm Phase 1 is complete.

### Starting Capture Mode

Invoke `/security mode=planning` and describe the system, pasting any prior threat notes into the opening prompt so answered topics are skipped:

```text
/security mode=planning
Start a capture-mode security plan for our payments service. Here are our current threat notes: ...
```

### When to Choose Capture Mode

| Situation                                        | Fit |
|--------------------------------------------------|-----|
| No PRD or BRD artifacts available                | ✅  |
| Team wants to explore the workflow interactively | ✅  |
| Existing informal notes to incorporate           | ✅  |
| Well-documented project with formal artifacts    | ❌  |

## Comparing Entry Modes

Both entry modes produce the same Phase 1 outputs and converge at Phase 2.

| Aspect               | `from-prd`                           | `capture`                   |
|----------------------|--------------------------------------|-----------------------------|
| Initial context      | Extracted from PRD or BRD            | Gathered through interview  |
| Question count       | Fewer (gaps only)                    | More (full scope interview) |
| Time to Phase 2      | Faster                               | Slower, more conversational |
| State initialization | `entryMode: "from-prd"`              | `entryMode: "capture"`      |
| Best for             | Projects with existing documentation | Projects in early stages    |

## Switching Between Modes

Entry mode is recorded once during Phase 1 initialization and does not change mid-plan. To switch modes, start a fresh session with `/security mode=planning`, specify the other mode, and use a new project slug (or remove the previous state directory first).

> [!NOTE]
> Entry mode affects only how Phase 1 gathers scope. Phases 2 through 6 run identically afterward.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
