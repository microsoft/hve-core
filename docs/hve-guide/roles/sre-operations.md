# SRE / Operations Guide

This guide is for you if you manage infrastructure, handle incidents, deploy systems, maintain CI/CD pipelines, or ensure production reliability. SRE and operations engineers use consolidated HVE Core skills spanning infrastructure as code, formal incident investigation, supply chain security, and deployment automation.

> [!CAUTION]
> The security and investigation skills referenced in this guide are **assistive tools only**.
> They do not replace professional security tooling (SAST, DAST, SCA, penetration testing, compliance scanners) or qualified human review.
> All AI-generated security plans, threat models, risk registers, and incident reports **must** be reviewed and validated by qualified professionals before use.
> AI outputs may contain inaccuracies, miss critical threats, or produce recommendations that are incomplete or inappropriate for your environment.
> Never treat AI-generated security artifacts as authoritative without independent verification.

## Recommended Installation

> [!TIP]
> Install the [HVE Core plugin](../../getting-started/methods/cli-plugins) (`hve-core` for All, or focused `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, and `hve-base`) in VS Code or Copilot CLI. Focused installs need `hve-planning` for `/architecture` (SLOs, load tests, and telemetry foundations) and `telemetry-overlay`, `hve-trust-and-safety` for `/security` and `/supply-chain`, `hve-delivery` for `/investigation` and `/git-workflow`, and `hve-base` for `/rpi` and `/code-review`.
>
> To copy HVE Core into your repository, invoke `/hve-setup`. It copies the full non-experimental set declared by root `plugin.json`. See the [Installation Guide](../../getting-started/install).

## What HVE Core Does for You

1. Runs formal incident triage, falsifiable root cause analysis, and postmortem reporting with `/investigation` (direct `/slash` only)
2. Plans SLOs, load tests, and OpenTelemetry telemetry foundations with `/architecture` and the `telemetry-overlay` instruction
3. Validates dependency pinning, OpenSSF posture, and OpenVEX triage with `/supply-chain` and `/security`
4. Coordinates Plan-first infrastructure changes and reviews them with `/rpi` and `/code-review`
5. Manages Git workflows for infrastructure repositories with `/git-workflow`

HVE Core does not ship automatic Terraform, Bicep, Kubernetes, Bash, or PowerShell language instructions. Author repository-owned IaC rules under `.github/instructions/` when your team enforces environment or module conventions automatically.

## Your Lifecycle Stages

> [!NOTE]
> SRE / Operations engineers primarily operate in these lifecycle stages:
>
> [Stage 1: Setup](../lifecycle/setup): Configure environments, install tooling, set up infrastructure
> [Stage 3: Product Definition](../lifecycle/product-definition): Define infrastructure requirements, SLOs, and operational specifications
> [Stage 6: Implementation](../lifecycle/implementation): Build infrastructure, write IaC, configure pipelines
> [Stage 8: Delivery](../lifecycle/delivery): Deploy infrastructure, validate environments, release changes
> [Stage 9: Operations](../lifecycle/operations): Monitor systems, handle incidents, maintain production

## Stage Walkthrough

1. Stage 1: Setup. Configure your development environment and install HVE Core tooling using the [Getting Started guide](../../getting-started/install). Set up IaC project structure for your infrastructure repository.
2. Stage 3: Product Definition. Define infrastructure requirements, SLOs (`/architecture mode=slo`), and telemetry foundations (`/architecture mode=telemetry`). Use `/security mode=planning` for infrastructure security planning.
3. Stage 3: Product Definition. Run `/supply-chain mode=posture` or `mode=planning` to assess supply chain security of CI/CD pipelines and deployment infrastructure.
4. Stage 6: Implementation. Write infrastructure code following your repository's `.github/instructions/` conventions and telemetry foundations. Use `/rpi phase=implement` (or `/rpi phase=full`) for approved multi-file changes.
5. Stage 8: Delivery. Deploy infrastructure changes through CI/CD pipelines. Use `/git-workflow mode=commit` for conventional commits and `/git-workflow mode=pr-github` (or `mode=pr-ado`) for infrastructure PRs, paired with `/code-review`.
6. Stage 9: Operations. Handle operational outages with direct
   `/investigation mode=triage` (live triage), `/investigation mode=rca`
   (falsifiable root cause analysis), or `/investigation mode=postmortem`, which
   set `disable-model-invocation: true` so they run only when you invoke them
   explicitly. Escalate confirmed security breaches, unauthorized access, or
   credential compromise immediately to human-led security incident command
   instead of running operational RCA. Use `/rpi` (`phase=research` or
   `phase=full`) for codebase exploration and approved fixes.

## Starter Prompts

```text
/investigation mode=triage Investigate elevated 503 errors on the /api/orders
endpoint. Error rate increased from 0.1% to 12% starting at 14:30 UTC. The
service runs on 3 Kubernetes pods in the production-east cluster. Gather
evidence from pod logs, recent deployments, and upstream dependency health.
```

```text
/investigation mode=postmortem Draft a postmortem for a storage bucket
misconfiguration incident. Include timeline reconstruction, contributing
factors, containment steps, and concrete remediation actions.
```

```text
/security mode=planning Create a security plan for the Kubernetes ingress
controller cluster. Cover TLS termination and certificate rotation automation,
network policy rules for namespace isolation, WAF configuration for OWASP Top
10 protection, and audit logging for ingress configuration changes.
```

```text
/supply-chain mode=posture Assess the supply chain security posture for our
CI/CD pipeline and container infrastructure.
```

```text
/code-review Review the infrastructure PR for the Redis cache cluster change,
with vectors=security,sssc to verify encryption and pinned dependencies.
```

```text
/git-workflow mode=pr-github Create a PR for infrastructure changes
```

```text
/rpi phase=implement Implement Terraform infrastructure for the Redis cache
cluster in the staging environment following the approved plan. Use existing
module patterns in infra/modules/. Configure a 3-node cluster with 6GB memory,
automatic failover, and encryption at rest.
```

## Key Skills and Workflows

| Skill           | How to Invoke                                                    | Purpose                                                             | Docs                                                  |
|-----------------|------------------------------------------------------------------|---------------------------------------------------------------------|-------------------------------------------------------|
| `investigation` | `/investigation mode=triage\|rca\|postmortem`                    | Formal incident triage, RCA, and postmortems (direct `/slash` only) | [Investigation](../../reference/skills/investigation) |
| `rpi`           | `/rpi phase=research\|plan\|implement\|review\|full`             | Structured infrastructure investigation, planning, and delivery     | [RPI workflow](../../rpi/)                            |
| `code-review`   | `/code-review`                                                   | Pull request review for infrastructure changes with optional canvas | [Code Review](../../reference/skills/code-review)     |
| `security`      | `/security mode=planning\|review\|drift\|tm7`                    | Infrastructure security planning and threat modeling                | [Security](../../reference/skills/security)           |
| `supply-chain`  | `/supply-chain mode=posture\|planning\|vex`                      | Supply chain security assessment and OpenVEX triage                 | [Supply Chain](../../reference/skills/supply-chain)   |
| `architecture`  | `/architecture mode=slo\|telemetry\|review`                      | SLO budgets, load testing, and OpenTelemetry foundations            | [Architecture](../../reference/skills/architecture)   |
| `git-workflow`  | `/git-workflow mode=commit\|merge\|pr-github\|pr-ado\|build-ado` | Conventional commits, merges, PRs, and build status                 | [Git Workflow](../../reference/skills/git-workflow)   |

Add repository-owned IaC instructions under `.github/instructions/` when your organization enforces custom Terraform, Bicep, or shell deployment rules alongside HVE Core's telemetry and security skills.

## Tips

| Do                                                                  | Don't                                                   |
|---------------------------------------------------------------------|---------------------------------------------------------|
| Keep repo-specific IaC conventions in `.github/instructions/`       | Repeat deployment rules manually in every prompt        |
| Invoke `/investigation` explicitly for production outages and RCA   | Expect `/investigation` to auto-trigger on routine bugs |
| Use `/rpi phase=research` for codebase and architecture exploration | Change production infrastructure without checking norms |
| Review infrastructure PRs with `/code-review`                       | Merge infrastructure changes without code review        |
| Use `/git-workflow mode=commit` for consistent conventional history | Write ad-hoc commit messages for infrastructure changes |

## Related Roles

* SRE + Security Architect: Operational security, incident response, and monitoring connect security planning with production operations. Security models inform operational controls. See the [Security Architect Guide](security-architect).
* SRE + Engineer: Production reliability requires collaboration between infrastructure operations and feature development. Deployment pipelines serve both roles. See the [Engineer Guide](engineer).
* SRE + Tech Lead: Infrastructure architecture decisions shape operational practices. IaC standards maintain consistency across environments. See the [Tech Lead Guide](tech-lead).

## Next Steps

> [!TIP]
> Browse the complete HVE Core inventory: [HVE Core](../../plugins/hve-core)
> Review security guidance: [Security Documentation](../../security/)
> See how operations fits the project lifecycle: [AI-Assisted Project Lifecycle](../lifecycle/)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
