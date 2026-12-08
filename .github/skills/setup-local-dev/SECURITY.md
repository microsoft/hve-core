---
title: Setup Local Dev Skill Security Model
description: STRIDE threat model for the setup-local-dev skill organized by assets, adversaries, and trust buckets (marketplace catalog and JSONC settings parsing, user and repository settings persistence, Copilot CLI verification subprocess) with in-code mitigations and acknowledged enterprise readiness gaps
author: microsoft/hve-core
ms.date: 2026-12-07
ms.topic: reference
estimated_reading_time: 12
keywords:
  - security
  - STRIDE
  - setup-local-dev
  - local plugin
  - threat model
---
<!-- markdownlint-disable-file -->
# Setup Local Dev Skill Security Model

<!-- cspell:ignore NONBLOCK RDONLY WRONLY EXCL ELOOP ENOENT EEXIST fchmod fstat fsync lstat realpath JSONC -->

This document records the STRIDE threat model for the setup-local-dev skill, whose only runtime file is `scripts/local-plugin.mjs`, a Node.js command-line tool that uses built-in `node:*` modules only (`node:child_process`, `node:crypto`, `node:fs`, `node:os`, `node:path`, `node:url`, `node:util`). The model is organized by trust bucket: marketplace catalog and JSONC settings parsing (B1), user and repository settings persistence (B2), and Copilot CLI verification subprocess execution (B3). Each bucket enumerates all six STRIDE categories with the in-code mitigations that address them. Assets and adversaries are enumerated first. Acknowledged enterprise readiness gaps are listed at the end.

The tool provides six commands: `list` inspects catalog plugins and user/repo enablement state; `marketplace add` and `marketplace remove` manage a local directory-source marketplace alias (default `hve-core-local`) without modifying `.github/plugin/marketplace.json`; `install` and `uninstall` toggle individual local plugin enablement entries in `~/.copilot/settings.json` or `<target>/.github/copilot/settings.local.json` without copying plugin files into `~/.copilot/installed-plugins/`; and `verify` runs `copilot plugin list --json` and `copilot skill list` to confirm live discovery. The skill lives at `.github/skills/setup-local-dev/`, outside every package folder, so it ships in neither plugins nor the VS Code extension. Its `SKILL.md` sets `disable-model-invocation: true`, so the model never loads it autonomously; a contributor invokes it directly or through `/setup-local-dev`. It reads or stores no credentials and makes no direct network requests.

