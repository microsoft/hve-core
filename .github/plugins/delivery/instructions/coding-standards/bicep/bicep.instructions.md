---
applyTo: '**/*.bicep, **/*.bicepparam, **/bicep/**'
description: 'Bicep infrastructure-as-code authoring conventions targeting Bicep 0.36+'
---

# Bicep Instructions

Conventions for Bicep IaC development targeting Bicep 0.36+. Use `extension` instead of deprecated `providers`.

## Project Layout and File Organization

Organize Bicep files under a dedicated folder (`infra/`, `deploy/`): `main.bicep` (orchestration), `main.bicepparam` (parameter values, preferred over `.json`), `types.bicep` (shared `@export()` types), `functions.bicep` (shared `@export()` functions), and `modules/{name}.bicep` (reusable sub-modules).

Every Bicep file starts with `metadata name` and `metadata description`, followed by sections separated with `/* */` headers in order:

1. Metadata and imports
2. Common parameters
3. Module-specific parameters (grouped functionally: Identity, Networking, Storage, Monitoring, Compute, Security; alphabetical within groups)
4. Variables (explicitly typed: `var foo string = 'value'`)
5. Resources
6. Modules
7. Outputs

## Naming, Parameters, and Types

* File/folder names: `kebab-case`; parameters and functions: `camelCase`; types: `PascalCase`.
* Never hardcode resource names, locations, or configurable values. Follow Azure naming conventions (`{abbrev}-${prefix}-{environment}-${instance}`, or `uniqueString(...)` for length-restricted names).
* Every parameter, exported type, exported function, and output requires a `@description('...')` sentence ending with a period.
* Boolean parameters start with `should` or `is`. Required parameters have no defaults; optional defaults use `null`, never `''`. Mark secrets with `@secure()`.
* Prefer `??` and `.?` (`a.?b ?? c`) over `!` or verbose ternary checks.
* Avoid open `object` or `array` types; use user-defined types with `@export()`, `@sealed()`, `@discriminator('prop')`, and resource-derived types (`resourceInput<'...'>`, `resourceOutput<'...'>`).
* Sub-modules under `modules/` omit parameter defaults (parent supplies all values) and never reference sibling sub-modules directly.

## Resources, Scoping, and Modules

* Omit `name` on `module` declarations (auto-generated GUIDs prevent concurrency collisions).
* Use `parent` property rather than `/` in child resource names; declare `existing` parent resources when absent.
* Prefer resource names over resource IDs for `existing` lookups; use symbolic `scope:` expressions (not ID strings).
* Use nullable output types (`output id string? = condition ? res.id : null`) for conditional resources, and `@onlyIfNotExists()` when preserving pre-existing resources.

## API Versioning and Bicep MCP Tools

Before calling Bicep MCP tools, inspect the exact names exposed by the host (`get_azure_resource_type_schema`, `list_azure_resource_types`, `get_bicep_best_practices`, `build_bicep`, or pre-0.43.1 equivalents `get_az_resource_type_schema`, `list_az_resource_types_for_provider`, `get_bicep_file_diagnostics`). Pass `apiVersion` explicitly so the server does not default to a preview version.

* **Version consistency beats latest version:** Identical resource types within one file must share one API version. Reuse the file's existing version for new declarations and note when a newer stable version exists; upgrade versions as a separate change.
* **New resource types:** Use the latest stable API version.
* **When MCP schema tools are unavailable:** (1) reuse a workspace version for the same type, (2) cite the Azure resource reference (`learn.microsoft.com/azure/templates/`), or (3) pick the best-known stable version and label it unverified. Always state that schema validation was unavailable.

## Validation

Run `az bicep build` (or `bicep build`) and resolve all diagnostics, especially `BCP036`, `BCP037`, and `BCP081` (which often indicate invalid types or properties), before committing.
