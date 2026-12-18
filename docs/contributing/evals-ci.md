# Evals in CI

<!-- cspell:ignore OPTOUT -->

This guide covers the offline Vally `0.23.0` evaluation contract suite in `evals/`, the `.github/workflows/evals.yml` workflow, weekly scheduled live model evals on `main`, and the credential and privacy boundaries for funded runs.

## Offline PR Gate, Weekly Live Evals, and Funded Pilot

Ordinary pull requests and merge groups never execute paid model trials and never receive model credentials. The isolated `evals/` Node package pins `@microsoft/vally-cli@0.23.0` separately from the root `package.json` and owns baseline behavioral contracts for the core catalog and skill-native `investigation` workflows under `evals/specs/`:

| Spec File                                    | Coverage                                                                |
|----------------------------------------------|-------------------------------------------------------------------------|
| `evals/specs/hve-base.eval.yaml`             | Model-invocable `hve-base` skills (positive and near-miss negative)     |
| `evals/specs/hve-delivery.eval.yaml`         | Model-invocable `hve-delivery` skills plus manual-only `investigation`  |
| `evals/specs/hve-planning.eval.yaml`         | Model-invocable `hve-planning` skills                                   |
| `evals/specs/hve-trust-and-safety.eval.yaml` | Model-invocable `hve-trust-and-safety` skills                           |
| `evals/specs/hve-experimentation.eval.yaml`  | Opt-in manual-only `hve-experimentation` skills                         |
| `evals/specs/isolated-subagents.eval.yaml`   | Guard-isolated `.agent.md` subagents (dispatch and stop boundaries)     |
| `evals/specs/investigation.eval.yaml`        | Skill-native `investigation` decision, handoff, and local MCP contracts |

`evals/tests/investigation-contracts.test.mjs` validates the structured decision and A/B evidence-flip contracts, synthetic approval versus human sign-off boundaries, postmortem missing-evidence completion-gate checks, and asymmetric Barnard 2x2 column-experiment orientation offline in Node. `evals/fixtures/investigation-mcp-double/` provides a local stdio JSON-RPC double and offline audit suite covering workspace isolation, stale approvals, redaction, boundary enforcement, and post-decline checkpoints.

The `investigation-mcp-*` scenarios are tagged `requires: local-mcp` and `cost: local-mcp` so default offline PR validation stays fast and zero-cost, and `run-pilot.mjs` defers them alongside judge-backed cases. The retired paid paired RCAEval benchmark (`evals/rca-real-world/`) is not part of this CI suite and remains opt-in for a separate follow-up.

`.github/workflows/evals.yml` defines separate execution lanes:

| Lane                         | Trigger and Boundary                                                                                                                        | Execution Scope                                                                                                                                                                                                                                                                                                                                                                                                                                           |
|------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Unprivileged offline lane    | `workflow_call` on PRs and merge groups (`contents: read`, zero secrets, `VALLY_TELEMETRY_OPTOUT=1`)                                        | Runs `npm ci`, `npm run lint:eval-specs` (`vally lint --strict`), and `npm run test:eval-contracts` (`node --test`) inside `evals/` to validate schema strictness, full catalog coverage, `investigation` structured and MCP-double contracts, and synthetic trajectory grading via `vally grade --require-pass`                                                                                                                                          |
| Weekly scheduled live evals  | `schedule` on `main` Mondays at `10:00 UTC` (`cron: '0 10 * * 1'`, 1 hour after `weekly-validation.yml`), gated on `offline-eval-contracts` | Runs a matrix across `hve-base`, `hve-delivery`, `hve-planning`, `hve-trust-and-safety`, `isolated-subagents`, and `investigation` (`fail-fast: false`, `max-parallel: 2`, `timeout-minutes: 15`, `contents: read`, up to 8 deterministic-grader cases per spec). Excludes opt-in `hve-experimentation` from automatic weekly spend, appends a redacted summary row to `$GITHUB_STEP_SUMMARY`, and uploads `pilot-summary-<spec>.json` (30-day retention) |
| Maintainer-only funded pilot | `workflow_dispatch` on `main` only (never PRs or merge groups)                                                                              | Requires a verified distinct ancestor `baseline_sha` on `main`, caps at 8 deterministic-grader cases (deferring LLM judges and `local-mcp` cases), 2 workers, 1 trial, `--max-retries 0`, `--timeout 90s`, 10-minute job timeout, `--require-pass`, isolated `COPILOT_HOME`, and zero PR comment writes                                                                                                                                                   |

