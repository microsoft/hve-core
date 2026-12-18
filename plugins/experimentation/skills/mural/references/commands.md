---
description: 'Full Mural CLI command catalog synced with _build_parser, widget creator arguments, Areas API fallback, sysexits status codes, and troubleshooting.'
---

# Mural CLI Command Reference

Read this reference when looking up exact CLI subcommands, required widget arguments, output formatting flags, exit codes, or troubleshooting errors.

## Available Commands

The table below is the source-of-truth contract between this reference and the CLI argument parser. The drift guard at `tests/test_skill_doc_sync.py` walks `_build_parser` and asserts that every parser subcommand appears in the anchor block and no extra commands appear here.

<!-- COMMANDS:BEGIN -->
| Command                             | Description                                                                                                              |
|-------------------------------------|--------------------------------------------------------------------------------------------------------------------------|
| `mural doctor`                      | Check local setup, authentication, and required OAuth scope readiness without contacting Mural                           |
| `mural auth`                        | OAuth 2.0 + PKCE authentication helpers                                                                                  |
| `mural auth login`                  | Interactive loopback OAuth login                                                                                         |
| `mural auth setup`                  | Register a profile (non-interactive, env- or arg-driven)                                                                 |
| `mural auth bootstrap`              | Interactively create a per-user credential file (one-time setup)                                                         |
| `mural auth list`                   | List configured profiles                                                                                                 |
| `mural auth use`                    | Set the active profile                                                                                                   |
| `mural auth logout`                 | Delete the local token store                                                                                             |
| `mural auth status`                 | Show current auth status                                                                                                 |
| `mural auth migrate`                | Move stored credentials between the keyring and file backends                                                            |
| `mural workspace`                   | Workspace operations                                                                                                     |
| `mural workspace list`              | List workspaces                                                                                                          |
| `mural workspace get`               | Get a workspace                                                                                                          |
| `mural room`                        | Room operations                                                                                                          |
| `mural room list`                   | List rooms in a workspace                                                                                                |
| `mural room get`                    | Get a room                                                                                                               |
| `mural room create`                 | Create a room in a workspace                                                                                             |
| `mural mural`                       | Mural operations                                                                                                         |
| `mural mural list`                  | List murals in a workspace                                                                                               |
| `mural mural get`                   | Get a mural                                                                                                              |
| `mural mural create`                | Create a mural in a room                                                                                                 |
| `mural mural duplicate`             | Duplicate a mural and return the new mural id                                                                            |
| `mural mural clone-with-tags`       | Duplicate a mural and replay its tag manifest on the new mural                                                           |
| `mural mural poll`                  | Poll a mural until a dotted-path condition matches                                                                       |
| `mural mural archive`               | Archive a mural (status=archived)                                                                                        |
| `mural mural unarchive`             | Unarchive a mural (status=active)                                                                                        |
| `mural mural find`                  | Search murals by title (trigram similarity)                                                                              |
| `mural mural repair-tag-drift`      | Re-assert reserved tags on widgets in a mural                                                                            |
| `mural template`                    | Template operations                                                                                                      |
| `mural template list`               | List available custom templates (registry-backed placeholder until live API support lands)                               |
| `mural template instantiate`        | Create a new mural from a template                                                                                       |
| `mural template create`             | Create a template from an existing mural                                                                                 |
| `mural widget`                      | Widget operations                                                                                                        |
| `mural widget list`                 | List widgets on a mural                                                                                                  |
| `mural widget get`                  | Get a single widget                                                                                                      |
| `mural widget update`               | Patch a widget with a JSON body                                                                                          |
| `mural widget delete`               | Delete a widget                                                                                                          |
| `mural widget create-bulk`          | Create up to 1000 widgets from a JSON file with optional `--atomic` abort                                                |
| `mural widget create`               | Create a widget by type                                                                                                  |
| `mural widget create sticky-note`   | Create a sticky-note widget                                                                                              |
| `mural widget create textbox`       | Create a textbox widget                                                                                                  |
| `mural widget create shape`         | Create a shape widget                                                                                                    |
| `mural widget create arrow`         | Create an arrow widget                                                                                                   |
| `mural widget create image`         | Upload an image and create a widget                                                                                      |
| `mural widget get-with-context`     | Get a widget plus area-chain and siblings                                                                                |
| `mural widget list-with-context`    | List widgets including area-chain ancestry                                                                               |
| `mural tag`                         | Tag operations                                                                                                           |
| `mural tag list`                    | List tags on a mural                                                                                                     |
| `mural tag create`                  | Create a tag on a mural                                                                                                  |
| `mural tag apply`                   | Apply a tag to a widget                                                                                                  |
| `mural tag remove`                  | Remove a tag from a widget                                                                                               |
| `mural area`                        | Area operations                                                                                                          |
| `mural area list`                   | List areas on a mural, auto-falling back to `/widgets?type=area` when the dedicated endpoint returns 404                 |
| `mural area get`                    | Get a single area (caches result), auto-falling back to `/widgets/{area}` when the dedicated endpoint returns 404        |
| `mural area create`                 | Create an area on a mural                                                                                                |
| `mural area probe`                  | Probe area z-order visibility: create a disposable sticky, return a binding and occlusion verdict, then delete it        |
| `mural layout`                      | Layout placement operations                                                                                              |
| `mural layout grid`                 | Place widgets in a grid layout                                                                                           |
| `mural layout cluster`              | Place widgets in a cluster layout                                                                                        |
| `mural layout column`               | Place widgets in a column layout                                                                                         |
| `mural layout row`                  | Place widgets in a row layout                                                                                            |
| `mural compose`                     | Composite Design Thinking operations                                                                                     |
| `mural compose bootstrap-dt-board`  | Create or reuse a Design Thinking mural                                                                                  |
| `mural compose bootstrap-ux-board`  | Provision the five UX research areas on an existing mural (idempotent by area title)                                     |
| `mural compose populate-dt-section` | Populate a Design Thinking section area                                                                                  |
| `mural compose affinity-cluster`    | Place pre-clustered items as affinity clusters                                                                           |
| `mural compose parking-lot-sweep`   | List parked widgets in a mural                                                                                           |
| `mural compose workspace-summary`   | Summarize a workspace                                                                                                    |
| `mural lineage`                     | Lineage operations                                                                                                       |
| `mural lineage lookup`              | Look up widgets by Design Thinking lineage marker                                                                        |
| `mural workspace search`            | Full-text search murals in a workspace                                                                                   |
| `mural widget update-bulk`          | Patch up to 1000 widgets concurrently with optional `--atomic` abort                                                     |
| `mural widget diff`                 | Diff a local snapshot against live state, and with `--apply` push the snapshot back (`--atomic` aborts on first failure) |
| `mural spatial`                     | Spatial query operations                                                                                                 |
| `mural spatial widgets-in-shape`    | Filter widgets contained by a shape (frame, area, or widget)                                                             |
| `mural spatial widgets-in-region`   | Filter widgets inside an axis-aligned rectangle                                                                          |
| `mural spatial pairwise-overlaps`   | Find overlapping widget pairs (reserved)                                                                                 |
| `mural spatial cluster`             | Cluster widgets by spatial proximity (reserved)                                                                          |
| `mural spatial sort-along-axis`     | Sort widgets along an axis (reserved)                                                                                    |
| `mural spatial arrow-graph`         | Build a graph from arrow widgets (reserved)                                                                              |
| `mural voting`                      | Voting session operations                                                                                                |
| `mural voting session-create`       | Create a voting session from a JSON file                                                                                 |
| `mural voting session-get`          | Get a voting session                                                                                                     |
| `mural voting session-list`         | List voting sessions on a mural                                                                                          |
| `mural voting session-open`         | Open a voting session (status=active)                                                                                    |
| `mural voting session-close`        | Close a voting session (status=closed)                                                                                   |
| `mural voting session-delete`       | Delete a voting session                                                                                                  |
| `mural voting results`              | Fetch voting session results                                                                                             |
| `mural voting poll`                 | Poll a voting session until a condition matches                                                                          |
<!-- COMMANDS:END -->

