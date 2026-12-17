# Phase Reference

Each phase of `/supply-chain mode=planning` defines concrete inputs, outputs, state transitions, and artifacts. This reference documents how the skill progresses through a complete supply chain security plan.

## Phase Summary

| Phase | Name                    | Key output              | State fields updated     |
|-------|-------------------------|-------------------------|--------------------------|
| 1     | Project Scoping         | Scope definition        | `entryMode`, `context.*` |
| 2     | Supply Chain Assessment | Capability inventory    | `assessmentComplete`     |
| 3     | Standards Mapping       | Standards coverage map  | `standardsMapped`        |
| 4     | Gap Analysis            | Prioritized gap table   | `gapAnalysisComplete`    |
| 5     | Backlog Generation      | Work items              | `backlogGenerated`       |
| 6     | Review & Handoff        | Projections and handoff | `handoffGenerated`       |

## Phase 1: Project Scoping

### Purpose

Capture target repository technology stack, package managers, CI platform, release strategy, and compliance targets, establishing entry mode and planning context.

### Inputs

* User answers to scoping questions (`capture` mode).
* PRD artifacts under `.copilot-tracking/` (`from-prd` mode).
* BRD artifacts under `.copilot-tracking/` (`from-brd` mode).
* Security Planner `state.json` (`from-security-plan` mode).

### Process

The workflow asks 3 to 5 questions per turn covering:

* Target repository purpose and technology stack.
* Package managers (npm, pip, NuGet, and others).
* CI/CD platform (GitHub Actions, Azure Pipelines, and others).
* Release strategy (tags, branches, automated releases).
* Deployment targets (cloud, on-premises, hybrid, container registries).
* Compliance targets (OpenSSF Scorecard tier, SLSA level, Badge tier).
* Existing supply chain security tooling already in place.
* Cross-workflow references (Security Planner link, Responsible AI link).

### Outputs

* Completed scope definition in `sssc-plan.md`.
* Context fields populated in `state.json`.

### State Transitions

| Field                     | Before | After                                                      |
|---------------------------|--------|------------------------------------------------------------|
| `currentPhase`            | 1      | 2 (on user confirmation)                                   |
| `entryMode`               | unset  | `capture`, `from-prd`, `from-brd`, or `from-security-plan` |
| `scopingComplete`         | false  | true                                                       |
| `context.techStack`       | `[]`   | Populated                                                  |
| `context.packageManagers` | `[]`   | Populated                                                  |
| `context.ciPlatform`      | unset  | Populated                                                  |

## Phase 2: Supply Chain Assessment

### Purpose

Inventory supply chain security capabilities across hve-core and physical-ai-toolchain reference patterns, classifying each by source and coverage status.

### Capability Inventory

Capabilities group by source category:

#### hve-core Unique

| # | Capability                      | Description                                   |
|---|---------------------------------|-----------------------------------------------|
| 1 | pip-audit integration           | Python dependency vulnerability scanning      |
| 2 | Action version consistency      | Cross-workflow action version validation      |
| 3 | Automated SHA pinning           | Script-based SHA pinning for GitHub Actions   |
| 4 | Weekly security summary         | Scheduled security posture reporting          |
| 5 | Get-VerifiedDownload.ps1        | Cryptographic hash verification for downloads |
| 6 | Security workflow orchestration | Multi-workflow security pipeline coordination |

#### physical-ai-toolchain Unique

| #  | Capability                 | Description                                               |
|----|----------------------------|-----------------------------------------------------------|
| 7  | SBOM generation            | anchore/sbom-action with SPDX-JSON output                 |
| 8  | Sigstore signing           | gitsign keyless signing for release tags and commits      |
| 9  | DAST / ZAP integration     | Dynamic application security testing                      |
| 10 | Dual attestation           | Build provenance + SBOM attestation                       |
| 11 | Stale docs -> issue        | Automated issue creation for outdated documentation       |
| 12 | Best Practices Badge       | OpenSSF Best Practices Badge enrollment                   |
| 13 | Dependabot security prefix | `security(deps):` title prefix on security Dependabot PRs |
| 14 | Threat model               | Structured threat model documentation                     |
| 15 | release-please             | Automated release management                              |
| 16 | Vulnerability SLA          | Time-bound vulnerability remediation policy               |

