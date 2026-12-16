---
description: 'Mural CLI quick-start operations, parented widget creation, containment verification verdicts, JSON patching, and destination control-plane details.'
---

# Mural Board Workflows and Quick Start

Read this reference when running routine workspace reads, creating or patching widgets, verifying parent containment, or wiring destination dispatch requests. For seeding boards from source artifacts, also read [seeding-patterns.md](seeding-patterns.md), [writing-style.md](writing-style.md), and [writeback-hygiene.md](writeback-hygiene.md).

## Reading Workspaces and Murals

Authenticate once per workstation (see [authentication.md](authentication.md)):

```bash
python -m mural auth login
```

List workspaces visible to the authenticated user:

```bash
python -m mural workspace list --fields id,name
```

List murals in a workspace:

```bash
python -m mural mural list --workspace <WORKSPACE_ID> --fields id,title
```

## Creating Widgets and Verifying Containment

Create a sticky-note widget from inline arguments:

```bash
python -m mural widget create sticky-note \
  --mural <WORKSPACE_ID>.<MURAL_ID> \
  --x 100 --y 200 --width 138 --height 138 \
  --text 'Draft idea'
```

Create a sticky note inside a parent area so the CLI reads the widget back and reports a `containment_verification` verdict:

```bash
python -m mural widget create sticky-note \
  --mural <WORKSPACE_ID>.<MURAL_ID> \
  --x 100 --y 200 --text 'Draft idea' \
  --parent-id <AREA_ID>
```

Empty or whitespace-only `--parent-id` values are rejected at argument parse time.

| Verdict Category | Values                                                                                                          | Behavior                                                 |
|------------------|-----------------------------------------------------------------------------------------------------------------|----------------------------------------------------------|
| Success          | `parent_match` (persisted `parentId`), `area_chain_match` (reachable via area chain), `geometry_match` (inside) | Command succeeds                                         |
| Failure          | `parent_mismatch`, `geometry_mismatch`                                                                          | Exits non-zero so callers can stop and re-anchor         |
| Inconclusive     | `readback_failed`, `inconclusive`                                                                               | Verify board state manually before continuing bulk steps |

## Patching Widgets and Human-Record Protection

Patch a widget from a JSON file (preferred over inline `--body` in PowerShell, where single-quoted JSON is reinterpreted by the shell):

```bash
python -m mural widget update \
  --mural <WORKSPACE_ID>.<MURAL_ID> \
  --widget <WIDGET_ID> \
  --body-file ./patch.json
```

`--body` and `--body-file` are mutually exclusive. When a patch includes `parentId`, `widget update` also emits a `containment_verification` verdict.

Update, delete, and bulk-update operations protect existing widgets by default. A widget without the reserved `authored-by-ai` tag returns `human_authored_widget_protected` (exit 77) before mutation. `--force-human` is the explicit per-call override and requires explicit human approval. Existing-widget destination writeback is limited to `tags`, `hyperlink`, and `parentId`, and never changes `text`.

## Destination Control Plane

The `mural._destinations` module loads the authoritative destination registry ([assets/destinations/registry.yml](../assets/destinations/registry.yml)) and optional `dt-sections.yml` override with a safe structured parser (`yaml.safe_load`). Callers create a `DispatchRequest` with explicit destination and action intent, then pass injected adapters to `dispatch_destination`.

* Missing or ambiguous intent produces a no-dispatch result.
* A recorded external identifier and idempotency key resume an interrupted transaction without issuing a duplicate adapter create.
* This control plane implements no real destination adapter. Its pytest suite uses local test doubles and proves local routing, lifecycle projection, metadata-only writeback, source-preserving hydration, and recovery behavior only. It does not prove native Mural behavior, target-system effects, or production loop closure.

See [destinations.md](destinations.md) for registry fields, intent axes, and loop-closure definitions.