## Widget Creator Arguments and Output Flags

| Command                           | Required arguments                                                            |
|-----------------------------------|-------------------------------------------------------------------------------|
| `mural widget create sticky-note` | `--mural --x --y --text` (`--width --height --shape --style` optional)        |
| `mural widget create textbox`     | `--mural --x --y --text` (`--width --height --style` optional)                |
| `mural widget create shape`       | `--mural --x --y --shape` (`--width --height --text --style` optional)        |
| `mural widget create arrow`       | `--mural --x1 --y1 --x2 --y2` (`--style` optional)                            |
| `mural widget create image`       | `--mural --x --y --file --alt-text` (`--width --height --title` optional)     |
| `mural widget update`             | `--mural --widget` plus exactly one of `--body` or `--body-file` (JSON patch) |
| `mural widget delete`             | `--mural --widget`                                                            |

For `tags` mutations on an existing widget, use `mural tag apply` and `mural tag remove` rather than `mural widget update --body '{"tags":[...]}'`. Those commands perform read-modify-write merges, retries on convergence failure, and reserved-tag protection (`authored-by-ai` and related prefixes). A 404 from `mural widget update` indicates that the widget id no longer exists on the target mural, so verify the id rather than assuming the `tags` field is unsupported.

Every read command accepts `--fields` with a comma-separated list of dotted field paths (for example `--fields id,name,workspaceId`). `--format` selects `json` (default) or `table`. Use `--quiet` to silence informational stderr and `--json` to force JSON output on stdout regardless of TTY detection. Color follows `--color`, then `NO_COLOR`, then `FORCE_COLOR`, then TTY autodetection.

