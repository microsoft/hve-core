---
title: Demo Video Script Template
description: Reusable template for HVE Core demo video scripts with section structure, visual cue format, and timing guidance
---

## How to Use This Template

This template provides both the structural reference for authoring a demo video script and a fillable scaffold. Copy this file to the prototype directory as `demo-video-script.md`, then replace the `{{placeholder}}` text with content derived from the synthetic customer persona brief, DT artifacts, experiment card, and prototype screens.

### Script Structure

| Section                        | Duration | Content                                                                                                               |
|--------------------------------|----------|-----------------------------------------------------------------------------------------------------------------------|
| Video Details                  | N/A      | Metadata table: title, subtitle, target duration, audience, tone                                                      |
| Cold Open                      | 0:30     | Show the running prototype and narrate the persona's pain in their own words                                          |
| Section 1: The Problem         | 1:30     | Walk through the persona brief on screen, highlighting frustrations and the specific scenario                         |
| Section 2: Design Thinking     | 2:30     | Show the DT artifacts directory, narrating key method outputs and coaching state                                      |
| Section 3: The Experiment Card | 1:00     | Open the experiment card and narrate hypothesis, success criteria, and failure criteria                               |
| Section 4+: Prototype Demo     | 4:00     | Screen-by-screen narration of the prototype, one section per primary screen                                           |
| Capabilities Demonstrated      | 1:30     | Recap the HVE Core capabilities demonstrated                                                                          |
| Where to Start                 | 4:00     | Consolidated entry points with live demo prompts for `/rpi phase=research`, `/rpi phase=full`, and `/design-thinking` |
| Closing                        | 0:30     | Summary statement and call to action                                                                                  |
| Production Notes               | N/A      | Recording setup table: tool, browser, theme, font size, resolution, pre-recording steps                               |

### Section Authoring Rules

* Visual cues appear in `[VISUAL: description]` format before the narrator text they accompany.
* Narrator text uses blockquote format (`>`) for spoken words.
* Demo prompts (text the presenter types on screen) appear in a dedicated code block labeled with the prompt context.
* Each prototype demo section covers one screen of the prototype. Name the section after the screen (for example, "Order Queue Demo" or "Dashboard Demo").
* Timing annotations appear in parentheses in each section heading (for example, `## COLD OPEN (0:00 - 0:30)`).
* The "Where to Start" section includes one subsection per consolidated skill entry point (`/rpi phase=research`, `/rpi phase=full`, and `/design-thinking mode=coach`), each with a typed prompt and narration of the response.
* Production Notes table includes at minimum: screen recording tool, browser, VS Code theme, font size, resolution, and any pre-recording reset steps (for example, clearing `localStorage`).

### Content Derivation

| Script Section              | Source Artifact                                                                        |
|-----------------------------|----------------------------------------------------------------------------------------|
| Cold Open scene             | Prototype `index.html` primary screen                                                  |
| The Problem narration       | Customer persona brief: frustrations, problem scenario, constraints                    |
| Design Thinking walkthrough | `.copilot-tracking/dt/{slug}/` artifact directory and `coaching-state.md`              |
| Experiment Card             | `experiment-card.md` hypothesis and criteria                                           |
| Prototype Demo screens      | Each `.html` file in the scaffold, walked through in workflow order                    |
| Capabilities Demonstrated   | Integration with HVE Core Skills table in `references/workflow-and-scaffold.md`        |
| Where to Start              | Consolidated skill intro: `/rpi phase=research`, `/rpi phase=full`, `/design-thinking` |

---

## Video Details

| Field           | Value                                                       |
|-----------------|-------------------------------------------------------------|
| Title           | {{title: action-oriented statement about the demo outcome}} |
| Subtitle        | HVE Core Design Thinking and Prototyping Workflow           |
| Target duration | 14-16 minutes                                               |
| Audience        | {{audience: who will watch this recording}}                 |
| Tone            | Conversational, confident, practitioner-to-practitioner     |

---

## COLD OPEN (0:00 - 0:30)

[VISUAL: Browser showing the prototype primary screen with key UI elements visible]

