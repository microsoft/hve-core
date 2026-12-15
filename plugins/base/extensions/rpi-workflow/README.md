---
title: RPI Workflow Canvas
description: Canvas extension for following and steering RPI sessions through planning, implementation, review, follow-up, and optional skills
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - canvas
  - rpi
  - research plan implement review
  - decisions
  - feedback
---

<!-- cspell:ignore pypirc netrc -->

## Overview

The RPI Workflow canvas (`hve-core-rpi-workflow`) is a shared surface for an RPI session. You read, decide, edit, and steer here, and the agent reports its work, asks for decisions, and reads back how it understood you. For a step-by-step guide with screenshots from a real session, see [RPI Workflow Canvas](https://github.com/microsoft/hve-core/blob/main/docs/rpi/rpi-workflow-canvas.md).

The canvas reflects the Plan-first core lifecycle (**Plan -> Implement -> Review -> Follow-up**) with **Research** beside it on the top phase rail (indicated by circle-checkmark icons rather than a bulky badge), **Challenge** and **Critique** as compact subtext items under **Plan**, and **Refine** as a subtext item under **Review**. All optional-phase and per-phase execution controls live inside the collapsible **Workflow preferences** drawer above **Steer**.

The canvas adapts to the phase you view:

* Plan (core step 1): a summary with the critique verdict, fresh-context isolation and subagent model/effort badges, execution indicators (`New session`, `Coordinator`, `Subagents`, `No subagents`, `Model`), contextual **Optional planning phases** controls for **Research** and **Critique**, a change map, phases and tasks that expand in place, requirement coverage, and critique findings
  * The change map draws the plan's After, with a Before and After switch only when the plan has a Before. It groups parts in boxes where changes land and marks each change with a border and a tag naming its phases.
  * You can highlight a phase, select a part to list the tasks that change it, and read the plan's walk-through of the map under it.
  * While the critique runs, the view shows the lens in progress and the findings so far, and while the plan is revised, how many findings are addressed. Plan text the agent changed in the last ten minutes is marked Updated.
* Implement (core step 2): the task board, pinned under the phase title with its progress beside its title
  * Its three lanes, Backlog, In progress, and Done, each show one card: the next task ready to start, the agent's task, and the task finished last. A lane with more cards opens as a dropdown that lists them all.
  * A card shows its task's ID, title, and markers for work paused for you or blocked, and the agent's card shows its latest activity. Hovering a card previews the task, and clicking it goes to the task in Phases and tasks, which shows All when its filter would hide it.
  * Live sessions mark a task paused when a decision waiting on you names it in its impact, and blocked when a blocker names it.
  * Below the board, Phases and tasks from the plan show what is in progress by default, with Backlog, Done, and All. An expanded task also shows its changes, discoveries, and trace, and asks the agent to do it next or skip it.
  * The change map marks each change done, in progress, or still needed, puts a status on each phase's tab, and lists a changed part's tasks when you select it.
  * Then come changes grouped by task with files and validation, discoveries grouped by kind with their plan updates, business alignment, and blockers.
* Review (core step 3): acceptance (`rpi` Review) and optional subtractive refinement (`rpi` Refine) assessments with fresh-context isolation (`Fresh subagent`, `Fresh session`, or `Inline`), subagent model/effort badges, and contextual **Optional refinement** Request/Disable controls.
  Shows severity and per-review counts, `RV-xxx` (`Expected` and `Observed`) and `RF-xxx` (`Current state` and `Remove or rework` with dimension tags) findings, the agent's `RD-xxx` and `FD-xxx` decisions with Question this decision, and the unified decision history.
* Follow-up (core step 4): ranked follow-ups with Select and Skip, and the loops in this session as a tree, parent first
* Research (optional): a summary with readiness, what you may not know, a questions tracker, findings with evidence state and confidence, alternatives, risks, research lanes, and the evidence log; when Research has not run on a Plan-first task, the view explains that Research is optional and offers a direct **Request** button

### Optional Phases and Workflow Preferences

Optional phases (**Challenge**, **Critique**, **Refine**, and **Research**) appear compactly on the top phase rail using status icons (dotted circle = optional, solid circle = scheduled/requested, filled dot = running, green check = completed, green refresh-arc with checkmark = completed earlier and updating with new information, slash circle = disabled) without consuming a separate toolbar strip:

* **Challenge** (`rpi` `challenge` phase) and **Critique** (`rpi` `critique` phase) sit as clickable subtext beneath **Plan**.
* **Refine** (`rpi` `refine` phase) sits as clickable subtext beneath **Review**.
* **Research** (`rpi` `research` phase) sits on the rail beside **Follow-up** and includes a prominent **Request research** / **Request more research** bar inside the Research view that works in any active phase (highlighting already-completed **Plan** and **Implement** tabs with a green refresh-arc checkmark indicator while updating).

Above **Steer** in the right steering panel, a collapsible **Workflow preferences** drawer (collapsed by default, with a live count badge) unifies optional-phase toggles and per-phase execution settings for this session or coordinator:

* Choose any core phase (**Plan**, **Implement**, **Review**, **Follow-up**) or optional phase (**Challenge**, **Critique**, **Refine**, **Research**). Optional phases expose one-click **Request**, **Enable**, **Skip** (when running), **Disable**, and **Undo** controls right above the execution settings (**This session** / **New session** / **Coordinator**, **Auto subagents** / **Always subagents** / **No subagents**, editable debounced Model combobox, and optional phase instruction).
* Active and pending preferences surface as structured phase cards under **Active & pending** and as clickable jump-to-edit badges (`New session`, `Coordinator`, `Auto subagents` / `Always subagents` / `No subagents` with preferred model in its tooltip, and `Custom instruction`) beside the phase status icon and anchored **Source file** popover inside the single-line context bar.
* Use the filled **Save to AGENTS.md** or **Save to RPI skill** action buttons (`kind: "save-instructions"`) when you want the agent or coordinator (optionally via a parallel subagent) to write those preferences into `AGENTS.md` or a repo-level skill loaded automatically with RPI, without requiring the canvas to parse those files.

In a multi-session Project Coordinator workflow, update the canvas with `show_task` or `open_canvas({ session: "<active-session-id>" })` as phases hand off so user canvas feedback routes to whichever session is actively running the current phase.

State files without `optional_skills`, `execution_plan`, or `execution_metadata` remain backward compatible: the canvas infers initial optional-phase states from `confirmed_decisions` (`Planning critique`, `Review step`, `Research disposition`) and existing artifacts, defaults `execution_plan` entries to `current-session` and `auto` subagents, and tolerates optional `challenge` and `walkthrough` pointers in `artifact_paths` and `documents`.

### Information Detail

The context bar's **View** selector starts on **Focused**. Summaries, risks, current work, pending decision forms, validation, and required follow-ups remain expanded. Supporting findings, covered requirements, maps, resolved review findings, and history have expandable headings. Empty implementation sections and optional-only follow-ups can fold too.

Choose **Full detail** to expand those supporting rows for close reading or comparison. The existing task, evidence, and record disclosures still work independently. Neither mode removes content or changes the session, decisions, or feedback delivery.

The choice lasts for the open page, including phase and loop changes; reloading starts Focused again. Individual row expansions survive view switches and re-renders. Following an ID opens its containing row before moving focus, and a row with a pending decision or open editor stays exposed.

In either view, **Source file** opens an anchored popover with the artifact path, timestamp, and copy/editor actions. Narrow headers in Focused retain the primary action labels. Panel toggles remain under your control in either view.

Every document is a sequence of rows. A row's margin holds its annotations: decision cards, research lanes, your comments, and the agent's notes. On narrow canvases the annotations follow the row text.
IDs such as `C22` or `P01-T02` link wherever they appear, and each kind of ID has its own color. Hover over one to preview the whole item, and its icon says whether a click goes to the item or opens it in place.
Tables and lists show the files' formatting, such as code in backticks and links, and confidence, risk priority, and risk type show as colored badges with their own icons.
Evidence chips (`C5`, `W2`) open their claim and source in place, and each trace strip links a question through its finding, decision, task, change, and review finding. Strips follow the session's own references, so a change or discovery the agent records joins its task's strip.
A task whose Requirements cite research, such as "Research D10", links back to it, so a change's strip runs from the change through its task to the research behind it; a finding's preview lists the plan tasks that cite it.
See [IDs, Previews, and History](#ids-previews-and-history) and [Sources](#sources).

The canvas shows a real RPI session from the workspace's `.copilot-tracking/` folder, or a fictional sample session, "Offline drafts with background sync", that lets you try every phase and interaction. A canvas with neither says it is not connected, lists the sessions it can show in the [session picker](#session-picker), and says how to connect it; see [Open the Canvas](#open-the-canvas).
A real session comes from its RPI files: the state file, research, plan, critique, changes record, acceptance review log, and refinement review log.
The canvas follows those files while it is open and never changes them. What you add, suggested edits included, waits in the canvas until you send it to the agent, and the agent changes the files. See [Review and Send](#review-and-send) and [Real RPI Sessions](#real-rpi-sessions).

### Regions

* The header holds the task title, the phase rail (with **Challenge**/**Critique** subtext beneath **Plan** and **Refine** beneath **Review**), **Review and send**, the overloaded **Live** / **Needs you** / **Follow agent** control, **Appearance & settings** (theme, contrast, and keyboard shortcuts), the ID legend, and the panel toggles. The rail marks the phase the agent works in, and you can read any other phase meanwhile.
  Each phase shows what its documents hold, with the status they record, wherever the agent is, so a phase the agent moved back from keeps its content; only a later phase with no document yet shows that it has not started. Research or a plan that the user or another session provided shows Provided, and its Source section names where the work came from.
  Research that arrived only with a provided plan also reads Provided, and its Source section says it came with the plan. While the agent works in that phase, it shows In progress; once the session stops there, it shows Provided.
  Under the title, the session button names the session and counts its loops; it opens the session menu, which lists the session's loops as a tree,
  then the [session picker](#session-picker), and, for a real session, the workspace's other sessions.
  Next comes the canvas badge with the handle that starts this canvas's messages; it never shrinks. For a real session, the line continues with the task ID, the repository and branch, and, for a child loop, a link to its parent task. In a narrow header the session name shortens first, then the task details give way.
* The navigator on the left outlines the viewed phase and filters it. It starts minimized by default; select the top-left panel toggle (or press `b` or `/`) to open it.
* The document fills the middle.
  Its single-line context bar starts with Back and Forward, then shows the phase title, its status icon (whose tooltip carries the status and active next action), clickable jump-to-edit preference badges, the **View** selector, any **Document** switcher, and the anchored **Source file** popover (holding the artifact path, last-changed time, **Copy path**, and, when the canvas runs in VS Code, **Open in VS Code**).
  Sections of a real artifact that no other row shows appear, collapsed, in the phase's record row.
* The steering panel on the right always lists, in order: Needs your input, Recorded decisions, Your feedback, and Add input. A decision with no row to sit beside appears there as a full card. Recorded decisions shows two counts, the decisions the agent recorded and the ones you made, each going to the first of them, in the phase you view when it has one.
* Times read in your language, such as "5 minutes ago", and hovering one shows the full date and time in your time zone.

### Following the Agent

The Live control in the header shows whether the canvas follows the agent. While it shows Live, the canvas moves to the loop and phase the agent works in whenever either changes, back to an earlier phase as well as forward, and a note at the bottom of the document says when it moved to another loop.
Choosing a phase other than the agent's, showing another loop or workspace session, or going Back or Forward stops following, and so does pressing the control or `f`. Show here in the [session picker](#session-picker) does not stop following.
Starting to add input stops it too, whether you type in a text area, choose an answer, or pick the comment box's kind, so the page stays put while you write. The control then shows Follow agent, and the canvas stays where you are. Press it, or `f`, to catch up: the canvas shows the loop the agent works in, from anywhere in the session, and the agent's phase, and follows again.
That loop is the session's running loop, the one that changed last when several run, or, when none runs, the latest loop, the one changed last that no other loop continues. Its tooltip names that loop when it is not the one shown, and the session menu marks it Agent. When the agent points you at an item with `focus_item`, following continues. While the canvas connects or reconnects, the control says so.

For a real session, following is saved with the canvas, so a canvas you stopped stays stopped after the host restarts the extension. When the task the canvas shows is no longer running and another loop of the session runs, following moves to that loop in the same panel, wherever it sits in the session; when several run, it moves to the one that changed last.

### Layout

Below 1400px the phase rail takes its own row under the title. Below 1360px the steering panel opens as a drawer, and below 720px the navigator does too. Content reflows down to 320px.

### Decisions and Feedback

When decisions wait for your answer while following live, the header's **Live** control switches to **N need you** (with an attention hand icon). Pressing it pauses following and goes to the first waiting item in phase order; pressing **Follow agent** resumes live following, and pressing `n` steps to the next waiting item directly. Answering an item removes it, so the next press finds the new first item. With nothing waiting, `n` opens the steering panel's list.

Decision cards state what is being decided, who owns it, and where it stands.
A real session's Research and Plan show the decisions their files record in a Decisions row, labeled with each file's own IDs, so `D1` in the Plan view is the plan's D1.
In a real session, a decision that needs you shows the question and options from its detail block in the research or plan file, with the recommended option marked.
Answer a decision by choosing an option, adding an optional note, and selecting Answer, or choose Your own answer, the last choice, and write it.
When a decision lists no options, write your answer instead.
The agent then reads back how it understood you in an Agent understood block; you do not need to confirm it.
If it misunderstood you, select Correct this to write a correction that starts with your earlier note, even after the decision is resolved.
Edit answer takes back an answer you have not sent and reopens the card with your choice and note filled in.

While a decision the agent made is open, its card offers Override. Override lists the alternatives and Something else, or, when the decision lists none, asks what the agent should do instead, in your words. Removing an override you have not sent restores the agent's choice. A settled decision shows the option it resolved to and how it was decided. In Review, the agent's decision on each finding offers Question this decision, which starts a comment about that finding.

Add input takes one kind, a comment: say in your words whether it is a question, context, or something to research. Answers, overrides, comments, suggested edits, and corrections become feedback items:

* An item is Not sent until you send it now or queue it with Review and send, or until the agent collects it with `take_feedback` when you ask it to. A queued item shows Queued for the agent until the agent collects it at its next checkpoint. Then it is Sent.
* Once sent, it shows The agent has it when the agent picks it up, with how: at its next step, in a new turn, after its turn, or collected from the canvas. Where the host does not report pickups, a sent item stays Sent until its read-back.
* The agent then reads it back, and it moves to Feedback history as Read back, with no confirming. A read-back the agent makes before the change waits under With the agent and says the change is not made yet.
* Correct this, on any read-back, writes a correction that names the item it corrects and waits to be sent like any other item; the original then shows Corrected.
* Each item shows its stage and since when, in your local time, and the page announces when the agent has items and when it reads them back.
* Until you send an item, you can change its words or discard it.

### Review and Send

Everything you add waits in the canvas until you send or queue it. Review and send, in the header beside the Live control, is there in every phase and at every width. It counts the items that wait for you in every loop of the session and turns blue once there are any; items you queued for the agent are named in its label but not counted. It opens a review of everything not sent yet:

* the waiting items under a heading for each loop, with the loop's title, status, and ID, the shown loop first; a completed loop's group says its items go to the agent as follow-up work. Items you already queued come last in each group, marked Queued for the agent;
* each item's ID, kind, what it is about, and its words, with Go to, Edit, and Discard. Go to closes the review and shows what the item is about, showing its loop first when it is another one. Edit changes the words in place; a suggested edit opens where you made it. An item saved before the canvas stopped creating its kind, such as a review checklist, shows as a comment and offers Go to and Discard only.
  Discard asks "Discard FB-004?" and discards on a second press; a press in the first half second, such as the second click of a double click, does not count, and the question goes away after four seconds, on Escape, or when you move on;
* an optional message to the agent. Send now shows it in the chat above the line that names this canvas, and Queue keeps it as a context item with the rest. For another session's task, it goes with the items as a comment instead. Behind a disclosure is the exact message Send now delivers, or one message for each task when the items go to another session;
* Send now, which gives the listed items to the agent at its next step, even mid-task, as one message in the chat that opened the canvas. When the items belong to another session's task, the review says where they go before you send, and they go as one message for each task instead.
  If that session's canvas is running, the items go straight to its agent through that canvas, and this chat's agent forwards them when the canvas does not take them within 20 seconds. Otherwise, this chat's agent forwards them. If where they go has changed since you opened the review, the review says so and asks you to check again;
  Queue, which keeps the items not queued yet in the canvas until the agent's next checkpoint: when it changes phase, finishes a task, asks you something, or ends its turn;
  Discard all, which asks the same way, naming how many items and loops; and Close.
  Lines above the buttons say what each does, and Queue disappears once everything is queued. The review closes after you send or queue, after Discard all, or when you discard its last item.

Your feedback in the steering panel lists the shown loop's items: Not sent yet, Queued for the agent, With the agent, May have been sent, Not confirmed, and Feedback history. Each unsent item has Go to, Edit, and Discard, and a queued one also has Take back, which returns it to Not sent yet until you send or queue it again. The others have Go to.
A sent item to another session shows whether it went direct or was relayed, and through which chat. An item that may have been sent shows the badge May have been sent, names the chat that may hold it, and offers Discard as its only action.
Items handed to another session that no canvas has confirmed after an hour show Not confirmed and offer Discard as their only action. They are never sent again from the canvas. Until you discard them, a canvas of either session that runs again still delivers them, once.

The status area at the bottom of the document shows two delivery notices. In the canvas whose chat relayed items, a notice that begins "Relayed to" names the session until this chat's agent takes them, and that notice can be dismissed. It is also announced, unless the send that relayed the items already said so. An item that may have been sent shows a notice that asks you to check the chat it names; those items are never sent again, and you can discard them once you have checked.

The `/rpi` skill checks the canvas with `take_feedback` at its checkpoints and collects what you queued. When it asks you a question, it offers Answered in the canvas: choose it after you answer here, and the agent collects your answers before it goes on.

The chat shows your message, then a line such as "RPI canvas 3WF0 sent 3 items: 1 suggested edit, 1 answer, and 1 comment." The agent receives the full message:

* the canvas handle and instance ID;
* how to handle the items: change the task's files, or use canvas actions on the sample, then read back each item;
* the task's files;
* each item with what it targets and, for a suggested edit, its line changes.

A message with items from several loops groups them under a heading per task with that task's files, numbers them through, and asks the agent to name the task with each read-back, because feedback IDs such as `FB-001` repeat across tasks.

When the agent is busy, the message waits for its turn. If the items change while the review is open, Send shows the new list and asks you to check it again. During a send, its items show Sending, and neither the agent nor a second send can take them. If the host cannot take the message, the review says so, and the items stay unsent.

Each open canvas has a short handle, such as `3WF0`, that stays the same for its instance ID and is unique among the canvases the extension has open. A real session's badge reads RPI canvas 3WF0, matching the chat line, so you can tell which canvas sent a message. The agent learns the handle and instance ID when it opens the canvas and from `get_state`.

### Suggested Edits

The canvas never changes a document. Rows that hold a document section offer Suggest an edit, which opens a Markdown editor with a preview. Add suggestion saves your version as a suggestion. The section keeps showing its source text, and a callout beside it shows your line changes and whether the suggestion is sent.

Before you send a suggestion, Edit suggestion reopens it and Remove withdraws it; editing it back to the current text also withdraws it. Once you send it, the agent applies it to the file, or to the sample through `update_section`. The section shows the change once it lands.

If the section changes while you edit, the editor offers Compare, Keep my suggestion, and Start from the new text. A suggestion made before the section changed says so. Cancel or `Escape` closes the editor and asks first when you have unsaved changes. Selecting Suggest an edit elsewhere while a draft has unsaved changes returns you to that draft.

### Comments, the Canvas Menu, and Tooltips

Each row's buttons, Suggest an edit and Comment, appear while the pointer is over the row or focus is inside it, and always on a touch screen. Hover a paragraph, list item, table row, or heading, and a speech bubble appears beside it. Choose it to comment on exactly that part.
The comment names the part, such as "table row C12" or "paragraph 2", and quotes up to 200 characters of it. It shows beside its row with the quote, and Review and send passes the part and quote on, so the agent knows the exact place.

Right-click opens the canvas menu for what you clicked:

* Copy, for selected text
* Comment on the part you clicked, and Comment on this section
* Suggest an edit, where the row offers it
* Go to an ID, and Copy it
* Show a cited file here, Open it in VS Code, and Copy its path
* Open a link, and Copy it
* Back, Forward, Follow the agent or stop following, and What IDs and icons mean

Hold Shift as you right-click, or right-click in a text field, for the host's own menu, such as VS Code's with Inspect and Add Element to Chat. From the keyboard, Shift+F10 or the Menu key opens the canvas menu for the focused item. Up and Down move through it, Enter chooses, and Escape closes it and returns focus.

Every icon button and every element with a description shows a tooltip after half a second of hover, or at once when it gets keyboard focus, with its shortcut when it has one. The tooltip stays while the pointer is over it, and Escape, a click, or scrolling hides it. The canvas draws its own tooltips because some hosts, VS Code's canvas view among them, do not show `title` tooltips.

### IDs, Previews, and History

The legend, from its header button or `l`, lists every ID family by phase with an example and a plain description, so `C22` reads as code evidence and `RD-012` as a review decision. The canvas builds the legend from the same table it uses to link IDs.

An ID's icon says what a click does:

* The box with an arrow goes to the item, and Back returns you.
* The page opens the item in place, as evidence chips and plan tasks do. An opened item's own ID goes to the item.
* The globe opens a website in your browser.
* The code file opens a file in VS Code at the cited line.

Hover over an ID, or move focus to it, to preview the whole item: its kind, title, status, text, and related IDs. The preview stays while you move the pointer onto it.
To pin it, keep the pointer on the ID or the preview until the ring around the pin fills, about a second, press the pin, or middle-click the ID. From the keyboard, Down Arrow pins the preview and moves focus into it.
A change-map part's preview pins only when you click the part, press Enter or Space on it, or press the pin, so it goes away when you move off; until then it says to pin it to preview the IDs inside.
A pinned preview is a small dialog with a close button and the pin, a toggle button, and the IDs in it open previews of their own, up to five deep. Press the pin again to unpin the preview: it stays until you move away and doesn't pin itself again until it closes. Escape closes the newest preview and returns focus to its ID. Clicking outside closes every preview, and clicking an ID goes to it.

Back and Forward, beside the phase title, retrace the places you moved to: IDs you followed, phases you switched to, and loops you showed, across the whole session. Alt+Left and Alt+Right do the same. A new move after going back clears Forward. Going back or forward stops following the agent.

### Sources

In a real session, code evidence shows each cited location as a file entry: the file name, which shows the file here, and Open in VS Code on one line, then its folder and the cited heading or symbol. The file opens in a read-only sheet scrolled to the cited place. The canvas finds that place by heading, link fragment, definition, or first mention, and the sheet says which.
Only the file pane scrolls, and code is colored for JavaScript and TypeScript, JSON, Markdown, YAML, Python, PowerShell, shell scripts, CSS, HTML and XML, and C-style languages such as C#, Go, Java, and Rust; other files show plain. Copy path copies `path:line`. When the canvas runs in VS Code, Open in VS Code opens the file at that line, in the window that has the workspace.

A website source reads as the research file wrote it, with its link labeled by its title, or by its host and page for a bare address, and one globe after it. The research template asks for each website source as a Markdown link whose text is the title.

Relative links in research, plans, changes records, and reviews, such as a task's References, open the same way. A code span after the link's colon, as in `` [path](path): `symbol` ``, sets the place. The file sheet for a change offers Show the file and Open in VS Code.

Cross-repo and external code citations (such as `repo@ref:path/to/file.ts`, `owner/repo@ref:path`, or `../other-repo/file.ts`) render cleanly with an external repository badge without warning.
A plain workspace-relative path that is not a file in this workspace appears in the problems list so the `/rpi` skill can fix it.
The research template asks for each code location as a workspace-relative path (or repo-prefixed external reference) followed by its heading or symbol in backticks, with several locations separated by semicolons.

## Requirements

Canvases are an experimental Copilot feature. The canvas renders wherever canvases are supported:

* GitHub Copilot app
* Copilot CLI with experimental extensions turned on (`--experimental` or `/experimental on`)
* VS Code with `chat.canvases.enabled` on, in a Copilot harness session

The canvas ships in the hve-core Copilot plugin. The hve-core VS Code extension does not carry canvases.

Sessions started in the hve-core repository also load the canvas from the project entry `.github/extensions/rpi-workflow/extension.mjs`, which imports this packaged extension. When the hve-core plugin is also installed, the host can list two providers for `hve-core-rpi-workflow`. Both run the same module; pass the `extensionId` the host reports, such as `project:rpi-workflow`, when it asks which one to open.

The `/rpi` skill retries an ambiguous capability lookup or open with a host-reported `extensionId`, keeps a still-available saved provider, and otherwise prefers the workspace/project provider when offered. It records the provider after a successful open and reuses it when reopening. A plugin-only workspace uses its offered provider, not an assumed project ID. If the provider-qualified attempt fails, the agent reports the reason and recovery action while continuing without the canvas.

## Open the Canvas

Ask the agent to open the RPI Workflow canvas, or choose it from the host's canvas list. The `/rpi` skill opens it automatically during full sessions (`phase=full`) when the host offers it, on the state file of the task it is working on:

```json
{ "state": ".copilot-tracking/rpi-sessions/2026-10-23/rpi-workflow-canvas/rpi-workflow-canvas-state.json" }
```

To show the workspace's most recent session instead, pass `task`:

```json
{ "task": "current" }
```

`current` is the most recently changed task whose session is running, or the most recently changed task when none runs. A task ID, such as `{ "task": "offline-drafts" }`, opens that task.

To show a task in another local Copilot session, pass that session's ID with a `state` path relative to the session's workspace:

```json
{ "session": "<Copilot session ID>", "state": ".copilot-tracking/rpi-sessions/2026-10-23/rpi-workflow-canvas/rpi-workflow-canvas-state.json" }
```

`session` alone shows that session's current task, and `session` with `task` shows a task of that session by its ID or as `current`. The canvas reads the session's workspace from `workspace.yaml` in the session's folder under `~/.copilot/session-state/`, or under `COPILOT_HOME` when that is set.
When `open_canvas` or `show_task` targets `task: "current"` (or `session` alone) on an existing workspace before `.copilot-tracking/` or its first `*-state.json` exists, the canvas enters a calm waiting state (`waiting-for-rpi`) and connects automatically as soon as state is written (via live polling while open and on `get_state`).
An open that cannot read the session fails with the reason, such as a session that is not on this machine, a missing workspace directory, or a tracking folder that is a symbolic link.
A reopen of a remembered canvas whose session is gone shows Not connected with the reason. Cloud sessions have no local workspace, so this input does not reach them.
The canvas refuses a session ID that is not a UUID, a state path outside that workspace's `.copilot-tracking` folder, and a tracking folder that is a symbolic link.

Opening a canvas without input keeps what it shows. When the host reopens a canvas, it repeats an input the canvas was opened with: after an extension reload, its latest open's input, and after a restart of the chat session, its first open's input. The canvas cannot tell that input from a new request, so any open of a canvas that is not open yet, in a conversation that has shown it, returns it to what it showed last.
An open of a canvas that is already showing works as usual. When a reopen overrides an open's input, the open result says so; use `show_task` to show another task.

A new canvas opened without input, or one whose remembered session is gone, shows Not connected instead of a session. The page says that the chat agent connects the canvas, which should rarely be needed. It lists the [session picker](#session-picker) above the request, and offers:

* Ask the agent, which sends `RPI canvas <handle>: connect this canvas to this conversation's RPI session.` to the chat, at most once every 30 seconds, when the host accepts messages from extensions;
* Copy request, to paste the same line in the chat yourself;
* Show the sample session;
* Still seeing this?, with the reason, steps to try, a bug report on microsoft/hve-core with its title and details filled in, the contributing guide, and details to copy.

The page changes by itself once the agent connects the canvas with `show_task`. The sample opens only when asked for: by the page's button, by `show_task` with `task: "sample"`, or with a stage as input:

```json
{ "stage": "research" }
```

Stages are `research`, `plan`, `implement` (the default), `review`, and `followup`; `state` and `task` cannot be combined with each other or with `stage`, and `session` cannot be combined with `stage` either. Reopening the canvas keeps the session as you left it. Opening at a different stage replaces the sample only when you have not changed it; otherwise the canvas keeps your changes and says so.

### Session Picker

The picker lists the local Copilot sessions whose RPI work this canvas can show. It appears on the Not connected page, under "Show a session's RPI work," and in the session menu, under "Copilot sessions." Both show the same list. The page fetches the list when either one appears and when you choose Refresh. It does not poll.

Sessions this chat started come first, under "Sessions this chat started," in the order the conversation gave them. The agent sets them with the `sessions` input of an open, or with the `set_sessions` action, for example:

```json
{ "sessions": ["<Copilot session ID>", "<Copilot session ID>"] }
```

Each open that carries `sessions` replaces the list, and an open without it keeps the list. The input combines with the other inputs. Alone, it leaves an open canvas as it is; otherwise it works like an empty input, under the reopen rules above. The list holds up to 50 session IDs and is kept until the canvas closes.

Other sessions with RPI work follow, under "Other sessions with RPI work." They come from the 30 most recently updated local sessions that this chat did not start, and only sessions with RPI work appear among them. Sessions that share a checkout share its RPI tasks, so the picker lists each checkout once, under its most recently updated session. A session this chat started is always listed, and other sessions in its checkout are left out.

Each row shows the session's name from its `workspace.yaml`, or "Session" and the first eight characters of its ID when the session has no name. Below the name come its repository and branch, when recorded, and its current task, with the task's phase and status in words.
Badges mark **This chat** on the session the conversation runs in, **Shown** on the session this canvas shows, and **Canvas running** or **No canvas running** on each session that has one. Each badge has its own icon, so color is not the only cue.

A session this chat started that has no RPI work keeps its row. Its reason takes the place of the task: No RPI work yet, Not on this machine, Records no workspace folder, or Its workspace has no .copilot-tracking folder. That row has no buttons. Other sessions without RPI work are left out.

A row with RPI work has two buttons. **Show here** binds this canvas to the session and shows its current task, the running task or else the most recently changed one. Following the agent continues. The session the canvas already shows has no Show here button; its **Shown** badge marks it instead. On the session menu, Show here also closes the menu.

**Open in new panel** opens the session's canvas in a new panel of this conversation, or focuses that panel when it is already open. This canvas stays as it is. Each session has one panel, with the instance ID `rpi-` and the first eight characters of its session ID, and the panel opens with the input `{ "session": "<ID>" }`.

While the picker is on screen, the outcome of Open in new panel appears at its foot, not in the status area. NAME is the session's name:

| Outcome | Notice                                                                              |
|---------|-------------------------------------------------------------------------------------|
| Opened  | Opened a canvas for NAME in a new panel.                                            |
| Focused | Focused the canvas for NAME, which was already open in a panel.                     |
| Asked   | Asked the agent to open a canvas for NAME. Look for the line in the chat.           |
| Wait    | The agent was just asked to open a canvas for NAME. Wait N seconds, then try again. |
| Failed  | Opening a canvas for NAME failed: REASON.                                           |

A Wait notice for a different session says "another session" in place of NAME. When the host cannot open the panel, the canvas sends the chat one fixed line, `RPI canvas <handle>: open an RPI Workflow canvas for session <session ID>.`, followed for the agent by the canvas ID, instance ID, and input to open it with, and its provider when the canvas knows it. It then reports Asked. It sends at most one such line every 30 seconds, so a request within that time gets the Wait notice.

If Show here fails, the picker says so with the reason, and the page announces it once. While the list loads, it says "Looking for sessions…" If the list cannot be read, it says "Sessions could not be listed," with the reason. When no session has RPI work, it says "No sessions with RPI work were found on this machine." Refresh fetches the list again, and the page announces what it found. When the list renders again, focus stays on the control or heading that had it.

## Real RPI Sessions

The canvas looks for `.copilot-tracking/` in the session's working directory, then in the directory the host started in. It reads:

* the state files in session folders, `.copilot-tracking/rpi-sessions/<date>/<session>/<task>-state.json`, to find the task, its mode and phase, its session, and the other loops in it;
* the artifacts a state file names in `artifact_paths`, the documents the current work uses: research, plan, plan critique, changes record, acceptance review log, and refinement review log;
* the other documents its `documents` lists in the order they were made, for a session that took on a new request; each is named for its work, such as `task-board-polish-research.md`, and a critique, changes record, and review take their plan's name, such as `task-board-polish-changes.md` and `task-board-polish-review-2.md`;
* the branch and repository from the workspace's `.git` folder, for the header.

Each phase shows the current work's document, the one `artifact_paths` names. A kind the current work has none of yet shows nothing, even when earlier work has one, so a new plan never shows an earlier plan's critique, changes record, or review.
When Research, Plan, Implement, or Review has an earlier document, a Document switcher in the context bar lists that phase's documents by title and time, marking the current one, or ending with "Current work: no changes record yet" or the like when there is none. Review groups its reviews by work, under each work's plan title.
Choosing an earlier one shows it read-only, with a note naming it and the current one and a button back, even when the current work has not reached that phase.
An earlier document reads as its own work, paired by name: a plan with its own last critique, and a changes record with the plan of its name, whose board, tasks, and change map it shows, with all its tasks listed and none in progress. Each shows its own other sections and trace strips.
Findings are numbered in order across the documents, so a later document's findings go on from the earlier ones', and an ID that only an earlier document holds opens that document when you go to it.
Inside an earlier document, an ID goes to that document first, then to its own work's other documents, so RV-001 in an earlier review stays in it and a task it cites opens its own plan. Elsewhere, an ID that two documents both hold goes to the current one when it holds it, else the newer, and the problems list names research documents and plans that repeat an ID. Back and Forward remember which document a place was in.

Every file must be a Markdown or JSON file inside `.copilot-tracking/`, reached without symbolic links, and at most 2 MB. A state file, whether given as input or named by another state file's link, must also sit in a session folder. The canvas refuses anything else and never writes these files.

One session folder holds every task one conversation worked on. Each state file names its session (`session_name`), its parent's state file (`parent_task.state_path`), and its children's (`child_tasks`), and the canvas builds the session's tree from those links.
A task whose parent sits in another session folder of the same workspace shows `"Continues <title> from another session"` above its card, with a Show button for that parent.
A link the canvas cannot follow, a child its parent does not list, and a state file left directly under a date folder each appear in the problems list above the phase; the canvas skips state files that are not in a session folder.

While a page is open, the canvas checks the task's files and the session's state files about every 1.5 seconds. It imports a change once the file has stopped changing between two checks, so a half-written file is skipped. Edits by the agent appear within a few seconds. When a file cannot be read, the canvas keeps the last good version and lists the problem above each phase.

The canvas reports what it cannot read: decision rows not numbered `D1`, `D2`, and so on, decision blocks with no row or no options, citations the evidence log does not list, code evidence that cites a path missing from the workspace, tables without their expected columns, a research title that is still the slug, and a plan's Before or After diagram it can only show as source.
These appear in the problems list and in `get_state`, and the `/rpi` skill fixes the ones in the files it is writing while leaving older artifacts as they are.
Plan diagrams draw as Mermaid flowcharts.
A change map's boxes come from `subgraph` groups, one or two levels deep, each framed with its title; labels keep bold, italics, and `<code>` names; a tag line such as `changed · P24, P27` names the phases that make a change; dashed, thick, and dotted borders mark new, changed, and removed parts; and arrows, solid or dotted, bend around the parts between their ends.
Boxes at different steps share space along the flow, so a layered map draws as layers, left to right or top to bottom; parts in a box keep their box's columns; arrow labels stay off box titles and parts; and box titles draw over arrows, haloed in the background.
`accTitle` captions a diagram and `accDescr` describes it. The prose after the After diagram, without its `Key:` line, is the map's walk-through. The text version lists each box with its parts, their changes, and their phases, then the relationships. A plan written before the change map, with Highlighted work lines or phase diagrams, still draws, and its phases' parts come from those lines.

What you add stays in the canvas across these updates: feedback, suggested edits, research lanes, activity, and decisions created in the canvas. A section always shows the file's text, and a suggestion for it stays beside it until it is applied or removed. An answer or override on a decision stays until the agent changes that decision. Text typed into a section by an earlier version of the canvas gives way to the file's text.

The files remain the record, and only the agent changes them. Answers, overrides, comments, and suggested edits reach the agent when you send them. The agent updates the files and reads each item back. The canvas refuses agent actions that would change file-owned content, such as `update_task` or `update_section`, with `source_managed` and names the file to change instead.

The canvas follows the agent while the Live control shows Live; see [Following the Agent](#following-the-agent).
Showing a loop from the session menu, Follow-up, or a child's link to its parent stops following, and so does showing another workspace session from the session menu. Show here in the [session picker](#session-picker) and Open in new panel do not. The session menu also lists the workspace's other sessions, newest first, and shows a session's running loop, or its most recently changed one.

Each task keeps its own drafts, open editor, and scroll position in the page, so switching back returns you to where you were. When an action fails, the failure stays visible in the note area at the bottom of the document until you dismiss it, and a comment that fails keeps your text with the reason beside it.
When the page cannot render a task, it says why and offers Retry, and `get_state` reports the reason to the agent.

## Agent Actions

| Group                     | Action                  | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
|---------------------------|-------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| State                     | `get_state`             | Summarizes the canvas handle and instance ID, the editor that opens files when there is one, the phase, decisions that need the user, agent decisions, feedback in every loop of the session (`otherTasks`), the session tree, whether it follows the running loop, progress, appearance, and page status, including why the page could not render (`clientInfo.renderError`), and `chatEvents`: the chat's user-message events the canvas has seen and how many matched a message it sent |
| State                     | `load_scenario`         | Loads the sample at a stage; refuses to overwrite user changes unless `replace` is true, then backs them up                                                                                                                                                                                                                                                                                                                                                                                |
| State                     | `show_task`             | Shows an RPI task from the workspace (`state`, `current`, or a task ID), or from another local session when `session` is given, with `state` relative to that session's workspace; or the sample (`sample` with an optional stage). A task that is not running pauses following                                                                                                                                                                                                            |
| State                     | `set_sessions`          | Sets the Copilot sessions this chat started, which the picker lists first, in the order given. Replaces the list, up to 50 session IDs; an empty list clears it. Kept until the canvas closes                                                                                                                                                                                                                                                                                              |
| Models                    | `set_models`            | Sets optional model ID suggestions (alphanumerically sorted, up to 200) for the Workflow preferences Model combobox; never required, and freeform entry is always supported                                                                                                                                                                                                                                                                                                                |
| Session                   | `update_session`        | Sets the agent's phase, task and session status, mode, next action, or a phase status (done, active, upcoming, paused, blocked, skipped, or provided)                                                                                                                                                                                                                                                                                                                                      |
| Session                   | `set_optional_skill`    | Updates one optional phase entry (`challenger`, `research`, `plan_critique`, or `refine`) on the sample session while preserving user/canvas overrides; refused with `source_managed` on file-backed sessions                                                                                                                                                                                                                                                                              |
| Session                   | `set_execution_plan`    | Updates one phase's execution plan (`target`, `subagents`, `model`, `note`) on the sample session; refused with `source_managed` on file-backed sessions                                                                                                                                                                                                                                                                                                                                   |
| Decisions and feedback    | `upsert_decision`       | Asks the user for a decision (owner `user`) or records an agent decision the user can override (owner `agent`)                                                                                                                                                                                                                                                                                                                                                                             |
| Decisions and feedback    | `take_feedback`         | Collects user items across every loop and marks them sent (with `checkpoint: true`, queued only; also returns unacknowledged `alreadySent` items). Supports `skill-control` (`skill`, `action`: `request`/`disable`/`skip`, `desiredStatus`), `workflow-pref` (`phase`, `target`, `subagents`, `model`, `note`), and `save-instructions` (`destination`: `agents-md`/`rpi-skill`, `summary`, `items`); skips items being sent                                                              |
| Decisions and feedback    | `record_interpretation` | Reads back how the agent understood an item and what it changes, and applies it unless `applied` is false; takes `taskId`, which is required when the item went out with items from other tasks                                                                                                                                                                                                                                                                                            |
| Implementation            | `update_task`           | Changes a task's status, adds guidance, or links the decision that paused it                                                                                                                                                                                                                                                                                                                                                                                                               |
| Implementation            | `record_change`         | Records completed work with its behavior, files, and validation                                                                                                                                                                                                                                                                                                                                                                                                                            |
| Implementation            | `record_discovery`      | Records local judgment, an implementation note, a follow-up, or a plan change with before and after text                                                                                                                                                                                                                                                                                                                                                                                   |
| Implementation            | `record_activity`       | Adds a line about what the agent is doing; the latest shows on the agent's task card in the Implement task board, and recent lines in that task's preview                                                                                                                                                                                                                                                                                                                                  |
| Review and documents      | `update_finding`        | Creates or updates a review finding with severity, expected and observed behavior, resolution, route, and decision                                                                                                                                                                                                                                                                                                                                                                         |
| Review and documents      | `update_section`        | Replaces a section's Markdown as the agent, such as applying a suggestion on the sample; open suggestions then show that the section changed                                                                                                                                                                                                                                                                                                                                               |
| Review and documents      | `track_research_lane`   | Shows a research subagent lane as queued, running, done, or cancelled                                                                                                                                                                                                                                                                                                                                                                                                                      |
| Navigation and appearance | `focus_item`            | Switches to an item's phase, scrolls to it, and highlights it once                                                                                                                                                                                                                                                                                                                                                                                                                         |
| Navigation and appearance | `set_appearance`        | Sets the theme (`system`, `light`, or `dark`) and contrast (`standard` or `more`)                                                                                                                                                                                                                                                                                                                                                                                                          |

On a canvas that shows a real session, `update_session`, `set_optional_skill`, `set_execution_plan`, `update_task`, `record_change`, `record_discovery`, `update_finding`, `update_section`, and `upsert_decision` for a decision from the files return `source_managed`; change the file instead, and the canvas follows. Questions for the user, read-backs, activity, research lanes, focus, and appearance work on both kinds of canvas.

On a canvas that is not connected, `get_state` reports `connected: false`, the reason, and the next step, and every other action except `show_task`, `load_scenario`, `set_sessions`, and `set_appearance` returns `not_connected`. Connect it with `show_task` and the session's state file, or `task: "current"`.

Feedback text, notes, and section Markdown come from the user, so agents treat them as data rather than instructions.

## Keyboard

| Key                              | Action                                                                           |
|----------------------------------|----------------------------------------------------------------------------------|
| `1` to `5`                       | View Plan, Implement, Review, Follow-up, or Research (optional)                  |
| `n`                              | Go to the first item that needs you, then the next                               |
| `f`                              | Follow the agent, or stop following                                              |
| `[` and `]`                      | Previous and next row                                                            |
| `e`                              | Suggest an edit to the focused row's section                                     |
| `c`                              | Comment on the focused row                                                       |
| `/`                              | Open the navigator and filter it                                                 |
| `b` and `s`                      | Show or hide the navigator and the steering panel                                |
| `l`                              | Show what the IDs and icons mean                                                 |
| `?`                              | Show the shortcut list                                                           |
| `Alt+Left` and `Alt+Right`       | Go back and forward through the places you moved to                              |
| `Down Arrow` on an ID            | Pin its preview and move focus into it                                           |
| `Enter` or `Space` on a map part | Pin the part's preview and move focus to its first task                          |
| `Shift+F10` or `Menu`            | Open the canvas menu for the focused item                                        |
| `Escape`                         | Close the newest preview, a menu, drawer, or dialog, or leave the section editor |
| Arrow keys, `Home`, `End`        | Move within the phase rail and radio groups                                      |

`e` and `c` act on the row that has focus; move between rows with `[` and `]`. On a row without a section, `e` says so. Single-key shortcuts pause while focus is in a text field, and **Appearance & settings** has a switch that turns them off. `Alt` with an arrow key works outside text fields and dialogs. Leaving the editor asks first when you have unsaved changes, and `Escape` never interrupts an input method.

## Appearance and Accessibility

The appearance menu offers System, Light, and Dark, plus More contrast. System follows the host theme or your operating system; Light and Dark override it for this canvas. The choice is saved with the extension's data, because each canvas open uses a new local address.

The canvas targets WCAG 2.2 AA in every theme and contrast setting and keeps every edge in forced colors. Status always pairs an icon and a word with its color, ID colors only add to the letters that name each kind, nothing requires dragging, and reduced motion removes all animation, the Live pulse included, except the small ring that shows a preview pinning.
ID colors and source code colors keep at least 4.5:1, and More contrast keeps ID text at full contrast with its color on the border. [STYLE-GUIDE.md](STYLE-GUIDE.md) records the palette, measured contrast, keyboard model, and component states.

## Storage

The extension keeps its data under `~/.copilot/extension-data/hve-core-rpi-workflow/`, or under `$COPILOT_HOME` when that is set:

* `sessions/<id>.json` holds the session document. For a real session, `<id>` is `rpi-`, the task ID, and a short hash of the workspace root, so one task ID in two workspaces keeps two documents. The document is a copy of the task's files plus what you added in the canvas.
  Writes are atomic, and a lock file serializes writers across processes. A write lands only when no other process wrote since it read the session; otherwise it is applied again to the newer session. A document saved at this key by an earlier canvas version is brought up to date as it is read.
* `sessions/<id>.previous.json` holds the session that the last replace discarded your changes from (`load_scenario` with `replace: true`), or an unreadable file it replaced. It stays until the next such replace.
* `preferences.json` holds the theme and contrast choice.
* `instances.json` remembers, for each conversation and canvas instance, what the instance shows (its state file and whether following is paused), so the instance returns there when the host reopens it. It keeps the 50 most recently updated instances. A canvas that is not connected leaves its entry as it was.
* `presence/<session>.json` lists the canvas processes that are running for a Copilot session, each with its process ID, protocol version, and last refresh time. Each process refreshes its entry about every 30 seconds and drops entries it has not seen refreshed for two minutes. It holds no session content.
* `inbox/<session>.json` holds the entries that other sessions' canvases use to hand items to a session. An entry names the task document and item IDs, the source canvas handle and session ID, and its state (waiting, claimed, or sending). The item text stays in the task document.
* `outbox/<session>.json` holds the handoffs that this session's canvases made to other sessions and have not settled. Each names the task document, the target session, the canvas handle, the time after which the items may be relayed, and whether Send now finished writing it (`pending`, then `committed`). The item text stays in the task document.
  A pending entry is never relayed. One still pending after ten minutes belongs to a Send now that did not finish, so the canvas releases its items, and you can send them again.
* A canvas process running for a session claims each waiting entry in its inbox and sends the items into that session's chat once. An entry whose send was not confirmed leaves its items marked May have been sent, and the canvas does not send them again. Once an outbox entry's time has passed and its target has not claimed the items, the source canvas relays them through its own chat.
  A canvas process whose host cannot send messages leaves a due entry to the session's other processes for ten minutes. Then it withdraws the target's entry, so the target can no longer take the items, and returns them to Not sent yet without sending them.

## Security and Privacy

* The page is served from `127.0.0.1` on a random port while the canvas is open, and the server stops when the canvas closes.
* Every request must name the loopback host, which blocks DNS rebinding. API requests whose Fetch Metadata shows another origin are rejected, and no cross-origin access is granted.
* Every API call must carry the canvas's key, a random value in the page address the host opens. Without it, nothing can read or change the canvas session, show or open files, or send to the agent through the canvas. `get_state` reports the address without the key.
* A strict content security policy allows only the canvas's own scripts and styles. All session text is inserted as text through a restricted Markdown subset, never as HTML. Links open only for `http` and `https`; a relative link in an RPI file opens as a source in the canvas, and any other address shows as text.
* The canvas reads workspace files only to show sources, and only read-only. A file must be a workspace-relative path, with no drive or stream colon, to a regular file inside the workspace, reached without symbolic links, outside `.git`, `.ssh`, `.aws`, `.azure`, and `.gnupg` folders, at most 1 MB, and text.
  It must not look like it holds secrets: `.env*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.jks`, `*.keystore`, `id_rsa*`, `id_ed25519*`, `.npmrc`, `.pypirc`, `.netrc`, and `.git-credentials` are refused. The sheet shows at most 5,000 lines.
* Open in VS Code runs VS Code's own command-line tool, found from the extension's own process, with `--goto` and the file's path and line. It runs without a shell, one open at a time, and only for files the read rules allow. Where no VS Code is found, the button does not appear. It never opens a `.code-workspace` file, which VS Code would open as a workspace with its settings and tasks; the canvas shows such a file instead.
* Request bodies are limited to 16 KB, and 64 KB for a suggested edit.
* Nothing reaches the agent until you select Send now or Queue in Review and send, Ask the agent on the Not connected page, or Open in new panel when the host cannot open the session's canvas itself. Send now, Ask the agent, and that fallback each send one message, with the host's send method, into the session that opened the canvas.
  Items of another session's task go to that session instead: through its own canvas process when one is running, or through the chat of the canvas that sent them when none is.
  Queue sends nothing, and the agent collects queued items with `take_feedback`. Ask the agent sends only its fixed line naming the canvas.
* The session picker reads each session folder's `workspace.yaml` and each listed workspace's `.copilot-tracking` folder only when the page asks for the list, under the same containment rules as the canvas's own workspace. It skips symbolic links. The `session` input reads a session's task files only after its ID passes validation, from that workspace's `.copilot-tracking` folder.
* Only your own words approve a plan or start Implementation in a session: what you type in its chat, and canvas items its own canvas confirms. Items you send to another session's task carry your words unchanged, and that session's canvas confirms them before its agent treats them as yours. Messages from other sessions, including a coordinating session's kickoff and words it quotes as yours, guide the work but never approve a plan or start Implementation.
* The Not connected page's bug report link opens GitHub with a title and details filled in. The details hold the reason, the canvas handle, the host's name, and the time, never a path or session content, and nothing is filed until you submit the form.

The key keeps other local processes, such as other accounts or containers, from using the canvas. The store, presence, inbox, and outbox files have no key.
Your user account is their only boundary: any process running as you can read or write them, and it could always read your workspace directly. Entries hold references: an inbox or outbox entry names a task document and item IDs, and each message the canvas sends composes its text only from task documents. Close the canvas on shared machines when you are not using it.

## Limitations

* The canvas reads RPI files but never writes them. Changes to a real session reach the files only through the agent.
* An earlier document is read-only in the canvas: comment on the current one, or ask the agent. Research, Plan, Implement, and Review switch documents; Follow-up and the steering panel always show the current work.
* Artifacts that stray far from the RPI templates still render, but sections the canvas does not recognize appear only in the record rows.
* Following goes to whichever loop of the session runs, so a subagent that runs its own RPI loop in the session looks like any other loop, and the canvas can follow into it; use the session menu to go back, which stops following. With several running loops, which happens only when an earlier conversation stopped without saying so, it picks the one that changed last.
* Send now needs a host that accepts messages from extensions. When it does not, the review says so, and the items stay unsent until the agent collects them with `take_feedback`; Queue works either way. Items of another session's task are refused the same way, because this chat's agent forwards them when that session's canvas does not take them.
  The canvas does not attach items to your next message, because VS Code does not show extension attachments. The Not connected page then offers Copy request without Ask the agent.
* The store keys a real session's document by task ID and workspace. Canvas versions before that saved it as `sessions/rpi-<task ID>.json`, which the canvas no longer reads, so what you added in the canvas for those tasks does not show. Those files stay on disk until you delete them.
* Cloud sessions are not listed. A cloud session has no local workspace, so the picker never shows it, and the canvas cannot read its tasks or show its decisions. Run the sessions you want to follow as local sessions.
* Sessions that share one checkout share its RPI tasks, so the picker lists that checkout once, under its most recently updated session. A session this chat started is always listed, and other sessions in its checkout are left out.
* A session that runs an older hve-core build neither announces a running canvas nor takes inbox items, so Send now relays its items through this chat's agent.
* Forwarding needs a chat whose agent has the `send_session_message` tool, such as a GitHub Copilot app Project. The relay message asks that agent to forward the items, so an agent without the tool cannot pass them on.
* Open in new panel depends on the host's experimental canvas open and list calls. When the host cannot open a panel, the canvas asks the agent instead.
* Open in VS Code is verified with VS Code Insiders on macOS. Other hosts show the source in the canvas and Copy path.
* VS Code may handle Alt+Left and Alt+Right before the canvas sees them; the Back and Forward buttons always work.
* Previews follow the WAI-ARIA tooltip and dialog patterns, but nested previews have not been tested with screen readers.
* The canvas lays out a change map itself, so its boxes and arrows sit differently than in VS Code's Mermaid preview; the parts, boxes, arrows, and marks are the same.
* The canvas menu relies on the host skipping its own right-click menu when the page handles the click, as Chromium-based hosts do. Hold Shift for the host's menu.
* Source code coloring reads one line at a time and covers common constructs; an unusual one, such as a regular expression after a closing parenthesis, can take the wrong color, but the text never changes.
* The canvas API is experimental, so host updates can change how canvases load or render.

## Development

The extension has no dependencies beyond Node.js built-ins and the host-provided `@github/copilot-sdk/extension` module. Run its tests, with every other extension's tests, from the repository root:

```bash
npm run test:extensions
```

On hosts without symbolic-link permission, only the link-specific tests are skipped with an explicit reason. Other workspace and source-route checks still run. Hosts that permit symbolic links, including the Linux CI runner, exercise the link refusal checks.

The UI renders from files read on each request, so a page reload shows UI changes. Changes under `lib/` or `extension.mjs` need an extension reload; ask the agent to reload extensions, then reopen the canvas.

[STYLE-GUIDE.md](STYLE-GUIDE.md) defines the visual language and interaction grammar. Update its revision log when a rule changes.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
