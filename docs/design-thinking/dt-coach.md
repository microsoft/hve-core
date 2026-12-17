# Design Thinking Coaching (`/design-thinking mode=coach`)

The `/design-thinking` skill (`mode=coach`, the default mode) guides teams through Design Thinking using a Think/Speak/Empower coaching philosophy.
It works with you to discover real problems, develop validated solutions, and prepare implementation handoffs rather than prescribing answers.
In Copilot CLI (or with a repository copy in VS Code), invoke `/design-thinking`.
In VS Code with a plugin installed, add the plugin prefix: `/hve-core:design-thinking` for All (`hve-core`) or `/hve-planning:design-thinking` for `hve-planning`.

## When to Use Coaching Mode

Use `/design-thinking mode=coach` when your project involves:

* Unclear requirements that need user-centered discovery
* Multiple stakeholders with conflicting needs
* Domains spanning organizational, physical, or technical boundaries
* Early prototyping where constraint discovery can prevent downstream rework
* Deliverables where user adoption determines success

## What Coaching Mode Does

1. Coaches through Problem, Solution, and Implementation Space methods using Think/Speak/Empower
2. Creates and resumes project state under `.copilot-tracking/dt/{project-slug}/coaching-state.md`
3. Enforces space-appropriate fidelity (rough in Problem Space, scrappy in Solution Space, functional in Implementation Space)
4. Guides transitions between methods based on readiness signals rather than arbitrary timelines
5. Supports board export (`mode=export`), customer-card slide YAML (`mode=customer-cards`), and RPI handoffs (`mode=rpi-handoff`)

> [!NOTE]
> Coaching mode shares observations, asks guiding questions, and offers choices rather than prescribing solutions. You make the project decisions while the skill helps structure the thinking.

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

Invoke `/design-thinking mode=coach` and describe your project context. Coaching begins with Method 1 (Scope Conversations) to uncover the real problem behind the initial request:

```text
/design-thinking mode=coach project-slug=plant-incident-response
I am working on improving the incident response process for our manufacturing
plant. Operators currently rely on paper checklists and radio communication.
We were asked to "build a digital dashboard" and I want to validate whether
that addresses the real problem.
```

When a new project starts, the skill creates `.copilot-tracking/dt/{project-slug}/`, initializes `coaching-state.md`, displays the standard coaching disclaimer on first use, and opens with observations and a guiding question.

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

At the Method 3 and Method 5 exits, coaching offers a canonical deck snapshot and asks whether to generate `content.yaml` customer-card slide content via `/design-thinking mode=customer-cards`. Hand reviewed `content.yaml` to `/presentation-media-production` (`mode=slides` or `mode=demo`) when building final decks.

At a space boundary, run `/design-thinking mode=rpi-handoff` to generate the exit handoff targeting `/rpi phase=research` (`handoff_target: "rpi:research"`), then continue in `/rpi phase=research` or `/rpi phase=full`.

### Navigate Methods Non-Linearly

Coaching tracks your progress and surfaces readiness signals at each method boundary. You can:

* Continue deeper in the current method
* Advance to the next method when readiness signals are satisfied
* Return to an earlier method when new evidence invalidates an assumption

> [!TIP]
> Method progression is intentionally non-linear. Revisiting Method 2 after Method 5 strengthens the evidence base before engineering begins.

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
* Follow readiness signals at method boundaries rather than rushing forward.
* Keep Problem and Solution Space artifacts rough so stakeholders give candid feedback.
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
