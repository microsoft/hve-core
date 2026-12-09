---
description: "Segment format, Mermaid conventions, and optional ledger rules for rpi-walkthrough."
---

# RPI Walkthrough Reference

## Segment Structure

Keep each turn scannable (~150–250 words of prose; move extra depth into a follow-up turn if asked) and write like an engineer explaining real code—direct, concrete, no filler or hype:

1. **Heading:** `### Segment N: <Title>`
2. **Optional diagram:** render a compact Mermaid diagram before Segment 1 only when the target has non-trivial flow or component relationships, and later only when showing inbound/outbound connections prose cannot convey cleanly. Avoid hardcoded fill/text colors so light and dark themes render cleanly, and follow each diagram with a one-sentence takeaway.
3. **Explanation:** explain what the segment does, how it connects to surrounding code or artifacts, and why it is designed that way, using inline workspace-relative Markdown links (`[src/net/retry.ts](src/net/retry.ts#L12-L28)`). Describe code instead of pasting large blocks.
4. **Reference table** (at the bottom of the turn, right before calling the question tool):

```markdown
| Reference                                    | What to look at                   |
|----------------------------------------------|-----------------------------------|
| [path/to/file.ext](path/to/file.ext#L10-L24) | What this block does              |
| [path/to/other.ext](path/to/other.ext#L5)    | Where it is called or configured  |
```

5. **Questions:** ask 1–2 concise questions via the host question tool (more depth/why on this segment vs. next segment, plus immediate reconciliation if a change was requested).

## Decisions Ledger (Lazy Creation)

Create `.copilot-tracking/walkthroughs/{{YYYY-MM-DD}}/{{task_slug}}-decisions.md` from [../templates/walkthrough.md](../templates/walkthrough.md) **only** when the user makes a material decision or requests a change—never for navigation, summaries, or ordinary questions.

* Record date, target, plain workspace-relative path + symbol/heading (no line numbers), user decision or change request, rationale, and disposition (`open`, `applied now`, `handed off`, `deferred`, or `declined`).
* Only edit source files when the user explicitly requests immediate reconciliation on a safely scoped change; confirm before any destructive, ambiguous, or externally visible edit.
* In an active `rpi` session, return the ledger path so the orchestrator records `artifact_paths.walkthrough` and `documents.walkthrough`.