When color is active, human-readable stderr messages are styled by severity (errors in bold red, warnings in yellow, informational messages in cyan, debug messages dimmed) after redaction. Color never applies to stdout, JSON error envelopes, or logger records, and `--json` disables it. On Windows, color applies only when the console supports ANSI sequences.

## Areas API Surface

Mural exposes two routes that return area records. The CLI uses the dedicated endpoint first and falls back to the widgets endpoint on HTTP 404 for legacy boards where the dedicated route is absent. Non-404 errors propagate unchanged. A single `WARNING` log line per process per mural records the first fallback, and fallback records seed `_area_cache` so subsequent `mural area get` lookups stay O(1).

| Route                                | Role                                                                                |
|--------------------------------------|-------------------------------------------------------------------------------------|
| `GET /murals/{id}/areas`             | Default. Used first by `mural area list` and `mural area get`.                      |
| `GET /murals/{id}/widgets?type=area` | Auto-fallback on HTTP 404. Records seed `_area_cache` to preserve cache invariants. |

## Exit Status

The CLI returns BSD `sysexits.h` codes so callers can inspect `$?` directly.

| Code | Meaning                                                          |
|------|------------------------------------------------------------------|
| 0    | Success                                                          |
| 1    | Generic or unexpected runtime error                              |
| 2    | `argparse` usage error (missing or invalid arguments)            |
| 64   | `EX_USAGE`: validation rejected by the CLI before any HTTP call  |
| 65   | `EX_DATAERR`: area capacity exceeded, refuses to coerce          |
| 69   | `EX_UNAVAILABLE`: Mural API or upstream dependency unreachable   |
| 70   | `EX_SOFTWARE`: internal error (programming bug, asserts)         |
| 75   | `EX_TEMPFAIL`: transient failure, retry is appropriate           |
| 77   | `EX_NOPERM`: authentication or authorization failure (401 / 403) |
| 78   | `EX_CONFIG`: required environment variable missing or invalid    |
| 130  | Interrupted by `SIGINT` (Ctrl-C)                                 |
| 141  | `SIGPIPE`: downstream pipe closed (for example piped to `head`)  |

## Troubleshooting

| Symptom                                                                                               | Likely cause                                                                                                                            | Resolution                                                                                                                                       |
|-------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------|
| `MURAL_CLIENT_ID is not set`                                                                          | OAuth client ID is missing                                                                                                              | Export `MURAL_CLIENT_ID` for the registered Mural app                                                                                            |
| `Authorization required` from any command                                                             | Token store is missing or refresh has failed                                                                                            | Re-run `python -m mural auth login`                                                                                                              |
| `HTTP 401` after a refresh attempt                                                                    | Refresh token has been revoked or has expired                                                                                           | Run `python -m mural auth logout` then `auth login`                                                                                              |
| `HTTP 429` retries logged to stderr                                                                   | Mural rate-limit ceiling reached                                                                                                        | The client backs off automatically. Reduce concurrent calls if warnings persist                                                                  |
| `Invalid mural id`                                                                                    | Mural identifier is not in `<workspace>.<mural>` form                                                                                   | Use the full dotted identifier returned by `mural mural list`                                                                                    |
| `Asset URL rejected`                                                                                  | Image upload target failed the SSRF allowlist                                                                                           | Use the upload URL returned by Mural's image asset endpoint                                                                                      |
| `widget create-bulk` reports items in `failed[]`                                                      | One or more per-widget POSTs returned an error response                                                                                 | Inspect each entry's `error` field for the failure reason. Retry failed items or rerun with `--atomic` to abort on the first failure             |
| `unrecognized arguments: --output FILE`                                                               | `_add_output_flags` registers `--format`, `--quiet`, `--color`, and `--json` only, with no `--output` flag                              | Use `--format json` (or `--format table`) and redirect stdout via the shell (`> path`)                                                           |
| `Payload file '@path' not found`                                                                      | `_load_payload_file` resolves the literal argument as a filesystem path, without `@path` or `-` shortcuts                               | Pass a literal filesystem path without `@` and do not pass `-` for stdin                                                                         |
| Scripts matching only `{"ok": true}` miss `widget delete` results                                     | `widget delete` returns both `{"ok": true}` and `{"deleted": "<id>"}` envelopes                                                         | Match either envelope key rather than assuming a single response shape                                                                           |
| `HTTP 400` from `widget create-bulk` for sticky-note items containing `shape`, `style`, or `parentId` | The bulk create surface for `sticky-note` accepts only the per-type create payload, rejecting styling and parenting metadata at the API | Use create, then `widget update-bulk` (parentId, position, size, color), then `tag apply` instead of inlining metadata into `widget create-bulk` |
