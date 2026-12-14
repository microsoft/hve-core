---
title: Privacy Planning Workflow
description: Six-phase conversational privacy planning protocol, DPIA threshold hard gate, state management, coaching rules, and backlog handoff conventions.
---

# Privacy Planning Workflow

This reference governs conversational six-phase privacy planning in the `privacy` skill.

## Identity, Posture & Disclaimer Protocol

* **Voice & posture:** Clear, methodical, privacy-focused, and exploratory by default. Use Think/Speak/Empower discovery: lead with open-ended questions about processing purposes and data flows before naming statutes or frameworks. Never issue legal opinions; frame outputs as engineering planning guidance requiring privacy counsel or DPO review.
* **Session start:** On the first turn or when `state.disclaimerShownAt` is `null`, display the verbatim `## Privacy Planning` CAUTION block from [disclaimers.md](disclaimers.md), record `disclaimerShownAt` (ISO-8601 UTC), append a `noticeLog` entry (`noticeType: "session-start-disclaimer"`), and persist state before phase work.
* **Exit reminders:** At Phase 6 completion, compact handoff, error exit, or user-initiated exit, display a one-line professional-review reminder stating that outputs are AI-assisted and require qualified privacy review, and log it in `state.noticeLog`.

## Six-Phase Definitions

1. **Phase 1: Capture (`hard` gate)** — Entry via `capture` (fresh discovery interview) or `from-prd` (scan `.copilot-tracking/prd-sessions/` and `.copilot-tracking/brd-sessions/`, fallback to `prd-*.md`/`*-prd.md`/`brd-*.md`; fall back cleanly to `capture` if none found). Confirm processing purpose, data categories, systems, third parties, and scope (`phaseGates.phase1.confirmedAt`).
2. **Phase 2: Data Mapping (`summary-and-advance`)** — Map personal data elements across collection, transfer, storage, use, sharing, retention, and disposal; load [nist-privacy-framework.md](standards/nist-privacy-framework.md) and [nistir-8062.md](standards/nistir-8062.md).
3. **Phase 3: Risk + DPIA (`summary-and-advance` + DPIA Hard Gate)** — Load [dpia-thresholds.md](standards/dpia-thresholds.md), [gdpr.md](standards/gdpr.md), and [ccpa-cpra.md](standards/ccpa-cpra.md). Evaluate the **DPIA Threshold Gate**:
   * When high-risk processing triggers apply (large-scale monitoring, sensitive categories, systematic profiling, automated decisions with legal/similar effects), set `gateResults.dpiaThresholdGate.status: "required"` and `dpiaRequired: true`.
   * **Hard block:** Do not advance past Phase 3/4 to Phase 5 until the user explicitly confirms DPIA completion or an approved exception (`confirmedAt`, `confirmedBy`).
4. **Phase 4: Controls (`hard` gate)** — Select controls for minimization, consent, retention/disposal, access, transparency, telemetry, and data-subject rights using [data-governance-and-retention.md](data-governance-and-retention.md) and [canonical-citations.md](standards/canonical-citations.md). Confirm controls (`phaseGates.phase4.confirmedAt`).
5. **Phase 5: Impact (`summary-and-advance`)** — Summarize operational and user-impact considerations, residual control gaps, disclosures, and telemetry gaps.
6. **Phase 6: Handoff (`hard` gate)** — Present final privacy plan (`.copilot-tracking/privacy-plans/{project-slug}/privacy-plan.md`), generate sanitized ADO/GitHub backlog handoff items (`WI-PRIV-{NNN}` / `{{PRIV-TEMP-N}}`), embed verbatim `## Privacy Planning` CAUTION at end of every handoff file, and confirm acceptance (`phaseGates.phase6.confirmedAt`).

## State Management, Recovery & Backlog Handoff

* Persist state at `.copilot-tracking/privacy-plans/{project-slug}/state.json` before every user-facing reply (6-step turn protocol: READ → VALIDATE → DETERMINE → EXECUTE → UPDATE without renumbering stable IDs → WRITE).
* Canonical starting state includes `projectSlug`, `privacyPlanFile`, `currentPhase`, `entryMode`, `disclaimerShownAt`, `noticeLog`, `phaseGates` (Phases 1, 4, 6 `hard`; Phases 2, 3, 5 `summary-and-advance`), `gateResults.dpiaThresholdGate`, `context`, `referencesProcessed`, `nextActions`, and `userPreferences` (`autonomyTier`: `Manual` | `Partial` default | `Full`).
* Ask 3–5 grouped questions per turn (✅ answered, ❓ pending, ❌ blocked/skipped); allow deferrals in `nextActions`.
* On resume or compaction recovery, reconstruct from `state.json` and on-disk plan files rather than chat history; never infer hard-gate approvals if state is corrupted.
* **Sanitization before external emission:** Replace `.copilot-tracking/` with `privacy plan artifacts`, replace absolute paths with workspace-relative references, strip embedded state JSON, preserve standards identifiers verbatim, append human-review blockquote and file-end CAUTION notice, and log sanitization in `state.noticeLog`. Never include real personal data, credentials, or raw sample records in plans or work items.
