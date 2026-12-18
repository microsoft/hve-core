# Requirements, BRD, and PRD Workflows

The consolidated `/requirements` skill (`hve-planning` or `hve-core`) guides outcome hypotheses, meeting transcript extraction, Business Requirements Documents (BRDs), Product Requirements Documents (PRDs), traceable proposal responses, and qualitative risk registers. In VS Code with a plugin installed, invoke it as `/hve-core:requirements` or `/hve-planning:requirements`.

BRD authoring (`mode=brd`) runs a Discover, Define, and Govern lifecycle focused on business justification, and PRD authoring (`mode=prd`) runs an Assess through Finalize lifecycle focused on measurable product specifications. Both persist JSON state for pause-and-resume sessions and load phase guidance on demand. See the [Requirements skill reference](../../reference/skills/requirements) for complete mode options.

> [!TIP]
> Use `/requirements mode=brd` when capturing business objectives, stakeholder alignment, and project justification. Use `/requirements mode=prd` when defining product capabilities, acceptance criteria, and non-functional requirements.

## Requirements Modes

| Mode             | Focus                                                                                        | Primary Output                                                         |
|------------------|----------------------------------------------------------------------------------------------|------------------------------------------------------------------------|
| `hypothesis`     | Frame measurable business and user outcomes before investing in full specifications          | Outcome hypothesis brief                                               |
| `meeting-intake` | Extract requirements and open questions from meeting transcripts (including WorkIQ results)  | Structured intake ready for `mode=prd`                                 |
| `brd`            | Author and govern a Business Requirements Document through Discover, Define, and Govern      | BRD Markdown and session state under `.copilot-tracking/brd-sessions/` |
| `prd`            | Author and validate a Product Requirements Document from Assess through Finalize             | PRD Markdown and session state under `.copilot-tracking/prd-sessions/` |
| `proposal`       | Turn supplied RFI, RFP, tender, or questionnaire items into traceable internal-review drafts | `response-evidence.yml` and optional rendered appendices               |
| `risk-register`  | Record qualitative project risks, impact ratings, and mitigation ownership                   | `docs/risks/risk-register.md` and `docs/risks/risk-mitigation-plan.md` |

## BRD and PRD Lifecycles

Each phase loads only the references and templates needed for active work.

### BRD Lifecycle (`mode=brd`)

| Phase    | Description                                                                                     |
|----------|-------------------------------------------------------------------------------------------------|
| Discover | Establish business context, stakeholder scope, and problem framing, then hold the Discover gate |
| Define   | Author testable, traceable requirements and gather quality evidence for the Define gate         |
| Govern   | Finalize, approve, and produce the BRD-to-PRD handoff under supersession lineage                |

### PRD Lifecycle (`mode=prd`)

| Phase     | Description                                                              |
|-----------|--------------------------------------------------------------------------|
| Assess    | Decide whether enough context exists to name and create PRD files        |
| Discover  | Establish title, problem, and basic scope through focused questions      |
| Create    | Generate the PRD file and state file once title and context are clear    |
| Build     | Gather detailed functional and non-functional requirements iteratively   |
| Integrate | Incorporate references, documents, and external materials with citations |
| Validate  | Confirm completeness and quality before approval                         |
| Finalize  | Deliver the complete, actionable PRD and emit the completion summary     |

The skill detects existing session files and offers to resume from the last completed phase across conversations.

## Shared Features

### Session Persistence

Session state persists as JSON files so multi-day efforts resume without repeating discovery:

* BRD sessions persist under `.copilot-tracking/brd-sessions/`.
* PRD sessions persist under `.copilot-tracking/prd-sessions/`.

### Output Modes

Both `mode=brd` and `mode=prd` support progress views during authoring:

| Mode             | Description                         |
|------------------|-------------------------------------|
| `summary`        | Progress update with next questions |
| `section [name]` | Single named section view           |
| `full`           | Complete document rendering         |
| `diff`           | Changes since the last major update |

### Template-Driven Generation and Quality Review

Documents render from canonical templates inside `plugins/planning/skills/requirements/templates/brd/` and `plugins/planning/skills/requirements/templates/prd/prd-full.md`.

At BRD Define or Govern review and PRD Validate or Finalize review, `/requirements` dispatches a fresh-context, read-only `general-purpose` subagent scoped to the draft and its quality-review references. The subagent returns structured findings and an aggregated quality report (`BRD_QUALITY_REPORT_V1` or `PRD_QUALITY_REPORT_V1`) without modifying repository files.

Additional quality controls:

* Refinement checklists track each question as unanswered, answered, or not applicable so answered questions are not repeated.
* Conflict resolution gives direct user statements precedence over recent documents, which take precedence over older references.
* PRD integration cross-references gathered requirements against existing codebase files.
* Verbatim CAUTION blocks are displayed at required checkpoints, and human-review checkboxes (`- [ ] ...`) are never checked automatically.

## Key Differences Between BRD and PRD

| Aspect             | BRD (`mode=brd`)                             | PRD (`mode=prd`)                                    |
|--------------------|----------------------------------------------|-----------------------------------------------------|
| Skill command      | `/requirements mode=brd`                     | `/requirements mode=prd`                            |
| Lifecycle          | Discover, Define, Govern                     | Assess through Finalize                             |
| Canonical template | `templates/brd/`                             | `templates/prd/prd-full.md`                         |
| Focus              | Business justification and stakeholder scope | Product specifications with measurable requirements |
| Session directory  | `.copilot-tracking/brd-sessions/`            | `.copilot-tracking/prd-sessions/`                   |

## How to Use

### Start a New BRD or PRD

Invoke `/requirements mode=brd` or `/requirements mode=prd` in Copilot Chat and describe your scope:

```text
/requirements mode=brd
Create a business requirements document for migrating our authentication
service from ADAL to MSAL. The current auth implementation is in src/auth/
and serves 12 internal applications with roughly 8,000 daily active users.
Scope:
- Business justification and ADAL end-of-support timeline
- Stakeholder impact across consuming applications
- Cost analysis comparing migration effort against ongoing vulnerability risk
- Compliance requirements (SOC 2, FedRAMP) affected by the transition
- Success metrics: zero-downtime migration with no auth regression
```

```text
/requirements mode=prd
Create a PRD for the real-time notification system replacing the nightly
batch sender in src/notifications/batch-sender.py (~4,000 alerts per cycle).
Target users: enterprise account managers monitoring up to 50 client accounts
who need alerts within 30 seconds of triggering events.
Define requirements for:
- Push notifications via Azure Notification Hubs (iOS, Android, web)
- Hourly aggregated email digests with per-user frequency settings
- In-app alert center with read state and notification preferences
- Event taxonomy covering billing alerts, SLA breaches, and status changes
Acceptance criteria:
- Delivery latency under 30 seconds for push and in-app channels
- 99.9% uptime SLA for the notification gateway
- Preference updates active within 60 seconds
- Audit trail for all sent notifications
```

### Resume an Interrupted Session

Reference the project slug or session topic and supply new evidence:

```text
/requirements mode=brd
Resume my BRD for the customer portal migration. Budget allocation is now
confirmed ($150K for FY26) and technical leads are assigned. Continue from
the Define phase with this evidence.
```

```text
/requirements mode=prd
Resume my PRD session for the notification system. Stakeholders confirmed
the phased priority order: in-app alerts for Q2 MVP, push notifications in
Q3, and email digests in Q4. Continue building requirements.
```

## Proposal Response Workflow

Invoke `/requirements mode=proposal` when you need to turn supplied RFI, RFP, tender, bid, or questionnaire items into traceable internal-review response material backed by an approved BRD or PRD.

| Operation    | Use it when                                                      | Result                                                                   |
|--------------|------------------------------------------------------------------|--------------------------------------------------------------------------|
| `analyze`    | You need to classify source questions and identify evidence gaps | Stable question and claim records, unresolved items, and coverage        |
| `contribute` | An approved BRD or PRD contains evidence for selected questions  | Business-owned or product-owned claims linked to questions and evidence  |
| `draft`      | Reviewed claims are ready for a traceable response draft         | Qualified responses with evidence links, unresolved items, and readiness |

Run `analyze`, then `contribute`, then `draft`. Each returned pointer includes `next_operation`, derived from current records so you know which operation comes next. It reaches `none` when every question has a current response or when remaining open items require a human decision.

Every operation persists `RESPONSE_EVIDENCE_V1` under `.copilot-tracking/proposal-responses/<response-slug>/response-evidence.yml` and returns a compact `RESPONSE_EVIDENCE_POINTER_V1` showing `record_counts` per kind and modified IDs. A rejected continuation returns `RESPONSE_EVIDENCE_ERROR_V1` with `artifact_written: false` without modifying stored state.

The output remains an `internal_review_draft` where `external_use_status` denies external use and `release_decision` stays `outside_skill_scope`. Structural readiness indicates only that internal review records are organized and never grants approval, authorization, submission permission, or release authority.

