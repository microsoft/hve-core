---
id: "0002"
title: "Adopt Vally as the agent and skill behavior evaluation framework"
description: "Adopt Vally (@microsoft/vally-cli) with a Copilot-SDK executor and a multi-suite evals/ tree as the standard way to evaluate the behavior of hve-core's authored AI customization artifacts, wired into PR CI and supported by a vally-tests authoring skill and a content-moderation pipeline."
author: "HVE Core Team"
ms.date: "2026-12-13"
ms.topic: "reference"
status: "accepted"
proposed_date: "2026-05-30"
accepted_date: "2026-05-30"
deciders:
  - "HVE Core Team"
consulted:
  - "HVE Core Maintainers"
  - "HVE Core Ambassadors"
  - "HVE Core Contributors"
informed:
  - "hve-core users"
  - "extension consumers"
effort: "L"
tags:
  - "evaluation"
  - "testing"
  - "ai-artifacts"
  - "ci"
  - "vally"
affected_components:
  - "evals/"
  - ".vally.yaml"
  - "scripts/evals/"
  - "scripts/evals/moderation/"
  - ".github/skills/hve-core/vally-tests/"
  - ".github/agents/hve-core/subagents/vally-test-author.agent.md"
  - ".github/instructions/shared/content-policy-citation.instructions.md"
  - ".github/workflows/pr-validation.yml"
supersedes: null
superseded-by: null
related:
  - path: "0011-define-vally-baseline-equivalence-evaluation-policy.md"
    relation: "influences"
    note: "Defines the evaluation policy for the baseline-equivalence guarantee this ADR adopted Vally to provide."
asr_triggers:
  - kind: "maintainability"
    evidence: "evals/README.md describes the six-suite evaluation architecture; the .github/skills/hve-core/vally-tests skill is the maintained authoring surface."
    note: "Establishes regression protection for non-code AI artifacts (agents, prompts, instructions, skills) that lack compile-time checks."
  - kind: "maintainability"
    evidence: "evals/baseline-equivalence/README.md defines pairwise comparison asserting only documented divergences from baseline Copilot model behavior."
    note: "Evolvability surface: guards safe evolution of the customization layer. Captured under maintainability because the closed asr_triggers.kind enum does not admit a separate evolvability value."
  - kind: "compliance"
    evidence: "The .github/skills/hve-core/vally-tests refusal taxonomy and the scripts/evals/moderation/ pipeline enforce content-policy and Code of Conduct boundaries on generated corpora."
    note: "Keeps test authoring out of adversarial territory with a closed seven-category refusal taxonomy."
success_criteria:
  - metric: "ai-artifact-regression-coverage"
    target: "every evals/ suite runs green on main and gates PRs that touch covered AI customization artifacts"
    measurement_window: "per-PR after adoption"
    source: "historical evals suite documentation (retired during repository consolidation; pending lean eval rebuild)"
  - metric: "baseline-equivalence-divergence"
    target: "zero undocumented divergences between the customization layer and the underlying Copilot baseline"
    measurement_window: "per-PR for baseline-equivalence suite"
    source: "historical baseline-equivalence suite documentation (retired during repository consolidation)"
  - metric: "eval-ci-gating"
    target: "the evaluation matrix runs in PR CI and blocks merge on authoritative-gate failures"
    measurement_window: "every PR run"
    source: ".github/workflows/pr-validation.yml"
  - metric: "corpus-moderation-enforcement"
    target: "generated test corpora pass the moderation pipeline before use, with refusal-taxonomy categories enforced"
    measurement_window: "per corpus generation"
    source: "historical content moderation script (retired during repository consolidation)"
decisionMetadata:
  driverToTriggerMap:
    "Regression safety": "ASR-maintainability-eval-suite"
    "Baseline-equivalence guarantee": "ASR-maintainability-baseline-equivalence"
    "Authoring consistency": "ASR-maintainability-vally-tests-skill"
    "Tiered enforcement": "ASR-maintainability-tiered-gates"
    "Safety boundaries": "ASR-compliance-refusal-taxonomy"
---

## Context

The hve-core repository ships a large body of AI customization artifacts
(custom agents, prompts, instructions, and skills) that shape Copilot
behavior but carry no compile-time checks. These artifacts are markdown and
YAML, so the toolchain treats them as documents rather than programs: a typo,
a reordered instruction, or a reworded constraint changes runtime agent
behavior while every existing check stays green. Today the only safety net is
markdown and frontmatter linting plus human PR review, neither of which
exercises what an agent actually does when invoked. As the customization
surface grows, the blast radius of a silent behavioral regression grows with
it, and reviewer diligence does not scale to catch divergences across dozens
of interacting artifacts.

