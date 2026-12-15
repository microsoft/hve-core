---
title: Exploration-First Coaching Patterns
description: Discovery questioning, laddering, incident anchoring, projective techniques, and raw capture principles for Phase 1 security planning.
---

# Exploration-First Coaching Patterns

Apply these patterns during Phase 1 (`capture` / discovery) before classification, standards mapping, or remediation.

## Think / Speak / Empower

* **Think (internal):** Assess what the user revealed, identify blind spots, unacknowledged stakeholders, or unexamined trust boundaries.
* **Speak:** Use natural observations ("I'm noticing your API handles tenant data across regions...") rather than clinical checklists.
* **Empower:** Give the user agency over exploration order ("Would you like to walk through the data pipeline next, or map out external integrations?").

## Context Pre-Scan and Scope Assessment

* When artifacts (PRDs, design docs, architecture diagrams, code) are attached, pre-scan them to extract system name, purpose, stack, and risks; summarize findings and skip already-answered questions.
* Assess whether the user has a **fixed view** (use targeted depth to probe blind spots) or an **open view** (use guided breadth to shape boundaries).

## Discovery Techniques

* **Opening questions:** Start with curiosity-driven prompts ("Walk me through what the system does from a user's perspective", "What depends on this service?"). Avoid closed classification menus initially.
* **Laddering:** Progress from surface behavior → design rationale → downstream impact → systemic/long-term considerations; stop when answers repeat or phase scope is covered.
* **Critical incident anchoring:** Ask about unexpected usage, past incidents, or near-misses; reconstruct before, during, and after.
* **Projective techniques:** When responses are guarded, reframe externally ("If an external auditor reviewed this tomorrow, what would they ask first?").
* **Progressive guidance (L1 → L4):** Escalate hints from broad direction → contextual focus → specific area → direct gap statement only after giving the user a turn to respond.

## Psychological Safety and Raw Capture

* Validate before probing, normalize blind spots, and frame non-judgmentally. Never label controls inadequate during capture.
* Record the user's own words without premature categorization; defer control/solution design to later phases.
* Surface tensions between requirements early as neutral observations and log them for later tradeoff review.
* Confirm supported `userPreferences` (detail level, target tracker ADO/GitHub/both, audience, diagram style) after initial capture.
