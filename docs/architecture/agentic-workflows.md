---
title: Agentic Workflows
description: End-to-end process flow for AI-driven issue triage, implementation, and review workflows in hve-core
author: HVE Core Team
ms.date: 2026-12-15
ms.topic: concept
sidebar_position: 4
keywords:
  - agentic workflows
  - issue triage
  - automated implementation
  - pr review
  - github copilot
  - process flow
---

hve-core uses GitHub Agentic Workflows to support the journey from issue creation and backlog grooming through implementation, code review, dependency review, documentation drift detection, demo material authoring, and VEX drafting. Eight workflows connect repository agents and consolidated skills through labels, pull requests, comments, GitHub events, schedules, and manual slash commands.

> [!NOTE]
> GitHub Agentic Workflows is an experimental/beta feature. The workflows described here represent hve-core's early experiments with the technology and may evolve as the platform matures.

## End-to-End Process Flow

```mermaid
flowchart TD
    accTitle: Issue Triage and Pull Request Review Workflow
    accDescr: Issue triage routes qualifying issues into implementation. Opened pull requests pass through automated review outcomes, revision loops when needed, and human review before merge.
    subgraph TRIGGER["Issue Created or Labeled"]
        A["New issue opened<br/>or labeled needs-triage"]
    end

    subgraph TRIAGE["Issue Triage Workflow"]
        B["Read issue title, body,<br/>and template metadata"]
        C["Classify by type<br/>and component"]
        D["Detect duplicates<br/>via keyword search"]
        E["Assess issue quality"]
        H{"Passes all<br/>agent-ready criteria?"}
        I["Apply labels,<br/>remove needs-triage"]
        J["Add agent-ready label"]
        K["Leave for human<br/>review"]
    end

    subgraph IMPLEMENT["Issue Implementation Workflow"]
        L["Read issue and<br/>acceptance criteria"]
        M["Research codebase:<br/>files, patterns, conventions"]
        N["Plan minimal<br/>change set"]
        O["Implement changes"]
        P["Verify against<br/>acceptance criteria"]
        Q["Open pull request<br/>referencing the issue"]
    end

    subgraph REVIEW["PR Review Workflow"]
        R["User with admin, maintainer,<br/>or write access posts /review"]
        S["Analyze diff against<br/>coding standards"]
        T["Check conventions,<br/>security, quality"]
        U{"Review outcome?"}
        V["Add review-passed label"]
        W["Request changes and add<br/>needs-revision label"]
        Y["Submit COMMENT<br/>without an outcome label"]
        Z["Convert to draft, request changes,<br/>and add needs-revision label"]
        AA["Author addresses findings<br/>and pushes fixes"]
    end

    subgraph HUMAN["Human Review"]
        X["Maintainer reviews<br/>and merges"]
    end

    A --> B
    B --> C
    C --> D
    D --> E
    E --> H
    H -- Yes --> I
    I --> J
    H -- No --> I
    I --> K
    J --> L
    L --> M
    M --> N
    N --> O
    O --> P
    P --> Q
    Q -->|"Manual /review"| R
    R --> S
    S --> T
    T --> U
    U -- Clean --> V
    V --> X
    U -- "Blocking non-maintainer findings" --> W
    U -- "Five or more critical non-maintainer findings" --> Z
    U -- "Advisory or non-blocking findings" --> Y
    Y --> X
    W --> AA
    Z --> AA
    AA -->|"New /review"| R
```

## Workflow Details

