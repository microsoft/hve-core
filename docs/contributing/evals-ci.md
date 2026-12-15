---
title: Evals in CI
description: Offline Vally 0.23.0 behavioral contracts, credential boundary, and maintainer-only funded pilot rules for hve-core CI
sidebar_position: 11
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - evals
  - vally
  - ci
  - copilot
  - github actions
estimated_reading_time: 4
---
<!-- cspell:ignore OPTOUT -->

This guide covers the offline Vally `0.23.0` evaluation contract suite in `evals/`, the `.github/workflows/evals.yml` workflow, and the credential and privacy boundaries for maintainer-triggered funded pilot runs.

## Offline PR Gate vs Funded Pilot

Ordinary pull requests and merge groups never execute paid model trials and never receive model credentials. The isolated `evals/` Node package pins `@microsoft/vally-cli@0.23.0` separately from the root `package.json` and owns 84 baseline behavioral contracts (66 core catalog obligations plus 18 skill-native `investigation` contracts) across seven specs under `evals/specs/`:

| Spec File                                    | Coverage                                                                | Contracts |
|----------------------------------------------|-------------------------------------------------------------------------|-----------|
| `evals/specs/hve-base.eval.yaml`             | 4 model-invocable `hve-base` skills (positive and near-miss negative)   | 8         |
| `evals/specs/hve-delivery.eval.yaml`         | 3 model-invocable skills plus manual-only `investigation`               | 8         |
| `evals/specs/hve-planning.eval.yaml`         | 9 model-invocable `hve-planning` skills                                 | 18        |
| `evals/specs/hve-trust-and-safety.eval.yaml` | 5 model-invocable `hve-trust-and-safety` skills                         | 10        |
| `evals/specs/hve-experimentation.eval.yaml`  | 4 opt-in manual-only `hve-experimentation` skills                       | 8         |
| `evals/specs/isolated-subagents.eval.yaml`   | 7 guard-isolated `.agent.md` subagents (dispatch and stop boundaries)   | 14        |
| `evals/specs/investigation.eval.yaml`        | Skill-native `investigation` decision, handoff, and local MCP contracts | 18        |

`evals/tests/investigation-contracts.test.mjs` validates the 8 structured decision and A/B evidence-flip contracts, synthetic approval versus human sign-off boundaries, postmortem missing-evidence completion-gate checks, and asymmetric Barnard 2x2 column-experiment orientation offline in Node. `evals/fixtures/investigation-mcp-double/` provides a local stdio JSON-RPC double and offline audit suite covering workspace isolation, stale approvals, redaction, boundary enforcement, and post-decline checkpoints.

The four `investigation-mcp-*` scenarios are tagged `requires: local-mcp` and `cost: local-mcp` so default offline PR validation stays fast and zero-cost, and `run-pilot.mjs` defers them alongside judge-backed cases. The retired paid paired RCAEval benchmark (`evals/rca-real-world/`) is not part of this CI suite and remains opt-in for a separate follow-up.

`.github/workflows/evals.yml` defines two separate lanes:

* **Unprivileged offline lane (`workflow_call`):** Runs on PRs with `contents: read`, zero secrets, and `VALLY_TELEMETRY_OPTOUT=1`. It runs `npm ci`, `npm run lint:eval-specs` (`vally lint --strict`), and `npm run test:eval-contracts` (`node --test`) inside `evals/` to validate schema strictness, full 84-obligation coverage, `investigation` structured and MCP-double contracts, and synthetic trajectory grading via `vally grade --require-pass`.
* **Maintainer-only funded pilot (`workflow_dispatch` on `main`):** Off by default on PRs and merge groups. Requires a verified distinct ancestor `baseline_sha` on `main`, enforces a hard cap of at most 8 deterministic-grader cases (deferring LLM judges and `local-mcp` cases), 2 workers, 1 trial, `--max-retries 0`, `--timeout 90s`, a 10-minute job timeout, `--require-pass`, private `COPILOT_HOME`, and zero PR comment writes.

