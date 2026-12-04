---
title: HTML Explorer C4 Renderer
description: Opt-in C4 renderer that emits one self-contained, interactive HTML explorer with click-through navigation between levels
author: Microsoft
ms.date: 2026-12-04
ms.topic: reference
---

This renderer emits the complete C4 model of one software system as a single self-contained HTML file. Readers start at the System Context, click through to containers, components, and code, open a details panel for any element, and follow its relationships. The file is the [explorer template](../templates/c4-explorer.html) with the model embedded as JSON. The template's runtime draws, lays out, and validates every view, so you write model data rather than drawing code.

Use this renderer when readers explore the architecture in a browser. Use the [Mermaid renderer](renderer-mermaid.md) when diagrams must appear inline in Markdown.

This renderer changes only how the model is presented. Apply the [C4 modelling instructions](c4-modelling-instructions.md) in full before writing or changing the model, including the modelling uncertainty gate and the deployment diagram offer. Where this reference restates a modelling rule, it describes how the explorer encodes that rule. If the two ever disagree, the modelling instructions take precedence.

## General rendering rules

* Start from [../templates/c4-explorer.html](../templates/c4-explorer.html). Copy it unchanged, then replace only the JSON inside `<script type="application/json" id="c4-model">` and the text of the `<title>` element.
* Never edit the runtime script, the styles, or the Content-Security-Policy. Never add external scripts, stylesheets, fonts, or images. The explorer opens offline from disk.
* Write one explorer file per in-focus software system, with all of its agreed views in one model so navigation works between them.
* Use the output path the user names. Otherwise propose a path beside the repository's existing architecture documentation, confirm it, and report it in the final response.
* Keep project-specific material in the model. Do not add navigation, panels, decision records, or branding by editing the runtime; reference such material through element `links`.

## Embedding rules

* Write the model as UTF-8 JSON without comments or trailing commas.
* Write every `<` inside a JSON string as `\u003c`, so model text can never close the script element.
* Treat every text field as plain text. The runtime never interprets model text as HTML or Markdown, so do not use Markdown emphasis or `<br/>` in names, descriptions, or labels.
* Set the `<title>` element to `<System name>: C4 architecture explorer`.
* Do not copy secrets, credentials, connection strings, or personal data into the model.

## Model contract

The model is one JSON object. The template's sample model shows a complete five-view example.

