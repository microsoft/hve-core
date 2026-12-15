---
description: 'Opt-in non-functional specialist vectors for Code Review (privacy, performance, sssc, and rai). Read only when explicitly requested by the user.'
---

# Non-functional specialist review (opt-in)

> [!IMPORTANT]
> Read this reference and activate the owning criteria skill **only** when the user explicitly requests `privacy`, `performance`, `sssc` (supply-chain security), or `rai` (Responsible AI) review on specific areas or on the whole review. Never preload this file or its criteria skills during a default functional review.

## Goal

Find consequential issues in the assigned areas through the single requested non-functional vector (`privacy`, `performance`, `sssc`, or `rai`). Follow [review-contract.md](review-contract.md) and activate **only** the criteria skill for the assigned vector.

## Vectors

| Vector        | What to inspect in the assigned areas                                                                                          | Parent-dispatched worker or guard (resolve only for this vector)                                                                                                  | Required plugin        | Deeper audit follow-up                                   |
|---------------|--------------------------------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------|----------------------------------------------------------|
| `privacy`     | Personal data collected, logged, stored, shared, or retained, plus consent, minimization, retention, and deletion controls     | Parent dispatches `Privacy Control Assessor` (`<plugin>:privacy-control-assessor`, preloads `privacy`)                                                            | `hve-trust-and-safety` | `/privacy` (`privacy` skill)                             |
| `performance` | Algorithmic complexity, blocking I/O, repeated queries, and unbounded memory on paths that scale with input or request volume  | Stated project budgets and SLOs via `architecture` skill (`mode=slo`), run inline or via `general-purpose` worker                                                 | `hve-planning`         | Budget and load planning via `architecture` (`mode=slo`) |
| `sssc`        | Added or updated dependencies, lockfiles, SHA pinning, workflow permissions, downloaded binaries, checksums, and provenance    | `general-purpose` worker reading `supply-chain` posture references (`references/posture/`). Parent dispatches `CVE Reachability Assessor` directly for VEX checks | `hve-trust-and-safety` | `/supply-chain` (`supply-chain` skill)                   |
| `rai`         | Model invocations, system/agent prompts, human oversight gates, user-facing AI disclosure, content boundaries, and misuse risk | Parent dispatches `RAI Governance Assessor` (`<plugin>:rai-governance-assessor`, preloads `responsible-ai`) and `Security Finding Verifier` (`Domain=rai`)        | `hve-trust-and-safety` | `/responsible-ai` (`responsible-ai` skill)               |

A missing or unknown vector stops as `blocked`. Never select or bundle unrequested vectors on your own.

## Review

The **parent** dispatches every guard-isolated subagent directly rather than routing guard vectors through a `general-purpose` worker. No worker dispatches another worker.

* For `privacy` and `rai`, the parent dispatches `Privacy Control Assessor` or `RAI Governance Assessor` directly with the assigned area, captured snapshot diff scope, required focus or framework ID, and codebase or system profile. Follow the model and reasoning precedence in [orchestration.md](orchestration.md). When candidate `FAIL` or `PARTIAL` findings from `rai` require independent verification, the parent dispatches `Security Finding Verifier` (`Domain=rai`) directly.
* For `sssc` and `performance`, read only the criteria references inside `supply-chain` or `architecture` (`mode=slo`) that match the assigned files and hunks. When `sssc` identifies a CVE requiring OpenVEX reachability analysis, the parent dispatches `CVE Reachability Assessor` (`<plugin>:cve-reachability-assessor`) directly and optionally `Security Finding Verifier` (`Domain=supply-chain`) for candidate verification.
* **Missing companion plugin or subagent:** Resolve only the single dependency needed for the requested vector. If the required guard-isolated subagent or owning criteria skill is absent (for example on a Base-only install without `hve-trust-and-safety` or without `hve-planning` for `performance`), stop with `execution: "unavailable"`, record a blocking limitation naming the missing companion, and leave required coverage incomplete. Never claim success, load unrelated specialists, or substitute an unguarded `general-purpose` worker for a guard-isolated subagent.
* When an assigned area contains no surface relevant to the requested vector, complete with a concise `notApplicable` reason naming what was checked.

Every finding requires a reachable changed path, a concrete consequence, captured anchors, a cited `criterion`, and its matching `vector` (`privacy`, `performance`, `sssc`, or `rai`). A `performance` finding also requires evidence of input scale, call frequency, or a stated SLO budget that makes the cost material. Otherwise record a factual observation. Check existing controls and counter-evidence first, and never copy secret or personal-data values into results.

## Completion

Record the vector, loaded criteria skill or guard subagent, and reference provenance in `observations`. When a broader repository-wide assessment is warranted, note the deeper follow-up from the table in `observations` without launching it. Stop `unavailable` and mark required coverage incomplete if the vector's required guard subagent or criteria skill cannot be resolved.
