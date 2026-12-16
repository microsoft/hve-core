---
description: 'Create or update project cspell configuration by resolving the authoritative command, loaded config, active dictionaries, curated words, ignore paths, and validation evidence.'
---

# Spell-Checking Configuration (`cspell`) Reference

## Context

* **Goal:** Add commonly used project-specific words to the authoritative cspell configuration or active custom dictionary, alphabetize the word list, and align `ignorePaths` with the project's ignore files.
* cspell supports multiple config formats (`.cspell.json`, `cspell.json`, JSONC, JS modules, YAML, `package.json` `cspell` key) and custom `.txt` dictionaries. Detect what the project uses rather than assuming a format.
* Configuration authority is invocation-bound, not a fixed ranking of file locations. The command running cspell determines the base configuration, cspell's per-file lookup determines overlays, and a custom dictionary participates ONLY when an effective configuration defines AND enables it. File enumeration order never establishes authority.

## Required Steps

### Step 1: Detect Project Context and the Authoritative Command

1. Identify primary language and package manager from workspace root manifests (`package.json`, `pyproject.toml`, `Cargo.toml`, `go.mod`, `*.csproj`, `pom.xml`, `Gemfile`).
2. Check how cspell is installed (`cspell --version`, local devDependency, or `npx --no-install cspell --version`). If unavailable, ask the user before installing missing tools.
3. Record the installed cspell version (the resolution rules below reflect cspell 10.x; confirm observed behavior if the project pins another major version).
4. Inspect project task runners (`package.json` scripts, `Makefile`, `justfile`, `pyproject.toml`) for an existing spell-check script. Use that project command as the authority for the rest of this workflow.
5. Capture the invocation working directory, file globs, explicit `--config`, and search flags (`--no-config-search`, `--config-search`, `--stop-config-search-at`).

### Step 2: Resolve the Authoritative cspell Configuration

1. Inventory candidate config files (`cspell*`, `.cspell*`, `package.json` `cspell` key) as candidates only — enumeration order carries no authority.
2. Identify the invocation-base config governing file discovery: `--config` when passed, otherwise the config cspell discovers from the invocation working directory. A file excluded by base `ignorePaths` stays excluded regardless of nested configs.
3. Determine per-file overlays: unless `--no-config-search` / `noConfigSearch: true` disables it, cspell walks upward from each file to the nearest recognized config and merges it over base settings (nested scalars win, mergeable arrays accumulate; intermediate ancestors participate only if imported). Note `--config` alone does NOT disable per-file search.
4. Apply same-directory recognized-name precedence (in cspell 10.x: `package.json` object-valued `cspell` key → `.cspell.json` → `cspell.json` → remaining recognized names; siblings are not merged unless imported). Verify against observed output when uncertain.
5. Follow every `import` in selected configs and record imported files.
6. If no config exists anywhere in the resolution chain, create `cspell.json` at the invocation root with `version`, `language`, `ignorePaths`, and `words`.
7. Record the resolved base config, applicable local config, imported files, and unselected candidates with reasons.
8. If inputs do not identify ONE authoritative mutation target, **stop and ask the user** — present the command, candidates, and ambiguity without guessing.

### Step 3: Resolve Custom Dictionaries

1. Collect all `dictionaryDefinitions` from resolved configs and imports, plus `.cspell/` or referenced dictionary folders.
2. A dictionary is active ONLY when a definition supplies its name AND an effective `dictionaries` list, override, or language setting enables it. Never write to an inactive dictionary.
3. Resolve relative dictionary paths from the defining config file, not process cwd. When duplicate dictionary names exist among active definitions, the later effective definition wins — record the winner before editing.
4. Check enabled built-in dictionaries (`k8s`, `docker`, `rust`, `aws`, `terraform`, `python`, `csharp`).
5. Route curated tokens to the inline `words` array of the authoritative config or to an active custom dictionary whose category matches.

### Step 4: Run Initial Spell Check

Run the authoritative project command from Step 1, or fall back to direct invocation using an already-installed tool such as `npx --no-install cspell "**/*"` (which runs a local install without downloading packages) or `cspell "**/*"` when cspell is already on PATH. If cspell is missing, ask the user before installing it. Collect unknown words outside `ignorePaths`.

### Step 5: Curate and Categorize Tokens

1. Categorize unknown tokens: project-specific terms, acronyms, technology names, environment variables, proper nouns, and likely typos.
2. Filter noise:
   * Hex strings ≥ 16 chars (`[a-f0-9]{16,}`).
   * Base64-like strings (`[A-Za-z0-9+/]{20,}={0,2}`).
   * Tokens occurring only in lockfiles, minified assets, or build output.
3. Separate likely typos (for example `recieve` → `receive`) to fix in source rather than adding to dictionaries; report them for user review. <!-- cspell:disable-line -->
4. Assign remaining valid tokens to the inline `words` array or matching active custom dictionary.

### Step 6: Update Configuration and Dictionaries

1. Write curated tokens only to targets resolved in Steps 2–3, preserving original casing and deduplicating.
2. Sort `words` arrays and one-word-per-line `.txt` dictionaries alphabetically (case-insensitive sort, preserving original case).
3. Refine `ignorePaths` aligned with `.gitignore`/`.dockerignore` on the discovery-governing base config without ignoring meaningful source/docs folders.
4. Preserve existing config format and style (indentation, trailing commas, JS module exports — never convert JS configs to JSON).

### Step 7: Validate and Report

1. Re-run the exact Step 4 command from the same working directory with identical flags.
2. Report before/after counts (files checked, issues found, files with issues), targeting ≥ 80% reduction (or explain remaining categories). If newly added tokens still report as unknown, diagnose config/dictionary resolution.
3. Report the resolution basis (command, base config, local config, modified files/dictionaries, unselected candidates with reasons) and list source typos identified in Step 5.

## Best Practices

* Prefer observed cspell command behavior (`--show-context` / verbose output) over memorized ordering rules.
* Prefer ignoring generated file paths over adding single-occurrence generated tokens.
* Preserve original diacritics (for example `Piña`, `José`, `Müller`, `Straße`, `naïve`, `résumé`, `Zürich`); add ASCII fallbacks only if files actually use them. <!-- cspell:disable-line -->
* Adapt file globs to the repository's languages (`"**/*.{py,md,yaml,yml}"`, `"**/*.{cs,md,json}"`).
