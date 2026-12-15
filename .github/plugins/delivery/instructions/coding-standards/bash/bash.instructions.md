---
applyTo: '**/*.sh'
description: 'Bash script authoring conventions: copyright headers, strict mode, quoting safety, CI config authority, and ShellCheck compliance'
---

# Bash Script Instructions

Conventions for authoring portable, ShellCheck-clean Bash 5.x scripts in this repository.

## Header, Copyright, and Structure

Every `.sh` file starts with the portable shebang, copyright header, strict mode, and a `main()` entry point:

```bash
#!/usr/bin/env bash
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#
# script-name.sh - Brief description of script purpose

set -euo pipefail

main() {
  # Script logic
  :
}

main "$@"
```

* Required copyright lines immediately after `#!/usr/bin/env bash`: `# Copyright (c) ... Microsoft Corporation.` and `# SPDX-License-Identifier: MIT`.
* `set -euo pipefail` is mandatory at the top of every script.
* Encapsulate execution in `main "$@"` so all functions are defined before use and scripts can be sourced for testing.

## Formatting, Variables, and Functions

* Indent with 2 spaces (never tabs); place `then` and `do` on the same line as `if`/`for`/`while`.
* Use `[[ ... ]]` for conditionals and `(( ... ))` for arithmetic; use `$()` instead of backticks.
* Naming: `UPPER_SNAKE_CASE` for environment variables and `readonly` constants; `lower_snake_case` with `local` for function-scoped variables and function names.
* Quote all variable expansions (`"${var}"`) unless word splitting is explicitly intended.
* Build conditional CLI arguments with Bash arrays (`cmd+=(--flag "$value")`) and invoke with `"${cmd[@]}"`.
* Parse CLI options with a `case` loop and provide a `usage()` function when the script accepts arguments.

## Error Handling and Visibility

* Report fatal errors to stderr and exit non-zero (`printf "ERROR: %s\n" "$1" >&2; exit 1`).
* Verify required external commands before use (`command -v <tool> &>/dev/null`).
* Let failing tools display their native error output; avoid suppressing stderr to `/dev/null` unless the error is genuinely irrelevant.

## Security Practices

* **Repository-managed CI configuration:** Treat sourced scripts as executable code. Authority comes from the reviewed repository checkout at the expected path; path/symlink substitution or post-checkout edits invalidate authority. Fail closed if the authorized config file is absent (`[[ ! -f "${ci_config}" ]] && exit 1`). Do not apply this CI authority contract to user-selected or external configs without an explicit policy.
* **Permissions:** Restrict sensitive generated files with `chmod 0600`.
* **Downloads:** Verify SHA-256 checksums (`sha256sum -c --quiet -`) before executing downloaded artifacts, and remove failed downloads immediately.

## ShellCheck and Azure CLI Patterns

* All scripts must pass `shellcheck`. Any rule suppression requires an inline justification: `# shellcheck disable=SC2034  # reason`.
* For Azure CLI queries, prefer `--output tsv` with `--query` (JMESPath) for single scalar values; TSV returns empty strings for null values rather than `"null"`.
