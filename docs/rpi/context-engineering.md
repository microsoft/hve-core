# Context Engineering: Why AI Context Management Matters

In a long chat, Copilot may continue editing when you meant to plan a different change. If it skips the project's existing validators, start a new chat and ask it to inspect them first. For work already in progress, point it to the saved plan.

## Why Long Chats Drift

After a long implementation loop, the conversation holds diffs, file reads, and test output from the previous task. When a new request arrives in the same chat, Copilot may continue editing in that pattern instead of planning the new change or checking local validators.

Starting a new chat or running `/clear` clears stale output from earlier work while keeping saved plans, change logs, and review records intact under `.copilot-tracking/`.

## Choosing Between `/clear`, `/compact`, and a New Chat

`/rpi` stores canonical state on disk under `.copilot-tracking/`, so you do not need chat history to retain decisions, plans, or progress. Reset or shrink context deliberately:

| Command or action   | Effect                            | Use when                                                            |
|---------------------|-----------------------------------|---------------------------------------------------------------------|
| `/clear`            | Removes all conversation history  | Switching tasks, changing phases, or recovering from drift          |
| `/compact`          | Summarizes history to cut tokens  | Mid-phase when you need continuity without carrying raw tool output |
| New chat            | Opens a separate clean session    | Starting unrelated work or running a phase in fresh isolation       |
| Reference artifacts | Loads only selected files on disk | Resuming an existing RPI task after a reset                         |

You run `/compact` yourself in chat. When stale tool output outweighs useful state, a phase's closing Next Steps section suggests running `/compact` and names the state and artifact paths to keep. Keep in mind that `/compact` summarizes history and can drop subtle details. For cross-session persistence or phase transitions, rely on the saved files in `.copilot-tracking/`.

## Restoring Context From Durable Artifacts

After `/clear` or in a new chat, bring only the needed task evidence back into view. To resume, give Copilot the saved plan and change log. Include the critique if one ran:

* Name the artifact paths directly so Copilot reads the exact records.
* With `/rpi phase=full` (or `/hve-core:rpi phase=full` and `/hve-base:rpi phase=full` in VS Code), pass the task slug. The skill matches it against `.copilot-tracking/rpi-sessions/` and resumes from the recorded phase and artifact pointers.

| Transition or resumption point | Files to reference                                                                                                        |
|--------------------------------|---------------------------------------------------------------------------------------------------------------------------|
| Optional Research -> Plan      | `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md`                                                     |
| Plan -> Implement              | `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md` (include `-plan-critique.md` if Critique ran)              |
| Implement -> Review            | `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md` with the saved plan (include the critique if one ran) |
| Review -> Follow-up            | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md` (and `-refinement.md` when Refine ran)            |

Navigate plans by stable `Pxx` and `Pxx-Txx` IDs, headings, and `<!-- rpi:... -->` markers such as `<!-- rpi:phase id=P01 -->` or `<!-- rpi:task id=P01-T01 -->`. When multiple artifact sets exist, cite the exact path so the resumed session uses the intended task identity.

Note that Critique (`phase=critique`), Review (`phase=review`), and Review-phase Refine (`phase=refine`) already run in fresh isolated subagents by default so they never inherit implementation reasoning even within an active session.

## Bounding Delegated Research and Recovering Older Sessions

When delegating a research-only assignment to another session, state the phase ceiling, write boundary, and stop rule explicitly so the child repeats Research waves only and never escalates into Plan or source edits:

```text
/rpi phase=research posture=focused task=<topic>
Investigate <topic> deeply. Repeat research waves as needed. Return the research
artifact and evidence gaps, then stop. No Plan, source edits, or external delivery.
```

When recovering an older or long-running session, avoid bulk resets and recover each task as it next needs attention:

1. Run `/skills reload` if the loaded skill catalog is stale, and verify the resolved skill name and source before resuming (reloading the catalog does not erase older instructions already in chat history).
2. Name the exact task slug and `.copilot-tracking/` artifact paths, and compare the saved plan, changes log, critique, and latest review decisions against the actual branch state before following a saved `next_action`.
3. Verify the original progression boundary before advancing into Implementation. Use `/compact` only for space when context is still aligned, and move only the verified evidence to a clean session if the conversation keeps drifting.

## Recognizing Context Degradation

Reset or compact context when you notice these symptoms:

* Copilot skips planning or decision checks and jumps directly to editing code.
* Formatting, evidence, or repository conventions from system instructions stop appearing in output.
* Analysis turns shallow, edge cases go unchecked, or answers echo the structure of an earlier unrelated task.

## Common Pitfalls

| Pitfall                                    | What happens                                             | Remedy                                                       |
|--------------------------------------------|----------------------------------------------------------|--------------------------------------------------------------|
| Reusing a completed session for a new task | Copilot may jump straight into edits instead of planning | Run `/clear` or open a new chat before starting the new task |
| Carrying raw logs across phases            | Earlier tool output crowds out current instructions      | Run `/compact` mid-phase or `/clear` at the phase boundary   |
| Mixing unrelated tasks in one conversation | Requirements and conventions bleed across tasks          | Separate tasks by chat and resume from `.copilot-tracking/`  |

## Next Steps

* [Why the RPI Workflow Works](why-rpi): Rationale for phase boundaries and fresh-context review
* [RPI Overview](./): Core phases, optional levers, and entry modes
* [Using RPI Together](using-together): Full Plan-first lifecycle walkthrough and `/rpi phase=full` modes

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
