---
name: security
description: "Application security planning, STRIDE threat modeling, TM7 generation, OWASP Threat Dragon export, plan-drift correlation, defensive framework reviews, and GitHub code-scanning alert triage. Invoke only when the user clearly requests a security plan, threat model, defensive security review, or alert triage; do not load during routine coding or debugging."
argument-hint: "[mode=planning|review|drift|tm7|threat-dragon|code-scanning] [scope=...]"
license: MIT AND CC-BY-4.0 AND CC-BY-SA-4.0 AND OGL-UK-3.0 AND Apache-2.0
compatibility: "TM7 and Threat Dragon generation require Python 3.11+ and uv; native TM7 visual feedback requires Windows with Microsoft Threat Modeling Tool 7.3.51110.1. Code scanning requires pwsh 7+ and authenticated gh CLI (or bash + jq)."
user-invocable: true
metadata:
  authors: "microsoft/hve-core"
  spec_version: "1.0"
  last_updated: "2026-12-18"
---

# Security

Consolidated security skill covering conversational **planning**, codebase/diff/plan **review**, security-plan **drift** correlation, **TM7** threat-model generation, OWASP **Threat Dragon** export, and GitHub **code-scanning** alert retrieval.

Read **only** the references for the active mode. Never bulk-load framework directories.

## Disclaimers

Before full planning, drift, TM7, Threat Dragon, or review output, load [references/disclaimers.md](references/disclaimers.md) and display the matching CAUTION block verbatim (`## Security Planning` for planning/drift/TM7/Threat Dragon; `## Security-Review` for code/architecture reviews). Never mark human-review checkboxes (`- [ ]`) as checked.

## Mode Router

| Mode                | Trigger / User Intent                                                       | Tier-1 Selective References (Read Only What Applies)                                                                                                                                                                                                                                                     | Subagent Dispatch                                                                                                                      |
|---------------------|-----------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------|
| **`planning`**      | New or resumed security plan (`capture` or `from-prd`)                      | [planner-workflow.md](references/planning/planner-workflow.md), [planner-scaffold.md](references/planning/planner-scaffold.md), [coaching-patterns.md](references/planning/coaching-patterns.md), phase-specific files in `references/planning/`                                                         | Inline. Optional `general-purpose` for safe Tier-1 standards slices (`mcsb`, `secure-by-design`, `container-security.md`)              |
| **`review`**        | Audit, diff, or plan security review across applicable frameworks           | [references/review-contracts/](references/review-contracts/finding-formats.md) (`finding-formats.md`, `report-formats.md`, `completion-formats.md`, `severity-definitions.md`)                                                                                                                           | **MANDATORY Tier-2 isolation:** dispatch `Security Framework Assessor` per framework + `Security Finding Verifier` on `FAIL`/`PARTIAL` |
| **`drift`**         | Correlate an existing Security Planner baseline with supplied findings      | [drift-input-contracts.md](references/planning/drift-input-contracts.md), [drift-comparison-model.md](references/planning/drift-comparison-model.md), [drift-report-contract.md](references/planning/drift-report-contract.md), [drift-worked-examples.md](references/planning/drift-worked-examples.md) | Inline only (read-only correlation; never scan or dispatch)                                                                            |
| **`tm7`**           | Generate `.tm7` + Markdown report or run native Windows TMT feedback loop   | [tm7-generation.md](references/planning/tm7-generation.md), [tm7-generation-workflow.md](references/planning/tm7-generation-workflow.md)                                                                                                                                                                 | Inline; scripts in `scripts/`                                                                                                          |
| **`threat-dragon`** | Export the same threat-model spec to an editable OWASP Threat Dragon model  | [threat-dragon-generation.md](references/planning/threat-dragon-generation.md), [threat-dragon-generation-workflow.md](references/planning/threat-dragon-generation-workflow.md)                                                                                                                         | Inline; scripts in `scripts/`                                                                                                          |
| **`code-scanning`** | List and group open or dismissed-still-detected GitHub code-scanning alerts | [gh-code-scanning.md](references/code-scanning/gh-code-scanning.md)                                                                                                                                                                                                                                      | Inline; scripts in `scripts/code-scanning/`                                                                                            |

## Guard-Isolation Rule for Security Reviews

