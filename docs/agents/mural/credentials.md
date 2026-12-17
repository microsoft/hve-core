# Mural Credentials (Opt-In Experimental)

:::warning Opt-In Experimental Skill

The `/mural` skill is distributed exclusively in the opt-in `hve-experimentation` plugin and is excluded from both the default `hve-core` bundle and the VS Code Marketplace extension (VSIX). Install `hve-experimentation` alongside `hve-core` or focused plugins, then invoke it explicitly as `/mural` (or `/hve-experimentation:mural` in VS Code) because it declares `disable-model-invocation: true`.

The `mural auth` subcommands, keyring-backed credential storage, and migration tooling on this page remain experimental. Validate behavior in a non-production workspace before wider adoption and report regressions through the [hve-core issue tracker](https://github.com/microsoft/hve-core/issues/new/choose).

:::

The `/mural` skill resolves credentials through an `env -> backend -> file` lookup. `MURAL_CREDENTIAL_BACKEND` selects the active backend, and `mural auth status` reports the resolved configuration. This page covers choosing a backend, interactive bootstrap, devcontainer recipes, troubleshooting, backend migration, and the underlying credential threat model. See the [Mural skill reference](../../reference/skills/mural) for board workflows and write-approval rules.

## Why Credential Storage Matters

The Mural OAuth flow stores sensitive secrets on the operator workstation: the OAuth client ID, the OAuth client secret (for confidential clients), and a long-lived refresh token. The credential backend selected on this page stores the client ID and client secret.

`mural auth login` writes access and refresh tokens to a separate token store, `mural-token.json`, at mode `0600` regardless of backend. The token store lives under `$XDG_DATA_HOME/hve-core/` (`~/.local/share/hve-core/` when unset) on POSIX and in the local application data folder (`AppData\Local\hve-core\`) on Windows, overridable with `MURAL_TOKEN_STORE`.

Keeping the client secret on disk at mode `0600` defends against same-tenant snooping while leaving it exposed to backups, sync utilities, and accidental copies. Moving the client secret into the OS keychain (Keychain on macOS, DPAPI on Windows, SecretService on Linux desktop) keeps the secret out of filesystem backups and lets per-process unlock prompts apply.

Because Mural refresh tokens do not rotate on use, a leaked token stays valid until revoked at the Mural portal, and `mural-token.json` must be protected as a secret in its own right.

## Backend Chooser

The skill selects a backend from `MURAL_CREDENTIAL_BACKEND`:

| Selector   | Behavior                                                                                                                                                                                                                                 |
|------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `auto`     | Default. Prefers `keyring` when an OS keychain is reachable and falls back to `file` with a one-shot WARN per profile when the keychain is unavailable or holds no credentials while a credential file exists                            |
| `keyring`  | Requires an OS keychain and fails closed when SecretService, macOS Keychain, or Windows DPAPI is unreachable                                                                                                                             |
| `file`     | Uses the mode-`0600` file at `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` (`~/.config/hve-core/` when unset, or `%APPDATA%\hve-core\` on Windows, overridable via `MURAL_ENV_FILE`). Fits headless containers and CI                  |
| `env-only` | Reads credentials exclusively from process environment variables, skipping keyring and credential files. Fits outer secret managers such as Azure Key Vault, AWS Secrets Manager, HashiCorp Vault, `dotenvx`, `sops exec-env`, or `pass` |

When no backend holds credentials and the token store has no refresh token, `mural auth status` prints `"authenticated": false` and exits non-zero, while `mural auth login` stops with `MURAL_CLIENT_ID is not set.` followed by the lookup order. Neither command bootstraps interactively. Run `mural auth bootstrap` (interactive) or `mural auth setup` (non-interactive) to provision credentials.

## Subcommands Reference

| Subcommand                                                                                        | Purpose                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
|---------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `mural auth status`                                                                               | Print a JSON summary of token-store fields (`authenticated`, `token_store`, `profile`, `granted_scopes`, `expires_at`, `has_refresh_token`) and credential fields (`credential_profile`, `credential_file`, `credential_file_exists`, `backend`, `backend_selector`, `keyring_available`, `keyring_backend`, `concurrent_state`, `backend_refresh_token`, plus `backend_error` or `keyring_error`). Exits non-zero when no backend holds credentials and the session has no refresh token. |
| `mural auth login [--write] [--scopes S] [--profile NAME] [--force]`                              | Run OAuth authorization code + PKCE against `http://localhost:8765/callback` and save tokens to `mural-token.json`. Requests read-only scopes unless `--write` or `--scopes` is passed. Pass `--force` to re-authenticate an existing session.                                                                                                                                                                                                                                             |
| `mural auth logout [--profile NAME \| --all] [--keep-credentials] [--force] [--json]`             | Remove the profile's tokens from the token store and, by default, its credentials from the resolved backend. `--keep-credentials` preserves backend credentials. `--force` is required to delete the credential file and does not affect keyring removals. Local logout does not revoke refresh tokens server-side (gap G-EOP-1). Revoke them at [https://app.mural.co/me/apps](https://app.mural.co/me/apps).                                                                             |
| `mural auth migrate --to {keyring\|file} [--profile NAME] [--cleanup] [--force] [--yes] [--json]` | Move credentials between backends. `--cleanup` removes source entries after a verified migration and asks for confirmation unless `--yes` is passed. `--force` is required with `--cleanup` when the source is `file`, and to overwrite when both backends already hold credentials.                                                                                                                                                                                                       |
| `mural auth bootstrap [--force] [--no-test] [--profile NAME]`                                     | Interactive walkthrough explaining Mural app registration, collecting client ID and secret, saving them to the backend, verifying read-back, and probing with a `client_credentials` grant (skip with `--no-test`). Does not run OAuth login.                                                                                                                                                                                                                                              |
| `mural auth setup --client-id <ID>`                                                               | Non-interactive provisioning for CI and scripted setup.                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `mural auth use NAME`                                                                             | Switch the active profile in the multi-profile token store.                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `mural auth list`                                                                                 | Print every configured profile and mark the active one.                                                                                                                                                                                                                                                                                                                                                                                                                                    |

## Bootstrap Walkthrough

Run `mural auth bootstrap` to onboard a workstation and register Mural app credentials. Follow up separately with `mural auth login` for OAuth tokens.

1. The CLI checks `MURAL_CLIENT_ID` in the active backend and exits without modifying anything if a value already exists unless `--force` is supplied.
2. It prints the Mural developer portal URL ([https://app.mural.co/me/apps](https://app.mural.co/me/apps)) and lists the loopback redirect URL (`http://localhost:8765/callback`) and scopes (`identity:read`, `workspaces:read`, `rooms:read`, `murals:read`, `templates:read`, `murals:write`, `templates:write`, and `rooms:write`).
3. It makes a best-effort attempt to open the portal in your default browser without aborting if no browser is available.
4. It prompts for the client ID (echoed) and client secret (read via `getpass` and never echoed).
5. It writes credentials via the backend resolved from `MURAL_CREDENTIAL_BACKEND` (default `auto`), emitting one WARN if `auto` falls back to `file`.
6. It reads the client ID back from the backend to confirm the write persisted cleanly.
7. Unless `--no-test` is passed, it posts a `client_credentials` grant to confirm Mural accepts the pair without minting a user access token or calling `/me`.
8. It prints the profile, resolved backend, and next commands (`mural auth status` and `mural auth login --profile <name>`).

During `mural auth login` and `mural auth bootstrap` in `auto` mode, existing file credentials promote automatically into an empty reachable keyring: each key is copied and verified by read-back before removing the file copy, and any failure rolls back keyring writes while keeping the file.

Promotion runs at most once per profile per process and is skipped when `MURAL_NONINTERACTIVE=1` or `CI=true`. When `MURAL_NONINTERACTIVE=1` is set, `mural auth bootstrap` refuses to prompt and points to `mural auth setup`.

## Devcontainer Recipes

Pick the recipe matching your runtime environment:

### Local Docker

Leave `MURAL_CREDENTIAL_BACKEND=auto`. When the container forwards a SecretService socket from Linux (or Keychain forwarding on macOS), `keyring` works inside the container. Otherwise `auto` falls back to `file` and emits a single WARN explaining why.

```bash
# devcontainer.json or compose env
MURAL_CREDENTIAL_BACKEND=auto
```

### GitHub Codespaces

Set `MURAL_CREDENTIAL_BACKEND=file`. Codespaces does not expose an OS keychain to the workspace container, so selecting `file` avoids repeated auto-fallback warnings and keeps credentials at mode `0600` inside the container.

```jsonc
// .devcontainer/devcontainer.json containerEnv
"MURAL_CREDENTIAL_BACKEND": "file"
```

### Remote-SSH

Set `MURAL_CREDENTIAL_BACKEND=file` unless a SecretService daemon runs on the remote host. The file backend keeps credentials on the remote machine where the OAuth loopback listener binds.

```bash
# ~/.ssh/environment on the remote host (requires PermitUserEnvironment)
MURAL_CREDENTIAL_BACKEND=file
```

### WSL2

Leave `MURAL_CREDENTIAL_BACKEND=auto` when WSLg and a SecretService daemon are available, or set `MURAL_CREDENTIAL_BACKEND=file`. Windows DPAPI is unreachable from inside WSL2, so `keyring` resolves through SecretService inside WSL when present.

```bash
# ~/.bashrc inside the WSL2 distribution
export MURAL_CREDENTIAL_BACKEND=auto
```

## Troubleshooting

| Symptom                               | Cause and remediation                                                                                                                                                                             |
|---------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| No SecretService on headless Linux    | `mural auth status` reports `"keyring_available": false` with `keyring_error`. Set `MURAL_CREDENTIAL_BACKEND=file`, or start a SecretService daemon (`gnome-keyring-daemon --components=secrets`) |
| Locked Keychain on macOS              | `keyring` mode fails with the keyring package error, while `auto` warns and falls back to `file`. Unlock the login keychain in Keychain Access and retry                                          |
| DPAPI failure on Windows              | Common under service accounts without a loaded user profile. Set `MURAL_CREDENTIAL_BACKEND=file` for the service account or run interactively under an operator account                           |
| Foreign-owned credential file refused | The CLI refuses files owned by another uid on POSIX. Re-run `mural auth bootstrap` under the owning account or `chown` the file to the current user                                               |
| Loud mode-0600 warning                | Setting `MURAL_ENV_FILE_RELAXED=1` emits a single WARN per credential file per process while skipping mode-0600 enforcement. Remove it once the environment is hardened                           |
| Symlinked credential file refused     | On POSIX, files open with `O_NOFOLLOW` so symlinks are rejected (owner and mode checks do not run on Windows). Replace the symlink with a regular file or point `MURAL_ENV_FILE` to the real path |

## Migration

Use `mural auth migrate` to move credentials between backends without re-running OAuth.

Forward migration (`file` to `keyring`):

```bash
mural auth migrate --to keyring --cleanup --force
```

`--cleanup` removes migrated keys from the credential file after verifying the keyring write and deletes the file when no other entries remain. `--force` is required when the source is `file`, and `--cleanup` asks for confirmation unless `--yes` is passed. Without `--cleanup`, the file stays in place, reads prefer `keyring`, a single WARN notes concurrent storage, and subsequent migrations refuse to overwrite until `--force` is supplied.

Reverse migration (`keyring` to `file`):

```bash
mural auth migrate --to file
```

Reverse migration writes credentials to `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` at mode `0600`. The source keyring entry stays intact unless `--cleanup` is passed (`--force` is not needed when migrating from `keyring`). Pass `--yes` alongside `--cleanup` in CI or whenever `MURAL_NONINTERACTIVE=1`.

## Security Model

This page reflects the STRIDE threat model captured in [SECURITY.md](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/mural/SECURITY.md).

Before production adoption, review [Enterprise Readiness Gaps](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/mural/SECURITY.md#enterprise-readiness-gaps), including the lack of server-side token revocation on `mural auth logout` (G-EOP-1), the absence of certificate pinning for `app.mural.co` (G-TLS-1), and the `MURAL_ENV_FILE_RELAXED` escape hatch (G-INF-3).

The [TLS posture](https://github.com/microsoft/hve-core/blob/main/plugins/experimentation/skills/mural/SECURITY.md#tls-posture) section documents certificate validation using Python's default `ssl.create_default_context()` against the system trust store without custom CA bundles, pinning, or mTLS.

| Threat-model item          | Security posture                                                                                                                                                                          |
|----------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| A3 client ID and secret    | Long-lived assets moved off the filesystem by the `keyring` backend. A2 refresh tokens stay in `mural-token.json` (mode `0600`) across all backends and do not rotate on use              |
| ADV-c backup and sync leak | Primary risk reduced by `keyring`, keeping client secrets out of synced home folders, snapshots, and editor indexes while leaving `mural-token.json` requiring protection                 |
| ADV-d stolen device        | Partially mitigated when the keychain requires explicit unlock (macOS Keychain, Windows DPAPI tied to logon, passphrase-locked SecretService). Auto-unlocked keychains match `0600` files |
| ADV-a same-uid malware     | Not mitigated by either backend because any process running as the operator can call the keyring API or read the file directly. Workstation hygiene remains the main defense              |

NIST SP 800-63B and OWASP ASVS V6.x informed credential storage practices (keychain usage, restricted file permissions, and reauthentication on suspected compromise). Conformance with either standard requires environmental controls outside the skill's scope.

## Feedback and Related Links

Report bugs or platform gaps through the [hve-core issue tracker](https://github.com/microsoft/hve-core/issues/new/choose), including redacted `mural auth status` output, operating system, and devcontainer recipe.

* [Mural skill reference](../../reference/skills/mural): Board commands, fresh-session `mural doctor` checks, and human write-approval gates.
* [Choosing a plugin](../../plugins/hve-core#choose-a-plugin): How opt-in `hve-experimentation` combines with `hve-core` or focused plugins.

---

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
