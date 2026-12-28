# Design Thinking Learning Curriculum (`/design-thinking mode=learn`)

Practice Design Thinking with `/design-thinking mode=learn` using the Meridian Components example before starting a live project. In Copilot CLI (or with a repository copy in VS Code), invoke `/design-thinking mode=learn`. In VS Code with a plugin installed, use `/hve-core:design-thinking mode=learn` or `/hve-planning:design-thinking mode=learn`.

## When to Use Learning Mode

Start with `/design-thinking mode=learn` when you want to:

* Study Design Thinking methodology before applying it to a live project
* Build foundational vocabulary (frozen versus fluid requests, affinity clustering, low-fidelity prototyping)
* Practice with the Meridian Components example
* Assess readiness to facilitate or join a real coaching session

## What Learning Mode Does

1. Checks your experience level (beginner, intermediate, or advanced)
2. Covers concepts, principles, and techniques for each method using module references loaded on demand
3. Checks comprehension with targeted questions before advancing
4. Runs exercises using the Meridian Components example
5. Adjusts depth based on your answers

> [!NOTE]
> Learning mode (`mode=learn`) stays separate from live project coaching. Switch to `/design-thinking mode=coach` for your own project (see [Design Thinking Coaching](dt-coach)).

## Output

The tutor assesses progress during this session. Save the summary if you want to share it with the coach. When you are ready for your own project, switch to `/design-thinking mode=coach`.

## How to Use Learning Mode

### Step 1: Start a Learning Session

Invoke `/design-thinking mode=learn` in chat and describe your background and goal:

```text
/design-thinking mode=learn I am new to Design Thinking and want to learn the
full curriculum from Module 1. I have done user interviews before and want to
practice structured synthesis and prototyping.
```

To focus on a specific module, pass `method=<1-9>`:

```text
/design-thinking mode=learn method=3 I want to practice Input Synthesis and
How Might We framing.
```

### Step 2: Calibrate Pacing

The skill adjusts pacing to your experience level:

* Beginner: work through foundational concepts and concrete examples with frequent comprehension checks
* Intermediate: compare techniques across methods and work through scenario-based questions
* Advanced: apply methods to your industry, critique trade-offs, and handle cross-method integration

### Step 3: Work Through Each Module

Every module covers:

1. Module overview explaining what the method does and why it matters
2. Core principles and vocabulary
3. Practical techniques used during facilitation
4. Comprehension questions that verify understanding
5. A practice exercise using the Meridian Components manufacturing scenario

## Curriculum Overview

| Module | Method                   | Space          | Topics                                                                   |
|--------|--------------------------|----------------|--------------------------------------------------------------------------|
| 1      | Scope Conversations      | Problem        | Frozen vs fluid requests, stakeholder mapping, constraint discovery      |
| 2      | Design Research          | Problem        | Contextual inquiry, environmental observation, discovery questions       |
| 3      | Input Synthesis          | Problem        | Affinity clustering, theme development, HMW questions                    |
| 4      | Brainstorming            | Solution       | Divergent ideation, convergent clustering, constraint-bounded creativity |
| 5      | User Concepts            | Solution       | Concept articulation, D/F/V analysis, stakeholder alignment              |
| 6      | Low-Fidelity Prototypes  | Solution       | Paper prototyping, scrappy enforcement, feedback planning                |
| 7      | High-Fidelity Prototypes | Implementation | Technical translation, functional prototypes, specifications             |
| 8      | User Testing             | Implementation | Test protocols, evidence-based evaluation, severity classification       |
| 9      | Iteration at Scale       | Implementation | Change management, scaling patterns, telemetry-driven optimization       |

The Problem, Solution, and Implementation spaces build on one another:

* Problem Space (Methods 1-3): understand the problem before generating solutions
* Solution Space (Methods 4-6): generate and shape ideas into testable concepts
* Implementation Space (Methods 7-9): build, test, and refine solutions with real users

## Tips for Effective Learning

| Do                                                                                                              | Don't                                                                                  |
|-----------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------|
| Practice each module's exercises with the Meridian Components manufacturing scenario                            | Rush through comprehension checks that reveal gaps in understanding                    |
| Answer comprehension questions in your own words before reading feedback                                        | Skip earlier modules assuming you already know the basics                              |
| Trace how outputs connect across methods (Method 2 validates Method 1 assumptions and feeds Method 3 synthesis) | Treat syllabus exercises as a substitute for live project coaching with real users     |
| Complete Problem Space modules before Solution Space modules                                                    | Study modules in isolation without seeing how earlier constraints anchor later choices |

## Next Steps

After completing the curriculum or your target modules:

1. Start a live project with `/design-thinking mode=coach` (see [Design Thinking Coaching](dt-coach))
2. Keep the method guides handy during coaching sessions:
   * [Method 1: Scope Conversations](method-01-scope-conversations)
   * [Method 2: Design Research](method-02-design-research)
   * [Method 3: Input Synthesis](method-03-input-synthesis)
3. Walk through the end-to-end manufacturing example in [Using DT Methods Together](using-together)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
