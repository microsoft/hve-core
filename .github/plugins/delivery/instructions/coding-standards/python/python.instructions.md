---
description: 'Modern Python coding standards and uv project management conventions: StrEnum closed sets, typed models, Protocol DI, Pydantic boundaries vs frozen dataclasses, uv/Ruff/type-checker tooling, and Protocol-fake testing'
applyTo: '**/*.py, **/*.ipynb'
---

# Python Coding Standards and `uv` Conventions

High-signal Python engineering invariants and `uv` workflow rules for `.py` and `.ipynb` files.

## 1. Environment and Tool Execution (`uv`)

Manage Python environments, dependencies, and tool execution exclusively through `uv` rather than bare `pip` or global `python`:

* **Dependencies:** Use `uv add <package>` (`uv add --dev <package>` for dev tools) and `uv remove <package>`. Install only packages the project requires.
* **Execution:** Run scripts, linters, formatters, type checkers, and tests through `uv run` (`uv run ruff check .`, `uv run ruff format --check .`, `uv run ty check` / `pyright` / `mypy`, `uv run pytest`).
* **Environment layout:** Use `.venv` at the project root and honor `.python-version` or `requires-python` in `pyproject.toml`.
* **Bootstrap and sync:** Initialize with `uv init`, lock with `uv lock`, sync with `uv sync`. Migrate legacy `requirements.txt` projects via `uv init`, `uv add -r requirements.txt`, `uv sync`, and `uv lock`.

## 2. Closed Sets and Enum Identity

* Model every fixed set of options as a `StrEnum` instead of bare `str` literals so invalid values fail at the boundary and renames are type-checked.
* Parse raw external strings into `StrEnum` members at the boundary, then compare members with `is` rather than `==` (Ruff `F632` catches accidental `is "literal"` checks).

```python
from enum import StrEnum


class InvoiceStatus(StrEnum):
    DRAFT = "draft"
    PAID = "paid"
    VOID = "void"


def is_billable(status: InvoiceStatus) -> bool:
    return status is InvoiceStatus.PAID
```

## 3. Typed Models and Data Flow

* Pass typed models through internal functions instead of `dict[str, Any]` payloads so callers and type checkers know the exact shape.
* Access record fields through attributes rather than string keys so mistyped names fail during static checking rather than at runtime.
* When mapping keys are genuinely dynamic, type the values explicitly (`dict[str, ServiceHealth]`, `dict[str, str]`), never `Any`.

## 4. Seams, Dependency Injection, and Dispatch Registries

* Inject collaborators through narrow `Protocol` seams rather than branching on backend names to construct concrete implementations inside business logic.
* Use an explicit typed dispatch registry (`dict[ExportFormat, Serializer]`) when runtime data selects behavior so variant mappings stay centralized.
* Avoid speculative wrapper classes over pure single-implementation helpers; introduce a `Protocol` seam where tests or callers need a substitutable boundary (I/O, storage, HTTP clients, clocks).

```python
from typing import Protocol


class LedgerAudit(Protocol):
    def record_audit(self, event: str) -> None: ...
```

## 5. Validation Boundaries vs. Internal Data

* Validate untrusted external or cross-process payloads once at the boundary with Pydantic `BaseModel` (`model_validate_json` / `model_validate`), then pass that validated typed model directly inward.
* Do not create mirror dataclasses and field-copying `to_domain()` shims solely to re-wrap an already-validated Pydantic model.
* Use `@dataclass(frozen=True)` for internal domain value objects and enforce invariants directly in `__post_init__`.

```python
from dataclasses import dataclass
from decimal import Decimal


@dataclass(frozen=True)
class NonNegativeAmount:
    value: Decimal

    def __post_init__(self) -> None:
        if self.value < 0:
            raise ValueError(f"Amount must be non-negative, got {self.value}")
```

## 6. Boundary-Focused Testing

* Prefer small in-memory fakes implementing `Protocol` seams over `mocker.patch` or `unittest.mock.patch`, which couple tests to internal module layout.
* Assert observable outputs and state transitions at public boundaries rather than internal mock call counts.

## 7. Scope and Proportionality

* Keep diffs tightly scoped to the stated task; extract shared logic into one helper rather than introducing unnecessary indirection.
* Verify whether seemingly unused symbols are `Protocol` implementations, framework hooks, public APIs, or external entry points before removing them.
