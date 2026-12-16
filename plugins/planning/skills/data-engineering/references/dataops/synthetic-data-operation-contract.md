---
title: Synthetic Data Operation Contract
description: Versioned preflight, lineage, subgroup-evidence, result, and guarded local replacement contract for synthetic-data generation
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
---

## Contract Boundary

`SYNTHETIC_DATA_OPERATION_V1` is the deterministic authorization and evidence boundary
for synthetic-data generation. It uses an immutable preflight record before any project
write, package installation, notebook creation, source access, or generation. A separate
result record reports observed behavior and links to the exact preflight revision.

The contract does not classify data, select protected attributes or affected groups, set
quality thresholds, determine fairness, or authorize replacement. Qualified owners make
those decisions in durable source records. This contract stores stable references,
immutable revisions, owner roles, provenance references, artifact digests, review state,
applicability, and current status so deterministic validation can reject missing or stale
authority.

Validate records with
[`synthetic-data-operation-v1.schema.json`](../../assets/synthetic-data-operation-v1.schema.json)
and the `validate` command in `scripts/dataops/scripts/synthetic_data_operation.py`.

## Preflight Record

A preflight record declares one operation before execution:

* Stable operation and immutable record revision identifiers
* Intended purpose and `new-output` or `replace-local` mode
* A non-secret source reference, expected SHA-256 digest when available, and
  caller-owned tier
* Strict decision references for classification, protected-attribute applicability,
  subgroup evaluation, and replacement authority
* Planned field lineage for every output field
* Qualified activated subgroup references
* A `passed` or `blocked` gate with stable reason categories

Decision records use these qualified roles: `data-owner`, `privacy-owner`,
`rai-fairness-owner`, and `domain-owner`. Each decision reference may name more than one
role, but roles and provenance references are unique.

## Qualified Branch Rules

The schema validates structure. The validator applies these branch rules:

* Source access requires an approved, current, applicable classification decision with
  `data-owner` authority.
* Protected-attribute generation is active when its decision is applicable. It requires
  approved and current `privacy-owner`, `rai-fairness-owner`, and `domain-owner`
  authority.
* Subgroup evaluation is active when its decision is applicable. It requires approved
  and current `rai-fairness-owner` and `domain-owner` authority plus at least one
  qualified activated subgroup reference. An inactive subgroup branch declares no
  activated subgroups.
* `replace-local` requires approved, current, applicable `data-owner` replacement
  authority and an expected source digest.
* A current qualified `not-applicable` decision is valid only for an optional inactive
  branch. It never satisfies an activated branch.

Any missing, pending, rejected, superseded, withdrawn, or incorrectly inapplicable
required decision blocks the operation. A non-approved review state carries at least one
stable review-reason category.

## Field Lineage

Field lineage identifies each output field exactly once and records one disposition:

* `copied`: value comes directly from a source field
* `transformed`: source value is changed by a named transformation
* `generated`: value comes from a named generator without a source value
* `derived`: value is computed from one or more source or generated values
* `dropped`: planned source field is deliberately absent from output

Every lineage entry must include the `transformation_ref` key (it is a required nullable
field in the schema). `transformed` and `derived` entries supply a non-empty
transformation reference string. `copied`, `generated`, and `dropped` entries must set
`transformation_ref` to `null` rather than omitting the key. Records carry references and
identities, not raw field values.

## Result Record

A result record references the exact preflight revision and records:

* Observed source and output SHA-256 digests (`observed_source_digest` is nullable)
* Actual field lineage
* One explicit result entry in `subgroup_results` for every activated subgroup
* Validation checks in `validation_evidence` using `passed`, `failed`, `insufficient`,
  `not-measured`, or `not-applicable`
* Commit state and evidence state matching the legal pairs enforced by
  `scripts/dataops/scripts/synthetic_data_operation.py`:
  * `replace-local`: `("not-attempted", "unchanged-original")`, `("failed", "unchanged-original")`, or `("committed", "rollback-available")`
  * `new-output`: `("not-attempted", "not-applicable")` or `("committed", "committed-new-output")`
  * When `commit.state` is `committed`, `previous_result_revision`, `target_digest`, `predecessor_ref`, and `predecessor_digest` must all be non-null. When `commit.state` is not `committed`, `previous_result_revision` must be `null`.

For `replace-local`, the caller supplies a not-attempted result revision and a contained
`--final-result` destination. A successful commit publishes a distinct immutable
successor result at that destination. Its `previous_result_revision` identifies the
supplied result, while `preflight_revision` retains the exact authorizing preflight.
The five-field command summary references, but does not replace, this full result.

Missing subgroup evidence is never success. Every activated subgroup requires an explicit
`passed`, `failed`, `insufficient`, or `not-measured` entry in `subgroup_results`
(`not-applicable` is rejected for any activated subgroup). When the qualified preflight
did not activate subgroup evaluation (`activated_subgroups: []`), `subgroup_results` must
be empty (`[]`).

## Local Replacement State Model

`new-output` writes a new versioned output. `replace-local` supports one existing regular
file under a caller-approved local root (`commit-local --approved-root`): the target and
candidate are regular files and the `--final-result` destination is a new file, all
resolved under that root. Before replacement, the commit adapter:

1. Revalidates the result and matching preflight, and requires a `replace-local`,
   `not-attempted` result whose validation checks all `passed`.
2. Rechecks the target SHA-256 digest against the approved precondition and the
   candidate digest against `output_digest`.
3. Creates and synchronizes a recoverable predecessor.
4. Stages and synchronizes candidate bytes beside the target.
5. Validates commit readiness, then performs one local replacement.

Input validation and containment rejections that stop before the adapter hashes the
target (for example, preflight rejections that return `preflight-invalid`, or invalid
target, candidate, or final-result paths) return their failure category with no digest
because original target bytes were never read or verified. Once the adapter hashes the
original target bytes, every pre-replacement failure where those original bytes are
re-verified as unchanged leaves the entry target unchanged and reports
`unchanged-original` in command-summary categories alongside the original and current
digests, except an observed external target change, which reports
`external-change-preserved` and does not overwrite those newer bytes (or
`original-changed-unexpectedly` if a post-failure rehash detects drift). The adapter
rechecks the target and predecessor digests immediately before replacement. This narrows
but does not eliminate the user-space check-to-replace race because the local filesystem
offers no compare-and-swap guarantee here.

A committed replacement records the target digest and recoverable predecessor evidence.
The target replacement is the canonical commit. Successor-result publication follows it
and is not atomic with it. Publication failure reports target and predecessor digests and
retains the predecessor for recovery. Directories, links, remote stores, network shares,
databases, APIs, and multi-target publication are unsupported.

## Evolution

Unknown properties are rejected. Adding an optional property requires a reviewed schema
revision. Changing semantics, required fields, or enumerated states requires a new
contract version.