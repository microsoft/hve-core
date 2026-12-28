# Code Review Output Format

Code Review defines its review records and report layout once, in the consolidated `code-review` skill. Use these sources when you read a review closely or build tooling around one:

| Need                                                                               | Canonical Source                                                                                                                                             |
|------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Review folder, snapshot, review state, worker results, findings, and outcome rules | [`code-review/references/review-contract.md`](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/references/review-contract.md) |
| Standards criteria selection and citation rules                                    | [`code-review/references/standards.md`](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/references/standards.md)             |
| Layout of the rendered `review.md`                                                 | [`code-review/templates/review.md`](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/templates/review.md)                     |
| Human review and publication rules                                                 | [`code-review/references/delivery.md`](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/references/delivery.md)               |

## Where a Review Is Stored

Each review writes to its own folder at `.copilot-tracking/reviews/code-reviews/<date>/<review-id>/`. Snapshots under `snapshots/` are immutable. Code Review owns `review-state.json`, each worker owns its file under `results/`, and `review.md` belongs to you.

## Reading a Generated Report

| Section                     | What to Check                                                                                 |
|-----------------------------|-----------------------------------------------------------------------------------------------|
| Target and coverage         | Execution status, outcome, target revisions, and whether each area and work item completed    |
| Findings                    | Each finding's severity, vector pill, disposition, anchors, consequence, and suggested change |
| Context and limitations     | Blocking limitations, omitted content, discussion gaps, and worker observations               |
| PR comment draft            | PR and MR targets only: the proposed event and an unchecked posting checkbox                  |
| Disclaimer and human review | The canonical Code Review disclaimer and an unchecked human-review checkbox                   |

Read the outcome together with coverage. An `incomplete` review has no outcome. An empty Findings section means no findings within the completed scope, so check coverage before treating the change as clean.

## Standards Findings

The standards perspective has no separate report template. It writes to the shared Code Review worker result under the `functional` vector, and Code Review renders every active perspective into one `review.md`.

| Result Field                         | Standards Usage                                                                                      |
|--------------------------------------|------------------------------------------------------------------------------------------------------|
| `findings[].criterion`               | The applicable instruction or exact skill name, with the criterion applied                           |
| `findings[].claim` and `consequence` | The departure and why it matters (preference alone is not a finding)                                 |
| `findings[].anchors`                 | The captured changed lines the finding applies to                                                    |
| `findings[].remediation`             | The suggested change                                                                                 |
| `observations`                       | The criteria sources used, with name, location or origin label, and scope, plus unresolved conflicts |
| `coverage`                           | The files and hunks reviewed, or a not-applicable reason                                             |
| `limitations`                        | Missing or conflicting criteria and other evidence gaps                                              |

Severity is `Critical`, `High`, `Medium`, or `Low` and describes the consequence. A worker result carries no confidence scores and no verdict. Code Review sets the overall outcome after verifying each finding.

When no instructions or skills apply, the worker records standards evidence as unavailable so the gap stays visible rather than counting as a pass. Verified standards findings appear under Findings in `review.md`, and their criteria sources appear under Context and limitations. See [Language Skills](../agents/code-review/language-skills) for how criteria are selected.

## Editing and Publishing

* Edit `review.md` directly. Your edits are authoritative, and Code Review re-renders the file only while it still matches the last render, asking you to reconcile otherwise.
* Only a human checks the human-review or posting checkbox.
* Posting to a pull request needs your explicit confirmation of the target, event, and comments. See [Code Review](../agents/code-review/#publishing-to-a-pull-request) for the full sequence.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
