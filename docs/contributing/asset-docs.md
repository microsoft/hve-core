---
title: Asset reference documentation
description: How contributors generate, author, and validate reference pages for agents, instructions, and skills
sidebar_position: 12
author: Microsoft
ms.date: 2026-12-14
ms.topic: how-to
keywords:
  - asset documentation
  - generated documentation
  - agents
  - prompts
  - instructions
  - skills
  - documentation drift
estimated_reading_time: 7
---

Every documentable agent, instruction, and skill has a paired page in the
[Asset Catalog](../reference/). Treat that page as part of the artifact,
not as optional follow-up documentation. The generator keeps source metadata in
sync, while contributors own the usage guidance that requires human judgment.

## Which assets require a page

The generator discovers package-scoped assets under `.github/plugins/<pkg>/`
(and legacy `.github/<kind>/<collection>/`) and creates one reference page for
each asset. Root-level repo-specific artifacts and files under deprecated
directories are excluded.

| Source asset                                                             | Reference page                                 |
|--------------------------------------------------------------------------|------------------------------------------------|
| `.github/plugins/<pkg>/agents/<path>/<name>.agent.md`                    | `docs/reference/agents/<path>/<name>.md`       |
| `.github/plugins/<pkg>/instructions/<path>/<name>.instructions.md`       | `docs/reference/instructions/<path>/<name>.md` |
| `.github/plugins/<pkg>/skills/<path>/<skill>/SKILL.md` and support files | `docs/reference/skills/<path>/<skill>.md`      |

The generator and validator still recognize a `prompt` kind under `.github/prompts/`, but
HVE Core no longer accepts prompt files, so no prompt pages exist. A reusable slash
command is a user-invocable skill and gets a skill page.

Nested paths are preserved. For example,
`.github/plugins/trust-and-safety/agents/security/subagents/security-assessor.agent.md` maps to
`docs/reference/agents/security/subagents/security-assessor.md`.

## Know which regions you own

An asset page combines generated data with a human-authored tail. The boundary is
deliberate so metadata can refresh without erasing usage guidance.

| Region                                                               | Owner       | How to update it                             |
|----------------------------------------------------------------------|-------------|----------------------------------------------|
| YAML frontmatter                                                     | Generator   | Update the source asset and regenerate       |
| Metadata table between the `metadata` markers                        | Generator   | Update the source asset and regenerate       |
| `What it does` heading and content through the `overview` end marker | Generator   | Update the source description and regenerate |
| `When to use it`                                                     | Contributor | Edit the reference page                      |
| `How to use it`, when the asset is interactive                       | Contributor | Edit the reference page                      |
| `Example usage`                                                      | Contributor | Edit the reference page                      |

The authored tail starts after this marker:

```markdown
<!-- END AUTO-GENERATED: overview -->
```

`npm run docs:generate` preserves everything after that marker byte-for-byte.
Do not edit generated frontmatter, marker blocks, the `What it does` heading, or
catalog index pages by hand. A later generation run will replace those edits.

> [!CAUTION]
> Do not remove or rename the `AUTO-GENERATED` markers. The generator refuses to
> rewrite a page with damaged overview markers because rebuilding it could discard
> the authored tail.

## Update an asset and its page

Use this sequence whenever you add, change, move, or remove a documentable asset:

1. Edit the source artifact under `.github/`.
2. Run `npm run docs:generate` from the repository root.
3. Review the generated diff under `docs/reference/`. Confirm new, moved, and
   removed pages match the source change.
4. Update the authored tail of the paired page. Remove `<!-- asset-docs:stub -->`
   from each section you author after replacing its placeholder text. A Required
   section cannot retain the sentinel for any documentable kind;
   an Optional section may remain a scaffold.
5. Run `npm run docs:generate:check` to confirm a second generation pass reports
   no drift.
6. Run `npm run lint:asset-docs` to validate full-repository coverage, orphaned
   pages, required structure, and generated-region sync.
7. Run `npm run lint:md` and `npm run lint:md-links` before submitting the pull
   request.

For a new asset, generate its page before writing the authored sections. For an
existing asset, regenerate first so source-derived content is current, then review
the preserved authored tail for behavioral drift.

## Write useful authored sections

Use the authored tail to explain decisions that cannot be derived safely from
frontmatter alone:

* `When to use it` identifies the right scenarios, prerequisites, and nearby
  alternatives.
* `How to use it` explains invocation and the important steps for an interactive
   agent. Skills use `Example usage` for invocation and workflow steps;
   their `How to use it` section is not applicable under the shared contract.