> [!IMPORTANT]
> **NEVER read `references/frameworks/owasp-*` files directly in the primary session during code review.**
> During `review` mode (audit, diff, or plan), keep the primary session strictly on profiling, orchestration, synthesis, and report writing (`references/review-contracts/`). Dispatch isolated read-only subagents for all framework evaluations and finding verification.

### Orchestration & Subagent Model Routing

1. **Profile the target** (inline or via a read-only `general-purpose` subagent): determine language stack, runtime surfaces (web/API, LLM/RAG, agentic tools, MCP servers, CI/CD pipelines, IaC/cloud, containers), and select applicable frameworks:
   * Web / API: `owasp-top-10`
   * LLM / RAG: `owasp-llm`
   * Agentic orchestration: `owasp-agentic`
   * MCP servers/clients: `owasp-mcp`
   * CI/CD pipelines: `owasp-cicd`
   * Infrastructure / IaC: `owasp-infrastructure`
   * Azure cloud baseline: `mcsb`
   * Cross-cutting lifecycle: `secure-by-design`
   * Containers / Docker / OCI: `container-security` (`references/frameworks/container-security.md`)
2. **Dispatch `Security Framework Assessor` in parallel (1 per framework):**
   * Explicitly pass live same-family `model`, `reasoning_effort`, and `context_tier` matching the calling model's family:
     * Diff or single-checklist scans: latest mid/flagship model in your family, `reasoning_effort: "medium"`, `context_tier: "default"`.
     * Full-repository multi-file audits: latest flagship model in your family, `reasoning_effort: "high"`, `context_tier: "long_context"`.
   * Supply: framework ID, codebase profile, mode (`audit` | `diff` | `plan`), and changed-files list or plan document.
   * Each subagent reads only its framework's `00-*-index.md` first and loads only applicable controls, returning structured findings with file paths, line ranges, control IDs, factual evidence, and defensive remediations (never raw exploit payloads or unredacted secrets).
3. **Dispatch `Security Finding Verifier` on `FAIL`/`PARTIAL` findings (audit & diff modes only; skip in plan mode):**
   * Explicitly pass the latest flagship model in your family with `reasoning_effort: "high"` (or `"xhigh"` for cross-service call chains) and `context_tier: "long_context"`.
   * Independently verifies confirming and compensating-control evidence across the full repository (`CONFIRMED` / `DOWNGRADED` / `DISPROVED`).
4. **Synthesize report in the primary session** using [report-formats.md](references/review-contracts/report-formats.md), [completion-formats.md](references/review-contracts/completion-formats.md), and [severity-definitions.md](references/review-contracts/severity-definitions.md), closing with the verbatim `## Security-Review` CAUTION notice from [references/disclaimers.md](references/disclaimers.md).

## Planning, Drift, TM7, Threat Dragon, and Code-Scanning Quick Reference

### Planning Mode (`mode=planning`)

Load [planner-workflow.md](references/planning/planner-workflow.md) and [planner-scaffold.md](references/planning/planner-scaffold.md). Use [coaching-patterns.md](references/planning/coaching-patterns.md) in Phase 1 (`capture`/`from-prd`), [operational-buckets.md](references/planning/operational-buckets.md) and [data-classification.md](references/planning/data-classification.md) in Phases 1–2, [standards-cross-reference.md](references/planning/standards-cross-reference.md) and [nist-control-families.md](references/planning/nist-control-families.md) in Phase 3, [stride-model.md](references/planning/stride-model.md) and [telemetry-rules.md](references/planning/telemetry-rules.md) in Phase 4, [backlog-formats.md](references/planning/backlog-formats.md) and [backlog-handoff-templates.md](references/planning/backlog-handoff-templates.md) in Phase 5, and [threat-model-review.md](references/planning/threat-model-review.md) in Phase 6. Validate state against [security-state.schema.json](assets/schemas/security-state.schema.json) and scaffold plans from [security-plan-template.md](assets/templates/security-plan-template.md).

### Drift Mode (`mode=drift`)

Correlate a Security Planner baseline with caller-supplied current findings using `references/planning/drift-*.md`. Default exclusions drop `.copilot-tracking/**`, `docs/planning/**`, `docs/adrs/**`, agent customization directories, and `*.{prompt,agent,instructions}.md` / `SKILL.md` unless explicitly overridden via `scope=`. Report suppressed categories as insufficient evidence rather than zero findings.

