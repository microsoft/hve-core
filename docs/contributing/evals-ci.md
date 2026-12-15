---
title: Evals in CI
description: Auth contract, fork-PR policy, and status of the hve-core eval pipeline during repository consolidation
sidebar_position: 11
author: Microsoft
ms.date: 2026-12-13
ms.topic: how-to
keywords:
  - evals
  - vally
  - ci
  - copilot
  - github actions
estimated_reading_time: 3
---

> [!NOTE]
> The legacy Vally evaluation harness, `eval-validation.yml`, and `agent-conformance.yml` were retired during the repository consolidation so skills and agents can be consolidated cleanly. A lean skill-native eval suite and single changed-skill CI workflow will be rebuilt after the consolidated skills stabilize.

This guide records the authentication contract, credential boundary, and artifact-privacy rules that apply whenever model-backed Copilot CLI eval workflows run in CI.

## Required Secret

Model-backed eval workflows delegate to the `@github/copilot` CLI, which requires a GitHub credential exported as `COPILOT_GITHUB_TOKEN`.

Configure the secret at the repository (or organization) level:

* Settings -> Secrets and variables -> Actions -> New repository secret
* Name: `COPILOT_GITHUB_TOKEN`
* Value: a token from one of the accepted token types listed below.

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

The `@github/copilot` CLI persists state under `COPILOT_HOME`, defaulting to `~/.copilot`. Export `COPILOT_HOME` to a job-local directory in every workflow job that invokes Copilot CLI evals:

```yaml
env:
  COPILOT_GITHUB_TOKEN: ${{ secrets.COPILOT_GITHUB_TOKEN }}
  COPILOT_HOME: ${{ runner.temp }}/copilot-home
```

## Fork PR Policy and Credential Boundary

GitHub Actions does not expose repository secrets to fork pull requests. Any future eval workflow MUST guard `COPILOT_GITHUB_TOKEN` at both the caller and callee layers using an explicit allowlist (`workflow_dispatch` or same-repository `pull_request` where `github.event.pull_request.head.repo.full_name == github.repository`), never `head.repo.fork == false` (which fails open when a deleted fork's head repository is `null`).

Merge groups and fork pull requests must never receive `COPILOT_GITHUB_TOKEN`.

## Published Artifacts and Transcript Privacy

Workflow artifacts on a public repository are world-readable, and raw model transcripts can expose environment contents. Eval workflows MUST withhold raw trial trajectories and model logs, publishing only aggregate summary payloads.

## See Also

* [Validation Commands and CI-Owned Lanes](validation)

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
