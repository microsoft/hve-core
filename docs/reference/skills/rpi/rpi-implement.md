---
title: rpi-implement
description: "Execute approved RPI plan tasks, update plan checkboxes and Guidance pointers, and record behavioral changes and validation in .copilot-tracking/changes/. Use when an approved plan is ready to implement or resume."
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - skill
  - rpi
  - rpi-implement
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                           |
|-------------|---------------------------------------------------------------------------------|
| Kind        | skill                                                                           |
| Source      | `.github/plugins/base/skills/rpi/rpi-implement`                                 |
| Invocation  | Invoked directly as `/rpi-implement`, or loaded on demand by referencing agents |
| Interactive | No                                                                              |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Execute approved RPI plan tasks, update plan checkboxes and Guidance pointers, and record behavioral changes and validation in .copilot-tracking/changes/. Use when an approved plan is ready to implement or resume.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `rpi-implement` to work through an approved plan. Declare the scope as the full plan, one `Pxx` phase, or one `Pxx-Txx` task; the skill starts at the first unchecked dependency-ready item in that scope and works in plan order. It checks each `Pxx-Txx` marker as soon as its `Requirements:` hold, runs the checks the plan names, and keeps a condensed changes log in `.copilot-tracking/changes/` that describes the behavior or functionality each completed item changed rather than the edits made.

Implementation also keeps the plan current. Checked task markers, implementation-only
`Guidance:` pointers and out-of-scope `## Follow-Up Items` are annotations, so normal progress
continues. When evidence changes task wording, references, requirements, architecture, capability,
safety or dependencies, the implementer updates the affected plan sections directly. An unresolved
significant or divergent choice needs your decision before affected work resumes; an evidence-backed
clarification does not. A change that needs replanning beyond the affected tasks returns to
[rpi-plan](rpi-plan).

Implementation does not require subagents. When a dispatch tool is available and you have not said otherwise, it may run
dependency-ready tasks that change different files in parallel subagents, and it verifies each result before checking the
task. Pass `subagents=none` to implement every task in the conversation.

Implementation does not require a plan critique. If you skipped the critique, implementation proceeds
normally. When the plan is marked not ready or has unresolved blocking critique findings, the
implementer names them and confirms with you before implementing affected tasks.

When a plan update changes, or completed behavior differs from, a requirement that cites a BRD,
PRD, or ADR, the implementer adds a `## Business Alignment` entry to the changes log. The entry
names the source, the cited IDs, the owner from the source's frontmatter, what changed and why, your
decision, and whether the change is a `clarification`, a `divergence-confirmed`, a `source-gap`, or
a `pending-decision` awaiting your answer. Before handing off to review, the implementer compares
the finished work with every cited requirement so a quiet divergence still gets an entry, and a
`pending-decision` entry holds review until you decide. The closeout lists the entries. Review uses
them to check alignment and to offer a note to the source owner. Implementation never edits the
source document or contacts anyone.

Reach for a different asset when:

* No approved plan exists. Run [rpi-plan](rpi-plan) first; do not implement from research alone.
* The implementation is finished and ready for review. Run [rpi-review](rpi-review) for acceptance verification and [rpi-refine](rpi-refine) for subtractive simplification.
* The change is small and isolated. Edit directly instead of creating lifecycle artifacts.

## Example usage

Run one bounded task:

```text
/rpi-implement plan=.copilot-tracking/plans/2026-09-04/blob-storage-plan.md task=P01-T01
```

The skill sends one `RPI Implement` opening with the scope, write boundary, and planned validation, then reports material results as they land. A bounded closeout confirms only its scope:

```text
* Implementation execution: Complete for P01-T01
* Completed markers: P01-T01; remaining active-plan markers: P01-T02, P02-T01, P03-T01
* Validation: `npm run test:py -- tests/storage` passed
* Plan updates: added `Guidance:` to P02-T01 pointing at `BlobStorageClient.upload_stream`
* Review readiness: not ready; P01-T02 and later phases remain

| Artifact                                                                                                                     | Description    |
|------------------------------------------------------------------------------------------------------------------------------|----------------|
| [.copilot-tracking/changes/2026-09-04/blob-storage-changes.md](.copilot-tracking/changes/2026-09-04/blob-storage-changes.md) | Changes record |

## Next Steps

Run `/rpi-implement plan=... task=P01-T02`, or omit `task` to complete the rest of the plan.
```

A later invocation can implement accepted `RV-xxx` and `RF-xxx` findings directly or through new `Pxx` follow-up phases as ordinary work without automatically triggering another full review.
