---
description: 'Mural CLI prerequisites, authentication variables, OAuth loopback setup, credential backends, token profiles, and out-of-band secrets managers.'
---

# Mural Authentication and Credential Setup

Read this reference before configuring OAuth credentials, switching profiles, selecting a credential backend, or troubleshooting login state. For fresh-session readiness checks and verdict handling, read [bootstrap.md](bootstrap.md). For the full threat model and enterprise readiness gaps, see [SECURITY.md](../SECURITY.md).

## Prerequisites

| Platform       | Runtime      | Tooling                                  |
|----------------|--------------|------------------------------------------|
| Cross-platform | Python 3.11+ | A registered Mural OAuth app (client ID) |

## Authentication Variables

| Variable                   | When required       | Purpose                                                                       |
|----------------------------|---------------------|-------------------------------------------------------------------------------|
| `MURAL_CLIENT_ID`          | Always              | OAuth client ID issued by the Mural developer portal                          |
| `MURAL_CLIENT_SECRET`      | Confidential client | OAuth client secret paired with the client ID                                 |
| `MURAL_REDIRECT_URI`       | Optional            | Override the default `http://localhost:8765/callback` loopback                |
| `MURAL_PROFILE`            | Optional            | Select a named profile in the multi-profile token store                       |
| `MURAL_SCOPES`             | Optional            | Override the default scope list requested at login (space-separated)          |
| `MURAL_BASE_URL`           | Optional            | Canonical production base or explicitly enabled HTTP loopback test endpoint   |
| `MURAL_ALLOW_INSECURE_API` | Optional            | Set to `1` only for an explicit HTTP loopback API endpoint with a port        |
| `MURAL_TOKEN_STORE`        | Optional            | Override the default token-store path                                         |
| `MURAL_ENV_FILE`           | Optional            | Explicit credential-file path that bypasses XDG resolution                    |
| `MURAL_ENV_FILE_RELAXED`   | Optional            | Set `1` to skip mode-0600 enforcement on the credential file (CI use only)    |
| `MURAL_NONINTERACTIVE`     | Optional            | Set `1` to make `mural auth bootstrap` refuse interactive prompts in scripts  |
| `MURAL_CREDENTIAL_BACKEND` | Optional            | Select credential backend: `auto` (default), `keyring`, `file`, or `env-only` |
| `MURAL_KEYRING_SERVICE`    | Optional            | Override keyring service name (default `hve-core/mural/{profile}`)            |
| `MURAL_KEYRING_BACKEND`    | Optional            | Force a specific `keyring` backend implementation for troubleshooting         |

Tokens persist to `%LOCALAPPDATA%\hve-core\mural-token.json` on Windows and `$XDG_DATA_HOME/hve-core/mural-token.json` (falling back to `~/.local/share/hve-core/mural-token.json`) on POSIX, with file mode `0600`.

## OAuth App Setup

`MURAL_BASE_URL` rejects arbitrary remote origins. Production calls target only `https://app.mural.co/api/public/v1`. Local API testing accepts `http://localhost:<port>/api/public/v1`, `http://127.0.0.1:<port>/api/public/v1`, or `http://[::1]:<port>/api/public/v1` only when `MURAL_ALLOW_INSECURE_API=1`. Authenticated API, OAuth token, and asset-upload requests refuse redirects.

Register a Mural OAuth app in the Mural developer portal before running `auth login`. The app's Redirect URL must match the loopback URI the skill listens on:

* Default: `http://localhost:8765/callback`.
* Override: whatever value `MURAL_REDIRECT_URI` is set to, using `localhost` or `127.0.0.1` (the IPv6 loopback `[::1]` is rejected).

Mural enforces exact-match redirect URI registration, so any drift between the registered URL and the runtime value causes the authorization server to refuse the request.

Run `mural auth bootstrap` for an interactive walkthrough that opens the Mural developer portal in a browser, prompts for Client ID and Client Secret, and writes them to `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` at mode `0600`. Subsequent CLI runs auto-load from this file when the matching environment variables are unset.

