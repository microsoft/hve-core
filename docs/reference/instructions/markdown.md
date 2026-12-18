# Markdown

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                    |
|-------------|----------------------------------------------------------|
| Kind        | instruction                                              |
| Source      | `plugins/delivery/instructions/markdown.instructions.md` |
| Invocation  | Applied automatically to `**/*.md`                       |
| Interactive | No                                                       |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Markdown style, heading, table formatting, and typed-artifact frontmatter invariants for .md files
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply these conventions whenever you create or modify Markdown in the
repository, including headings, lists, tables, links, code fences, and YAML
frontmatter on typed artifacts and structured records. Ordinary documentation
and prose pages start with a single H1 heading without YAML frontmatter.
Follow any narrower path-specific schema or documentation instructions in
addition to this baseline rather than substituting a generic Markdown style.

## Example usage

When adding or updating a guide under `docs/`:

```text
Update docs/rpi/README.md with a table comparing single-phase and full-lifecycle commands.
```

With `markdown.instructions.md` applied automatically to `**/*.md`, Copilot uses asterisk bullets, aligned Markdown tables, explicit code fence languages, and no YAML frontmatter on ordinary documentation pages.
