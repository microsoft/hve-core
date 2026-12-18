# Tutorial: Handing Off from DT to RPI

## Prerequisites

Before starting a handoff, ensure you have:

* A `/design-thinking mode=coach` project with a project slug, such as `factory-floor-maintenance`
* Completed Methods 7-9 for the Implementation Spec Ready exit
* A coaching state file at `.copilot-tracking/dt/{project-slug}/coaching-state.md`
* A project folder at `.copilot-tracking/dt/{project-slug}/`
* Familiarity with [RPI workflow basics](../rpi/)

> [!NOTE]
> This tutorial continues the manufacturing scenario from [Using DT Methods Together](using-together). The team discovered that the plant manager's "quality dashboard" request reflects a knowledge-loss problem across shifts.

## Implementation Spec Ready Handoff

A Design Thinking handoff can happen at Problem Statement Complete (Methods 1-3), Concept Validated (Methods 4-6), or Implementation Spec Ready (Methods 7-9). Every exit targets `/rpi phase=research` (`handoff_target: "rpi:research"`), with later exits seeding Research with richer validated evidence.

This walkthrough uses the Implementation Spec Ready exit after Methods 7-9. Problem Space and Solution Space exits follow the same sequence using their exit-specific paths documented in [DT to RPI Integration](dt-rpi-integration#exit-specific-artifact-paths).

### What the Handoff Includes

The Implementation Space exit carries the evidence gathered across Methods 7-9 alongside Problem and Solution Space lineage:

* Architecture decisions and technical trade-offs
* High-fidelity prototype outcomes and test evidence
* Stakeholder and constraint context from earlier methods
* Confidence markers (`validated`, `assumed`, `unknown`, `conflicting`) on every artifact, constraint, and assumption

Review items marked `assumed`, `unknown`, or `conflicting` before starting `/rpi phase=research`, because those items drive the technical investigation targets.

### Step 1: Confirm Readiness

After completing Method 9 inside `/design-thinking mode=coach`, ask for a readiness assessment:

```text
/design-thinking mode=coach project-slug=factory-floor-maintenance
We finished Method 9. Assess readiness and recommend the next step.
```

Coaching reviews the completed Implementation Space evidence and confirms readiness to hand off to `/rpi phase=research`.

### Step 2: Generate the Handoff Artifact

Explicitly invoke `/design-thinking mode=rpi-handoff` to compile the Implementation Space exit (in VS Code with a plugin installed, prefix with `/hve-core:design-thinking` or `/hve-planning:design-thinking`):

```text
/design-thinking mode=rpi-handoff project-slug=factory-floor-maintenance
Prepare the Implementation Space handoff to RPI.
```

Your request establishes explicit handoff consent. The skill compiles the DT artifacts, records `handoff_target: "rpi:research"` and the `transition_log` entry in `coaching-state.md`, and writes:

* `.copilot-tracking/dt/factory-floor-maintenance/handoff-summary-implementation-space.md`: Handoff metadata with exit tier and confidence markers
* `.copilot-tracking/research/factory-floor-maintenance-research-topic.md`: Self-contained research topic for `/rpi phase=research`

### Step 3: Review the Artifact

Open `.copilot-tracking/research/factory-floor-maintenance-research-topic.md` and verify that it includes:

* Clear problem framing and implementation context
* Stakeholder context, constraints, and assumptions with confidence markers
* Evidence from High-Fidelity Prototypes, User Testing, and Iteration at Scale
* Explicit investigation priorities for `assumed`, `unknown`, and `conflicting` items

### Step 4: Hand Off to `/rpi phase=research`

Clear chat history, then invoke `/rpi phase=research` pointing to the generated handoff document (in VS Code with a plugin installed, use `/hve-core:rpi phase=research` or `/hve-base:rpi phase=research`):

```text
/clear
/rpi phase=research Research implementation options for the voice-guided
repair system based on the DT handoff artifact at
.copilot-tracking/research/factory-floor-maintenance-research-topic.md
```

`/rpi phase=research` uses the handoff to:

* Scope technical investigation around the validated implementation context
* Verify `assumed` items
* Investigate `unknown` items and resolve `conflicting` items
* Produce a dated research record under `.copilot-tracking/research/` for downstream planning

### Step 5: Continue Through RPI

After research finishes, continue through the Plan-first RPI phases individually:

```text
/clear -> /rpi phase=plan -> /rpi phase=implement -> /rpi phase=review
```

Alternatively, pass the research artifact to `/rpi phase=full` so one resumable session coordinates Plan, Implement, fresh-context Review, optional Refine, and Follow-up (with the RPI Workflow canvas when your host supports it).

## When RPI Returns to DT

When `/rpi phase=research` surfaces technical findings that invalidate a Design Thinking assumption or reveal unrepresented stakeholders, return to coaching by invoking `/design-thinking mode=coach project-slug=factory-floor-maintenance` and describing the finding so coaching resumes from the affected method.

## Quick Reference

| Action                              | Command                                                                                           |
|-------------------------------------|---------------------------------------------------------------------------------------------------|
| Check readiness                     | `/design-thinking mode=coach project-slug={slug}` and ask for a readiness assessment              |
| Generate the implementation handoff | `/design-thinking mode=rpi-handoff project-slug={slug}`                                           |
| Enter RPI Research                  | `/clear`, then `/rpi phase=research` with the generated RPI entry document path                   |
| Coordinate remaining RPI phases     | `/rpi phase=full` (or single-phase `/rpi phase=plan`, `phase=implement`, `phase=review`)          |
| Return to DT from RPI               | `/design-thinking mode=coach project-slug={slug}` and state the finding that triggered the return |

## Related Resources

* [DT to RPI Integration](dt-rpi-integration): Contract fields, exit-specific file paths, per-phase mappings, and confidence markers
* [Using DT Methods Together](using-together): End-to-end manufacturing walkthrough
* [RPI Workflow](../rpi/): Plan-first RPI overview and modes
* [Design Thinking Coaching](dt-coach): How to use `/design-thinking mode=coach`

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
