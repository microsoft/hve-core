# Design Thinking Coaching (`/design-thinking mode=coach`)

Use coaching (`mode=coach`, the default mode of `/design-thinking`) when requirements are unclear or stakeholders disagree.
The coach uses **Think/Speak/Empower** to ask questions and suggest options while you decide what to try next.
In Copilot CLI (or with a repository copy in VS Code), invoke `/design-thinking`.
In VS Code with a plugin installed, add the plugin prefix: `/hve-core:design-thinking` for All (`hve-core`) or `/hve-planning:design-thinking` for `hve-planning`.

## When to Use Coaching Mode

Use `/design-thinking mode=coach` when:

* Requirements are unclear and need user-centered discovery
* Stakeholders disagree on the problem or success criteria
* The work crosses organizational, physical, or technical boundaries
* Early prototyping can surface constraints before engineering starts
* User adoption determines whether the solution succeeds

## What Coaching Mode Does

1. Uses **Think/Speak/Empower** across Problem, Solution, and Implementation Space methods to ask questions and suggest options
2. Saves and resumes project state in `.copilot-tracking/dt/{project-slug}/coaching-state.md`
3. Keeps early prototypes rough so people feel comfortable criticizing them, and focuses late prototypes on working behavior
4. Surfaces readiness signals at method boundaries so you decide when to advance or revisit earlier work
5. Supports board export (`mode=export`), customer-card slide YAML (`mode=customer-cards`), and RPI handoffs (`mode=rpi-handoff`)

> [!NOTE]
> The coach shares observations, asks guiding questions, and offers choices. You decide what to try next.

## Output Artifacts

All coaching state and artifacts live under one project directory:

```text
.copilot-tracking/dt/{project-slug}/
```

This directory contains:

* `coaching-state.md`: Session state with method progress, `transition_log`, and recovery points
* `method-{NN}-*/`: Per-method working artifacts (notes, themes, concepts, prototypes)
* Space handoff summaries when transitioning to RPI (`handoff-summary.md`, `handoff-solution-space.md`, or `handoff-summary-implementation-space.md`)

## How to Use `/design-thinking mode=coach`

### Start a New Project

Invoke `/design-thinking mode=coach` and describe the original request and who made it. You can provide `project-slug=...`, but it is optional. If you omit it, the coach derives a short project name from your description or asks you for one if it needs more context. If the name matches an existing project, the coach asks whether to resume it before continuing.

```text
/design-thinking mode=coach
I am working on improving the incident response process for our manufacturing
plant. Operators currently rely on paper checklists and radio communication.
We were asked to "build a digital dashboard" and I want to validate whether
that addresses the real problem.
```

For a new project, the skill creates `.copilot-tracking/dt/{project-slug}/`, initializes `coaching-state.md`, and displays the coaching disclaimer. Coaching begins with Method 1 (Scope Conversations).

### Use Companion Modes During a Project

All Design Thinking capabilities run through `/design-thinking`:

| Need                                | Command                                                    |
|-------------------------------------|------------------------------------------------------------|
| Ask which method comes next         | Ask in plain language during `/design-thinking mode=coach` |
| Study the curriculum first          | `/design-thinking mode=learn`                              |
| Export artifacts to FigJam or Figma | `/design-thinking mode=export project-slug={slug}`         |
| Generate customer-card slide YAML   | `/design-thinking mode=customer-cards project-slug={slug}` |
| Compile a space exit handoff to RPI | `/design-thinking mode=rpi-handoff project-slug={slug}`    |
| Export to an optional Mural board   | `/mural` (requires opt-in `hve-experimentation` plugin)    |

At Methods 3 and 5, coaching offers to generate customer-card YAML (`content.yaml`) with `/design-thinking mode=customer-cards`. Review the YAML before passing it to `/presentation-media-production` (`mode=slides` or `mode=demo`).

At a space boundary, run `/design-thinking mode=rpi-handoff` to prepare findings for `/rpi phase=research` (`handoff_target: "rpi:research"`), then continue in `/rpi phase=research` or `/rpi phase=full`.

### Navigate Methods Non-Linearly

Coaching tracks progress and checks readiness at each method boundary. You can:

* Continue deeper in the current method
* Advance to the next method when readiness signals hold
* Revisit an earlier method when new evidence changes an assumption

> [!TIP]
> Revisit decisions when evidence changes. Returning to Method 2 after Method 5 strengthens the evidence base before engineering begins.

### Pause and Resume

Session state persists in `.copilot-tracking/dt/{project-slug}/coaching-state.md`. To resume after `/clear` or in a new chat:

```text
/design-thinking mode=coach project-slug=plant-incident-response
Resume coaching from our saved state.
```

The skill confirms the project, reads `coaching-state.md`, recaps the active method and earlier decisions, and continues from the recorded checkpoint.

## Example Interaction

User: "Our plant managers want a real-time dashboard showing equipment status. Can you help me think through this?"

Coach: "You were given a solution ('real-time dashboard') rather than a problem. Starting with Method 1 helps uncover what is driving this request. What happens today when a piece of equipment needs attention, and how do plant managers find out?"

User: "They usually hear about issues during shift handoffs or when something breaks down."

Coach: "That points to a time gap between when equipment starts degrading and when anyone acts on it. That shifts the focus from showing status to closing the awareness gap. Should we map who else is affected by this delay, or look closer at what happens during shift handoffs?"

## Tips

* Start broad in the Problem Space before exploring solutions.
* Check readiness signals at method boundaries before moving on.
* Keep early prototypes rough so people feel comfortable criticizing them.
* Name your industry early (for example, manufacturing, healthcare, or energy) so vocabulary and constraints match your domain.

## Common Pitfalls

| Pitfall                                  | Consequence                                                         |
|------------------------------------------|---------------------------------------------------------------------|
| Skipping from Method 1 to Method 4       | Misses field research and synthesis, leading to ungrounded ideation |
| Over-polishing artifacts in Methods 5-6  | Signals finished work and suppresses honest stakeholder critique    |
| Treating progression as strictly linear  | Leaves invalidated assumptions unresolved in later methods          |
| Designing for only one stakeholder group | Produces solutions that fail adjacent operators or downstream teams |

## Next Steps

* [Design Thinking Guide](./): Overview of Design Thinking spaces and methods
* [DT to RPI Integration](dt-rpi-integration): Contract fields, exit paths, and `/rpi phase=research` handoffs
* [Export DT Artifacts to Figma](figma-export): Optional FigJam and Figma Design export with confirmation gates
* [Design Thinking Learning Curriculum](dt-learning-tutor): Practice the methods with `/design-thinking mode=learn`

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