The project needed a repeatable way to evaluate the *behavior* of these
artifacts, prove the customization layer does not drift away from the
underlying Copilot baseline beyond documented divergences, and keep test
authoring inside safe content boundaries. This decision is retroactive: it
documents an active changeset that already introduces a Vally-based evaluation
framework spanning roughly 344 files. The changeset adds a multi-suite
`evals/` tree, a root `.vally.yaml` config, a
PowerShell and Python orchestration layer under `scripts/evals/` (including the
content-moderation pipeline at `scripts/evals/moderation/`), a `vally-tests`
authoring skill at `.github/skills/hve-core/vally-tests/`, a
`.github/agents/hve-core/subagents/vally-test-author.agent.md` subagent, a
`.github/instructions/shared/content-policy-citation.instructions.md` shared content-policy instruction, and CI wiring through
changes to `.github/workflows/pr-validation.yml`. How should hve-core standardize
behavioral evaluation of its AI artifacts?

> Source: `.copilot-tracking/adr-plans/agent-evaluation-framework/state.json`, Frame-phase scope, drivers, constraints, and ASR triggers.
> Source: `evals/README.md`, six-suite evaluation architecture.
> Source: `evals/baseline-equivalence/README.md`, baseline-equivalence comparison contract.

## Decision Drivers

* Regression safety
* Baseline-equivalence guarantee
* Authoring consistency
* Tiered enforcement
* Safety boundaries

Each driver maps to a concrete pressure the changeset has to relieve.
Regression safety is the primary one: authored artifacts need a behavioral net
that fails a PR when an edit changes how an agent or skill actually responds,
not merely when the markdown stops linting. Baseline-equivalence guarantee
demands proof that the customization layer still tracks the underlying Copilot
model, surfacing any divergence as an explicit, documented choice rather than
an accident. Authoring consistency requires that writing a new conformance
test follow one repeatable, grader-routed path instead of bespoke per-author
scaffolding. Tiered enforcement separates authoritative gates that must block
merge from advisory, non-deterministic checks that inform but do not fail the
build, so flaky LLM scoring never holds a PR hostage. Safety boundaries keep
generated test corpora inside content-policy and Code of Conduct limits, which
matters because the framework synthesizes adversarial-adjacent stimuli to probe
refusals. The matrix in the next section scores each option against these five
drivers.

## Considered Options

Three options were weighed against the five drivers. They are not equivalent
in kind: Option A is a purpose-built harness for evaluating authored
artifacts, Option B is a runtime behavioral framework aimed at a different
layer of the stack, and Option C is the pre-changeset baseline. The framing
below keeps that distinction explicit so the matrix that follows is read as a
fit-for-purpose comparison rather than a feature bake-off.

* Option A: Adopt Vally (`@microsoft/vally-cli`) with a Copilot-SDK executor and a multi-suite `evals/` tree.
* Option B: Adopt `vyta/beval` for runtime/agentic behavioral evaluation (considered as complementary at decision time; subsequently retired, see the 2026-07-23 update below).
* Option C: No automated behavior evaluation (status quo): markdown/frontmatter linting plus human PR review only.

## Decision Outcome

The matrix scores each option against the five drivers. "Yes" means the option
satisfies the driver directly and as a first-class capability; "Partial" means
it addresses the driver only for a subset of cases or at a different layer; and
"No" means the driver is unmet. Only Option A scores "Yes" across the board for
the authored-artifact problem, which is the result the prose after the matrix
explains.

| Decision driver                | Option A (Vally) | Option B (beval)        | Option C (status quo) |
|--------------------------------|------------------|-------------------------|-----------------------|
| Regression safety              | Yes              | Partial (runtime layer) | No                    |
| Baseline-equivalence guarantee | Yes              | No                      | No                    |
| Authoring consistency          | Yes              | Partial                 | No                    |
| Tiered enforcement             | Yes              | Partial                 | No                    |
| Safety boundaries              | Yes              | Partial                 | No                    |

Chosen option: **"Option A: Adopt Vally (`@microsoft/vally-cli`) with a Copilot-SDK executor and a multi-suite `evals/` tree"**,
because it is the only option that satisfies all five decision drivers for the
authored-artifact evaluation problem. Its Copilot-SDK-native executor evaluates
hve-core agents, prompts, instructions, and skills as actually invoked, its
pairwise `vally compare` provides a first-class baseline-equivalence guarantee,
its tag-routed grader catalog matches the multi-suite design, and it is npm-
and GitHub-Actions-native so it fits existing PR CI and local `npm run`
workflows.

