---
applyTo: '**/*.tf, **/*.tfvars, **/terraform/**'
description: 'Terraform 1.6+ infrastructure-as-code authoring, module, naming, expression, and state conventions'
---

# Terraform Instructions

Conventions for Terraform IaC targeting Terraform 1.6+ (AzureRM 4.0+ or AzAPI 2.0+ for Azure workloads).

## Project Layout and File Organization

Organize reusable child modules under `modules/<name>/`, keeping standard files per module: `main.tf` (resources and module calls), `variables.tf`, `outputs.tf`, `versions.tf` (`required_version` and `required_providers`), `backend.tf` (root modules only), `locals.tf` / `data.tf` (when numerous), and `README.md`.

Order blocks within a file: `terraform` / `provider` → `variable` → `locals` → `data` → `resource` → `module` → `output`.

## Naming and Comments

* Files and folders: `kebab-case`; resources, variables, locals, and outputs: `snake_case`.
* **Logical resource/data names:** Use `"this"` for a singleton resource or data source of a given type in a module (`azurerm_resource_group.this`, `data.azurerm_client_config.this`); use descriptive names when multiple instances coexist; use `for_each` with stable keys over `count` for dynamic collections (`count = var.condition ? 1 : 0` is fine for boolean toggles).
* **Comments:** Use `//` for single-line and `/* */` for multi-line comments; do not use `#`.
* Follow Azure naming conventions (`${var.prefix}-{abbrev}-${var.environment}-${var.instance}`, or `substr(..., 0, 24)` for length-constrained names).

## Variables, Outputs, and Expressions

* Every variable and output requires a `description` without a trailing period.
* Prefix booleans with `should_` or `is_`; mark secrets `sensitive = true`; omit `default` on required variables; use `null` rather than `""` for empty optional defaults; avoid `validation` blocks unless explicitly requested.
* Prefer `coalesce(...)` for non-null/non-empty defaults and `try(...)` for optional nested attribute access (`coalesce(try(var.nsg.name, null), "${var.subnet}-nsg")`), reserving ternaries for booleans and conditional `count`.
* Use `terraform_data` for deferred apply-time triggers; use `lifecycle` blocks (`prevent_destroy`, `create_before_destroy`, `ignore_changes`) where resource safety requires them.

## State, Providers, and Validation

* Pin `required_version` and `required_providers` in every module's `versions.tf`; configure provider `features {}` and remote `backend` (with locking and encryption) in root modules only. Never commit `.tfstate` files.
* Run `terraform fmt -recursive`, `terraform validate`, and `terraform plan` before committing (plus `tflint` / `checkov` / `tfsec` when configured).
