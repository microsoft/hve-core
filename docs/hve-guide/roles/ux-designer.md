---
title: UX Designer
description: Design Thinking coaching, user research, and prototyping workflows for UX Designers
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
keywords:
  - ux designer
  - design thinking
  - prototyping
  - user research
estimated_reading_time: 10
---

HVE Core provides consolidated skills tailored to UX design workflows: `/design-thinking` for the nine-method Design Thinking progression, `/ux-design` for focused UX coaching moments and evidence-labelled artifacts, and `/accessibility` for inclusion and conformance planning.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-planning`, `hve-trust-and-safety`, and `hve-base`) in VS Code or Copilot CLI.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Coaches teams through all nine Design Thinking methods from scope conversations to iteration at scale with `/design-thinking mode=coach`
2. Teaches the nine-module Design Thinking curriculum with `/design-thinking mode=learn`
3. Exports Design Thinking artifacts to FigJam or Figma Design with `/design-thinking mode=export` and hands off validated outputs to RPI with `/design-thinking mode=rpi-handoff`
4. Coaches focused UX moments (problem framing, design critique, stakeholder advocacy) and builds evidence-labelled UX artifacts (user needs, journeys, surface structure, concept-stage inclusion, engineering handoff) with `/ux-design`
5. Plans and verifies accessibility across WCAG 2.2, ARIA APG, COGA, Section 508, and EN 301 549 with `/accessibility`

## Your Lifecycle Stages

> [!NOTE]
> UX Designers primarily operate in these lifecycle stages:
>
> Discovery: Scope conversations, design research, and input synthesis (Methods 1-3)
> Design: Brainstorming and user concepts (Methods 4-5)
> Prototype: Lo-fi prototyping and constraint discovery (Method 6)
> Test: Hi-fi prototypes and user testing (Methods 7-8)
> Iterate: Iteration at scale with telemetry-driven optimization (Method 9)

## Stage Walkthrough

1. Discovery. Start with `/design-thinking mode=coach` to run scope conversations (Method 1), design research (Method 2), and input synthesis (Method 3), or use `/ux-design mode=artifact op=frame-needs` for focused user-needs framing outside the nine-method progression.
2. Design. Continue with `/design-thinking mode=coach` for brainstorming (Method 4) and user concepts (Method 5), or use `/ux-design mode=artifact op=sketch-structure` and `op=decide-inclusion`.
3. Prototype. Build lo-fi prototypes (Method 6) with `/design-thinking mode=coach`, testing prototypes with real users and documenting constraint discoveries.
4. Test. Transition to hi-fi prototypes (Method 7) and user testing (Method 8), pairing with `/accessibility mode=review` and `/ux-design mode=coach moment=critique`.
5. Iterate. Deploy at scale (Method 9) with telemetry-driven optimization and hand off validated spaces with `/design-thinking mode=rpi-handoff` or `/ux-design mode=artifact op=prepare-handoff`.

## Starter Prompts

```text
/design-thinking mode=coach Start a new Design Thinking project for improving
the developer onboarding experience. Begin with scope conversations to identify
stakeholders and validate the problem statement.
```

```text
/design-thinking mode=coach method=2 I have completed scope conversations and
have a validated problem statement. Help me plan interviews with 5 developer
personas across junior, mid-level, and senior experience bands.
```

```text
/design-thinking mode=coach method=3 Synthesize the research findings from my 8
interviews. Identify themes, create an affinity diagram, and generate How Might
We questions that bridge the problem space to solution space.
```

```text
/ux-design mode=coach moment=critique Review our onboarding wireframe flow for
information hierarchy, interaction friction, and concept-stage accessibility
risks.
```

## Key Skills and Workflows

| Skill             | How to Invoke                                                             | Purpose                                                                     | Docs                                                          |
|-------------------|---------------------------------------------------------------------------|-----------------------------------------------------------------------------|---------------------------------------------------------------|
| `design-thinking` | `/design-thinking mode=coach\|learn\|export\|customer-cards\|rpi-handoff` | Nine-method Design Thinking coaching, curriculum, Figma export, RPI handoff | [DT Coach](../../design-thinking/dt-coach)                    |
| `ux-design`       | `/ux-design mode=coach\|artifact`                                         | Focused UX coaching moments and evidence-labelled UX artifacts              | [UX Design](../../reference/skills/design-thinking/ux-design) |
| `accessibility`   | `/accessibility mode=planning\|review\|coverage\|probe\|verify-intent`    | WCAG, ARIA, COGA, and Section 508 planning and verification                 | [Accessibility](../../reference/skills/accessibility/)        |
| `rpi`             | `/rpi phase=research`                                                     | Deep technical and market research                                          | [RPI workflow](../../rpi/)                                    |

## Tips

| Do                                                                  | Don't                                                          |
|---------------------------------------------------------------------|----------------------------------------------------------------|
| Complete each DT method before progressing to the next              | Skip methods without validating readiness signals              |
| Test prototypes with real users, not only team members              | Treat internal reviews as user validation                      |
| Use `/design-thinking mode=learn` to study methods before coaching  | Start coaching a real project without understanding methods    |
| Use `/ux-design` when you need a single UX artifact without full DT | Force a full nine-method sequence for a single critique moment |
| Document constraint discoveries from every prototype round          | Discard prototype feedback that contradicts your hypothesis    |

## Related Roles

* UX Designer + Engineer: Design Thinking and UX handoff outputs feed directly into RPI implementation workflows. Validated concepts from Method 5 become requirements for engineering sprints. See the [Engineer Guide](engineer).
* UX Designer + TPM: Scope conversations (Method 1) align with TPM stakeholder management. BRD creation benefits from DT-validated problem statements. See the [TPM Guide](tpm).
* UX Designer + BPM: User-centered design insights inform business program decisions. DT research findings strengthen BRD business justifications. See the [Business Program Manager Guide](business-program-manager).

## Next Steps

> [!TIP]
> Learn Design Thinking methods: [Design Thinking Overview](../../design-thinking/)
> Try the DT learning curriculum: [DT Learning Tutor](../../design-thinking/dt-learning-tutor)
> See how your stages connect: [AI-Assisted Project Lifecycle](../lifecycle/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