### Pausing Weekly Live Evals

Weekly scheduled runs are enabled automatically on `main` whenever `COPILOT_GITHUB_TOKEN` is configured. To pause scheduled weekly live runs without opening a pull request, set the repository variable `WEEKLY_LIVE_EVALS_ENABLED` to `false`:

* Settings -> Secrets and variables -> Actions -> Variables -> New repository variable
* Name: `WEEKLY_LIVE_EVALS_ENABLED`
* Value: `false`

Deleting the variable or setting it to any value other than `false` resumes scheduled weekly runs on the next Monday `10:00 UTC` trigger.

## Local Offline Commands

Run offline contract verification from `evals/` after `npm ci`:

```bash
npm --prefix evals run lint:eval-specs
npm --prefix evals run test:eval-contracts
```

## Required Secret (Funded Pilot and Weekly Live Evals Only)

Model-backed runs delegate to the `@github/copilot` CLI, which requires a GitHub credential exported as `COPILOT_GITHUB_TOKEN`. `.github/workflows/evals.yml` binds `COPILOT_GITHUB_TOKEN` only at the step level on `Run funded pilot` (`if: inputs.dry_run != true`) and `Run weekly live evals`. Offline contract checks, `npm ci` steps, baseline/case validation steps, `--dry-run` planning runs (`if: inputs.dry_run == true`), and artifact upload steps never receive the secret.

If `COPILOT_GITHUB_TOKEN` is unset during a scheduled weekly run, `Run weekly live evals` exits with an actionable error without logging credential material.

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

The `@github/copilot` CLI persists state under `COPILOT_HOME`, defaulting to `~/.copilot`. Export `COPILOT_HOME` to a job-local directory and opt out of telemetry in model-backed steps, passing `COPILOT_GITHUB_TOKEN` only to `Run funded pilot` and `Run weekly live evals`:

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

- name: Run weekly live evals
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
and the weekly live evals job enforces a direct-schedule boundary on `main`
(`github.event_name == 'schedule' && github.workflow == 'Eval contracts' && github.ref == 'refs/heads/main' && vars.WEEKLY_LIVE_EVALS_ENABLED != 'false'`).
Neither pull requests including those from forks, merge groups, nor a manual
`workflow_dispatch` of `pr-validation.yml` on `main` (whose `workflow_call`
inherits the caller's event name) can enter `funded-pilot` or `weekly-live-evals`.

## Published Artifacts and Transcript Privacy

Workflow artifacts on a public repository are world-readable, and raw model transcripts can expose environment contents. Eval workflows MUST withhold raw trial trajectories, raw prompts, raw outputs, judge reasoning, and model logs, publishing only redacted aggregate summaries such as `pilot-summary.json` and `pilot-summary-<spec>.json` (30-day retention).

## Multi-Trial Reliability Policy

`evals/scripts/run-pilot.mjs` defaults to `--runs 1` and supports controlled repeats up to `--runs 3` under a hard total-trial budget cap of `cases * runs <= 16`. `reduceTrialResults` validates every expected stimulus and trial index `0 .. plannedRuns - 1` independently of completion order, keeps execution and grading errors distinct from scored failures, and never averages away a required failure or picks a winning retry.

For complete scored groups, `pilot-summary.json` and the `weekly-live-evals` step summary report per-stimulus `passFraction`, `passRate`, `passAtK`, `passToTheK`, `flaky` (`0 < c < n`), and `flakinessRate` (`100 * min(c, n - c) / n`) using `@microsoft/vally`'s `computeMultiTrialMetrics`. Zero-evaluated or incomplete groups report `"unavailable"` rather than `0%` reliability. Single-trial weekly runs (`--runs 1`) report verdicts and coverage without claiming multi-trial stability.

## See Also

* [Validation Commands and CI-Owned Lanes](validation)

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
