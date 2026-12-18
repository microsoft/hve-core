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
    BRD Planner workflow alignment: ASR-brd-alignment
    RPI Planner workflow alignment: ASR-rpi-alignment
---

# 9999. Fixture base ADR

This ADR incorrectly pairs with the BRD Planner and RPI Planner during ingest.

## Context

This ADR validates registry-driven consistency checks. It cites
`scripts/linting/Validate-AdrConsistency.ps1` and
`scripts/linting/Modules/AdrConsistency.psm1` directly so the affected-components
audit passes.

## Decision Drivers

* BRD Planner workflow alignment
* RPI Planner workflow alignment

## Considered Options

* Adopt registry-driven validation
* Keep ad-hoc reviewer checks

## Decision Outcome

Chosen option: Adopt registry-driven validation.

| Driver                         | Adopt registry-driven validation | Keep ad-hoc reviewer checks |
|--------------------------------|----------------------------------|-----------------------------|
| BRD Planner workflow alignment | yes                              | partial                     |
| RPI Planner workflow alignment | yes                              | partial                     |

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
