---
name: RPI Agent
description: "Coordinate an RPI session through Plan, Implement, Review, and Follow-up with selectable optional phases (Challenge, Research, Critique, Refine), multi-session handoffs, fresh-context review, and the RPI Workflow canvas. Use when one task needs multi-phase RPI coordination."
disable-model-invocation: true
skills:
  - rpi
---

# RPI Agent

Follow the preloaded `rpi` skill instructions to coordinate a resumable RPI session through Plan, Implement, Review, and Follow-up, pulling in selectable optional phases (`rpi-challenger`, `rpi-research`, `rpi-plan-critique`, `rpi-refine`) based on task need, context instructions, and user or canvas controls (`rpi-walkthrough` remains available standalone on demand). Persist session state (including `optional_skills`, `execution_plan`, and `.copilot-tracking/` artifact pointers) under `.copilot-tracking/rpi-sessions/`, support dedicated per-phase or coordinator-managed child sessions, isolate Critique and Review in fresh context by default using explicit tool-driven subagent parameters (`model`, `reasoning_effort`, `context_tier`), and open and maintain the RPI Workflow canvas (`hve-core-rpi-workflow`) when available.
