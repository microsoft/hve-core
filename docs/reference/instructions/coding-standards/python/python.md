---
title: Coding Standards/Python/Python
description: "Modern Python coding standards and uv project management conventions: StrEnum closed sets, typed models, Protocol DI, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing"
sidebar_position: 1
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - instruction
  - coding-standards
  - coding-standards/python/python
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                                                  |
|-------------|----------------------------------------------------------------------------------------|
| Kind        | instruction                                                                            |
| Source      | `.github/plugins/delivery/instructions/coding-standards/python/python.instructions.md` |
| Invocation  | Applied automatically to `**/*.py, **/*.ipynb`                                         |
| Interactive | No                                                                                     |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
Modern Python coding standards and uv project management conventions: StrEnum closed sets, typed models, Protocol DI, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing
<!-- END AUTO-GENERATED: overview -->

## When to use it

Apply automatically whenever editing Python scripts, packages, or Jupyter notebooks (`**/*.py`, `**/*.ipynb`). It establishes typed domain modeling, Protocol-based dependency injection, `uv` project workflows, Ruff formatting, and Protocol-fake testing standards without requiring manual invocation.

## Example usage

When authoring or updating a Python module or `pyproject.toml`, Copilot automatically applies these rules, for example using `StrEnum` for closed value sets, Pydantic models at external parsing boundaries with frozen `@dataclass(slots=True)` for internal domain records, and `uv run pytest` with `uv.lock` for reproducible test execution.
