---
description: 'Markdown style, frontmatter, table formatting, and markdownlint invariants for all .md files'
applyTo: '**/*.md'
---

# Markdown Instructions

Markdown style and formatting rules enforced by `.markdownlint.json` and repository frontmatter validators across `.md` files (excluding files with `<!-- markdownlint-disable-file -->`).

## YAML Frontmatter and Headings

* Wrap YAML frontmatter in leading `---` delimiters at line 1.
* **No H1 when frontmatter has `title:`:** When YAML frontmatter defines `title:`, start body content at `##` (H2) or below to satisfy MD025/MD041. Files without a frontmatter `title:` start with a single `#` H1.
* Required frontmatter fields by file type:
  * Docs (`docs/**/*.md`) and root community files (`README.md`, `CONTRIBUTING.md`): `title`, `description` (plus `author`, `ms.date`, `ms.topic`, `keywords` for Docusaurus docs).
  * Instruction files (`*.instructions.md`): `description`, `applyTo`.
  * Agent / prompt files (`*.agent.md`, `*.prompt.md`): `description`.
* `ms.date` MUST use ISO 8601 `YYYY-MM-DD` format and be updated whenever the file is edited.
* Use ATX headings (`#`, `##`, `###`) starting at column 1 with one space after `#`, never skip heading levels, never end headings with trailing punctuation (`. , ; : !`), avoid duplicate sibling headings, and keep headings under 80 characters.

## Lists, Code, Links, and Spacing

* Use `*` consistently for unordered lists (2-space nested indent); do not mix `*`, `-`, `+` at the same level. Use consistent numbering in ordered lists.
* Fragment bullets omit trailing periods; complete-sentence bullets end with periods.
* Use triple-backtick fenced code blocks with an explicit language identifier (`text` when no highlighting applies). Never use tabs or spaces inside inline code spans (`` `code` ``). Omit leading `$` prompts in shell snippets unless showing output.
* Avoid bare URLs: wrap in `<https://...>` or use `[text](url)` (never reverse syntax or leave empty links). Provide alt text on all images. Ensure intra-document `#anchor` links match lower-case kebab-case heading IDs.
* Surround headings, lists, fenced code blocks, blockquotes, and tables with one blank line above and below. Never leave multiple consecutive blank lines or trailing whitespace (except intentional 2-space hard breaks). End every file with exactly one newline.
* Keep prose lines concise (under 500 chars without wrapping URLs), avoid inline HTML unless explicitly required (`<details>`/`<summary>`), use `---` for horizontal rules, and prefer `*italic*` / `**bold**` over underscores.

## Tables

* Use leading and trailing pipes (`| ... |`) with matching column counts across every row.
* Align all pipe characters vertically across rows by padding cells with spaces, and fill delimiter cells completely with hyphens with no padding spaces (`|----------|`):

```markdown
| Column A | Column B | Column C |
|----------|----------|----------|
| Short    | Medium   | Longer   |
| A        | BB       | CCC      |
```
