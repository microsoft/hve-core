---
title: HVE Core Documentation
description: Documentation hub for HVE Core, a prompt engineering framework that brings AI-powered agents, instructions, and skills to your GitHub Copilot workflow
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - hve core
  - documentation
  - copilot customizations
  - agents
  - prompt engineering
estimated_reading_time: 3
---

HVE Core gives your team agents, coding instructions, and skills for GitHub Copilot. You get structured Research → Plan → Implement workflows, schema-checked quality gates, and role-specific tooling across 10 engineering disciplines.

## Choose Your Installation

Most people should start with the plugin (All `hve-core` or one or more [focused plugins](plugins/hve-core#choose-a-plugin)). [Installing HVE Core](getting-started/install.md) compares every route.

| Route                                                                            | What you get                                        | Choose it when                                    |
|----------------------------------------------------------------------------------|-----------------------------------------------------|---------------------------------------------------|
| [Plugin](getting-started/install.md#install-the-plugin) ⭐                       | All or focused plugins, following `main`            | You want the full or focused set in VS Code/CLI   |
| [VS Code extension](getting-started/install.md#use-the-vs-code-extension)        | Agents and skills from the VS Code Marketplace      | You manage editor tools through the Marketplace   |
| [Repository copy](getting-started/install.md#copy-hve-core-into-your-repository) | Copies of every component, owned by your repository | Your repository should own and customize HVE Core |

> Not sure which to choose? See the [installation methods comparison](getting-started/methods/comparison.md) for a detailed breakdown.

HVE Core no longer ships prompt files. If you used a former prompt command such as `/rpi` or `/security-review`, [Retired Prompt Commands](getting-started/package-migration.md#retired-prompt-commands) maps each one to its replacement.

## Find Your Path

### New to HVE Core?

Get up and running with installation, configuration, and your first AI-assisted workflow.

* [Install HVE Core](getting-started/install.md) compares the plugin, extension, repository copy, and clone routes
* [Run your first workflow](getting-started/first-workflow.md) walks through an end-to-end RPI example
* [Understand the HVE Core identity](getting-started/packages.md) to compare channels and release assurance

### Leading a Team?

Set up HVE Core for your team with governance, repository adoption, and customization options.

* [Team adoption guide](customization/team-adoption.md) covers governance, naming conventions, and onboarding
* [HVE Core identity and channels](getting-started/packages.md) explains how artifacts are bundled and distributed
* [Customization guide](customization/README.md) covers the full spectrum from lightweight instructions to fork-and-extend

### Contributing to HVE Core?

Create and maintain agents, instructions, and skills for the framework.

* [Contributing guide](contributing/) explains artifact authoring standards
* [Live local plugin testing](getting-started/methods/cli-plugins#live-directory-marketplace) walks through `/setup-local-dev` and `npm run plugin:local:*` for live cross-host plugin development
* [Templates](templates/) provide starting points for ADRs, BRDs, and security plans
* [Architecture overview](architecture/) documents system design, components, and build pipelines

### Going Deeper?

Explore advanced capabilities including Design Thinking coaching, security planning, and methodology reference.

* [Design Thinking](design-thinking/README.md) guides teams through nine methods across three spaces
* [Project Planning](agents/project-planning/) covers ADR creation, BRD/PRD building, architecture diagrams, and security plan generation
* [Security documentation](security/README.md) covers threat modeling and security planning
* [RPI methodology](rpi/) explains the Research, Plan, Implement, Review, and Follow-up workflow

## Roles

HVE Core provides dedicated tooling for 10 engineering roles, each with curated agents, skills, and starter workflows. Find your role guide on the [Role Guides](hve-guide/roles/) page.

## AI-Assisted Project Lifecycle

HVE Core supports a 9-stage lifecycle from initial setup through ongoing operations. Each stage maps to specific agents, skills, and role-specific guidance.

* [Stage overview](hve-guide/lifecycle/) provides a full lifecycle map
* [Implementation (Stage 6)](hve-guide/lifecycle/implementation.md) is the highest-density stage with 30+ assets
* [Discovery (Stage 2)](hve-guide/lifecycle/discovery.md) covers research, requirements, and BRD creation

**[Explore the full lifecycle →](hve-guide/lifecycle/)**

## Agent Systems

Specialized agents are organized into functional groups that combine agents, skills, and instruction files into cohesive workflows.

* [RPI Orchestration](rpi/) separates complex tasks into research, planning, implementation, and review phases
* [Project Planning](agents/project-planning/) creates ADRs, BRDs, PRDs, architecture diagrams, and security plans through guided AI workflows
* [Backlog Management](agents/backlog/) automates work discovery, triage, sprint planning, and execution across Azure DevOps, GitHub, and Jira
* Additional systems are documented in the [Agent Catalog](agents/)

**[Browse the Agent Catalog →](agents/)**

## RPI Methodology

Research, Plan, Implement, Review (RPI) decomposes complex engineering tasks into phase skills coordinated by RPI Agent or invoked directly.

* [Why RPI?](rpi/why-rpi.md) explains the problem statement and design rationale
* [RPI overview](rpi/) introduces RPI Agent and the direct `rpi-*` phase skills
* [Using Together](rpi/using-together.md) describes phase coordination and durable handoffs
* [RPI Workflow Canvas](rpi/rpi-workflow-canvas.md) shows a session phase by phase beside the chat, where you answer the agent's decisions and send it input

**[RPI Documentation →](rpi/)**

## Design Thinking

The dt-coach agent guides teams through nine Design Thinking methods across problem space, solution space, and validation.

* [Design Thinking Guide](design-thinking/README.md) provides the overview and method catalog
* [Why Design Thinking?](design-thinking/why-design-thinking.md) explains when to reach for DT
* [Using the DT Coach](design-thinking/dt-coach.md) covers agent usage

**[Browse all Design Thinking docs →](design-thinking/)**

## Prompt Engineering

HVE Core structures AI artifacts with protocol patterns, input variables, and evidence-backed quality gates.

* The `hve-builder` skill creates, improves, refactors, replaces, reviews, and validates AI artifacts through one lifecycle
* [AI Artifacts Overview](contributing/ai-artifacts-common.md) covers common patterns across artifact types
* [Activation Context](architecture/ai-artifacts.md#activation-context) explains when artifacts activate within workflows

## Quick Links

| Resource                                                                                      | Description                               |
|-----------------------------------------------------------------------------------------------|-------------------------------------------|
| [Customization Guide](customization/)                                                         | Adapt HVE Core to your workflow           |
| [CHANGELOG](https://github.com/microsoft/hve-core/blob/main/CHANGELOG.md)                     | Release history and version notes         |
| [CONTRIBUTING](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md)               | Repository contribution guidelines        |
| [Scripts README](https://github.com/microsoft/hve-core/blob/main/scripts/README.md)           | Automation script reference               |
| [Extension Packaging](https://github.com/microsoft/hve-core/blob/main/extension/PACKAGING.md) | VS Code extension packaging documentation |

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