For non-interactive provisioning (CI or scripted setup), register a profile from the command line or environment instead:

```bash
python -m mural auth setup --client-id <CLIENT_ID> --profile default
```

```bash
MURAL_CLIENT_ID=<CLIENT_ID> python -m mural auth setup
```

The token store supports multiple named profiles. Select a profile with the global `--profile NAME` flag, the `MURAL_PROFILE` environment variable, or `mural auth use NAME`. `mural auth list` prints every configured profile and marks the active one.

A legacy single-profile cache (schema v1) migrates automatically to the v2 envelope on first read. The current `MURAL_CLIENT_ID` must match the client implied by the legacy file or migration is rejected so a token issued for one OAuth app cannot be reused under another.

Alongside the token store the skill maintains a sibling lockfile at `<token-store-path>.lock` (mode `0600`). The lockfile serializes concurrent CLI writers via the platform advisory lock. It contains no token material, is never deleted, and is safe to ignore.

## Credential Storage

The skill resolves credentials through a three-tier `env -> backend -> file` lookup. `MURAL_CREDENTIAL_BACKEND` selects the active backend:

* `auto` (default) prefers `keyring` when an OS keychain is reachable, and falls back to `file` with a one-shot WARN per profile when the keychain is unavailable or holds no usable credentials while the credential file does.
* `keyring` requires an OS keychain (Keychain on macOS, DPAPI on Windows, SecretService on Linux desktop) and fails closed when unreachable.
* `file` uses the mode-0600 credential file at `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env`.
* `env-only` reads only from process environment variables and never touches the keyring or credential file.

In `auto` mode, `mural auth login` and `mural auth bootstrap` promote file credentials into a reachable-but-empty keyring. Each key is copied and verified with a read-back before removing the file copy, any failure rolls back keyring writes and keeps the file, and promotion is skipped when `MURAL_NONINTERACTIVE=1` or `CI=true`.

Manage credentials with these `mural auth` subcommands:

* `mural auth status` prints JSON with token-store session fields (`authenticated`, `token_store`, `profile`, `granted_scopes`, `expires_at`, `has_refresh_token`) and credential fields (`credential_profile`, `credential_file`, `credential_file_exists`, `backend`, `backend_selector`, `keyring_available`, `keyring_backend`, `concurrent_state`).
  `authenticated` is true only when the active profile has a usable token-store session, whereas `backend_refresh_token` reports a refresh token stored in the keyring or credential file that blocks `auth login` without `--force` and is not used for requests.
* `mural auth logout [--profile NAME]` removes the profile's tokens from the token store and removes its credentials from the resolved backend unless `--keep-credentials` is passed. `--force` is required to delete from the file backend. Local logout does not revoke the refresh token server-side (gap G-EOP-1 in [SECURITY.md](../SECURITY.md)): revoke leaked refresh tokens manually at <https://app.mural.co/me/apps>.
* `mural auth migrate --to {keyring|file} [--profile NAME] [--cleanup] [--force] [--yes]` moves credentials between backends. `--cleanup` removes them from the source and prompts unless `--yes` is passed (`--yes` is required when `MURAL_NONINTERACTIVE=1`). `--force` is required with `--cleanup` when the source is the file backend, and to overwrite when both backends already hold credentials. Reverse migration (`--to file`) is supported.

### Devcontainer Backend Selection

| Environment       | Setting                                                                                                |
|-------------------|--------------------------------------------------------------------------------------------------------|
| Local Docker      | Leave `MURAL_CREDENTIAL_BACKEND=auto` (uses host SecretService on Linux desktops, otherwise `file`)    |
| GitHub Codespaces | Set `MURAL_CREDENTIAL_BACKEND=file` (no reachable OS keychain, keeps credentials at 0600 in container) |
| Remote-SSH        | Set `MURAL_CREDENTIAL_BACKEND=file` unless a SecretService daemon is configured on the remote host     |
| WSL2              | Leave `MURAL_CREDENTIAL_BACKEND=auto` with WSLg and SecretService, otherwise set `file`                |

