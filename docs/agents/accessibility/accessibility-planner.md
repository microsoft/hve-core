# Accessibility Planner

Accessibility planning runs through `/accessibility mode=planning` (`hve-trust-and-safety` or `hve-core`). In VS Code with a plugin installed, invoke `/hve-core:accessibility mode=planning` or `/hve-trust-and-safety:accessibility mode=planning`.

The phase-gated conversational workflow guides your team through WCAG 2.2, ARIA APG, Cognitive Accessibility (COGA), Section 508 (Revised), and EN 301 549 selection, success-criterion mapping, evidence-register tracking, plan-risk classification, tradeoff logging, and dual-format Azure DevOps and GitHub backlog handoff.

> Structured planning makes sure applicable frameworks are selected up front, success criteria map directly to concrete UI surfaces, and resulting work items reach your backlog with verifiable evidence pointers.

## Purpose

* Select the frameworks that apply to the product's surfaces and regulated markets, recording conformance levels and license posture (EN 301 549 is strictly cite-only).
* Map in-scope surfaces against selected frameworks and record coverage status per control (`pending`, `covered`, `partial`, `gap`, or `not-applicable`) with evidence pointers.
* Choose an assessment depth tier (`basic`, `standard`, or `comprehensive`), log tradeoff decisions (`accept`, `mitigate`, `transfer`, or `reject`), and create work-item seeds.
* Hand off prioritized backlog items in Azure DevOps and GitHub formats with autonomy tiers and the planning CAUTION disclaimer.

## When to Use

| Scenario                                                  | Recommended entry mode |
|-----------------------------------------------------------|------------------------|
| Fresh start with no upstream artifact                     | `capture`              |
| Existing PRD with audience scope and surface inventory    | `from-prd`             |
| Business requirements with market and procurement drivers | `from-brd`             |
| Security plan already produced for the same project       | `from-security-plan`   |
| RAI plan flagging AI-generated UI                         | `from-rai-plan`        |

## Entry Modes

Entry modes determine how Phase 1 (Discovery) begins. All modes converge at Phase 2 once discovery completes.

| Mode                 | Trigger              | Input source                        | Behavior                                                                                             |
|----------------------|----------------------|-------------------------------------|------------------------------------------------------------------------------------------------------|
| `capture`            | Fresh start          | Conversation                        | Exploration-first questioning to build surface inventory, audience scope, and regulatory drivers     |
| `from-prd`           | PRD exists           | `.copilot-tracking/prd-sessions/`   | Pre-populates Phase 1 from audience scope, in-scope surfaces, devices, and accessibility commitments |
| `from-brd`           | BRD exists           | `.copilot-tracking/brd-sessions/`   | Extracts market geographies, procurement obligations, and contractual VPAT or ACR commitments        |
| `from-security-plan` | Security plan exists | `.copilot-tracking/security-plans/` | Reuses surface inventory, AI/ML flags, and external-input touchpoints, setting `securityPlanRef`     |
| `from-rai-plan`      | RAI plan exists      | `.copilot-tracking/rai-plans/`      | Reuses AI-generated UI flags and audience-impact signals, setting `raiPlanRef`                       |

## Planning Workflow

```mermaid
flowchart LR
  accTitle: Accessibility Planning Workflow
  accDescr: Planning moves from discovery through framework selection, standards mapping, plan risk assessment, impact and evidence analysis, and backlog handoff.
  A["Phase 1<br/>Discovery"] --> B["Phase 2<br/>Framework Selection"]
  B --> C["Phase 3<br/>Standards Mapping"]
  C --> D["Phase 4<br/>Plan Risk Assessment"]
  D --> E["Phase 5<br/>Impact & Evidence"]
  E --> F["Phase 6<br/>Backlog Handoff"]
```

### Phase 1: Discovery

Captures project context, audience scope, surface inventory, regulatory drivers, and existing accessibility artifacts. In `capture` mode, exploration-first questioning builds the inventory from scratch.

### Phase 2: Framework Selection

Presents supported frameworks (`wcag-22`, `aria-apg`, `coga`, `section-508`, `en-301-549`) using host-aware multi-select with `wcag-22@AA` and `section-508` pre-checked as defaults. Captures conformance levels, atomic disabled bundles, and license posture acknowledgements.

### Phase 3: Standards Mapping

Maps in-scope surfaces against selected frameworks by reading only the chosen framework roll-ups. Each mapped control records a coverage status (`pending`, `covered`, `partial`, `gap`, or `not-applicable`), attaches evidence pointers, and emits cross-references for criteria shared across frameworks.

### Phase 4: Plan Risk Assessment

