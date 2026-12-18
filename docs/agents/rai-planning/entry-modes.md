# Entry Modes

`/responsible-ai mode=planning` supports `capture`, `from-prd`, and `from-security-plan` entry modes to control how Phase 1 AI system scoping starts. In VS Code with a plugin installed, invoke `/hve-core:responsible-ai mode=planning` or `/hve-trust-and-safety:responsible-ai mode=planning`.

## Capture Mode

Use `capture` when starting a Responsible AI plan from scratch without prior requirements or security-plan artifacts.

### How Capture Works

1. Provide a project slug or let the workflow derive one from your project name.
2. Attached-material pointers and output preferences are resolved.
3. The workflow creates `.copilot-tracking/rai-plans/{project-slug}/`, initializes `state.json` with `entryMode: "capture"` and `currentPhase: 1`, and runs Phase 1 preflight.
4. Phase 1 asks up to 7 focused questions per turn covering AI system purpose, technology stack, model types, stakeholder roles, data inputs and outputs, deployment model, and intended use context.
5. Answer conversationally (using "skip" or "n/a" where items do not apply) until Phase 1 finishes.

```text
/responsible-ai mode=planning
Start a capture-mode Responsible AI plan for our support-triage assistant built on Azure OpenAI.
```

### When to Choose Capture Mode

| Signal                                                 | Recommendation |
|--------------------------------------------------------|----------------|
| No PRD, BRD, or security plan exists                   | Use `capture`  |
| Exploring whether an AI system needs RAI planning      | Use `capture`  |
| Standalone AI project without broader security context | Use `capture`  |
| Rapid prototyping with an evolving scope               | Use `capture`  |

## From-PRD Mode

Use `from-prd` when PRD or BRD artifacts already exist under `.copilot-tracking/`. Extracting system scope, stakeholders, and technology stack narrows Phase 1 to confirmation and gap filling.

### How From-PRD Works

1. The workflow resolves the PRD pointer and output preferences, listing candidates from `.copilot-tracking/prd-sessions/` and `.copilot-tracking/brd-sessions/` for confirmation when you do not name a file.
2. `.copilot-tracking/rai-plans/{project-slug}/` and `state.json` initialize with `entryMode: "from-prd"` and `currentPhase: 1`, followed by Phase 1 preflight.
3. Preflight reads the confirmed PRD and extracts system scope, stack, model types, deployment model, and stakeholders.
4. Phase 1 presents pre-populated fields and asks targeted questions for remaining gaps.

```text
/responsible-ai mode=planning
Start RAI planning in from-prd mode using our PRD for support-triage.
```

When no requirements artifact is found, the workflow offers to switch to `capture` mode.

### When to Choose From-PRD Mode

| Signal                                                            | Recommendation                       |
|-------------------------------------------------------------------|--------------------------------------|
| PRD or BRD artifacts exist in `.copilot-tracking/`                | Use `from-prd`                       |
| Product requirements are documented without a prior security plan | Use `from-prd`                       |
| Multiple stakeholders already agreed on product definition        | Use `from-prd` to reuse that context |

## From-Security-Plan Mode

Use `from-security-plan` after completing `/security mode=planning`. This is the preferred entry mode for AI systems because it inherits detected AI components, continues threat ID numbering, and starts with verified security context.

### How From-Security-Plan Works

1. The workflow validates your security-plan pointer or lists discovered `state.json` files under `.copilot-tracking/security-plans/` so you can pick one.
2. `.copilot-tracking/rai-plans/{project-slug}/` and `state.json` initialize with `entryMode: "from-security-plan"` and `currentPhase: 1`, followed by Phase 1 preflight.
3. Preflight reads the security plan `state.json` (read-only) and imports `aiComponents` and project context.
4. Threat IDs begin at the next sequence after the security plan's threat count so security and RAI registries stay unified.
5. Phase 1 starts with the imported AI element inventory and asks focused RAI-specific questions.

```text
/responsible-ai mode=planning
Start RAI planning in from-security-plan mode from .copilot-tracking/security-plans/contoso-api/state.json.
```

When no security plan exists, the workflow offers to switch to `capture` mode.

### When to Choose From-Security-Plan Mode

| Signal                                                            | Recommendation           |
|-------------------------------------------------------------------|--------------------------|
| Security Planner completed with `raiEnabled: true`                | Use `from-security-plan` |
| The security plan identified AI or ML components                  | Use `from-security-plan` |
| You want threat ID continuity across security and RAI assessments | Use `from-security-plan` |

> [!NOTE]
> `/security mode=planning` recommends `from-security-plan` during Phase 6 whenever `raiEnabled` is `true`. `/responsible-ai` reads `.copilot-tracking/security-plans/` strictly read-only.

## Comparing Entry Modes

| Aspect                 | `capture`                     | `from-prd`                   | `from-security-plan`               |
|------------------------|-------------------------------|------------------------------|------------------------------------|
| Initial context        | None                          | Product requirements         | Security plan with AI components   |
| AI component discovery | Manual via interview          | Extracted from PRD artifacts | Pre-populated from security plan   |
| Threat ID continuity   | Starts at `T-RAI-001`         | Starts at `T-RAI-001`        | Continues from security plan count |
| Time to Phase 2        | Longest                       | Medium                       | Shortest                           |
| Best for               | Fresh or exploratory planning | Projects with product docs   | Post-security-plan follow-up       |

## After Choosing a Mode

Once Phase 1 completes, every entry mode converges into identical Phases 2 through 6. Entry mode records once in `state.json` and does not change mid-session.

See [Phase Reference](phase-reference) for full specifications of every phase.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
