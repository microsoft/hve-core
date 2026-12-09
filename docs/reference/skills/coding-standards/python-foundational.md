---
title: python-foundational
description: "High-signal Python coding standards covering StrEnum closed sets, typed models, Protocol dependency injection, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing"
sidebar_position: 3
author: Microsoft
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - skill
  - coding-standards
  - python-foundational
---

<!-- BEGIN AUTO-GENERATED: metadata -->
| Field       | Value                                                              |
|-------------|--------------------------------------------------------------------|
| Kind        | skill                                                              |
| Source      | `.github/plugins/sdlc/skills/coding-standards/python-foundational` |
| Invocation  | Loaded on demand by referencing agents                             |
| Interactive | No                                                                 |
<!-- END AUTO-GENERATED: metadata -->

## What it does

<!-- BEGIN AUTO-GENERATED: overview -->
High-signal Python coding standards covering StrEnum closed sets, typed models, Protocol dependency injection, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing
<!-- END AUTO-GENERATED: overview -->

## When to use it

An authoring or reviewing agent loads this foundation for `.py` changes to catch
recurring design and typing defects: bare strings instead of `StrEnum` closed
sets, untyped `dict[str, Any]` payloads, concrete backend branches instead of
`Protocol` dependency injection, redundant mirror dataclasses duplicating
Pydantic boundary models, non-`uv` tooling usage, and brittle `mock.patch`
tests.

## Example usage

Ask a code reviewing agent to load `python-foundational` for a Python service
diff where an endpoint validates JSON with Pydantic, copies identical fields
into a mirror dataclass via `to_domain()`, passes `dict[str, Any]` records to a
reporting helper, and patches internal module imports with `mocker.patch`.

Expect evidence-backed findings recommending passing the validated Pydantic
model directly inward, replacing bare status strings with `StrEnum` and `is`
comparisons, injecting a `Protocol` seam, and testing with a small in-memory
fake that asserts observable outputs.
