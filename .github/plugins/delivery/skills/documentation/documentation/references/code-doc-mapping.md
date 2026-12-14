---
title: Code-to-documentation mapping
description: Mapping of implementation surfaces to the documentation artifacts that should be reviewed for drift.
---

# Code-to-documentation mapping

This reference maps changed implementation surfaces to the documentation artifacts that
should be reviewed for drift. For a documentable AI artifact, inspect its paired asset
reference page before the broader conceptual and contributor documentation.

| Changed path pattern                                                  | Paired asset reference                         | Additional documentation to review                                                          |
|-----------------------------------------------------------------------|------------------------------------------------|---------------------------------------------------------------------------------------------|
| `.github/plugins/<plugin>/agents/<path>/<name>.agent.md`              | `docs/reference/agents/<path>/<name>.md`       | `docs/agents/`, `docs/contributing/custom-agents.md`, `docs/customization/custom-agents.md` |
| `.github/plugins/<plugin>/instructions/<path>/<name>.instructions.md` | `docs/reference/instructions/<path>/<name>.md` | `docs/contributing/instructions.md`, `docs/customization/instructions.md`                   |
| `.github/plugins/<plugin>/skills/<path>/<skill>/**`                   | `docs/reference/skills/<path>/<skill>.md`      | `docs/contributing/skills.md`, `docs/customization/skills.md`                               |
| `.github/plugins/<plugin>/extensions/**`                              | Not applicable                                 | `docs/plugins/hve-core.md`, `docs/plugins/hve-base.md`, `docs/rpi/rpi-workflow-canvas.md`   |
| `.github/plugins/<plugin>/plugin.json`                                | Not applicable                                 | `docs/plugins/hve-<plugin>.md`, `docs/getting-started/packages.md`                          |
| `scripts/**`                                                          | Not applicable                                 | `scripts/README.md`, `docs/architecture/workflows.md`                                       |
| `extension/**`                                                        | Not applicable                                 | `extension/PACKAGING.md`                                                                    |
| `plugin.json`                                                         | Not applicable                                 | `docs/customization/packages.md`, `docs/plugins/hve-core.md`                                |
| `<repository-root>/.github/plugin/marketplace.json`                   | Not applicable                                 | `docs/getting-started/packages.md`, `docs/plugins/hve-core.md`                              |
| `.devcontainer/**`                                                    | Not applicable                                 | `docs/getting-started/`, `docs/customization/environment.md`                                |
| `.github/workflows/**`                                                | Not applicable                                 | `docs/architecture/workflows.md`                                                            |

The placeholder `<plugin>` is the focused plugin package directory (`base`, `delivery`,
`planning`, `trust-and-safety`, or `experimentation`). The placeholder `<path>` preserves
every directory between the artifact kind and the asset name, including nested
`subagents/` directories (for example,
`.github/plugins/<plugin>/agents/<domain>/subagents/<name>.agent.md`
maps to `docs/reference/agents/<domain>/subagents/<name>.md`). A skill has one
paired page for its whole directory: changes to `SKILL.md`, `references/`, `scripts/`, or
other files in that directory all map to the same page. Repository-maintainer-only
artifacts directly under `.github/{agents,instructions,skills}/` (with no plugin segment)
are excluded from plugin distribution and have no generated asset page under
`docs/reference/`.

## Drift assessment heuristics

* Read the paired asset reference page first when the changed path matches an AI
  artifact mapping.
* Confirm the paired page exists, its generated regions describe the current source,
  and its authored usage sections remain accurate after the change.
* Review the additional conceptual and contributor documentation when behavior,
  invocation, file paths, commands, or options changed.
* Prioritize factual discrepancies over style concerns.
* If the change is purely cosmetic, skip it.
* If no documentation target exists for the changed surface, note that no drift check is
  required.
