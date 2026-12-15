---
title: HVE Core Vally 0.23.0 Evaluation Suite
description: Isolated offline behavioral contract suite and bounded maintainer pilot harness for microsoft/hve-core
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - evals
  - vally
  - skills
  - subagents
  - conformance
---
<!-- cspell:ignore OPTOUT -->

This private Node package pins `@microsoft/vally-cli@0.23.0` separately from the repository root. Ordinary PR validation and local development run only offline spec linting and deterministic synthetic-trajectory contract tests with zero paid model calls.

## Layout

* `specs/`: Seven native Vally `0.23.0` spec files covering 84 baseline behavioral obligations (66 catalog contracts plus 18 skill-native `investigation` contracts):
  * `hve-base.eval.yaml`: 8 contracts for the 4 model-invocable `hve-base` skills.
  * `hve-delivery.eval.yaml`: 8 contracts for the 3 model-invocable `hve-delivery` skills plus manual-only `investigation`.
  * `hve-planning.eval.yaml`: 18 contracts for the 9 model-invocable `hve-planning` skills.
  * `hve-trust-and-safety.eval.yaml`: 10 contracts for the 5 model-invocable `hve-trust-and-safety` skills.
  * `hve-experimentation.eval.yaml`: 8 contracts for the 4 opt-in manual-only `hve-experimentation` skills.
  * `isolated-subagents.eval.yaml`: 14 contracts for the 7 guard-isolated `.agent.md` subagents.
  * `investigation.eval.yaml`: 18 skill-native contracts for the consolidated `investigation` skill (8 structured decision and A/B evidence-flip contracts, 6 approval/handoff/triage/postmortem behavioral contracts, and 4 local synthetic MCP double scenarios tagged `requires: local-mcp`).
* `fixtures/`: Strictly inert synthetic inputs staged for deterministic contracts, including the 3 ported RCA decision fixtures under `fixtures/investigation/` and the local stdio synthetic MCP double under `fixtures/investigation-mcp-double/`.
* `scripts/`: Offline spec linter, contract helpers, and bounded maintainer-only pilot runner (automatically defers LLM judge and `local-mcp` scenarios by default).
* `tests/`: Node test suite (`node --test`) verifying strict linting, full 84-obligation coverage, `investigation` structured decision/evidence-flip/Barnard-orientation contracts, synthetic MCP double protocol/redaction/post-decline checkpoint tests, and synthetic trajectory grading via `vally grade`.

## Commands

Run from `evals/` after `npm ci`:

```bash
npm run lint:eval-specs
npm run test:eval-contracts
```

Funded live execution is maintainer-only through `.github/workflows/evals.yml` (`workflow_dispatch`) and invokes `npm run ci:eval:pilot` under strict budget caps (at most 8 deterministic cases, 2 workers, 1 trial, `--max-retries 0`, `--timeout 90s`, `--require-pass`, private `COPILOT_HOME`, `VALLY_TELEMETRY_OPTOUT=1`, and zero PR comments). The retired paid paired RCAEval benchmark (`evals/rca-real-world/`) is excluded from this suite and remains opt-in for a separate follow-up.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
