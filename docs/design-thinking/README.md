# Design Thinking Guide

Design Thinking is a framework for human-centered design across Problem, Solution, and Implementation spaces.
The unified `/design-thinking` skill guides you through project coaching (`mode=coach`), curriculum learning (`mode=learn`), collaborative board export (`mode=export`), customer-card slide YAML (`mode=customer-cards`), and RPI handoffs (`mode=rpi-handoff`).
In Copilot CLI (or with a repository copy in VS Code), invoke `/design-thinking` directly.
In VS Code with a plugin installed, add the plugin prefix: `/hve-core:design-thinking` for All (`hve-core`) or `/hve-planning:design-thinking` for `hve-planning`.

## Why Use Design Thinking

Projects stall when teams build the requested feature before validating the underlying user problem. Design Thinking keeps user behavior and operational constraints at the center of scoping, ideation, and prototyping before full engineering investment begins.

* Surfaces the real problem behind initial solution requests.
* Validates concepts with stakeholders before committing to implementation.
* Produces structured handoff artifacts that enter [RPI workflows](../rpi/) through `/rpi phase=research`.
* Adapts vocabulary and stakeholder archetypes across domains including manufacturing, healthcare, energy, financial services, and public sector.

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

Design Thinking organizes work into Problem, Solution, and Implementation spaces, each with a distinct purpose and fidelity bar.

### Problem Space (Methods 1-3)

Understand who you are solving for and what they actually need. Outputs stay rough and exploratory.

* [Method 1: Scope Conversations](method-01-scope-conversations) discovers real problems behind solution requests
* [Method 2: Design Research](method-02-design-research) gathers firsthand stakeholder interviews and environmental observations
* [Method 3: Input Synthesis](method-03-input-synthesis) turns raw observations into evidence-backed themes and problem statements

### Solution Space (Methods 4-6)

Generate and validate ideas at low fidelity. Outputs stay scrappy and concept-grade, and visual polish is discouraged.

* [Method 4: Brainstorming](method-04-brainstorming) runs divergent ideation and convergent clustering on validated problems
* [Method 5: User Concepts](method-05-user-concepts) articulates concept options for stakeholder alignment
* [Method 6: Low-Fidelity Prototypes](method-06-lofi-prototypes) tests scrappy prototypes in real environments to surface constraints

### Implementation Space (Methods 7-9)

Build functional prototypes, test with users, and scale. Outputs stay functionally rigorous without premature visual polish.

* [Method 7: High-Fidelity Prototypes](method-07-hifi-prototypes) proves technical feasibility under real conditions
* [Method 8: User Testing](method-08-test-validate) gathers behavioral evidence for go, iterate, or revisit decisions
* [Method 9: Iteration at Scale](method-09-iteration-at-scale) establishes telemetry-driven refinement and rollout plans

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

Design Thinking outputs feed into the [RPI](../rpi/) pipeline via `/design-thinking mode=rpi-handoff`. Every space exit compiles a handoff targeting `/rpi phase=research` (`handoff_target: "rpi:research"`), and downstream `/rpi phase=plan`, `/rpi phase=implement`, and `/rpi phase=review` consume the resulting context.

* [Tutorial: Handing Off from DT to RPI](tutorial-handoff-to-rpi): Step-by-step walkthrough using the manufacturing scenario
* [DT to RPI Integration](dt-rpi-integration): Contract fields, exit-specific file paths, per-phase mappings, and confidence markers
* [Export DT Artifacts to Figma](figma-export): Optional FigJam and Figma Design export with `/design-thinking mode=export`

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
