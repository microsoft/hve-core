---
title: Coding Standards/Uv Projects
description: Manage Python dependencies and run Python tools exclusively through uv
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - instruction
  - coding-standards
  - coding-standards/uv-projects
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                            |
|-------------|----------------------------------------------------------------------------------|
| Kind        | instruction                                                                      |
| Source      | `.github/plugins/sdlc/instructions/coding-standards/uv-projects.instructions.md` |
| Invocation  | Applied automatically to `**/*.py, **/*.ipynb`                                   |
| Interactive | No                                                                               |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Manage Python dependencies and run Python tools exclusively through uv
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply these instructions before running Python files or notebooks and whenever
their environment or dependencies change. Use uv with the project `.venv`,
`pyproject.toml`, and lockfile; do not substitute direct `pip install` or run
Python outside the selected virtual environment.

## Example usage

When adding a new Python dependency or running tests inside a Python skill or script directory:

```text
Add pydantic and run the pytest suite for this Python package.
```

With `uv-projects.instructions.md` applied, Copilot runs `uv add pydantic` and `uv run pytest` inside the project `.venv` instead of invoking bare `pip install` or a global `python` interpreter.