For repository-level credential guides, see `docs/agents/mural/credentials.md` when available in a full checkout. That path does not resolve in a plugin or extension install. When unavailable, state that and rely on the backend-selection rules above.

## Login, Scopes, and Envelopes

Check local readiness before the first Mural operation in a session:

```bash
python -m mural doctor --require-scope murals:write
```

Repeat `--require-scope` for multi-scope sequences. `mural doctor` inspects only local working-directory, dependency, configuration, cached-login, and granted-scope state for the active profile (`--profile`, then `MURAL_PROFILE`, then `mural auth use`, then `default`).

Only a token-store session counts as logged in, matching `authenticated` in `mural auth status`. It never refreshes tokens, opens a browser, reads the keyring, or contacts Mural, and returns `ready`, `needs_setup`, `needs_login`, `needs_scope_upgrade`, `wrong_cwd`, or `deps_missing`.

Run loopback OAuth login once per workstation:

```bash
python -m mural auth login
```

The command opens the Mural authorization URL in the default browser, runs a short-lived loopback HTTP listener, exchanges the authorization code with PKCE, and writes access and refresh tokens to the token store. Subsequent commands refresh the access token automatically within 60 seconds of expiry. An `expires_at` value of `0` is a sentinel meaning refresh on the next authenticated request (written during v1 migration, omitted `expires_in`, or corrupted-file recovery).

By default, login requests read-only scopes. Pass `--write` to request `murals:write` for mutating commands:

```bash
python -m mural auth login --write
```

Granted scopes persist as `granted_scopes`. Mutating subcommands verify this list for the active profile at dispatch time and return `auth_scope_required` when a scope is missing. Re-authenticate with `auth login --write --force` because login without `--force` keeps an existing session unchanged.

Inspect current token state or clear stored tokens:

```bash
python -m mural auth status
```

```bash
# Local-only: deletes cached tokens. To revoke server-side, also remove the
# credential at https://app.mural.co/me/apps (see SECURITY.md gap G-EOP-1).
python -m mural auth logout
```

All `auth` subcommands emit a uniform JSON envelope with `--json` (and `auth status` always returns JSON including `profile`). `auth setup`, `auth use`, and `auth logout` envelopes share `{profile, token_store, status}` with status values `prepared`, `active`, `removed`, `absent`, or `cleared` (`auth logout --all` omits `profile` and adds `scope: "all"`). All token-store reads and writes run inside one cross-process file lock.

## Credential File Resolution and Secrets Managers

When environment variables are unset, Client ID and Client Secret load from a plain `KEY=VALUE` file resolved in this order:

1. `MURAL_ENV_FILE` (explicit override path, expands `~`).
2. `$XDG_CONFIG_HOME/hve-core/mural.{profile}.env` when `XDG_CONFIG_HOME` is set.
3. `%APPDATA%\hve-core\mural.{profile}.env` on Windows.
4. `~/.config/hve-core/mural.{profile}.env` as the final POSIX fallback.

The loader uses `env.setdefault(key, value)` so exported environment variables override file values without editing the file. There is no `~/.mural.env` legacy fallback. Copy any legacy file to `$XDG_CONFIG_HOME/hve-core/mural.default.env` and run `chmod 0600`.

On POSIX, the runtime refuses any credential file with group or world permission bits and instructs you to run `chmod 0600 <path>`. Set `MURAL_ENV_FILE_RELAXED=1` only in ephemeral CI containers, never on a workstation. `FileBackend._read_all` performs no shell expansion or `$VAR` interpolation. `mural auth status` reports `credential_file` and `credential_file_exists` without printing secrets.

For stronger at-rest protection, wrap invocations with an out-of-band secrets manager so the mode-0600 file never touches disk:

```bash
dotenvx run -f mural.encrypted.env -- python -m mural mural list --workspace <WS>
sops exec-env mural.sops.env 'python -m mural mural list --workspace <WS>'
MURAL_CLIENT_SECRET=$(pass show mural/client_secret) python -m mural auth login
```
