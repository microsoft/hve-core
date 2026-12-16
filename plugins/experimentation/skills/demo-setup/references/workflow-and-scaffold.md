---
description: 'Detailed six-step walkthrough, prototype input mapping, static scaffold template, validation checklist, and troubleshooting for demo-setup.'
---

# Demo Setup Workflow and Prototype Scaffold

Read this reference when executing Steps 1 through 6, generating the static prototype scaffold, authoring the presenter's walkthrough guide, or troubleshooting a demo setup.

## Step 1: Define Customer Scenario

Accept customer context from user inputs and generate the synthetic persona brief using [customer-persona-brief.md](customer-persona-brief.md).

1. Generate the Customer Persona Brief from `customer`, `industry`, `persona`, and `problem`.
2. Populate all sections, including conversation seeds tailored to the industry and problem.
3. Derive `project-slug` from `customer`: strip all characters except letters, digits, and spaces, collapse consecutive spaces, lowercase the string, and replace spaces with hyphens (for example, `Contoso Manufacturing` becomes `contoso-manufacturing` and `O'Brien & Co.` becomes `obrien-co`). If the resulting slug is empty, stop and ask the user for a valid customer name.
4. Confirm the target path before writing, then save the brief to `.copilot-tracking/dt/{project-slug}/context/customer-persona-brief.md`.

Checkpoint: persona brief exists with all sections populated using synthetic data only.

## Step 2: Initialize Design Thinking Session

Create the project structure and start `/design-thinking mode=coach` with demo context.

1. Use the `project-slug` derived in Step 1. Confirm before overwriting if `.copilot-tracking/dt/{project-slug}/` already exists.
2. Initialize `coaching-state.md` with `initial_classification` set to `frozen` and a `session_mode: demo` marker under `project`.
3. Include at minimum: `project.slug`, `project.name`, `project.initial_classification: frozen`, `project.session_mode: demo`, `current.method: 1`, `current.space: problem`, and `current.phase: session-init`.
4. Load the customer persona brief as simulated customer context in `/design-thinking mode=coach`.
5. Begin Method 1 with the `/design-thinking mode=coach` greeting and session initialization.

Note: `session_mode: demo` is a `demo-setup` convention that `/design-thinking` does not natively read. Accelerated pacing is driven by Step 3 instructions rather than the `coaching-state.md` schema.

Checkpoint: `coaching-state.md` exists with `initial_classification: frozen`, `session_mode: demo`, and Method 1 active.

## Step 3: Guided DT Methods 1 through 6 (Accelerated Demo Mode)

Run `/design-thinking mode=coach` through Methods 1 through 6 using simulated customer responses from the persona brief.

1. Draw simulated customer responses from the method-specific conversation seeds.
2. Direct `/design-thinking mode=coach` to complete each method in 2 to 3 exchanges (one user turn plus one coach response per exchange) when `accelerated` is `true` (default), compared to 10 or more in full coaching.
3. Generate key artifacts at each method exit:
   * M1: stakeholder map and scope summary
   * M2: research notes and interview synthesis
   * M3: theme clusters and problem statement
   * M4: prioritized idea list
   * M5: concept cards with desirability, feasibility, and viability assessment
   * M6: lo-fi prototype sketches and usability notes
4. Highlight the HVE Core capability demonstrated at each transition:
   * M1 to M2: coaching state persistence and session recovery
   * M2 to M3: artifact lineage across methods
   * M3 to M4: problem-to-solution space transition
   * M4 to M5: concept cards with desirability, feasibility, and viability evaluation
   * M5 to M6: canonical deck snapshot (optional)
   * M6 to M7: hi-fi prototype scaffold generation

Checkpoint: Methods 1 through 6 have generated artifacts in `.copilot-tracking/dt/{project-slug}/`.

## Step 4: Prototype Scaffold (Method 7)

Transition to Method 7 and generate the runnable local static prototype scaffold directly after confirming the target directory path.

