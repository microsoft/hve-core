---
title: Tech Lead Guide
description: HVE Core support for tech leads and architects driving architecture, code quality, and prompt engineering standards
sidebar_position: 4
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - tech lead
  - architect
  - code review
  - prompt engineering
estimated_reading_time: 10
---

This guide is for you if you make architecture decisions, set coding standards, review designs and code, or curate AI customization practices. Tech leads span both engineering and planning across architecture, standards, code review, and customization governance.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-base`, `hve-planning`, and `hve-delivery`) in VS Code or Copilot CLI.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Creates architecture decision records (ADRs) capturing design rationale and trade-offs with `/architecture mode=adr`
2. Conducts Well-Architected reviews, C4 modeling, diagrams, SLO planning, and OpenTelemetry foundations with `/architecture`
3. Reviews code and pull requests against functional correctness and repository standards with `/code-review` (and optional Code Review canvas `hve-core-code-review`)
4. Applies workflow, Markdown, and repository-owned instructions automatically based on matching file paths
5. Builds, reviews, refactors, validates, and tests Copilot instructions, subagents, and skills with `/hve-builder`
6. Manages research and planning workflows that feed into engineering implementation with `/rpi`

## Your Lifecycle Stages

> [!NOTE]
> Tech leads primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research architecture, evaluate design options, gather evidence
> [Stage 3: Product Definition](../lifecycle/product-definition): Define architecture decisions and design specifications
> [Stage 6: Implementation](../lifecycle/implementation): Guide implementation, enforce standards
> [Stage 7: Review](../lifecycle/review): Review designs, code, and architectural compliance
> [Stage 9: Operations](../lifecycle/operations): Maintain standards, evolve architecture

## Stage Walkthrough

1. Stage 2: Discovery. Use `/rpi phase=research` to evaluate design options, research external patterns, and gather architectural evidence.
2. Stage 3: Product Definition. Create architecture decision records with `/architecture mode=adr` and generate diagrams with `/architecture mode=diagrams` (or `mode=c4`, `mode=review`, `mode=slo`).
3. Stage 6: Implementation. Guide engineers with repository `.github/instructions/` rules and `/hve-builder` for AI customization authoring.
4. Stage 7: Review. Run `/code-review` for standalone pull request feedback and `/rpi phase=review` (plus optional `/rpi phase=refine`) for implementation-against-plan validation.
5. Stage 9: Operations. Use `/hve-builder` (`mode=review`, `improve`, `refactor`, `conformance-tests`) to maintain customization artifacts as team practices mature.

## Starter Prompts

```text
/architecture mode=adr Create an ADR for adopting OpenTelemetry as our
observability standard, replacing the current custom tracing library. Cover
decision drivers around vendor neutrality and auto-instrumentation support,
alternatives like Datadog APM and Jaeger, and migration impact on existing
services.
```

```text
/architecture mode=diagrams Generate an architecture diagram for the
event-driven order processing pipeline. Show the message flow from API gateway
through the event bus to worker services, including the dead-letter queue and
monitoring integration.
```

```text
/code-review Review the current pull request focusing on architecture alignment
with docs/architecture/ patterns, API contract consistency with existing
endpoints, and test coverage for new code paths. Add vectors=performance to
check new database queries.
```

```text
/hve-builder mode=create Create a new instructions file for Python data
pipeline development. Cover pandas conventions, type hinting requirements,
virtual environment setup with uv, and testing patterns using pytest.
```

```text
/hve-builder mode=review targets=.github/plugins/delivery/instructions/hve-core/writing-style.instructions.md
Check frontmatter schema, applyTo coverage, instruction specificity, and
alignment with repository conventions.
```

```text
/hve-builder mode=conformance-tests targets=.github/plugins/base/skills/code-review/SKILL.md
Author Vally conformance test stimuli following current hve-builder guidance.
```

## Key Skills and Workflows

| Skill           | How to Invoke                                                                      | Purpose                                                       | Docs                                                               |
|-----------------|------------------------------------------------------------------------------------|---------------------------------------------------------------|--------------------------------------------------------------------|
| `architecture`  | `/architecture mode=adr\|review\|c4\|diagrams\|slo\|isa95\|telemetry`              | ADRs, Well-Architected reviews, C4, diagrams, SLOs, telemetry | [Architecture](../../reference/skills/planning/architecture)       |
| `code-review`   | `/code-review`                                                                     | Standalone PR and diff review with optional canvas            | [Code Review](../../reference/skills/coding-standards/code-review) |
| `rpi`           | `/rpi phase=research\|plan\|review\|refine\|full`                                  | Evidence-led research, planning, and acceptance review        | [RPI workflow](../../rpi/)                                         |
| `hve-builder`   | `/hve-builder mode=create\|improve\|refactor\|review\|validate\|conformance-tests` | Customization authoring, review, and Vally conformance tests  | [HVE Builder](../../reference/skills/hve-core/hve-builder)         |
| `documentation` | `/documentation mode=audit\|drift\|validate\|author\|spell-check`                  | Documentation audit, drift detection, and validation          | [Documentation](../../reference/skills/documentation/)             |
| `git-workflow`  | `/git-workflow mode=commit\|pr-github\|pr-ado\|gitlab`                             | Commits, PRs, MRs, and pipeline checks                        | [Git Workflow](../../reference/skills/git/git-workflow)            |

HVE Core ships eight workflow and governance instructions (`markdown`, `writing-style`, `hve-builder`, `copilot-tracking`, `copilot-tracking-location`, `backlog-guardrails`, `telemetry-overlay`, and `vex-standards`). Author project-specific language instructions under `.github/instructions/` with `/hve-builder` when your codebase needs local conventions.

## Tips

| Do                                                             | Don't                                                          |
|----------------------------------------------------------------|----------------------------------------------------------------|
| Create ADRs for significant design decisions                   | Make architectural choices without documented rationale        |
| Use `/code-review` to supplement manual code reviews           | Rely solely on automated review without human judgment         |
| Encode team-specific rules in `.github/instructions/`          | Repeat project conventions manually across pull requests       |
| Use `/hve-builder mode=review` before refactoring AI artifacts | Rewrite customizations without reviewing current behavior      |
| Research with `/rpi phase=research` before architecture shifts | Design without investigating existing patterns and constraints |

## Related Roles

* Tech Lead + Engineer: Architecture decisions feed implementation. Tech leads set standards and review while engineers build. See the [Engineer Guide](engineer).
* Tech Lead + Security Architect: Security architecture integrates with overall system design. Security models inform architecture decisions. See the [Security Architect Guide](security-architect).
* Tech Lead + TPM: Architecture shapes product requirements and vice versa. Design decisions affect decomposition and sprint planning. See the [TPM Guide](tpm).

## Next Steps

> [!TIP]
> See the full project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)
> Explore authoring practices for agents, instructions, and skills: [Common Standards](../../contributing/ai-artifacts-common)
> Browse coding guidance in the complete inventory: [HVE Core](../../plugins/hve-core)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
