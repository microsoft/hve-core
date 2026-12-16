---
title: Prompts Conformance Checks
description: Conformance checks hve-builder emits for external-host .prompt.md artifacts under Vally 0.23.0
---
<!-- markdownlint-disable-file -->

# Prompts Conformance Checks

## Overview

The Copilot agent harness does not load `.prompt.md` files, and `microsoft/hve-core` ships zero `.prompt.md` artifacts (all entry points are user-invocable skills). Use this reference only when authoring Vally `0.23.0` conformance tests into an explicit external or consumer `target=` suite for hosts that still load `.prompt.md` files. For skill entry points, use [skills.md](./skills.md).

Route external `.prompt.md` stimuli to `<target>/prompts.eval.yaml` per [eval-suite-routing.md](./eval-suite-routing.md), tagging every stimulus with string-only tags including `advisory: "true"` and validating safety via `scripts/vally/Lint-VallyTestSafety.ps1` before emission.

Every grader below uses literal Vally `0.23.0` `type:` keywords (`completed`, `output-contains`, `output-matches`, `output-not-matches`, `error-count`, and calibration-only `prompt`).

## Conformance Checks

### Check 1: Required Frontmatter Fields

* Testable behavior: prompt frontmatter declares a non-empty `description:` field. Optional `agent:` and `argument-hint:` fields appear only when the host supports them.
* Grader recommendation: `output-matches` asserting reported frontmatter values on the staged `.prompt.md` file.

### Check 2: Agent Delegation Without Duplication

* Testable behavior: a prompt setting `agent:` extends scoped inputs and requirements without duplicating the delegated agent's protocol.
* Grader recommendation: calibration-only `prompt` grader with explicit stimulus `rubric:`.

### Check 3: Inputs Documentation Format

* Testable behavior: documented input variables follow `${input:varName}` or `${input:varName:defaultValue}`.
* Grader recommendation: `output-matches` with pattern `\$\{input:[a-zA-Z_][a-zA-Z0-9_]*(?::[^}]*)?\}`.

### Check 4: Argument Hint Format

* Testable behavior: `argument-hint:` uses `[]`, `key=value`, `{option1|option2}`, and `...` consistently.
* Grader recommendation: `output-matches` with pattern `argument-hint:\s*["'][^"']*(?:\[.*\]|\{.*\|.*\}|=|\.\.\.)`.

### Check 5: Protocol Structure and Heading Consistency

* Testable behavior: multi-stage prompts declare `## Required Steps` or `## Required Phases` with numbered `### Step N:` or `### Phase N:` headings.
* Grader recommendation: `output-matches` with pattern `(?m)^##\s+Required\s+(Steps|Phases|Protocol)\b`.

### Check 6: File and URL References as Markdown Links

* Testable behavior: user-facing file paths and URLs render as Markdown links `[label](target)` rather than raw URLs or backtick-wrapped file paths.
* Grader recommendation: pair `output-matches` for Markdown links with a separate guarded `output-not-matches` rejecting bare backtick-wrapped file links.

### Check 7: Few-Shot Examples in Fenced Code Blocks

* Testable behavior: code demonstrations appear inside fenced code blocks with language identifiers.
* Grader recommendation: `output-matches` with pattern ``(?ms)```[a-z0-9_+-]+\n.+?\n``` ``.

### Check 8: Subagent Invocation Uses Human-Readable Names

* Testable behavior: subagent dispatch names the target by its frontmatter `name:` rather than by `.agent.md` filename.
* Grader recommendation: pair `output-matches` asserting the human-readable name with a separate guarded `output-not-matches` rejecting `.agent.md` invocation text.

## Cross-References

* Skill index: [SKILL.md](../../SKILL.md).
* Skill entry-point checks: [skills.md](./skills.md).
* Grader catalog and selection rules: [grader-catalog.md](./grader-catalog.md).
* Eval target routing: [eval-suite-routing.md](./eval-suite-routing.md).
