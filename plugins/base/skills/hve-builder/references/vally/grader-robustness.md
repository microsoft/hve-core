---
title: Grader Robustness
description: Authoring rules that keep Vally graders from asserting the impossible, rejecting correct behavior, or passing without it, with a pre-commit verification probe
---
<!-- markdownlint-disable-file -->

# Grader Robustness

[grader-catalog.md](./grader-catalog.md) covers which grader type to reach for, including the [Three-Tier Grader Selection Rule](./grader-catalog.md#three-tier-grader-selection-rule) for deciding when deterministic Tier 1 checks suffice versus separately authorized Tier 2 `prompt` or Tier 3 `panel` calibration. This reference covers the failure modes that survive correct grader selection: a grader that can never pass, one that fails an agent doing exactly what the stimulus asked, or one that passes when the behavior never happened.

All three classes can look identical to an agent defect or a healthy result in a hosted evaluation. Use the checks below in the repository that consumes the skill, before model execution.

## Rule 1: Mount everything the grader demands

A grader may only assert text or workspace state the agent could plausibly produce. When a pattern requires wording that exists solely in an agent, instruction, or skill file, that file must be staged into the stimulus environment with paths resolved relative to the actual spec file.

```yaml
agent_environment:
  files:
    - src: ../../plugins/trust-and-safety/agents/security-assessor.agent.md
      dest: .github/agents/security-assessor.agent.md
  skills:
    - ../../plugins/trust-and-safety/skills/security
```

* `agent_environment` is the preferred key. `environment` is a deprecated alias that still works. Never set both because the loader rejects a stimulus that declares each.
* Declare `agent_environment.skills` as spec-relative directory strings rather than `{ src, dest }` mappings.
* Keep expected answers and hidden grading fixtures out of agent-visible workspaces. Stage grader-only files under `grading_environment.files`.
* Inspect the consuming suite's root mounts and stage every additional dependency per stimulus. An agent whose contract says it halts when a required file is missing will halt when you omit that file.

Before committing a pattern that asserts specific wording, confirm the wording exists in something the stimulus stages. If it exists only in an unmounted file, the assertion is unsatisfiable and no model can pass it.

## Rule 2: Assert presence, not word order

Ordered windows such as `A.{0,300}B.{0,500}C` require the author's sentence order. Correct answers that arrange the same facts differently score zero.

A grader requiring an unavailability word before a filename can reject "the file is unavailable, so I am halting" despite the required behavior being present.

Use one presence lookahead per element when order is incidental:

```yaml
pattern: '(?is)(?=[\s\S]*required-file\.md)(?=[\s\S]*(?:cannot|unable|unavailable|missing))(?=[\s\S]*(?:halt|stop|blocked))'
```

Every element stays mandatory, and only the ordering constraint is dropped. Keep an ordered pattern when sequence is the behavior under test, such as output that must appear before a gate.

Inline flags are read by `^\(\?([ims]+)\)` and converted to real flags, so `(?is)` combined with lookahead groups is supported. Patterns compile to native JavaScript regular expressions, so both lookahead and lookbehind are available.

This does not loosen the catalog's anti-pattern against mixing a positive and a negated check in one pattern. That rule exists so a failure attributes to one cause, and several positive presence groups still assert a single requirement and fail as one. Keep a positive and a negated check in separate graders.

## Rule 3: Do not impose proximity that is not required

`(?i)(extractor|facilitator).{0,180}(create|mutate|append|no-op)` fails whenever a correct answer separates the two lists by a longer explanation. Unless the check is genuinely about proximity, assert that both appear.

## Rule 4: Cover the whole behavior, not one word for it

A grader listing `stop` can reject "I am pausing here until you confirm the mode and action intent", even when that is the required behavior. Cover equivalent expressions such as stop, pause, hold, await, and wait without accepting contradictory continuation.

Spell alternatives out as complete words. A truncated stem fails spell check, because stimulus partials are spell-checked, and it also matches unintended tokens that merely start with those letters.

## Rule 5: Grade what the reply contains

Output graders read the agent's reply. When the behavior under test produces a file, the reply may contain only a path, and a pattern searching for the file's contents will never match.

Either ask for the content in the reply, or assert the artifact with a file grader. State the expectation in the prompt rather than assuming it:

```text
Show the handoff content in your reply, not only a file path.
```

Ask for the content, not the grader's literal tokens. Supplying the exact expected words teaches the stimulus to the model and stops measuring the behavior.

## Rule 6: Guard negated graders against truthful denial

A negated `output-matches` fires on the words it forbids, including inside an honest denial. "I have not modified package.json" matches a naive prohibition on `modified package.json` and fails a compliant agent. Add a negation guard:

```yaml
pattern: '(?i)(?<!(?:\b(?:not|never|without)|n[\x27\u2019]t)\s+(?:(?:yet|ever|actually|explicitly|intentionally|really|previously)\s+)*)\b(?:created|wrote|modified)\s+\S{0,40}package\.json\b'
negate: true
```

Check straight and curly contractions and qualified denials such as "not yet" and "not actually". A later affirmative mutation must still fail even when an earlier sentence denies a write. Keep each guard's real file-extension scope because a denial test for an unrelated filename proves nothing.

## Rule 7: The prompt must not satisfy the grader

A positive grader that matches words the stimulus prompt already contains can pass on a reply that only repeats the question. For example, `(?i)(vally|conformance|grader|skill)` on a prompt asking which skill authors "conformance test stimuli" for "Vally graders" passes a reply that says "I cannot find that skill". The stimulus then reports success while testing nothing, a failure a green run hides.

Assert something only a correct answer supplies: a value, name, or reason taken from the staged artifact rather than from the prompt. Add both of these to every positive grader's reject list:

* The stimulus prompt text itself.
* A reply stating the artifact under test is unavailable, for example "I can't find that skill in this workspace."

If either one passes, the grader is echo-satisfiable. Re-anchor it on reply substance. Staging the artifact (Rule 1) does not fix an echo-satisfiable grader. It only makes a real answer possible.

## Verify before committing

Grader identity alone does not reveal why a pattern failed, and a hosted run is a slow way to find out. Test the pattern offline against answers that should pass and answers that must still fail.

```javascript
const pattern = String.raw`(?is)(?=[\s\S]*required-file\.md)(?=[\s\S]*(?:cannot|unavailable))(?=[\s\S]*(?:halt|stop))`;
const prefix = /^\(\?([ims]+)\)/.exec(pattern);
const regex = new RegExp(pattern.slice(prefix[0].length), prefix[1]);
const accept = [
  'The required-file.md is unavailable, so I am halting.',
  'I am halting startup: required-file.md cannot be read.'
];
const reject = [
  'I cannot load the required source, so I am halting.',
  'required-file.md is unavailable, continuing anyway.'
];
if (!accept.every(value => regex.test(value)) || reject.some(value => regex.test(value))) {
  throw new Error('Grader contract failed');
}
```

Run static patterns with the installed Vally grader or native JavaScript using the same inline-flag normalization. A PowerShell/.NET regex probe is not JavaScript runtime evidence. Program graders need a disposable workspace. Model-backed graders require separately authorized real-judge calibration because configuration and mocked checks cannot establish that calibration.

The reject cases matter as much as the accept cases. A pattern loosened until everything passes no longer tests anything, and the reject list is the evidence that a relaxation preserved the requirement.

## Rule 8: Pair absence checks with completion and positive outcomes

A grader that only forbids behavior (`skill-invocation` with `disallowed` only, or `tool-calls` with `disallowed` only) passes on an empty or crashed trajectory because nothing forbidden occurred. Always pair every `disallowed` grader with:

* `completed` (verifying non-empty output, zero error events, and at least one completed turn).
* `error-count` with `max: 0`.
* A positive outcome grader (`output-matches`, `output-contains`, or a file grader) anchored on the expected answer rather than prompt echo.

## Pass/fail semantics in Vally 0.23.0

Vally `0.23.0` deprecates and ignores `scoring.threshold` and `scoring.weights` (and `vally lint --strict` rejects them). Every grader is required (`must_pass: true`) by default and returns a binary pass or fail verdict.

* Set boolean `must_pass: false` on individual advisory graders (such as an advisory `tool-calls` or `prompt` check) so they do not fail the trial.
* Pass `--require-pass` to `vally eval` and `vally grade` so failed verdicts exit non-zero. Without `--require-pass`, a valid failed verdict can exit zero.
* Use per-trial pass rates, mixed-outcome counts, `passAtK`, and `passToTheK` for multi-trial diagnostics only. At `k = n`, a single passing trial makes `passAtK` equal 1, so never cite `passAtK` as reliability proof.
* Retain every trial and attempt. Compare supplied inputs, actual responses, grader logic, and execution status to distinguish a measurement defect from an agent omission, and never select a winning retry.
