---
description: "Decision walkthrough, opening updates, on-demand research, planning extensions, and optional independent critique rules for rpi-plan."
---

# Decisions, Readiness, and Critique Reference

## User decisions and requirements

`## User Decisions and Requirements` holds two distinct records:

* **Confirmed User Direction:** a concise freeform list of current user intent from prompts, user-pointed documents, tasks, issues, prior research, and accepted decisions.
* **Planning Decisions and Feedback:** unresolved, proposed, deferred, and resolved material choices grouped by dependency and decision context (`D1`, `D2`, ...). Each row records group, status, owner, rationale or requested input, evidence, and impact. Give each decision needing user input the template's detail block after the table: `D#` and a short title, a one-line question, one option per line (marking one `(recommended)` only when evidence supports it), and optional context.

Synthesize confirmed direction and current evidence into separate top-level `## Goals`, `## Scope and Non-Goals`, `## Functional Requirements` (`FR-nnn`), and `## Non-Functional Requirements` (`NFR-nnn`) sections after `## Phase Checklist`. Tasks cite `FR-nnn`/`NFR-nnn` in `Requirements:` without duplicating them. Move resolved user-owned choices into Confirmed User Direction, update affected plan sections and the change map, and never silently weaken a confirmed requirement.

## Planning decision walkthrough

Resolve decision participation before presenting unresolved material planning decisions.

| Mode                               | Decision owner | Behavior                                                                                                                                                  |
|------------------------------------|----------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| Standalone or manual RPI           | User           | Walk through unresolved material decision groups and persist each answer before continuing.                                                               |
| Automatic RPI Agent, default       | Agent          | Resolve supported ordinary planning decisions and critique dispositions; stop on an unsupported material choice rather than asking or guessing.           |
| Automatic RPI Agent, user-retained | User           | Keep the session automatic, pause Plan for focused decision groups, then resume automatic progression after required answers and planning gates complete. |

Order unresolved groups by dependency, blocker status, and readiness impact (one decision per group by default; batch only choices that must be understood together).

For each `user-owned` or `user-retained` group:

1. Persist the pending group and its evidence before conversation.
2. Present the plan and supporting research, source, or code as Markdown links. Explain the decision, why it matters now, viable choices and consequences, evidence-backed recommendation when available, uncertainty, and readiness effect in plain language.
3. Add a compact Mermaid diagram in conversation only when architecture, dependency, sequence, or a trade-off would otherwise be difficult to understand.
4. Call the host question tool (`ask_user` / `vscode_askQuestions`) with one concise question per decision and fixed options plus freeform input. Offer `Answered in the canvas` while a canvas shows the session (see Flow step 4). When unavailable, ask in chat and wait.
5. Persist the answer, provenance, affected requirements and phases, and readiness effect before presenting the next group.

Skip the walkthrough when no unresolved material decision exists (never ask for bare acknowledgment). In `agent-owned` mode, select only evidence-supported options and persist each rationale; missing decision-critical evidence yields `Not ready` or `Blocked` with the smallest evidence needed.

## Planning opening and material updates

After persisting initial planning state (Flow step 3), send one concise `RPI Plan` opening:

```markdown
## 🧭 RPI Plan: [Task or topic] | [Readiness or planning focus]

[Interpreted planning goal.]

* Starting evidence and readiness: [current basis and readiness state]
* Initial phase direction: [first outcome or plan section to define]
* Active boundaries: [scope, non-goals, constraints, or critique boundary]
* Current decision state: [settled decisions, proposals, or unresolved items]
* Current blockers: [active blockers]
* Relevant links: [Markdown links when available]

These are the starting planning state and may evolve only through the existing evidence, critique, caller-direction, and planning-update rules.
```

Omit Current blockers or Relevant links when none apply. Send a continual update only when phase direction, decision state, readiness, material results, blockers, or handoff changes (persist canonical state first; suppress routine tool calls):

```markdown
### [Marker when useful] [Planning state]: [Short item]

Basis: [compact evidence, critique, or decision context and relevant Markdown links]

Planning consequence: [effect on goals, scope, requirements, phases, readiness, or unresolved work]

Next planning action: [next draft, revision, critique, decision request, handoff, or stop]
```

Use `✅` for settled decisions or achieved readiness, `⚠️` for proposals, unresolved items, or revision needs, and `⛔` for blockers.

## On-Demand Research

Planning inspects local code, tests, docs, and supplied context directly first. Activate `rpi-research` only when planning encounters a genuine unknown:

* Missing contracts, APIs, schemas, or evidence for a requirement, dependency, or material risk.
* Architectural trade-offs or uncertainty that would make the plan speculative.
* External specifications or ecosystem choices that local workspace inspection cannot settle.

