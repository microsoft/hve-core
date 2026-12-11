---
description: "Reference protocol for dispatching fresh-context lens subagents and merging verified candidates into one PC-xxx critique record."
---

# Lens Assessment Reference

## Lenses

| Lens           | Question                                                                                                                                                                                            | Reads                                                      |
|----------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------------------------------|
| Coverage       | Do the tasks cover every requirement, goal, and acceptance condition, with task `Requirements:` a reader can check?                                                                                 | Plan requirement lists and every task; requirement sources |
| Evidence       | Are the plan's claims, decisions, `Details:`, and `References:` supported by the supplied research and evidence?                                                                                    | Plan; research and evidence                                |
| Executability  | Can each phase run as written, including dependencies and order, tools and environments, checks that can fail, and budgets?                                                                         | Plan; evidence about tools and environments                |
| Risk           | Are material risks, side effects, and irreversible, shared-system, or externally visible actions handled, are user decisions identified, and what material concern does the plan leave unaddressed? | Plan; risk-relevant evidence                               |
| Reconciliation | Is each earlier finding resolved, still open, or superseded, and did the corrections introduce regressions?                                                                                         | Plan; earlier critique                                     |

Run Coverage, Evidence, Executability, and Risk for an initial critique. For a follow-up critique, run Reconciliation and only the lenses whose subject the corrections changed, scoped to the changed text. For a compact single-phase plan, one standard fresh-context subagent may cover all four lenses together; for multi-phase plans, dispatch lenses in parallel (splitting long Evidence/Executability/Risk spans by phase range while keeping Coverage whole).

## Dispatch

Fill in this self-contained assignment for each lens and dispatch fresh-context `general-purpose` subagents (or custom subagents explicitly designated for `rpi-plan-critique` via their `description`, `AGENTS.md`, or loaded skill instructions) in one parallel batch before reading any return:

```text
Lens: <name>. <question from the Lenses table>
Plan: <plan path>; scope: <phases, tasks, or sections>
Evidence: <paths the lens reads; for Reconciliation, the earlier critique path>
Confirmed direction: the plan's User Decisions and Requirements section, plus <caller-supplied decisions, or none>
Depth: <standard or deep>
Severity scale: <the four definitions from Severity scale>
Constraints: Read only the plan and supplied evidence (do not open unsupplied files), edit no files, run no validation, dispatch no nested subagents, and do not assign PC-xxx IDs or verdicts (the critique parent owns IDs, final severities, verdicts, and artifacts).
Return: Status (`Complete`, `Partial`, `Blocked`, or `Needs clarification`), candidate findings (plan location `Pxx`/`Pxx-Txx`/heading, short quote, checked basis, concern/impact, suggested severity, smallest useful change, confidence), Consistent areas, Not assessed boundaries, and blocking Outside-the-lens concerns.
```

Leave out any list of suspected weaknesses and author observations so each subagent assesses independently rather than confirming author bias.

Always specify explicit `model`, `reasoning_effort`, and `context_tier` from the live models exposed by the subagent tool rather than leaving them unset, matching them to the lens's complexity and context size and defaulting to the latest models in the calling model's family. User, repository, and explicit `effort=` overrides always take precedence.

## Severity scale

Rate each finding by its consequence for how this plan will actually run, such as a supervised test or a production change.

* Critical: the plan cannot be implemented as written, or implementing it would cause harm or irreversible damage.
* High: implementation would likely fail, miss an acceptance criterion, or cause an unintended side effect.
* Medium: likely rework, or an unsupported claim or gap that would change a decision.
* Low: a demonstrated minor error, such as a wrong count or citation. In `standard` depth, record a Low finding only for a demonstrated error, not for a possible improvement.

## Merge the returns

Merge each lens's result as it arrives, whether a critic's return or a lens assessed inline, and save the record before the next so the critique shows live progress. Set dispatched lens rows to `in progress`.

1. Treat each concern under `Outside the lens` as a candidate too. Verify each candidate by finding its quote at the cited location and checking the named evidence when the concern depends on it.
2. Merge duplicates into the earliest affected `PC-xxx` finding.
3. Record a `PC-xxx` finding only for a verified candidate with its final severity. Reject candidates contradicted by evidence or already resolved by confirmed user direction, noting the reason in `Lens Assessments`. Update the lens row status and save.
4. When a lens returns `Partial`, `Blocked`, `Needs clarification`, or nothing, cover small gaps inline; otherwise record the unassessed boundary and set execution to `Partial`.
5. Do not dispatch a second round of lenses for the same critique.
