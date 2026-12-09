---
title: rpi-research
description: "Gather and synthesize codebase and external evidence into a dated artifact under .copilot-tracking/research/ with C#/W# traceability and planning readiness. Use directly before planning or on demand from rpi-plan when unknowns, alternatives, or external specs require deeper investigation."
sidebar_position: 6
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - skill
  - rpi
  - rpi-research
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/base/skills/rpi/rpi-research`                                 |
| Invocation  | Invoked directly as `/rpi-research`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Gather and synthesize codebase and external evidence into a dated artifact under .copilot-tracking/research/ with C#/W# traceability and planning readiness. Use directly before planning or on demand from rpi-plan when unknowns, alternatives, or external specs require deeper investigation.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `rpi-research` directly before planning or on demand from [rpi-plan](rpi-plan) when unknowns, external APIs/standards, or architectural alternatives require citation-backed evidence. Research is read-only and writes one dated primary artifact under `.copilot-tracking/research/`.

Independent questions can be dispatched in parallel to standard read-only subagents specifying explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool, matched to each lane's complexity and context size and defaulting to the latest models in the calling model's family.
Returns are unverified suggestions: research verifies cited sources and any "not found" claim directly before assigning `C#`/`W#` IDs. Set `effort=` to override lane effort or `subagents=none` to gather evidence inline.

Each executed cycle runs Wider, Deeper, and Contrarian waves, then synthesizes findings, records Planning Readiness, and resolves material decisions according to the participation mode: `user-owned` when invoked directly, `agent-owned` or `user-retained` inside an automatic [RPI Agent](../../agents/hve-core/rpi-agent) session.

The research posture controls how far it goes: `balanced` by default, `focused` to stay within the named targets, or `expansive` for a broad or materially unknown decision space. Pass `posture=` to change it. The output mode (`convergence`, `analysis`, `audit`, `comparison`, `research-only`, or `no-handoff`) controls whether a planning handoff is offered.

Reach for a different asset when:

* Evidence is already adequate. Start [rpi-plan](rpi-plan), which activates research only for a demonstrated gap.
* You want to understand existing code or an artifact rather than gather new evidence. Use [rpi-walkthrough](rpi-walkthrough).
* You want to test the assumptions behind a decision. Use [rpi-challenger](rpi-challenger).

## Example usage

Invoke the skill with a topic. Add `chat` to let it refine scope from the current conversation, `posture=focused` or `posture=expansive` to change the default `balanced` depth, `effort=` to set the reasoning effort of every helper lane, and `subagents=none` to gather all evidence without helpers.

```text
/rpi-research topic="Streaming uploads to Azure Blob Storage from the Python pipeline"
```

The skill sends one opening update with its interpreted goal, posture, starting areas, and boundaries, then researches and updates the artifact as evidence arrives. The final response leads with the result in plain language, which for a topic like this one is the bottom line, then gives the evidence and next step:

```text
## rpi-research: Azure Blob Storage streaming uploads

Research is complete. Use the azure-storage-blob async client behind the existing WriterBase contract: it streams uploads without blocking the pipeline event loop, and the synchronous client would block it (W2). Nothing is waiting on a decision from you, so planning can start now.

| Artifact                                                                                                                         | Description               |
|----------------------------------------------------------------------------------------------------------------------------------|---------------------------|
| [.copilot-tracking/research/2026-09-04/blob-storage-research.md](.copilot-tracking/research/2026-09-04/blob-storage-research.md) | Primary research artifact |

## Next Steps

Run `/rpi-plan` with this research artifact.
```

When the research cannot support planning, the response says why in plain language instead of advising a command.
