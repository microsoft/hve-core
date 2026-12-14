---
description: 'Opt-in security review reference for Code Review. Read only when the user explicitly requests a security review.'
---

# Security review (opt-in)

> [!IMPORTANT]
> Read this reference and load domain security skills **only** when the user explicitly requests a `security` review (either for specific areas or for the whole review). Never preload this file during a default functional review.

## Goal

Identify changed paths in the assigned scope that permit a concrete security failure across a trust boundary. Follow [review-contract.md](review-contract.md) and tag findings with vector `security`.

## Review

The **parent** owns guard-isolated security dispatch. Never delegate `security` to a `general-purpose` worker that tries to spawn nested subagents, and never substitute an unguarded worker if the guard subagents are absent.

* **Missing companion plugin or subagent:** `security` review requires `Security Framework Assessor` (`<plugin>:security-assessor`, which preloads `security`) and `Security Finding Verifier` (`<plugin>:security-verifier`) from `hve-trust-and-safety` (or All `hve-core`). On a Base-only install where these subagents are unavailable, record execution `unavailable` with a blocking limitation naming the missing dependency and leave required coverage incomplete. Never claim success or fall back to an unguarded worker.
* **Parent-direct guard dispatch:** Trace untrusted input across the assigned areas through validation, authentication, authorization, parsing, serialization, storage, external-program execution, and output. Dispatch `Security Framework Assessor` directly from the parent with the assigned area, captured snapshot diff scope, selected framework ID, and codebase profile (following the model and reasoning precedence in [orchestration.md](orchestration.md)). The guard returns bounded structured findings to the parent without spawning subagents.
* **Independent verification:** For candidate `FAIL` and `PARTIAL` findings, the parent dispatches `Security Finding Verifier` (`Domain=security`) directly to verify reachability and compensating controls before the parent records final dispositions.

Every `security` finding requires a plausible actor, a reachable changed path, a failed or missing control, and a concrete security consequence backed by captured anchors. Check existing mitigations and counter-evidence before reporting. Do not report theoretical attacks without reachability, benign string matches, or general code-quality issues that belong in `functional`. Keep all demonstrations benign and never persist secret values.

If repository rules require a per-skill or component `SECURITY.md` threat model for a changed runtime surface, verify whether the model and registry reflect the change. Cite that rule and record a stale or missing model without inventing an exploit severity from documentation drift alone.

## Completion

Include risk-pattern provenance in `criterion` when applicable. Stop `unavailable` with a blocking limitation when `Security Framework Assessor` or `Security Finding Verifier` is unavailable, or `blocked` when the relevant trust boundary cannot be established from available context. Correlate accepted findings with a Security Plan Drift baseline ([integrations.md](integrations.md)) only when explicitly requested by the user.
