# RPI Workflow Canvas

The RPI Workflow canvas (`hve-core-rpi-workflow`) shows the session that `/rpi phase=full` is working on, one phase at a time, in a panel beside the chat. You read plans and optional research as they are written, answer decisions, watch tasks move during implementation, and work through review findings and follow-ups. Anything you add waits in the canvas until you send it, and the session reads each item back so you can see how it understood you.

The session's files in `.copilot-tracking/` stay the record. The canvas never changes them directly. Instead, it displays them, collects your input, and passes that input to the chat session, which updates the files.

For standalone code reviews of a PR, branch comparison, commit, or local diff outside an RPI plan, use `/code-review`, which opens the separate Code Review canvas (`hve-core-code-review`).

The Plan screenshots below follow the documentation README policy decision from [Your First Full Workflow](../getting-started/first-workflow), where `/rpi phase=full` starts in Plan and asks how to handle existing folders missing a README before implementation starts. The remaining phase captures come from a full run of the same check, showing optional Research, the change map, the task board, review findings, and follow-up ranking.

## Before You Start

You need a host that shows canvases and the `hve-core` or `hve-base` plugin, which carries the canvas.

| Host               | What to turn on                                                                                                                                                                                         |
|--------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| VS Code desktop    | Turn on `chat.canvases.enabled`, start a new local session with the Copilot harness, and send a first message. See [Use canvases with agents](https://code.visualstudio.com/docs/agents/run/canvases).  |
| GitHub Copilot app | Canvases open in the app's right side panel. See [Working with canvas extensions in the GitHub Copilot app](https://docs.github.com/copilot/how-tos/github-copilot-app/working-with-canvas-extensions). |
| Copilot CLI        | Turn on experimental features with `--experimental` or `/experimental on`.                                                                                                                              |

The `hve-core` VS Code extension does not carry canvases. Install the `hve-core` or `hve-base` plugin instead, with the [Copilot CLI](../getting-started/methods/cli-plugins) or from VS Code's Agent Customizations editor as described in [Agent plugins](https://code.visualstudio.com/docs/agent-customization/agent-plugins). VS Code also finds plugins that the Copilot CLI installed.

> [!NOTE]
> Canvases are a preview feature, so a host update can change how they open or look.

## Open the Canvas

Run `/rpi phase=full` (or `/hve-core:rpi phase=full` for All and `/hve-base:rpi phase=full` for `hve-base` in VS Code) and describe your task. When the host offers `hve-core-rpi-workflow`, the session opens the canvas automatically once per conversation, and the same panel follows each new loop of the session.

You can also ask Copilot to open the RPI Workflow canvas, or open it from the host's canvas list. In VS Code, use **Add Context (+) > Canvas...** in the chat input or **New Chat (+) > Canvas** in the Chat view. In the Agents window, use **Add Tab (+) > Canvas**.

A canvas opened from a list does not know your session yet, so it shows Not connected, with your local sessions that have RPI work listed above the request:

![Screenshot of the Not connected page with Ask the agent, Copy request, and Show the sample session.](../docusaurus/static/img/rpi-workflow-canvas/not-connected.webp)

Choose **Ask the agent**, which sends a one-line request naming this canvas to the chat, or **Copy request** to paste it yourself. The page changes as soon as the session connects it. **Show the sample session** opens a made-up session with every phase filled in, which is a safe place to try things.

## Find Your Way Around

Focused view keeps open decisions visible alongside summaries, risks, validation, and required work. Supporting rows show their titles and status badges until you select a heading. Select **Full detail** in the **View** selector to expand supporting rows for close reading or comparison. No information is removed. Following an ID opens its containing row, and an open editor or pending decision form stays visible.

Your view choice follows you across phases and loops while the page remains open. Reloading restores Focused view. In either view, **Source file** opens an anchored popover with the artifact path, timestamp, and copy or editor actions.

Plan is waiting for your README policy choice:

![Plan is active with research available and a pending decision beside the proposed work.](../docusaurus/static/img/rpi-workflow-canvas/plan-full-light.webp)

<details>
<summary>Dark view</summary>

![Plan is active in dark theme with research available and a pending decision beside the proposed work.](../docusaurus/static/img/rpi-workflow-canvas/plan-full-dark.webp)

</details>

The numbered Research example identifies the main controls:

![Screenshot of a Research phase capture with numbered markers on the header, navigator, document, and steering panel.](../docusaurus/static/img/rpi-workflow-canvas/overview.webp)

1. The header holds the task and its session, then the canvas badge with its handle (`R4P2` in the Plan view above), which also starts every message this canvas sends to the chat.
   The phase rail follows the Plan-first core flow (**Plan -> Implement -> Review -> Follow-up**) with **Research** beside it, **Challenge** and **Critique** beneath **Plan**, and **Refine** beneath **Review**.
   **Review and send** opens everything you have not sent. The **Live** / **Follow agent** button doubles as the **Needs you** indicator (clicking when items wait pauses following and jumps to them, and clicking again resumes following). **Appearance & settings** holds theme, contrast, and keyboard shortcuts.
2. The navigator outlines the phase you are reading and filters it. It starts minimized by default to keep the document wide. Select the top-left panel toggle (or press `b` or `/`) to open it.
3. The document shows the phase's file as rows.
   Its single-line context bar shows Back and Forward, the phase title and status icon (whose tooltip carries the status and active next action), clickable jump-to-edit execution preference badges (`New session`, `Coordinator`, `Auto subagents` / `Always subagents` / `No subagents` with preferred model in its tooltip, and `Custom instruction`), the **View** selector, and the **Source file** popover (with **Copy path** and **Open in VS Code**).
   The margin beside each row holds decision cards, optional phase controls, research lanes, and your comments.
4. The steering panel starts with a collapsible **Workflow preferences** drawer above **Steer**, then lists **Needs your input**, **Recorded decisions**, **Your feedback**, and **Add input**.

Phase status icons on the rail show each phase's state: dotted circle for optional, solid circle for scheduled, green check for completed, green refresh-arc with checkmark for updating with new information, and slash circle for disabled.

IDs such as `F2`, `D1`, or `P01-T02` are links. Hover over one to preview the whole item, or select it to go there. **Back** and **Forward** retrace your steps.

While **Live** shows, the canvas moves to the loop and phase the agent works in, backward as well as forward. Choosing another phase, going back, or starting to type input stops following so the page stays where you are. Press **Follow agent**, or `f`, to catch up.

On a narrow panel, the steering panel becomes a drawer below 1360 pixels wide and the navigator below 1024 pixels. The toggles at each end of the header open them.

## Answer Decisions and Send Your Input

### Answer a Decision

In this example from the [README policy tutorial](../getting-started/first-workflow), `D1` sits beside task `P01-T02`. Your project may have no missing READMEs:

![The Plan view shows folders missing a README beside the question about existing gaps.](../docusaurus/static/img/rpi-workflow-canvas/readme-decision-light.webp)

<details>
<summary>Dark view</summary>

![The Plan view in dark theme shows folders missing a README beside the question about existing gaps.](../docusaurus/static/img/rpi-workflow-canvas/readme-decision-dark.webp)

</details>

To answer, choose an option (such as **Flag new gaps only** or **Require a README everywhere**), add an optional note, and select **Answer**. **Your own answer** lets you write a different policy in your own words.

When optional Research runs, decisions recorded in the research file appear with the same card controls, alongside any choices the agent made on its own (such as choosing an npm script name in `D2`) with an **Override** button:

![Screenshot of Research decisions: D1 waits for your answer with selectable options, and D2 shows the agent's Research choice with Override.](../docusaurus/static/img/rpi-workflow-canvas/research-decisions.webp)

Select **Override** on an agent-decided card to pick an alternative or specify what to do instead.

### Comment or Suggest an Edit

Rows show **Comment**, and rows that hold a section of the file also show **Suggest an edit**. Both appear when you hover over the row or move focus into it.
A comment can be about a whole row or one part of it: hover a paragraph, list item, or table row and choose its speech bubble, or right-click it. The comment opens in **Add input**, anchored to that part. Say in your own words whether it is a question, context, or something to research.
**Suggest an edit** opens a Markdown editor, and your suggestion shows beside the section until the session applies it.

### Request, Skip, or Disable Optional Phases and Set Workflow Preferences

Expand **Workflow preferences** above **Steer** in the right steering panel (or click **Challenge**, **Critique**, or **Refine** under **Plan** / **Review** on the top rail) to request, skip, or disable optional phases and tune per-phase execution for the current session or project coordinator:

| Optional phase | Role                     | Typical canvas action                                                                             |
|----------------|--------------------------|---------------------------------------------------------------------------------------------------|
| **Challenge**  | Grill assumptions        | Select **Request** before or during planning, or **Skip** if a Challenge started from `AGENTS.md` |
| **Research**   | Deep investigation       | Use **Request** in Plan or **Request research** in the Research tab from any active phase         |
| **Critique**   | Fresh-context plan check | Select **Request** on smaller plans or **Disable** when the session included it                   |
| **Refine**     | Subtractive review pass  | Select **Request** (even after `/rpi phase=review`) or **Disable** when the session included it   |

Status icons on the phase rail reflect each phase's state at a glance (dotted circle for optional, solid circle for scheduled, green check for completed, green refresh-arc with checkmark for updating with new information, slash circle for disabled).
Selecting **Request**, **Enable**, **Skip**, or **Disable** queues a pending change (`Pending: Request`, `Pending: Disable`, or `Pending: Skip`) with an **Undo** button and increments **Review and send**.
Contextual shortcuts also appear directly in **Plan** (the **Optional planning phases** card for **Research** and **Critique**), **Research** (the **Request research** action bar), and **Review** (for **Refine**).

* Choose any core or optional phase in **Workflow preferences**, select where it runs (**This session**, **New session**, or **Coordinator**), set subagent posture (**Auto subagents**, **Always subagents**, or **No subagents**), and optionally choose or type a model ID or phase instruction.
* Active and queued preferences appear as structured phase cards under **Active & pending** and as clickable jump-to-edit badges (`New session`, `Coordinator`, `Auto subagents` / `Always subagents` / `No subagents`, and `Custom instruction`) beside the phase status icon and anchored **Source file** popover in the single-line context bar.
* Changes stay scoped to the active session or coordinator unless you select **Save to AGENTS.md** or **Save to RPI skill**, which queues a directive asking the session or coordinator (optionally via a parallel subagent) to write those plain-language preferences into `AGENTS.md` or a repository skill loaded automatically with RPI.

### Send It to the Agent

Answers, overrides, comments, and suggestions wait under **Your feedback** until you send them. **Review and send** lists them all. Here it holds an answer to D1 and a comment on finding F2:

![Screenshot of Review and send listing an answer and a comment, with a message box and the Send now and Queue buttons.](../docusaurus/static/img/rpi-workflow-canvas/review-and-send.webp)

**Send now** gives the items to the agent at its next step, even in the middle of a task, as one chat message. The chat shows a line such as "RPI canvas XWK0 sent 2 items: 1 answer and 1 comment." **Queue** keeps them in the canvas until the agent's next checkpoint: when it changes phase, finishes a task, asks you something, or ends its turn. Until then, you can take a queued item back.

Before you send, you can edit or discard any item, add a message for the agent, and open the exact text Send now will deliver. Items for another session's task take a different route. See [Follow Other Sessions](#follow-other-sessions).

When `/rpi phase=full` asks you a question in the chat, it also offers **Answered in the canvas**. Choose it after answering in the canvas, and the session collects your answers before going on.

### See How the Agent Understood You

After the agent updates its files, it reads each item back. The read-back appears under **Feedback history** in the steering panel:

![Screenshot of Feedback history, where the agent's read-back of each item appears with Correct this.](../docusaurus/static/img/rpi-workflow-canvas/agent-understood.webp)

You do not need to confirm a read-back. If the agent got it wrong, **Correct this** starts a correction that waits to be sent like any other item.

<details>
<summary>The stages an item moves through</summary>

| Stage                | What it means                                                                               |
|----------------------|---------------------------------------------------------------------------------------------|
| Not sent             | Still yours to edit or discard                                                              |
| Queued for the agent | Waiting for the agent's next checkpoint. **Take back** returns it                           |
| Sent                 | Delivered to the chat                                                                       |
| The agent has it     | The agent picked it up: at its next step, in a new turn, after its turn, or from the canvas |
| Read back            | The agent said how it understood the item. It moves to **Feedback history**                 |

Each item shows its stage and since when. A host that does not report pickups leaves an item at Sent until its read-back.

</details>

## What Each Phase Shows

Each phase shows what its file holds, wherever the agent is, so you can read a finished phase while the agent works on a later one.

### Plan

The Plan view shows a summary with readiness status (or critique verdict once Critique runs), fresh-context execution badges (`Fresh subagent`, `Fresh session`, or `Inline`, plus model and reasoning effort when recorded), and contextual **Optional planning phases** controls for **Research** and **Critique**.
It also places pending decision cards beside the tasks they shape, followed by the change map, the phases and tasks, the requirements, and critique findings. The change map shows what the plan adds and changes and how those parts connect:

![Screenshot of the Plan view's change map, with new parts in dashed borders, changed parts in thick borders, and phase tags.](../docusaurus/static/img/rpi-workflow-canvas/plan-change-map.webp)

Dashed borders mark new parts and thick borders mark changed ones, and each tag names the phases that make the change. **Highlight** shades one phase's parts, and selecting a changed part lists its tasks. The plan's own walk-through of the map sits below it.

### Implement

Implement opens with the task board, which shows the next task ready to start, the task the agent is on with its latest activity, and the task finished last:

![Screenshot of the task board with one task waiting, the agent's task in progress with its latest activity, and one done.](../docusaurus/static/img/rpi-workflow-canvas/implement-task-board.webp)

Below the board, **Phases and tasks** shows the work in progress by default, with **Backlog**, **Done**, and **All** filters, and an expanded task shows its changes and discoveries. The change map marks each part done, in progress, or still needed. Further down, the changes record lists what changed under each task with its files and validation, then the discoveries and the plan updates they caused.

### Review

Review represents both acceptance review (`phase=review`) and optional subtractive refinement review (`phase=refine`) together in one view, whether one ran alone or both ran together.
It opens with their assessment summaries, fresh-context isolation badges (`Fresh subagent`, `Fresh session`, or `Inline`, plus subagent model and reasoning effort), contextual **Optional refinement** Request/Disable controls, depths (`surface`, `standard`, or `deep`), and severity counts, then lists `RV-xxx` acceptance findings (`Expected` and `Observed` side by side) alongside `RF-xxx` refinement findings (`Current state` and `Remove or rework` side by side, tagged by subtractive dimension):

![Screenshot of a review finding with Expected and Observed side by side and the agent's decision with Question this decision.](../docusaurus/static/img/rpi-workflow-canvas/review-findings.webp)

The card beside each finding gives the decision (`RD-xxx` or `FD-xxx`) and where the work goes next (planning follow-up phases, implementation, research, or follow-up). **Question this decision** starts a comment about that finding. The unified decision history follows the findings.

### Follow-up

Follow-up ranks the work that remains. Required items keep the session open, and optional ones never block it:

![Screenshot of ranked follow-ups showing required review fixes and an optional item, each with Select as next loop and Skip.](../docusaurus/static/img/rpi-workflow-canvas/follow-up.webp)

**Select as next loop** and **Skip** each add a request for the agent, which waits in **Review and send** with your other input. Below the list, **Loops in this session** shows each loop the conversation worked on, parent first.

### Research (Optional)

Request Research when the plan needs information you can't find locally. Planning can pull in Research (`phase=research`) on demand, or you can request it directly from **Optional planning phases** in Plan, from the **Research** tab (using **Request research** / **Request more research**), or from **Workflow preferences**.
Once Research runs, the view shows a summary with its readiness, what you may not know, the questions, and each finding with its evidence state and confidence.
Evidence chips such as `C5` and `W2` open their claim and source in place, and a code source opens the cited file at the cited place.
When the session runs research helpers, **Research lanes** shows each one as queued, running, done, or cancelled. **Ask for more research** opens a comment where you say what else to look into.

### Earlier Documents

When one session takes on a new request, the new work gets its own research, plan, changes record, and review. A **Document** switcher in the context bar then lists each phase's earlier documents by title and time. An earlier document opens read-only, with a button back to the current one.

## Follow Other Sessions

Any chat can show another local session's RPI work and send input to that session's agent. A GitHub Copilot app Project is the usual case: the Project coordinates its sessions, each session runs RPI on its own when its work needs it, and you follow them all from the Project without switching chats.

Only your own words approve a session's plan or start its Implementation: what you type in that session's chat, or a canvas item you send to its task, which that session's canvas confirms. The Project's messages to its sessions, even ones that quote you, guide their work. A session the Project started stops before Implementation until you approve in one of those ways.

### Find a Session

When the canvas has no session to show, it opens on the Not connected page, with the session picker above the request. The same picker appears in the session menu, under **Copilot sessions**, so you can switch sessions from a canvas that already shows one. It lists the local sessions on your machine that have RPI work, one per checkout.

Sessions this chat started come first, under **Sessions this chat started**. A Project's agent passes the sessions it starts when it opens the canvas, or later. Other sessions with RPI work follow, under **Other sessions with RPI work**.

Each row names its session and shows its repository, its branch, and its current task with the task's phase and status. **Canvas running** or **No canvas running** shows whether the canvas extension runs for that session, panel open or not. When it runs, Send now reaches that session's agent directly. **Shown** marks the session this canvas shows. A session this chat started that has no RPI work says why, for example **No RPI work yet**.

### Show or Open a Session

Choose **Show here** to bind this canvas to that session. The canvas shows the session's current task, which is the running task or else the most recently changed one, and it keeps following the agent.
Opening the canvas on a session before `.copilot-tracking/` exists enters a waiting state and connects automatically once state is written.
When a Project or calling session coordinates a child RPI session, the child notifies its coordinator with `task_id`, `session_name`, workspace-relative `state` path, and `active_phase` as soon as its initial `*-state.json` (or a new task/loop state file) is written so the coordinator can decide which sessions to show.

Choose **Open in new panel** to open that session's canvas in a new panel of this conversation. Each session has one panel, so choosing the button again focuses it, and this canvas stays as it is. When the host cannot open the panel, the canvas asks this chat's agent to open it, and the picker says so.

### Where Your Input Goes

Input for another session's task waits in **Review and send** like any other item. Before you send, the review names the route that Send now takes, and items for a task in another session go to that session:

| Route the review names            | Where the items go                                                                                                                    |
|-----------------------------------|---------------------------------------------------------------------------------------------------------------------------------------|
| The session's canvas is running   | Straight to that session's agent through its canvas. If that canvas does not take them soon, this chat's agent forwards them instead. |
| No canvas running for the session | This chat's agent forwards them to the session.                                                                                       |

If the route changes while the review is open, the review says so and asks you to check it again. Queue sends nothing. The items wait in the session's task until its agent collects them.

After you send, each item shows whether it went direct or was relayed, and through which chat. Until this chat's agent takes relayed items, a notice at the bottom of the document begins with "Relayed to" and names the session. You can dismiss that notice.

An item whose delivery may already have reached its chat shows **May have been sent**, and a notice names the chat to check. The canvas never sends that item again. Check that chat, then discard the item.

Items that no canvas confirms within an hour of the hand-off show **Not confirmed**. The canvas never sends them again, so discard any you no longer want. Until you do, a canvas of either session that runs again still delivers them, once.

### Provided Research and Plans

The phase shows **Provided** when you or another session supplied its research or plan. Research that came with a provided plan also shows **Provided**, although it has no document of its own.
While the agent works in that phase, it shows **In progress**. Once the session stops there, it shows **Provided**. Its **Source** section names the session the work came from, or the user. For research that came with a plan, it says the research came with the plan. Research that the agent reused, or found already satisfied and skipped, still shows **Skipped**.

### Limits

* Only local sessions appear. A cloud session has no local workspace, so the picker never lists it, and the canvas cannot read its tasks.
* Sessions that share a checkout share its RPI tasks, so the picker lists that checkout once.
* Relayed items need a chat whose agent can message other sessions, such as a GitHub Copilot app Project.

The [canvas README](https://github.com/microsoft/hve-core/blob/main/plugins/base/extensions/rpi-workflow/README.md) gives the exact limits, timers, and messages behind these features, with their storage and security rules.

## Themes, Accessibility, and Keyboard

The **Appearance & settings** menu in the header offers **System**, **Light**, and **Dark**, **More contrast**, the **Single-key shortcuts** switch, and **View keyboard shortcuts (?)**. System follows your editor or operating system (the capture below shows the dark theme and contrast controls):

![Screenshot of the canvas in the dark theme with the Appearance menu open, showing System, Light, Dark, and More contrast.](../docusaurus/static/img/rpi-workflow-canvas/appearance-dark.webp)

The canvas targets WCAG 2.2 AA in every theme and contrast setting. Status always pairs an icon and a word with its color, so nothing depends on color alone.
Forced colors keep every border and edge, and reduced motion turns off animation except the small ring that shows a preview locking.
Everything works from the keyboard. The [style guide](https://github.com/microsoft/hve-core/blob/main/plugins/base/extensions/rpi-workflow/STYLE-GUIDE.md) records the palette, measured contrast, and keyboard model.

<details>
<summary>Keyboard shortcuts</summary>

| Key                        | Action                                                          |
|----------------------------|-----------------------------------------------------------------|
| `1` to `5`                 | View Plan, Implement, Review, Follow-up, or Research (optional) |
| `n`                        | Go to the next item that needs you                              |
| `f`                        | Follow the agent, or stop following                             |
| `[` and `]`                | Previous and next row                                           |
| `e`                        | Suggest an edit to the focused row                              |
| `c`                        | Comment on the focused row                                      |
| `/`                        | Filter the navigator                                            |
| `b` and `s`                | Show or hide the navigator and the steering panel               |
| `l`                        | Show what the IDs and icons mean                                |
| `?`                        | Show the shortcut list                                          |
| `Alt+Left` and `Alt+Right` | Go back and forward                                             |
| `Shift+F10` or `Menu`      | Open the canvas menu for the focused item                       |

Single-key shortcuts pause while you type, and **Appearance & settings** has a switch that turns them off.

</details>

## Troubleshooting

| Problem                                                  | What to do                                                                                                                                                                                   |
|----------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| No canvas menu, or the RPI Workflow canvas is not listed | Check `chat.canvases.enabled`, start a new session with the Copilot harness, and send a message. Install the `hve-core` or `hve-base` plugin. The VS Code extension does not carry canvases. |
| `/rpi phase=full` did not open the canvas                | Ask Copilot to open the RPI Workflow canvas (`hve-core-rpi-workflow`). If it never opens automatically, update the `hve-core` or `hve-base` plugin.                                          |
| The host reports multiple matching canvas providers      | Ask Copilot to retry lookup or opening with a host-reported `extensionId`, such as `project:rpi-workflow` when offered, and reuse that provider when reopening.                              |
| The canvas says Not connected                            | Pick a session in the session picker, or choose **Ask the agent** or **Copy request**.                                                                                                       |
| The canvas stopped moving with the agent                 | Following stopped when you chose another phase or started typing. Press **Follow agent** or `f`.                                                                                             |
| Review and send says it cannot send                      | The host does not accept messages from extensions. Use **Queue**, and the task's session collects your items at its next checkpoint.                                                         |
| Input you added in an earlier canvas version is gone     | Canvas versions before workspace-scoped storage saved it as `sessions/rpi-<task ID>.json`, which the canvas no longer reads. Those files stay until you delete them.                         |
| An item stays at Sent                                    | Some hosts do not report pickups. The read-back still arrives.                                                                                                                               |
| **Open in VS Code** is missing                           | The canvas shows that button only when it finds VS Code. Use **Copy path**, or read the file in the canvas.                                                                                  |
| A list of problems appears above the phase               | The canvas names what it cannot read in the session's files. `/rpi` fixes the files it is writing.                                                                                           |

The repository project entry and an installed plugin can both provide the canvas. The session keeps a saved provider if still available. Otherwise it prefers an offered workspace or project provider. If that attempt fails, it reports the reason and recovery action and continues the RPI session without a canvas.

The [canvas README](https://github.com/microsoft/hve-core/blob/main/plugins/base/extensions/rpi-workflow/README.md) covers the agent actions, storage, security, and known limitations.

## Related Guides

* [Using RPI Together](using-together) walks through a complete RPI lifecycle.
* [Your First Full Workflow](../getting-started/first-workflow) builds the same docs README policy decision step by step.
* [RPI skill](../reference/skills/rpi) describes the skill's phases, modes, and state.
* [HVE Core plugin](../plugins/hve-core) lists what the plugin installs, including this canvas.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
