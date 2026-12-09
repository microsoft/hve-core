---
title: Design Principles
description: Design principle rationale and examples for Sections 3 and 7 of the python-foundational skill
author: microsoft/hve-core
ms.date: 2026-12-09
ms.topic: reference
keywords:
  - python
  - coding-standards
  - design-principles
estimated_reading_time: 3
---

# Design Principles

Rationale and examples for Sections 3 and 7 of the `python-foundational` skill.

## Avoid Redundant Mirror Models

Validate untrusted payloads once with Pydantic `BaseModel` and pass the validated model directly to internal consumers instead of copying identical fields into a parallel dataclass.

```python
# Avoid: mirror dataclass and field-copying converter with no added invariant
@dataclass(frozen=True)
class UserDomain:
    email: str
    name: str


def to_domain(payload: UserInput) -> UserDomain:
    return UserDomain(email=payload.email, name=payload.name)


# Prefer: pass the validated Pydantic model directly inward
def register_user(user: UserInput, store: UserStore) -> None:
    store.save(user)
```

Introduce a `@dataclass(frozen=True)` only when internal code needs its own value object or invariant that does not cross a process boundary.

## Seams Where Needed, Simplicity Elsewhere

Use a `Protocol` when callers or tests need to substitute a collaborator (for example, storage, HTTP clients, or clocks). Skip wrapper classes and indirection for pure internal helpers with a single concrete implementation.

```python
# Avoid: empty wrapper class over a pure helper with no I/O boundary
class SlugFormatter:
    def format(self, title: str) -> str:
        return title.strip().lower().replace(" ", "-")


# Prefer: direct function until a second behavior or boundary seam exists
def format_slug(title: str) -> str:
    return title.strip().lower().replace(" ", "-")
```

## Surgical Changes and Dead-Code Verification

Every modified line should trace directly to the stated purpose of the change. Leave unrelated style issues out of the diff to avoid noise and regression risk.

Before flagging or removing seemingly unused code, confirm it is not a `Protocol` implementation, framework hook, public API, or external entry point.

## Approach Proportionality

Solve the problem at the narrowest reasonable scope. Deduplicating shared validation used in two endpoints calls for one shared typed model or helper function, not a cross-module event bus.