1. Derive scaffold inputs from the DT session artifacts using the mapping table below.
2. Populate `experiment-card.md` from DT artifacts (hypothesis from M3 themes, measurable success criteria from M5 concepts, and explicit failure criteria).
3. Generate the scaffold layout using the fixed and variable elements below.
4. Derive synthetic fixture data from the persona brief and domain vocabulary, naming the file after the primary domain noun in plural form (for example, `machines.js`, `vehicles.js`, or `patients.js`).
5. Display the experiment banner with hypothesis text on every page.
6. Apply visible `[SIMULATED]` badges to every mock component.
7. Pre-wire client-side telemetry for page views, clicks, and task timing in `localStorage`.

### Prototype Input Mapping

| Scaffold Input   | Source DT Artifact                           | Derivation                                                                          |
|------------------|----------------------------------------------|-------------------------------------------------------------------------------------|
| Hypothesis       | M3 problem statement                         | Reframe as a testable prediction about user behavior                                |
| Success criteria | M5 concept D/F/V assessment                  | Convert desirability, feasibility, and viability ratings into measurable conditions |
| Stack preference | Always `html`                                | Default zero-install static stack for demos                                         |
| Simulation needs | M2 constraint catalog and M6 usability notes | List components that cannot be built live and require local fixtures                |
| Telemetry level  | Always `basic`                               | Page views, clicks, and task timing for demo purposes                               |
| Storage          | Always `files`                               | Zero-dependency demo default avoiding database setup                                |
| LLM provider     | Always `none`                                | Demos use synthetic fixture data, never live LLM calls                              |

Checkpoint: prototype runs locally by opening `index.html` in a browser with no server or API key.

## Step 5: Demo Walkthrough Guide

Generate a presenter's guide in the prototype `README.md` containing:

1. Step-by-step demo narrative from `/design-thinking mode=coach` through the prototype walkthrough.
2. Key talking points at each stage.
3. HVE Core capabilities showcased at each step (`/design-thinking mode=coach` and state management, synthetic customer persona brief, experiment cards, static prototype scaffold, and telemetry instrumentation).
4. Common audience questions and suggested answers.
5. Approximate timing per section.

Checkpoint: `README.md` contains a complete presenter's walkthrough guide.

## Step 6: Demo Video Script

Generate `demo-video-script.md` in the prototype directory following [demo-video-script-template.md](demo-video-script-template.md).

1. Populate the Cold Open with the prototype in action and the persona's primary pain point.
2. Write Section 1 (The Problem) from the persona brief: organization profile, frustrations, and specific scenario.
3. Write Section 2 (Design Thinking Coaching) walking through the Step 3 artifacts, coaching state persistence, and artifact lineage.
4. Write Section 3 (The Experiment Card) narrating hypothesis, success criteria, and failure criteria.
5. Write Sections 4 and 5 (Prototype Demo) with screen-by-screen narration and bracketed visual cues.
6. Write Section 6 (Capabilities Demonstrated) recapping the HVE Core tools shown.
7. Write Section 7 (Where to Start) introducing the three consolidated skill entry points (`/rpi phase=research`, `/rpi phase=full`, and `/design-thinking mode=coach`) with a short live prompt for each.
8. Write the Closing section and Production Notes table.
9. Target 14 to 16 minutes total, allocating the largest share to prototype demo screens.

Checkpoint: `demo-video-script.md` exists with all sections, visual cues, and timing annotations populated.

## Demo Scaffold Template

```text
{project-slug}/
├── experiment-card.md
├── README.md
├── demo-video-script.md
├── index.html
├── style.css
├── app.js
├── telemetry.js
└── sim/fixtures/{domain-data}.js
```

### Fixed Elements

| Element              | Details                                                              |
|----------------------|----------------------------------------------------------------------|
| Experiment banner    | Visible on every page with hypothesis text                           |
| CSS reset            | System fonts, 2-color palette, dashed borders, 44px touch targets    |
| Rough UI constraints | No shadows, gradients, or custom fonts                               |
| Telemetry skeleton   | Page views, clicks, task timing, session UUID                        |
| `[SIMULATED]` badges | Applied to every mock component                                      |
| Experiment card      | Hypothesis, success criteria, failure criteria, simulation inventory |
| Demo video script    | Narrated walkthrough with visual cues, timing, and production notes  |

