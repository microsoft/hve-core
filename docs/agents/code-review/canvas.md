# Code Review Canvas

The Code Review canvas (`hve-core-code-review`) shows one review in a panel beside chat: what changed and why, how changed parts connect, which areas each perspective has covered, the findings, and the pull request discussion. You can ask for an explanation, dispute a finding, or draft a comment, and the skill reads each item back so you can verify how it interpreted your input. The canvas shares its layout, theme tokens, and keyboard model with the [RPI Workflow canvas](../../rpi/rpi-workflow-canvas).

The review folder under `.copilot-tracking/reviews/code-reviews/` remains the source of truth. The canvas reads that folder and records your feedback in `feedback.json`. It never edits source files, posts comments, or approves a pull request.

## Before You Start

You need a host that supports canvases and the `hve-core` or `hve-base` plugin, which bundles the canvas extension. The `hve-core` VS Code extension does not carry canvases.

| Host               | What to turn on                                                                                                |
|--------------------|----------------------------------------------------------------------------------------------------------------|
| VS Code desktop    | Turn on `chat.canvases.enabled`, start a new local session with the Copilot harness, and send a first message. |
| GitHub Copilot app | Canvases open in the app's right side panel.                                                                   |
| Copilot CLI        | Turn on experimental features with `--experimental` or `/experimental on`.                                     |

> [!NOTE]
> Canvases are a preview feature, so host updates can change how they open or render.

## Open the Canvas

Run `/code-review` (or `/hve-core:code-review` / `/hve-base:code-review` in VS Code) and name what to review. When the host offers canvases, Code Review opens the panel on the active review. To return to an earlier review, ask `/code-review` to reopen the canvas for it by pointing at its `review-state.json` path.

The canvas is optional. Without it, `/code-review` runs in chat with the same snapshot, evidence, and dispositions.

## Find Your Way Around

* The header names the review target, such as a pull request title, branch comparison, commit, local changes, or selected code. Chips show the provider, base and head commits, review ID, and record revision.
* Needs you counts High and Critical findings you have not marked seen. Select it, or press `n`, to step through them.
* Review and send shows how many queued feedback items wait for the agent.
* Live shows that the canvas follows the review as it updates. Select it to pause focus following while updates still arrive.
* The stage rail shows Capture, Review, and Outcome, reporting Done, In progress, Not started, or Needs attention directly from the review record.
* In Review, the left navigator lists areas and their files, followed by findings and discussion, with a filter box at the top. In Capture and Outcome, it outlines the active stage.
* The right steering panel holds Needs you, Your feedback, and Add input. Narrow windows open both side panels as drawers.

## What Each Stage Shows

### Capture

Displays target kind, provider, base, head, merge base, capture time, and snapshot and review IDs. It also reports changed files, hunks, and lines, active scope (depth, mode, and scheduled reviewers), pull request readiness findings, and evidence limits. Missing pull request details render as missing rather than passing.

### Review

Review walks top to bottom through the coverage board, review flow, reasons for the changes, change map, findings, selected area with files and diffs, and pull request discussion.

#### Coverage Board

The board displays lanes for Needs review, In progress, and Reviewed, each showing one active card. Areas whose required work is blocked, unavailable, skipped, or stale remain in In progress with status labels and a highlighted edge.

The board stays pinned beneath the context bar while scrolling Review and collapses to its title when folded. On panels 560 pixels tall or less, it scrolls with the page. Selecting a lane title lists all areas in that lane. Pressing Escape, clicking outside, or moving focus away closes the overlay. Reviewed indicates every required perspective completed its assigned files rather than signifying human approval.

#### Review Flow

The review flow shows how `/code-review` progresses across stages while prioritizing functional review by default and keeping non-functional vectors opt-in:

| Step       | Who acts                                                                      | What it shows                                                                           |
|------------|-------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------|
| Capture    | `/code-review`                                                                | Files, hunks, and pull request comments captured once, read-only                        |
| Understand | `/code-review`, plus `general-purpose` context tasks when needed              | Changed areas, reasons, and the change map                                              |
| Review     | Functional review by default, plus requested non-functional tasks or guards   | Cards for active reviewers and opt-in non-functional controls                           |
| Check      | `/code-review`, investigation tasks, and `Security Finding Verifier` (opt-in) | Findings kept, set aside, and under verification, plus explicitly requested comparisons |
| Report     | `/code-review`                                                                | Outcome and whether `review.md` is saved                                                |

