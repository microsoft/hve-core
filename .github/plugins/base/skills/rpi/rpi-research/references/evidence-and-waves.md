---
description: "Three-wave research cycle, parallel subagent routing, C#/W# evidence traceability, extensions, and tool categories for rpi-research."
---

# Research Waves, Helpers, and Evidence Reference

Read alongside [research.md](research.md), which owns the primary artifact contract, postures, conversation protocol, and planning continuation rules.

## Extension Discovery and Authority

During `Frame scope and artifact path`, survey applicable repository instructions (by `applyTo` glob) and domain skills whose descriptions fit the topic (excluding RPI lifecycle phase entrypoints). Resolve conflicts in priority order: platform/host safety > explicit caller scope and criteria > matching repository instructions and schemas > `rpi-research` contract > domain skills > examples/preferences. Record every relevant instruction and skill as selected or skipped in the Research Record's Extension Registry. Extensions add scoped criteria or evidence; they never widen writes, grant tools, weaken safety, or silently decide for the user. Subagents are not extensions (see Optional Helpers).

## Three-Wave Research Cycles

This procedure carries out `Investigate through Wider -> Deeper -> Contrarian waves` in `SKILL.md`. A wave may pursue several independent questions; never run reflection in parallel with the search or helper return it evaluates.

1. **Establish the active brief and cycle plan:**
   * Record caller direction controls (additions, changes, narrowed scope, exclusions, discarded directions).
   * Persist opening state and send the concise `RPI Research` opening from [research.md](research.md#opening-update) before substantive search.
   * Run the prior-knowledge gate: treat supplied context, existing artifacts, and memory as claims to verify.
   * Classify independent questions and apply the selected posture (`balanced`, `focused`, or `expansive`) and any explicit limits.
2. **Wave 1 — Wider:** investigate breadth across active ideas, hypotheses, code paths, libraries, APIs, schemas, standards, and official docs. Record compact provenance, gaps, and a reflection after each material result.
3. **Prioritize for Wave 2:** select questions and evidence needing detail based on the brief and criteria (research routing, not a final decision).
4. **Wave 2 — Deeper:** trace prioritized contracts, API signatures, schemas, edge cases, patterns, and style conventions. Record provenance, gaps, and a reflection after each material result.
5. **Wave 3 — Contrarian:** seek credible counter-evidence and viable in-scope alternatives within caller exclusions. Record whether evidence supports, weakens, disproves, or leaves earlier material unresolved.
6. **Synthesize and evaluate re-entry:** map findings to questions and `C#`/`W#` IDs, assign evidence states from [research.md](research.md#material-conversation-updates), and run another complete three-wave cycle only when material claims lack evidence, contracts remain missing, or contrarian findings shift the conclusion.

## Optional Helpers

Research runs in the calling context, dispatching `general-purpose` subagents with complete, self-contained prompts—or custom subagents explicitly designated for `rpi-research` via their `description`, `AGENTS.md`, or loaded skill instructions—when breadth or context isolation pays off and `Subagent use` permits them. Dispatch each independent question as its own narrow lane in one parallel batch rather than combining unrelated questions into a broad search, passing explicit tool-driven `model`, `reasoning_effort`, and `context_tier` per `SKILL.md`.

Give each lane a self-contained brief: its bounded question, what the answer will decide, what is already established or ruled out, target files or external sources, scope/exclusions, applicable `rpi-research` evidence rules, requested return kind (source pointers, exact excerpts, or both), explicit read-only and no-nested-dispatch constraints, and any explicit limit—without stating an expected conclusion.

Treat helper returns as suggestions: read cited sources yourself before assigning `C#`/`W#` IDs, and verify any "not found" claim directly before recording it. Helpers write no artifacts, set no evidence states, and send no user messages. Record each lane's question, model routing, and verified evidence in the Research Record.

## Evidence, Findings, and Decisions

Maintain the primary artifact as the authoritative synthesized record:

* Assign every material result one evidence state in `## Findings` using the five states defined in [research.md](research.md#material-conversation-updates) (`unverified hypothesis/conjecture`, `partially supported claim`, `evidence-backed finding`, `weakened/disproved claim`, or `unresolved possibility`). Confidence does not replace evidence state.
* Keep codebase and external evidence in one Evidence Log:
  * Codebase (`C1`, `C2`, ...): workspace-relative path followed by its heading or symbol in backticks (e.g., `src/drafts/store.ts` `saveDraft`, semicolon-separated for multiple locations), tool category, claim, confidence, and note. Use stable locators rather than line numbers.
  * External (`W1`, `W2`, ...): Markdown link whose text is the source title (e.g., `[Storage quotas](https://developer.mozilla.org/docs/Web/API/Storage_API/Storage_quotas_and_eviction_criteria)`), retrieval date, version, claim, confidence, and note. Prefer current primary/official sources, triangulate material claims, and record conflicts. Omit `W#` rows for code-only research; never invent URLs.
* Map every material finding to question IDs and evidence IDs, keeping sourced facts distinct from inferences.
* Record alternatives once in `## Recommendation and Alternatives`, decisions once in `## Decisions and Feedback`, and open risks/further research once in `## Risks and Open Questions`.

## Tool Category Reference

Use the available host tool in each category and record gaps or fallbacks in the primary artifact. No tool category changes the research-only or evidence-root boundary.

| Category               | Use for                                                                              | Typical Copilot capability                                                                                                         |
|------------------------|--------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------|
| Code search            | Unknown concepts, known symbols, paths, and usages                                   | Semantic search, exact search, file discovery, file reads, and symbol usages                                                       |
| External research      | Current facts and specific pages                                                     | Web search and fetch                                                                                                               |
| Repository research    | Patterns from authoritative repositories                                             | Repository and repository text search                                                                                              |
| Documentation research | Version-aware official documentation                                                 | Documentation MCP or approved documentation tools                                                                                  |
| Optional participation | Decision-relevant caller checkpoints                                                 | The host's question tool                                                                                                           |
| Optional helper        | Bounded source gathering that returns locations, excerpts, and brief notes to verify | A `general-purpose` subagent with a self-contained read-only prompt, or a custom subagent explicitly designated for `rpi-research` |
