---
title: git-workflow
description: "Manage Git configuration, Conventional Commits, merges/rebases, GitHub and Azure Repos PRs, Azure Pipelines builds, GitLab MRs/pipelines, and PR XML references. Invoke only when the user clearly asks for Git setup, commits, merges, PRs/MRs, or pipeline inspection; do not load for routine code edits or read-only git status."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - skill
  - git
  - git-workflow
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                          |
|-------------|--------------------------------------------------------------------------------|
| Kind        | skill                                                                          |
| Source      | `.github/plugins/delivery/skills/git/git-workflow`                             |
| Invocation  | Invoked directly as `/git-workflow`, or loaded on demand by referencing agents |
| Interactive | No                                                                             |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Manage Git configuration, Conventional Commits, merges/rebases, GitHub and Azure Repos PRs, Azure Pipelines builds, GitLab MRs/pipelines, and PR XML references. Invoke only when the user clearly asks for Git setup, commits, merges, PRs/MRs, or pipeline inspection; do not load for routine code edits or read-only git status.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/git-workflow` whenever setting up Git, authoring Conventional Commits, merging or rebasing branches, preparing GitHub or Azure Repos pull requests, inspecting Azure Pipelines builds, managing GitLab merge requests and pipelines, or generating XML PR references. All local-config, staging, commit, push, and remote PR/MR mutations enforce explicit confirmation gates.

## Example usage

Invoke `/git-workflow` for a targeted SCM or CI task, such as generating a structured pull request description from local commits or inspecting a GitLab merge request pipeline:

```text
/git-workflow pr-github draft a pull request summary for the current branch
```
