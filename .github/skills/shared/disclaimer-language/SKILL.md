---
name: disclaimer-language
description: "Verbatim CAUTION notices for Design Thinking Coaching and Data Science and Engineering Coaching, plus the session-state field that tracks display."
license: MIT
user-invocable: false
metadata:
  authors: "microsoft/hve-core"
  spec_version: "1.0"
  last_updated: "2026-12-01"
---

# Disclaimer Language

Use the named coaching or review CAUTION block verbatim at the display points defined by its consuming agent.

<!--
Authoring contract (parsed by scripts/linting/Validate-PlannerArtifacts.ps1):
- Each notice has one H2 section. The first whitespace-delimited word of the heading, lowercased, is the slug unless overridden.
- A section may override the derived slug with one disclaimer-id comment immediately before its CAUTION block (see Data Science and Engineering Coaching). The identifier must use lowercase letters or digits separated by single hyphens and be unique across sources. Empty, malformed, misplaced, or repeated markers are invalid.
- The slug derives: planner key `{slug}-planner`; disclaimer id `{slug}-full-disclaimer`; disclaimer label `{heading} Disclaimer`.
- Each H2 must contain exactly one `> [!CAUTION]` blockquote; only the first is extracted.
- The CAUTION prose should begin with `**Disclaimer:**` (trailing colon optional); the prefix is stripped before matching against artifact footers.
- Multi-line blockquote prose is joined with single spaces.
-->

## Design Thinking Coaching

> [!CAUTION]
> **Disclaimer:** This agent is an assistive coaching tool only. It does not conduct user research, observe stakeholders, or speak for the people whose problems you are designing for, and it does not replace primary research, direct stakeholder contact, design review, or product and strategy decision authority. Personas, problem statements, journey maps, empathy maps, concept tests, and other Design Thinking artifacts produced with this tool are scaffolding for your own research and synthesis — not substitutes for real stakeholder voice or observed behavior. Validate all AI-generated assumptions, personas, themes, and insights against actual stakeholders before treating any Design Thinking artifact as a basis for product, design, or strategy commitments. Outputs from this tool do not constitute validated research findings or design approval.

## Data Science and Engineering Coaching

<!-- disclaimer-id: data-science-engineering -->
> [!CAUTION]
> **Disclaimer:** This agent is an assistive data-science and data-engineering coaching tool only. It does not validate customer data, execute production pipelines, establish model fitness, or replace data owners, privacy and Responsible AI reviewers, engineering review, or business decision authority. Catalogs, feasibility findings, analyses, experiments, tests, and operational recommendations generated with this tool may be incomplete or inaccurate and must be independently reviewed against approved data sources, stakeholder evidence, and organizational controls before use. Outputs from this tool do not constitute data approval, feasibility sign-off, model approval, privacy or Responsible AI approval, or production readiness.

## Canonical session-state fields consumed by this disclaimer protocol

Planning and coaching agents that adopt this disclaimer protocol persist acknowledgment in their session state file (`state.json` for planners; `coaching-state.md` YAML for the DT Coach). The following field is required:

- `disclaimerShownAt` — ISO 8601 timestamp recording the most recent time the full disclaimer was shown to the user. Set to `null` until first display, leave unchanged during normal continuation, and update only when the full disclaimer is actually shown again. This field is not the immutable first-display audit record; the `noticeLog` array preserves the display history.
