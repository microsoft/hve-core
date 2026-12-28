# Entry Modes

`/supply-chain mode=planning` supports `capture`, `from-prd`, `from-brd`, and `from-security-plan` entry modes to control how Phase 1 scoping begins. The workflow resolves the entry mode from your opening prompt and any supplied artifacts, initializing `state.json` before starting the supply chain assessment.

## Capture Mode

`capture` starts with a blank Phase 1 interview when no formal requirements or security plan exist or when you want to gather scope interactively.

### How Capture Works

1. The workflow creates `.copilot-tracking/sssc-plans/{project-slug}/`.
2. `state.json` initializes with `entryMode: "capture"` and empty `referencesProcessed`.
3. Phase 1 asks 3 to 5 questions per turn covering technology stack, package managers, CI platform, release strategy, and compliance targets.
4. Scope accumulates across turns until you confirm Phase 1 is complete.

### Starting Capture Mode

Invoke `/supply-chain mode=planning` (or `/hve-core:supply-chain mode=planning` in VS Code) and describe the repository along with any existing workflow inventory or compliance notes:

```text
/supply-chain mode=planning
Start a capture-mode SSSC plan for our payments-cli repository built with Python and GitHub Actions.
```

### When to Choose Capture Mode

| Situation                                        | Fit |
|--------------------------------------------------|-----|
| No PRD, BRD, or security plan available          | ✅  |
| Team wants to explore the workflow interactively | ✅  |
| Existing informal notes to incorporate           | ✅  |
| Well-documented project with formal artifacts    | ❌  |

## From-PRD Mode

`from-prd` seeds Phase 1 from PRD artifacts present under `.copilot-tracking/prd-sessions/`.

### How From-PRD Works

1. The workflow scans `.copilot-tracking/prd-sessions/` for PRD session artifacts.
2. Discovered candidates are presented with ✅ and ❌ markers for confirmation.
3. Technology stack, package managers, CI platform, release strategy, and compliance targets are extracted from confirmed documents.
4. `state.json` initializes with `entryMode: "from-prd"` and records confirmed paths in `referencesProcessed`.
5. Phase 1 starts with pre-filled checklist items and 3 to 5 clarifying questions targeting remaining gaps.

### Starting From-PRD Mode

Invoke `/supply-chain mode=planning` and name your PRD. When no PRD artifact is found, the workflow switches to `capture` mode and explains the fallback.

```text
/supply-chain mode=planning
Start SSSC planning in from-prd mode using our PRD for contoso-api.
```

### When to Choose From-PRD Mode

| Situation                                 | Fit |
|-------------------------------------------|-----|
| PRD artifacts exist under `prd-sessions/` | ✅  |
| Product requirements are well-documented  | ✅  |
| Early-stage project without formal docs   | ❌  |
| Completed security plan available         | ❌  |

## From-BRD Mode

`from-brd` seeds Phase 1 from BRD artifacts present under `.copilot-tracking/brd-sessions/`.

### How From-BRD Works

1. The workflow scans `.copilot-tracking/brd-sessions/` for BRD session artifacts.
2. Discovered candidates are presented with ✅ and ❌ markers for confirmation.
3. Business capabilities and regulatory commitments map into initial technology stack and compliance targets.
4. `state.json` initializes with `entryMode: "from-brd"` and records confirmed paths in `referencesProcessed`.
5. Phase 1 begins with pre-filled items and 3 to 5 gap-filling questions.

### Starting From-BRD Mode

Invoke `/supply-chain mode=planning` and name your BRD. When no BRD artifact is found, the workflow switches to `capture` mode and explains the fallback.

### When to Choose From-BRD Mode

| Situation                                      | Fit |
|------------------------------------------------|-----|
| BRD artifacts exist in `.copilot-tracking/`    | ✅  |
| Business requirements are well-documented      | ✅  |
| Early-stage project without formal docs        | ❌  |
| PRD is more detailed than BRD for this project | ❌  |

## From-Security-Plan Mode

`from-security-plan` seeds Phase 1 from an existing Security Planner `state.json` under `.copilot-tracking/security-plans/{project-slug}/`.

### How From-Security-Plan Works

1. The workflow reads the Security Planner's `state.json` (read-only).
2. Technology stack, deployment model, and data classification inherit directly into SSSC scope.
3. `state.json` initializes with `entryMode: "from-security-plan"` and sets `securityPlannerLink` to the source file path.
4. Phase 1 starts with inherited fields pre-filled and asks 3 to 5 targeted supply-chain questions covering package managers, CI platform, and release strategy.

### Starting From-Security-Plan Mode

Invoke `/supply-chain mode=planning` asking to extend your completed security plan. When several security plans exist, the workflow asks which one to extend, and falls back to `capture` if none exist.

```text
/supply-chain mode=planning
Extend our completed security plan for contoso-api using from-security-plan mode.
```

### When to Choose From-Security-Plan Mode

| Situation                                          | Fit |
|----------------------------------------------------|-----|
| Completed Security Planner state file exists       | ✅  |
| Want to extend security analysis with supply chain | ✅  |
| No prior security plan                             | ❌  |
| Security plan is outdated or incomplete            | ❌  |

## Comparing Entry Modes

All entry modes converge on identical Phase 1 outputs before entering Phase 2.

| Aspect               | `capture`                   | `from-prd`                 | `from-brd`                  | `from-security-plan`                  |
|----------------------|-----------------------------|----------------------------|-----------------------------|---------------------------------------|
| Initial context      | Gathered through interview  | Extracted from PRD         | Extracted from BRD          | Inherited from security plan          |
| Question count       | More (full scope interview) | Fewer (gaps only)          | Fewer (gaps only)           | Fewest (supply-chain gaps only)       |
| Time to Phase 2      | Slower, more conversational | Faster                     | Faster                      | Fastest                               |
| State initialization | `entryMode: "capture"`      | `entryMode: "from-prd"`    | `entryMode: "from-brd"`     | `entryMode: "from-security-plan"`     |
| Best for             | Projects in early stages    | Projects with product docs | Projects with business docs | Projects with completed security plan |

## Switching Between Modes

Entry mode is recorded once during Phase 1 initialization and does not change mid-plan. To switch modes, start a fresh `/supply-chain mode=planning` session using a different project slug (or remove the previous state directory first).

> [!NOTE]
> Entry mode affects only Phase 1 discovery. Phases 2 through 6 run identically across every mode.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