Reviewers group into Functional (default) (`functional`, `standards`, `readiness`) and Requested non-functional (`security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`). Each card shows status, vector pill, reference file, completed areas, and visible findings, plus the scoped area list when a non-functional vector targets specific areas.

Non-functional vectors stay unloaded unless you request them per area or across all areas:

1. In any selected Area section, use the optional non-functional review buttons (`+ security`, `+ rai`, `+ sssc`, `+ performance`, `+ privacy`, `+ accessibility`) to request specific vectors for that area.
2. Under Optional non-functional reviews in Review flow, switch Request scope between the selected area and All areas and select Add.
3. Select Review and send to deliver queued requests immediately, or let `/code-review` pick them up at the next checkpoint.

Adding a reviewer to a finished review reopens it on the targeted areas until that reviewer completes and `review.md` is saved again. Only opt-in non-functional perspectives can be disabled from the canvas.

#### Why These Changes

Lists the reasons `/code-review` inferred for the change along with their files and findings. Unexplained changes stay visible under Not explained yet. Selecting a reason filters files, findings, and the change map, while All changes resets the filter. Use Explain or Comment on a reason to question the reading.

#### Change Map

Shows changed components and connections on one shared layout so nodes stay anchored when switching views:

| View              | What it shows                               |
|-------------------|---------------------------------------------|
| Changes (default) | Every part and link with each change marked |
| Before            | Parts and links before the change           |
| After             | Parts and links after the change            |

Every mark combines border style, glyph, and text label so status never depends on color alone:

| Mark                                   | Meaning                                       |
|----------------------------------------|-----------------------------------------------|
| Dashed border and `+`                  | A new part                                    |
| Thick border and `Δ`                   | A changed part                                |
| Dotted border, struck through, and `−` | A removed part                                |
| Muted                                  | An unchanged part connected to a changed part |
| `+` or `−` before an arrow label       | A new or removed link                         |
| Dashed arrow                           | A test or document verifying a part           |
| "(unsure)" on an arrow                 | A link without direct captured evidence       |

Hover or focus a part to preview before and after lines, files, reasons, and findings. Press Escape to close, or press Enter or Space to pin the preview. Show as text renders a textual equivalent with evidence links. When no explicit map was recorded, the canvas draws one from review areas and notes that fallback.

#### Findings

Opens with counts by severity and vector (`functional`, `security`, `rai`, `sssc`, `performance`, `privacy`, `accessibility`), items under verification, and area coverage per perspective. Critical and High findings start expanded, Medium and Low start folded, and rejected findings appear under Set aside. Show narrows findings to the selected area, and Vector filters across active vectors.

Each row displays its vector pill beside the ID and claim. Unverified findings read Being checked. New findings arriving while you read queue behind Show N new findings so the list never shifts under your cursor. Selecting Show N new findings clears narrowing filters if they would hide a newly arrived finding.

Expanded cards display severity, vector pill, disposition, consequence, suggested remediation, applied criterion, and evidence chips jumping directly to diff lines or PR metadata. Bookmark and Seen stay private to you and do not alter coverage, dispositions, or outcome.

#### Area, Files, and Diff

Selecting an area displays its summary, per-area opt-in vector controls, before and after behavior, file rows, and on-demand file diffs with vector-tagged findings and PR comments anchored beside referenced lines.

#### Discussion

Pull request discussion remains separate from agent findings and sits folded at the bottom of Review. Each comment carries a vector pill when identified, author, inline or timeline badge, resolution status, and original anchor context, with a Vector filter when comments span multiple vectors.

### Outcome

Displays the recommendation (`approve`, `approve_with_comments`, or `request_changes`) only for completed reviews with readable state. Until completion, it lists blocking work or limitations. Reviewed coverage never substitutes for human sign-off, and the report's human-review checkbox remains yours to check on disk.

## Send Your Input

