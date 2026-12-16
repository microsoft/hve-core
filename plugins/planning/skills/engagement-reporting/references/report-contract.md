---
title: Engagement Reporting Contract
description: Synthesis, traceability, review, Council validation, output, talk-track, and retention requirements for engagement reports.
ms.date: 2026-12-13
ms.topic: reference
---

## Working structure

```text
.working/
└── {date}-{report-type}/
    ├── research/
    │   ├── workiq-findings.md
    │   ├── board-findings.md
    │   ├── transcript-findings.md
    │   ├── manual-input.md
    │   └── coverage.md
    ├── synthesis/
    │   ├── draft.md
    │   ├── council-prompt.md
    │   ├── critique-{critic-run-id}.md
    │   └── council-minutes.md
    └── review/
        ├── accuracy-check.md
        ├── style-check.md
        └── continuity-check.md
```

## Traceability

Maintain this chain in working artifacts:

```text
Final claim -> Draft claim -> Research finding -> Primary source
```

Previous reports establish continuity only and cannot support factual claims. When directionality, ownership, completion state, or attribution is unclear, flag the claim for verification.

## Report style and terminology

Follow `references/conventions.md` for voice, formatting, prohibited phrasing, evidence separation, progression, spelling preservation, and canonical `engagement.yaml` terminology.

## Synthesis

* Use the configured report template and audience
* Treat template layout, section names, order, table columns, and footer as a hard output contract
* Do not invent a consolidated, executive, or narrative layout when the configured template is `weekly-standard`
* State supported outcomes directly without naming the source channel
* Convert uncertainty into a concise blocker, ask, or next step; do not explain retrieval limitations in the report
* Show progression from the prior period and distinguish completed, in-progress, blocked, and upcoming work
* Include dates for scheduled events, identify accountable ownership, and frame future events through completed preparation work
* Quantify outcomes when the source supports the number and include mitigation or a specific ask for material blockers
* Exclude unsupported strategy, sentiment, confidence, and causal claims

## Council validation

Use independent critiques for high-stakes reports, low-confidence findings, cross-report discrepancies, or unclear directionality.

1. Build a critique package containing the draft, normalized findings, coverage, audience, template, and accuracy rules.
2. Dispatch at least two parallel isolated `general-purpose` subagents reading `references/council-critique.md` and `references/conventions.md`, passing the validated reporting date, report-type slug, distinct critic-run slugs, isolated inputs, and confirmed effective-ignore protection. Set explicit same-family `model`, `reasoning_effort`, and `context_tier` from live tool options (no hardcoded model names). Each critic derives and canonically confines its own `synthesis/critique-{critic-run-id}.md` path.
3. Keep each critique strictly independent by withholding other critics' outputs. Record model provenance only when exposed; otherwise record `unavailable`.
4. If independent subagent runs are unavailable, ask the user to invoke `/engagement-reporting mode=council` manually in separate sessions with the reporting date, report-type slug, distinct critic-run slug per session, and confirmed effective-ignore protection.
5. Treat a single critique as ordinary review rather than Council validation.
6. Dispatch a `general-purpose` subagent reading `references/council-arbiter.md` and `references/conventions.md` in `proposal` mode to reconcile findings against research evidence (not model agreement). Proposal mode writes nothing.
7. Present material edits and disagreements to the user and record approved and rejected decisions.
8. Dispatch the Arbiter subagent in `persistence` mode with the validated reporting date, report-type slug, completed critique set, and user-approved decision set to write only the canonically confined `synthesis/council-minutes.md`.

## Review gate

Review the final draft for:

* Primary-source grounding
* Data minimization and audience-appropriate disclosure
* Correct directionality and partnership attribution
* Completion versus work-in-progress precision
* Continuity with prior next steps
* Style and configured `engagement.yaml` terminology compliance
* Template sections, dates, links, and formatting
* No source-channel narration, evidence commentary, confidence labels, coverage notes, or retrieval diagnostics

Block finalization when a material unsupported claim remains or when the draft diverges from a strict template. Repair format drift before presenting the report.

For routine weekly reports, perform this checklist silently once in the current context (do not run shell searches or Markdown linters on report prose). For high-stakes, complex, or explicitly requested independent reviews, dispatch a fresh `general-purpose` subagent reading `references/reviewer.md` and `references/conventions.md` with explicit same-family model parameters.

## Output

Save approved reports under `reports/`. Exclude working-file paths and traceability appendices from external-facing reports unless the user requests an approved evidence appendix. Audience-facing weekly reports must not include YAML frontmatter, source coverage notes, confidence assessments, research counts, or verification warnings — return those separately in the response.

Offer talk tracks derived strictly from the approved report (never introducing new claims):

* One-sentence engagement theme
* Key points for two to three minutes of spoken delivery
* Anticipated questions and evidence-backed responses
* Transitions between sections

## Retention

After approval and distribution, remind the user that `.working/{date}-{report-type}/` contains unencrypted source summaries and drafts. Offer to delete only that specific session directory and require explicit confirmation before deletion.
