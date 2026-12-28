---
description: "Core RCA record schemas, hypothesis-test investigation loop, completion criteria, and Set A / Set B Sections 1 through 8 output contract for the investigation skill."
---

# Root Cause Analysis Workflow and Output Contract

Read this reference when running `mode=rca` (default) or when applying the Root-Cause Completion Gate criteria and Set A / Set B authority in `mode=postmortem`. Follow the safety, untrusted-content, cost, approval-ledger, and subagent dispatch rules in [SKILL.md](../SKILL.md).

## Investigation Records

Use stable IDs, preserve canonical identifiers verbatim, and write `Unavailable - <reason>` for missing fields.

| Record Type        | Required Fields                                                                                                                                                |
|--------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Investigation`    | ID, purpose, verified vs reported failure, scope, host mode, ledger, tool snapshot, loop budget, domain review                                                 |
| `Source S-nnn`     | Locator, tool, schema, residency, UTC coverage, event-time, sampling/lag, upstream lineage, access gaps                                                        |
| `Hypothesis H-nnn` | Target, mechanism, predictions, disproof criteria, `E-nnn`, disposition (`Proposed\|Testing\|Supported\|Disproved\|Unresolved`), confidence, parent ID         |
| `Test T-nnn`       | `H-nnn`, pre-registered criteria, redacted query/params, UTC window, control, `A-nnn`/SRE basis, status (`Planned\|Executed\|Failed\|Blocked`), result locator |
| `Evidence E-nnn`   | Locator, origin (`Primary source` or verified historical claim), `T-nnn`, timestamps, observation vs interpretation, reliability, redaction notices            |
| `Likelihood L-nnn` | `H-nnn`, `E-nnn`, class (`Exploratory\|Confirmatory`), five-band relevance, rationale, provenance, confidence, permitted use                                   |

## Investigation Hypothesis-Test Loop

1. Establish failure and evidence. Normalize inputs (accept empty sets), build an `Observed` vs `Inferred` timeline, verify onset alignment, justified comparison windows, sample-selection independence, and source coverage, declare a loop budget (`Unspecified` checkpoints each cycle), inspect schemas, and map upstream lineage to avoid double-counting derived views. Record an explicit evidence gap rather than attributing a whole-window anomaly, pre-onset excerpt, or failed collection to the incident.
2. Form falsifiable hypotheses. Propose at least two plausible mechanisms when alternatives exist, including measurement artifacts, with predictions and disproof criteria. Rank discriminating tests and link successor IDs on revision.
3. Execute the smallest discriminating test. Pre-register criteria in `T-nnn`. Use controls, baselines, onset-aligned UTC windows, deployed history, and server-side aggregation. Parameterize untrusted literals and validate identifiers against the live schema. Verify `A-nnn` approvals live (fail closed whenever principal, authority, source record, exact argument match, expiry, or remaining call count cannot be verified), invoke approved tools, mark `Blocked` if unavailable, and never fabricate results. Zero rows refute a hypothesis only when query validity and coverage are verified.
4. Evaluate evidence, run statistical cohort tests when applicable, and score causal likelihood.
   * Assign unique `E-nnn` IDs (or non-overlapping starting IDs/ranges for parallel `Investigation Evidence Collector` runs) before dispatching causal scoring so collector candidates never collide on `E-CAND-01`.
   * Before loading [references/statistical-testing.md](statistical-testing.md), confirm the pre-statistics checklist: complete invocation envelope, input-table locator with SHA-256 hash, and approved statistical runtime authority. Pre-register the significance threshold (default `p <= 0.05`), direction, and family size before inspecting outcomes. Compute Holm-Bonferroni corrections inside the approved statistical runtime only, with no mental arithmetic and no package installs.
   * Classify every `H-nnn`/`E-nnn` pair as `Exploratory` (evidence that shaped the hypothesis or test) or `Confirmatory` (held-out window, new collection, control, and pre-fixed prediction). Supporting exploratory evidence refines hypotheses and tests only. It never raises confidence, promotes a disposition, or satisfies the completion gate. Contradicting exploratory evidence lowers confidence or contributes to `Disproved` only under verified coverage, logical incompatibility, and selection independence.
   * Dispatch a fresh `general-purpose` subagent on `references/causal-likelihood.md` (passing the exact absolute path `<Base directory>/references/causal-likelihood.md` per [SKILL.md](../SKILL.md) and withholding all statistical results) for each valid pair to produce `L-nnn`. If a reference, collector, or scoring subagent is unavailable, record `Blocked` or mark missing causal scores `Unassessed` and never treat a skipped assessment as support. Preserve logical contradictions even when statistics favor `H`. Continue looping while a materially new test and loop budget remain.
5. Apply the Root-Cause Completion Gate (in both `mode=rca` and `mode=postmortem`). Mark Finding status `Ready for human sign-off` with Stop state `Paused` and Completion gate `Pass` only when every criterion below passes:
   * Criterion (a): covers the verified failure, onset alignment, scope, and controls.
   * Criterion (b): each material causal link has mechanism evidence plus an executed discriminating test or control.
   * Criterion (c): predictions hold under verified coverage, and plausible alternatives are excluded or incorporated.
   * Criterion (d): no unresolved material contradiction or coverage gap remains.
   * Criterion (e): identifies an actionable system condition with counterfactual scope.
   * Criterion (f): every claim is traceable to primary locators and reproducible.
   When any criterion is not met, record Completion gate `Not met` and Finding status `Not established`, keep unverified causes in Set B, and apply non-complete stop-state precedence (`Blocked`, `Provisional`, or `Inconclusive`, or `Paused` only when awaiting an explicit decision on a blocker or next step rather than sign-off). Mark `Complete` only after every criterion passes and qualified human sign-off with AI-assisted disclosure is recorded. Separate Trigger, Root cause, Contributing factor, and Detection/response gap.
6. Recommend cause-linked actions. Map Containment (with expiry), Corrective, and Preventive actions strictly to Set A findings or separately evidenced control gaps. Set B justifies only bounded tests, observation, or reversible containment. Use `Decision required` for unknowns. Never apply fixes inside read-only RCA.

## Output Contract: Set A and Set B

For `mode=triage`, follow [references/operational-triage.md](operational-triage.md). For `mode=postmortem`, apply the completion-gate criteria and Set A / Set B authority from this reference, prefer an approved organization postmortem template when supplied, and fall back to [assets/templates/rca-template.md](../assets/templates/rca-template.md). On RCA completion or stop, emit sections 1 through 8 in order.

### 1. Status and Finding (Set A then Set B)

```text
Set A - Evidence-supported finding:
* Finding status: Complete | Ready for human sign-off | Not established
* Stop state: <Complete, Provisional, Inconclusive, Blocked, or Paused>
* Root-cause target: <canonical identifier, Not applicable, or Unassessed>
* Fault or mechanism: <supported mechanism or Unassessed>
* Confidence: <High, Medium, Low, or None>
* Tested hypothesis: <H-nnn or None>
* Completion gate: <Pass or Not met>
* Human sign-off: <Recorded or Pending>

