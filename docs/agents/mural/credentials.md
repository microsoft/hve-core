---
title: Mural Credentials (Experimental)
description: Configure and manage credential storage backends for the Mural skill (keyring, file, env-only).
sidebar_position: 10
author: microsoft/hve-core
ms.date: 2026-12-14
ms.topic: how-to
keywords: [mural, credentials, keyring, oauth, experimental]
estimated_reading_time: 8
---

:::warning Experimental

The Mural skill ships as an experimental capability under `microsoft/hve-core`. The `mural auth` subcommands, the keyring-backed credential storage, and the migration tooling described on this page are evolving. Pin commit SHAs in production use, validate behavior in a non-production workspace before adopting widely, and report regressions through the [hve-core issue tracker](https://github.com/microsoft/hve-core/issues/new/choose).

:::

The Mural skill resolves credentials through a three-tier `env → backend → file` lookup. The active backend is selected by `MURAL_CREDENTIAL_BACKEND` and exposed by the `mural auth status` command. This page explains how to choose a backend, walk through interactive bootstrap, configure devcontainer scenarios, troubleshoot the most common failures, migrate between backends, and reason about the underlying security model.

## Why credential storage matters

The Mural OAuth flow leaves three high-value secrets on the operator workstation: the OAuth client ID, the OAuth client secret (for confidential clients), and a long-lived refresh token.
The credential backend chosen on this page stores the client ID and client secret.
`mural auth login` writes the access and refresh tokens to a separate token store, `mural-token.json`, at mode `0600` whichever backend is selected. The token store lives under `$XDG_DATA_HOME/hve-core/` (`~/.local/share/hve-core/` when unset) on POSIX and in the local application data folder (`AppData\Local\hve-core\`) on Windows; `MURAL_TOKEN_STORE` overrides it.
Storing the client secret on the local filesystem at mode `0600` defends against same-tenant snooping but remains exposed to backup, sync, and accidental copy operations that lift files out of the protected directory.
Moving it into the OS keychain (Keychain on macOS, DPAPI on Windows, SecretService on Linux desktop) removes the file copy from the easiest exfiltration paths and lets per-process unlock decisions become explicit.
Mural refresh tokens currently do not rotate on use, so a token leaked from a backup remains valid until it is revoked at the portal. The keyring backend does not move the token store, so treat `mural-token.json` as a secret in its own right.

## Backend chooser

The skill selects a backend based on the value of `MURAL_CREDENTIAL_BACKEND`:

* `auto` (default): prefer the `keyring` backend when an OS keychain is reachable; fall back to the `file` backend and emit a one-shot WARN per profile when the keychain is unavailable, or when the keychain is reachable but holds no usable credentials while the credential file does. The empty-keyring fallback warns `keyring backend available but empty for profile '<name>'; using file backend at <path>; credentials are eligible for promotion during auth write flows`.
* `keyring`: require an OS keychain. If the keychain is unreachable (no SecretService daemon, locked Keychain that refuses to unlock, DPAPI failure), the skill fails closed rather than silently falling back.
* `file`: use the existing 0600 credential file at `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` (`~/.config/hve-core/` when `XDG_CONFIG_HOME` is unset, or `%APPDATA%\hve-core\` on Windows; `MURAL_ENV_FILE` overrides the path). Suitable for headless containers, CI, and any environment without a usable OS keychain.
* `env-only`: read credentials only from process environment variables. Skips both the keyring and the credential file. Useful when an outer secret manager (Azure Key Vault, AWS Secrets Manager, HashiCorp Vault) injects credentials at process start.

When no backend holds credentials and the token store has no refresh token, `mural auth status` prints `"authenticated": false` and exits with a non-zero status code. `mural auth login` stops with `MURAL_CLIENT_ID is not set.` followed by the lookup order. Neither command bootstraps interactively; run `mural auth bootstrap` (interactive) or `mural auth setup` (non-interactive) for that.

## Subcommands reference

| Subcommand                                                                                        | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
|---------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `mural auth status`                                                                               | Print a JSON summary. The token-store session fields are `authenticated`, `token_store`, `profile`, `granted_scopes`, `expires_at` and `has_refresh_token`. The credential fields are `credential_profile`, `credential_file`, `credential_file_exists`, `backend`, `backend_selector`, `keyring_available`, `keyring_backend`, `concurrent_state` and `backend_refresh_token`, plus `backend_error` or `keyring_error` when a probe fails. Exits non-zero when no backend holds credentials and the session has no refresh token. |
| `mural auth login [--write] [--scopes S] [--profile NAME] [--force]`                              | Run the OAuth authorization code + PKCE flow against `http://localhost:8765/callback` and save the tokens to the token store (`mural-token.json`). Requests the read-only scopes unless `--write` or `--scopes` is given. `--force` continues when the profile already has a session.                                                                                                                                                                                                                                              |
| `mural auth logout [--profile NAME \| --all] [--keep-credentials] [--force] [--json]`             | Remove the profile's tokens from the token store and, by default, its credentials from the resolved backend. `--keep-credentials` leaves backend credentials untouched. `--force` is required to delete from the file backend (it removes the credential file) and has no effect on keyring removals. Local logout does not revoke the refresh token server-side (gap G-EOP-1); revoke it at [https://app.mural.co/me/apps](https://app.mural.co/me/apps).                                                                         |
| `mural auth migrate --to {keyring\|file} [--profile NAME] [--cleanup] [--force] [--yes] [--json]` | Move credentials between backends. `--cleanup` removes them from the source after a verified migration and asks for confirmation unless `--yes` is passed. `--force` is required with `--cleanup` when the source is the file backend, and to overwrite when both backends already hold credentials.                                                                                                                                                                                                                               |
| `mural auth bootstrap [--force] [--no-test] [--profile NAME]`                                     | Interactive walkthrough that explains Mural app registration, collects the client ID and secret, saves them to the backend, checks they read back, and probes them with a `client_credentials` grant (skip with `--no-test`). It does not run OAuth login.                                                                                                                                                                                                                                                                         |
| `mural auth setup --client-id <ID>`                                                               | Non-interactive provisioning for CI and scripted setup.                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `mural auth use NAME`                                                                             | Switch the active profile in the multi-profile token store.                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| `mural auth list`                                                                                 | Print every configured profile and mark the active one.                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |

## Bootstrap walkthrough

Run `mural auth bootstrap` to onboard a new workstation and register Mural app credentials. Bootstrap does not run the OAuth login flow; that is a separate step with `mural auth login`. The walkthrough proceeds through eight stages:

1. **Detect existing credentials.** The skill reads `MURAL_CLIENT_ID` from the active backend. When a value already exists for the active profile, it reports that and exits successfully without changing anything. Pass `--force` to bypass detection and re-collect credentials over a populated backend.
2. **Explain Mural app registration.** The walkthrough prints the URL of the Mural developer portal at [https://app.mural.co/me/apps](https://app.mural.co/me/apps) and instructs the operator to register an app with the loopback redirect URL `http://localhost:8765/callback` and the scopes `identity:read`, `workspaces:read`, `rooms:read`, `murals:read`, `templates:read`, `murals:write`, `templates:write`, and `rooms:write`.
3. **Open the developer portal.** The walkthrough makes a best-effort attempt to open the portal URL in the default browser. A failure here is ignored and never aborts the flow.
4. **Collect credentials.** The walkthrough prompts for the Mural app client ID, which is echoed, and the client secret, which is read with `getpass` and never echoed.
5. **Persist via the resolved backend.** The skill writes the credentials through the backend selected by `MURAL_CREDENTIAL_BACKEND` (defaulting to `auto`). When `auto` falls back to `file`, the walkthrough prints a single WARN that names the reason.
6. **Verify the write round-trips.** The skill reads the client ID back from the backend and confirms it matches what was just written, so a silent backend fault surfaces immediately.
7. **Probe the credentials.** Unless `--no-test` is passed, the skill posts a `client_credentials` grant to the Mural token endpoint to confirm Mural accepts the pair. Bootstrap mints no access token, so this stage does not call `/me`.
8. **Report next steps.** The walkthrough prints the profile and resolved backend, then directs the operator to run `mural auth status` to confirm the credentials resolve and `mural auth login --profile <name>` to obtain tokens.

During `mural auth login` and `mural auth bootstrap` in `auto` mode, existing file credentials are promoted into the keyring when the keychain is reachable but empty for the profile: each key is copied and verified with a read-back before the file copy is removed, and any write or verification failure rolls back the keyring writes and keeps the file. Promotion is attempted once per profile per process and is skipped in non-interactive contexts (`MURAL_NONINTERACTIVE=1` or `CI=true`).

When `MURAL_NONINTERACTIVE=1` is set, `mural auth bootstrap` refuses to prompt and exits with a hint that points at `mural auth setup`.

## Devcontainer recipes

Pick the recipe that matches the runtime environment:

### Local Docker

Leave `MURAL_CREDENTIAL_BACKEND=auto`. When the container forwards a SecretService socket from the Linux host (or runs on macOS with Keychain forwarding), the keyring backend works inside the container. Otherwise the auto-fallback selects the file backend and emits a single WARN that explains the reason.

```bash
# devcontainer.json or compose env
MURAL_CREDENTIAL_BACKEND=auto
```

### GitHub Codespaces

Set `MURAL_CREDENTIAL_BACKEND=file`. Codespaces does not expose a reachable OS keychain to the workspace container; forcing the file backend avoids the auto-fallback WARN on every invocation and keeps credentials at mode `0600` inside the container.

```jsonc
// .devcontainer/devcontainer.json containerEnv
"MURAL_CREDENTIAL_BACKEND": "file"
```

### Remote-SSH

Set `MURAL_CREDENTIAL_BACKEND=file` unless a SecretService daemon is configured on the remote host (this is uncommon outside of full Linux desktops). The file backend keeps credentials on the remote machine where the OAuth loopback listener actually binds.

```bash
# ~/.ssh/environment on the remote host (requires PermitUserEnvironment)
MURAL_CREDENTIAL_BACKEND=file
```

### WSL2

Leave `MURAL_CREDENTIAL_BACKEND=auto` when WSLg and a SecretService implementation are available; otherwise set `MURAL_CREDENTIAL_BACKEND=file`. The Windows DPAPI keychain is not reachable from inside the WSL2 distribution, so `keyring` resolves through SecretService inside WSL when present.

```bash
# ~/.bashrc inside the WSL2 distribution
export MURAL_CREDENTIAL_BACKEND=auto
```

## Troubleshooting

* **No SecretService on Linux headless.** `mural auth status` reports `"keyring_available": false` with the reason in `keyring_error`. Set `MURAL_CREDENTIAL_BACKEND=file` for the workstation, or install and run a SecretService implementation (for example `gnome-keyring-daemon --components=secrets`) and re-run `mural auth login`.
* **Locked Keychain on macOS.** With `MURAL_CREDENTIAL_BACKEND=keyring`, `mural auth login` fails with the error the `keyring` package raises; in `auto` mode it warns `keyring backend unavailable for profile '<name>' (<error>); falling back to file backend at <path>` instead. Unlock the login keychain in Keychain Access and retry.
* **DPAPI failure on Windows.** `mural auth login` reports the error the `keyring` package raises (or, in `auto` mode, the fallback WARN above). The most common cause is running under a Windows service account that has no profile loaded. Set `MURAL_CREDENTIAL_BACKEND=file` for the service account, or run the command interactively under the operator account first.
* **Foreign-owned credential file refused.** The runtime raises `Refusing to load <path>: file is owned by uid <uid> (expected <uid>)`. Re-run `mural auth bootstrap` under the owning user account, or `chown` the file to the current user; the runtime intentionally refuses files owned by a different uid.
* **Mode-0600 enforcement is loud.** Setting `MURAL_ENV_FILE_RELAXED=1` emits a single WARN per credential file per process to surface the loosened constraint. The variable continues to skip mode-0600 enforcement; remove it from CI configuration once the environment is hardened.
* **Symlinked credential file.** The runtime refuses to follow a symlinked credential file (`O_NOFOLLOW` is set on open). The owner and mode checks are POSIX-only and are skipped on Windows. Replace the symlink with a regular file in the expected location, or update `MURAL_ENV_FILE` to point at the real path.

## Migration

Use `mural auth migrate` to move credentials between backends without re-running OAuth.

Forward migration (file → keyring):

```bash
mural auth migrate --to keyring --cleanup --force
```

`--cleanup` removes the migrated keys from the source credential file after the keyring write is verified, and deletes the file only when nothing else is left in it. `--force` is required because the source is the file backend, and `--cleanup` still asks for confirmation unless `--yes` is passed.
Without `--cleanup`, the file remains in place and the skill emits a single WARN per `(profile, selected backend)` per process noting that both backends now hold credentials. Subsequent reads prefer the keyring entry. While both backends hold credentials, a further `mural auth migrate` refuses to overwrite the destination unless `--force` is passed.

Reverse migration (keyring → file):

```bash
mural auth migrate --to file
```

Reverse migration writes the credentials back to `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` at mode `0600`. The source keyring entry is left in place by default; pass `--cleanup` to delete it (`--force` is not needed when the source is the keyring).

`--yes` skips the `--cleanup` confirmation prompt in either direction and is required when `MURAL_NONINTERACTIVE=1`, so pass it with `--cleanup` in CI. `--force` is needed only when the source is the file backend or both backends already hold credentials.

## Security model

This page reflects the threat model captured in [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/.github/plugins/experimentation/skills/experimental/mural/SECURITY.md).
Operators planning a production deployment should also review the [Enterprise Readiness Gaps](https://github.com/microsoft/hve-core/blob/main/.github/plugins/experimentation/skills/experimental/mural/SECURITY.md#enterprise-readiness-gaps) table, which records known limitations such as the absence of server-side token revocation on `mural auth logout` (G-EOP-1), the lack of certificate pinning for `app.mural.co` (G-TLS-1), and the operator-controlled `MURAL_ENV_FILE_RELAXED` escape hatch (G-INF-3).
The [TLS posture](https://github.com/microsoft/hve-core/blob/main/.github/plugins/experimentation/skills/experimental/mural/SECURITY.md#tls-posture) subsection in B2 documents how the skill validates the Mural endpoint's certificate (system trust store via Python's default `ssl.create_default_context()`, with no custom CA bundle, no pinning, and no mTLS).

These assets and adversaries are most relevant to credential storage:

* **A3 client ID and client secret** are the long-lived assets the keyring backend removes from the operator filesystem. **A2 refresh tokens** issued by `mural auth login` stay in the token store (`mural-token.json`, mode `0600`) with every backend. Mural refresh tokens currently do not rotate, so a leaked refresh token remains valid until revoked at the portal.
* **ADV-c backup and sync exfiltration** is the largest risk reduction the keyring backend delivers. Moving credentials out of `$XDG_CONFIG_HOME/hve-core/` removes the client secret from synced home directories, snapshot-based backups, and editor "open recent" indexes that read filesystem paths. It does not move the token store.
* **ADV-d stolen device** is partially mitigated when the keychain requires explicit unlock (Keychain on macOS, DPAPI tied to user logon, SecretService with a passphrase). Where the keychain is auto-unlocked at login, the residual risk equals that of `0600` filesystem storage.
* **ADV-a same-uid malware** is _not_ defended by either backend. A process running as the operator can call the same keyring API or read the credential file directly. Treat workstation hygiene as the controlling defense.

NIST SP 800-63B and OWASP ASVS V6.x both speak to credential storage practices that informed the design (keyring usage, restricted filesystem permissions, explicit reauthentication on suspicion of compromise). These references are informative; conformance with either standard requires additional environmental controls that are out of scope for the skill.

## Feedback

The credential storage redesign is experimental. Report bugs, surprising defaults, or platform-specific gaps through the [hve-core issue tracker](https://github.com/microsoft/hve-core/issues/new/choose). Include `mural auth status` output (with secrets redacted) and the operating system and devcontainer recipe in the report.

<!-- markdownlint-disable MD036 -->
_🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers._
<!-- markdownlint-enable MD036 -->
