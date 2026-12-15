---
title: Accessibility Planner
description: Phase-based conversational agent that guides teams through WCAG 2.2, ARIA APG, Cognitive Accessibility, Section 508, and EN 301 549 planning, producing framework selections, control mappings, evidence-register entries, and dual-format backlog handoff
sidebar_position: 1
sidebar_label: Accessibility Planner
keywords:
  - accessibility planner
  - WCAG 2.2
  - Section 508
  - EN 301 549
  - ARIA APG
  - cognitive accessibility
tags:
  - agents
  - accessibility
author: Microsoft
ms.date: 2026-12-06
ms.topic: concept
estimated_reading_time: 7
---

The Accessibility Planner is a phase-based conversational agent that guides your team through a structured accessibility assessment across five frameworks: WCAG 2.2, ARIA APG, Cognitive Accessibility (COGA), Section 508 (Revised), and EN 301 549. It produces framework selections, success-criterion mappings, evidence-register entries, plan-risk classifications, tradeoff logs, and a dual-format ADO + GitHub backlog handoff.

> The goal is not to replace accessibility expertise. It is to make sure the right frameworks get selected, the right success criteria get mapped, and the resulting work items land in your backlog with enough evidence to act on.

## Purpose

* Select the frameworks that apply to the product's surfaces and regulated markets, then capture conformance levels and license posture.
* Map in-scope surfaces against the selected frameworks and record a coverage status for each control (`pending`, `covered`, `partial`, `gap`, or `not-applicable`) with evidence pointers.
* Select an assessment depth tier, record tradeoff decisions (`accept`, `mitigate`, `transfer`, or `reject`), and produce work-item seeds with evidence references.
* Hand off prioritized backlog items in both Azure DevOps and GitHub formats, with autonomy tiers and a pinned planning disclaimer.

## When to Use

| Scenario                                                  | Recommended entry mode  |
|-----------------------------------------------------------|-------------------------|
| Fresh start with no upstream artifact                     | Capture mode            |
| Existing PRD with audience scope and surface inventory    | From-PRD mode           |
| Business requirements with market and procurement drivers | From-BRD mode           |
| Security plan already produced for the same project       | From-Security-Plan mode |
| RAI plan flagging AI-generated UI                         | From-RAI-Plan mode      |

## Entry Modes

Five entry modes determine how Phase 1 (Discovery) begins. All modes converge at Phase 2 once discovery completes.

| Mode                 | Trigger              | Input source                        | Behavior                                                                                             |
|----------------------|----------------------|-------------------------------------|------------------------------------------------------------------------------------------------------|
| `capture`            | Fresh start          | Conversation                        | Exploration-first questioning to build surface inventory, audience scope, and regulatory drivers     |
| `from-prd`           | PRD exists           | `.copilot-tracking/prd-sessions/`   | Pre-populates Phase 1 from audience scope, in-scope surfaces, devices, and accessibility commitments |
| `from-brd`           | BRD exists           | `.copilot-tracking/brd-sessions/`   | Extracts market geographies, procurement obligations, and contractual VPAT or ACR commitments        |
| `from-security-plan` | Security plan exists | `.copilot-tracking/security-plans/` | Reuses surface inventory, AI/ML flags, and external-input touchpoints; sets `securityPlanRef`        |
| `from-rai-plan`      | RAI plan exists      | `.copilot-tracking/rai-plans/`      | Reuses AI-generated UI flags and audience-impact signals; sets `raiPlanRef`                          |

## The Six Phases

```mermaid
flowchart LR
  accTitle: Accessibility Planning Six-Phase Workflow
  accDescr: Planning moves from discovery through framework selection, standards mapping, plan risk assessment, impact and evidence analysis, and backlog handoff.
  A["Phase 1<br/>Discovery"] --> B["Phase 2<br/>Framework Selection"]
  B --> C["Phase 3<br/>Standards Mapping"]
  C --> D["Phase 4<br/>Plan Risk Assessment"]
  D --> E["Phase 5<br/>Impact & Evidence"]
  E --> F["Phase 6<br/>Backlog Handoff"]
```

### Phase 1: Discovery

Captures project context, audience scope, surface inventory, regulatory drivers, and existing accessibility artifacts. In capture mode, the agent uses exploration-first questioning to build the inventory from scratch.

### Phase 2: Framework Selection

Presents the five supported frameworks (`wcag-22`, `aria-apg`, `coga`, `section-508`, `en-301-549`) using a host-aware multi-select, with `wcag-22@AA` and `section-508` pre-checked as defaults. Captures conformance levels, atomic disabled bundles, and license posture acknowledgements.

### Phase 3: Standards Mapping

