# Accessibility Planner Quickstart

Run an accessibility planning session with `/accessibility` to inventory product surfaces, select standards, map success criteria, and render a tracker-ready backlog. For the full workflow reference, see [Accessibility Planner](../agents/accessibility/accessibility-planner).

> [!NOTE]
> Accessibility planning produces planning artifacts, not conformance certification. Findings require review by a qualified accessibility specialist.

## Prerequisites

* The HVE Core plugin (`hve-core` or `hve-trust-and-safety`) or VS Code extension installed (see [Installing HVE Core](install) and [HVE Core Identity and Channels](packages)).
* A workspace containing the product surfaces to assess, or an upstream PRD, BRD, Responsible AI plan, or security plan to seed Phase 1.

## Step 1: Start Planning

Invoke `/accessibility mode=planning` in Copilot CLI, select `accessibility` with `mode=planning` in GitHub Copilot App, or run `/hve-core:accessibility mode=planning` (`/hve-trust-and-safety:accessibility mode=planning` for the focused plugin) in VS Code. The skill reads or creates `state.json` under `.copilot-tracking/accessibility/{project-slug}/` and begins Phase 1 (Discovery).

Without an upstream artifact, the workflow enters capture mode and asks focused questions per turn to build the surface inventory, audience scope, and regulatory drivers. When a PRD, BRD, Responsible AI plan, or security plan exists, the matching entry mode pre-populates discovery and asks you to confirm extracted values.

## Step 2: Select Frameworks

At Phase 2, the workflow offers the supported accessibility frameworks as a multi-select, with `wcag-22@AA` and `section-508` selected by default:

* `wcag-22`: WCAG 2.2 success criteria
* `aria-apg`: ARIA Authoring Practices
* `coga`: Cognitive Accessibility
* `section-508`: Section 508 (Revised)
* `en-301-549`: EN 301 549

Confirm the conformance level for each framework you keep, and record a reason for any framework you disable.

## Step 3: Map Success Criteria

In Phase 3, `/accessibility` maps your in-scope surfaces against the selected frameworks. Each success criterion resolves to a target compliance state with an evidence pointer. Criteria shared across frameworks emit cross-references so you map them once.

## Step 4: Assess Risk and Evidence

Phases 4 and 5 classify the plan-level risk tier and build the evidence register, tradeoff log, and work-item seeds. For each unresolved gap, record either a mitigation or an accept-with-tradeoff decision.

## Step 5: Hand Off the Backlog

At Phase 6, `/accessibility` asks which tracker format to render (Azure DevOps, GitHub, or both) unless your preferences already record one. It attaches autonomy tiers, sanitizes content, emits the planning disclaimer, and writes backlog files to:

* Azure DevOps: `.copilot-tracking/workitems/backlog/{project-slug}-a11y/work-items.md`
* GitHub: `.copilot-tracking/github-issues/discovery/{project-slug}-a11y/issues-plan.md`

Import the format matching your tracker. The phase closes only after you confirm the rendered backlog.

## Next Steps

* See [Cross-Planner Integration](cross-planner-integration) for how accessibility evidence flows across `/security`, `/responsible-ai`, and `/supply-chain`.
* Audit an existing codebase against the same frameworks with `/accessibility mode=review` in [Accessibility Reviewer](../agents/accessibility/accessibility-reviewer).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