> **See also: repo-wide STRIDE model.** This skill participates in the repository-wide threat model at [`docs/security/security-model.md`](../../../docs/security/security-model.md) and is registered in its [Skill Security Models](../../../docs/security/security-model.md#skill-security-models) section.

## Executive Summary

The setup-local-dev skill configures live local `hve-core` plugin discovery for contributors without altering repository plugin manifests. Its highest-risk behaviors are writing into global user Copilot settings (`<COPILOT_HOME or ~/.copilot>/settings.json`) and target repository settings (`<target>/.github/copilot/settings.local.json`), and invoking the external `copilot` CLI binary inside an operator-selected `--target` directory during `verify`. In-code controls enforce single-handle `O_NOFOLLOW | O_NONBLOCK` 1 MiB-capped reads, fail-closed JSONC parsing and object-shape validation, parent-directory and target/backup symlink rejection, `O_CREAT | O_EXCL` (`wx`) mode-`0o600` temp-file and one-time `.bak` writes with atomic rename, catalog `source` path containment, alias-clobber and mutual-exclusion guards, and absolute-`PATH`-only `copilot` binary resolution (`.exe`-only on Windows, `shell: false`, explicit timeout and buffer caps) with ANSI stripping and defensive JSON parsing. Residual risk concentrates in the advisory-only `SKILL.md` confirmation gate (EoP-Med) and the trusted `--target` workspace boundary when `verify` runs `copilot` (EoP-Med), alongside low-severity filesystem race, output-display, and environment-trust gaps.

### Security Posture Overview

| Dimension          | Value                                                                                                                                                              |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Repository-only Node.js CLI (`list`, `marketplace add`, `marketplace remove`, `install`, `uninstall`, `verify`); local JSONC reads/writes, `copilot` CLI execution |
| Trust buckets      | 3: B1 marketplace catalog and JSONC settings parsing, B2 user and repository settings persistence, B3 Copilot CLI verification subprocess                          |
| Credentials        | None read, stored, or sent directly (`verify` inherits caller environment when invoking `copilot`)                                                                 |
| Network egress     | None directly (external `copilot` CLI behavior during `verify` is outside script control)                                                                          |
| Agent execution    | `SKILL.md` requires `--dry-run` preview and explicit user approval before writes and target confirmation before `verify`; enforced by instruction, not in code     |
| Open residual gaps | 9 (highest: EoP-Med — advisory-only confirmation gate in `SKILL.md`, and trusted `--target` workspace boundary in `verify`)                                        |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: Marketplace catalog and JSONC settings parsing](#bucket-b1-marketplace-catalog-and-jsonc-settings-parsing)
* [Bucket B2: User and repository settings persistence](#bucket-b2-user-and-repository-settings-persistence)
* [Bucket B3: Copilot CLI verification subprocess](#bucket-b3-copilot-cli-verification-subprocess)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. `scripts/local-plugin.mjs`: the dependency-free Node.js CLI and exported library (`stripJsonc`, `readJsoncFile`, `writeJsonAtomic`, `loadMarketplace`, `validateAlias`, `addLocalMarketplace`, `removeLocalMarketplace`, `installLocalPlugins`, `uninstallLocalPlugins`, `getStatus`, `resolveCopilotBinary`, `verifyWithCli`, `parseCliArgs`).
2. `SKILL.md`: the repository-only `/setup-local-dev` skill (`user-invocable: true`, `disable-model-invocation: true`) that guides contributors through `list`, `--dry-run` preview, explicit confirmation, applying changes, and verification.
3. `.github/plugin/marketplace.json` and plugin manifests (`plugin.json`, `.claude-plugin/plugin.json`, `.plugin/plugin.json`): read-only catalog inputs under `--repo` (defaulting four levels above `scripts/local-plugin.mjs`).
4. Target settings stores: user settings at `<COPILOT_HOME or ~/.copilot>/settings.json`, repository-local overrides at `<target>/.github/copilot/settings.local.json`, optional one-time `.bak` backups when rewriting comment-bearing JSONC, and `<target>/.gitignore` (read-only warning check).
5. `tests/local-plugin.test.mjs`: `node:test` unit tests and isolated temp-`COPILOT_HOME` Copilot CLI integration tests.

### Data Flow

```mermaid
flowchart TD
    accTitle: Setup Local Dev Data Flow
    accDescr: The local-plugin CLI reads the repository marketplace catalog and existing user or target-repository JSONC settings, validates schemas and symlinks, atomically writes updated Copilot settings and one-time backups, and optionally runs the PATH-resolved copilot CLI in the target directory for verification.
    subgraph HOST["Operator process and hve-core checkout (trust zone)"]
        SKILL["SKILL.md<br/>(/setup-local-dev guidance)"]
        CLI["local-plugin.mjs<br/>list / marketplace / install / uninstall / verify"]
        OUT["stdout and stderr<br/>(status, --dry-run preview, warnings)"]
    end
    subgraph CATALOG["Marketplace checkout inputs (--repo, data)"]
        MP[".github/plugin/marketplace.json<br/>and plugin manifests"]
        GI["target .gitignore"]
    end
    subgraph SETTINGS["Copilot settings stores (persistent config)"]
        USR["COPILOT_HOME/settings.json<br/>and one-time .bak (0600 POSIX)"]
        LOC["target/.github/copilot/settings.local.json<br/>and one-time .bak"]
    end
    subgraph EXT["External Copilot CLI and target repo (subprocess boundary)"]
        BIN["copilot / copilot.exe<br/>(absolute PATH lookup)"]
        TGT["--target workspace directory<br/>(subprocess cwd)"]
    end
    SKILL -->|"operator-approved CLI invocation"| CLI
    MP -->|"file read: O_NOFOLLOW, 1 MiB cap, JSON.parse, path containment"| CLI
    GI -->|"file read: O_NOFOLLOW, 1 MiB cap (advisory check)"| CLI
    USR -->|"file read: O_NOFOLLOW, 1 MiB cap, JSONC strip + JSON.parse"| CLI
    LOC -->|"file read: O_NOFOLLOW, 1 MiB cap, JSONC strip + JSON.parse"| CLI
    CLI -->|"atomic write: O_CREAT|O_EXCL temp + rename, 0600 POSIX"| USR
    CLI -->|"atomic write: O_CREAT|O_EXCL temp + rename"| LOC
    CLI -->|"execFileSync (shell: false, 15s timeout, 1 MiB cap)"| BIN
    BIN -->|"reads workspace plugins/settings in cwd"| TGT
    BIN -->|"stdout/stderr (untrusted JSON and text, stripVTControlCharacters)"| CLI
    CLI -->|"text, JSON, and serialized preview"| OUT
```

## Trust Boundaries

### Boundary Diagram

```text
┌────────────────────────────────────────────────────────────────────────────┐
│ TRUST BOUNDARY: Operator process and hve-core checkout                     │
│  ┌───────────────────────┐   ┌──────────────────────────────────────────┐  │
│  │ SKILL.md              │──▶│ scripts/local-plugin.mjs (node:* only)   │  │
│  │ (advisory --dry-run   │   │ fail-closed JSONC, symlink checks,       │  │
│  │  and confirmation)    │   │ mutual exclusion, alias-clobber guard    │  │
│  └───────────────────────┘   └───────┬──────────────────────┬───────────┘  │
└──────────────────────────────────────┼──────────────────────┼──────────────┘
       │ O_NOFOLLOW/1 MiB reads &      │                      │ execFileSync
       │ wx/0600 atomic temp + rename  │                      │ shell: false,
       ▼                               ▼                      ▼ abs PATH only
┌──────────────────────────────┐ ┌─────────────────────────┐ ┌──────────────────────────────┐
│ TRUST BOUNDARY: Copilot      │ │ TRUST BOUNDARY:         │ │ TRUST BOUNDARY: External     │
│ settings stores              │ │ Marketplace & --repo    │ │ copilot CLI & --target repo  │
│  ┌────────────────────────┐  │ │  ┌───────────────────┐  │ │  ┌────────────────────────┐  │
│  │ COPILOT_HOME/          │  │ │  │ marketplace.json  │  │ │  │ copilot / copilot.exe  │  │
│  │   settings.json (.bak) │  │ │  │ plugin manifests  │  │ │  │ cwd = --target         │  │
│  │ target/.github/copilot/│  │ │  │ target .gitignore │  │ │  │ stdout/stderr          │  │
│  │   settings.local.json  │  │ │  └───────────────────┘  │ │  │ (untrusted output)     │  │
│  └────────────────────────┘  │ └─────────────────────────┘ └──────────────────────────────┘
└──────────────────────────────┘
```

### Boundary Descriptions

| Boundary                        | Assets Protected                                            | Controls Enforced                                                                                                                                                                                                                        |
|---------------------------------|-------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Operator process and checkout   | Workstation integrity, repository manifests                 | Built-in `node:*` modules only, `disable-model-invocation: true` in `SKILL.md`, advisory `--dry-run` preview and confirmation flow, never mutates `.github/plugin/marketplace.json` or `.vscode/settings.json`                           |
| Marketplace and `--repo` inputs | CLI availability, catalog path containment                  | `lstatSync` non-symlink `--repo` check, single-handle `O_NOFOLLOW \| O_NONBLOCK` 1 MiB reads, `JSON.parse` only, `PLUGIN_NAME_PATTERN`, relative `source` without `..`, `realpathSync` containment, regular-file manifests               |
| Copilot settings stores         | User global settings, target repo overrides, unrelated keys | Parent-dir/target/`.bak` symlink rejection (`assertNoSymlinksUnderRoot`), fail-closed JSONC/shape validation, `O_CREAT \| O_EXCL` (`wx`) mode-`0o600` (POSIX user) temp/`.bak` writes, atomic rename, alias-clobber guard                |
| External `copilot` CLI / target | Workstation execution integrity, terminal and agent context | Absolute-`PATH`-only resolution (no `cwd`/relative segments, `copilot.exe` only on Windows), `execFileSync` with `shell: false`, fixed argument arrays, 15s timeout, 1 MiB `maxBuffer`, `stripVTControlCharacters`, defensive JSON check |

## Assets

| Id | Asset                                                              | Lifetime                              | Notes                                                                                                                                 |
|----|--------------------------------------------------------------------|---------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------|
| A1 | User settings `<COPILOT_HOME or ~/.copilot>/settings.json`         | Persisted outside repo                | Controls global Copilot marketplaces and enabled plugins across workspaces; may hold unrelated user configuration and one-time `.bak` |
| A2 | Repository settings `<target>/.github/copilot/settings.local.json` | Persisted in target repo (gitignored) | Controls workspace-scoped plugin enablement, suppression, and optional self-contained marketplace registration plus one-time `.bak`   |
| A3 | Marketplace catalog `.github/plugin/marketplace.json` & plugins    | Persisted, tracked in git             | Read-only input defining valid plugin names, relative source directories, and plugin manifests; never written by this tool            |
| A4 | Operator workstation and CLI / `copilot` subprocess context        | Command lifetime                      | Runs with the operator's user privileges; `verify` spawns `copilot` inside `--target` with inherited environment                      |
| A5 | `COPILOT_HOME` and `PATH` environment variables                    | Process lifetime                      | Govern user settings root and `copilot` binary discovery                                                                              |
| A6 | CLI stdout and stderr outputs (`list`, `--dry-run`, `verify`)      | Command lifetime                      | Consumed by human operators or the calling Copilot session; `--dry-run` prints full serialized target settings                        |

## Adversaries

| Id    | Adversary                                                                                                                               | In-scope mitigations                                                                                                                                                                                    |
|-------|-----------------------------------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Author of a crafted `--repo` marketplace catalog, plugin manifest, or untrusted `--target` repository                                   | `source` path containment (`..` rejection + `realpathSync`), regular-file manifest verification, fail-closed JSONC parsing, `--target` symlink rejection; residual G-EOP-2                              |
| ADV-b | Local same-user process racing settings reads/writes (symlink swap, FIFO/device substitution, concurrent settings edits)                | Single-handle `O_NOFOLLOW \| O_NONBLOCK` 1 MiB reads, `assertNoSymlinksUnderRoot`, `O_CREAT \| O_EXCL` temp/`.bak` files, pre-rename target recheck; residuals G-TAM-1 and G-TAM-2                      |
| ADV-c | Attacker manipulating `PATH`, `cwd`, or `COPILOT_HOME` (for example, Windows `CWE-427` CWD binary planting or `.cmd`/`.bat` shims)      | Absolute-`PATH`-only binary lookup excluding `cwd`, `copilot.exe`-only on Windows, `shell: false`; residuals G-SPF-1 and G-SUP-1                                                                        |
| ADV-d | Untrusted prompt context or `copilot` stdout attempting to steer `/setup-local-dev` into unintended writes or deceptive terminal output | `disable-model-invocation: true`, advisory `--dry-run` + user approval and `--target` confirmation rules in `SKILL.md`, `stripVTControlCharacters`, defensive JSON check; residuals G-EOP-1 and G-TAM-3 |
| ADV-e | Accidental contributor misconfiguration (colliding alias, overwriting another checkout, root+focused mix, committing local overrides)   | Alias collision rejection (`alias !== publishedName`), `--force` guard on mismatched aliases, root-vs-focused mutual exclusion, `.gitignore` and duplicate-plugin warnings                              |

## Bucket B1: Marketplace catalog and JSONC settings parsing

### Spoofing

* `getCopilotHome` trusts `COPILOT_HOME` from the process environment (calling `path.resolve(custom.trim())`) and defaults to `~/.copilot`. A modified `COPILOT_HOME` redirects user settings reads and writes to an attacker-chosen directory (G-SPF-1).
* `validateAlias` enforces `^[a-z0-9][a-z0-9._-]{0,63}$` and refuses any alias equal to the published marketplace `name` (`hve-core`), preventing accidental or deceptive shadowing of the published catalog key.
* `loadMarketplace` validates every plugin name against `^[a-z0-9][a-z0-9._-]{0,63}$/i`, rejects duplicate plugin names, and verifies that each plugin's `source` resolves to a real non-symlink directory inside `realRepoRoot` containing a regular-file manifest (`plugin.json`, `.claude-plugin/plugin.json`, or `.plugin/plugin.json`). Catalog contents are not cryptographically signed; trust derives from the operator's checkout.

### Tampering

* `readRegularFileText` checks parent and leaf paths via `assertNoSymlinksUnderRoot` (`lstatSync`), then opens the file once with `O_RDONLY | O_NOFOLLOW | O_NONBLOCK` (where defined by the platform), verifies `fstatSync(fd).isFile()` and `stat.size <= MAX_FILE_BYTES` (1 MiB), and reads in 64 KiB chunks while re-enforcing the 1 MiB byte cap so a growing file cannot bypass the check.
* `stripJsoncDetailed` removes UTF-8 BOMs, `//` line comments, `/* ... */` block comments (failing closed on unterminated comments), and trailing commas outside strings across two linear character-scanning passes without `eval` or backtracking regexes; `readJsoncFile` then parses the stripped text with `JSON.parse`.
* `readJsoncFile` fails closed before any write if an existing settings file is malformed JSONC, non-object JSON, or contains a non-object `extraKnownMarketplaces` or `enabledPlugins` property.
* `loadMarketplace` rejects absolute plugin `source` paths, any `..` path segment, symlinks on the `--repo` root or plugin directories, and symlinks inside manifest paths that escape `realRepoRoot`.
* `O_NOFOLLOW` and `O_NONBLOCK` are undefined (`0`) on Windows, and `O_NOFOLLOW` on POSIX governs only the final path component; `assertNoSymlinksUnderRoot` narrows but does not eliminate local symlink swap races between `lstatSync` and `openSync` (G-TAM-2).

### Repudiation

* Not applicable. Bucket B1 performs local read-only parsing of repository manifests and settings files; settings mutations are analyzed in Bucket B2.

### Information Disclosure

* The CLI reads only `.github/plugin/marketplace.json`, plugin manifest presence checks, user/repo settings files, and `<target>/.gitignore`. It never opens Copilot session logs or credential stores.
* JSONC syntax error messages include `JSON.parse` error text and local file paths on stderr on the operator's terminal.
* `isLocalSettingsIgnored` checks `<target>/.gitignore` against an explicit set of static patterns rather than full `git check-ignore` evaluation, so global ignore files or complex glob rules may yield advisory false-positive or false-negative warnings.

### Denial of Service

* All file reads (`marketplace.json`, settings JSONC files, and `.gitignore`) are capped at `MAX_FILE_BYTES` (1 MiB) on both `fstatSync` size and actual bytes read, preventing memory exhaustion from oversized or growing files and avoiding blocking on FIFOs via `O_NONBLOCK` on POSIX.
* `stripJsoncDetailed` runs in linear $O(n)$ time with no complex regular expressions, preventing ReDoS on crafted comments or trailing commas.

### Elevation of Privilege

* Parsing uses `JSON.parse` only and never imports or evaluates code from `marketplace.json`, plugin manifests, or settings JSONC files.

### Risk Rating

| Threat                                                     | Likelihood | Impact | Residual Risk | Status                                                          |
|------------------------------------------------------------|------------|--------|---------------|-----------------------------------------------------------------|
| Catalog `source` escapes `--repo` via `..` or symlink      | Low        | Med    | Low           | Mitigated (`..` check, `lstatSync`, `realpathSync` containment) |
| Malformed or wrong-shape JSONC corrupts settings on write  | Low        | Med    | Low           | Mitigated (fail-closed parser and shape validation)             |
| Oversized file or FIFO blocks or exhausts CLI memory       | Low        | Low    | Low           | Mitigated (1 MiB cap, `O_NONBLOCK` on POSIX)                    |
| `COPILOT_HOME` redirects settings read/write location      | Low        | Med    | Low           | Accepted (operator environment trust, G-SPF-1)                  |
| Symlink swap race on intermediate dir or Windows read path | Low        | Low    | Low           | Accepted (narrow local same-user race, G-TAM-2)                 |

## Bucket B2: User and repository settings persistence

### Spoofing

* `assertAliasMatchesOrForce` inspects existing `extraKnownMarketplaces[alias]` entries before `marketplace add`, `install`, or `marketplace remove`, refusing to overwrite or delete an alias registered with a non-directory source or pointing to a different repository checkout unless `--force` is explicitly supplied.
* `assertMutualExclusion` blocks combining the root `hve-core` bundle with focused plugins under the same alias, preventing ambiguous duplicate plugin registrations.

### Tampering

* `writeJsonAtomic` validates `baseRoot` and every intermediate directory segment and leaf path via `assertNoSymlinksUnderRoot` (re-checking `lstatSync` immediately after `mkdirSync` and enforcing `0o700` directory mode on POSIX for user settings) and rejects symlinks or non-regular files at `${filePath}.bak`.
* One-time `.bak` backups for comment-bearing JSONC files are opened directly with `O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW` and assigned mode `0o600` (user settings) or `0o644` (repo settings) via `fchmodSync` on POSIX. Settings updates are written to same-directory temp files (`.${basename}.${pid}.${6-byte random hex}.tmp`) opened with `O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW`, assigned the same mode via `fchmodSync` on POSIX, flushed with best-effort `fsyncSync`, rechecked against target symlinks, and swapped via atomic `fs.renameSync`. Unrelated top-level and nested keys are preserved, and empty `extraKnownMarketplaces` / `enabledPlugins` objects are pruned on removal.
* `--dry-run` (or `npm_config_dry_run=true`) runs symlink validation and JSON serialization, then exits before creating directories, `.bak` backups, or temp files.
* No cross-process file lock guards the `readJsoncFile` → mutate → `writeJsonAtomic` sequence, so concurrent edits to `settings.json` by VS Code, Copilot CLI, or another process can be overwritten by a last-writer-wins rename (G-TAM-1).
* On Windows, `O_NOFOLLOW` and POSIX `0o600`/`0o700` permissions are unavailable (user profile ACLs govern access), and a narrow TOCTOU window remains between `assertNotSymlinkIfExists` and `fs.renameSync` for a same-user local attacker (G-TAM-2).

### Repudiation

* Settings mutations emit console summaries (and one-time `.bak` notifications) to stdout only; the CLI writes no persistent audit log of prior edits. Rewriting a comment-bearing file strips inline comments while preserving the original file in `.bak` only on the first rewrite. In addition, `marketplace remove` cannot automatically discover external `--target` repositories that retain `<plugin>@<alias>` entries in their `.github/copilot/settings.local.json`, relying on a console reminder (G-REP-1).

### Information Disclosure

* User settings (`~/.copilot/settings.json`) and their `.bak` backup are written with mode `0o600` inside `0o700` newly created directories on POSIX (Windows relies on operator profile ACLs). Repository-local settings (`settings.local.json`) use mode `0o644` and trigger a warning when `<target>/.gitignore` does not ignore both `.github/copilot/settings.local.json` and `.github/copilot/settings.local.json.bak`.
* Because `--dry-run` calls `process.stdout.write(edit.serialized)` on the full merged settings object, any unrelated sensitive values stored in `~/.copilot/settings.json` (such as custom environment overrides or private local paths) are echoed to stdout and into an invoking agent's session transcript during `/setup-local-dev` previews (G-INF-1).

### Denial of Service

* Atomic same-directory temp-file-and-rename prevents half-written or truncated `settings.json` files on crash or error, and the `catch` path unlinks orphaned temp files.
* Failed JSONC validation or symlink checks abort before any file or backup is created, preserving existing settings byte-for-byte.

### Elevation of Privilege

* Modifying `~/.copilot/settings.json` registers a local directory marketplace and activates plugins loaded by Copilot CLI, VS Code, and GitHub Copilot App on subsequent sessions. In `SKILL.md`, running `--dry-run` and obtaining explicit operator approval is mandatory before writes, and `disable-model-invocation: true` prevents automatic skill loading. However, `scripts/local-plugin.mjs` itself enforces no interactive prompt or approval token, so an agent disregarding `SKILL.md` or a direct CLI invocation can mutate settings immediately with the operator's privileges (G-EOP-1).

### Risk Rating

| Threat                                                                | Likelihood | Impact | Residual Risk | Status                                                         |
|-----------------------------------------------------------------------|------------|--------|---------------|----------------------------------------------------------------|
| Agent or caller bypasses advisory `--dry-run` and confirmation gate   | Low        | High   | Med           | Accepted (advisory `SKILL.md` control; manual invoke, G-EOP-1) |
| Concurrent edit lost during unlocked read-modify-write                | Low        | Med    | Low           | Open (G-TAM-1)                                                 |
| Symlink swap race before rename or weaker Windows ACL boundary        | Low        | Med    | Low           | Accepted (narrow same-user local race, G-TAM-2)                |
| `--dry-run` prints unrelated keys from user `settings.json` to stdout | Low        | Low    | Low           | Open (G-INF-1)                                                 |
| Silent clobber of another checkout's alias or published `hve-core`    | Low        | Med    | Low           | Mitigated (`--force` guard and alias collision check)          |
| Unaudited settings edits or stale external `--target` entries         | Low        | Low    | Low           | Accepted (G-REP-1)                                             |

## Bucket B3: Copilot CLI verification subprocess

### Spoofing

* `resolveCopilotBinary` searches only absolute directories listed in `PATH` (`env.PATH ?? env.Path`), discarding empty or relative entries and never searching `cwd` (mitigating Windows `CWE-427` search-path hijacking). On Windows, it resolves only `copilot.exe` (rejecting `.cmd`/`.bat` shell shims); on POSIX, it checks `fs.statSync(fullPath).isFile()` and `X_OK`.
* Neither the resolved `copilot` binary nor the Node.js runtime executing `local-plugin.mjs` is hash- or signature-verified, so a compromised executable placed in an absolute `PATH` directory trusted by the operator would be invoked (G-SUP-1).

### Tampering

* `verifyWithCli` validates optional `[plugin]` names against `.github/plugin/marketplace.json`, validates `--target` via `validateTargetDir` (rejecting missing, non-directory, or symlinked targets), and reads `<target>/.github/copilot/settings.local.json` fail-closed via `readJsoncFile` before launching `copilot`.
* `execFileSync` runs with `shell: false`, `windowsHide: true`, and fixed argument arrays (`['plugin', 'list', '--json']` and `['skill', 'list']`), eliminating shell metacharacter injection (`CWE-78`).
* `copilot plugin list --json` output is parsed defensively with `JSON.parse`, checking for an array or `{ plugins: [...] }` shape and filtering active plain-object entries matching `marketplace === mpAlias && source === 'live'` (with `enabled === true` when present).
* `node:util`'s `stripVTControlCharacters` removes ANSI/VT control sequences from stderr diagnostics and `copilot skill list` stdout, but non-VT Unicode display controls (such as bidirectional overrides) and prompt-injection text inside third-party plugin or skill descriptions can still appear on stdout or in an invoking agent's context (G-TAM-3).

### Repudiation

* Not applicable. `verify` invokes read-only listing subcommands (`plugin list --json`, `skill list`) locally and prints results to stdout.

### Information Disclosure

* `verifyWithCli` passes the caller's full `env` to `copilot` (`execOpts.env = env`), exposing inherited environment variables to the `copilot` subprocess, and any network or telemetry behavior performed by `copilot` itself is outside this script's control (G-EOP-2).

### Denial of Service

* Both `execFileSync` calls enforce `timeout: 15000` ms (`DEFAULT_CLI_TIMEOUT_MS`) and `maxBuffer: 1048576` bytes (`DEFAULT_CLI_MAX_BUFFER`, 1 MiB), preventing a hung or flood-output `copilot` process from blocking the CLI indefinitely or exhausting memory.

### Elevation of Privilege

* Running `copilot` with `cwd: resolvedTarget` causes Copilot CLI to read local workspace configuration, `.github/copilot/settings.local.json`, and enabled plugins scoped to `--target` under the operator's user identity. Passing an untrusted `--target` directory expands the trust boundary to that repository's configuration and plugins; `SKILL.md` instructs operators to confirm external `--target` paths first, but `scripts/local-plugin.mjs` does not restrict `--target` to an allow-list (G-EOP-2).

### Risk Rating

| Threat                                                            | Likelihood | Impact | Residual Risk | Status                                                                            |
|-------------------------------------------------------------------|------------|--------|---------------|-----------------------------------------------------------------------------------|
| Untrusted `--target` workspace evaluated by `copilot` in `verify` | Low        | High   | Med           | Accepted (operator-confirmed `--target` boundary, G-EOP-2)                        |
| Shell argument injection or Windows `CWE-427` CWD/shim hijack     | Low        | High   | Low           | Mitigated (`shell: false`, fixed args, abs `PATH`, `.exe` only)                   |
| Hung or unbounded output from `copilot` subprocess                | Low        | Low    | Low           | Mitigated (15s timeout and 1 MiB `maxBuffer`)                                     |
| Non-ANSI display controls or prompt injection in `verify` stdout  | Low        | Low    | Low           | Accepted (`stripVTControlCharacters` applied; treat output as untrusted, G-TAM-3) |
| Compromised `copilot` binary or Node.js runtime on `PATH`         | Low        | High   | Low           | Accepted (operator-managed toolchain, G-SUP-1)                                    |

## Enterprise Readiness Gaps

The following are known limitations recorded so operators can make informed deployment decisions. Severity ratings are the project's own assessment and are not equivalent to a CVSS score.

| Id      | Gap                                                                                                                                                                                                                                                                                               | Severity        | Status                                                                                                                                      |
|---------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| G-EOP-1 | `SKILL.md`'s `--dry-run` preview and explicit user-confirmation gate is advisory only: `scripts/local-plugin.mjs` writes to `~/.copilot/settings.json` or `settings.local.json` directly whenever invoked without `--dry-run`, with no interactive confirmation prompt or approval check in code. | EoP-Med         | Accepted (`disable-model-invocation: true` requires manual `/setup-local-dev` invocation; contributor-only repository tool)                 |
| G-EOP-2 | `verifyWithCli` executes `copilot` with `cwd: resolvedTarget` and the full inherited process environment, so passing an untrusted `--target` directory exposes Copilot CLI discovery to that repository's local configuration and plugins under the operator's privileges.                        | EoP-Med         | Accepted (operator responsibility; `SKILL.md` requires confirming external `--target` paths before running `verify`)                        |
| G-TAM-1 | No cross-process file lock surrounds the `readJsoncFile` → mutate → `writeJsonAtomic` sequence, so concurrent edits to `settings.json` or `settings.local.json` by VS Code, Copilot CLI, or another process can be lost on atomic rename.                                                         | Tampering-Low   | Open (candidate hardening: acquire an `O_EXCL` sibling lockfile with stale-lock timeout around read-modify-write)                           |
| G-TAM-2 | `O_NOFOLLOW`, `O_NONBLOCK`, and POSIX `0o600`/`0o700` permissions are unavailable on Windows (which relies on user ACLs and `lstatSync` pre-checks), and a narrow TOCTOU window remains between directory/target `lstatSync` checks and `openSync`/`renameSync` for a same-user local attacker.   | Tampering-Low   | Accepted (single-user workstation threat model; `O_NOFOLLOW`, `O_EXCL`, and re-checks narrow the window on POSIX)                           |
| G-TAM-3 | `stripVTControlCharacters` removes ANSI/VT control sequences from `copilot skill list` output and stderr, but non-VT Unicode display controls (such as bidirectional overrides) and prompt-injection text in plugin descriptions or existing settings values can reach terminal or agent output.  | Tampering-Low   | Accepted (`SKILL.md` treats `verify` output as untrusted data; candidate hardening: strip C0 and bidirectional controls in text formatters) |
| G-INF-1 | `--dry-run` prints the complete serialized target settings JSON to stdout (`process.stdout.write(edit.serialized)`), which can echo unrelated user configuration keys from `~/.copilot/settings.json` into terminal logs or an invoking agent's session transcript.                               | InfoDisc-Low    | Open (candidate hardening: emit a scoped diff of `extraKnownMarketplaces` and `enabledPlugins` by default instead of the full merged file)  |
| G-SPF-1 | `getCopilotHome` accepts any path supplied in `COPILOT_HOME` without origin validation, allowing a modified process environment to redirect user settings reads and writes outside `~/.copilot`.                                                                                                  | Spoofing-Low    | Accepted (standard Copilot CLI override used by isolated tests and custom homes; operator controls environment)                             |
| G-REP-1 | Settings mutations are reported to stdout with no persistent audit log, `.bak` backups preserve inline JSONC comments only on the first rewrite, and `marketplace remove` cannot automatically enumerate external `--target` checkouts still holding `<plugin>@<alias>` overrides.                | Repudiation-Low | Accepted (interactive contributor helper; `marketplace remove` emits an explicit cleanup reminder)                                          |
| G-SUP-1 | `scripts/local-plugin.mjs` uses built-in Node.js modules with zero third-party dependencies, but neither the Node.js runtime nor the `copilot` binary resolved from absolute `PATH` directories is hash- or signature-verified prior to execution.                                                | SupplyChain-Low | Accepted (`.node-version` pins the repository runtime; `copilot` installation and PATH hygiene are workstation-managed)                     |

For an active issue tracker entry covering these gaps, see the [hve-core issues list](https://github.com/microsoft/hve-core/issues).

## References

* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)
* [CWE-59: Improper Link Resolution Before File Access](https://cwe.mitre.org/data/definitions/59.html)
* [CWE-78: Improper Neutralization of Special Elements used in an OS Command](https://cwe.mitre.org/data/definitions/78.html)
* [CWE-362: Concurrent Execution using Shared Resource with Improper Synchronization](https://cwe.mitre.org/data/definitions/362.html)
* [CWE-367: Time-of-check Time-of-use (TOCTOU) Race Condition](https://cwe.mitre.org/data/definitions/367.html)
* [CWE-427: Uncontrolled Search Path Element](https://cwe.mitre.org/data/definitions/427.html)
* [Node.js `child_process.execFileSync`](https://nodejs.org/api/child_process.html#child_processexecfilesyncfile-args-options)
* [Node.js file open constants](https://nodejs.org/api/fs.html#file-open-constants)
* [Repository security model](../../../docs/security/security-model.md)

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