#### Shared

| #  | Capability           | Description                                  |
|----|----------------------|----------------------------------------------|
| 17 | Dependency pinning   | SHA-pinned GitHub Actions dependencies       |
| 18 | SHA staleness checks | Validation that pinned SHAs are current      |
| 19 | gitleaks             | Secret scanning in CI/CD                     |
| 20 | CodeQL               | Static analysis for security vulnerabilities |
| 21 | Dependency review    | PR-time dependency change analysis           |
| 22 | OpenSSF Scorecard    | Automated Scorecard checks in CI             |
| 23 | Workflow permissions | Minimal token permissions enforcement        |
| 24 | Copyright headers    | Automated copyright header validation        |
| 25 | Dependabot           | Automated dependency update PRs              |
| 26 | SECURITY.md          | Security policy documentation                |
| 27 | CODEOWNERS           | Code ownership and review enforcement        |

### Assessment Protocol

| Step     | Action                                                                                           |
|----------|--------------------------------------------------------------------------------------------------|
| Detect   | Scan the target repository for evidence of the capability                                        |
| Classify | Assign a source (hve-core, PAT, shared) and coverage status                                      |
| Document | Record findings in the assessment artifact                                                       |
| Verify   | Confirm present and partial items match the hve-core or physical-ai-toolchain reference patterns |

### Coverage Icons

| Icon | Meaning        |
|------|----------------|
| ✅   | Present        |
| ⚠️   | Partial        |
| ❌   | Missing        |
| ➖   | Not applicable |

### State Transitions

| Field                | Before  | After  |
|----------------------|---------|--------|
| `currentPhase`       | 2       | 3      |
| `assessmentComplete` | `false` | `true` |

## Phase 3: Standards Mapping

### Purpose

Map the capability inventory across standard areas, estimating current scores and surfacing coverage gaps.

### Standard Areas

#### OpenSSF Scorecard

| #  | Check                  | Risk     | Score Range | Mapping                  |
|----|------------------------|----------|-------------|--------------------------|
| 1  | Binary-Artifacts       | High     | 0-10        | Convention enforcement   |
| 2  | Branch-Protection      | High     | 0-10        | Platform configuration   |
| 3  | CI-Tests               | Low      | 0-10        | Workflow adoption        |
| 4  | CII-Best-Practices     | Low      | 0-10        | Badge enrollment         |
| 5  | Code-Review            | High     | 0-10        | CODEOWNERS enforcement   |
| 6  | Contributors           | Low      | 0-10        | Organic                  |
| 7  | Dangerous-Workflow     | Critical | 0/10        | Pattern validation       |
| 8  | Dependency-Update-Tool | High     | 0/10        | Dependabot configuration |
| 9  | Fuzzing                | Medium   | 0/10        | New capability           |
| 10 | License                | Low      | 0/10        | LICENSE file presence    |
| 11 | Maintained             | High     | 0-10        | Organic                  |
| 12 | Packaging              | Medium   | 0/10        | Existing capability      |
| 13 | Pinned-Dependencies    | Medium   | 0-10        | Script adoption          |
| 14 | SAST                   | Medium   | 0-10        | CodeQL + linters         |
| 15 | SBOM                   | Medium   | 0-10        | Workflow adoption        |
| 16 | Security-Policy        | Medium   | 0/10        | SECURITY.md presence     |
| 17 | Signed-Releases        | High     | 0-10        | Sigstore adoption        |
| 18 | Token-Permissions      | High     | 0-10        | Script validation        |
| 19 | Vulnerabilities        | High     | 0-10        | Scanner integration      |
| 20 | Webhooks               | Critical | 0/10        | Platform managed         |