Maps in-scope surfaces against the selected frameworks. Each mapped control records a coverage status (`pending`, `covered`, `partial`, `gap`, or `not-applicable`), attaches evidence pointers, and emits cross-references for any criterion shared across frameworks.

### Phase 4: Plan Risk Assessment

Selects an assessment depth tier (`basic`, `standard`, or `comprehensive`), which also sets how strictly runtime and review gates enforce the interaction, announcement, adaptive-rendering, and faux-semantics classes (`basic` advisory, `standard` ratchets on changed surfaces, `comprehensive` blocks).
Enumerates plan-level risks such as audience scope versus tested coverage and automation-only coverage, records tradeoff decisions (`accept`, `mitigate`, `transfer`, or `reject`), and raises escalations to other planners. The agent re-enters capture coaching when discovery gaps surface.

### Phase 5: Impact and Evidence

Records evidence-register entries with a stable `id`, a `type`, a `sourceUri`, and a lifecycle `status`, and enumerates the surfaces and audiences each control gap affects. Every gap ends the phase with an evidence entry or a deferred-mitigation record explaining its absence; `state.json` holds these as `evidenceRegister` and `planRiskAssessment.deferredMitigations`.
The phase also prepares the tradeoff log and work-item seeds that Phase 6 renders, cross-links to RAI, SSSC, and Security Planner artifacts when present, and captures VPAT or EAA evidence references.

### Phase 6: Backlog Handoff

Renders Phase 5 outputs into dual-format ADO + GitHub backlog files, applies the review rubric, attaches autonomy tiers (default `supervised`), sanitizes content, and emits the planning disclaimer block. ADO items use `WI-A11Y-{NNN}` IDs and are written to `.copilot-tracking/workitems/backlog/{project-slug}-a11y/`; GitHub issues use `{{A11Y-TEMP-N}}` IDs and are written to `.copilot-tracking/github-issues/discovery/{project-slug}-a11y/`.

## Outputs

| Artifact             | Description                                                                  |
|----------------------|------------------------------------------------------------------------------|
| Framework selections | The frameworks in scope, with conformance levels and disabled-bundle records |
| Control mappings     | Controls mapped to surfaces, each with a coverage status                     |
| Evidence register    | Stable-URI evidence records reusable by Security, SSSC, and RAI planners     |
| Tradeoff log         | Tradeoff decisions (accept, mitigate, transfer, reject) recorded in Phase 4  |
| Backlog handoff      | Dual-format ADO + GitHub work items with autonomy tiers and disclaimer       |

State persists at `.copilot-tracking/accessibility/{project-slug}/state.json`, validated against `scripts/linting/schemas/accessibility-state.schema.json`.

## Cross-Planner Integration

The Accessibility Planner shares evidence and signals with the Security, RAI, and SSSC planners through reference fields and a shared evidence-register schema.

| Outbound flow            | What is shared                                                                                                                              |
|--------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| Accessibility → Security | Evidence entries share the Security Planner evidence-register shape and are cross-referenced by stable `id` and `sourceUri`                 |
| Accessibility → RAI      | Phase 4 raises a `rai-planner` escalation, and the planner sets `raiPlanRef`, when discovery flags AI-generated UI, alt text, or captions   |
| Accessibility → SSSC     | Phase 4 raises a `sssc-planner` escalation when VPAT or EAA evidence is required; Phase 6 embeds cross-reference URIs through `ssscPlanRef` |

See [Cross-Planner Integration](../../getting-started/cross-planner-integration.md) for the full integration matrix, including the inbound flows from the RAI and Security planners.

## Related Files

| File type    | Location                                                                                                                                                           |
|--------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Agent        | `.github/agents/accessibility/accessibility-planner.agent.md`                                                                                                      |
| State schema | `scripts/linting/schemas/accessibility-state.schema.json`                                                                                                          |
| Skill        | `.github/skills/accessibility/accessibility/SKILL.md`                                                                                                              |
| Instructions | `.github/instructions/accessibility/accessibility-identity.instructions.md` and `.github/instructions/accessibility/accessibility-license-posture.instructions.md` |

The instructions directory contains only the identity and license-posture guidance files. Per-phase planner guidance for framework selection, capture coaching, impact assessment, and backlog handoff loads on demand through the consolidated accessibility skill.

## Next Steps

* [Accessibility Reviewer](accessibility-reviewer.md) for codebase profiling and findings assessment.
* [Accessibility Planner Quickstart](../../getting-started/accessibility-planner.md) for a five-minute walkthrough.
* [Cross-Planner Integration](../../getting-started/cross-planner-integration.md) for how the planners share evidence and signals.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
