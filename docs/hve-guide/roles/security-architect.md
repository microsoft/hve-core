---
title: Security Architect Guide
description: HVE Core support for security architects building security models, security plans, and compliance verification
sidebar_position: 7
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - security
  - security model analysis
  - risk assessment
  - compliance
estimated_reading_time: 10
---

This guide is for you if you perform security model analysis, build security plans, assess risks, define compliance requirements, or review system security posture. Security architects use consolidated Trust and Safety skills backed by read-only guard-isolated assessor and verifier subagents.

> [!CAUTION]
> The security skills and subagents in HVE Core are **assistive tools only**.
> They do not replace professional security tooling (SAST, DAST, SCA, penetration testing, compliance scanners) or qualified human review.
> All AI-generated security plans, threat models, risk registers, and incident investigation reports **must** be reviewed and validated by qualified security professionals before use.
> AI outputs may contain inaccuracies, miss critical threats, or produce recommendations that are incomplete or inappropriate for your environment.
> Never treat AI-generated security artifacts as authoritative without independent verification.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-trust-and-safety`, `hve-base`, and `hve-delivery`) in VS Code or Copilot CLI.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Creates security plans, STRIDE threat models, TM7 models, and defensive reviews with `/security`
2. Assesses software supply chain posture, OpenSSF Scorecard, SLSA, SBOM, and OpenVEX triage with `/supply-chain`
3. Evaluates Responsible AI governance (NIST AI RMF 1.0, EU AI Act technical screening) with `/responsible-ai`
4. Conducts privacy data mapping, DPIA threshold gating, and Privacy by Design reviews with `/privacy`
5. Generates qualitative risk registers with `/requirements mode=risk-register` and runs formal incident triage and RCA with `/investigation`
6. Supports codebase security research (`/rpi phase=research`) and opt-in security code reviews (`/code-review vectors=security,sssc,rai,privacy`)

## Your Lifecycle Stages

> [!NOTE]
> Security architects primarily operate in these lifecycle stages:
>
> [Stage 2: Discovery](../lifecycle/discovery): Research security requirements, investigate threat landscape, gather evidence
> [Stage 3: Product Definition](../lifecycle/product-definition): Define security models, security specifications, and compliance requirements
> [Stage 7: Review](../lifecycle/review): Validate implementation against security requirements
> [Stage 9: Operations](../lifecycle/operations): Monitor security posture, update security models, manage incident response

## Stage Walkthrough

1. Stage 2: Discovery. Use `/rpi phase=research` to investigate the threat landscape, existing security controls, and compliance requirements for your system.
2. Stage 3: Product Definition. Run `/security mode=planning` to generate a security plan with STRIDE threat models, attack vectors, and mitigation strategies.
3. Stage 3: Product Definition. Run `/supply-chain mode=posture` or `mode=planning` to assess supply chain security posture against OpenSSF standards.
4. Stage 3: Product Definition. Run `/responsible-ai mode=planning` when the project includes AI/ML components, and `/privacy mode=planning` when personal data is processed.
5. Stage 3: Product Definition. Use `/requirements mode=risk-register` to document component-level risks with severity ratings, likelihood, and mitigation plans.
6. Stage 7: Review. Use `/security mode=review` (or `mode=drift`), `/supply-chain mode=vex`, `/code-review vectors=security`, and `/rpi phase=review` to validate implementation against approved security requirements.
7. Stage 9: Operations. Run formal operational incident triage
   (`/investigation mode=triage`), falsifiable root cause analysis
   (`/investigation mode=rca`), or postmortems (`/investigation mode=postmortem`)
   via direct `/slash` invocation (`disable-model-invocation: true`), use `/rpi`
   for codebase research and fixes, and update security models as the system
   evolves. For confirmed security breaches, unauthorized access, or credential
   compromise, stop operational RCA immediately and escalate to human-led
   security incident command.

## Starter Prompts

```text
/security mode=planning Generate a security plan for our customer-facing REST
API gateway. Cover OAuth 2.0 authentication with Azure AD B2C, PII data
classification in user profiles, PCI DSS compliance for payment flows, and
STRIDE analysis covering injection attacks and broken access control.
```

```text
/requirements mode=risk-register Assess and document risks for the payment
processing module. Focus on PCI DSS compliance gaps, injection vulnerabilities
in transaction inputs, and key management for encryption at rest.
```

```text
/investigation mode=rca Investigate intermittent 503 TLS handshake failures
following a scheduled certificate rotation on the ingress gateway. Establish
onset alignment, build falsifiable root-cause hypotheses, and verify scope
coverage without modifying production systems.
```

> [!IMPORTANT]
> If triage or RCA evidence confirms or strongly indicates a security breach, customer PII exposure, unauthorized access, or credential compromise, stop operational `/investigation` immediately, preserve source-system evidence without modifying targets, and escalate to human-led security incident command.

```text
/supply-chain mode=posture Assess this repository's supply chain security
posture.
```

```text
/responsible-ai mode=planning Assess responsible AI risks based on the security
plan.
```

```text
/rpi phase=research Research security patterns for GraphQL APIs, focusing on
query depth limiting to prevent DoS, field-level authorization approaches,
disabling introspection in production, and input validation for nested mutation
arguments.
```

## Key Skills and Workflows

| Skill            | How to Invoke                                                | Purpose                                                            | Docs                                                         |
|------------------|--------------------------------------------------------------|--------------------------------------------------------------------|--------------------------------------------------------------|
| `security`       | `/security mode=planning\|review\|drift\|tm7\|code-scanning` | Security plans, STRIDE/TM7 models, defensive reviews, alert triage | [Security](../../reference/skills/security/)                 |
| `supply-chain`   | `/supply-chain mode=posture\|planning\|vex`                  | OpenSSF/SLSA/SBOM posture and OpenVEX vulnerability triage         | [Supply Chain](../../reference/skills/security/supply-chain) |
| `responsible-ai` | `/responsible-ai mode=planning\|review\|mural`               | NIST AI RMF 1.0 and EU AI Act governance and review                | [Responsible AI](../../reference/skills/rai/responsible-ai)  |
| `privacy`        | `/privacy mode=planning\|review\|dpia\|retention`            | Data mapping, DPIA threshold gating, and Privacy by Design reviews | [Privacy](../../reference/skills/privacy/)                   |
| `requirements`   | `/requirements mode=risk-register`                           | Component risk assessment and documentation                        | [Requirements](../../reference/skills/planning/requirements) |
| `investigation`  | `/investigation mode=triage\|rca\|postmortem`                | Formal incident triage and RCA (direct `/slash` only)              | [Investigation](../../reference/skills/investigation/)       |
| `rpi`            | `/rpi phase=research` or `/rpi phase=review`                 | Security-focused codebase research and plan acceptance review      | [RPI workflow](../../rpi/)                                   |

When isolation boundaries are required, these skills dispatch read-only guard-isolated subagents (`security-assessor`, `security-verifier`, `cve-reachability-assessor`, `privacy-control-assessor`, `rai-governance-assessor`, `evidence-collector`) automatically.

## Tips

| Do                                                                    | Don't                                                           |
|-----------------------------------------------------------------------|-----------------------------------------------------------------|
| Start with `/security mode=planning` for structured threat models     | Create ad-hoc security notes without structured security models |
| Use `/requirements mode=risk-register` for each significant component | Track risks informally or skip risk documentation               |
| Research the threat landscape before defining mitigations             | Assume security models from other projects directly apply       |
| Update security models as the system architecture evolves             | Treat security plans as static, one-time documents              |
| Map security requirements to specific lifecycle stages                | Isolate security from the broader product lifecycle             |
| Run `/supply-chain` after `/security` for pipeline assessment         | Skip supply chain assessment for deployable pipelines           |
| Use `/responsible-ai` for any project with AI/ML components           | Apply RAI assessment to purely non-AI systems                   |

## Related Roles

* Security Architect + TPM: Security requirements integrate into BRDs and PRDs. Security models inform product specifications and compliance gates. See the [TPM Guide](tpm).
* Security Architect + Tech Lead: Security architecture decisions align with overall system design. Security models shape architectural choices. See the [Tech Lead Guide](tech-lead).
* Security Architect + SRE: Operational security, incident response, and monitoring bridge security planning with production operations. See the [SRE / Operations Guide](sre-operations).

## Next Steps

> [!TIP]
> Browse the complete HVE Core inventory: [HVE Core](../../plugins/hve-core)
> Plan responsible AI assessments: [Responsible AI Planning](../../agents/rai-planning/)
> Review the security model documentation: [Security Model](../../security/security-model)
> See how security fits the project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)

---

> [!IMPORTANT]
> Security-specific tooling covers Stage 2, Stage 3, Stage 7, and Stage 9. Stages 4 through 6 and Stage 8 use `/backlog`, `/rpi`, and `/git-workflow`.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
