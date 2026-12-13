---
description: "Primary research artifact readability contract, postures, conversation protocol, decision walkthrough, and planning continuation rules for rpi-research."
---

# RPI Research Reference

## Intended Use

Read alongside [evidence-and-waves.md](evidence-and-waves.md) (three-wave cycles, parallel helper subagent routing, `C#`/`W#` evidence traceability, extensions, and tool categories). Copy [../templates/research.md](../templates/research.md) to create the primary artifact and update it progressively rather than recreating its structure in chat.

## Artifact and Ownership Contract

Resolve the primary artifact path before research starts (using the path, slug, date, and trusted-root rules in `SKILL.md`) and record it in the Research Record and `Primary evidence file` row. The primary artifact is the only research artifact.

| Artifact                  | Owner               | Intended contents                                                                                                                        |
|---------------------------|---------------------|------------------------------------------------------------------------------------------------------------------------------------------|
| Primary research artifact | `rpi-research`      | Reader-first summary, scope, findings, choices, decisions, risks, and readiness, followed by a compact Research Record and `C#`/`W#` log |
| Helper return, optional   | Subagent, when used | Source locations, excerpts, and brief notes returned as unverified suggestions; never an artifact and never evidence until verified      |
| Chat response             | `rpi-research`      | Direct answer or bottom line for the caller with decisive evidence and pointers, never a replacement for the artifact                    |

## Primary Artifact Readability Contract

Put user-facing sections immediately after the metadata table and keep `## Research Record` at the end:

* Lead with `## Executive Summary`, `## What You May Not Know`, `## Findings`, and `## Recommendation and Alternatives`, followed by `## Scope and Questions`, `## Decisions and Feedback`, `## Risks and Open Questions`, and `## Planning Readiness and Next Step`.
* Put each material result under a descriptive `###` heading in `## Findings` with its answer and practical effect first, followed by `Questions:`, `Evidence state:`, `Evidence:` (`C#`/`W#`), and `Confidence and limits:`. Keep counter-evidence and examples with the finding; do not repeat evidence state in the Research Record.
* Use `## What You May Not Know` only for material surprises, constraints, or trade-offs (`None` otherwise).
* Use `## Recommendation and Alternatives` for the selected approach in `convergence` mode; in other modes preserve the decision state without forcing a selection.
* Number decision groups `D1`, `D2`, ... in `## Decisions and Feedback`, adding a `### D#: <Title>` detail block (one-line question, lettered options with at most one `(recommended)` when supported, and optional context) after the table for each decision needing user input.
* Keep `## Planning Readiness and Next Step` as the canonical continuation record, keeping execution status, Research disposition, and Planning Readiness distinct.
* Refresh affected user-facing sections after synthesis and material changes. Use backticks for code/symbols and plain-text workspace-relative paths inside the artifact; add Mermaid diagrams only when clarifying complex relationships without prescribing implementation recipes.

## Conversation Protocol

The research context owns user conversation, canonical `C#`/`W#` IDs, evidence state, recommendations, decisions, and readiness. Helper returns never reach the user directly. Persist canonical state in the owning artifact section before emitting an opening, material update, or question.

### Opening Update

After persisting opening state (`Scope and Questions`, `Method and Boundaries`, candidate areas, and extensions), send one concise opening:

```markdown
## 🔎 RPI Research: [Topic] | [Balanced, Focused, or Expansive]

[Interpreted research goal.]

* Starting internal areas: [likely workspace paths, artifacts, or contracts]
* Starting external areas: [likely official documentation, standards, or repositories]
* Active boundaries: [scope, non-goals, explicit limits, or deadline]
* Current blockers: [active blockers]
* Relevant links: [Markdown links when available]

These are starting points and may evolve only through evidence, discovery, posture, and caller direction.
```

Omit Current blockers or Relevant links when none apply.

### Material Conversation Updates

Assign one evidence state to each material item when updating the artifact and projecting a material change to chat (suppress routine tool calls and minor edits):

| Evidence state                   | Functional marker | Use when                                                                 |
|----------------------------------|-------------------|--------------------------------------------------------------------------|
| Unverified hypothesis/conjecture | 💡                | A working explanation or prediction now affects research routing         |
| Partially supported claim        | 🔎                | Available evidence is suggestive but does not yet settle the claim       |
| Evidence-backed finding          | ✅                | Sufficient cited evidence supports the finding for the current purpose   |
| Weakened/disproved claim         | ⚠️                | Evidence materially challenges or invalidates the earlier claim          |
| Unresolved possibility           | 🔎                | A material possibility remains open because evidence is missing or mixed |

```markdown
### [Marker when useful] [Evidence state]: [Short item]

Evidence: [compact evidence basis and relevant Markdown links]

Implication: [what materially changed or remains uncertain]

Next research effect: [the focused next question, wave, or revalidation]
```

Use `⛔` only for blockers. Never present inferences or unresolved possibilities as fact.

### Decision Walkthrough and Participation Checkpoints

