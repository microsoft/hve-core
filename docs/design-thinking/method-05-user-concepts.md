# Method 5: User Concepts

## What This Method Does

Method 5 turns the converged themes from Method 4 into structured concept descriptions stakeholders can evaluate. Ask someone outside the team to explain each concept after 30 seconds, and have stakeholders assess demand (desirability), feasibility, and cost or business viability.

Clear concepts surface value, constraints, and trade-offs before you commit time to prototyping.

## When to Use

* After completing Brainstorming (Method 4) with 3 to 5 converged solution themes
* When ideas need structure, specificity, and stakeholder-ready articulation
* When the team needs to evaluate trade-offs across desirability, feasibility, and viability before prototyping
* Before committing resources to Low-Fidelity Prototypes (Method 6)

## Space Context

Method 5 sits between idea generation (Method 4) and Low-Fidelity Prototypes (Method 6) in the Solution Space. Giving each theme enough definition to evaluate determines which prototypes get built.

> [!NOTE]
> Ask someone outside the team to explain each concept after 30 seconds. Simplify or split unclear concepts before moving to prototyping.

## Key Activities

* Concept articulation: Describe each theme with its core value, target user, key interaction pattern, and primary constraint trade-offs.
* Desirability, feasibility, and viability evaluation: Have stakeholders assess demand (desirability), technical feasibility, and cost or business viability against validated user needs and frozen constraints.
* 30-second comprehension test: Ask someone outside the team to explain each concept after reading it for 30 seconds, then simplify or split unclear concepts.
* Silent Review sequence: Have stakeholders assess demand, feasibility, and cost independently before group discussion so the loudest voice does not anchor the group.
* Concept comparison: Compare ratings and decide which concepts advance, merge, or pause. Record why you set ideas aside.

## How to Start

Take the converged themes from Method 4 and develop each into a structured concept. Focus on clarity and specificity rather than visual presentation.

Use this prompt with `/design-thinking mode=coach` to develop a concept:

```text
/design-thinking mode=coach method=5
Our brainstorming produced a theme around [theme description]. The target users are
[user group] working in [environment] with these constraints: [key constraints].
Help me articulate this as a structured concept covering: value proposition,
target user, key interaction, and constraint trade-offs.
```

When articulating concepts:

* Lead with the user need the concept addresses rather than the technology it uses
* Be specific about trade-offs: what does this concept sacrifice to achieve its primary value?
* Keep descriptions concise enough for the 30-second comprehension test
* Include constraint interactions, especially how the concept handles frozen constraints

## Expected Outputs

* Structured concept descriptions (`concepts.yml`) with value propositions, target users, and interaction patterns
* Desirability, feasibility, and viability ratings for each concept
* Comparison matrix ranking concepts across desirability, feasibility, and viability
* Stakeholder feedback from Silent Review sessions
* Advancement decisions with rationale for each concept (advance, merge, or set aside)

## Quality Checks

* Each concept passes the 30-second comprehension test
* Evaluation covers desirability, feasibility, and viability with specific evidence
* Concepts trace back to validated user needs from the Problem Space
* Silent Review was conducted independently before group discussion to prevent anchoring bias
* Set-aside ideas record why they were not advanced

## Next Method

Once stakeholders agree which concepts to test and you have recorded why other ideas were set aside, proceed to [Method 6: Low-Fidelity Prototypes](method-06-lofi-prototypes).

## Related Resources

* [Method 4: Brainstorming](method-04-brainstorming)
* [Method 6: Low-Fidelity Prototypes](method-06-lofi-prototypes)
* [Design Thinking Overview](./)

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