Set B - Leading unverified hypothesis:
* Candidate target: <canonical identifier, Not applicable, or No defensible candidate>
* Candidate mechanism: <mechanism or Unassessed>
* Evidence direction: <supports, contradicts, mixed, neutral, or Unassessed>
* Evidence class: <Exploratory, Confirmatory, or Mixed>
* Working confidence: <Medium or Low>
* Supporting evidence: <E-nnn IDs or None>
* Contradicting evidence: <E-nnn IDs or None observed>
* Strongest alternative: <H-nnn or None identified>
* Missing confirmation: <exact evidence gap>
* Next discriminating test: <exact bounded test>
* Permitted use: Investigation planning only
```

Set B never satisfies Set A, changes a disposition, or satisfies the completion gate. Follow Set B with this verbatim warning:

> This is an evidence-informed working hypothesis, not a verified root cause. Use it to prioritize further investigation and low-risk validation. Do not use it by itself for incident closure, irreversible remediation, compliance conclusions, or attribution of responsibility.

### 2 through 8. Required Report Sections

| Section | Title                       | Required Content                                                                                                                                                                                                                                                                                                                |
|---------|-----------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| 2       | Source Coverage             | Table `Source \| Coverage \| Gaps` listing every `S-nnn` and any `Inaccessible` source                                                                                                                                                                                                                                          |
| 3       | Hypotheses Tested           | `H-nnn` summaries, Confirmatory table (`Hypothesis \| Evidence \| Groups (n) \| Direction \| Adjusted p-value or N/A \| Causal likelihood \| Reasoning confidence` with threshold and family count), and Exploratory table (`Hypothesis \| Evidence \| Why exploratory \| Direction \| Causal likelihood \| Next confirmation`) |
| 4       | Executed Tests and Evidence | Redacted queries and parameters, primary locators, expected vs actual observations, and statuses (`Planned\|Executed\|Failed\|Blocked`)                                                                                                                                                                                         |
| 5       | Causal Account and Gate     | Trigger, root causes, contributing factors, control gaps, counterfactuals, alternatives evaluated, and `Pass` or `Not met` for criteria (a) through (f)                                                                                                                                                                         |
| 6       | Actions and Open Decisions  | Set A and control-gap actions, role owners, containment expiry, and conditional `Decision required` items                                                                                                                                                                                                                       |
| 7       | Authorization and Audit     | Approval ledger locator, call counts, historical provenance boundaries, and material exceptions only                                                                                                                                                                                                                            |
| 8       | Resume Checkpoint           | For any non-`Complete` stop state, the exact next discriminating test, missing prerequisite, and isolated checkpoint storage path                                                                                                                                                                                               |
