---
name: demo-setup
description: 'Repeatable HVE Core demo setup that simulates DT Coach sessions with a customer persona and scaffolds a hi-fi prototype - Brought to you by microsoft/hve-core'
license: MIT
user-invocable: true
disable-model-invocation: true
metadata:
  authors: "microsoft/hve-core"
  spec_version: "1.0"
  last_updated: "2026-12-14"
---

# Demo Setup

## Goal

Set up a repeatable, local-only HVE Core demonstration by generating a synthetic customer persona brief, running an accelerated `/design-thinking mode=coach` session through Methods 1 through 6, scaffolding a runnable static HTML prototype at Method 7, and producing a presenter's guide and demo video script.

## Strict Reference Loading Policy

Read ONLY the reference required for the active step. Never preload references for inactive steps.

| Active Step or Need                                              | Reference to Read                                                                    |
|------------------------------------------------------------------|--------------------------------------------------------------------------------------|
| Step 1: Authoring the synthetic customer persona brief and seeds | [references/customer-persona-brief.md](references/customer-persona-brief.md)         |
| Steps 1 through 6: Walkthrough, scaffold layout, checks, fixes   | [references/workflow-and-scaffold.md](references/workflow-and-scaffold.md)           |
| Step 6: Generating `demo-video-script.md` with cues and timing   | [references/demo-video-script-template.md](references/demo-video-script-template.md) |

## Prerequisites and Scope

Prerequisites:

* `/design-thinking` skill accessible in the active environment
* `.copilot-tracking/` directory present at the workspace root

When to use:

* Setting up a repeatable demo for a customer, partner, or internal team
* Onboarding new users to `/design-thinking` and experiment-framed prototyping
* Preparing a workshop, talk, or training session

When not to use:

* Running a real Design Thinking engagement with actual stakeholders (invoke `/design-thinking mode=coach` directly)
* Building a production application or live-API prototype
* Authoring a standalone slide deck without a runnable prototype

## Inputs

| Input         | Required | Description                                                                               |
|---------------|----------|-------------------------------------------------------------------------------------------|
| `customer`    | Yes      | Customer name or organization for the demo scenario                                       |
| `industry`    | Yes      | Industry vertical (field service, government, healthcare, manufacturing, energy)          |
| `persona`     | No       | End-user persona name and role. Generated from customer and industry context when omitted |
| `problem`     | No       | Brief problem statement. Inferred from industry patterns when omitted                     |
| `accelerated` | No       | Use accelerated DT method pacing (2 to 3 exchanges per method). Defaults to `true`        |

## Setup Safety Checks, Synthetic Boundaries, and Confirmation Gates

### Synthetic-Only Data Boundary

* Generate synthetic personas, scenarios, conversation seeds, and fixture datasets only.
* Never ingest real customer personally identifiable information, production credentials, confidential records, or live API keys into the brief, coaching artifacts, or prototype fixtures.
* Apply visible `[SIMULATED]` badges to every mock component and show the experiment banner on every prototype page so no viewer mistakes the demo for a production system.

### Local Static Boundary

* Generate zero-install static assets only (`stack: html`, `storage: files`, `llm: none`, `telemetry: basic` in `localStorage`).
* Never provision cloud infrastructure, start background servers, install packages, or issue external API calls during demo setup.

### Confirmation Gates and Stop Rules

* Stop if `customer` or `industry` is missing, or if the derived `project-slug` is empty, and ask the user for valid inputs.
* Stop if the user supplies real customer PII, secrets, or credentials, and ask to replace them with synthetic placeholders before writing any files.
* Verify `.copilot-tracking/` exists before writing artifacts.
* Name every target file path before writing, and require explicit confirmation before overwriting an existing `.copilot-tracking/dt/{project-slug}/` session or existing prototype directory.

## Six-Step Workflow Routing

Execute the workflow in order, loading each step's reference on demand:

| Step | Name                          | Action and Target Reference                                                                                                                                                                     |
|------|-------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 1    | Define Customer Scenario      | Generate synthetic brief at `.copilot-tracking/dt/{project-slug}/context/customer-persona-brief.md` via [customer-persona-brief.md](references/customer-persona-brief.md)                       |
| 2    | Initialize DT Session         | Create `coaching-state.md` (`initial_classification: frozen`, `session_mode: demo`) and start `/design-thinking mode=coach` via [workflow-and-scaffold.md](references/workflow-and-scaffold.md) |
| 3    | Guided DT Methods 1 through 6 | Run accelerated `/design-thinking mode=coach` (2 to 3 exchanges per method) via [workflow-and-scaffold.md](references/workflow-and-scaffold.md)                                                 |
| 4    | Prototype Scaffold (Method 7) | Build static HTML/CSS/JS prototype, `experiment-card.md`, telemetry, and fixtures via [workflow-and-scaffold.md](references/workflow-and-scaffold.md)                                           |
| 5    | Demo Walkthrough Guide        | Author presenter narrative, talking points, Q&A, and timing in prototype `README.md` via [workflow-and-scaffold.md](references/workflow-and-scaffold.md)                                        |
| 6    | Demo Video Script             | Generate `demo-video-script.md` (14 to 16 minutes) via [demo-video-script-template.md](references/demo-video-script-template.md)                                                                |

## Consolidated HVE Core Entry Points

When presenting next steps in the presenter's guide or video script, route audiences to the current consolidated skills rather than retired agent names:

| Starting Need                               | Consolidated Skill Invocation       |
|---------------------------------------------|-------------------------------------|
| Explore and map an existing codebase        | `/rpi phase=research`               |
| Plan, implement, and review a feature       | `/rpi phase=full`                   |
| Validate a new problem from scratch         | `/design-thinking mode=coach`       |
| Hand off validated DT outputs into delivery | `/design-thinking mode=rpi-handoff` |
