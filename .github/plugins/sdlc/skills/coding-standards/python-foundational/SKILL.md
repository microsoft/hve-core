---
name: python-foundational
description: "High-signal Python coding standards covering StrEnum closed sets, typed models, Protocol dependency injection, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing"
license: MIT
user-invocable: false
metadata:
  authors: "microsoft/hve-core"
  spec_version: "2.0"
  last_updated: "2026-12-09"
---

# Python Foundational Coding Standards

High-signal Python engineering standards focused on recurring defects that static tooling and careful architecture prevent. Apply these rules when authoring or reviewing `.py` changes.

## Core Checklist

### 1. Closed Sets & Enum Identity

* Model every fixed set of options as a `StrEnum` instead of bare `str` literals so invalid values fail at the boundary and renames are type-checked.
* Convert raw external strings into `StrEnum` members at the boundary, then compare enum members with `is` rather than `==` (Ruff `F632` catches `is "literal"`).

### 2. Typed Models & Data Flow

* Pass typed models through internal functions instead of `dict[str, Any]` payloads so callers and type checkers know the exact shape.
* Read record fields through attributes rather than string keys so mistyped names fail during static checking rather than at runtime.
* When mapping keys are genuinely dynamic, type the values explicitly (`dict[str, Response]` or `dict[str, str]`), never `Any`.

### 3. Seams, Dependency Injection & Dispatch Registries

* Inject collaborators through narrow `Protocol` seams rather than branching on backend names to construct concrete implementations inside business logic.
* Use an explicit typed dispatch registry (for example, `dict[ExportFormat, ExportFn]`) only when runtime data selects behavior so variant mappings stay in one place.
* Avoid speculative wrapper layers when a single concrete function suffices; introduce a `Protocol` seam where tests or callers need a substitutable boundary.

### 4. Validation Boundaries & Internal Data

* Validate untrusted external or cross-process payloads once at the boundary using Pydantic `BaseModel`, then pass that validated typed model inward.
* Do not create mirror dataclasses and field-copying `to_domain()` shims solely to re-wrap an already-validated Pydantic model.
* Use `@dataclass(frozen=True)` for internal domain data models and enforce invariants directly in `__post_init__`.

### 5. Tooling & Mechanical Enforcement

* Manage dependencies and run Python exclusively through `uv` (`uv add`, `uv run`) rather than bare `pip` or global `python`.
* Enforce formatting, lint rules, and types mechanically with `uv run ruff check`, `uv run ruff format`, and the project's type checker (`ty`, `pyright`, or `mypy`).

### 6. Boundary-Focused Testing

* Prefer small in-memory fakes implementing `Protocol` seams over `mocker.patch` or `unittest.mock.patch`, which couple tests to internal module layout.
* Assert observable outputs and state transitions at public boundaries rather than internal mock call counts.

### 7. Change Scope & Proportionality

* Keep diffs tightly scoped to the stated task; extract duplicated logic into a shared helper rather than introducing unnecessary indirection.
* Verify whether seemingly unused symbols are `Protocol` implementations, framework hooks, public APIs, or external entry points before flagging removal.

## References

| File                                                        | Covers       | Purpose                                                                                      |
|-------------------------------------------------------------|--------------|----------------------------------------------------------------------------------------------|
| [code-style-patterns.md](references/code-style-patterns.md) | Sections 1–6 | Concrete before/after examples for StrEnum, typed models, Protocol DI, boundaries, and fakes |
| [design-principles.md](references/design-principles.md)     | Sections 3,7 | Guidance on avoiding premature indirection, mirror models, and disproportionate changes      |

## Severity Rubric

| Severity | Definition                                                                                                |
|----------|-----------------------------------------------------------------------------------------------------------|
| High     | Introduces runtime correctness risk, untrusted boundary bypass, silent state corruption, or security flaw |
| Medium   | Weakens type safety, couples tests to internals, or creates architectural drift                           |
| Low      | Minor readability or simplification improvement                                                           |
