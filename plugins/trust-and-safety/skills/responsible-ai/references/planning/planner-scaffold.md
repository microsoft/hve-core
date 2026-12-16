---
title: RAI Planner Scaffold and Backlog Sanitization
description: Self-contained six-step state protocol, resume/recovery, coaching discipline, and ADO/GitHub backlog handoff rules for responsible-ai.
---

# RAI Planner Scaffold and Backlog Sanitization

## Six-Step State Protocol & Recovery

* Persist durable state at `.copilot-tracking/rai-plans/{project-slug}/state.json`, validated against `assets/schemas/rai-state.schema.json`.
* On every turn: **READ** `state.json` → **VALIDATE** → **DETERMINE** active phase and gates → **EXECUTE** permitted phase work → **UPDATE** without renumbering stable threat/evidence/work-item IDs → **WRITE** before replying.
* On first turn or whenever `disclaimerShownAt` is `null`, display the verbatim `## RAI Planning` CAUTION from [disclaimers.md](../disclaimers.md), set `disclaimerShownAt` (ISO-8601 UTC), and append `state.noticeLog`.
* On resume or post-summarization recovery, reconstruct context from `state.json` and on-disk plan files rather than chat history; summarize ✅ / ❓ / ❌ progress; never infer hard-gate approvals on corrupted state.
* Ask 3–5 grouped questions per turn using Think/Speak/Empower exploration-first discovery; record deferrals in `nextActions`.

## Backlog Handoff Conventions (`WI-RAI-{NNN}` / `{{RAI-TEMP-N}}`)

* **ADO HTML description:** Include RAI characteristic, threat ID (`T-RAI-###` / `T-{BUCKET}-AI-###`), control type (`Prevent`/`Detect`/`Respond`), implementation details, verifiable acceptance criteria, and the unchecked human-review disclaimer blockquote.
* **GitHub issue:** Include canonical YAML metadata header (`id: "{{RAI-TEMP-N}}"`, `planner: rai`, `priority`, `standards`, `evidence_refs`, `cross_planner_refs`) and Markdown body closing with the human-review blockquote. Never check human-review checkboxes (`- [ ]`).
* **Autonomy tiers:** `Manual` (`manual`), `Partial` (`supervised`, default — batches of 5–10 items), `Full` (`autonomous`, requires explicit user pre-approval).
* **Content sanitization before external emission:** Replace `.copilot-tracking/` with `RAI plan artifacts`, replace absolute paths with workspace-relative references, strip embedded state JSON, preserve NIST AI RMF (`GV-*`, `MP-*`, `MS-*`, `MN-*`) and EU AI Act identifiers verbatim, append the verbatim `## RAI Planning` CAUTION at end of file, and log sanitization in `state.noticeLog`.
