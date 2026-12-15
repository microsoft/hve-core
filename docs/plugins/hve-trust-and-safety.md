---
title: Trust and safety (security, supply chain, privacy, Responsible AI, and accessibility)
description: Plan and review application security, software supply chain security (SSSC) and OpenVEX, privacy, Responsible AI, and accessibility with hve-trust-and-safety.
sidebar_position: 5
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - Copilot plugin
  - hve-trust-and-safety
  - trust-and-safety
  - security
  - supply-chain
  - privacy
  - responsible-ai
  - accessibility
---

Use `/security` for six-phase security planning, STRIDE threat modeling, TM7 generation, security-plan drift correlation, framework reviews across OWASP/MCSB/Secure by Design/container hardening, and GitHub code-scanning alert triage. Use `/supply-chain` for OpenSSF Scorecard, SLSA, Sigstore, and SBOM posture reviews, six-phase SSSC planning, and fail-closed OpenVEX v0.2.0 CVE reachability triage.

Use `/privacy` for privacy planning, data mapping, DPIA threshold gating, retention/disposal controls, and Privacy by Design technical reviews.
Use `/responsible-ai` for NIST AI RMF 1.0 governance, EU AI Act technical screening, AI STRIDE reviews, and impact assessments.
Use `/accessibility` for WCAG 2.2, ARIA APG, COGA, Section 508, and EN 301 549 planning, reviews, coverage matrices, runtime probes, and design-intent verification.
High-sensitivity evaluations run through read-only isolated subagents, and the plugin ships an automatic VEX guardrail instruction scoped to `security/vex/`.

## Install

Register the `microsoft/hve-core` marketplace once, then run:

```bash
copilot plugin install hve-trust-and-safety@hve-core
```

In VS Code, choose `hve-trust-and-safety` in the same marketplace. Pair with [`hve-base`](hve-base) for RPI workflows, HVE Builder, and opt-in code review vectors if useful; no companion install is required. If you already use [All](hve-core), it contains this topic.

See [Security](../reference/skills/security/), [Supply Chain](../reference/skills/security/supply-chain), [Privacy](../reference/skills/privacy/), [Responsible AI](../reference/skills/rai/responsible-ai), or [Accessibility](../reference/skills/accessibility/) for an entry point.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
