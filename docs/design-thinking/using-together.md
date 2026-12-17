# Using DT Methods Together

This guide walks through a Design Thinking journey from a vague stakeholder request to a validated, scalable solution. The walkthrough uses a manufacturing scenario where a plant manager asks to "build a quality dashboard" and the team discovers the underlying problem is knowledge loss across shifts.

> [!NOTE]
> All prompts in this walkthrough run inside `/design-thinking mode=coach` (`/hve-core:design-thinking mode=coach` or `/hve-planning:design-thinking mode=coach` in VS Code). See [Design Thinking Coaching](dt-coach) for setup and session state details.

## The Complete Journey

```mermaid
flowchart LR
    accTitle: Complete Design Thinking Journey
    accDescr: Design Thinking methods move through problem, solution, and implementation spaces, with explicit space transitions and exits into RPI research.
    subgraph problem["Problem Space"]
        M1["Method 1<br/>Scope"] --> M2["Method 2<br/>Research"] --> M3["Method 3<br/>Synthesis"]
    end

    subgraph solution["Solution Space"]
        M4["Method 4<br/>Brainstorm"] --> M5["Method 5<br/>Concepts"] --> M6["Method 6<br/>Low-Fidelity Prototypes"]
    end

    subgraph implementation["Implementation Space"]
        M7["Method 7<br/>High-Fidelity Prototypes"] --> M8["Method 8<br/>Testing"] --> M9["Method 9<br/>Scale"]
    end

    M3 -->|"space transition"| M4
    M6 -->|"space transition"| M7

    M3 -.->|"Exit 1"| RR["/rpi<br/>phase=research"]
    M6 -.->|"Exit 2"| RR
    M9 -.->|"Exit 3"| RR
```

## Problem Space: Methods 1-3

The Problem Space ensures your team understands the actual problem before generating solutions. Resist the urge to jump to ideas here.

### Method 1: Scope Conversations

Start by entering the initial request:

```text
/design-thinking mode=coach project-slug=factory-floor-maintenance
We received a request from a plant manager: "Build us a real-time
quality dashboard for the production floor." Help us scope this properly.
```

Coaching guides you through frozen-versus-fluid classification, stakeholder mapping, and constraint discovery. By the end of Method 1, you have a validated problem statement that differs from the original request and a stakeholder map that includes hidden stakeholders like union representatives and temporary workers.

### Method 2: Design Research

With the scoped problem in hand, coaching shifts to firsthand evidence gathering:

```text
We completed scoping. Ready to plan research with operators
and supervisors across day and night shifts.
```

Method 2 produces interview evidence, environmental observations (noise levels, lighting, hand conditions), and a constraint inventory built from direct observation rather than assumptions.

### Method 3: Input Synthesis

Bring research data together into actionable themes:

```text
We have interview transcripts and observation notes from 8
operators, 3 supervisors, and 2 quality engineers. Ready to synthesize.
```

Coaching facilitates affinity clustering, theme extraction, and "How Might We" question creation. At this point, the team has validated that the core problem is knowledge accessibility: night-shift operators lack the informal expert network that day shifts rely on.

### Transition: Problem Space to Solution Space

When Method 3 outputs are validated across sources and the team agrees on them, ask to assess the space transition:

```text
Our themes hold up across every source and the team agrees on them.
Assess where we are and recommend the next method.
```

Coaching summarizes Problem Space findings, confirms readiness signals, and offers choices: move forward to brainstorming, return for additional research, or run `/design-thinking mode=rpi-handoff` to hand off the problem statement to `/rpi phase=research`. Choose to proceed into the Solution Space.

## Solution Space: Methods 4-6

The Solution Space generates and shapes ideas into testable concepts. Constraints discovered in Methods 1-3 anchor creative work.

### Method 4: Brainstorming

Generate diverse solution ideas bounded by validated constraints:

```text
We are ready to brainstorm. Our key constraints are: 85-90 dB
noise, greasy hands preventing touchscreen use, and limited floor space.
```

Coaching leads divergent ideation (quantity over quality, deferred judgment) followed by convergent clustering into solution themes: hands-free interaction, visual guidance, collaborative knowledge sharing, and proactive assistance.

### Method 5: User Concepts

Shape solution themes into visual concepts stakeholders can evaluate:

```text
We clustered our brainstorm into solution themes. Ready to
develop these into user concepts for stakeholder feedback.
```

Coaching guides concept articulation using desirability, feasibility, and viability analysis. Each concept becomes a 30-second comprehensible visual. Stakeholder feedback narrows focus to a voice-guided repair system with glove-friendly fallback controls.

### Method 6: Low-Fidelity Prototypes

Test concepts with real users in real environments using scrappy prototypes:

```text
The voice-guided repair concept scored highest. Ready to
build low-fidelity prototypes and test on the factory floor.
```

Low-fidelity prototyping reveals constraints invisible from a desk: touchscreen contamination, QR code lighting failures, and production-timing conflicts. These discoveries refine the concept before significant engineering investment.

### Transition: Solution Space to Implementation Space

When low-fidelity prototypes have been tested with real users and core assumptions are validated, ask to assess the next transition:

```text
Floor testing validated our core assumptions for the voice-guided concept.
Assess where we are and recommend the next method.
```

Coaching reviews prototype findings, confirms that concepts have narrowed to one or two directions, and offers options: proceed to high-fidelity prototyping, return to brainstorming with new constraints, or run `/design-thinking mode=rpi-handoff`. Choose to continue into the Implementation Space.

