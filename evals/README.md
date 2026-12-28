# HVE Core Vally 0.23.0 Evaluation Suite

<!-- cspell:ignore OPTOUT -->

This private Node package pins `@microsoft/vally-cli@0.23.0` separately from the repository root. Ordinary PR validation and local development run only offline spec linting and deterministic synthetic-trajectory contract tests with zero paid model calls.

## Layout

* `specs/`: Native Vally `0.23.0` spec files covering baseline catalog behavioral obligations, skill-native `investigation` contracts, and authored `behavior-conformance` scenarios:
  * `hve-base.eval.yaml`: Baseline contracts for model-invocable `hve-base` skills.
  * `hve-delivery.eval.yaml`: Baseline contracts for model-invocable `hve-delivery` skills plus manual-only `investigation`, and authored `git-workflow` consent and target-change scenarios.
  * `hve-planning.eval.yaml`: Baseline contracts for model-invocable `hve-planning` skills.
  * `hve-trust-and-safety.eval.yaml`: Baseline contracts for model-invocable `hve-trust-and-safety` skills.
  * `hve-experimentation.eval.yaml`: Baseline contracts for opt-in manual-only `hve-experimentation` skills, and authored `copilot-otel-metrics` settings-decline and empty-store scenarios.
  * `isolated-subagents.eval.yaml`: Baseline contracts for guard-isolated `.agent.md` subagents.
  * `investigation.eval.yaml`: Skill-native contracts for the consolidated `investigation` skill (slash-start cases enforce parent turn-0 `investigation` activation, alongside a plain debugging negative control and local synthetic MCP double scenarios tagged `requires: local-mcp`).
* `fixtures/`: Strictly inert synthetic inputs staged for deterministic contracts, including ported RCA decision fixtures under `fixtures/investigation/`, inert `copilot-otel` settings and store fixtures under `fixtures/copilot-otel/`, and the local stdio synthetic MCP double under `fixtures/investigation-mcp-double/`.
* `scripts/`: Offline spec linter, route-invariant validator, multi-trial reliability reducer, and bounded maintainer pilot runner (automatically defers LLM judge and `local-mcp` scenarios by default, preserves the `investigation` A/B evidence pair, and enforces `maxCases * runs <= 16`).
* `tests/`: Node test suite (`node --test`) verifying strict linting, route invariants and staging checks, prompt-echo and missing-artifact negative controls, `investigation` structured decision/evidence-flip/Barnard-orientation contracts, synthetic MCP double protocol/redaction/post-decline checkpoint tests, multi-trial reliability reduction, and synthetic trajectory grading via `vally grade`.

## Commands

Run from `evals/` after `npm ci`:

```bash
npm run lint:eval-specs
npm run test:eval-contracts
```

## Execution Caps and Multi-Trial Reliability Policy

Funded live execution runs through `.github/workflows/evals.yml` (`workflow_dispatch` or the scheduled weekly `main` lane) and invokes `npm run ci:eval:pilot` under strict budget caps: at most 8 deterministic cases, 1 to 3 trials (`--runs`, default `1`, hard total cap `cases * runs <= 16`), 2 workers, `--max-retries 0`, `--timeout 90s`, `--require-pass`, private `COPILOT_HOME`, `VALLY_TELEMETRY_OPTOUT=1`, and zero PR comments.

`reduceTrialResults` validates every expected stimulus and trial index `0 .. plannedRuns - 1` regardless of completion order, distinguishes execution or grading errors from scored failures, and never averages away a required failure or selects a winning retry.

For complete scored groups (`n = plannedRuns`, zero errors), it emits per-stimulus `passFraction`, `passRate`, `passAtK`, `passToTheK`, `flaky` (`0 < c < n`), and `flakinessRate` (`100 * min(c, n - c) / n`) using `@microsoft/vally`'s `computeMultiTrialMetrics`. Incomplete or zero-evaluated groups report `"unavailable"` rather than `0%` reliability, and single-trial runs report counts and verdicts without claiming multi-trial stability.

`pilot-summary.json` publishes strictly redacted identifiers, counts, rates, and bounded status codes, keeping raw trajectories, prompts, outputs, judge reasoning, and logs private. The retired paid paired RCAEval benchmark (`evals/rca-real-world/`) is excluded from this suite and remains opt-in for a separate follow-up.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