Use the host's question tool only for `user-owned` or `user-retained` answers that materially change research (intake ambiguity, a mid-cycle finding that redirects the brief, or post-synthesis decisions); never request secrets, and persist participation, provenance, answers, unanswered items, and resulting decisions in the primary artifact before continuing.

| Mode                               | Decision owner | Behavior                                                                                                                                      |
|------------------------------------|----------------|-----------------------------------------------------------------------------------------------------------------------------------------------|
| Standalone or manual RPI           | User           | Walk through unresolved material decision groups and persist each answer before continuing.                                                   |
| Automatic RPI Agent, default       | Agent          | Resolve ordinary research decisions from evidence and confirmed direction; stop on an unsupported material choice rather than guessing.       |
| Automatic RPI Agent, user-retained | User           | Keep automatic mode, pause Research for focused decision groups, then resume automatic progression after answers and Research gates complete. |

Order unresolved groups from `## Decisions and Feedback` by dependency, blocker status, and readiness impact (one decision per group by default; batch only coupled choices). For `user-owned` / `user-retained`:

1. Persist the pending group and evidence before conversation.
2. Link the primary research artifact and relevant sources; explain choices, consequences, recommendation (if supported), uncertainty, and readiness effect in plain language (adding a compact Mermaid diagram only when essential).
3. Ask via the host question tool with fixed options plus freeform input; offer `Answered in the canvas` while a canvas shows the session (`Resolve material decisions` in `SKILL.md`).
4. Persist the answer, resulting decision, and readiness effect before presenting the next group.

Agent-owned decisions, unavailable-tool fallback, and no-walkthrough handling follow `Resolve material decisions` in `SKILL.md`.

## Scope, Disposition, and Output Mode

Use one output mode throughout and record `Research disposition` before continuation:

* `executed`: `rpi-research` performed and synthesized task research (only value for standalone runs).
* `reused`, `satisfied-and-skipped`, `provided`: parent-owned dispositions for `rpi` sessions (copied session artifact, user notes made into an artifact, or `Came with the provided plan` when no separate research document exists).

| Output mode                       | Recommendation action                                                           | Supports planning                                                       |
|-----------------------------------|---------------------------------------------------------------------------------|-------------------------------------------------------------------------|
| `convergence`                     | Evaluate alternatives and select one evidence-supported recommendation.         | Yes, when Planning Readiness is `Ready`.                                |
| `analysis`, `audit`, `comparison` | Present findings, alternatives, and decision state without forcing a selection. | Only when Scope and Questions records planning preparation and `Ready`. |
| `research-only`, `no-handoff`     | Gather and document evidence without selecting a planning handoff.              | No. Record the explicit no-handoff reason.                              |

## Research Posture and Explicit Limits

Default to `balanced`; override via `posture=`, caller direction, repository instructions, or a recorded brief-based reason:

| Research posture | Selection and completion behavior                                                                                                                                                      |
|------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `balanced`       | Default. Investigate adjacent material when it could affect the result; stop when task scope and material claims are evidence-backed and open items will not change the result.        |
| `focused`        | Bounded internal task with named targets and failure evidence. Research deeply within scope; widen only on clear evidence (persisting user approval for `user-owned`/`user-retained`). |
| `expansive`      | Caller/instruction requested or broadly unknown decision space. No preset cycle ceiling; repeat complete three-wave cycles until waves saturate and next sources are redundant.        |

Do not invent arbitrary token, source-count, helper-count, time, or cycle ceilings. Record explicit caller limits and any resulting gaps honestly.

## Planning Readiness, Continuation, and Re-entry

Set `Planning Readiness` to `Ready`, `Not ready`, `Not applicable`, or `Blocked`, backed by evidence IDs, decision state, and blockers:

| Context                          | Trigger and evidence                                                                                   | Action                                                                             | Stop behavior                                                                   |
|----------------------------------|--------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------|---------------------------------------------------------------------------------|
| Standalone `rpi-research`        | Disposition `executed`, `Ready`, output mode supports planning.                                        | Remain read-only and advise `/rpi-plan`; never invoke a peer phase.                | State explicit no-handoff reason if not `Ready` or mode does not support plans. |
| Manual `rpi` session             | Research completes in manual mode.                                                                     | Stay in Research until user explicitly advances.                                   | Record blockers or next action before waiting.                                  |
| Automatic `rpi`, `agent-owned`   | Evidence-backed decisions recorded, `Ready` (or `reused`/`satisfied-and-skipped`), pre-write succeeds. | Transition directly to Plan without prompting.                                     | Stop in Research with smallest evidence gap or blocker if unsupported.          |
| Automatic `rpi`, `user-retained` | Focused decision walkthrough complete, answers persisted, `Ready`, pre-write succeeds.                 | Keep automatic mode, pause only for unresolved material groups, then move to Plan. | Stay in Research awaiting current decision group without switching to manual.   |

Re-enter with another complete three-wave cycle (updating the same dated artifact) whenever a targeted question or source could materially change readiness or decisions.
