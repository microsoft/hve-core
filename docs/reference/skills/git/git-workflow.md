---
title: git-workflow
description: "Manage Git configuration, Conventional Commits, branch merges and rebases, GitHub and Azure DevOps pull requests, Azure Pipelines build inspection, GitLab merge requests and pipelines, and PR reference XML generation."
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - skill
  - git
  - git-workflow
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                       |
|-------------|---------------------------------------------------------------------------------------------|
| Kind        | skill                                                                                       |
| Source      | `.github/plugins/delivery/skills/git/git-workflow`                                          |
| Invocation  | Invoked directly as `/git-workflow`; model invocation is disabled, so agents do not load it |
| Interactive | No                                                                                          |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Manage Git configuration, Conventional Commits, branch merges and rebases, GitHub and Azure DevOps pull requests, Azure Pipelines build inspection, GitLab merge requests and pipelines, and PR reference XML generation.
<!-- END AUTO-GENERATED: overview -->

## When to use it

Use `/git-workflow` whenever setting up Git, authoring Conventional Commits, merging or rebasing branches, preparing GitHub or Azure Repos pull requests, inspecting Azure Pipelines builds, managing GitLab merge requests and pipelines, or generating XML PR references. Because model invocation is disabled, invoke `/git-workflow` explicitly to guard branch, commit, and remote mutations.

## Example usage

Invoke `/git-workflow` for a targeted SCM or CI task, such as generating a structured pull request description from local commits or inspecting a GitLab merge request pipeline:

```text
/git-workflow pr-github draft a pull request summary for the current branch
```
