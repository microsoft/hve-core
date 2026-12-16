---
title: Accessibility Planner Quickstart
description: A five-minute walkthrough of starting the Accessibility Planner, selecting frameworks, mapping success criteria, and handing off a dual-format backlog
sidebar_position: 10
sidebar_label: Accessibility Planner Quickstart
keywords:
  - accessibility planner
  - quickstart
  - WCAG 2.2
  - Section 508
  - getting started
author: Microsoft
ms.date: 2026-12-14
ms.topic: tutorial
estimated_reading_time: 5
---

This quickstart walks through a first accessibility planning session using the `/accessibility` skill: starting discovery, selecting frameworks, mapping success criteria, and handing off a dual-format backlog. The full workflow reference lives in [Accessibility Planner](../agents/accessibility/accessibility-planner).

> [!NOTE]
> Accessibility planning produces planning artifacts, not a conformance certification. Findings require review by a qualified accessibility professional.

## Prerequisites

* The HVE Core plugin (`hve-core` or `hve-trust-and-safety`) or extension installed (see [HVE Core Identity and Channels](packages)).
* A workspace with the product surfaces you intend to assess, or a PRD, BRD, RAI plan, or security plan to seed Phase 1.

## Step 1: Start Planning

Invoke `/accessibility mode=planning` in Copilot CLI, or `/hve-core:accessibility mode=planning` (or `/hve-trust-and-safety:accessibility mode=planning`) in VS Code. The skill reads or creates `state.json` under `.copilot-tracking/accessibility/{project-slug}/` and begins Phase 1 (Discovery).

If no upstream artifact exists, the workflow enters capture mode and asks three to five focused questions per turn to build the surface inventory, audience scope, and regulatory drivers. If a PRD, BRD, RAI plan, or security plan exists, the matching entry mode pre-populates discovery and asks you to confirm the extracted values.

## Step 2: Select Frameworks

At Phase 2, the workflow presents the five supported frameworks as a multi-select, with `wcag-22@AA` and `section-508` pre-checked as defaults:

* `wcag-22`: WCAG 2.2 success criteria
* `aria-apg`: ARIA Authoring Practices
* `coga`: Cognitive Accessibility
* `section-508`: Section 508 (Revised)
* `en-301-549`: EN 301 549

Confirm the conformance level for each framework you keep, and record a reason for any framework you disable.

## Step 3: Map Success Criteria

In Phase 3, `/accessibility` maps your in-scope surfaces against the selected frameworks. Each success criterion resolves to a target compliance state with an evidence pointer. Criteria shared across frameworks emit cross-references so you map them once.

## Step 4: Assess Risk and Evidence

Phases 4 and 5 classify the plan-level risk tier and build the evidence register, tradeoff log, and work-item seeds. For each unresolved gap, you record either a mitigation or an accept-with-tradeoff decision.

## Step 5: Hand Off the Backlog

At Phase 6, `/accessibility` asks which tracking system to render for (ADO, GitHub, or both) unless your preferences already record one. It then renders the work-item seeds, attaches autonomy tiers, sanitizes content, and emits the planning disclaimer. The backlog files land in:

* ADO: `.copilot-tracking/workitems/backlog/{project-slug}-a11y/work-items.md`
* GitHub: `.copilot-tracking/github-issues/discovery/{project-slug}-a11y/issues-plan.md`

Import the format that matches your tracking system. The phase closes only after you confirm the rendered backlog.

## Next Steps

* [Cross-Planner Integration](cross-planner-integration) for how accessibility evidence flows to and from `/security`, `/responsible-ai`, and `/supply-chain`.
* [Accessibility Reviewer](../agents/accessibility/accessibility-reviewer) to audit a codebase against the same frameworks with `/accessibility mode=review`.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
