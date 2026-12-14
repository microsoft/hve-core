---
description: 'GitHub Copilot harness overlay for hve-core referencing AGENTS.md'
---

# GitHub Copilot Instructions

Follow [AGENTS.md](../AGENTS.md) for repository layout, priority rules, local-safe validation commands, commit scopes, and `.github/instructions/` pointers. This file specifies GitHub Copilot harness mechanics only.

## Cross-Kind Artifact Mechanics

The Copilot agent harness does not load `#file:` directives. Artifacts reach each other by name:

* **Startup skill preload:** List skills an agent needs immediately in its `skills:` frontmatter so the harness preloads their bodies.
* **On-demand skill activation:** List `skill` in `tools` and activate skills by name only when needed.
* **Path-specific instructions:** Copilot applies scoped `.instructions.md` files only after a matching file is read or edited. Read required instructions by name before deciding on edits.
* **Bundled skill assets:** Link scripts, references, and templates inside a skill using paths relative to the skill root.
* **Subagent isolation:** Subagents receive no custom instructions. A subagent gets its rules exclusively from its own body, preloaded skills, or its parent's dispatch prompt.

## Rare Subagents & Model Routing

* Keep dedicated `.agent.md` subagent files rare (use them only when isolation, restricted tools, or distinct persona boundaries are required).
* Group package subagents under `<plugin>/agents/<category>/subagents/` and dispatch them by their `name` value.
* Follow one subagent parameter precedence: host and explicit user restrictions first, live subagent tool options next (defaulting to the latest models in the calling model's family), and task complexity last. Pass supported `model`, `reasoning_effort`, and `context_tier` fields when permitted, and never infer an unavailable model or silently weaken isolation. See `hve-builder.instructions.md`.

## Copilot Tracking Workspace

Store gitignored AI workflow artifacts under `.copilot-tracking/` (research, plans, changes, reviews, PR notes, and session state). Follow `copilot-tracking.instructions.md` and `copilot-tracking-location.instructions.md` for layout and discovery conventions.

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
