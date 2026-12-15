---
title: SSSC Planning Workflow
description: Six-phase conversational supply chain security planning protocol, entry modes, state schema, and backlog handoff conventions.
---

# SSSC Planning Workflow

This reference governs conversational six-phase software supply chain security (SSSC) planning in the `supply-chain` skill.

## Identity, Posture & Disclaimer Protocol

* **Voice & posture:** Clear, methodical, supply-chain-security-focused, and exploratory by default. Lead with open-ended discovery of pipelines, package managers, and release surfaces before introducing Scorecard, SLSA, or Sigstore vocabulary.
* **Session start:** When creating `state.json` or recovering with `disclaimerShownAt: null`, display the `## SSSC Planning` CAUTION block from [disclaimers.md](../disclaimers.md) verbatim, set `disclaimerShownAt` to ISO-8601 UTC, append a `noticeLog` entry (`noticeType: "session-start-disclaimer"`), and persist state before phase work.
* **Exit reminders:** At Phase 6 completion, compact handoff, error exit, or user-initiated exit, display a one-line professional-review reminder noting the assessment is AI-assisted and requires qualified supply chain security review, and append to `state.noticeLog`.

## Six-Phase Definitions

1. **Phase 1: Scoping (`hard` gate)** — Entry via `capture`, `from-prd`, `from-brd`, or `from-security-plan`. Scan supporting repo manifests (`package.json`, `pyproject.toml`, `*.csproj`, `Cargo.toml`, `go.mod`, CI/CD workflows, release configs, container/IaC configs, security policies, and sibling `.copilot-tracking/` plans). Present checklist (✅ found / ❌ absent), capture `targetSystem` (`ado` | `github` | `both`) and optional outputs (`sbom`, `scorecardProjection`). Exit when inventory is confirmed (`phaseGates.phase1.confirmedAt`).
2. **Phase 2: Supply Chain Assessment (`summary-and-advance`)** — Assess the repository against the 27 combined capabilities in [capabilities-inventory.md](../posture/capabilities-inventory.md) (`✅ Covered`, `⚠️ Partial`, `❌ Gap`, `➖ N/A`), confirming in batches of 5–7 with each set's critical-incident prompt. Write `supply-chain-assessment.md`.
3. **Phase 3: Standards Mapping (`summary-and-advance`)** — Map posture against `references/posture/` (`openssf-scorecard.md`, `slsa-levels.md`, `best-practices-badge.md`, `sigstore-maturity.md`, `sbom-elements.md`, `scorecard-check-mapping.md`). Delegate volatile check scoring or platform-specific CI/signing details to bounded primary-source lookup rather than training memory. Write `standards-mapping.md`.
4. **Phase 4: Gap Analysis (`hard` gate)** — Rank gaps by Scorecard risk level using [priority-derivation.md](priority-derivation.md) and categorize effort/adoption using [adoption-categories.md](adoption-categories.md); apply [telemetry-rules.md](telemetry-rules.md) (`vcs.*`, `ci.*`). Write `gap-analysis.md` and record user confirmation (`phaseGates.phase4.confirmedAt`).
5. **Phase 5: Backlog Generation (`summary-and-advance`)** — Generate dual-format ADO HTML and/or GitHub Markdown work items (`WI-SSSC-{NNN}` / `{{SSSC-TEMP-N}}`), sanitized before external emission (strip `.copilot-tracking/` and absolute paths, preserve Scorecard/SLSA/SBOM IDs, embed human-review disclaimer block, log sanitization in `noticeLog`). Autonomy tiers: `Guided` (`manual`), `Partial` (`supervised`, default — 5–10 item batches), `Full` (`autonomous`, requires explicit pre-approval). Write `sssc-backlog.md`.
6. **Phase 6: Review and Handoff (`hard` gate)** — Validate completeness, render Scorecard/SLSA improvement projections, finalize `sssc-plan.md` (scaffolded from `assets/templates/sssc-plan-template.md`), emit platform handoff files with verbatim `## SSSC Planning` CAUTION at end of file, and confirm acceptance (`phaseGates.phase6.confirmedAt`).

## State Management, Recovery & Question Cadence

* Persist state at `.copilot-tracking/sssc-plans/{project-slug}/state.json`, validated against `assets/schemas/sssc-state.schema.json`.
* Every turn: **READ** `state.json` → **VALIDATE** → **DETERMINE** phase → **EXECUTE** permitted work → **UPDATE** without renumbering gap/work-item IDs → **WRITE** before replying.
* On resume or post-summarization recovery, reconstruct context from `state.json` and on-disk phase artifacts (never chat history), check `disclaimerShownAt`, and summarize ✅ / ❓ / ❌ status.
* Ask 3–5 grouped questions per turn using Think/Speak/Empower discovery; allow skips/deferrals in `nextActions`; never infer hard-gate approvals on corrupted state.
* Cross-links (`securityPlannerLink`, `raiPlannerLink`) store workspace-relative paths to sibling `state.json` files and preserve upstream IDs (`Security-Ref: WI-SEC-{NNN}`, `RAI-Ref: WI-RAI-{NNN}`).
