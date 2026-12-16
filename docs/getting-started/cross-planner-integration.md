---
title: Cross-Planner Integration
description: How the Accessibility, Security, RAI, and SSSC planners share evidence records and deterministic signals through reference fields and a shared evidence-register schema
sidebar_position: 11
sidebar_label: Cross-Planner Integration
keywords:
  - cross-planner integration
  - accessibility planner
  - security planner
  - RAI planner
  - SSSC planner
  - evidence register
author: Microsoft
ms.date: 2026-12-14
ms.topic: concept
estimated_reading_time: 4
---

The Trust and Safety planning skills (`/accessibility`, `/security`, `/responsible-ai`, and `/supply-chain` in `hve-trust-and-safety` and All) share work rather than duplicating it. When two or more planning workflows run against the same project, they exchange evidence records and deterministic signals through reference fields and a shared evidence-register schema.

> [!NOTE]
> Integration is opportunistic. Each skill runs standalone. The flows below activate only when the partner artifact is present in the same session or tracking directory.

## How Sharing Works

| Mechanism             | How it works                                                                                                                                                                                               |
|-----------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Evidence register     | Accessibility evidence records follow the `evidenceRegister` entry shape in `accessibility-state.schema.json` and carry stable ids and `sourceUri` values, so other planning skills cite them by reference |
| Reference fields      | Entry modes set fields such as `securityPlanRef` and `raiPlanRef` in `state.json`, linking the accessibility plan to its upstream source                                                                   |
| Deterministic signals | The `/security` codebase profiler and the `/accessibility` profiler emit overlapping signals that each can consume as hints                                                                                |

## Integration Matrix

| Direction                | Mechanism                                                                                                                                                                                  | Trigger                                                                                              |
|--------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------|
| Accessibility → Security | Shared evidence-entry shape compatible with security plan evidence records. Accessibility evidence records carry stable ids and `sourceUri` values that security reports cite by reference | `/security mode=review` encounters auth or content-rendering paths flagged as accessibility-relevant |
| Accessibility → RAI      | Planning Phase 4 raises a Responsible AI escalation and sets `raiPlanRef` when the project profile declares AI-generated UI, generated alt text, or generated captions                     | Discovery phase tags `aiGeneratedSurfaces: true`                                                     |
| Accessibility → SSSC     | Section 508 and EN 301 549 evidence records use the shared evidence-entry shape, so `/supply-chain` can cross-reference entries by stable id and `sourceUri`                               | Supply-chain Phase 4 (Gap Analysis) runs with the accessibility plan present                         |
| RAI → Accessibility      | Responsible AI risk classification escalates to `coga` blocking controls when impacted populations include cognitive disability users                                                      | Responsible AI Phase 2 prohibited-uses screen flagged "vulnerable populations"                       |
| Security → Accessibility | Security codebase profiler shares deterministic signals. The accessibility profiler may consume the same signals output as a hint                                                          | Both workflows run in the same session                                                               |

## Recommended Order

When several Trust and Safety planning skills apply to one project, run them so upstream evidence is available to downstream gates:

1. `/security mode=planning` establishes the surface inventory and AI/ML flags.
2. `/responsible-ai mode=planning` classifies risk and flags AI-generated UI for synthetic-content review.
3. `/accessibility mode=planning` reuses both, then maps success criteria and produces evidence.
4. `/supply-chain mode=planning` consumes accessibility evidence for procurement gates.

This order is a recommendation, not a requirement. Each skill detects available upstream artifacts and adapts.

## Next Steps

* [Accessibility Planner](../agents/accessibility/accessibility-planner) for the full accessibility planning reference.
* [Accessibility Planner Quickstart](accessibility-planner) for a five-minute walkthrough.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