When none apply, draft the plan directly without running `rpi-research`. When one applies (and `optional_skills.research` is not `disabled`), invoke `rpi-research` for the smallest targeted question set that closes the gap, then resume planning.

## Overall planning and planning extensions

The primary planner owns Confirmed User Direction, Planning Decisions and Feedback, phase and task blocks, the change map, phase order, dependencies, follow-up items, critique disposition, the complete plan, and finalization, drafting every phase itself.

Skills and subagents whose descriptions say they are used during planning or with `rpi-plan` extend the planner. Use subagents only when a dispatch tool is available and `Subagent use` permits them, dispatching independent lookups in parallel with explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to subtask complexity and context size and defaulting to the latest models in the calling model's family; user and repository instructions always override these defaults. Exclude `rpi-plan`, `rpi-plan-critique`, and other RPI lifecycle phase entrypoints. Verify returned material against evidence before incorporating it into the plan.

## Independent critique

`rpi-plan-critique` is an optional fresh-context readiness check. Resolve the critique setting before running, and record it with provenance in `## Critique Disposition` and session `optional_skills.plan_critique`:

| Setting    | Selection rule                                                                             | Behavior                                                                                                                                                                                              |
|------------|--------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `auto`     | Default when user/canvas did not override                                                  | Include `standard` critique for complex, multi-phase, or architectural plans; skip for small, straightforward single-phase plans (recording rationale so the user can request it via chat or canvas). |
| `standard` | Selected by `auto` for complex plans, or explicitly requested by user/canvas               | Assess the complete material supplied boundary in fresh context via isolated subagent(s), returning evidence-supported blockers and credibility gaps without restatement or cosmetic feedback.        |
| `deep`     | Explicit user or canvas request to critique deeply                                         | Trace supplied evidence more broadly, stress-test alternatives and boundaries, and include substantive lower-severity concerns in one pass without open-ended research.                               |
| `skip`     | User/canvas disabled critique, or `auto` skipped critique for a small straightforward plan | Do not run the critique. Record status as `skipped` with provenance; the plan can become implementation-ready without one.                                                                            |

### Running the critique

When parent state exists, keep `active_phase` on Plan with `next_action` naming the critique while its status is `started`, and record `artifact_paths.critique` before writing the critique file. `rpi-plan-critique` gets its fresh-context separation by dispatching standard fresh-context subagent(s) with focused lens instructions (or instructing a fresh subagent to load `rpi-plan-critique`) and explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to the critique scope and defaulting to the latest models in the calling model's family. Before activation, fix weaknesses you already know of and omit any list of suspected weaknesses from the brief so critics assess independently rather than confirming author bias.

Record an interruption kind under Limitations, such as a closed window, a session timeout, a platform or network failure, a persistence failure, or a missing dependency. When a critique ends while still `started` with no result saved, `Planning Readiness` stays `Not ready` and resume reruns the critique once automatically without asking for recovery consent. A repeat of the **same** interruption kind on the same critique output path stops `Not ready` unless a prerequisite changed (such as narrower scope, more session capacity, or a repaired dependency); a **different** interruption kind or a follow-up critique writing to the next numbered output path starts a fresh rerun allowance. When the critique returns only part of an assessment, dispose of the findings it did return as well as recording the limitation.

### Finding disposition

Record critique status, verdict, and each finding's disposition in top-level `## Critique Disposition`:

* When the critique result exists, add every `PC-xxx` finding as `open`. Revise the plan directly for evidence-backed corrections one finding (or coupled group) at a time, saving each correction with its disposition before the next, then synchronize `## Executive Summary`.
* Critical and High findings are required: resolve each one. Apply a Medium or Low correction when small or simplifying; otherwise accept as residual risk with a one-line rationale. Prefer corrections that simplify or reuse existing rules.
* Close every `PC-xxx` with its owner, disposition, and exact resolving evidence (or explicit residual risk) before finalizing.

When the user asks for a follow-up critique, supply the next numbered output path, the latest earlier critique, and changed plan sections so it reconciles prior findings and scopes new ones to changed text. When a Critical or High correction changes requirements, scope, or architecture, record it in Critique Disposition and note it at closeout so the user can decide whether to request a follow-up critique.

Before another revision or follow-up critique, compare earlier versions, correction deltas, and unresolved required findings. A reverted correction, oscillating findings, or recurring required findings without material progress stop as `Revise` with the exact clearing action, whether or not a follow-up critique ran (no attempt count or fresh consent required, and a new session does not reset it).

### Approval and human review

Plan self-checks and critique dispositions are agent-owned. An implementation-ready plan is not a qualified-human attestation, and a direct Implementation request needs no additional plan-approval prompt. Require human review only when an applicable instruction, domain artifact, or explicit user requirement names it for the affected action, leaving human-signature checkboxes unchecked. Never infer a signature gate from an unchecked self-check, a critique interruption, or the word "review".