### Variable Elements

| Element          | Varies By                                                 |
|------------------|-----------------------------------------------------------|
| Accent color     | Industry or customer brand association                    |
| Layout           | Screen count and workflow shape (1 to 5 screens max)      |
| Fixture schema   | Domain-specific synthetic data in `sim/fixtures/`         |
| Domain terms     | Industry vocabulary in labels, headings, and fixture data |
| Hypothesis text  | Derived from DT session Method 3 themes                   |
| Success criteria | Derived from DT session Method 5 concepts                 |

## Integration with HVE Core Skills

| Skill or Feature          | Where Showcased                    | Demo Talking Point                                              |
|---------------------------|------------------------------------|-----------------------------------------------------------------|
| `/design-thinking`        | Methods 1 through 6 coaching       | AI-guided Design Thinking with structured method progression    |
| Customer persona brief    | Step 1 scenario setup              | Simulated customer conversations grounded in synthetic personas |
| Coaching state management | Session persistence across methods | Session recovery, method tracking, and artifact lineage         |
| Prototype scaffold        | Method 7 scaffold generation       | Experiment-framed prototypes with hypothesis-driven development |
| Experiment cards          | Prototype setup                    | Every prototype starts with a falsifiable hypothesis            |
| Telemetry instrumentation | Prototype scaffold                 | Measurement built in from day one, not added later              |
| Canonical deck (optional) | Method 1, 3, and 5 snapshots       | Visual summaries at scope, synthesis, and concept milestones    |
| `/rpi phase=research`     | Video script Section 7             | Grounded codebase research before planning or building          |
| `/rpi phase=full`         | Video script Section 7             | Full Research, Plan, Implement, and Review lifecycle            |

## Validation Checklist

* [ ] Customer persona brief exists with synthetic-only data and all sections populated
* [ ] DT coaching state initialized with `initial_classification: frozen` and `session_mode: demo`
* [ ] Methods 1 through 6 have generated artifacts
* [ ] Experiment card has a falsifiable hypothesis and measurable success criteria
* [ ] Prototype scaffold runs locally by opening `index.html`
* [ ] Telemetry captures page views, clicks, and task timing
* [ ] `README.md` contains a complete presenter's walkthrough guide
* [ ] `demo-video-script.md` exists with all sections, visual cues, and timing annotations
* [ ] All simulated components display `[SIMULATED]` badges
* [ ] Experiment banner is visible on every prototype page

## Troubleshooting

| Issue                                          | Cause                                        | Solution                                                                                                         |
|------------------------------------------------|----------------------------------------------|------------------------------------------------------------------------------------------------------------------|
| Persona brief feels generic                    | Insufficient industry context provided       | Add specific domain vocabulary and 3 to 5 concrete workflow details to the inputs                                |
| Coaching reverts to full-length pacing         | Step 3 accelerated pacing not applied        | Re-issue the Step 3 direction to complete each method in 2 to 3 exchanges and keep `accelerated` set to `true`   |
| Prototype scaffold missing telemetry           | Telemetry skeleton omitted from scaffold     | Pre-wire page views, clicks, and task timing when generating the scaffold in Step 4                              |
| Audience confuses demo with real product       | Missing simulation labels                    | Ensure every mock component displays a visible `[SIMULATED]` badge                                               |
| Demo takes too long to present                 | Full coaching mode active                    | Keep `accelerated` set to `true` (default) for 2 to 3 exchanges per method                                       |
| Fixture data does not match domain             | Conversation seeds missing domain vocabulary | Update the Domain Vocabulary section of the persona brief before starting the session                            |
| Demo video script too long                     | Too many prototype screens narrated          | Limit prototype narration to 2 or 3 primary screens and summarize extra screens briefly                          |
| Video script feels disconnected from prototype | Script written before scaffold finalized     | Generate the video script after Step 5 so all prototype screens and `README.md` are available as source material |
