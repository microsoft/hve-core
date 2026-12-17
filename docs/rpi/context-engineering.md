# Context Engineering: Why AI Context Management Matters

You finish a long `/rpi phase=full` run for one feature. Planning, implementation, and review leave durable artifacts on disk. In the same conversation, you ask for a second feature: "Now add input validation to the API endpoint."

The conversation jumps straight to writing code without planning or checking existing validators. The output compiles and tests pass, yet it misses edge cases and contradicts the validation naming convention used everywhere else in the repository.

This failure stems from what occupies the model's active context window.

## LLM Recency Bias and Token Budgets

Large language models process conversations as token sequences with finite attention. Every prompt, file read, tool output, and response competes for focus.

* System prompt instructions typically occupy a few thousand tokens. In a fresh session, they represent a large share of the context window.
* After a long implementation loop, accumulated diffs, logs, and file contents can grow to 50K to 200K tokens.
* Recent tokens receive disproportionate attention weight. When the tail of a conversation is filled with code edits and test runs, the model pattern-matches to "implement and validate" instead of starting in Plan and checking for unknowns.

> [!WARNING]
> Common degradation sequence:
>
> 1. One lifecycle fills the conversation with implementation diffs, file reads, and test logs.
> 2. A new request arrives in the same chat.
> 3. Recency bias skips planning and local convention checks, producing shallow code that misses edge cases.

## Choosing Between `/clear`, `/compact`, and a New Chat

`/rpi` stores canonical state on disk under `.copilot-tracking/`, so you do not need chat history to retain decisions, plans, or progress. Reset or shrink context deliberately:

| Command or action   | Effect                            | Use when                                                            |
|---------------------|-----------------------------------|---------------------------------------------------------------------|
| `/clear`            | Removes all conversation history  | Switching tasks, changing phases, or recovering from drift          |
| `/compact`          | Summarizes history to cut tokens  | Mid-phase when you need continuity without carrying raw tool output |
| New chat            | Opens a separate clean session    | Starting unrelated work or running a phase in fresh isolation       |
| Reference artifacts | Loads only selected files on disk | Resuming an existing RPI task after a reset                         |

You run `/compact` yourself in chat. When stale tool output outweighs useful state, a phase's closing Next Steps section suggests running `/compact` and names the state and artifact paths to keep. Keep in mind that `/compact` summarizes history and can drop subtle details. For cross-session persistence or phase transitions, rely on the durable files in `.copilot-tracking/`.

## Restoring Context From Durable Artifacts

After `/clear` or in a new chat, bring only the needed task evidence back into view:

* Name the artifact path directly so Copilot reads the exact record.
* With `/rpi phase=full` (or `/hve-core:rpi phase=full` and `/hve-base:rpi phase=full` in VS Code), pass the task slug. The skill matches it against `.copilot-tracking/rpi-sessions/` and resumes from the recorded phase and artifact pointers.

| Transition or resumption point | Files to reference                                                                                                                                 |
|--------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| Optional Research -> Plan      | `.copilot-tracking/research/{{YYYY-MM-DD}}/{{task_slug}}-research.md`                                                                              |
| Plan -> Implement              | `.copilot-tracking/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan.md` and `.copilot-tracking/reviews/plans/{{YYYY-MM-DD}}/{{task_slug}}-plan-critique.md` |
| Implement -> Review            | `.copilot-tracking/changes/{{YYYY-MM-DD}}/{{task_slug}}-changes.md` with the plan and critique                                                     |
| Review -> Follow-up            | `.copilot-tracking/reviews/logs/{{YYYY-MM-DD}}/{{task_slug}}-review.md` (and `-refinement.md` when Refine ran)                                     |

Navigate plans by stable `Pxx` and `Pxx-Txx` IDs, headings, and `<!-- rpi:... -->` markers such as `<!-- rpi:phase id=P01 -->` or `<!-- rpi:task id=P01-T01 -->`. When multiple artifact sets exist, cite the exact path so the resumed session uses the intended task identity.

Note that Critique (`phase=critique`), Review (`phase=review`), and Review-phase Refine (`phase=refine`) already run in fresh isolated subagents by default so they never inherit implementation reasoning even within an active session.

## Recognizing Context Degradation

Reset or compact context when you notice these symptoms:

* Copilot skips planning or decision checks and jumps directly to editing code.
* Formatting, evidence, or repository conventions from system instructions stop appearing in output.
* Analysis turns shallow, edge cases go unchecked, or answers echo the structure of an earlier unrelated task.

## Common Pitfalls

| Pitfall                                    | What happens                                     | Remedy                                                       |
|--------------------------------------------|--------------------------------------------------|--------------------------------------------------------------|
| Reusing a completed session for a new task | Recency bias skips planning and local inspection | Run `/clear` or open a new chat before starting the new task |
| Carrying raw logs across phases            | Token budget fills with stale tool output        | Run `/compact` mid-phase or `/clear` at the phase boundary   |
| Mixing unrelated tasks in one conversation | Requirements and conventions bleed across tasks  | Separate tasks by chat and resume from `.copilot-tracking/`  |

## Next Steps

* [Why the RPI Workflow Works](why-rpi): Rationale for phase boundaries and fresh-context review
* [RPI Overview](./): Core phases, optional levers, and entry modes
* [Using RPI Together](using-together): Full Plan-first lifecycle walkthrough and `/rpi phase=full` modes

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
