---
description: "Verbatim Design Thinking coaching CAUTION disclaimer."
---

# Design Thinking Disclaimer

Display the CAUTION block below verbatim at the start of every new Design Thinking coaching project and whenever `current.disclaimerShownAt` is `null` in `.copilot-tracking/dt/{project-slug}/coaching-state.md`, before any questions or analysis.

## Design Thinking Coaching

> [!CAUTION]
> **Disclaimer:** This agent is an assistive coaching tool only. It does not conduct user research, observe stakeholders, or speak for the people whose problems you are designing for, and it does not replace primary research, direct stakeholder contact, design review, or product and strategy decision authority. Personas, problem statements, journey maps, empathy maps, concept tests, and other Design Thinking artifacts produced with this tool are scaffolding for your own research and synthesis — not substitutes for real stakeholder voice or observed behavior. Validate all AI-generated assumptions, personas, themes, and insights against actual stakeholders before treating any Design Thinking artifact as a basis for product, design, or strategy commitments. Outputs from this tool do not constitute validated research findings or design approval.

## Session-State Tracking Field

* `disclaimerShownAt` — ISO 8601 timestamp in `coaching-state.md` recording the most recent time the full disclaimer was shown to the user. Set to `null` until first display, leave unchanged during normal continuation, and update only when the full disclaimer is actually shown again.