#### SLSA Build Track

| Level | Requirements                                    |
|-------|-------------------------------------------------|
| L0    | No guarantees (default)                         |
| L1    | Build process exists and produces provenance    |
| L2    | Hosted build platform, authenticated provenance |
| L3    | Hardened build platform, unforgeable provenance |

#### Best Practices Badge

| Tier    | Key criteria                                                       |
|---------|--------------------------------------------------------------------|
| Passing | Basic security practices in place                                  |
| Silver  | GOVERNANCE.md, code coverage, reproducible builds, signed releases |
| Gold    | Formal verification, security audits, advanced threat modeling     |

#### Sigstore Maturity

| Level        | Description                                                                                                       |
|--------------|-------------------------------------------------------------------------------------------------------------------|
| Not adopted  | No signing in place                                                                                               |
| Basic        | Build provenance via `actions/attest-build-provenance`                                                            |
| Intermediate | Build provenance and SBOM attestation via `actions/attest`                                                        |
| Advanced     | Tag signing via gitsign, cosign artifact signing, build provenance, SBOM attestation, and a verification workflow |

#### SBOM Standards

| Standard     | Description                          |
|--------------|--------------------------------------|
| SPDX-JSON    | Standard SBOM format                 |
| CycloneDX    | Alternative SBOM format              |
| NTIA minimum | Minimum elements for SBOM compliance |

### State Transitions

| Field             | Before  | After  |
|-------------------|---------|--------|
| `currentPhase`    | 3       | 4      |
| `standardsMapped` | `false` | `true` |

## Phase 4: Gap Analysis

### Purpose

Compare current posture against desired state, classify gaps by adoption category, and assign T-shirt effort sizing.

### Gap Table Format

Gaps sort by Scorecard risk level (`Critical` > `High` > `Medium` > `Low`):

| Gap           | Scorecard Check | Risk    | Concern                 | Current State | Target State | Adoption Type | Effort     | Workflow/Script Reference |
|---------------|-----------------|---------|-------------------------|---------------|--------------|---------------|------------|---------------------------|
| *description* | *check_name*    | *level* | *Low / Moderate / High* | *current*     | *target*     | *category*    | *S/M/L/XL* | *reference*               |

### Adoption Categories

| Category                   | Description                                           | Effort   |
|----------------------------|-------------------------------------------------------|----------|
| Reusable Workflow Adoption | Reference an hve-core workflow via `uses:`            | Lowest   |
| Workflow Copy/Modify       | Copy and adapt a workflow to the target repo          | Medium   |
| Reusable Workflow + Script | Adopt both a workflow and supporting scripts          | Medium   |
| Platform Configuration     | GitHub or ADO settings via UI or API                  | Variable |
| New Capability             | Build something not available in either reference set | Highest  |
| N/A / Organic              | Not actionable and improves through natural activity  | None     |

### Effort Sizing

| Size | Criteria                                           | Typical Duration |
|------|----------------------------------------------------|------------------|
| S    | Single file addition or configuration change       | < 1 day          |
| M    | Multiple files or workflow customization required  | 1 to 3 days      |
| L    | Cross-cutting changes across CI/CD pipeline        | 3 to 5 days      |
| XL   | New capability build or major architectural change | 1+ weeks         |

### Prioritization

Gaps sort first by Scorecard risk level and second by adoption category (reusable workflow first, new capability last).

### State Transitions

| Field                 | Before  | After  |
|-----------------------|---------|--------|
| `currentPhase`        | 4       | 5      |
| `gapAnalysisComplete` | `false` | `true` |

## Phase 5: Backlog Generation

### Purpose

Convert gap analysis results into actionable work items with adoption steps, acceptance criteria, and priority assignments.

### Work Item Formats

