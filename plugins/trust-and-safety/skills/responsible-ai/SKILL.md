---
name: responsible-ai
description: "Responsible AI planning, NIST AI RMF 1.0 governance, EU AI Act technical screening, AI threat-overlay review, impact assessment, and backlog handoff. Invoke only when the user clearly requests Responsible AI planning or an AI governance review; do not load during routine AI coding, prompting, or debugging."
argument-hint: "[mode=planning|review|mural] [scope=...]"
license: CC-BY-4.0 AND MIT
user-invocable: true
metadata:
  authors: "NIST (AI RMF 1.0); Microsoft (hve-core)"
  spec_version: "1.0"
  last_updated: "2026-12-13"
  content_based_on: "https://www.nist.gov/itl/ai-risk-management-framework; https://eur-lex.europa.eu/eli/reg/2024/1689/oj"
---

# Responsible AI

Consolidated Responsible AI skill covering phase-gated conversational planning (aligned to NIST AI RMF 1.0 Trustworthy AI Characteristics and Govern/Map/Measure/Manage functions), technical framework reviews, and optional Mural board bootstrapping.

Read **only** the references required for the active mode or phase. Display the verbatim `## RAI Planning` CAUTION block from [references/disclaimers.md](references/disclaimers.md) at session start and before full reports or backlog handoffs.

## Mode Router

| Mode           | Trigger / User Intent                                                 | Tier-1 Selective References (Loaded Per Phase Only)                                                                                                                                                                                                                                                                                                                                      | Subagent Dispatch                                                                                                                                                                    |
|----------------|-----------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| **`planning`** | Conversational RAI plan (`capture`, `from-prd`, `from-security-plan`) | Phase 1: [identity.md](references/planning/identity.md), [planner-scaffold.md](references/planning/planner-scaffold.md), [capture-coaching.md](references/planning/capture-coaching.md)<br/>Phase 5: [impact-assessment.md](references/planning/impact-assessment.md), [telemetry.md](references/telemetry.md)<br/>Phase 6: [backlog-handoff.md](references/planning/backlog-handoff.md) | Run inline for Phases 1, 5, and 6. Use **MANDATORY Tier-2 isolation** via `RAI Governance Assessor` for Phase 2 prohibited-practice screening and Phase 4 AI threat-overlay analysis |
| **`review`**   | Audit, diff, or plan Responsible AI governance review                 | [review-formats.md](references/review-formats.md), [license-posture.md](references/license-posture.md)                                                                                                                                                                                                                                                                                   | **MANDATORY Tier-2 isolation:** dispatch `RAI Governance Assessor` (1 per framework) + `Security Finding Verifier` (`Domain=rai`) on `FAIL`/`PARTIAL`                                |
| **`mural`**    | Optional Phase 2 stakeholder-impact Mural bootstrap                   | [mural-board-bootstrap.md](references/planning/mural-board-bootstrap.md)                                                                                                                                                                                                                                                                                                                 | Inline                                                                                                                                                                               |

## Guard-Isolation & Subagent Model Routing

> [!IMPORTANT]
> Keep `responsible-ai` Phase 1 capture and Phase 6 backlog handoff inline without loading `references/risk-and-harm/` or `references/frameworks/`. For Phase 2 screening, Phase 4 AI threat-overlay review, or codebase/plan framework evaluations (`nist-ai-rmf-govern`, `nist-ai-rmf-map`, `nist-ai-rmf-measure`, `nist-ai-rmf-manage`, `ai-stride-overlay`, `eu-ai-act`), dispatch `RAI Governance Assessor` via `task`.

1. **Dispatch `RAI Governance Assessor` (1 per framework in parallel):**
   * Explicitly pass a live same-family model matching the calling model's family:
     * Full-repo or multi-component AI governance reviews: latest flagship model in your family, `reasoning_effort: "high"`, `context_tier: "long_context"`.
     * Single-diff opt-in code review: latest mid/flagship model in your family, `reasoning_effort: "medium"`, `context_tier: "default"`.
   * Supply: framework ID, codebase/system profile, mode (`audit` | `diff` | `plan`), and optional scope filter.
2. **Dispatch `Security Finding Verifier` (`Domain=rai`) on `FAIL`/`PARTIAL` findings (audit & diff modes only; never plan mode):**
   * Explicitly pass the latest flagship model in your family, `reasoning_effort: "high"` (or `"xhigh"`), `context_tier: "long_context"`.
   * Returns `RAI_DEEP_VERIFICATION_V1` records distinguishing necessary capability from avoidable residual harm.
3. **Synthesize report in the primary session** using [review-formats.md](references/review-formats.md) and [license-posture.md](references/license-posture.md), ending with the verbatim `## RAI Planning` CAUTION notice from [references/disclaimers.md](references/disclaimers.md).

## Bundled Assets & References

* **Assets:** [rai-state.schema.json](assets/schemas/rai-state.schema.json), [rai-plan-template.md](assets/templates/rai-plan-template.md) (NIST AI RMF trustworthy characteristics, `MN-*` Manage IDs, dual threat IDs `T-RAI-###` / `T-{BUCKET}-AI-###`).
* **Planning (`references/planning/`):** `identity.md`, `planner-scaffold.md`, `capture-coaching.md`, `mural-board-bootstrap.md`, `impact-assessment.md`, `backlog-handoff.md`.
* **Governance & Review:** `disclaimers.md`, `license-posture.md`, `telemetry.md` (Phase 5 only), `review-formats.md`.
* **Isolated Evaluation (`references/risk-and-harm/` & `references/frameworks/` — read by `RAI Governance Assessor`):** `risk-classification.md`, `security-model.md`, `nist-ai-rmf-{govern,map,measure,manage}.md`, `ai-stride-overlay.md`, `eu-ai-act.md`.

## License and Per-Directory Attribution

This skill uses compound SPDX `CC-BY-4.0 AND MIT`:

| Path / Directory                                                                                                                                           | License     | Origin / Attribution                                                                                                                                 |
|------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| `references/disclaimers.md`, `references/license-posture.md`, `references/telemetry.md`, `references/planning/`, `references/review-formats.md`, `assets/` | `MIT`       | Repository-original RAI planning workflows, schemas, templates, and review contracts                                                                 |
| `SKILL.md`, `references/risk-and-harm/`, `references/frameworks/`                                                                                          | `CC-BY-4.0` | Repository-original synthesis and paraphrased standards (NIST AI RMF 1.0 public domain; paraphrased EU AI Act Reg. 2024/1689; OWASP AI Exchange CC0) |
