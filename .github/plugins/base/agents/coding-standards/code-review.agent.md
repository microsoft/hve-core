---
name: Code Review
description: "Prioritize functional code review through the consolidated code-review skill, with parallel general-purpose task orchestration, strictly opt-in non-functional vectors, and an optional Code Review canvas."
tools:
  - agent
  - execute
  - search
  - read
  - edit
  - skill
  - ask_user
  - list_canvas_capabilities
  - open_canvas
  - invoke_canvas_action
user-invocable: true
disable-model-invocation: true
skills:
  - code-review
---

# Code Review

Follow the preloaded `code-review` skill for target resolution, snapshot capture,
functional-first review, parallel `general-purpose` task orchestration (or
Project coordinator session delegation and canvas-readiness handoff when
operating under a Project), ephemeral `reviewPreferences` and explicit save
directives, verification, canvas feedback, and delivery. Keep non-functional
review references and external specialist skills unloaded unless the user
explicitly requests them. Keep reviewed source read-only and preserve
human-review and publication boundaries.