## Local Offline Commands

Run offline contract verification from `evals/` after `npm ci`:

```bash
npm --prefix evals run lint:eval-specs
npm --prefix evals run test:eval-contracts
```

## Required Secret (Funded Pilot Only)

Model-backed pilot runs delegate to the `@github/copilot` CLI, which requires a GitHub credential exported as `COPILOT_GITHUB_TOKEN`. `.github/workflows/evals.yml` binds `COPILOT_GITHUB_TOKEN` only at the step level on the non-dry-run funded pilot execution step (`if: inputs.dry_run != true`). Offline contract checks, `npm ci` steps, baseline/case validation steps, and `--dry-run` planning runs (`if: inputs.dry_run == true`) never receive the secret.

Configure the secret at the repository or organization level:

* Settings -> Secrets and variables -> Actions -> New repository secret
* Name: `COPILOT_GITHUB_TOKEN`
* Value: a token from one of the accepted token types listed below, confirmed by its owner to carry minimal scope.

## Token-Type Guidance

The `@github/copilot` CLI accepts the following token prefixes. Classic personal access tokens (`ghp_`) are rejected at runtime.

| Prefix         | Token Type                         | Use in CI                                    |
|----------------|------------------------------------|----------------------------------------------|
| `ghs_`         | GitHub App installation token      | Preferred. Short-lived, scoped, auditable    |
| `github_pat_`  | Fine-grained personal access token | Acceptable when a GitHub App is not feasible |
| `gho_`, `ghu_` | OAuth / user-to-server token       | Avoid. Tied to a user identity               |
| `ghp_`         | Classic personal access token      | Rejected at runtime                          |
| `GITHUB_TOKEN` | Actions-issued token               | Scope-limited. Not sufficient for eval runs  |

A GitHub App that mints an installation token in CI is the preferred target state because a leaked installation token expires quickly rather than remaining valid until revoked. Where a GitHub App cannot carry the Copilot SDK scopes the CLI needs, a fine-grained personal access token is the documented exception.

## Per-Job COPILOT_HOME Isolation

The `@github/copilot` CLI persists state under `COPILOT_HOME`, defaulting to `~/.copilot`. Export `COPILOT_HOME` to a job-local directory and opt out of telemetry in pilot steps, passing `COPILOT_GITHUB_TOKEN` only to the non-dry-run funded step:

```yaml
- name: Run funded pilot dry run
  if: inputs.dry_run == true
  env:
    COPILOT_HOME: ${{ runner.temp }}/copilot-home
    VALLY_TELEMETRY_OPTOUT: '1'

- name: Run funded pilot
  if: inputs.dry_run != true
  env:
    COPILOT_GITHUB_TOKEN: ${{ secrets.COPILOT_GITHUB_TOKEN }}
    COPILOT_HOME: ${{ runner.temp }}/copilot-home
    VALLY_TELEMETRY_OPTOUT: '1'
```

## Fork PR Policy and Credential Boundary

GitHub Actions does not expose repository secrets to fork pull requests. The
`workflow_call` lane in `.github/workflows/evals.yml` accepts zero secrets and
runs offline only. The funded pilot job enforces a direct-dispatch boundary
(`github.event_name == 'workflow_dispatch' && github.workflow == 'Eval contracts' && github.ref == 'refs/heads/main'`),
so neither pull requests, fork repositories, merge groups, nor a manual
`workflow_dispatch` of `pr-validation.yml` on `main` (whose `workflow_call`
inherits the caller's event name) can enter `funded-pilot`.

## Published Artifacts and Transcript Privacy

Workflow artifacts on a public repository are world-readable, and raw model transcripts can expose environment contents. Eval workflows MUST withhold raw trial trajectories, raw corpus rows, and model logs, publishing only redacted aggregate summaries such as `pilot-summary.json`.

## See Also

* [Validation Commands and CI-Owned Lanes](validation)

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