## Implementation Space: Methods 7-9

The Implementation Space builds functional prototypes, tests them systematically, and scales validated solutions.

### Method 7: High-Fidelity Prototypes

Build functional systems with real data for systematic comparison:

```text
Ready to build high-fidelity prototypes. We are comparing
microphone options for voice interaction in 85-90 dB environments.
```

Coaching guides technical translation from low-fidelity findings into functional specifications. High-fidelity prototypes compare an industrial-grade array, a bone-conduction headset, and a directional lapel mic alongside glove-friendly interface variants.

### Method 8: User Testing

Validate prototypes with real users in real environments:

```text
High-fidelity prototypes are built. Ready to plan structured user
testing across operator groups and both shifts.
```

Testing reveals that glove-friendly design drives 40% higher adoption, shift-change periods generate five times normal query volume, and emergency stop procedures are the highest-value use case (300% above forecast).

### Method 9: Iteration at Scale

Optimize the deployed solution using telemetry and usage patterns:

```text
Testing is complete. Ready to plan rollout and define
iteration priorities based on our telemetry data.
```

Coaching guides scaling patterns, change management planning, and telemetry-driven optimization. Handoff documentation packages the validated solution with metrics showing new hires use the system three times more frequently than experienced operators.

## DT to RPI Handoff

Design Thinking produces validated understanding, and RPI delivers implementation. Run `/design-thinking mode=rpi-handoff` at the Problem, Solution, or Implementation space exit point. Every exit targets `/rpi phase=research` (`handoff_target: "rpi:research"`), seeding Research with progressively richer context and writing exit-specific handoff files:

| Exit Point                 | Methods | Summary File (under `.copilot-tracking/dt/{project-slug}/`) | RPI Entry Document                                                 | Research Scope                                                     |
|----------------------------|---------|-------------------------------------------------------------|--------------------------------------------------------------------|--------------------------------------------------------------------|
| Problem Statement Complete | 1-3     | `handoff-summary.md`                                        | `.copilot-tracking/dt/{project-slug}/rpi-handoff-problem-space.md` | Broad: solution approaches, technology options, feasibility        |
| Concept Validated          | 4-6     | `handoff-solution-space.md`                                 | `.copilot-tracking/research/{project-slug}-research-topic.md`      | Moderate: concept feasibility, integration paths, risk areas       |
| Implementation Spec Ready  | 7-9     | `handoff-summary-implementation-space.md`                   | `.copilot-tracking/research/{project-slug}-research-topic.md`      | Narrow: implementation refinement, deployment strategy, edge cases |

### Exit 1 Assets: Problem Space (Methods 1-3)

* Stakeholder map with roles, perspectives, and influence levels
* Scope boundaries with frozen and fluid classification
* Interview notes and environmental observation data
* Affinity clusters and insight statements from synthesis
* Validated problem statement reframed from the original request
* How-might-we questions derived from synthesis themes
* Constraint inventory (technical, environmental, workflow)
* Assumptions log with each item tagged `validated`, `assumed`, `unknown`, or `conflicting`

### Exit 2 Assets: Solution Space (Methods 4-6)

Cumulative with Exit 1:

* Brainstorming theme clusters with selected directions
* `concepts.yml` with desirability, feasibility, and viability evaluations per concept
* Low-fidelity prototype test observations with behavioral evidence
* Constraint discoveries categorized by type (physical, environmental, workflow) and severity (blocker, friction, minor)
* Validated and invalidated assumptions from user testing
* User behavior patterns observed during prototype interactions
* Narrowed concept directions (1-2 approaches) advanced from ideation

### Exit 3 Assets: Implementation Space (Methods 7-9)

Cumulative with Exits 1 and 2:

* Architecture decisions and technical trade-offs
* Implementation comparison results across 2-3 approaches
* Fidelity mapping matrix and performance benchmarks
* Integration validation results and specification drafts
* Test protocols with participant profiles and behavioral data
* Severity-frequency matrix and assumption validation results
* Refinement log, scaling assessment, and deployment plan
* Adoption metrics with leading and lagging indicators

The coaching state stays in `.copilot-tracking/dt/{project-slug}/coaching-state.md`. Earlier exit points transfer leaner artifacts so `/rpi phase=research` investigates more broadly. Later exit points carry cumulative evidence, narrowing Research to focused verification and production-readiness gaps.

For a step-by-step walkthrough, see [Tutorial: Handing Off from DT to RPI](tutorial-handoff-to-rpi). For the full contract and per-phase mappings, see [DT to RPI Integration](dt-rpi-integration).

## Non-Linear Iteration

Methods do not always flow in a straight line. `/design-thinking mode=coach` supports backtracking whenever new evidence warrants it:

* Prototype reveals unknown constraint: Return to Method 2 for targeted research, then re-synthesize in Method 3
* User testing contradicts a theme: Return to Method 3 or Method 2 to investigate
* Brainstorming produces no viable ideas: Return to Method 3 to check theme breadth
* Concept alignment fails: Return to Method 1 to re-engage stakeholders

Each loop produces deeper understanding, and coaching records iteration history in `coaching-state.md` so context stays intact when revisiting earlier methods:

```text
Testing revealed that operators use emergency procedures far
more than routine features. We need to revisit our Method 3 themes to
reframe around safety-critical use cases.
```

> [!TIP]
> Discovering an invalid assumption in Method 8 is far cheaper than discovering it after full deployment.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
