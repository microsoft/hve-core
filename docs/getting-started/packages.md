---
title: HVE Core Identity and Channels
description: Choose HVE Core All or focused Copilot plugins and understand the single VS Code extension's release channels
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-14
ms.topic: overview
keywords:
  - packages
  - channels
  - identity
---

## Choose Your Scope

The marketplace offers `hve-core` (All), [four core focused alternatives](../plugins/hve-core#choose-a-plugin) (`hve-base`, `hve-delivery`, `hve-planning`, and `hve-trust-and-safety`), and opt-in `hve-experimentation`. Install either All or selected core focused plugins, not both. Opt-in `hve-experimentation` is excluded from All and the VSIX and can coexist with either All or core focused plugins. You do not need a common plugin to use a focused one.

Root `plugin.json` lists every distributable non-experimental component for All and remains the only input to `ise-hve-essentials.hve-core`. Each marketplace entry points to its own manifest. Focused plugins do not produce separate VSIX packages.

## Copilot Plugin

The plugin has one registration, `microsoft/hve-core`, which follows `main` in both VS Code and Copilot CLI. It has no PreRelease or Stable channels and no published-release assurance. Updating it pulls the current `main` content.

## VS Code Extension Channels

The extension is published to the VS Code Marketplace in Stable and PreRelease channels. Both carry the same components under the same identity, `ise-hve-essentials.hve-core`, and differ in version and cadence. PreRelease uses odd minor versions and Stable uses even minor versions, so Stable can lag PreRelease and newer `main` content.

This numbering describes how releases are published, not how VS Code selects or updates a channel. How VS Code behaves when you switch between channels has not been confirmed.

The release workflows are configured to promote source from `main` to a `release/prerelease` branch and then to `release/stable`. A promotion merge creates no tag. Release-please then opens a managed pull request on the target branch, and merging it creates the channel's `prerelease-v<version>` or `v<version>` tag and draft release. Release branches, tags, and published releases hold release history, and PreRelease publication does not sync versions or `CHANGELOG.md` back into `main`.

Maintainers create each release branch by hand before its first release, as [Starting the Release Channels](../contributing/release-process#starting-the-release-channels) describes. The release branches carry extension release history only. Plugins always follow `main`.

When the release workflow publishes a channel release, it applies review and release gates, produces one VSIX with SBOM and provenance files for that exact tag, attaches attestations, and verifies provenance. That release assurance covers the published extension only. The plugin follows `main` and has none.

## Membership Parity

Stable and PreRelease contain the same agents, instructions, and distributable skills, and choosing a channel never filters them. The component list includes tracked package-scoped artifacts at their canonical paths (excluding opt-in `hve-experimentation`) and excludes skills with a top-level noncommercial license qualifier.

## Copilot Marketplace Registration

[Install the Plugin](install#install-the-plugin) and [Copilot Plugin](methods/cli-plugins) have the install and update steps for VS Code and Copilot CLI. If you registered a release-channel or tag ref earlier, follow [Replace an Earlier Registration](methods/cli-plugins#replace-an-earlier-registration).

## Repository Adoption

For a repository-owned copy, use `/hve-setup` to copy every manifest component. Schema version 2 records `selection.profile` and `selection.components`, does not assign package ownership, and never copies hooks.

## After Installation

With the plugin installed:

1. Consolidated skills become available as slash commands and through model discovery. In VS Code, plugin skills carry the plugin name as a prefix, such as `/hve-core:rpi` (for All) or `/hve-base:rpi` (for `hve-base`). In Copilot CLI, invoke them directly as `/rpi`.
2. Out of 26 distributable skills, 21 are model-invocable. Only five (`investigation` plus the four opt-in `hve-experimentation` skills `caveman`, `copilot-otel-metrics`, `demo-setup`, and `mural`) set `disable-model-invocation: true` and require direct human `/slash` invocation.
3. Seven guard-isolated specialist subagents (`evidence-collector`, `outlook-drafter`, `privacy-control-assessor`, `rai-governance-assessor`, `cve-reachability-assessor`, `security-assessor`, and `security-verifier`) are dispatched automatically by skills when isolation boundaries are required.
4. The manifest includes scoped rules. Whether the client automatically applies a rule when its `applyTo` matches depends on the host.

The VS Code extension delivers the same agents and skills as All to Copilot sessions, but its instructions may not reach them and it does not carry canvases. See [Use the VS Code Extension](install#use-the-vs-code-extension).

The `hve-core` plugin includes `/rpi` (covering `phase=research`, `phase=plan`, `phase=critique`, `phase=implement`, `phase=review`, `phase=refine`, `phase=challenge`, `phase=walkthrough`, and `phase=full`), standalone `/code-review` (with the optional Code Review canvas `hve-core-code-review`), `/hve-builder`, `/hve-setup`, and consolidated domain skills.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
