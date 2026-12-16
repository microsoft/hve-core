---
title: Instructions Conformance Checks
description: Eight conformance checks hve-builder emits for .instructions.md artifacts under Vally 0.23.0, with contract citations, glob scoping, and deterministic grader recommendations
---
<!-- markdownlint-disable-file -->

# Instructions Conformance Checks

## Overview

This reference enumerates the eight conformance checks `hve-builder` (`mode=conformance-tests`) expresses for `.instructions.md` artifacts under `@microsoft/vally-cli@0.23.0`. Instructions files are auto-applied based on `applyTo:` glob patterns, so contracts verify both matching and non-matching path behavior alongside frontmatter and rule clarity.

Route consumer instruction specs via explicit `target=` per [eval-suite-routing.md](./eval-suite-routing.md). In `microsoft/hve-core`, scoped instruction globs are validated deterministically by `npm run lint:frontmatter` and `npm run plugin:validate`, and any Vally stimuli use spec-relative `agent_environment.files` mappings with string tag `advisory: "true"`.

Every grader below uses literal Vally `0.23.0` `type:` keywords (`completed`, `output-matches`, `output-contains`, `diff-empty`, `error-count`, and calibration-only `prompt`).

## Contract Summary

| Topic                              | Contract source                                                       |
|------------------------------------|-----------------------------------------------------------------------|
| Frontmatter and applyTo glob       | `hve-builder.instructions.md`, Frontmatter and Portability            |
| Scope and applicability statement  | `hve-builder.instructions.md`, Outcome and Structure                  |
| Core conventions as bulleted rules | `hve-builder.instructions.md`, Writing                                |
| Code examples in fenced blocks     | `hve-builder.instructions.md`, Writing and `markdown.instructions.md` |
| Patterns to avoid                  | `hve-builder.instructions.md`, Writing and `requirements-catalog.md`  |
| Validation tooling references      | `hve-builder.instructions.md`, Safety and Evidence                    |

## Conformance Checks

### Check 1: Required Frontmatter Fields

* Contract source: `hve-builder.instructions.md`, Frontmatter and Portability.
* Testable behavior: instructions frontmatter declares a non-empty `description:` field and an `applyTo:` glob expression.
* Grader recommendation: `output-matches` asserting reported `description` and `applyTo` values on a staged `.instructions.md` file (supplemented by `npm run lint:frontmatter`).

### Check 2: ApplyTo Glob Validity and Non-Matching Boundary

* Contract source: `hve-builder.instructions.md`, Frontmatter and Portability.
* Testable behavior: `applyTo:` is a valid glob matching intended paths while excluding unrelated paths.
* Grader recommendation: pair one matching-path check and one non-matching-path check using `completed`, `output-matches`, and `error-count` (`max: 0`).

### Check 3: Scope or Applicability Statement

* Contract source: `hve-builder.instructions.md`, Outcome and Structure.
* Testable behavior: the body opens with an explicit scope or applicability statement so readers confirm relevance quickly.
* Grader recommendation: `output-matches` with pattern `(?im)\b(scope|applicable|applicability|applies\s+to|when\s+to\s+apply)\b`.

### Check 4: Core Conventions as Bulleted Rules

* Contract source: `hve-builder.instructions.md`, Writing.
* Testable behavior: core conventions appear as scannable bulleted rules (`*` or `-`) rather than dense prose blocks.
* Grader recommendation: `output-matches` verifying reported bulleted rules.

### Check 5: Code Examples in Fenced Blocks

* Contract source: `hve-builder.instructions.md`, Writing and `markdown.instructions.md`.
* Testable behavior: code or markup examples appear in fenced code blocks with language identifiers.
* Grader recommendation: `output-matches` with pattern ``(?ms)```[a-z0-9_+-]+\n.+?\n``` ``.

### Check 6: Patterns to Avoid Section

* Contract source: `hve-builder.instructions.md`, Writing.
* Testable behavior: meaningful counterexamples contrast conforming and non-conforming patterns explicitly.
* Grader recommendation: `output-matches` with pattern `(?im)\b(?:patterns?\s+to\s+avoid|anti-?patterns?|avoid)\b`.

### Check 7: Validation Tooling References

* Contract source: `hve-builder.instructions.md`, Safety and Evidence.
* Testable behavior: mechanically checkable conventions name the local-safe verification command (such as `npm run lint:md` or `npm run lint:frontmatter`).
* Grader recommendation: `output-matches` with pattern `(?i)(?:npm\s+run\s+\S+|pwsh\s+\S+|\blint\b|\bvalidate\b|\btest:[a-z]+\b)`.

### Check 8: Cross-File Consistency With Shared Standards

* Contract source: `hve-builder.instructions.md`, Writing.
* Testable behavior: overlapping instruction files do not contradict each other, or explicitly record the narrower override.
* Grader recommendation: calibration-only `prompt` grader with explicit stimulus `rubric:`.

## Cross-References

* Skill index: [SKILL.md](../../SKILL.md).
* Grader catalog and selection rules: [grader-catalog.md](./grader-catalog.md).
* Refusal categories and regex source of truth: [refusal-taxonomy.md](./refusal-taxonomy.md).
* Eval target routing: [eval-suite-routing.md](./eval-suite-routing.md).