| Platform | ID format         | Example           |
|----------|-------------------|-------------------|
| ADO      | `WI-SSSC-{NNN}`   | `WI-SSSC-001`     |
| GitHub   | `{{SSSC-TEMP-N}}` | `{{SSSC-TEMP-1}}` |

### Priority Derivation

| Risk Level | Priority | Execution Order |
|------------|----------|-----------------|
| Critical   | P1       | First           |
| High       | P2       | Second          |
| Medium     | P3       | Third           |
| Low        | P4       | Fourth          |

### ADO Work Item Hierarchy

| Level      | Scope                                                                   |
|------------|-------------------------------------------------------------------------|
| Epic       | Supply chain security improvement program (one per assessment)          |
| Feature    | Per adoption category (reusable workflow, platform configuration, etc.) |
| User Story | Per Scorecard check or SLSA improvement step                            |
| Task       | Individual implementation steps for a user story                        |

### Autonomy Tiers

| Tier    | Human involvement                           | Behavior                                                         |
|---------|---------------------------------------------|------------------------------------------------------------------|
| Full    | Pre-approves the run                        | Creates the sanitized batch in one operation                     |
| Partial | Reviews each batch of 5 to 10 items         | Default where items are created only after batch approval        |
| Guided  | Creates each work item in the target system | Writes the handoff file without invoking external creation tools |

### State Transitions

| Field              | Before  | After  |
|--------------------|---------|--------|
| `currentPhase`     | 5       | 6      |
| `backlogGenerated` | `false` | `true` |

## Phase 6: Review and Handoff

### Purpose

Validate analysis completeness, generate improvement projections, and emit platform-specific handoff files for `/backlog mode=execute`.

### Handoff Protocol

1. Read the neutral work item list from Phase 5 (`sssc-backlog.md`).
2. Confirm every Phase 4 gap maps to a corresponding work item.
3. Generate Scorecard, SLSA, and Badge improvement projections.
4. Present the complete plan for final review.
5. On confirmation, generate platform-specific handoff files.
6. Finalize `sssc-plan.md`.
7. Offer optional artifact signing (`sssc-manifest.json`).
8. Update `state.json` with handoff flags and signing metadata.
9. Present the completion summary with the verbatim SSSC Planning CAUTION notice.

### Scorecard Improvement Projection

| #   | Check        | Risk   | Current Score | Projected Score | Work Items             |
|-----|--------------|--------|---------------|-----------------|------------------------|
| *n* | *check_name* | *risk* | *current*/10  | *projected*/10  | *WI-SSSC-\{NNN\}, ...* |

### SLSA Level Assessment

| Field           | Value                                     |
|-----------------|-------------------------------------------|
| Current level   | Build L\{N\}                              |
| Projected level | Build L\{N\}                              |
| Remaining steps | Items needed beyond the generated backlog |

### Badge Readiness

| Field               | Value                                     |
|---------------------|-------------------------------------------|
| Current readiness   | Passing, Silver, Gold, or Not enrolled    |
| Projected readiness | Passing, Silver, or Gold                  |
| Missing criteria    | Items not covered by the backlog (if any) |

### Review Checklist

Validation confirms:

* Applicable Scorecard checks have been assessed.
* Standards mapping covers every in-scope standard area.
* Every gap maps to a corresponding work item.
* Work items specify adoption steps and acceptance criteria.
* Cross-workflow references are populated where applicable.

### ADO and GitHub Handoff Paths

| Platform | Path                                                                           |
|----------|--------------------------------------------------------------------------------|
| ADO      | `.copilot-tracking/workitems/backlog/{project-slug}-sssc/work-items.md`        |
| GitHub   | `.copilot-tracking/github-issues/discovery/{project-slug}-sssc/issues-plan.md` |

### State Transitions

| Field              | Before                        | After              |
|--------------------|-------------------------------|--------------------|
| `currentPhase`     | 6                             | 6                  |
| `handoffGenerated` | `{ado: false, github: false}` | Updated per target |

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