* `Example usage` shows representative input, the expected execution flow or
  output, and a clear success signal.

Keep examples specific enough to test. Avoid repeating the generated description
or promising behavior that the source artifact does not define.

For skills, distinguish user-invocable commands from reference-only knowledge
loaded by a consuming workflow. Do not invent a slash command for a load-only
skill. Show materially different modes where needed, including inputs, outputs,
prerequisites, and any confirmation or human-review boundary.

### Draft examples with HVE Builder

For user-invocable agents and skills, use the
[hve-builder](../reference/skills/hve-core/hve-builder.md) authoring path to
develop and review a representative example while creating or improving the source
artifact. HVE Builder applies a review pass against its requirements catalog and
host validation, so the example can reflect reviewed behavior
rather than an invented happy path.

Invoke `hve-builder` from Copilot Chat with the target path, the paired reference
page, and your requirements. A focused request can use this shape:

```text
Use hve-builder in improve mode on .github/agents/<package>/<name>.agent.md and
draft one representative usage example. Include the user request, invocation,
expected output, and success indicators so I can add the verified example to the
authored Example usage section of docs/reference/agents/<package>/<name>.md.
```

Copy only the reviewed example into the authored tail. Do not ask HVE Builder or
another model to rewrite generated regions.

## Understand the CI gate

Local and pull request validation use the same validator at different scopes:

| Context                   | Scope                | Enforcement                                                                                                     |
|---------------------------|----------------------|-----------------------------------------------------------------------------------------------------------------|
| `npm run lint:asset-docs` | Full repository      | Coverage, orphans, structure, generated-region sync, and Required authored guidance for every documentable kind |
| Pull request validation   | Changed assets/pages | The same checks, limited to paths affected relative to the configured base                                      |

The changed-files scope prevents unrelated pre-existing findings from blocking a
pull request. It still catches a changed source with a missing or stale page, a
changed page with no source, and renames or deletions that leave an orphan.

The generator and CI gate do not author human judgment. Required authored stubs
are errors for every documentable kind in every validator invocation, including
direct script calls. There is no per-kind opt-in selector
or warning-first tier. Optional instruction examples remain advisory, and
NotApplicable sections are excluded from authored-content checks.

The authored check detects the `asset-docs:stub` sentinel; it is not a prose-quality
assessment or a detector for blank bodies. Review the content against the source
artifact rather than removing the marker alone.

## Apply the completed completeness rollout

The four increments established the current Required, Optional, and NotApplicable
section rules. Every documentable kind now enforces Required authored content:

1. [Instructions (#2361)](https://github.com/microsoft/hve-core/issues/2361),
   enforced: require `When to use it`; `How to use it` is not applicable and
   `Example usage` is optional.
2. [Prompts (#2362)](https://github.com/microsoft/hve-core/issues/2362), enforced:
   require `When to use it`, `How to use it`, and `Example usage`. HVE Core has since
   stopped accepting prompt files.
3. [Skills (#2363)](https://github.com/microsoft/hve-core/issues/2363), enforced:
   require `When to use it` and `Example usage`, with richer multi-mode examples
   where needed; `How to use it` is not applicable.
4. [Agents (#2364)](https://github.com/microsoft/hve-core/issues/2364), enforced: require all
   applicable authored sections, including orchestration, delegation, and handoff
   behavior where relevant.

Interactive agent pages require `How to use it`; delegated subagents omit that
section and describe parent dispatch, expected returns, and authority limits in
their examples. Curated companion links belong in the authored tail, not a new
generated convention.

## Resolve common failures

| Finding            | Resolution                                                                                |
|--------------------|-------------------------------------------------------------------------------------------|
| Missing page       | Run `npm run docs:generate`, then author the new page tail                                |
| Generated sync     | Update the source asset and run `npm run docs:generate`; do not patch the generated block |
| Orphaned page      | Restore the source asset or delete the obsolete page, then regenerate catalog indexes     |
| Missing markers    | Restore the expected markers from the template or delete and re-scaffold an unedited page |
| Authored stub      | Replace placeholder prose, remove the stub sentinel, and rerun validation                 |
| Inaccurate example | Re-test the source behavior and update only the authored `Example usage` section          |

If regeneration produces an unexpected broad diff, stop and inspect the source asset,
collection state, and generator output before committing. Generated churn is a signal
to investigate, not a reason to accept the diff wholesale.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
