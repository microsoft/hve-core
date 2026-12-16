---
title: Branch Protection
description: Main branch protection requirements for the hve-core repository
sidebar_position: 2
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - branch protection
  - rulesets
  - codeowners
  - security
  - pull requests
estimated_reading_time: 4
---

## Overview

The main branch for hve-core is protected to reduce the risk of unreviewed or unauthorized changes to workflow and release automation.

That protection comes from a GitHub repository ruleset named
`main-branch-protection` (id `9453100`), which targets the default branch and is
actively enforced. The current maintainer API role cannot bypass that ruleset,
but GitHub hides the complete `bypass_actors` list from non-administrator roles.
A repository administrator must verify the actor list before treating "no bypass
actors" as observed state. Classic branch protection is inert on this
repository: the GitHub API reports `main` as `protected`, but
`protection.enabled` is `false` and its status-check enforcement level is `off`.
The ruleset is the mechanism that matters.

> This page describes the security policy and rationale for branch protection. For contributor-facing configuration steps, required status checks, and OpenSSF Scorecard guidance, see [Branch Protection Configuration](../contributing/branch-protection).

## Required Controls

The `main-branch-protection` ruleset enforces the following on the default branch:

* Require a pull request before merging, with two approving reviews
* Require review from a Code Owner before merging
* Dismiss stale pull request approvals automatically when new commits are pushed
* Require approval of the most recent reviewable push, so a final commit cannot merge on an earlier reviewer's approval alone
* Require an extra approval on pull requests that Copilot opens under its own identity rather than on behalf of a person
* Require every review conversation to be resolved before merging
* Require the aggregate `PR Validation Success` status check to pass, and merge through a merge queue that re-runs it against the latest `main`
* Restrict merges to squash only
* Block force-pushes and any other non-fast-forward update
* Block deletion of the branch
* Apply the repository code-quality rule at `errors` severity

The `PR Validation Success` aggregate includes the `osv-lockfile-gate` malware check and the reusable `publisher-toolchain-digest` check when selected. A pull request that adds a lockfile entry with a `MAL-` malicious-package advisory fails that gate before any dependency install runs, so it cannot merge.

The Copilot control above is the ruleset parameter `require_extra_approval_for_unattributed_changes`, which GitHub documents as
[additional approval for unattributed Copilot pull requests](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets#additional-approval-for-unattributed-copilot-pull-requests).
When Copilot opens a pull request that is not attributed to a person, the ruleset requires one approval more than the configured count.
GitHub enables this rule by default on new and existing rulesets, so its presence here is not by itself evidence of a deliberate choice,
and GitHub lists it as public preview and subject to change. Re-check this description when the ruleset is next revised or when the
feature leaves preview.

Pairing automatic stale-review dismissal (`dismiss_stale_reviews_on_push`) with last-push approval (`require_last_push_approval`)
ensures new commits clear prior approvals while preventing the person who pushed the final commit from supplying its required approval;
queue validation re-runs `PR Validation Success` against `main` without pushing to the pull request branch, retiring the earlier accepted
gap in [issue #2461](https://github.com/microsoft/hve-core/issues/2461). For the exact status-check contexts, per-parameter values, API
verification commands, and OpenSSF Scorecard status, see [Branch Protection Configuration](../contributing/branch-protection).

## CODEOWNERS Coverage

The repository's `CODEOWNERS` file assigns ownership for repository configuration and workflow definitions under the `.github/` path to the core team (`@microsoft/edge-ai-core-dev`). That ownership is the review path that supports the ruleset requirement for Code Owner approval.

Release-critical paths are intended to require review from a dedicated
release-owner team. They include the release, signer, publish, and watch
workflows, `scripts/extension/`, `.github/dependabot.yml`, the pinned module and
tool manifests, `scripts/security/accepted-signers.json`, and
`scripts/extension/marketplace-publisher/toolchain.sha256`. Because
`.github/CODEOWNERS` currently names the core team rather than a separate
release-owner team, core-team Code Owner review and the two required approvals
are the active review gate on those paths today.

## Release Tag Signing

Release tags are not signed. The `v*` and `prerelease-v*` tags come from release automation, and no maintainer key signs them. This is a recorded decision. A tag signature adds a key that must be managed and rotated, while the controls below already bind each published package to its source commit, so the assurance added by a separate tag signature is low.

The compensating controls are:

* The `release-tags-creation-by-release-app` ruleset restricts creating `v*` and `prerelease-v*` tags. Its intended bypass list holds only the Release App, and because GitHub hides `bypass_actors` from the maintainer role, a repository administrator must verify the actor list before release.
* The `release-tags-immutable` ruleset blocks updates, deletions, and force pushes to those tags. Its intended bypass list is empty and likewise requires administrator verification.
* Release automation verifies each package's attestation with `gh attestation verify` against the source commit and pinned signer digest before publishing the draft release, and `extension-marketplace-publish.yml` repeats that check before Marketplace upload.
* `main` accepts only GitHub-made squash merges through the merge queue, and release branches accept changes only through approved pull requests, so every source commit traces to reviewed work.

To inspect the tag rulesets with a repository administrator account, run this command for `release-tags-creation-by-release-app` and `release-tags-immutable`:

```bash
gh api repos/microsoft/hve-core/rulesets/<ruleset-id> --jq '{name, bypass_actors}'
```

## Rationale

These controls strengthen the repository's supply-chain posture by ensuring that changes to workflows, automation, and release logic are reviewed by the appropriate maintainers before they can merge. Requiring two approvals with Code Owner coverage raises the cost of a single compromised or careless account, and the squash-only, no-force-push, no-deletion rules keep the history of `main` append-only and auditable.

---

🤖 *Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.*
