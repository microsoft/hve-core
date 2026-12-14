---
title: Utility Reference
description: Cross-cutting HVE Core utilities for documentation, media, Git workflows, durable workflow state, and diagnostics
sidebar_position: 10
author: Microsoft
ms.date: 2026-12-14
ms.topic: reference
keywords:
  - utility
  - workflow state
  - documentation
  - Git workflows
  - cross-cutting
estimated_reading_time: 8
---

Use these cross-cutting skills when your workflow spans multiple roles or lifecycle stages. They handle documentation maintenance, presentation and media production, Git workflows, installation management, and CI/CD diagnostics. Each stateful workflow resumes from its own durable artifacts rather than a general memory or checkpoint capability.

## Utility Categories

| Category       | Purpose                                                                      |
|----------------|------------------------------------------------------------------------------|
| Continuity     | Resume from each workflow's durable artifacts under `.copilot-tracking/`     |
| Documentation  | Documentation audit, drift detection, authoring, validation, and spell-check |
| Media          | Slide decks, screen capture, Azure Speech voice-overs, MP4 videos, and GIFs  |
| Git            | Conventional commits, merges, PRs/MRs, and pipeline build diagnostics        |
| Installation   | Setup, repository adoption, `.gitignore`, and MCP server configuration       |
| Customizations | Authoring, review, validation, and Vally conformance tests for AI artifacts  |

## Usage Patterns

### Workflow Continuity

Resume a workflow from the state and evidence files it owns. For RPI, invoke `/rpi phase=full` and reference the dated research, task-centered plan, changes, and review artifacts with the same stable task ID. Backlog and planning skills use their own domain-specific state files and handoff records.

```text
/rpi phase=full Continue task authentication-refactor from the latest dated
plan, changes record, and review evidence. Resume the next incomplete task
without repeating completed research.
```

### Documentation Operations

The `/documentation` skill handles audit, drift detection, authoring, validation, and spell-check configuration through its five modes. Resume a documentation session from its durable session artifacts when available.

```text
/documentation mode=author Update documentation for the notification service.
The v2.3 release added WebSocket support for real-time notifications. Update
the API reference in docs/api/notifications.md and add a WebSocket connection
example to the getting started guide.
```

```text
/documentation mode=drift Sync docs with recent changes.
```

### Media Processing

The `/presentation-media-production` skill covers standalone reveal.js slide decks (`mode=slides`), VS Code or Playwright screen capture (`mode=capture`), Azure Speech voice-overs (`mode=voiceover`), MP4 demo video assembly (`mode=video`), FFmpeg two-pass video-to-GIF conversion (`mode=gif`), and L100-L400 demo material (`mode=demo-material`).

Refer to the [presentation-media-production skill](https://github.com/microsoft/hve-core/blob/main/.github/plugins/planning/skills/media/presentation-media-production/SKILL.md) for detailed usage, parameters, and optimization options.

### Git Workflows

The `/git-workflow` skill manages commits, merges, pull and merge requests, and build diagnostics across all roles.

| Mode           | Purpose                                                         | Invoke                            |
|----------------|-----------------------------------------------------------------|-----------------------------------|
| `setup`        | Git configuration and environment setup                         | `/git-workflow mode=setup`        |
| `commit`       | Stage selected paths and commit with Conventional Commits       | `/git-workflow mode=commit`       |
| `merge`        | Merge, rebase, and conflict resolution                          | `/git-workflow mode=merge`        |
| `pr-github`    | GitHub pull request creation with repository templates          | `/git-workflow mode=pr-github`    |
| `pr-ado`       | Azure Repos pull request creation with work items and reviewers | `/git-workflow mode=pr-ado`       |
| `build-ado`    | Azure Pipelines build status, logs, and failure diagnostics     | `/git-workflow mode=build-ado`    |
| `gitlab`       | GitLab merge requests and pipeline inspection                   | `/git-workflow mode=gitlab`       |
| `pr-reference` | Generate PR XML reference summaries                             | `/git-workflow mode=pr-reference` |

## Full Asset Reference

| Skill                           | Category       | Invoke                                                                                        | Description                                                              |
|---------------------------------|----------------|-----------------------------------------------------------------------------------------------|--------------------------------------------------------------------------|
| `documentation`                 | Documentation  | `/documentation mode=audit\|drift\|validate\|author\|spell-check`                             | Documentation audit, drift detection, authoring, validation, spell-check |
| `git-workflow`                  | Git            | `/git-workflow mode=setup\|commit\|merge\|pr-github\|pr-ado\|build-ado\|gitlab\|pr-reference` | Commits, merges, PRs/MRs, and pipeline diagnostics                       |
| `hve-setup`                     | Installation   | `/hve-setup`                                                                                  | HVE Core plugin, team default, repository copy, and MCP setup            |
| `hve-builder`                   | Customizations | `/hve-builder mode=create\|improve\|refactor\|replace\|review\|validate\|conformance-tests`   | Author, review, validate, and test Copilot customizations                |
| `presentation-media-production` | Media          | `/presentation-media-production mode=slides\|capture\|voiceover\|video\|gif\|demo-material`   | Slides, screen capture, voice-overs, MP4s, and GIFs                      |

## Tips

| Do                                                                   | Don't                                                      |
|----------------------------------------------------------------------|------------------------------------------------------------|
| Resume from the durable artifacts owned by each workflow             | Rely on a conversation transcript as authoritative state   |
| Use `/git-workflow mode=commit` to maintain Conventional Commits     | Write ad-hoc commit messages that skip conventional format |
| Invoke `/hve-setup` to copy HVE Core into your repository            | Copy components without reviewing paths and collisions     |
| Check `presentation-media-production` options before rendering media | Guess at FFmpeg or capture options without checking syntax |

## Next Steps

> [!TIP]
> Find your role-specific guide: [Role Guides Overview](./)
> Explore role-specific tools: [Role Overview](./#role-overview)
> Get started with installation: [Install Guide](../../getting-started/install)

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
