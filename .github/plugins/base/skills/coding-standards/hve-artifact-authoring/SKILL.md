---
name: hve-artifact-authoring
description: >
  Create and validate HVE Core agents, instructions, and skills with current frontmatter,
  package membership, subagent model routing, tracking, documentation, and validation conventions.
  Use when authoring a GitHub Copilot customization artifact in this repository.
argument-hint: "[targets=...] [artifact-type=agent|instruction|skill] [requirements=...]"
license: MIT
user-invocable: true
metadata:
  authors: "microsoft/hve-core"
  spec_version: "2.0.0"
  last_updated: "2026-12-09"
---

# HVE Artifact Authoring

## Goal

Author crisp, high-signal agents, instructions, and skills that follow HVE Core's current authoring, subagent model routing, distribution, documentation, and validation contracts. Use `hve-builder` for full lifecycle authoring and fresh-context review.

## Artifact Selection

| Artifact                         | Responsibility                                                | Activation                         |
|----------------------------------|---------------------------------------------------------------|------------------------------------|
| Agent (`.agent.md`)              | User-selected workflow or isolated subagent work              | Agent picker or parent dispatch    |
| Instruction (`.instructions.md`) | Conventions applied to matching paths                         | `applyTo` glob                     |
| Skill (`SKILL.md`)               | Reusable workflow, domain knowledge, references, or utilities | Semantic match or slash invocation |

Keep reusable workflows and domain knowledge in a **skill**. The Copilot harness does not load `.prompt.md` files; build repeatable entry points as user-invocable skills with `argument-hint`. Keep dedicated `.agent.md` subagent files rare: author one only when you need consistent specific instructions, explicit `tools:` scoping (granting or restricting tools), or shared instructions/templates preloaded via `skills:` from hidden skills (`disable-model-invocation: true`, plus `user-invocable: false` when not user-triggered) to keep internal skills out of the ambient model catalog. Otherwise, let the running parent dispatch a standard subagent directly with tailored instructions and tell it which skills to use.

## Flow

1. Identify responsibility, activation path, package ID, targets, success criteria, constraints, and stop rules. Reuse or refine an existing artifact before creating another.
2. Start from the matching bundled asset when creating a new artifact (`assets/agent-template.md`, `assets/instruction-template.md`, or `assets/skill-template.md`) and strip unused sections.
3. Write outcome-first, high-signal prose: encode non-obvious invariants, real failure modes, and project conventions rather than syntax or generic practices frontier models already know.
4. Add a `SECURITY.md` threat model only when a skill's scripts actually cross external trust boundaries (network calls, credentials, untrusted external data, or elevated operations), not for simple local read-only helpers.
5. Synchronize distribution and reference docs (`npm run plugin:sync`, `npm run docs:generate`, and `npm run extension:prepare` when packaging changes).
6. Run fast, targeted checks for the changed artifact types and verify results.

## Frontmatter Contract

Read [references/frontmatter-schemas.md](references/frontmatter-schemas.md) before selecting fields.

* Put YAML frontmatter first. Treat `description` on skills, instructions, and subagents the same as agent instructions: state only what it does and when it applies, with no marketing qualifiers or filler.
* Treat agent and subagent `tools:` as user-managed and opaque.
* Agent frontmatter supports optional scalar `model` (Copilot App model ID or catalog name), `reasoning-effort`, `context-tier`, `skills`, and `hooks`. Omit `model` on reusable subagents so parents can route by model family at dispatch time unless a fixed model is required.
* Never add `handoffs`, `agents`, or `argument-hint` to agents; never add `tools`, `model`, `skills`, or `applyTo` to skills.
* Set `user-invocable: false` on background subagents. Use `applyTo` only on instruction files.

## Package and Documentation Contract

Keep artifacts and their references inside their owning topic plugin directory. Root `plugin.json` covers All and the VS Code extension.

1. Run `npm run plugin:sync` after adding, moving, or removing a distributable artifact.
2. Run `npm run docs:generate` to refresh `docs/reference/` pages; edit only the preserved human-authored tail.
3. Run `npm run extension:prepare` when extension package metadata or README projections need refreshing.

## Delegation and Subagent Model Routing

Delegate work that gains parallel speedup, fresh-context isolation (such as independent review of canonical disk artifacts and `git diff`), or token efficiency. Keep small, tightly coupled edits inline.

Prefer dispatching a standard subagent directly from the running parent with tailored instructions (naming any skills it should use). Author a dedicated `.agent.md` subagent file only when consistent specific instructions, explicit `tools:` scoping, or `skills:` preloading of hidden (`disable-model-invocation: true`) skills is genuinely needed.

Every subagent dispatch defines inputs, read/write boundaries, return shape, consuming step, and **explicit `model`, `reasoning_effort`, and `context_tier`** parameters chosen from the live models exposed by the subagent tool, matched to task complexity and defaulting to the latest models in the calling model's family. User and repository instructions always override these defaults.

When dispatching a dedicated custom subagent, name it in the parent body by `name`. Subagents receive no custom instructions, so supply required rules via the dispatch prompt, the subagent body, or a preloaded skill.

## Tracking and Validation

Persist multi-turn state under `.copilot-tracking/` and keep tracking paths out of production code, comments, and docstrings.

Run only the fast, targeted checks covering your changes:

| Command                       | Ownership                              |
|-------------------------------|----------------------------------------|
| `npm run lint:frontmatter`    | Frontmatter schema compliance          |
| `npm run lint:md`             | Markdown syntax and style              |
| `npm run lint:tables`         | Markdown table formatting              |
| `npm run lint:models`         | Model catalog and reference validation |
| `npm run validate:skills`     | Skill directory structure              |
| `npm run plugin:validate`     | Plugin membership and hooks            |
| `npm run docs:generate:check` | Generated reference-page drift         |

## Stop Rules and Final Response

Stop as `Blocked` if target identity or write authority is unresolved, or `Revise` if targeted checks fail. Report the changed artifacts, synchronization steps run, targeted check results, and any remaining limitations.
