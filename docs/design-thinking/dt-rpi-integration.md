# DT to RPI Integration

Design Thinking and RPI connect through structured handoff artifacts created by `/design-thinking mode=rpi-handoff`. When a coaching session reaches a space boundary, it compiles validated findings, confidence markers, and stakeholder maps targeting `/rpi phase=research` (`handoff_target: "rpi:research"`), and downstream `/rpi` phases consume the resulting context.

## Handoff Pipeline Overview

```mermaid
flowchart TD
  accTitle: Design Thinking to RPI Handoff Pipeline
  accDescr: Exit points from the problem, solution, and implementation spaces feed RPI research, planning, implementation, and review, with a return path for revising assumptions.
    DT["/design-thinking mode=coach"]

    subgraph problem["Problem Space"]
        M13["Methods 1-3<br/>Scope · Research · Synthesis"]
    end

    subgraph solution["Solution Space"]
        M46["Methods 4-6<br/>Brainstorm · Concepts · Low-Fidelity Prototypes"]
    end

    subgraph implementation["Implementation Space"]
        M79["Methods 7-9<br/>High-Fidelity Prototypes · Testing · Iteration"]
    end

    DT --> M13 --> M46 --> M79

    M13 -.->|"Exit 1 · problem statement complete"| RR["/rpi phase=research"]
    M46 -.->|"Exit 2 · concept validated"| RR
    M79 -.->|"Exit 3 · implementation spec ready"| RR

    RR --> RP["/rpi phase=plan"] --> RI["/rpi phase=implement"] --> RV["/rpi phase=review"]
    RR -.->|"return when DT assumptions need revision"| DT
```

Each exit point produces a handoff summary carrying the contract fields (`exit_point`, `dt_method`, `dt_space`, `handoff_target`, `date`, `artifacts`, `constraints`, and `assumptions`, plus `tier` for Implementation Space exits). Every exit sets `handoff_target: "rpi:research"` so `/rpi phase=research` validates technical feasibility and remaining unknowns before planning begins:

```yaml
exit_point: "implementation-spec-ready"
dt_method: 9
dt_space: "implementation"
handoff_target: "rpi:research"
date: "2026-06-26"
tier: "comprehensive"

artifacts:
  - path: ".copilot-tracking/dt/{project-slug}/method-09-iteration-at-scale.md"
    type: "iteration-summary"
    confidence: validated

constraints:
  - description: "The rollout must fit existing deployment windows"
    source: "stakeholder-review"
    confidence: assumed

assumptions:
  - description: "Support staff can monitor the pilot environment"
    confidence: unknown
    impact: "high"
```

## Exit-Specific Artifact Paths

Coaching state stays in `.copilot-tracking/dt/{project-slug}/coaching-state.md`, while each space exit writes a distinct summary file and RPI entry document:

| Space Exit          | Methods | Handoff Summary File                                                          | RPI Entry Document                                                 |
|---------------------|---------|-------------------------------------------------------------------------------|--------------------------------------------------------------------|
| Problem Space Exit  | 1-3     | `.copilot-tracking/dt/{project-slug}/handoff-summary.md`                      | `.copilot-tracking/dt/{project-slug}/rpi-handoff-problem-space.md` |
| Solution Space Exit | 4-6     | `.copilot-tracking/dt/{project-slug}/handoff-solution-space.md`               | `.copilot-tracking/research/{project-slug}-research-topic.md`      |
| Implementation Exit | 7-9     | `.copilot-tracking/dt/{project-slug}/handoff-summary-implementation-space.md` | `.copilot-tracking/research/{project-slug}-research-topic.md`      |

Implementation Space exits also record a `tier` based on completed methods (`guided` for Method 7 only, `structured` for Methods 7-8, and `comprehensive` for Methods 7-9).

## Subagent Handoff Workflow

When `/design-thinking mode=rpi-handoff` runs, it can dispatch assessment, compilation, and validation subagents to verify readiness signals, compile the handoff payload against the contract schema, and validate the generated RPI entry document before `/rpi phase=research` consumes it. At Method 5b, the workflow can also generate image prompts to express concept directions visually for stakeholder review.

## Exit Points

### Problem Statement Complete (Methods 1-3 to `/rpi phase=research`)

After completing Scope Conversations, Design Research, and Input Synthesis, the team holds a validated problem statement backed by multi-source evidence. `/rpi phase=research` uses this framing to:

* Scope technical research around stakeholder-validated needs rather than assumed requirements
* Treat `assumed` items as verification targets
* Treat `unknown` items as primary research targets
* Investigate from each stakeholder perspective identified in the handoff

### Concept Validated (Methods 4-6 to `/rpi phase=research`)

After Brainstorming, User Concepts, and Low-Fidelity Prototypes, the team holds a stakeholder-validated concept with known constraints. `/rpi phase=research` receives these richer artifacts to:

* Validate the narrowed solution directions through technical investigation
* Resolve constraints marked `assumed` or `unknown` from low-fidelity prototype testing
* Assess feasibility of tested concepts across stakeholder perspectives
* Investigate integration and scaling concerns before planning begins

