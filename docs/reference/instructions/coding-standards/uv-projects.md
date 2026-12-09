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

<!-- asset-docs:stub -->
Provide a concrete example that shows the asset in action, including representative input and the resulting output.
