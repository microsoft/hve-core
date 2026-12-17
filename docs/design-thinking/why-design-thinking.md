# Why Design Thinking

Teams often build features that users never adopt. Requirements documents capture what stakeholders ask for, yet stated requests frequently mask deeper operational problems. Design Thinking closes that gap by grounding every product and engineering decision in observed user behavior before implementation starts.

## When to Use Design Thinking

Use `/design-thinking mode=coach` when:

* Requirements are unclear and stakeholders describe solutions ("build me a dashboard") rather than underlying problems ("operators miss equipment warnings between shifts").
* Multiple stakeholders hold conflicting priorities that require synthesis.
* The problem spans organizational boundaries, user roles, or physical environments.
* Adoption depends on how people actually work in context.

For well-understood engineering tasks with clear specifications, start directly in [RPI](../rpi/) with `/rpi phase=plan` or `/rpi phase=full`.

## The Space Model

Design Thinking organizes work into Problem, Solution, and Implementation spaces, each with distinct goals and fidelity bars.

Problem Space (Methods 1-3) focuses on understanding who you are solving for and what they need. Explore broadly and keep outputs rough.

Solution Space (Methods 4-6) generates and tests ideas at low fidelity to maximize learning before engineering investment. Scrappy prototypes invite candid feedback that polished mockups suppress.

Implementation Space (Methods 7-9) builds functional prototypes with real data, tests with real users, and refines based on evidence. Quality becomes functionally rigorous while visual polish remains secondary to correctness.

> [!IMPORTANT]
> Each space carries a deliberate fidelity bar. Producing polished output in the Problem Space or Solution Space wastes effort and discourages honest criticism.

## DT vs Traditional Requirements Gathering

| Aspect                  | Traditional Requirements     | Design Thinking                           |
|-------------------------|------------------------------|-------------------------------------------|
| Starting point          | Stakeholder wish list        | Observed user behavior and needs          |
| Evidence basis          | Stated preferences           | Multi-source research and observation     |
| Validation timing       | After implementation         | Continuously, at every space transition   |
| Prototype fidelity      | High-fidelity from the start | Lowest fidelity that tests the hypothesis |
| Stakeholder involvement | Beginning and end            | Throughout the process                    |
| Handling disagreement   | Escalation or compromise     | Synthesis through shared observation      |
| Output                  | Requirements document        | Validated problem statement + prototypes  |

## Relationship with RPI

Design Thinking and RPI handle different questions. Design Thinking determines what to build and why. RPI plans, implements, and reviews how to build it accurately in your codebase.

When a Design Thinking session reaches a space exit point, `/design-thinking mode=rpi-handoff` compiles validated findings, confidence markers, and stakeholder maps targeting `/rpi phase=research` (`handoff_target: "rpi:research"`):

* Problem Statement Complete (after Methods 1-3): `/rpi phase=research` uses validated problem framing to scope technical investigation.
* Concept Validated (after Methods 4-6): `/rpi phase=research` uses stakeholder-validated concepts and lo-fi constraint discoveries to scope feasibility research.
* Implementation Spec Ready (after Methods 7-9): `/rpi phase=research` uses functionally validated prototypes and test evidence for focused production-readiness research.

See [DT to RPI Integration](dt-rpi-integration) for the handoff contract and exit paths.

## Industry Applicability

`/design-thinking mode=coach` includes industry context templates that adjust vocabulary, constraints, and stakeholder archetypes without changing the underlying method structure:

* Energy
* Financial services
* Healthcare
* Manufacturing
* Nonprofit and social impact
* Pharmaceuticals and life sciences
* Professional services
* Public sector
* Retail and CPG

## Getting Started

Run `/design-thinking mode=coach` for project coaching (see [Design Thinking Coaching](dt-coach)), or run `/design-thinking mode=learn` to practice the curriculum first (see [Design Thinking Learning Curriculum](dt-learning-tutor)).

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