### Implementation Spec Ready (Methods 7-9 to `/rpi phase=research`)

After High-Fidelity Prototypes, User Testing, and optional Iteration at Scale, the team holds functionally validated specifications. `/rpi phase=research` receives the cumulative lineage to:

* Investigate production readiness, scaling gaps, and integration concerns
* Verify items where testing evidence was limited or conflicting
* Assess whether architecture decisions hold under production constraints
* Narrow research scope significantly because extensive DT validation already occurred

## Per-Phase Input Mapping

Each RPI phase applies DT-specific adjustments when consuming the handoff evidence.

### `/rpi phase=research`

| Standard Behavior               | DT-Informed Behavior                                 |
|---------------------------------|------------------------------------------------------|
| Technical feasibility focus     | Stakeholder impact and technical feasibility         |
| Single-perspective analysis     | Multi-stakeholder analysis across roles and contexts |
| Binary findings (works/doesn't) | Quality-marked findings (validated/assumed/unknown)  |
| Forward-only to planning        | May return to DT coaching when findings warrant it   |

When research reveals that the DT problem statement needs revision, fundamental assumptions are invalidated, or unrepresented stakeholders emerge, `/rpi phase=research` recommends returning to `/design-thinking mode=coach` rather than proceeding to planning.

Source: direct from DT handoff.

### `/rpi phase=plan`

| Standard Behavior               | DT-Informed Behavior                                        |
|---------------------------------|-------------------------------------------------------------|
| Production-quality deliverables | Space-appropriate fidelity (rough/scrappy/functional)       |
| Linear phase execution          | Iteration-aware phases with return paths to earlier methods |
| Technical success criteria      | Stakeholder-segmented success criteria                      |
| Forward-only validation         | Validation incorporating DT coaching return triggers        |

Plans include a DT Reconnection phase that assesses whether findings warrant returning to `/design-thinking mode=coach` before downstream implementation.

Source: indirect, via the upstream `/rpi phase=research` output.

### `/rpi phase=implement`

| Standard Behavior            | DT-Informed Behavior                                        |
|------------------------------|-------------------------------------------------------------|
| Production-quality code      | Space-appropriate fidelity                                  |
| Complete feature delivery    | Constraint-validated scope matching DT prototype specs      |
| Technical correctness focus  | Stakeholder experience validation alongside correctness     |
| Full polish and optimization | Anti-polish: functional core without premature optimization |

Implementation enforces fidelity constraints from the originating DT space and references DT artifact paths in change evidence.

Source: indirect, through the upstream `/rpi phase=research` and `/rpi phase=plan` artifacts.

### `/rpi phase=review`

| Standard Behavior        | DT-Informed Behavior                              |
|--------------------------|---------------------------------------------------|
| Code correctness focus   | Coaching quality and method fidelity focus        |
| Pass/fail assessment     | Space-appropriate fidelity assessment             |
| Style guide conformance  | Think/Speak/Empower coaching identity conformance |
| Single output evaluation | Multi-stakeholder coverage evaluation             |

Review checks that identified stakeholder groups are represented, confidence markers are applied accurately, and output fidelity matches the originating space.

## Confidence Markers

Every handoff artifact tags its contents with confidence markers that downstream phases use to calibrate investigation and verification:

| Marker        | Meaning                                 | Downstream Treatment                    |
|---------------|-----------------------------------------|-----------------------------------------|
| `validated`   | Confirmed through multi-source evidence | Treat as reliable input                 |
| `assumed`     | Believed true but not yet verified      | Include verification steps              |
| `unknown`     | Information gap requiring investigation | Primary research or resolution target   |
| `conflicting` | Evidence points in multiple directions  | Resolve before downstream work proceeds |

## Iteration Support

The DT-to-RPI handoff supports returning to Design Thinking whenever technical research surfaces invalidated user assumptions:

* `/rpi phase=research` returns directly to `/design-thinking mode=coach` when the problem statement needs revision, unrepresented stakeholders emerge, or core assumptions fail.
* `/rpi phase=plan` and `/rpi phase=implement` route DT-related evidence gaps back to `/rpi phase=research`, which can recommend returning to Design Thinking.
* `/rpi phase=review` flags items needing DT method re-entry based on stakeholder coverage or fidelity criteria.

> [!TIP]
> Returning to Design Thinking from RPI strengthens the solution before production investment. Both frameworks are built for non-linear iteration.

## Running a Space Exit

Invoke `/design-thinking mode=rpi-handoff project-slug={slug}` once you explicitly choose a lateral handoff from Problem, Solution, or Implementation Space. Before writing Implementation Space handoff files, the skill verifies explicit user confirmation of the handoff choice rather than assuming completion means automatic exit.

## Related Resources

* [Tutorial: Handing Off from DT to RPI](tutorial-handoff-to-rpi): Step-by-step walkthrough with the manufacturing scenario
* [Design Thinking Guide](./): Overview of Design Thinking methods and spaces
* [Design Thinking Coaching](dt-coach): How to use `/design-thinking mode=coach`
* [RPI Workflow](../rpi/): Plan-first lifecycle and `/rpi phase=research` reference

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
