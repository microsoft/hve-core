---
description: 'Planned Mural REST API capabilities, required OAuth scopes, and post-v1 architectural deferrals for the Mural skill.'
---

# Mural Skill Roadmap and Deferrals

Read this reference when checking whether a Mural REST API feature is shipped, planned, or deferred past v1.

## Roadmap and Unsupported Surface

Items appear in expected delivery order with the OAuth scope each capability requires so callers can pre-authorize scopes as commands ship.

| #  | Capability             | Description                                                                                                                                                | Required scope                     |
|----|------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------------|
| 1  | Bulk widget update     | Shipped as `mural widget update-bulk` (chunked PATCH with per-item error capture)                                                                          | `murals:write`                     |
| 2  | Asset upload macro     | Shipped as part of `mural widget create-image` (asset-upload plus image-widget two-step in one call)                                                       | `murals:write`                     |
| 3  | Cursor pagination      | Shipped as `--limit` / `--page-size` / `--max-pages` on list endpoints (transparent `next`-cursor following with `--max-pages 1` to disable for debugging) | Inherits the underlying read scope |
| 4  | Search                 | Shipped as `mural find` (canonical) and `mural workspace search` (legacy alias)                                                                            | `murals:read`                      |
| 5  | Workspace summary      | Shipped as `mural workspace summary` (rooms, recent murals, and member counts in one call)                                                                 | `murals:read`                      |
| 6  | Template instantiate   | Shipped as `mural template instantiate`                                                                                                                    | `murals:write` + `templates:read`  |
| 7  | Custom template create | Shipped as `mural template create` (promote a mural to a reusable custom template)                                                                         | `templates:write`                  |
| 8  | Tags                   | Shipped as `mural widget tag merge` plus session-tracked drift repair (additive and removal merges with conflict retries)                                  | `murals:write`                     |
| 9  | Voting                 | Shipped as `mural voting *` (raw helpers plus composite run command)                                                                                       | `murals:write`                     |
| 10 | Auto-layout primitives | Shipped as `mural layout grid`, `mural layout cluster`, `mural layout column`, and `mural layout row` (canonical hashing plus overflow detection)          | `murals:write`                     |
| 11 | Archive workflow       | Shipped as `mural mural archive` (idempotent state toggle with reason recording)                                                                           | `murals:write`                     |
| 12 | Parking-lot sweep      | Shipped as `mural compose parking-lot-sweep` (collect off-canvas or orphaned widgets into a session area)                                                  | `murals:write`                     |
| 13 | DT lineage lookup      | Shipped as `mural lineage lookup` (parse and aggregate `[dt:method=N section=S run=R]` markers across widgets)                                             | `murals:read`                      |
| 14 | Polling helper         | Generic change-detection loop over `GET /murals/{muralId}` ETag with bounded backoff                                                                       | `murals:read`                      |
| 15 | Visitor settings       | Read and patch per-mural visitor access (link share, password, expiry)                                                                                     | `murals:write`                     |
| 16 | Comments               | List, create, and resolve mural comments                                                                                                                   | `murals:read` / `murals:write`     |
| 17 | Timer / private mode   | Drive the facilitation timer and private-mode toggle                                                                                                       | `murals:write`                     |
| 18 | PDF export             | Trigger and poll an export job, then fetch the rendered PDF                                                                                                | `murals:read`                      |
| 19 | Duplicate mural        | Server-side clone of a mural into the same or a different room                                                                                             | `murals:write`                     |
| 20 | Native lineage fields  | Migrate `[dt:...]` title-prefix markers to first-class API fields once Mural exposes them                                                                  | `murals:write`                     |

## Post-v1 Deferrals

These items were deferred from v1 delivery and are tracked for follow-on work.

| Item                                               | Description                                                                                                                                                                     | Source                       |
|----------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------------------------|
| Pattern C mitigation C                             | UI-visible authorship indicator beyond the reserved `authored-by-ai` tag (defense-in-depth on top of v1 mitigations A and B)                                                    | Planning log WI-01           |
| Track 3 facilitator-mode probes                    | Resolution of Q10 (living-document destination shape), Q11 (workshop-chaining handoff), Q12 (Mural sandbox parity for facilitator-mode CI), Q14 (image upload plus DT M5)       | Planning log WI-02..WI-06    |
| Lineage prefix order-tolerance                     | Make `_parse_lineage_prefix` accept arbitrary key order (`method`, `section`, `run`), whereas v1 requires positional `method=...section=...run=...`                             | Planning log PD-7.1 / PW-7.2 |
| Lineage prefix field placement (`title` vs `text`) | Stakeholder confirmation that `[dt:method=N section=NAME run=ID]` belongs on widget `title` (current v1 spec literal) vs the primary `text` field rendered by most widget types | Planning log PD-6.1 / ID-01  |
| DT section-map geometry refinement                 | Refine default section geometry and add canonical sub-sections per method in `assets/dt-sections.default.yml`                                                                   | Mural skill code review      |