| Field         | Required | Value                                                                                                                                                                                                |
|---------------|----------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `schema`      | Yes      | `"c4-explorer/1"`                                                                                                                                                                                    |
| `title`       | Yes      | Name of the in-focus software system                                                                                                                                                                 |
| `description` | No       | One sentence shown under the title                                                                                                                                                                   |
| `state`       | No       | `current`, `planned`, or `mixed`, recording the current-versus-planned decision from the modelling instructions. Use `mixed` only after the user resolves that decision through the uncertainty gate |
| `updated`     | No       | ISO 8601 date of the last model change                                                                                                                                                               |
| `sourceBase`  | No       | Relative path from the explorer file to the repository root, or an `https` URL to the repository's file browser, ending in `/`. Turns evidence paths into links                                      |
| `elements`    | Yes      | Object keyed by element id. Each element is defined once and reused by every view that shows it                                                                                                      |
| `decisions`   | No       | Object keyed by decision id. See [Decisions](#decisions)                                                                                                                                             |
| `views`       | Yes      | Array of views                                                                                                                                                                                       |

### Elements

| Field         | Required      | Value                                                                                                                                                                 |
|---------------|---------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `type`        | Yes           | One of the [element types](#element-types)                                                                                                                            |
| `name`        | Yes           | The established name from code or documentation, identical wherever the element appears                                                                               |
| `description` | No            | One short clause shown on the box                                                                                                                                     |
| `tech`        | No            | Technology identified by evidence. For a deployment node, concise evidence-backed metadata that applies to the whole node, such as region, SKU, or supported runtimes |
| `kind`        | No            | Code construct kind for `code` (for example `Class` or `Interface`), or the stereotype for a `boundary`                                                               |
| `details`     | No            | Longer plain-text explanation shown in the details panel. Separate paragraphs with a blank line                                                                       |
| `store`       | No            | `true` draws a container, container instance, or external system as a data store. Ownership, not the hosting platform, decides between container and external         |
| `planned`     | No            | `true` marks an element that explicit requirements or approved design documentation specify but that is not yet built                                                 |
| `instanceOf`  | For instances | The container id a `container-instance` instantiates                                                                                                                  |
| `view`        | No            | Id of the child view that details this element. See [Click-through navigation](#click-through-navigation)                                                             |
| `decisions`   | No            | Ids of the decisions that apply to this element. See [Decisions](#decisions)                                                                                          |
| `evidence`    | No            | Repository-relative paths that support the element. See [Evidence and links](#evidence-and-links)                                                                     |
| `links`       | No            | Array of `{ "label", "href" }` objects for related documents. See [Evidence and links](#evidence-and-links)                                                           |

### Element types

The palette matches the Mermaid renderer, so both renderers present the same notation. The bracketed stereotype states the type; shape and color reinforce it. Apply the modelling instructions' external system rules to choose between `container` and `external`, and model separately owned data as separate elements even when it shares a database platform.

| `type`               | Id prefix          | Stereotype shown                                | Shape                                            | Fill      |
|----------------------|--------------------|-------------------------------------------------|--------------------------------------------------|-----------|
| `person`             | `person_`          | `[Person]`                                      | Strongly rounded rectangle                       | `#08427b` |
| `system`             | `sys_`             | `[Software System]`                             | Rectangle at Level 1, dashed boundary at Level 2 | `#1168bd` |
| `container`          | `ctr_`             | `[Container: tech]`                             | Rounded rectangle, cylinder when `store`         | `#438dd5` |
| `component`          | `cmp_`             | `[Component: tech]`                             | Rectangle, or dashed boundary                    | `#85bbf0` |
| `external`           | `ext_`             | `[External System]` or `[External Data Store]`  | Rectangle, cylinder when `store`                 | `#999999` |
| `code`               | `code_`            | `[kind]`, for example `[Class]`                 | Rectangle                                        | `#ffffff` |
| `container-instance` | `<container id>_i` | `[Container Instance: tech]`                    | Rounded rectangle, cylinder when `store`         | `#438dd5` |
| `infrastructure`     | `infra_`           | `[Infrastructure Node]`                         | Rectangle                                        | `#b0c4de` |
| `deployment-node`    | `deploy_`          | `[Deployment Node: metadata]`                   | Solid boundary                                   | None      |
| `boundary`           | `bnd_`             | `[kind]`, or `[Boundary]` when `kind` is absent | Dashed boundary                                  | None      |

Only the software system in focus uses `system`, matching the Mermaid renderer. Model every other software system the evidence shows as `external`.

### Identifier scheme

* Create an element id by lowercasing the element name, replacing each run of non-alphanumeric characters with one underscore, trimming leading or trailing underscores, and adding the type prefix. These are the same ids the Mermaid renderer uses, plus `code_` for Level 4.
* Keep an element's id stable in every view and across updates. Append a short, meaningful qualifier when two names normalize to the same id.
* Name a container instance `<container id>_i`. When one deployment view holds several instances of the same container, append a qualifier derived from each containing deployment node, for example `ctr_api_i_zone_1`.
* Use lowercase kebab-case view ids, for example `context`, `containers`, `components-order-api`, `code-pricing-engine`, and `deployment-production`.

### Views

| Field           | Required                          | Value                                                                                    |
|-----------------|-----------------------------------|------------------------------------------------------------------------------------------|
| `id`            | Yes                               | Lowercase kebab-case, unique in the model                                                |
| `level`         | Yes                               | `context`, `container`, `component`, `code`, or `deployment`                             |
| `title`         | Yes                               | Name of the element the view is about, or the environment name for deployment views      |
| `parent`        | When the parent level is modelled | Id of the view one level up. Omit it only when the model has no view at the parent level |
| `summary`       | No                                | One sentence describing what the view answers                                            |
| `bands`         | Yes                               | Object with `top`, `center`, and optional `bottom` arrays of element ids                 |
| `groups`        | No                                | Object mapping a boundary element id to the ids it contains                              |
| `relationships` | No                                | Array of [relationships](#relationships)                                                 |

Each view level has one parent level and a fixed set of element types:

| `level`      | Parent level | Allowed element types                                                 |
|--------------|--------------|-----------------------------------------------------------------------|
| `context`    | None         | `person`, `system`, `external`                                        |
| `container`  | `context`    | `person`, `system`, `container`, `external`, `boundary`               |
| `component`  | `container`  | `person`, `container`, `component`, `external`, `boundary`            |
| `code`       | `component`  | `component`, `code`, `boundary`                                       |
| `deployment` | `container`  | `deployment-node`, `container-instance`, `infrastructure`, `external` |

Model only the levels the user agreed to. A view without a parent is a starting point in the level bar; this happens only when the agreed levels leave out the parent level.

The allowed types are an upper bound. The modelling instructions' element introduction rule still decides where an element may first appear: users and software systems at Level 1, containers at Level 2, and components at Level 3. When a lower-level view needs an element that is missing from its owning level, add it to that level's view first.

### Relationships

Each relationship is `{ "from", "to", "label", "tech" }`. Apply the modelling instructions' edge direction and component relationship evidence rules:

* `from` is the initiator and `to` is the dependency. `label` names what the initiator does in the active voice, for example `reads from and writes to`. When a label reads naturally only in the passive voice, re-check which element initiates and reverse the relationship if needed.
* Create a component relationship only when code, configuration, or documentation identifies the interaction. Names and shared container membership do not establish one.
* Add `tech` only when evidence identifies the technology; otherwise omit it.
* Place both endpoints in the same view. A relationship never connects an element to a boundary that contains it.

## 3-Bands layout

The runtime stacks the three bands vertically, so the band an element sits in carries the same meaning as in the Mermaid renderer:

* Put the initiators in `bands.top`: users, clients, and callers, including any external system that calls into the in-focus element. The modelling instructions treat such an external system as an actor for layout purposes.
* Put the system, container, or component under scrutiny in `bands.center`. At Levels 2, 3, and 4 it is a boundary listed in `groups` with its contents as children.
* Put the dependencies the in-focus element calls or relies on in `bands.bottom`, including the external systems it calls out to. Omit `bottom` when the in-focus element has no dependencies among the view's elements. Do not invent a callee, and do not introduce a lower-level element absent from its owning level, to fill it.
* Keep each element's role consistent across levels, as the cross-level role consistency rule requires: an initiator in `top` at Level 1 stays in `top` at Level 2, and a dependency in `bottom` stays in `bottom`.

The runtime places up to four elements per row in a band and up to three per row inside a boundary, left to right in array order. Order elements so that related elements sit next to each other and relationships cross as little as possible. Array order is the only layout control: there are no coordinates to set.

## Boundaries

* List an element exactly once per view, either in a band or as the child of one group.
* At Level 2, place every container inside the in-focus system's boundary. At Level 3, place every component inside the in-focus container's boundary. At Level 4, place the code constructs inside the focused component's boundary.
* Add a deployment view only when the user opts in through the modelling instructions' deployment diagram offer, and model only topology that deployment evidence supports. Do not infer nodes, environments, regions, instance counts, or network boundaries from application code alone.
* On a deployment view, place every container instance and infrastructure node inside the deployment node the evidence identifies as its execution environment. Use a browser deployment node only when the evidence states that the container's code executes in the browser. Nest deployment nodes to show hosting, and model one environment per view. When deployment sources disagree about placement, stop and ask the user.
* Always draw `deployment-node` and `boundary` elements as groups with at least one child.
* Place external systems outside deployment nodes unless the evidence shows that an externally owned system is hosted on a depicted node. In that case nest it in that node while keeping its `ext_` id and `external` type, and state the owner in its description. When the hosting location is uncertain, stop and ask instead of choosing a placement.

## Click-through navigation

* Set `view` on a system, container, or component to the id of the child view that details it: a system opens a `container` view, a container opens a `component` view, and a component opens a `code` view.
* The child view's `parent` must be a view that shows the element, so readers return to where they came from.
* Every view must be reachable: link each `container`, `component`, and `code` view that has a parent from the element it details. Deployment views appear in the level bar and need no opening element.

The runtime provides the navigation, so do not reimplement it. It renders:

* A level bar, a breadcrumb back to the System Context, and a switcher between sibling views that share a level and parent
* A details panel with the description, details, relationships in both directions, decisions, other views that show the element, evidence, and links
* An open button on every element that has a child view, double-click and Enter-twice to open, and Esc to go back
* Deep links in the form `#<view-id>` or `#<view-id>/<element-id>`, so a URL can point at a view or a selected element
* Keyboard focus on every element and an accessible table of each view's elements and relationships

## Decisions

The optional `decisions` object lets readers see which recorded decisions shaped each element. Repositories name and store decision records in many ways, for example architecture decision records, design documents, RFCs, or a decision log, so the explorer depends on none of those conventions.

Work through decisions in this order:

1. Inventory every decision record before linking any. Search the repository for folders that hold records, such as `adr`, `adrs`, `decisions`, or `rfcs`, and for documents whose metadata or headings state a decision or its status. Read each record in full.
2. Decide each record on its own: link it using the rules below, or set it aside with a reason.
3. Account for every record in the final response. State how many records were found, how many were linked, and list each record that was not linked with its reason.

Link and describe decisions by these rules:

* Include a decision only when a record of it exists in the repository or at a stable URL. Do not create decisions from code, commit messages, or conversation.
* Key each decision with a stable id derived from the record's own file name or identifier, using lowercase letters and digits joined by `-`, `_`, or `.`, for example `0007-use-postgresql` or `rfc-12`.
* Link a decision to an element only on evidence a reviewer can check in the record. Any one of these is enough:
  * The record names the element or an established alias of it, meaning a name the repository's code or documentation already uses for that element
  * The record cites code, configuration, or resources that overlap the element's `evidence`
  * The record lives inside the element's own code area, such as a decisions folder within that container's directory
  * The record chooses a technology for this system that the element's evidence shows it uses
* Link only the elements the record decides about. Do not link an element the record mentions only as background, context, or a rejected alternative.
* Link a decision that governs the whole system, such as an authentication, logging, or hosting policy, to the in-focus `system` element once rather than to every element it touches.
* Do not link a decision on topic similarity alone. Similar subject matter is neither checkable nor repeatable across runs.
* Every decision in the model must apply to at least one element. Leave out records you cannot link, and ask the user when their placement materially affects the model.

| Field     | Required | Value                                                                                                                                  |
|-----------|----------|----------------------------------------------------------------------------------------------------------------------------------------|
| `title`   | Yes      | The record's title                                                                                                                     |
| `href`    | Yes      | Relative path from the explorer file, or an `http` or `https` URL, to the record. Use a fragment when one file holds several decisions |
| `ref`     | No       | The record's own identifier exactly as the repository writes it, for example `ADR 0007`, `RFC-12`, or `DR-3`                           |
| `status`  | No       | The record's status, copied exactly as the record states it                                                                            |
| `date`    | No       | The date the record states for the decision                                                                                            |
| `summary` | No       | One sentence restating what the record decided                                                                                         |

Set `status` only when the record states one, for example in a status field, heading, or front matter. Copy its wording exactly, such as `Accepted`, `Approved`, `In review`, `Proposed`, or `Superseded by ADR 0009`. Never infer a status from file location, age, or merge state; omit the field instead.

The runtime shows the status text as a badge and tints it by recognized wording. The text, not the color, carries the meaning:

* Green for agreed states such as accepted or approved
* Amber for open states such as proposed or in review
* Grey for retired states such as superseded or rejected
* Blue for any other wording

The runtime lists the decisions of the current view at the top of the details panel, above the element list, and highlights the elements a decision applies to when the reader points at or focuses it. A selected element lists its own decisions above its evidence, and the view's accessible tables include a decisions table.

## Evidence and links

* List under `evidence` the repository-relative paths of the code, configuration, or documents that support an element, optionally with a line fragment such as `src/api/app.py#L10-L40`. Do not use `..`, a leading `/`, backslashes, or a URL scheme.
* Set `sourceBase` to make evidence clickable. Use a path relative to the explorer file (such as `../../`) or an `https` URL to the repository's file browser. Never use a local absolute path.
* Use `links` for other related documents such as runbooks or design notes, and [Decisions](#decisions) for decision records. Each `href` is a relative path or an `http` or `https` URL. Confirm that every relative link resolves from the explorer file's location.

## Updating an existing explorer

* Read the complete embedded model before changing it, then apply only the requested model delta. Preserve element ids, view ids, decision ids, ordering, and text that the change does not affect.
* When a decision record's status changes, update `status` to the record's new wording rather than removing the decision.
* Keep the existing runtime. When the file's `RUNTIME_VERSION` is older than the template's, ask the user before replacing the runtime. Replacing it keeps the model unchanged and requires the complete validation again.
* When the embedded model does not parse or declares an unknown `schema`, stop and report it rather than regenerating the explorer without approval.

## Example

This excerpt shows Level 1 and Level 2 of the sample model that ships in the template. A system boundary at Level 2 reuses the system's id, and the system's `view` field opens the container view.

```json
{
  "schema": "c4-explorer/1",
  "title": "Storefront",
  "state": "current",
  "elements": {
    "person_customer": { "type": "person", "name": "Retail Customer", "description": "Buys products online" },
    "sys_storefront": { "type": "system", "name": "Storefront", "description": "Lets customers browse and order", "view": "containers" },
    "ext_payment_gateway": { "type": "external", "name": "Payment Gateway", "description": "Authorizes card payments" },
    "ctr_web_app": { "type": "container", "name": "Web Application", "tech": "React", "description": "Renders the shopping UI" },
    "ctr_order_api": { "type": "container", "name": "Order API", "tech": ".NET 8", "description": "Handles carts and orders" }
  },
  "views": [
    {
      "id": "context",
      "level": "context",
      "title": "Storefront",
      "bands": { "top": ["person_customer"], "center": ["sys_storefront"], "bottom": ["ext_payment_gateway"] },
      "relationships": [
        { "from": "person_customer", "to": "sys_storefront", "label": "browses and places orders via", "tech": "HTTPS" },
        { "from": "sys_storefront", "to": "ext_payment_gateway", "label": "requests payment authorization from", "tech": "REST/HTTPS" }
      ]
    },
    {
      "id": "containers",
      "level": "container",
      "parent": "context",
      "title": "Storefront",
      "bands": { "top": ["person_customer"], "center": ["sys_storefront"], "bottom": ["ext_payment_gateway"] },
      "groups": { "sys_storefront": ["ctr_web_app", "ctr_order_api"] },
      "relationships": [
        { "from": "person_customer", "to": "ctr_web_app", "label": "uses", "tech": "HTTPS" },
        { "from": "ctr_web_app", "to": "ctr_order_api", "label": "calls", "tech": "JSON/HTTPS" },
        { "from": "ctr_order_api", "to": "ext_payment_gateway", "label": "authorizes payments via", "tech": "REST/HTTPS" }
      ]
    }
  ]
}
```

## Validation

### Source validation

Self-validate the explorer against this reference and the modelling instructions. Source validation passes only when every applicable check passes:

* Everything outside the model block and the `<title>` text is identical to the template, including the runtime, styles, and Content-Security-Policy.
* The model is valid JSON, declares `"schema": "c4-explorer/1"`, and writes every `<` inside a string as `\u003c`.
* Every id follows the identifier scheme and its type prefix, and every element appears in at least one view.
* Only the software system in focus uses `system`. Ownership decides container versus external, and data ownership is not inferred from the hosting platform.
* Every view follows the level, parent, and allowed-type rules in the [Views](#views) tables, and every boundary follows the [Boundaries](#boundaries) rules.
* Persons, systems, and external systems first appear in the context view, containers in the container view, and components in a component view, whenever those levels are modelled. External elements and container instances on a deployment view trace back to the container view.
* Every relationship is supported by code, configuration, or documentation, points from initiator to dependency, uses an active-voice label, keeps each element's role consistent across levels, and carries a technology only when evidence identifies one. Component relationships are never inferred from names or shared container membership.
* Every `view` field follows the [Click-through navigation](#click-through-navigation) rules, and every view that has a parent is opened by the element it details.
* Planned elements carry `"planned": true` and are backed by explicit requirements or approved design documentation. `state` is `mixed` only when the user has resolved, through the uncertainty gate, to show current and planned elements together.
* Deployment views exist only when the user opted in, and every placement in them is evidenced.
* Band placement follows the [3-Bands layout](#3-bands-layout): initiating external systems sit in `top`, called ones in `bottom`, and `bottom` is omitted when the in-focus element has no dependencies.
* Evidence paths and links follow [Evidence and links](#evidence-and-links), and every relative link resolves.
* Every decision has an existing record that `href` resolves to, is linked only on the checkable evidence listed in [Decisions](#decisions) or to the in-focus system when it governs the whole system, and carries a `status` only when the record states one, copied exactly.
* Every decision record in the repository is either in the model or listed in the final response with the reason it was not linked, and the final response states how many records were found and linked.

When any check fails, correct the model and repeat the complete checklist. If the failure cannot be corrected from the available evidence, report source validation as `Failed`, identify the failed rule, and follow the skill's missing-evidence stop behavior. Never report source validation as `Passed` while an applicable check is unresolved.

### Browser validation

The runtime checks the model contract when the page loads, then lays out and draws every view. It sets `data-c4-validation` on the `<html>` element to `passed` or `failed`, and lists every problem in `<pre id="c4-validation-report">`. A failed model shows the problems instead of diagrams.

Resolve browser validation in this order, stopping at the first step that applies:

1. When the user has declined rendering in the current request or conversation, report `Not run` with that reason.
2. When a Chromium-based browser (Microsoft Edge, Google Chrome, or Chromium) is available, run the checks below without asking first.
3. When no such browser is available, ask whether to install one unless the user has already declined, and install it only with explicit approval, then continue at step 2. If the user declines, report `Not run` with the unavailable-tool reason.

Dump the rendered page and confirm the status. Pass the browser executable available on the machine and the explorer's absolute `file:///` URL:

```powershell
& 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe' --headless=new --disable-gpu --dump-dom 'file:///C:/repo/docs/architecture/storefront-c4.html' | Select-String -Pattern 'data-c4-validation="passed"' -Quiet
```

```bash
chromium --headless=new --disable-gpu --dump-dom "file:///home/me/repo/docs/architecture/storefront-c4.html" | grep -q 'data-c4-validation="passed"' && echo passed
```

When the status is `failed`, read the report in the dumped `<pre id="c4-validation-report">`, correct the model, and rerun.

Then capture each view by appending its id to the URL, for example `--screenshot=<view-id>.png --window-size=1600,1100 "file:///.../storefront-c4.html#containers"`. Save screenshots outside the repository. Inspect every screenshot and confirm that the bands stack top, center, bottom, every element is present, and no text is clipped or hidden behind another label. Reorder elements within bands or boundaries to reduce crossings and crowding, then repeat both checks.

Report the two validation methods separately:

* Source validation: `Passed` or `Failed`
* Browser validation: `Passed`, `Failed`, or `Not run`, with the reason when not run

## Limitations

* Diagrams render only in a browser with JavaScript enabled. They do not appear inline on GitHub or in Markdown previews, so use the Mermaid renderer when inline diagrams are required.
* Layout is automatic. Edges are straight, or bend once to avoid boxes, and dense views can still show crossing edges or crowded labels. Element order is the only layout control.
* Level 4 shows code constructs as boxes with relationships, not UML class compartments.
* Some browsers restrict links from a `file://` page to other local files. Prefer an `https` `sourceBase` when the explorer is shared outside the repository.
* Printing prints the current view only.

## Sources

* [C4 Model](https://c4model.com/) © Simon Brown, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Concepts paraphrased with attribution; not reproduced verbatim.
