---
description: 'Writing style conventions for voice, tone, clarity, and language in Markdown content'
applyTo: '**/*.md'
---

# Writing Style Instructions

Voice, tone, and clarity conventions for Markdown documentation and prose.

## Voice, Tone, and Pronouns

Adapt formality to the audience while staying clear, precise, and free of condescension:

| Context               | Pronouns                 | Tone and Focus                                                                                   |
|-----------------------|--------------------------|--------------------------------------------------------------------------------------------------|
| Strategic / ADR / doc | `we`, `our`              | Authoritative, structured, precise                                                               |
| Guide / tutorial      | `you`, `your` (`I` rare) | Direct, concrete, actionable                                                                     |
| Neutral technical     | Impersonal               | Factual, concise                                                                                 |
| Community interaction | `we`, `you`              | Warm, appreciative, scope-focused (`backlog` skill `references/github/community-interaction.md`) |

## Sentence Craft and Structure

* Front-load important information; lead each section with context before details.
* Vary sentence length deliberately: shorter sentences for instructions and emphasis, longer ones only when explaining connected ideas. Break run-on sentences and keep list items parallel.
* Use specific, accurate vocabulary; define unfamiliar jargon on first use.

## Patterns to Avoid

* **Em dashes:** <!-- markdownlint-disable-next-line search-replace -->
  Do not use em dashes (—). Use commas for parenthetical asides, colons for explanations, periods for emphasis, or parentheses for supplementary details.
* **Bolded-prefix list items:** Avoid `* **Term**: description` when plain prose bullets, headings, or tables read more cleanly.
* **Hedging and marketing filler:** Delete "It's worth noting that...", "It should be mentioned...", "simply", "easily", "just", "robust", "powerful", and "seamless".
* **Self-referential meta-commentary:** Skip "This document explains..." or "This page will show you..." and open directly with the substance.

## Callouts and Alerts

Use GitHub-flavored Markdown alerts (`> [!NOTE]`, `> [!TIP]`, `> [!IMPORTANT]`, `> [!WARNING]`, `> [!CAUTION]`) according to severity: supplementary context (`NOTE`), actionable shortcut (`TIP`), goal-critical requirement (`IMPORTANT`), immediate risk (`WARNING`), or destructive/security hazard (`CAUTION`).