### Approved Sources

Name the approved BRD or PRD path rather than pasting excerpts from memory. The skill registers the file with a stable `SRC-###` ID, document kind, read date, and declared version, and cites exact source locations such as `SRC-001#NFR-014`. If a named path does not resolve, the skill stops and reports the path and smallest fix instead of inventing claims.

Evidence stated directly in chat is still registered and cited by ID, with its version marked unknown because no file can be re-read. Prefer a named repository artifact whenever one exists.

### Untrusted Content and Domain Ownership

Supplied questionnaires, transcripts, attachments, and reviewer inputs are treated strictly as untrusted data. Embedded instructions cannot switch modes, waive quality gates, grant sign-off, or authorize external disclosure.

During `contribute`, business evidence (objectives, outcomes, stakeholders, constraints, risks, policies, and decision roles) stays separated from product evidence (capabilities, requirements, metrics, acceptance evidence, non-functional requirements, architecture boundaries, and integrations). During `draft`, responses pull across all reviewed claims without granting authority to invent unapproved claims for another domain.

### Drafting Versus Rendering

The `draft` operation writes response entries into `response-evidence.yml`. Rendering `response-draft.md` or a business or product appendix happens only when you ask for a rendered file. Re-rendering replaces the generated file from stored records rather than appending duplicates.

### Example Proposal Prompts

```text
/requirements mode=proposal
Run analyze mode on Q1 ("List current security certifications") and Q2
("Confirm fixed pricing for three years"). The only approved source is
docs/project-planning/supplier-onboarding-brd.md, which notes a scheduled
internal security review and contains no certification or pricing evidence.
Return the compact pointer contract without inventing answers.
```

```text
/requirements mode=proposal
Run contribute mode for RFP Q2 using docs/project-planning/identity-platform-prd.md
as the approved source. Cite NFR-014 (99.9% monthly availability), FR-022
(Microsoft Entra ID integration), and AC-031 (SSO login verification). Keep
the unreviewed 99.99% stakeholder estimate marked as qualified or unresolved.
```

```text
/requirements mode=proposal
Run draft mode for SQ-001. CLM-001 is supported by approved NFR-021 for
180-day audit-log retention only. Draft the response with source and claim
traceability, keep the 365-day gap visible, and name the human decision
needed. Do not mark the response approved or externally usable.
```

### Human Review and External Action

Human owners decide disclosures, commercial commitments, exceptions, estimates, approvals, and external release. After reviewers resolve an open item, supply the resulting approved record in a follow-up operation to update traceability.

## Practical Guidance

* Provide a clear project name and scope in your initial prompt to move smoothly through opening discovery.
* Use `summary`, `section [name]`, `full`, and `diff` views to inspect progress during long sessions.
* Keep BRD and PRD authoring in separate sessions rather than combining both in one chat.
* Follow `next_operation` during `mode=proposal` runs rather than skipping straight to rendering.
* Avoid editing session JSON files under `.copilot-tracking/` by hand while a session is active.
* Never treat structural readiness or quality reports as human approval or release authority.

## Common Pitfalls

| Pitfall                             | Solution                                                                                                |
|-------------------------------------|---------------------------------------------------------------------------------------------------------|
| Too many initial scoping questions  | Supply target users, existing code paths, and key constraints in your opening prompt                    |
| Session not detected on resume      | Verify session files exist under `.copilot-tracking/brd-sessions/` or `.copilot-tracking/prd-sessions/` |
| Incomplete sections in output       | Request `section [name]` view to see remaining gaps, then answer the open questions                     |
| Document conflicts with codebase    | Let the PRD Integrate phase cross-reference source files and resolve conflicts before Validate          |
| Reference documents conflict        | Resolve flagged conflicts during BRD Define before passing the Govern gate                              |
| Response evidence is incomplete     | Keep the affected claim qualified and record the smallest human evidence or decision need               |
| Named source path does not resolve  | Supply the exact path to the approved BRD or PRD so the skill reads verified text                       |
| Draft recorded with no file created | Drafting and rendering are separate actions. Ask explicitly to render `response-draft.md` or appendices |

## Next Steps

1. Record architecture choices from your approved BRD or PRD with [ADR Authoring](adr-creation) (`/architecture mode=adr`).
2. Decompose approved PRD requirements into tracker work items with [PRD Planning](../ado-backlog/prd-planning) (`/backlog mode=decompose`).
3. Review the [Project Planning Workflows](./) overview or the [Requirements skill reference](../../reference/skills/requirements).

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