1. Choose an action on a finding, area, reason, file, or comment: Explain, Investigate, Dispute, Draft a comment, Review next, Comment, or Draft a reply. Add input opens scoped to that subject or to the whole review.
2. Save draft keeps notes private across reconnects. Queue for the agent marks items ready for delivery.
3. Review and send lists queued items and sends them to `/code-review`.
4. `/code-review` reads each item back under The agent understood, showing how it interpreted your input and what changed before moving the item to Read back.

You can revise or cancel unsent feedback before collection:

* Dismiss in Add input discards unsaved text or an open draft.
* Drafts and unsent items in Your feedback support Edit and Dismiss, with Undo shown in a status banner.
* Read-backs support Dismiss to clear Your feedback.
* Items targeting removed or renumbered subjects display `(no longer in this review)` and can be redirected to Whole review or dismissed.

If host message delivery fails, items remain marked Not delivered and `/code-review` collects them at the next checkpoint. Items referencing an older snapshot include an Earlier snapshot label so `/code-review` maps them against current evidence.

## What the Canvas Never Does

The canvas never edits source files, posts comments, submits or approves reviews, resolves threads, or merges pull requests, and it holds no provider credentials. Before any draft is staged or posted, `/code-review` presents exact payloads, re-verifies PR state, and asks for your confirmation.

## Themes, Accessibility, and Keyboard

The Appearance menu offers System, Light, Dark, and More contrast for the lifetime of the running canvas extension. Status indicators pair icons and words with color, change map nodes are named buttons with a textual map alternative, forced colors preserve borders, reduced motion disables animation, and the layout reflows to 320 CSS pixels wide without page-level horizontal scroll (wide change maps scroll inside their own frame).

| Key                              | Action                                                  |
|----------------------------------|---------------------------------------------------------|
| `1` to `3`                       | View Capture, Review, or Outcome                        |
| Arrow keys                       | Move between stages in the rail                         |
| `n`                              | Go to the next item that needs you                      |
| `[` and `]`                      | Previous and next file in the area                      |
| `/`                              | Filter the navigator                                    |
| `b` and `s`                      | Show or hide the navigator and steering panel           |
| `?`                              | Show the shortcut list                                  |
| `Enter` or `Space` on a map part | Pin the part's preview                                  |
| `Escape`                         | Close a menu, drawer, dialog, lane list, or map preview |

Single-key shortcuts pause while typing and can be turned off in the shortcut dialog.

## Troubleshooting

| Problem                                                    | What to do                                                                                            |
|------------------------------------------------------------|-------------------------------------------------------------------------------------------------------|
| The Code Review canvas is not listed                       | Check the host requirements above and install the `hve-core` or `hve-base` plugin.                    |
| The host reports multiple matching canvas providers        | Ask `/code-review` to open the canvas with a host-reported `extensionId` and reuse it when reopening. |
| A notice says the canvas shows the last valid evidence     | The review record could not be read. No outcome appears until `/code-review` repairs the record.      |
| Review and send cannot deliver                             | Leave items queued so `/code-review` collects them at its next checkpoint.                            |
| A comment says it is not mapped                            | It belongs to an earlier revision, and its original anchor stays visible in Discussion.               |
| Appearance reset to System                                 | Re-select your theme after the host restarts the canvas extension.                                    |
| The change map says it was drawn from areas                | Ask `/code-review` to record explicit component relationships for the change map.                     |
| Needs you or the stage rail counts findings the list hides | Select Show N new findings or clear an active area, reason, or vector filter.                         |
| A reviewer has no Add button                               | It is already active or has a pending request waiting in Your feedback.                               |
| An item says it is no longer in this review                | Redirect the item to Whole review or dismiss it.                                                      |
| Outcome disappeared after adding a reviewer                | Adding a reviewer reopens the review until that reviewer completes and re-renders `review.md`.        |

## Related Guides

* [Code Review](./) explains entry points, vectors, depth, and gated publication.
* [Language Skills](language-skills) explains how the standards perspective resolves criteria.
* [Code Review skill reference](../../reference/skills/code-review) lists complete arguments and contracts.
* [RPI Workflow Canvas](../../rpi/rpi-workflow-canvas) covers the sibling canvas for `/rpi` sessions.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
