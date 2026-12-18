# Contributing to HVE Core

Guidelines, standards, validation workflows, and release runbooks for contributing AI artifacts, scripts, tests, and documentation to `microsoft/hve-core`.

## Finding the Right Guide

| Change Type                                | Start Here                                                                                                      |
|--------------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| Report a bug or suggest an enhancement     | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#reporting-bugs)               |
| Submit a code change                       | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#your-first-code-contribution) |
| Improve general documentation              | [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md#improving-the-documentation)  |
| Choose local validation or reproduce CI    | [Validation Commands](validation)                                                                               |
| Test local plugin changes from this clone  | [Live Directory Marketplace](../getting-started/methods/cli-plugins#live-directory-marketplace)                 |
| Create or modify a skill                   | [Skills](skills)                                                                                                |
| Contribute a reusable slash command        | [Reusable Slash Commands](skills#reusable-slash-commands)                                                       |
| Create or modify an instruction file       | [Instructions](instructions)                                                                                    |
| Create or modify a guard-isolated subagent | [Custom Agents](custom-agents)                                                                                  |
| Create or modify a hook                    | [Hooks](hooks)                                                                                                  |
| Update `docs/reference/` asset pages       | [Asset Reference Documentation](asset-docs)                                                                     |
| Wire up Vally `0.23.0` eval contracts      | [Evals in CI](evals-ci)                                                                                         |
| Review release, signing, or recovery steps | [Release Process](release-process)                                                                              |
| Check rulesets and merge queue policy      | [Branch Protection](branch-protection)                                                                          |
| Inspect copyright and SPDX header rules    | [Copyright Header Guidelines](copyright-headers)                                                                |
| Run manual docs accessibility checks       | [Accessibility Manual Validation](accessibility-manual-validation)                                              |
| Check the historical roadmap               | [Roadmap](ROADMAP)                                                                                              |

## Local Plugin Testing vs. End-User Setup

Contributors testing uncommitted plugin edits from a clone of `microsoft/hve-core` use the repository-only `/setup-local-dev` skill (or `npm run plugin:local:*`, such as `npm run plugin:local:install -- <plugin>`). That registers the local checkout as a live directory-source marketplace without copying files or altering manifests.

End users adopting HVE Core in consumer repositories use `/hve-setup` to install plugins, configure `.github/copilot/settings.json` team defaults, copy owned components into `.github/`, or validate their setup.

## Before You Start

1. Read [AI Artifacts Common Standards](ai-artifacts-common) for shared quality gates, path portability, and manifest sync rules.
2. Check existing artifacts under `plugins/` and `.github/` to avoid duplicating an existing skill or subagent.
3. Review [CONTRIBUTING.md](https://github.com/microsoft/hve-core/blob/main/CONTRIBUTING.md) for contributor setup (`.node-version` `26.13.1`, `.python-version` `3.12.16`), issue workflow, and commit conventions.

## Quick Links

* [Plugins Directory](https://github.com/microsoft/hve-core/blob/main/plugins/) (distributable skills, instructions, subagents, and canvas extensions)
* [Repo-Only Agents Directory](https://github.com/microsoft/hve-core/blob/main/.github/agents/)
* [Repo-Only Instructions Directory](https://github.com/microsoft/hve-core/blob/main/.github/instructions/)
* [Repo-Only Skills Directory](https://github.com/microsoft/hve-core/blob/main/.github/skills/)

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