`vyta/beval` (Option B) was originally adopted as a complementary layer targeting
a different problem (runtime, multi-turn agentic behavior with scored
multi-dimensional metrics and persona-driven conversation simulation over
ACP/A2A). It did not provide a pairwise baseline-equivalence comparison and so
never replaced Vally for the customization-artifact regression and
baseline-equivalence role.

> **Update (2026-07-23): beval retired.** The runtime behavioral suites that
> ran on beval's Given/When/Then ACP DSL were migrated to Vally 0.9.0 `turns`
> stimuli (two-turn: agent launch then case query) with prompt graders carrying
> the rubrics verbatim, `wall-time` budgets, and `output-contains` graders. The
> beval toolchain, its CI workflow, and its dependency footprint were removed;
> the migrated suites live under `evals/agent-conformance/<suite>/eval.yaml` and
> run through the standard Vally pipeline. Vally's multi-turn support subsumed
> the runtime layer beval previously covered, so the two frameworks no longer
> coexist.

The status quo (Option C) was rejected because it leaves AI artifacts without
any regression safety net or baseline protection and makes authoring
consistency depend entirely on reviewer diligence.

### Consequences

Adopting Vally trades a heavier CI footprint and the inherent noise of
non-deterministic evaluation for a regression and baseline-equivalence net the
repository did not previously have. The good outcomes accrue to artifact
authors and reviewers; the bad outcomes land on CI maintenance and runtime
cost; the neutral items reflect deliberate scoping decisions (the former beval
coexistence boundary and the data-driven `.vally.yaml` configuration) that are
neither wins nor regressions on their own.

* Good, because it gives non-code AI artifacts a behavioral regression net and a baseline-equivalence proof they previously lacked.
* Good, because the `vally-tests` skill makes conformance authoring repeatable and grader-routed instead of ad hoc.
* Good, because tiered enforcement separates authoritative blocking gates from advisory non-deterministic conformance checks.
* Good, because the framework reuses existing skill-validation, fuzz-harness, and corpus-moderation conventions rather than inventing parallel ones.
* Bad, because it adds a new external dependency (`@microsoft/vally-cli`) plus a Copilot-SDK runtime to CI.
* Bad, because non-deterministic LLM evaluation introduces cost, latency, and flakiness that require multiple runs, tolerant graders, and generous timeouts.
* Bad, because it lands a large, multi-suite eval-infrastructure footprint that becomes ongoing maintenance surface.
* Neutral, because `vyta/beval` was later retired (2026-07-23) once Vally's multi-turn `turns` support subsumed the runtime/agentic layer; its behavioral suites were migrated to Vally and the two frameworks no longer coexist.
* Neutral, because the executor and grader catalog are configured centrally in `.vally.yaml`, so suite behavior is data-driven rather than encoded per test.

### Confirmation

Compliance with this decision is confirmed by the evaluation framework itself
running under `autonomyTier: partial` Govern controls:

1. The evaluation matrix in `.github/workflows/pr-validation.yml` runs the `evals/` suites in PR CI and blocks merge on authoritative-gate failures.
2. The baseline-equivalence suite (`evals/baseline-equivalence/README.md`) asserts that only documented divergences from the Copilot baseline are present.
3. The corpus-moderation pipeline (`scripts/evals/moderation/moderate.py`) gates generated test corpora against the closed refusal taxonomy before use.
4. The `vally-tests` skill provides the repeatable authoring path whose outputs feed the suites above.

These four checks map to the recorded success criteria: a green agent-matrix
run demonstrates regression coverage, a passing `vally compare` demonstrates
baseline equivalence, a clean moderation gate demonstrates that generated
corpora stay inside safety boundaries, and adoption of the skill path
demonstrates authoring consistency. The decision is considered confirmed for a
given release when all four hold in PR CI.

