---
description: 'Markdown style, heading, table formatting, and typed-artifact frontmatter invariants for .md files'
applyTo: '**/*.md'
---

# Markdown Instructions

Markdown style and formatting rules enforced by `.markdownlint.json` and repository validators across `.md` files (excluding files with `<!-- markdownlint-disable-file -->`).

## YAML Frontmatter and Headings

* Ordinary documentation and prose Markdown files do not use YAML frontmatter. Start them with a single `#` H1 heading.
* Only typed artifacts and structured records carry YAML frontmatter, wrapped in leading `---` delimiters at line 1:
  * Instruction files (`*.instructions.md`): `description`, `applyTo`.
  * Agent and prompt files (`*.agent.md`, `*.prompt.md`): `description`.
  * Skill entrypoints (`SKILL.md`): `name`, `description`.
  * Structured records (such as ADRs under `docs/planning/adrs/` and BRD or PRD records with `brd_id` or `prd_id`): follow their domain schemas.
* **No H1 when frontmatter has `title:`:** When a typed record defines `title:` in YAML frontmatter, start body content at `##` (H2) or below to satisfy MD025/MD041. Files without a frontmatter `title:` start with a single `#` H1.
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
