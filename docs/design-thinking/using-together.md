# Using DT Methods Together

A plant manager asks for a quality dashboard. This walkthrough follows the project through Design Thinking and shows how the team discovers that the real problem is knowledge loss across shifts.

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

Observe how people work before choosing a solution.

### Method 1: Scope Conversations

Start with the original request:

```text
/design-thinking mode=coach project-slug=factory-floor-maintenance
We received a request from a plant manager: "Build us a real-time
quality dashboard for the production floor." Help us scope this properly.
```

Coaching helps you classify frozen and fluid constraints, map stakeholders, and define scope. Include union representatives and temporary workers when defining scope alongside managers and operators.

### Method 2: Design Research

With scope defined, gather firsthand evidence:

```text
We completed scoping. Ready to plan research with operators
and supervisors across day and night shifts.
```

Method 2 produces interview notes, workplace observations (noise levels, lighting, hand conditions), and constraints from direct observation.

### Method 3: Input Synthesis

Bring research observations together into themes:

```text
We have interview transcripts and observation notes from 8
operators, 3 supervisors, and 2 quality engineers. Ready to synthesize.
```

Coaching guides affinity clustering, theme extraction, and "How Might We" questions. Interviews reveal that night-shift operators cannot reach the experts available during the day.

### Transition: Problem Space to Solution Space

When Method 3 themes hold up across sources and the team agrees on the problem, ask to check the space transition:

```text
Our themes hold up across every source and the team agrees on them.
Assess where we are and recommend the next method.
```

Coaching summarizes Problem Space findings, checks readiness signals, and offers options: move to brainstorming, run more research, or run `/design-thinking mode=rpi-handoff` for `/rpi phase=research`. Choose to move into the Solution Space.

## Solution Space: Methods 4-6

Generate ideas and test rough prototypes bounded by the constraints discovered in Methods 1-3.

### Method 4: Brainstorming

Generate ideas within validated constraints:

```text
We are ready to brainstorm. Our key constraints are: 85-90 dB
noise, greasy hands preventing touchscreen use, and limited floor space.
```

Group ideas after brainstorming into distinct directions: hands-free interaction, visual guidance, shift knowledge sharing, and proactive alerts.

### Method 5: User Concepts

Turn themes into concepts stakeholders can evaluate:

```text
We clustered our brainstorm into solution themes. Ready to
develop these into user concepts for stakeholder feedback.
```

Coaching guides concept articulation and desirability, feasibility, and viability checks so someone outside the team can understand each concept in 30 seconds. Stakeholders choose voice guidance with controls operators can use in gloves.

### Method 6: Low-Fidelity Prototypes

Test rough prototypes where operators work:

```text
The voice-guided repair concept scored highest. Ready to
build low-fidelity prototypes and test on the factory floor.
```

Dirty touchscreens, poor lighting, and shift schedules narrow the options before engineering work begins.

### Transition: Solution Space to Implementation Space

When floor testing validates core assumptions, ask to check the next transition:

```text
Floor testing validated our core assumptions for the voice-guided concept.
Assess where we are and recommend the next method.
```

Coaching checks prototype findings and offers options: build high-fidelity prototypes, return to brainstorming with new constraints, or run `/design-thinking mode=rpi-handoff`. Choose to move into the Implementation Space.

## Implementation Space: Methods 7-9

Build working prototypes, test them under normal conditions, and plan rollout.

### Method 7: High-Fidelity Prototypes

Build working prototypes with real data:

```text
Ready to build high-fidelity prototypes. We are comparing
microphone options for voice interaction in 85-90 dB environments.
```

Compare the microphone array, bone-conduction headset, and directional lapel microphone on the factory floor alongside glove-friendly fallback controls.

### Method 8: User Testing

Test the working prototype with operators under normal conditions:

```text
High-fidelity prototypes are built. Ready to plan structured user
testing across operator groups and both shifts.
```

Testing shows that glove-friendly controls drive 40% higher adoption, shift-change periods generate five times normal query volume, and emergency stop procedures are the highest-value use case (300% above forecast).

### Method 9: Iteration at Scale

Plan rollout and telemetry-driven updates:

```text
Testing is complete. Ready to plan rollout and define
iteration priorities based on our telemetry data.
```

Coaching guides rollout planning, training, and telemetry. New hires use the system three times as often as experienced operators. Include that finding and the evidence from earlier exits in the handoff.

## DT to RPI Handoff

At a space boundary, run `/design-thinking mode=rpi-handoff` to prepare findings for `/rpi phase=research` (`handoff_target: "rpi:research"`):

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

Include Exit 1 assets plus:

* Brainstorming theme clusters with selected directions
* `concepts.yml` with desirability, feasibility, and viability evaluations per concept
* Low-fidelity prototype test observations with behavioral evidence
* Constraint discoveries categorized by type (physical, environmental, workflow) and severity (blocker, friction, minor)
* Validated and invalidated assumptions from user testing
* User behavior patterns observed during prototype interactions
* Narrowed concept directions (1-2 approaches) advanced from ideation

### Exit 3 Assets: Implementation Space (Methods 7-9)

Include evidence from Exits 1 and 2 plus:

* Architecture decisions and technical trade-offs
* Implementation comparison results across 2-3 approaches
* Fidelity mapping matrix and performance benchmarks
* Integration validation results and specification drafts
* Test protocols with participant profiles and behavioral data
* Severity-frequency matrix and assumption validation results
* Refinement log, scaling assessment, and deployment plan
* Adoption metrics with leading and lagging indicators

Record decisions in `.copilot-tracking/dt/{project-slug}/coaching-state.md`. Earlier exits transfer leaner artifacts so `/rpi phase=research` investigates more broadly, while later exits carry earlier evidence and narrow Research to remaining technical and rollout questions.

For a step-by-step walkthrough, see [Tutorial: Handing Off from DT to RPI](tutorial-handoff-to-rpi). For the full contract and per-phase mappings, see [DT to RPI Integration](dt-rpi-integration).

## Non-Linear Iteration

Return to earlier methods in `/design-thinking mode=coach` whenever new evidence changes an assumption:

* Prototype reveals unknown constraint: Return to Method 2 for targeted research, then re-synthesize in Method 3
* User testing contradicts a theme: Return to Method 3 or Method 2 to investigate
* Brainstorming produces no viable ideas: Return to Method 3 to check theme breadth
* Concept alignment fails: Return to Method 1 to re-engage stakeholders

Record decisions and iteration history in `coaching-state.md` so context stays intact when revisiting earlier methods:

```text
Testing revealed that operators use emergency procedures far
more than routine features. We need to revisit our Method 3 themes to
reframe around safety-critical use cases.
```

> [!TIP]
> Catching a wrong assumption in Method 8 costs less than discovering it after rollout.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
