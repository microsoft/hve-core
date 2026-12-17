# Optional Research Exploration

> [!NOTE]
> Optional exploration inside the [Getting Started Journey](./). You do not need a separate research step before every plan, because `/rpi phase=plan` and `/rpi phase=full` can pull in research when information is missing. Use `phase=research` when you want to investigate an unknown on its own.

Run `/rpi phase=research` when you want source-backed evidence about a codebase, dependency, or behavior before deciding whether to plan a change. The Research phase gathers findings and stops cleanly without drafting a plan or modifying source files.

## Pick a Research Question

Choose a question where the answer helps your active work. Examples:

* "How are tests structured in this project?"
* "What patterns does this codebase use for error handling?"
* "What dependencies does the authentication module have?"

Real questions produce reference notes you can reuse in later planning sessions.

## Run the Research Phase

| Client                                 | How to invoke research                                                         |
|----------------------------------------|--------------------------------------------------------------------------------|
| Copilot CLI                            | `/rpi phase=research <question>`                                               |
| GitHub Copilot App                     | Choose the `rpi` skill and start your request with `phase=research <question>` |
| VS Code with All (`hve-core`) plugin   | `/hve-core:rpi phase=research <question>`                                      |
| VS Code with focused `hve-base` plugin | `/hve-base:rpi phase=research <question>`                                      |
| Repository copy in VS Code             | `/rpi phase=research <question>`                                               |

1. Open your client in your workspace (confirm your setup works via [First Interaction](./#first-interaction)).
2. Send your question with `phase=research`, for example:

   ```text
   /rpi phase=research How are tests structured in this project?
   ```

The skill writes a dated research note at `.copilot-tracking/research/<YYYY-MM-DD>/<task-slug>-research.md` with findings, source references, open questions, and planning readiness, then stops before planning or implementation.

## Read and Reuse the Output

Open the generated research note and start with the Executive Summary. Look for:

* Source file references backing each load-bearing claim.
* Conclusions traced directly to inspected code and configuration.
* Open questions listed explicitly wherever evidence was incomplete.

> [!NOTE]
> Research documents are working reference material for planning rather than finished prose. Tighter questions produce shorter, more targeted findings.

When the evidence shows a change is worth making, pass the saved research path into `/rpi phase=plan` or `/rpi phase=full` so planning builds on verified facts instead of re-reading the codebase from scratch.

## Next Steps

* Take a planning decision through implementation and review in [Your First Full Workflow](first-workflow)
* Review phase flags and handoffs in the [RPI Skill Reference](../reference/skills/rpi)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
