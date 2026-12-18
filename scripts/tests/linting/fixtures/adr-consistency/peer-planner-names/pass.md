---
title: Fixture base ADR
description: Pass fixture baseline.
affected_components:
  - scripts/linting/Validate-AdrConsistency.ps1
  - scripts/linting/Modules/AdrConsistency.psm1
success_criteria:
  - metric: validator-runs-in-ci
    target: zero failures per PR
    measurement_window: per-PR
    source: README.md
decisionMetadata:
  driverToTriggerMap:
    Coverage of the security and responsible-ai skills: ASR-security-responsible-ai
    Coverage of the supply-chain and architecture skills: ASR-supply-chain-architecture
---

# 9999. Fixture base ADR

This ADR references the consolidated security, responsible-ai, supply-chain, and
architecture skills for decision validation.

## Context

This ADR validates registry-driven consistency checks. It cites
`scripts/linting/Validate-AdrConsistency.ps1` and
`scripts/linting/Modules/AdrConsistency.psm1` directly so the affected-components
audit passes.

## Decision Drivers

* Coverage of the security and responsible-ai skills
* Coverage of the supply-chain and architecture skills

## Considered Options

* Adopt registry-driven validation
* Keep ad-hoc reviewer checks

## Decision Outcome

Chosen option: Adopt registry-driven validation.

| Driver                                               | Adopt registry-driven validation | Keep ad-hoc reviewer checks |
|------------------------------------------------------|----------------------------------|-----------------------------|
| Coverage of the security and responsible-ai skills   | yes                              | partial                     |
| Coverage of the supply-chain and architecture skills | yes                              | partial                     |

### Consequences

#### Good consequences

* Reviewer load drops without per-ADR drift checks.

#### Bad consequences

* Risk: Registry maintenance lags behind taxonomy growth.

#### Neutral consequences

* Validator output joins existing CI logs.

## Risks and Mitigations

| Risk                                             | Mitigation                              |
|--------------------------------------------------|-----------------------------------------|
| Registry maintenance lags behind taxonomy growth | Schedule registry reviews each release. |

## Confirmation

A focused pytest suite confirms each rule fires. The validator emits machine-readable JSON for CI.

## More Information

See `scripts/linting/Validate-AdrConsistency.ps1` and `scripts/linting/Modules/AdrConsistency.psm1` for canonical wiring.

## Affected Components

* scripts/linting/Validate-AdrConsistency.ps1
* scripts/linting/Modules/AdrConsistency.psm1