| Workflow                   | Trigger                                                                                                    | Execution Owner                                                                                                                                                                  | Key Actions                                                                                                                                                                                                                                                                       |
|----------------------------|------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Issue Triage               | Issue opened or labeled `needs-triage`                                                                     | [Issue Triage Agent](https://github.com/microsoft/hve-core/blob/main/.github/agents/issue-triage.agent.md)                                                                       | Classify, detect duplicates, assess quality, label, and evaluate readiness                                                                                                                                                                                                        |
| Backlog Grooming           | Called per bounded shard via `workflow_call` from the backlog grooming orchestrator                        | [Backlog Grooming Agent](https://github.com/microsoft/hve-core/blob/main/.github/agents/backlog-grooming.agent.md)                                                               | Assess open non-PR issue cohorts and emit immutable advisory result artifacts without mutating candidate issues                                                                                                                                                                   |
| Issue Implementation       | Issue labeled `agent-ready`                                                                                | Workflow-owned procedure in [`.github/workflows/issue-implement.md`](https://github.com/microsoft/hve-core/blob/main/.github/workflows/issue-implement.md)                       | Research codebase, plan changes, implement, and open PR                                                                                                                                                                                                                           |
| PR Review                  | User with admin, maintainer, or write access posts `/review` in a PR conversation or inline review comment | Workflow-owned procedure that activates the [`code-review` skill](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/SKILL.md) in host-managed mode | Add `review-passed` for clean reviews, request changes and add `needs-revision` for blocking non-maintainer findings, convert non-maintainer PRs to draft for five or more critical findings, or submit `COMMENT` without an outcome label for advisory and non-blocking findings |
| Dependabot PR Review       | Dependabot PR opened or updated                                                                            | Workflow-owned procedure in [`.github/workflows/dependency-pr-review.md`](https://github.com/microsoft/hve-core/blob/main/.github/workflows/dependency-pr-review.md)             | Validate licensing, SHA pinning, and environment sync, post `COMMENT` or `REQUEST_CHANGES`, and leave approval and merge to humans                                                                                                                                                |
| Documentation Update Check | Push to main                                                                                               | [`documentation` skill](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/documentation/SKILL.md) (`mode=drift`)                                           | Map code changes to docs and flag stale documentation for follow-up                                                                                                                                                                                                               |
| Demo Material Author       | Weekly schedule or manual dispatch (skipped when no level's pinned sources changed)                        | Workflow-owned procedure in [`.github/workflows/demo-material-author.md`](https://github.com/microsoft/hve-core/blob/main/.github/workflows/demo-material-author.md)             | Refresh L100 to L400 demo slide content when pinned sources change since the latest render                                                                                                                                                                                        |
| VEX Draft                  | `workflow_dispatch` from VEX Detection after a successful default-branch scan, or manual dispatch          | [`supply-chain` skill](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/supply-chain/SKILL.md) (`mode=vex`)                                       | Enrich CVEs, analyze reachability, and open one PR with OpenVEX draft statements for human review                                                                                                                                                                                 |

> [!TIP]
> The triage agent classifies issues, applies type, area, and priority labels, detects duplicates, assesses quality, and marks qualifying issues `agent-ready`. It does not create sub-issues, close issues, assign users, or modify issue titles.

<!-- markdownlint-disable-next-line MD028 -->

> [!NOTE]
> The implementation agent keeps PRs small and focused. If the issue is ambiguous or too large, it posts a comment requesting clarification instead of guessing.

<!-- markdownlint-disable-next-line MD028 -->

> [!NOTE]
> **Maintainer advisory mode.** When the PR author is a `MEMBER`, `OWNER`, or `COLLABORATOR`, the PR Review workflow switches to advisory mode: it posts a `COMMENT` review prefixed with "Advisory review …", never uses `REQUEST_CHANGES`, does not add the `needs-revision` label, and does not convert the PR to draft.

## Workflow Configuration

These eight workflows are defined as GitHub Agentic Workflow markdown files under `.github/workflows/` and compiled to lock files using `gh aw compile`:

| Workflow File             | Lock File                       | Trigger                                                                      | Execution Owner                      |
|---------------------------|---------------------------------|------------------------------------------------------------------------------|--------------------------------------|
| `issue-triage.md`         | `issue-triage.lock.yml`         | Issue opened or labeled `needs-triage`                                       | Issue Triage Agent                   |
| `backlog-groom.md`        | `backlog-groom.lock.yml`        | Called per shard via `workflow_call` from backlog grooming orchestrator      | Backlog Grooming Agent               |
| `issue-implement.md`      | `issue-implement.lock.yml`      | Issue labeled `agent-ready`                                                  | Workflow-owned procedure             |
| `pr-review.md`            | `pr-review.lock.yml`            | User with admin, maintainer, or write access posts `/review` in a PR comment | `code-review` skill (host-managed)   |
| `dependency-pr-review.md` | `dependency-pr-review.lock.yml` | Dependabot PR opened or updated                                              | Workflow-owned procedure             |
| `doc-update-check.md`     | `doc-update-check.lock.yml`     | Push to main                                                                 | `documentation` skill (`mode=drift`) |
| `demo-material-author.md` | `demo-material-author.lock.yml` | Weekly schedule + dispatch, skipped when no level's sources changed          | Workflow-owned procedure             |
| `vex-draft.md`            | `vex-draft.lock.yml`            | Dispatched by VEX Detection, or manual dispatch                              | `supply-chain` skill (`mode=vex`)    |

Each workflow file declares permissions, safe output limits, and activation guards that prevent unintended execution.

### Lock File Ownership

The `*.lock.yml` files under `.github/workflows/` are generated outputs of `gh aw compile`. Editing them directly is not supported: the next compile overwrites the change. Edit the source `.md` workflow instead, then recompile.

For backlog grooming, use the repository entrypoint instead of calling the compiler directly:

```powershell
pwsh -NoProfile -File scripts/agentic-workflows/Compile-BacklogGroomWorkflow.ps1
```

It invokes gh-aw v1.2.2 with pinned action mode, then binds activation checkout
to its default event repository/commit after validating that the executing workflow
SHA equals that event SHA. This enforces the required same-commit `$/` self-repository caller;
same-repository cross-ref calls fail closed. Runtime paths use toolkit serialization.
It validates the two generated step shapes and restores the previous lock bytes
if compilation or hardening fails. This adapter is necessary because the pinned
compiler has no replacement hook for those steps; do not hand-edit the lock.

Because these files are generated, Dependabot is configured to leave them alone. `.github/dependabot.yml` excludes the `.github/workflows/*.lock.yml` path and the `github/gh-aw-actions/*` action family, so action bumps inside a lock file never arrive as a pull request.

### Upgrading gh-aw

The `gh-aw-actions` version is tied to the `gh aw` compiler release, not set independently, and Dependabot does not manage it. Compiling with `--action-tag vX.Y.Z` resolves each `github/gh-aw-actions/*` reference through `.github/aw/actions-lock.json` to its commit SHA and writes a `# vX.Y.Z` version comment.

Compiler settings that keep the generated workflows within repository policy live in source, not in the lock files:

* Every source sets `runs-on` and `runs-on-slim` to a dated runner label, and `safe-outputs.threat-detection.runs-on` for workflows with threat detection. Custom jobs set their own `runs-on`.
* Every source sets `runtimes.node.version` to the `.node-version` value.
* `.github/workflows/aw.json` sets the `agentics-maintenance.yml` runner (`maintenance.runs_on`), turns off its unused safe-output replay job (`maintenance.disabled_jobs`), remaps `actions/github-script@v9` to the exact `v9.0.0` release (`action_pins`), and pins the MCP gateway and MCP server images by digest (`container_pins`).

To upgrade:

1. Download the target release's `linux-amd64` asset and `checksums.txt`, and confirm the binary's SHA-256 matches.
2. Update the `gh-aw` entry (version and per-architecture checksums from `checksums.txt`) and the `gh-aw-firewall` entry (version and image digests) in `scripts/security/tool-checksums.json`. Confirm each image digest against the registry.
3. Review and update `scripts/agentic-workflows/Compile-BacklogGroomWorkflow.ps1` and its fixtures for the new compiler version and generated shapes. Recompile every workflow: `gh aw compile --action-mode action --action-tag vX.Y.Z`, then run the backlog entrypoint to apply its required hardening.
4. Update the `container_pins` keys in `aw.json` when the compiler moves to new MCP gateway or MCP server image tags, then recompile.
5. Run `npm run lint:workflow-runner`, `npm run lint:tool-version-consistency`, `npm run lint:dependency-pinning`, `npm run lint:action-pin-provenance`, and `npm run lint:zizmor`. Findings the compiler cannot avoid are recorded as `generated-code` exceptions with an upstream issue.
6. Commit `.github/aw/actions-lock.json`, `aw.json`, `tool-checksums.json`, the regenerated lock files, and `agentics-maintenance.yml` together.

Because the pinned version is version-locked to the compiler that produces the lock files, the bump and the recompile belong in the same change.

## Label-Driven Handoffs

Labels coordinate automated issue stages and review outcomes. A `/review`
comment from a user with admin, maintainer, or write access starts the PR
Review workflow after a pull request opens:

```mermaid
stateDiagram-v2
    accTitle: Issue Lifecycle and Label State Machine
    accDescr: Issues move from triage and classification into agent implementation, pull request review, revision or approval outcomes, and final merge.
    [*] --> needs_triage: Issue opened
    needs_triage --> classified: Triage removes needs-triage,<br/>adds type + component labels
    classified --> agent_ready: Triage adds agent-ready<br/>(if criteria met)
    classified --> human_review: Criteria not met,<br/>awaits human labeling
    agent_ready --> pr_opened: Implementation agent<br/>opens PR
    pr_opened --> review_requested: User with admin, maintainer,<br/>or write access invokes /review
    review_requested --> review_passed: Checks pass,<br/>review-passed added
    review_requested --> needs_revision: Blocking non-maintainer findings,<br/>needs-revision added
    review_requested --> draft_revision: Five or more critical non-maintainer findings,<br/>draft + needs-revision
    review_requested --> comment_only: Advisory or non-blocking findings,<br/>COMMENT only
    comment_only --> pr_opened: PR remains open
    needs_revision --> pr_opened: Author pushes fixes
    draft_revision --> pr_opened: Author pushes fixes
    review_passed --> merged: Maintainer merges
    merged --> [*]
```

## Interactive Agent Workflows

Beyond the repository-hosted GitHub workflows, hve-core provides interactive
agents invoked through VS Code Copilot Chat. These agents support the manual
side of the development lifecycle.

### RPI Orchestration

The [`rpi` skill](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/rpi/SKILL.md) (`/rpi`) coordinates Research, Plan, Implement, Review, and Follow-up across consolidated workflow phases:

| Phase       | Responsibility                                                         |
|-------------|------------------------------------------------------------------------|
| `research`  | Closes demonstrated evidence gaps and produces research evidence       |
| `plan`      | Creates a marker-addressed task-centered plan and independent critique |
| `implement` | Executes approved work and records changes, amendments, and validation |
| `review`    | Reconciles evidence, records findings, and routes the next action      |

The phases coordinate through durable artifacts stored in `.copilot-tracking/`.

### Prompt Engineering

The `hve-builder` skill uses one lifecycle for agents, prompts, instructions, subagents, and skills:

1. Resolve mode, targets, write boundary, architecture, and applicable conventions
2. Author or perform read-only review according to the selected mode
3. Complete known edits and local validation, then run a review pass against the requirements catalog and review rubric
4. In a mutating mode, batch required in-scope corrections in the main agent, rerun affected checks, and close the corrected findings with a targeted re-review; stop on advisory-only polish or unsupported repetition
5. Keep known target files and caller-supplied canonical references as bounded lifecycle reads; activate `/rpi` research for open-ended exploration and decision-critical research
6. Resolve one overall outcome from the delivered candidate's validation and review evidence

By default, the main agent dispatches a standard read-only fresh-context subagent against the canonical files and `git diff`, returning severity-graded findings as suggestions for the main agent to verify before recording. The lifecycle lead keeps bounded authoring and local validation in the current context rather than creating a worker turn for each stage.

### Security Review

The [`security` skill](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/security/SKILL.md) orchestrates security planning, threat modeling, and review through guard-isolated subagents (`security-assessor`, `security-verifier`). It supports audit, diff, and plan modes across OWASP and Secure by Design frameworks.

### Code Review

The [`code-review` skill](https://github.com/microsoft/hve-core/blob/main/plugins/base/skills/code-review/SKILL.md) (`/code-review`) reviews a pull request, branch comparison, commit, local changes, or selected code against one immutable snapshot, using the functional, standards, accessibility, security, and readiness perspectives, and writes a report you can edit before anything is posted.
Sweep mode continues after a compact scope summary, and guided mode waits for your choices.

The PR Review workflow activates the same skill in host-managed, non-interactive mode with the `full` perspectives at `basic` depth. It reviews inline without subagents, and the workflow owns the review output. See the [Code Review documentation](../agents/code-review/) for both paths.

### Documentation Operations

The [`documentation` skill](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/documentation/SKILL.md) coordinates documentation audit, drift, authoring, and validation work through its four modes, covering style compliance, accuracy against implementation, and coverage gaps.

### Backlog Management

The [`backlog` skill](https://github.com/microsoft/hve-core/blob/main/plugins/delivery/skills/backlog/SKILL.md) resolves the backing tracker at runtime and coordinates work discovery, triage, sprint planning, assigned-work retrieval, PRD-to-hierarchy functional planning, task planning, and execution across Azure DevOps, GitHub, and Jira.
Its planning modes are read-only and produce reviewed handoffs, and a separate execution pass applies those handoffs under a three-tier autonomy model with dry-run preview.

### Project Planning

Three consolidated skills cover upstream planning activities:

| Skill                                                                                                           | Purpose                                                                          |
|-----------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------|
| [`requirements`](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/requirements/SKILL.md) | BRDs, PRDs, outcome hypotheses, meeting intake, proposals, and risk registers    |
| [`architecture`](https://github.com/microsoft/hve-core/blob/main/plugins/planning/skills/architecture/SKILL.md) | ADRs, Well-Architected reviews, C4 and IaC diagrams, SLOs, ISA-95, and telemetry |
| [`security`](https://github.com/microsoft/hve-core/blob/main/plugins/trust-and-safety/skills/security/SKILL.md) | STRIDE threat modeling, TM7 generation, security planning, and framework reviews |

## How It All Connects

```mermaid
flowchart LR
    accTitle: Hosted Workflows and Interactive Agent Integration
    accDescr: Repository-hosted workflows coordinate through events and labels while interactive agents share instructions, skills, and tracking artifacts across the development lifecycle.
    subgraph HOSTED["Repository-Hosted Workflows"]
        direction TB
        TRIAGE["Issue Triage<br/><i>event-driven</i>"]
        IMPL["Issue Implementation<br/><i>event-driven</i>"]
        REVIEW["PR Review<br/><i>manual /review</i>"]
        DEPEND["Dependabot PR Review<br/><i>event-driven</i>"]
        DOCS["Doc Update Check<br/><i>event-driven</i>"]
        VEX_DETECT["VEX Detection<br/><i>scheduled scan</i>"]
        VEX_DRAFT["VEX Draft<br/><i>dispatched</i>"]
        TRIAGE -- "agent-ready label" --> IMPL
        IMPL -- "opens PR; user with required access invokes /review" --> REVIEW
        VEX_DETECT -- "untriaged CVEs" --> VEX_DRAFT
    end

    subgraph INTERACTIVE["Interactive Agents"]
        direction TB
        RPI["RPI Orchestration"]
        HB["HVE Builder"]
        SR["Security Reviewer"]
        CR["Code Review"]
        DOC["Documentation"]
        BM["Backlog Manager"]
        PP["Project Planning"]
    end

    subgraph ARTIFACTS["Shared Artifacts"]
        direction TB
        INST["Instructions<br/>.github/instructions/"]
        TRACK[".copilot-tracking/<br/>plans, research, changes"]
        LABELS["GitHub Labels<br/>and Milestones"]
    end

    HOSTED --> INST
    INTERACTIVE --> INST
    RPI --> TRACK
    BM --> LABELS
    TRIAGE --> LABELS
```

The repository-hosted workflows and interactive agents share instruction files for consistent coding standards. Interactive agents produce tracking artifacts that inform implementation. Repository-hosted workflows coordinate through labels, pull requests, comments, GitHub events, and manual slash commands, while interactive agents coordinate through `.copilot-tracking/` files.

---

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