Selects an assessment depth tier (`basic`, `standard`, or `comprehensive`), which governs how strictly runtime and review gates enforce interaction behavior, announcement correctness, adaptive rendering, and faux-semantics failure classes (`basic` is advisory, `standard` ratchets on new or changed surfaces, and `comprehensive` blocks everywhere).
Enumerates plan-level risks such as audience scope versus tested coverage and automation-only coverage, records tradeoff decisions (`accept`, `mitigate`, `transfer`, or `reject`), and raises escalations to other planners. Capture coaching re-enters if discovery gaps surface.

### Phase 5: Impact and Evidence

Records evidence-register entries with a stable `id`, a `type`, a `sourceUri`, and a lifecycle `status`, and enumerates the surfaces and audiences affected by each control gap. Every gap closes the phase with either an evidence entry (`evidenceRegister`) or a deferred-mitigation record (`planRiskAssessment.deferredMitigations`) in `state.json`.
This phase also prepares the tradeoff log and work-item seeds that Phase 6 renders, links to RAI, SSSC, and Security Planner artifacts when present, and captures VPAT or EAA evidence references.

### Phase 6: Backlog Handoff

Renders Phase 5 outputs into dual-format Azure DevOps and GitHub backlog files, applies the review rubric, attaches autonomy tiers (default `supervised`), sanitizes content, and emits the planning CAUTION block. Azure DevOps items use `WI-A11Y-{NNN}` IDs under `.copilot-tracking/workitems/backlog/{project-slug}-a11y/`, and GitHub issues use `{{A11Y-TEMP-N}}` IDs under `.copilot-tracking/github-issues/discovery/{project-slug}-a11y/`. Apply reviewed handoffs using `/backlog mode=execute`.

## Outputs

| Artifact             | Description                                                                  |
|----------------------|------------------------------------------------------------------------------|
| Framework selections | The frameworks in scope, with conformance levels and disabled-bundle records |
| Control mappings     | Controls mapped to surfaces, each with a coverage status                     |
| Evidence register    | Stable-URI evidence records reusable by Security, SSSC, and RAI planners     |
| Tradeoff log         | Tradeoff decisions (`accept`, `mitigate`, `transfer`, `reject`) from Phase 4 |
| Backlog handoff      | Dual-format ADO and GitHub work items with autonomy tiers and disclaimer     |

State persists at `.copilot-tracking/accessibility/{project-slug}/state.json`, validated against `scripts/linting/schemas/accessibility-state.schema.json`.

## Cross-Planner Integration

Accessibility planning shares evidence and signals with `/security`, `/responsible-ai`, and `/supply-chain` through reference fields and a shared evidence-register shape.

| Outbound flow             | What is shared                                                                                                                                |
|---------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------|
| Accessibility -> Security | Evidence entries share the Security Planner evidence-register shape and cross-reference by stable `id` and `sourceUri`                        |
| Accessibility -> RAI      | Phase 4 raises a Responsible AI escalation and sets `raiPlanRef` when discovery flags AI-generated UI, alt text, or captions                  |
| Accessibility -> SSSC     | Phase 4 raises a Supply Chain escalation when VPAT or EAA evidence is required, and Phase 6 embeds cross-reference URIs through `ssscPlanRef` |

See [Cross-Planner Integration](../../getting-started/cross-planner-integration) for the full integration matrix, including inbound flows from RAI and Security planning.

## Related Files

| File type    | Location                                                                                                                                              |
|--------------|-------------------------------------------------------------------------------------------------------------------------------------------------------|
| Skill        | [`/accessibility` reference](../../reference/skills/accessibility) (`plugins/trust-and-safety/skills/accessibility/SKILL.md`)                         |
| State schema | `scripts/linting/schemas/accessibility-state.schema.json`                                                                                             |
| References   | `plugins/trust-and-safety/skills/accessibility/references/planning-identity.md`, `license-posture.md`, and on-demand files under `references/phases/` |

Per-phase guidance for framework selection, capture coaching, impact assessment, and backlog handoff loads on demand during `/accessibility mode=planning` without bulk-loading inactive frameworks.

## Next Steps

* [Accessibility Reviewer](accessibility-reviewer) for codebase profiling, scoped framework review, and method adequacy rules.
* [Accessibility Coverage Matrix](coverage-matrix) for criterion-by-surface-by-method coverage tracking and runtime probes.
* [Accessibility Planner Quickstart](../../getting-started/accessibility-planner) for a short guided walkthrough.
* [Cross-Planner Integration](../../getting-started/cross-planner-integration) for how planning skills share evidence and signals.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