> {{Vivid description of the persona's daily pain in their own words. Show the running prototype as the backdrop. End with a hook: "We built this in under an hour using HVE Core skills. Let me show you how."}}

---

## SECTION 1: THE PROBLEM (0:30 - 2:00)

[VISUAL: VS Code, open to `customer-persona-brief.md`, scrolling through the Organization and Persona Profile sections]

> {{Introduce the persona: name, role, organization, scale. Ground the viewer in who this person is and what their day looks like.}}

[VISUAL: Highlight the "Frustrations" section of the persona brief]

> {{Walk through the top 3 frustrations. Be specific with numbers, names, and workflow details.}}

[VISUAL: Highlight the "Problem Scenario" section]

> {{Narrate one concrete instance of the problem occurring. Include the cascading consequences.}}

[VISUAL: Cut to the problem statement in `method-03-problem-statement.md`]

> {{State the problem statement synthesized during `/design-thinking mode=coach`. Frame it as a question: "Can [proposed solution] change that?"}}

---

## SECTION 2: DESIGN THINKING COACHING (2:00 - 4:30)

[VISUAL: VS Code file explorer showing the `.copilot-tracking/dt/{slug}/` directory with all method artifacts visible]

> {{Introduce `/design-thinking mode=coach`: "Before writing any code, we ran a Design Thinking coaching session." Mention Methods 1 through 6 and structured artifacts.}}

[VISUAL: Open `method-01-stakeholder-map.md`]

> {{Method 1 highlight: Who are the stakeholders? What insight emerged from mapping them?}}

[VISUAL: Open `coaching-state.md`, highlight the transition log]

> {{Coaching state persistence: session recovery, method tracking, artifact lineage. "If I close VS Code and come back tomorrow, `/design-thinking mode=coach` picks up right where we left off."}}

[VISUAL: Open `method-03-theme-clusters.md`]

> {{Method 3 highlight: What themes emerged from synthesis? List 2 to 3 key themes with evidence.}}

[VISUAL: Open `method-05-concept-cards.md`, show the D/F/V summary table]

> {{Method 5 highlight: Desirability, feasibility, viability assessment. What was the verdict?}}

[VISUAL: Brief pause on the full `.copilot-tracking/dt/{slug}/` file tree]

> {{Summary: "Methods 1 through 6, structured artifacts, a validated problem, a testable hypothesis, and a clear concept, all before a single line of prototype code."}}

---

## SECTION 3: THE EXPERIMENT CARD (4:30 - 5:30)

[VISUAL: Open `experiment-card.md` in VS Code]

> {{Introduce the experiment card concept: "This is a hypothesis with explicit success and failure criteria, rather than a feature backlog."}}

[VISUAL: Highlight the hypothesis]

> {{Read the hypothesis verbatim or paraphrase closely.}}

[VISUAL: Highlight the success criteria table]

> {{Walk through 2 to 3 observable and measurable success criteria.}}

[VISUAL: Highlight the failure criteria]

> {{Explain what would prove the hypothesis wrong. "A good experiment is falsifiable."}}

---

## SECTION 4: PROTOTYPE DEMO (PRIMARY SCREEN, 5:30 - 7:30)

[VISUAL: Browser showing `index.html` primary screen]

> {{Describe the persona's new workflow. Narrate what each UI element means and how it maps to the problem statement.}}

[VISUAL: Interact with the primary screen: click buttons, inspect elements, show state changes]

> {{Walk through 2 to 3 key interactions. Show the standard path first, then edge cases with lower confidence or flagged items.}}

[VISUAL: Point out the experiment banner and `[SIMULATED]` badges]

> {{Acknowledge the prototype constraints: "The simulated badge reminds us this is a prototype. The production architecture would [describe production approach], while the prototype verifies the workflow first."}}

---

## SECTION 5: PROTOTYPE DEMO (SECONDARY SCREEN, 7:30 - 9:30)

[VISUAL: Browser showing secondary screen such as review, pipeline, or closeout]

> {{Describe the second primary screen. What does it show, and how does the persona use it?}}

[VISUAL: Walk through the interaction flow on this screen]

> {{Narrate the specific interactions: approvals, overrides, confirmations. Show how the persona completes their core task.}}

[VISUAL: Show completion state or confirmation]

> {{Describe the endpoint: "The task is complete, and the [action] is confirmed."}}

---

## SECTION 6: CAPABILITIES DEMONSTRATED (9:30 - 11:00)

> Let me recap what we covered.
>
> First, `/design-thinking mode=coach`. It guided us through Methods 1 through 6 with a synthetic customer persona. Every method produced a structured artifact that remains reusable as institutional memory.
>
> Second, coaching state management. The session is persistent. You can close VS Code, return next week, and resume with method progress, artifact lineage, and transition rationale intact.
>
> Third, the experiment card. Every prototype starts with a hypothesis written before any code, with observable success criteria and explicit failure criteria that signal when to pivot.
>
> Fourth, the static prototype scaffold. It generated a rough UI so stakeholders evaluate the workflow rather than visual polish, with `[SIMULATED]` badges on every mock component.
>
> Fifth, built-in client telemetry. Page views, clicks, task timing, and session IDs are recorded automatically when you run user sessions.
>
> Everything runs by opening one local HTML file, with no servers, cloud accounts, or API keys.

---

## SECTION 7: WHERE TO START (11:00 - 15:00)

[VISUAL: VS Code chat input showing slash-command completion for `/rpi` and `/design-thinking`]

> You have seen the workflow end to end. HVE Core provides consolidated skill entry points depending on where you are in your work.

### Research Phase Demo with `/rpi phase=research` (11:00 - 12:30)

[VISUAL: VS Code chat invoking `/rpi phase=research`]

> When joining an existing project or picking up unfamiliar code, start with `/rpi phase=research`. Point it at a codebase to map architecture, identify patterns, trace dependencies, and ground answers in the repository as it exists.

Prompt to type:

```text
/rpi phase=research I opened this repo for the first time. Give me a technical overview: what this project does, the tech stack, how it is organized, and where to start if I want to add a new {{domain feature}}.
```

[VISUAL: Watch `/rpi phase=research` read files, scan directories, and synthesize a structured research artifact.]

> {{Narrate how `/rpi phase=research` reads the repository and writes grounded findings.}}

### Full Lifecycle Demo with `/rpi phase=full` (12:30 - 14:00)

[VISUAL: VS Code chat invoking `/rpi phase=full`]

> When you are ready to build, invoke `/rpi phase=full`. RPI stands for Research, Plan, Implement, and Review. It guides a task through context gathering, step-by-step planning, implementation, and verification with durable `.copilot-tracking/` artifacts.

Prompt to type:

```text
/rpi phase=full Add a telemetry dashboard page (telemetry-dashboard.html) that reads captured events from localStorage and visualizes: {{2-3 metrics relevant to the prototype's experiment card}}.
```

[VISUAL: Watch `/rpi phase=full` research, plan, implement, and review, then show the finished dashboard.]

> {{Narrate the lifecycle phases and the resulting dashboard.}}

### Design Thinking Coaching with `/design-thinking mode=coach` (14:00 - 14:30)

[VISUAL: VS Code chat invoking `/design-thinking mode=coach`]

> When starting from a new problem space, invoke `/design-thinking mode=coach`. It walks through Design Thinking methods so your team validates the problem before building.

Prompt to type:

```text
/design-thinking mode=coach Start a new coaching session for {{project-slug}} using the context notes in .copilot-tracking/dt/{{project-slug}}/context/.
```

> In this demo we used a synthetic persona brief to simulate customer conversations. In real engagements, drop real research notes or meeting transcripts into the `context/` folder so coaching stays grounded in stakeholder evidence.

### Connecting the Entry Points (14:30 - 15:00)

[VISUAL: Simple diagram or text overlay showing `/rpi phase=research`, `/rpi phase=full`, and `/design-thinking mode=coach`]

> Starting points. Exploring existing code: `/rpi phase=research`. Building the next feature: `/rpi phase=full`. Validating a new idea from scratch: `/design-thinking mode=coach`. They work independently and connect cleanly: `/design-thinking mode=rpi-handoff` feeds validated outputs into `/rpi phase=research` and `/rpi phase=full`.

---

## CLOSING (15:00 - 15:30)

[VISUAL: VS Code showing the full `.copilot-tracking/dt/{slug}/` directory alongside the prototype files]

> {{Summarize the journey from synthetic persona to runnable prototype, name the consolidated skills, and invite viewers to try their own scenario.}}
>
> Thanks for watching.

---

## Production Notes

| Item                  | Detail                                                                      |
|-----------------------|-----------------------------------------------------------------------------|
| Screen recording tool | OBS or VS Code screen recorder extension                                    |
| Browser               | Chrome with DevTools closed, zoom at 100%                                   |
| VS Code theme         | Default dark or light, familiar to viewers                                  |
| Font size             | VS Code editor font 14px minimum for readability                            |
| Resolution            | 1920x1080 or 2560x1440                                                      |
| localStorage          | Run `localStorage.clear()` in DevTools before each take                     |
| Pauses                | Leave 1 to 2 second pauses at section transitions for editing               |
| B-roll opportunities  | File explorer navigation, coaching state YAML scrolling, status bar updates |
