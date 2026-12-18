# Design Thinking Guide

Use `/design-thinking` to work through a project (`mode=coach`), practice a method (`mode=learn`), export a board (`mode=export`), generate customer cards (`mode=customer-cards`), or prepare an RPI handoff (`mode=rpi-handoff`).
In Copilot CLI (or with a repository copy in VS Code), invoke `/design-thinking` directly.
In VS Code with a plugin installed, add the plugin prefix: `/hve-core:design-thinking` for All (`hve-core`) or `/hve-planning:design-thinking` for `hve-planning`.

## Why Use Design Thinking

Teams can build the requested feature and still miss the problem people face. Design Thinking grounds scoping, ideation, and prototyping in observed user behavior and operational constraints before engineering begins.

* Uncovers the real problem behind initial feature requests.
* Tests concepts with stakeholders before committing to implementation.
* Prepares structured handoffs for `/rpi phase=research` in [RPI workflows](../rpi/).
* Adapts vocabulary and stakeholder roles across industries such as manufacturing, healthcare, energy, financial services, and public sector.

See [Why Design Thinking](why-design-thinking) for the full rationale and comparison with traditional requirements gathering.

## Design Thinking Flow

```mermaid
flowchart LR
    accTitle: Design Thinking Method Progression
    accDescr: Design Thinking methods progress through problem, solution, and implementation spaces, with exit points into RPI research and a return path when assumptions need revision.
    subgraph problem["Problem Space (rough / exploratory)"]
        M1["1 · Scope<br/>Conversations"] --> M2["2 · Design<br/>Research"] --> M3["3 · Input<br/>Synthesis"]
    end

    subgraph solution["Solution Space (scrappy / concept-grade)"]
        M4["4 · Brain-<br/>storming"] --> M5["5 · User<br/>Concepts"] --> M6["6 · Low-<br/>Fidelity<br/>Prototypes"]
    end

    subgraph implementation["Implementation Space (functionally rigorous)"]
        M7["7 · High-<br/>Fidelity<br/>Prototypes"] --> M8["8 · User<br/>Testing"] --> M9["9 · Iteration<br/>at Scale"]
    end

    M3 --> M4
    M6 --> M7

    M3 -.->|"Exit 1 · problem statement"| RR["/rpi phase=research"]
    M6 -.->|"Exit 2 · validated concept"| RR
    M9 -.->|"Exit 3 · implementation spec"| RR

    RR -.->|"return signal"| M1
```

Each exit point produces a handoff summary with confidence markers and a self-contained RPI entry document. The RPI workflow can also return work to `/design-thinking mode=coach` when assumptions need revision. See [DT to RPI Integration](dt-rpi-integration) for details.

## The Design Thinking Spaces

Design Thinking groups work into Problem, Solution, and Implementation spaces.

### Problem Space (Methods 1-3)

Observe how people work and interview them about the problem. Keep outputs rough and exploratory.

* [Method 1: Scope Conversations](method-01-scope-conversations) defines scope boundaries, stakeholders, and constraints
* [Method 2: Design Research](method-02-design-research) gathers firsthand interviews and workplace observations
* [Method 3: Input Synthesis](method-03-input-synthesis) turns observations into evidence-backed themes and problem statements

### Solution Space (Methods 4-6)

Group ideas and ask stakeholders which ones to test. Try rough prototypes where people work.

* [Method 4: Brainstorming](method-04-brainstorming) generates ideas and groups them by approach
* [Method 5: User Concepts](method-05-user-concepts) turns themes into concepts stakeholders can evaluate
* [Method 6: Low-Fidelity Prototypes](method-06-lofi-prototypes) tests rough prototypes in real environments to surface constraints

### Implementation Space (Methods 7-9)

Build working prototypes, test a working version before rollout, and track adoption in production.

* [Method 7: High-Fidelity Prototypes](method-07-hifi-prototypes) proves technical feasibility with real data
* [Method 8: User Testing](method-08-test-validate) gathers behavioral evidence for go, iterate, or revisit decisions
* [Method 9: Iteration at Scale](method-09-iteration-at-scale) sets up telemetry-driven refinement and rollout plans

## Method Overview

| Method | Name                     | Space          | Key Output                  |
|--------|--------------------------|----------------|-----------------------------|
| 1      | Scope Conversations      | Problem        | Validated problem scope     |
| 2      | Design Research          | Problem        | Stakeholder insights        |
| 3      | Input Synthesis          | Problem        | Problem statement           |
| 4      | Brainstorming            | Solution       | Idea clusters               |
| 5      | User Concepts            | Solution       | Visual concept boards       |
| 6      | Low-Fidelity Prototypes  | Solution       | Scrappy prototypes          |
| 7      | High-Fidelity Prototypes | Implementation | Functional prototypes       |
| 8      | User Testing             | Implementation | Validated designs           |
| 9      | Iteration at Scale       | Implementation | Deployment-ready refinement |

## Getting Started

Run `/design-thinking mode=coach` to start a guided Design Thinking project. See the [Design Thinking Coaching guide](dt-coach) for session state, method navigation, and Think/Speak/Empower conventions.

To study the framework before running a live project, run `/design-thinking mode=learn`. See the [Design Thinking Learning Curriculum guide](dt-learning-tutor).

## Integration with RPI

Use `/design-thinking mode=rpi-handoff` to prepare findings for `/rpi phase=research` (`handoff_target: "rpi:research"`). Downstream `/rpi phase=plan`, `/rpi phase=implement`, and `/rpi phase=review` consume the resulting context.

* [Tutorial: Handing Off from DT to RPI](tutorial-handoff-to-rpi): Step-by-step walkthrough using the manufacturing scenario
* [DT to RPI Integration](dt-rpi-integration): Contract fields, exit-specific file paths, per-phase mappings, and confidence markers
* [Export DT Artifacts to Figma](figma-export): Optional FigJam and Figma Design export with `/design-thinking mode=export`

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
