# Customizing with Instructions

Shape GitHub Copilot output across your repository with `.github/copilot-instructions.md` for global rules and `.instructions.md` files for path-scoped conventions.

## The Foundation: copilot-instructions.md

`.github/copilot-instructions.md` is the baseline rule file loaded across interactions in your repository. Keep it focused on repository-wide invariants, layout, and build or test commands.

When Copilot handles a request, it combines applicable guidance from these sources:

* User settings in the active client profile
* The active skill or custom agent invoked for the task
* Instruction files whose `applyTo` glob matches files read or edited in the session
* `.github/copilot-instructions.md` (loaded across the repository)

A minimal starter file establishes core conventions:

```markdown
# General Instructions

* Use TypeScript for all new source files.
* Follow the existing module structure under `src/`.
* Prefer named exports over default exports.
```

A more developed file adds priority rules, directory layout, and coding standards:

```markdown
# General Instructions

## Priority Rules

* Follow existing codebase conventions and styling for all changes.
* Add or modify tests only when the task requires them.

## Project Structure

This repository contains a Node.js API:

* `src/routes/` for HTTP route handlers
* `src/services/` for business logic
* `src/models/` for data models and schemas

## Coding Conventions

* Use `async`/`await` instead of raw promise chains.
* Use camelCase for variables and UPPER_SNAKE_CASE for constants.
* Add JSDoc comments to exported functions.
```

> [!TIP]
> Start small. A short list of concrete invariants produces more reliable results than a long generic handbook. Add rules when you observe repeated mistakes in your codebase.

## Instruction Files

Instruction files (`.instructions.md`) live under `.github/instructions/` in a consumer repository and declare which files they match through `applyTo` glob patterns. (Inside `microsoft/hve-core`, distributable instruction files live in `plugins/<pkg>/instructions/`, while repository-maintainer-only instructions live directly under `.github/instructions/`.)

```text
.github/instructions/
├── api/
│   └── rest-conventions.instructions.md
└── testing/
    └── integration-tests.instructions.md
```

Every instruction file requires YAML frontmatter with a `description` field. Add `applyTo` whenever the instruction should activate automatically on matching files:

```yaml
---
description: "Repository API conventions for service route handlers"
applyTo: '**/src/routes/**/*.ts'
---
```

The body states the rules Copilot applies when reading or editing matched files.

## Authoring with HVE Builder

Use `/hve-builder` to author, review, or consolidate instruction files while preserving repository conventions:

```text
/hve-builder mode=create targets=.github/instructions/api/rest-conventions.instructions.md requirements="Enforce workspace API handler conventions for src/routes/**/*.ts"
```

Run a read-only assessment:

```text
/hve-builder mode=review targets=.github/instructions/api/rest-conventions.instructions.md
```

Consolidate overlapping instructions without changing supported rules:

```text
/hve-builder mode=refactor targets=.github/instructions/api/*.instructions.md requirements="Eliminate overlapping rules and consolidate shared patterns"
```

> [!TIP]
> Name existing repository instructions as known references when invoking `/hve-builder`. That keeps new rules aligned with existing conventions and prevents contradictory `applyTo` overlaps.

## Targeting with applyTo

Copilot evaluates `applyTo` glob patterns when a matching file is read or edited during a session.

| Pattern           | Matches                            |
|-------------------|------------------------------------|
| `'**/*.py'`       | Python files across the repository |
| `'**/*.md'`       | Markdown files                     |
| `'**/*.test.ts'`  | TypeScript test files              |
| `'**/src/**'`     | Files under any `src/` directory   |
| `'**'`            | Every file (global scope)          |
| `'**/*.yml'`      | YAML files                         |
| `'**/Dockerfile'` | Dockerfiles in any directory       |

Combine patterns with commas when one rule set applies to related file extensions:

```yaml
applyTo: '**/*.py, **/*.ipynb'
```

Prefer narrow globs such as `'**/*.test.ts'` over `'**/*.ts'` when rules apply only to tests.

## Instruction Stacking

When a file matches multiple instruction files, Copilot loads all matching files and combines their guidance. Applicable sources are additive, and no source automatically overrides another:

* `.github/copilot-instructions.md` applies as the repository-wide baseline.
* Broad `applyTo` patterns (such as `'**'`) apply to matching files.
* Specific `applyTo` patterns (such as `'**/*.test.py'`) apply alongside broader ones rather than replacing them.

[VS Code's instruction documentation](https://code.visualstudio.com/docs/agent-customization/custom-instructions#_resolve-conflicting-instructions) warns against relying on file order to settle contradictions. Remove duplicate guidance or narrow `applyTo` patterns so conflicting files do not match the same path.

For example, HVE Core ships `markdown.instructions.md` (`applyTo: '**/*.md'`) for Markdown structure alongside `writing-style.instructions.md` (`applyTo: '**/*.md'`) for prose conventions. Both load together on Markdown edits without contradicting each other.

> [!NOTE]
> Expand the **References** section of a Copilot response to inspect which instruction files activated for that turn. In VS Code, run **Developer: Reload Window** after adding or changing `.instructions.md` files so new sessions pick up the updated globs.

## Common Patterns

| Customization Goal             | Instruction File Approach                                                                                              |
|--------------------------------|------------------------------------------------------------------------------------------------------------------------|
| Enforce a language style guide | Create `{language}.instructions.md` with `applyTo: '**/*.{ext}'`                                                       |
| Standardize commit messages    | Put commit conventions in a skill such as `/git-workflow`, because `applyTo` matches files rather than commit messages |
| Apply framework conventions    | Create `{framework}.instructions.md` targeting framework file patterns                                                 |
| Set documentation standards    | Create `writing-style.instructions.md` with `applyTo: '**/*.md'`                                                       |
| Enforce test patterns          | Create `test-conventions.instructions.md` with `applyTo: '**/*.test.*'`                                                |
| Document repository layout     | Add a Project Structure section to `.github/copilot-instructions.md`                                                   |
| Scope rules to one service     | Use a path-specific glob such as `applyTo: '**/src/api/**'`                                                            |

For full frontmatter schemas and repository contributor rules, see [Contributing: Instructions](../contributing/instructions).

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