### TM7 Mode (`mode=tm7`)

Follow [tm7-generation-workflow.md](references/planning/tm7-generation-workflow.md) (human-in-the-loop authorship and native UI lockout contract) and [tm7-generation.md](references/planning/tm7-generation.md). Scripts under `scripts/`:

* `scripts/generate_tm7.py` / `scripts/generate_markdown.py` / `scripts/generate_tb7.py`
* `scripts/populate_tm7_threats.py` / `scripts/validate_gap_citations.py`
* `scripts/validate_tm7_with_tmt.py` / `scripts/Deserialize-Tm7.ps1`
* Schemas under `assets/schemas/` and example spec at [templates/threat-model-spec-example.yaml](templates/threat-model-spec-example.yaml).

### Threat Dragon Mode (`mode=threat-dragon`)

Follow [threat-dragon-generation-workflow.md](references/planning/threat-dragon-generation-workflow.md) (human-in-the-loop authorship contract) and [threat-dragon-generation.md](references/planning/threat-dragon-generation.md). If either reference cannot be loaded, halt and report the missing artifact rather than generating or improvising generator arguments. Generated output remains unconfirmed until the user explicitly confirms it.

`scripts/generate_threat_dragon.py` exports the same spec that drives TM7 to a one-way OWASP Threat Dragon v2.6.2 JSON model, reusing the TM7 model builder and deterministic layout so each representation becomes one diagram. `scripts/validate_threat_dragon.py` checks any model against the vendored v2.6.2 schema in `assets/threat-dragon/` and semantic graph rules. Optional, vendor-neutral spec fields such as `owner`, `out_of_scope`, `bidirectional`, and `severity`, plus a namespaced `export_options.threat_dragon` block, enrich the model; TM7 ignores them.

### Code-Scanning Mode (`mode=code-scanning`)

Follow [gh-code-scanning.md](references/code-scanning/gh-code-scanning.md). Run `scripts/code-scanning/Get-CodeScanningAlerts.ps1 -Owner "{owner}" -Repo "{repo}" -OutputFormat Json` (or `scripts/code-scanning/get-code-scanning-alerts.sh`) — never fall back to raw `gh api` for listing/grouping, and never dismiss alerts.

## License and Per-Directory Attribution

This skill uses compound SPDX `MIT AND CC-BY-4.0 AND CC-BY-SA-4.0 AND OGL-UK-3.0 AND Apache-2.0`. ShareAlike (`CC-BY-SA-4.0`) applies strictly to the isolated OWASP reference directories below and does not propagate to MIT workflow files or scripts. `Apache-2.0` applies only to the vendored, unmodified OWASP Threat Dragon schema and its upstream licence text.

| Path / Directory                                                                                                                                                                                                                                                                                                         | License                    | Upstream Source / Notes                                                                                                                                    |
|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|----------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `SKILL.md`, `SECURITY.md`, `scripts/`, `tests/`, `assets/` (except the vendored Threat Dragon files below), `templates/`, `references/disclaimers.md`, `references/planning/`, `references/review-contracts/`, `references/code-scanning/`, `references/frameworks/container-security.md`, `references/frameworks/mcsb/` | `MIT`                      | Repository-original workflows, schemas, scripts, container hardening, MCSB taxonomy, and Threat Dragon provenance and notice files                         |
| `assets/threat-dragon/threat-dragon-v2.6.2.schema.json`, `assets/threat-dragon/LICENSE.threat-dragon-apache-2.0.txt`                                                                                                                                                                                                     | `Apache-2.0`               | Unmodified OWASP Threat Dragon v2.6.2 schema (<https://github.com/OWASP/threat-dragon>) and its upstream licence                                           |
| `references/frameworks/secure-by-design/`                                                                                                                                                                                                                                                                                | `OGL-UK-3.0 AND CC-BY-4.0` | Derived from UK NCSC / CDDO Secure by Design principles (<https://www.security.gov.uk/guidance/secure-by-design/>) and repository-original review criteria |
| `references/frameworks/owasp-top-10/`, `owasp-llm/`, `owasp-agentic/`, `owasp-mcp/`, `owasp-cicd/`, `owasp-infrastructure/`                                                                                                                                                                                              | `CC-BY-SA-4.0`             | Derived from OWASP Foundation Top 10 projects (<https://owasp.org/>), restructured into defensive verification references                                  |