> **Update (2026-12-05): implementation layout since acceptance.** The decision
> and its four confirmation checks stand; the repository now implements them in
> different places. The evaluation matrix lives in the reusable
> `.github/workflows/eval-validation.yml`, which `pr-validation.yml` calls with
> `soft-fail: false` and requires in its final gate job. The per-agent
> `agent-conformance` suites run from `.github/workflows/agent-conformance.yml`,
> which `weekly-validation.yml` invokes, and are not part of the PR lane.
> `.vally.yaml` holds only `paths` and the tag-filtered `suites`; each eval spec
> declares its own executor, environment, run count, and graders. `evals/README.md`
> lists seven suites in its executor table where this ADR cites six, and
> `@microsoft/vally-cli` is pinned at 0.21.0. Two practices differ from the
> Risks and Mitigations guidance to avoid pinned models and to configure
> `runs: 3+`: ordinary execution in `eval-validation.yml` and
> `scripts/evals/Invoke-VallyEvals.ps1` defaults to the `gpt-6-luna` model
> (tracked in proposed ADR 0010,
> `0010-stabilize-pr-time-vally-evaluation-execution.md`), and the six weekly
> `agent-conformance` suites run with `runs: 1`.

## Pros and Cons of the Options

### Option A: Adopt Vally with a Copilot-SDK executor

Vally is the only candidate built specifically to evaluate authored
customization artifacts as Copilot invokes them, and its pairwise comparison
mode is what makes baseline equivalence a measurable property rather than an
aspiration. Its costs are real but bounded, and they fall on CI rather than on
authors.

* Good, because the Copilot-SDK-native executor evaluates hve-core agents/prompts/instructions/skills as actually invoked.
* Good, because pairwise `vally compare` gives a first-class baseline-equivalence guarantee against the underlying model.
* Good, because tag-based suite routing and a grader catalog match the multi-suite `evals/` design.
* Good, because it is npm- and GitHub-Actions-native, fitting existing PR CI and local `npm run` workflows.
* Neutral, because the grader catalog and executor are configured in `.vally.yaml`, adding one central config surface to learn.
* Bad, because it introduces a new external dependency and a Copilot-SDK runtime in CI.
* Bad, because non-deterministic evals require multiple runs, tolerant graders, and generous timeouts.

### Option B: Adopt vyta/beval for runtime/agentic evaluation

beval was the stronger tool for the problem it targeted, namely scoring how a
running agent behaves across a multi-turn conversation, but that is a different
problem from proving an edited instruction file still matches the baseline.
Its alpha maturity and the absence of a pairwise comparison were why it
supplemented rather than replaced Vally. It was subsequently retired once
Vally's `turns` multi-turn stimuli covered the runtime layer directly (see the
2026-07-23 update under Decision Outcome).

