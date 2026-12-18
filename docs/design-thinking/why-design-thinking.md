# Why Design Thinking

A feature request can miss the problem people face. Observe their work before choosing a solution so product and engineering decisions reflect real needs and constraints.

## When to Use Design Thinking

Use `/design-thinking mode=coach` when:

* Requirements are unclear and stakeholders ask for a feature ("build me a dashboard") before validating the underlying problem ("operators miss equipment warnings between shifts").
* Stakeholders disagree on priorities or definitions of success.
* The problem crosses teams, user roles, or physical environments.
* Adoption depends on how people actually work in context.

For well-understood engineering tasks with clear specifications, start directly in [RPI](../rpi/) with `/rpi phase=plan` or `/rpi phase=full`.

## The Space Model

Design Thinking organizes work into Problem, Solution, and Implementation spaces.

Problem Space (Methods 1-3) observes how people work and defines the problem before choosing a solution. Keep outputs rough.

Solution Space (Methods 4-6) tests ideas with simple prototypes before engineering begins. Rough prototypes invite candid feedback that polished mockups suppress.

Implementation Space (Methods 7-9) tests a working version with real data, validates it with users, and tracks adoption in production. Focus on working behavior rather than visual polish.

> [!IMPORTANT]
> Keep early outputs rough. Polished mockups in the Problem or Solution Space waste effort and discourage candid feedback.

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

Design Thinking clarifies what to build and why. Use the findings to plan, implement, and review the change in RPI.

At a space boundary, run `/design-thinking mode=rpi-handoff` to prepare findings, confidence markers, and stakeholder maps for `/rpi phase=research` (`handoff_target: "rpi:research"`):

* Problem Statement Complete (after Methods 1-3): `/rpi phase=research` starts with the validated problem statement.
* Concept Validated (after Methods 4-6): `/rpi phase=research` adds the tested concept and discovered constraints.
* Implementation Spec Ready (after Method 7, plus user testing and rollout evidence if you completed Methods 8 and 9): `/rpi phase=research` focuses on production readiness and open technical gaps.

See [DT to RPI Integration](dt-rpi-integration) for the handoff contract and exit paths.

## Industry Applicability

`/design-thinking mode=coach` includes industry templates that adjust vocabulary, constraints, and stakeholder roles while keeping the same method structure:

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
