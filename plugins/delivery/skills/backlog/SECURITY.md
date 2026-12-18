<!-- markdownlint-disable-file -->
# Backlog Skill Security Model

This document records the STRIDE threat model for the `backlog` skill's bundled executable runtime (`scripts/jira/scripts/jira.py`). Azure DevOps and GitHub operations in this skill use host-provided MCP tools or bounded host CLI invocations rather than bundled executable scripts, so the Jira REST CLI is the sole shipped script surface. The model is organized by trust bucket: CLI → Jira API (B1), environment and local-file credentials (B2), and CLI caller process (B3). Each bucket covers every STRIDE category with the in-code mitigations that address them. Assets and adversaries are enumerated first. Acknowledged enterprise readiness gaps are listed at the end.

The Jira CLI is a single-file, standard-library-only CLI. It performs no OAuth browser flow, runs no local listener, and spawns no subprocesses. Credentials are read from the process environment and may be loaded from an operator-managed local environment file without shell evaluation.

> **See also: repo-wide STRIDE model.** The [HVE Core skill security model registry](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md#skill-security-models) places this skill in the repository-wide threat model.

## Executive Summary

The `backlog` skill ships a single-file, standard-library-only Jira REST CLI (`scripts/jira/scripts/jira.py`). It reads an expiring Cloud API token or Data Center PAT from the environment or an operator-managed `~/.jira.env` file. Scoped Cloud mode binds requests to the fixed Atlassian resource origin; unscoped Cloud and Data Center retain validated configured origins. Mixed modes fail closed. The optional audit sink records the actor, operation, normalized origin, and auth mode, and is operationally sensitive.

### Security Posture Overview

| Dimension          | Value                                                                                                                                                                                                      |
|--------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Runtime surface    | Jira REST CLI (stdlib only), env/file credentials, no listener or subprocess                                                                                                                               |
| Trust buckets      | B1 CLI→Jira API, B2 environment/local-file credentials, B3 caller process                                                                                                                                  |
| Credentials        | Expiring Cloud token or Data Center PAT from env or protected local file                                                                                                                                   |
| Network egress     | HTTPS to validated `JIRA_BASE_URL` or fixed `https://api.atlassian.com`                                                                                                                                    |
| Open residual gaps | Highest residual severity: Medium (EoP-Med, Repudiation-Med, SupplyChain-Med, Tampering-Med, including Windows credential-file ACL reliance). See [Enterprise Readiness Gaps](#enterprise-readiness-gaps). |

## Contents

* [System Description](#system-description)
* [Trust Boundaries](#trust-boundaries)
* [Assets](#assets)
* [Adversaries](#adversaries)
* [Bucket B1: CLI → Jira API](#bucket-b1-cli--jira-api)
* [Bucket B2: Environment and local-file credentials](#bucket-b2-environment-and-local-file-credentials)
* [Bucket B3: CLI caller process](#bucket-b3-cli-caller-process)
* [Enterprise Readiness Gaps](#enterprise-readiness-gaps)
* [References](#references)

## System Description

### Components

1. `scripts/jira/scripts/jira.py` — a single-file CLI: parses arguments, resolves credentials from the environment, issues REST calls through a hardened opener, and prints JSON.
2. Hardened opener (`_OPENER` / `_NoRedirect`) — refuses 30x redirects. HTTPS is enforced earlier, by base-URL validation (`_canonicalize_base_url`), and response bodies are capped by `_read_response_body`.

### Data Flow

```mermaid
flowchart TD
    subgraph HOST["Operator Workstation / Runner (trust zone)"]
        CLI["scripts/jira/scripts/jira.py CLI"]
        ENVCRED["Cloud token / PAT / base URL<br/>Cloud mode + Cloud ID (env)"]
        ENVFILE["Operator-managed ~/.jira.env<br/>literal assignments"]
        OUT["JSON output / audit log"]
    end
    subgraph JIRA["Jira Instance (network boundary)"]
        API["Jira REST API"]
    end
    subgraph ATLASSIAN["Atlassian Resource API (network boundary)"]
        SCOPED["Scoped Jira Cloud REST API"]
    end
    ENVFILE -->|"bounded local file read"| CLI
    CLI -->|"reads per invocation"| ENVCRED
    CLI -->|"Bearer/Basic request (TLS, no-redirect)"| API
    CLI -->|"Scoped Basic request (TLS, no-redirect)"| SCOPED
    API -->|"issue payloads (untrusted)"| CLI
    CLI -->|"writes"| OUT
```

## Trust Boundaries

### Boundary Diagram

```text
┌───────────────────────────────────────────────┐
│ TRUST BOUNDARY: Operator Workstation / Runner │
│  ┌─────────┐   ┌─────────────┐   ┌──────────┐ │
│  │ jira CLI│   │ Env/file    │   │ JSON/    │ │
│  │         │   │ credentials │   │ audit out│ │
│  └─────────┘   └─────────────┘   └──────────┘ │
└────────────────────────┬──────────────────────┘
                         │ HTTPS (TLS, no-redirect)
           ┌─────────────▼──────────────────────────┐
           │ BOUNDARY: Jira Instance                │
           │  Jira REST API                         │
           └────────────────────────────────────────┘
           ┌────────────────────────────────────────┐
           │ BOUNDARY: Atlassian Resource API       │
           │  Scoped Jira Cloud REST API            │
           └────────────────────────────────────────┘
```

### Boundary Descriptions

| Boundary                      | Assets Protected                         | Controls Enforced                                                                                               |
|-------------------------------|------------------------------------------|-----------------------------------------------------------------------------------------------------------------|
| Operator Workstation / Runner | API token, environment file, output      | In-process literal parsing; POSIX owner/mode checks; non-blocking no-follow open; redaction; write-confirm gate |
| Jira Instance                 | Request/response integrity, bearer token | TLS (system trust store); `_NoRedirect`; origin-only base URL; capped JSON parser                               |
| Atlassian Resource API        | Scoped token, Cloud request integrity    | Fixed HTTPS origin; single-segment Cloud ID; `_NoRedirect`; capped JSON parser                                  |

## Assets

| Id | Asset                                   | Lifetime         | Notes                                                                                                                                               |
|----|-----------------------------------------|------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------|
| A1 | Jira API token / PAT                    | Operator-managed | Read from `JIRA_API_TOKEN` / PAT env at invocation. Sent as Bearer (Server/DC) or HTTP Basic (`email:token` base64, Cloud) in `Authorization`.      |
| A2 | Jira destination configuration          | Operator-managed | Scoped Cloud uses the fixed Atlassian resource origin; other modes use validated `JIRA_BASE_URL`.                                                   |
| A3 | Request/response bodies, issue payloads | Command lifetime | Server responses may include issue text, comments, and field data authored by other users; downstream automation must treat as untrusted.           |
| A4 | Diagnostic / audit output               | Command lifetime | stderr diagnostics and the optional audit log; must never contain unredacted secrets.                                                               |
| A5 | Local Jira environment file             | Operator-managed | Optional `~/.jira.env` containing supported assignments; read as data without shell evaluation. On Windows, ACL enforcement remains operator-owned. |

## Adversaries

| Id    | Adversary                                             | In-scope mitigations                                                                                                                                                 |
|-------|-------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| ADV-a | Same-uid malware on the operator workstation          | **Not defended.** A process running as the operator can read the environment directly. Workstation hygiene is the controlling defense.                               |
| ADV-b | Network attacker on the CLI ↔ Jira channel            | TLS with stdlib certificate validation; HTTP redirects refused (`_NoRedirect`); HTTPS required for non-loopback hosts; capped, content-type-checked response parser. |
| ADV-c | Hostile or malformed Jira server / response           | No-redirect opener; response size cap (`MAX_BODY_BYTES`); JSON content-type fail-closed; error bodies parsed-then-redacted before display.                           |
| ADV-d | Hostile caller process controlling argv / stdin / env | Inputs validated and URL-encoded; `JIRA_BASE_URL` canonicalized to origin-only; Basic-auth components ASCII-validated; stdin/JSON size-capped before parse.          |
| ADV-e | Different local user or substituted file path         | POSIX current-user ownership and mode checks; no-follow, non-blocking descriptor open; regular-file validation. Windows relies on user-only ACLs.                    |

## Bucket B1: CLI → Jira API

REST calls use `urllib.request` through a hardened opener. Scoped Cloud calls target the fixed Atlassian resource origin; unscoped Cloud and Data Center calls target validated `JIRA_BASE_URL`.

### Spoofing

* TLS certificate validation is enforced by the stdlib default `SSLContext` (system trust store).
* `JIRA_BASE_URL` is validated and normalized to an origin-only URL, rejecting embedded userinfo so a crafted value cannot impersonate a host with inline credentials (`_validate_base_url` / base-URL normalization).
* Scoped Cloud mode treats `JIRA_CLOUD_ID` as one bounded opaque path segment under `https://api.atlassian.com`; it cannot replace the request origin.

### Tampering

* TLS protects request and response bodies in transit.
* The shared opener `_OPENER` is built with `_NoRedirect`, which raises on any 30x so a redirect cannot silently retarget the request to another host.
* Interpolated path segments (project key, issue type id) are URL-encoded via `urllib.parse.quote(safe="")`; `max_results` is clamped; the issue key is matched against `ISSUE_KEY_PATTERN`.

### Repudiation

* Commands emit deterministic exit codes (`EXIT_SUCCESS`/`EXIT_FAILURE`/`EXIT_USAGE`) so automation can attribute outcomes.
* An optional audit record (`JIRA_AUDIT_LOG`) contains a timestamp, the actor, the subcommand, the HTTP method, the normalized destination origin, the auth mode, and the outcome (with the HTTP status and a redacted error summary on failure), while excluding request paths and Cloud IDs. The sink is operationally sensitive because internal hosts can appear in it; see Enterprise Readiness Gaps for integrity limitations.

### Information Disclosure

* The Bearer/Basic token is sent only in the `Authorization` header over TLS and is never logged.
* The token-bearing opener blocks 30x, preventing a hostile redirect from forwarding the `Authorization` header to a non-Jira origin (`_NoRedirect`).
* The response parser reads through a capped reader (`_read_response_body`, `_get_response_content_type`) and requires a JSON content type whenever the response carries a body; a missing or non-JSON content type on a non-empty body fails closed rather than being parsed as a token/payload. An empty 2xx body (for example `204 No Content` from a transition) is accepted without one.
* Remote error bodies are JSON-parsed first and only redacted for presentation (`_extract_error_message` → `_redact`), so structured extraction is preserved and secrets in error text are masked.
* `_redact` covers `Bearer`/`Basic`, `Authorization`/`Proxy-Authorization`/`X-API-Key`/`PRIVATE-TOKEN`/`Cookie`/`Set-Cookie`, and query-string secrets (`token`, `api_key` with or without its underscore, `access_token`, `private_token`). It additionally applies `_REDACT_PATTERNS`, which mask every `_REDACT_KEYS` entry in JSON shape (`"key": "value"`) and escaped JSON shape (`\"key\": \"value\"`), mask those keys plus `code` in bare form shape (`key=value`, with no leading `?` or `&` required) and percent-encoded form shape (`key%3Dvalue`), and mask Azure Blob SAS query strings. `code_challenge` is deliberately excluded because a PKCE challenge is public by design and masking it would corrupt an authorization URL.
* Transport failures raise `JiraAPIError`, whose `__str__` renders only the status, method, query-stripped resource, redacted summary, and a character-validated request ID. The raw response body, the query-bearing request URL, and the header dictionary are never part of the rendered string (`_scrub_url`, `_response_request_id`).
* `JiraClient.auth_header` carries `repr=False`, so `repr(client)`, f-string interpolation, and traceback frame dumps cannot surface the `Bearer <pat>` or `Basic <base64(email:api_token)>` credential.

### Denial of Service

* Response bodies are read through `_read_response_body` with a `MAX_BODY_BYTES` cap so a runaway upstream cannot exhaust memory.
* The request uses `REQUEST_TIMEOUT_SECONDS` so a stalled server cannot hang the CLI indefinitely.

### Elevation of Privilege

* The skill issues only the operations exposed by its explicit subcommands; there is no dynamic endpoint construction beyond validated, encoded path segments.

### TLS posture

The skill performs every Jira call through the stdlib opener with no custom `SSLContext`, CA-bundle flag, or certificate pinning. Operators inherit Python's default HTTPS behavior: validation uses the system trust store; custom internal CAs require `SSL_CERT_FILE`/`SSL_CERT_DIR`; there is no pinning or mTLS (recorded as G-TLS-1). HTTPS is required for non-loopback hosts; plaintext `http://` is refused even when `JIRA_ALLOW_INSECURE=1` is set. The bypass is limited to loopback hosts only. Write operations such as `create`, `update`, `transition`, and `comment` require explicit confirmation via `--confirm`/`--yes` or inherited `JIRA_CONFIRM_WRITES=1` before the credential file is read or a request is dispatched.

### Risk Rating

| Threat                                  | Likelihood | Impact | Residual Risk | Status                          |
|-----------------------------------------|------------|--------|---------------|---------------------------------|
| TLS MITM / hostile redirect retargeting | Low        | High   | Low           | Mitigated (TLS + `_NoRedirect`) |
| Plaintext HTTP to a non-loopback host   | Low        | High   | Low           | Mitigated (refused)             |
| Unconfirmed write operation             | Low        | Med    | Low           | Mitigated (confirm gate)        |
| Oversized-response memory exhaustion    | Low        | Low    | Low           | Mitigated (body cap + timeout)  |

## Bucket B2: Environment and local-file credentials

Credentials and the instance origin are read from the process environment per invocation (`JiraClient.from_environment`). Before client construction, the CLI may load absent supported Jira variables from the operator-managed `~/.jira.env` file. The parser reads assignments in-process without shell evaluation, preserves inherited variables, and never logs loaded values.

### Spoofing

* The base URL is parsed with `urllib.parse.urlsplit` and must use `http`/`https`; HTTPS is enforced for non-loopback hosts.

### Tampering

* The optional environment file must be a regular non-symlink file. On platforms with POSIX permission bits, group or other access is rejected before reading.
* On POSIX, the opened file must be owned by the current user. The descriptor is opened with no-follow and non-blocking flags where supported, then checked as a regular file before reading.
* The environment parser accepts assignments as literal data, limits file size, rejects malformed or unterminated assignments, and ignores keys outside the supported Jira variable set.
* `JIRA_BASE_URL` is rejected when it contains control characters, embedded userinfo, a query, a fragment, or a non-root path — it is reduced to an origin-only URL before any request is built.
* Cloud mode must be `unscoped` or `scoped`; scoped mode requires a validated single-segment Cloud ID, and PAT/Cloud credential conflicts fail before authorization-header construction.
* The HTTP Basic credential is constructed from validated components and the resulting header is ASCII-only, preventing header injection via newline- or control-bearing email/token values.

### Repudiation

* Missing or malformed credentials fail fast with a `ScriptError` and a usage exit code, so a misconfigured environment is attributable.

### Information Disclosure

* The CLI never writes tokens to disk or logs values loaded from the operator-managed environment file. The Basic-auth base64 value is used only to build the `Authorization` header.
* Audit records exclude the Cloud ID, request path, query, and credential material. The `actor` field is `JIRA_AUDIT_ACTOR` when set, otherwise the Cloud account email (`JIRA_USER_EMAIL`), otherwise `jira-pat`, so a Cloud audit sink carries the operator's email unless an actor is configured.

### Denial of Service

* The environment file is size-capped. Non-blocking open prevents a substituted FIFO from waiting for a writer on platforms that support the flag.

### Elevation of Privilege

* The token's effective permissions are governed entirely by Jira; the skill adds no privilege and cannot broaden scope.

### Risk Rating

| Threat                                          | Likelihood | Impact | Residual Risk                | Status                                                 |
|-------------------------------------------------|------------|--------|------------------------------|--------------------------------------------------------|
| Header injection via credential components      | Low        | Med    | Low                          | Mitigated (ASCII validation)                           |
| Base-URL host impersonation (embedded userinfo) | Low        | Med    | Low                          | Mitigated (origin-only)                                |
| Different-owner or non-regular credential file  | Low        | High   | Low on POSIX; Med on Windows | Mitigated on POSIX; operator-controlled ACL on Windows |

## Bucket B3: CLI caller process

The caller controls argv, environment, stdin, stdout, and stderr; the CLI treats that process as operator-controlled.

### Spoofing

* The CLI has no network listener or attach surface; it runs as the invoking OS user.

### Tampering

* Arguments are parsed with `argparse`; handlers validate identifiers and encode interpolated segments before issuing requests.
* JSON arguments are parsed through the JSON-argument helper, which enforces a size cap before `json.loads` so an oversized payload cannot be materialized in memory.

### Repudiation

* Usage and validation failures (including missing or malformed credentials) exit with `EXIT_USAGE` (2); authentication, transport, and other runtime failures exit with `EXIT_FAILURE` (1); an interrupt exits with 130. A calling step can separate a configuration error from a failed call, but not an authentication failure from another runtime failure without reading the redacted stderr message.

### Information Disclosure

* Command output is JSON-encoded Jira payloads; tokens never appear in normal output.
* Every process-stream write is funneled through `_emit` (stderr plus the `jira` logger), `_emit_stdout` (plain-text stdout), `_emit_structured_stdout` (JSON and selected-field stdout), or `_emit_debug_traceback`. `_emit`, `_emit_stdout`, and `_emit_debug_traceback` apply `_redact` before writing. `_emit_structured_stdout` writes data that `_print_result` and `_print_selected_fields` have already passed through `_sanitize_structured`, which replaces the value of every `_REDACT_KEYS` field at any depth; the regex rules in `_redact` are not applied there, so a credential embedded in free text of a Jira field is not masked in JSON output. A source-contract test (`tests/test_jira_helpers.py::test_source_print_calls_remain_in_emit_helpers`) asserts no `print` call exists outside those four helpers.
* `JIRA_DEBUG=1` enables a traceback on the failure path; the formatted traceback is redacted before it is written. `LOGGER.exception` is banned by a source-contract test because it would emit an unredacted traceback.
* Jira-authored text returned in output must be treated as untrusted by downstream automation; the CLI never interpolates it into model instructions.

### Denial of Service

* stdin and JSON payloads are size-capped before parsing; `max_results` pagination is clamped to a bounded value.

### Elevation of Privilege

* There is no command path that bypasses input validation or constructs an unencoded request URL from caller input.

### Risk Rating

| Threat                                  | Likelihood | Impact | Residual Risk | Status                              |
|-----------------------------------------|------------|--------|---------------|-------------------------------------|
| Oversized stdin / JSON payload          | Low        | Low    | Low           | Mitigated (size caps)               |
| Untrusted Jira text consumed downstream | Med        | Med    | Med           | By design (consumer responsibility) |
| Leaked token not revocable by the skill | Low        | High   | Med           | Accepted upstream (G-EOP-1)         |

## Enterprise Readiness Gaps

The following are known limitations recorded so operators can make informed deployment decisions. Severity ratings are the project's own assessment and are not equivalent to a CVSS score.

| Id      | Gap                                                                                                                                                                                                                                                                                                        | Severity        | Status                                                                                                      |
|---------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-----------------|-------------------------------------------------------------------------------------------------------------|
| G-REP-1 | The write-ahead attempt is fail-closed, but the outcome is best-effort and the operator-supplied file is not signed or append-only.                                                                                                                                                                        | Repudiation-Med | By design; integrate with host telemetry for tamper-evident logging.                                        |
| G-INF-1 | Redaction is regex-based and intentionally broad; it may over-redact benign diagnostic text. It is a defense-in-depth backstop, not a license to log secrets.                                                                                                                                              | InfoDisc-Low    | Accepted; operators should still avoid logging credential-bearing values.                                   |
| G-INF-2 | `_REDACT_KEYS` enumerates known credential field names; a novel or vendor-specific field name is masked only if it also matches the header, `Bearer`/`Basic`, or query-string rules.                                                                                                                       | InfoDisc-Low    | Accepted; extend `_REDACT_KEYS` as new credential shapes appear. `tests/test_jira_helpers.py` pins the set. |
| G-EOP-1 | The skill cannot revoke a leaked expiring Cloud API token or Data Center PAT; revocation is performed at Atlassian or the Jira instance.                                                                                                                                                                   | EoP-Med         | Upstream control; rotate or revoke at the provider on suspicion of compromise.                              |
| G-SUP-1 | The CLI has no runtime dependencies (`dependencies = []` in `scripts/jira/pyproject.toml`); the dev and fuzz groups are pinned with hashes in `scripts/jira/uv.lock`, but no SBOM is published for the skill, and the fuzz harness covers parsing and validation helpers, not the transport or auth paths. | SupplyChain-Med | Tracked at the repository level.                                                                            |
| G-TLS-1 | No certificate pinning for the Jira origin; TLS validation depends entirely on the system trust store.                                                                                                                                                                                                     | InfoDisc-Low    | Operator-acceptable for a managed Jira endpoint; documented for customers whose policy mandates pinning.    |
| G-TAM-1 | Windows does not expose POSIX ownership and mode checks through this loader, so credential-file access control depends on operator-managed user-only ACLs.                                                                                                                                                 | Tampering-Med   | Platform residual; keep the file under the user profile and restrict its ACL to that user.                  |

For an active issue tracker entry covering these gaps, see [microsoft/hve-core#2225](https://github.com/microsoft/hve-core/issues/2225).

## References

* [STRIDE Threat Model](https://learn.microsoft.com/azure/security/develop/threat-modeling-tool-threats)
* [OWASP Top 10 for Web Applications](https://owasp.org/www-project-top-ten/)
* [Jira REST API](https://developer.atlassian.com/cloud/jira/platform/rest/v3/)
* [Repository security model](https://github.com/microsoft/hve-core/blob/main/docs/security/security-model.md)

🤖 Crafted with precision by ✨Copilot following brilliant human instruction, then carefully refined by our team of discerning human reviewers.