> See [github.com/vyta/beval](https://github.com/vyta/beval): a language-agnostic framework for behavioral evaluation of AI agents and LLM systems with a Given/When/Then DSL, scored multi-dimensional metrics, layered graders, and conversation simulation over ACP/A2A.

* Good, because scored multi-dimensional metrics and conversation simulation capture multi-turn/agentic behavior that pass/fail conformance does not.
* Good, because ACP-stdio/A2A adapters evaluate running agents, including a `dt-coach` sample directly relevant to hve-core.
* Good, because it is a language-agnostic spec with cross-language conformance, MIT-licensed, and under active Microsoft development.
* Neutral, because it operates at a different layer than Vally and is intended to coexist with it.
* Bad, because it is experimental/alpha (git-subdirectory install only; APIs and schemas may change).
* Bad, because it has no pairwise baseline-equivalence equivalent to `vally compare`, so it cannot fill the customization-artifact regression role.
* Bad, because its integration is still in progress through open PRs and is not yet a standard PR CI gate.

### Option C: No automated behavior evaluation (status quo)

Keeping the status quo is the cheapest option on day one and the most
expensive over time. It carries no infrastructure cost and no flakiness, but it
leaves every behavioral regression to chance and to reviewer attention, which
is exactly the exposure this changeset exists to close.

* Good, because it adds zero new dependencies, infrastructure, or CI cost.
* Good, because there is no non-determinism or eval flakiness to manage.
* Bad, because AI artifacts can silently drift on edits with no regression safety net.
* Bad, because there is no evidence the customization layer preserves baseline model behavior.
* Bad, because authoring consistency depends entirely on reviewer diligence.

## Architecture

The framework is organized as four cooperating stages. Authoring artifacts (the
`vally-tests` skill and the `vally-test-author` subagent) produce stimulus and
expectation files. Those files, together with the moderation pipeline output,
are gathered into the suite tree under `evals/`. The suite tree drives two
consumers: the baseline-equivalence comparison and the PR CI matrix. CI is
where enforcement happens, with the `pr-validation.yml` workflow running the
evaluation matrix as the merge gate. The diagram below traces that flow from authoring on the
left to enforcement on the right.

```mermaid
flowchart LR
  accTitle: Vally Evaluation Pipeline Layers
  accDescr: Skills, authoring agents, moderation, and configuration feed evaluation suites and baseline comparison before pull request validation applies the resulting gate.
    subgraph Authoring["Authoring"]
        skill[".github/skills/hve-core/vally-tests"]
        subagent["vally-test-author subagent"]
        moderation["scripts/evals/moderation"]
    end

    subgraph Config["Configuration"]
        vally[".vally.yaml"]
    end

    subgraph Suites["evals/ suites"]
        suiteTree["six evaluation suites"]
        baseline["baseline-equivalence"]
    end

    subgraph CI["PR CI"]
        prval["pr-validation.yml"]
    end

    skill --> suiteTree
    subagent --> suiteTree
    moderation --> suiteTree
    vally --> suiteTree
    suiteTree --> baseline
    suiteTree --> prval
```

## Risks and Mitigations

* Risk: a new external dependency (`@microsoft/vally-cli`) plus a Copilot-SDK runtime in CI increases build complexity and supply-chain surface. Mitigation: pin the dependency, run it through the existing dependency-pinning checks, and isolate the Copilot-SDK runtime to the evaluation matrix workflow.
* Risk: non-deterministic LLM evaluation produces cost, latency, and flaky results. Mitigation: configure multiple runs (`runs: 3+`), tolerant graders, and generous timeouts; avoid pinned models; route non-deterministic checks to the advisory tier.
* Risk: the large multi-suite eval-infrastructure footprint becomes ongoing maintenance surface. Mitigation: keep suite behavior data-driven through `.vally.yaml` and the grader catalog, and reuse existing skill-validation, fuzz-harness, and moderation conventions instead of bespoke tooling.

## Rollback / Exit Strategy

If this decision is reversed, the rollback path is:

1. Remove the `evals/` suite tree, `.vally.yaml`, and the `scripts/evals/` orchestration and moderation layers.
2. Remove the `.github/skills/hve-core/vally-tests/` skill, the `vally-test-author` subagent, and the `content-policy-citation` shared instruction.
3. Revert the `evals/`-related changes in `.github/workflows/pr-validation.yml`.
4. Re-run `npm run plugin:sync` so the root `plugin.json` no longer lists the removed skill/agent. At the time of this decision this step edited collection manifests and ran `npm run plugin:generate`.
5. Document the reversal in a superseding ADR that links back to this one and sets `superseded-by` here.

No data migration is required: removing the framework leaves the underlying AI customization artifacts untouched.

## Affected Components

* evals/
* .vally.yaml
* scripts/evals/
* scripts/evals/moderation/
* .github/skills/hve-core/vally-tests/
* .github/agents/hve-core/subagents/vally-test-author.agent.md
* .github/instructions/shared/content-policy-citation.instructions.md
* .github/workflows/pr-validation.yml

## More Information

* Session state: `.copilot-tracking/adr-plans/agent-evaluation-framework/state.json`
* Suite architecture: `evals/README.md` and the `evals/` suite tree
* Central config: `./.vally.yaml`
* Orchestration: `scripts/evals/` (PowerShell and Python)
* Moderation pipeline: `scripts/evals/moderation/`
* Authoring skill: `.github/skills/hve-core/vally-tests/`
* Test-author subagent: `.github/agents/hve-core/subagents/vally-test-author.agent.md`
* Content-policy shared instruction: `.github/instructions/shared/content-policy-citation.instructions.md`
* PR validation workflow (evaluation matrix gate): `.github/workflows/pr-validation.yml`
* Evaluation workflow called by PR validation: `.github/workflows/eval-validation.yml`
* Weekly agent-conformance workflow: `.github/workflows/agent-conformance.yml`
* Former complementary runtime framework: [vyta/beval](https://github.com/vyta/beval) (language-agnostic agentic behavioral evaluation; retired 2026-07-23 after its suites were migrated to Vally 0.9.0 `turns` stimuli)

This decision's revisit trigger ("re-visited if `vyta/beval` integration
matures enough to subsume the customization-artifact regression role") resolved
in the inverse direction: Vally's Copilot-SDK executor and `turns` multi-turn
support matured enough to subsume beval's runtime layer, so beval was retired
rather than expanded. The decision should still be re-visited if Vally's
Copilot-SDK executor or `vally compare` contract changes materially, or if the
cost and flakiness of non-deterministic evaluation outweigh the regression-safety
benefit.

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
