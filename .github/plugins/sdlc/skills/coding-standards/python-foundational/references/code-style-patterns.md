---
title: Python Typing, Boundaries, and Testing Patterns
description: Concrete before/after examples for Sections 1 through 7 of the python-foundational skill checklist
author: microsoft/hve-core
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - python
  - coding-standards
  - typing
  - pydantic
  - protocol
estimated_reading_time: 4
---

# Python Typing, Boundaries, and Testing Patterns

Concrete before/after examples supporting Sections 1–7 of the `python-foundational` checklist.

## Closed Sets with `StrEnum`

Convert raw strings to `StrEnum` members at the boundary and compare members with `is`. Ruff `F632` catches accidental `is "literal"` checks, and comparing an unconverted raw string with `is` evaluates to `False`.

```python
from enum import StrEnum


# Avoid: bare strings allow invalid values and hide typos from tooling
def is_billable_raw(status: str) -> bool:
    return status == "paid"


# Prefer: closed enum parsed at the boundary, compared by identity
class InvoiceStatus(StrEnum):
    DRAFT = "draft"
    PAID = "paid"
    VOID = "void"


def is_billable(status: InvoiceStatus) -> bool:
    return status is InvoiceStatus.PAID
```

## Typed Models and `Protocol` Dependency Injection

Pass typed records and inject collaborators through a `Protocol` seam instead of reading untyped dictionaries and instantiating backends behind `if`/`elif` branches.

```python
from decimal import Decimal
from typing import Any, Protocol


# Avoid: untyped dicts, string keys, and branch-selected concrete dependencies
def summarize_raw(records: list[dict[str, Any]], backend: str) -> Decimal:
    store = PostgresLedger() if backend == "postgres" else SqliteLedger()
    store.record_audit("summary")
    return sum(
        (Decimal(r["amount"]) for r in records if r["status"] == "paid"),
        Decimal("0"),
    )


# Prefer: typed attributes and an injected Protocol seam
class LedgerAudit(Protocol):
    def record_audit(self, event: str) -> None: ...


def summarize_paid(invoices: list[Invoice], audit: LedgerAudit) -> Decimal:
    audit.record_audit("summary")
    return sum(
        (inv.amount for inv in invoices if inv.status is InvoiceStatus.PAID),
        Decimal("0"),
    )
```

When runtime data selects behavior (for example, choosing a serializer from a user-supplied format), use an explicit typed registry mapping enum members to callables:

```python
from collections.abc import Callable


class ExportFormat(StrEnum):
    CSV = "csv"
    JSON = "json"


Serializer = Callable[[list[Invoice]], bytes]

SERIALIZERS: dict[ExportFormat, Serializer] = {
    ExportFormat.CSV: serialize_csv,
    ExportFormat.JSON: serialize_json,
}
```

When dictionary keys are genuinely dynamic, still type the value side (`dict[str, ServiceHealth]`, not `dict[str, Any]`).

## Validation Boundaries vs. Internal Data

Validate untrusted external or process-boundary inputs once with Pydantic `BaseModel`, then pass the validated object directly to internal callers. Skip field-copying mirror dataclasses and `to_domain()` converters.

```python
from dataclasses import dataclass
from decimal import Decimal
from pydantic import BaseModel


# Boundary model: validates untrusted JSON once and flows inward as-is
class InvoicePayload(BaseModel):
    reference: str
    status: InvoiceStatus
    amount: Decimal


# Avoid: mirror dataclass and field-copying converter with no added invariant
@dataclass(frozen=True)
class InvoiceDomain:
    reference: str
    status: InvoiceStatus
    amount: Decimal


def to_domain(payload: InvoicePayload) -> InvoiceDomain:
    return InvoiceDomain(
        reference=payload.reference,
        status=payload.status,
        amount=payload.amount,
    )


# Prefer: pass the validated Pydantic model directly inward
def ingest_invoice(raw_json: bytes, audit: LedgerAudit) -> None:
    invoice = InvoicePayload.model_validate_json(raw_json)
    process_invoice(invoice, audit)


# Internal value object: frozen dataclass enforcing a domain invariant
@dataclass(frozen=True)
class NonNegativeAmount:
    value: Decimal

    def __post_init__(self) -> None:
        if self.value < 0:
            raise ValueError(f"Amount must be non-negative, got {self.value}")
```

## Testing with In-Memory `Protocol` Fakes

Implement the `Protocol` seam with a small in-memory fake instead of patching internal imports with `mocker.patch` or `unittest.mock.patch`. Assert observable outcomes and state transitions at public boundaries.

```python
class FakeAudit:
    def __init__(self) -> None:
        self.events: list[str] = []

    def record_audit(self, event: str) -> None:
        self.events.append(event)


def test_summarize_paid_totals_only_paid_invoices() -> None:
    audit = FakeAudit()
    invoices = [
        Invoice(reference="INV-1", status=InvoiceStatus.PAID, amount=Decimal("40.00")),
        Invoice(reference="INV-2", status=InvoiceStatus.DRAFT, amount=Decimal("15.00")),
    ]

    total = summarize_paid(invoices, audit)

    assert total == Decimal("40.00")
    assert audit.events == ["summary"]
```

## Seams, Scope & Proportionality

Use a `Protocol` when callers or tests need to substitute a collaborator (for example, storage, HTTP clients, or clocks); skip empty wrapper classes over pure internal helpers with a single concrete implementation:

```python
# Avoid: empty wrapper class over a pure helper with no I/O boundary
class SlugFormatter:
    def format(self, title: str) -> str:
        return title.strip().lower().replace(" ", "-")


# Prefer: direct function until a second behavior or boundary seam exists
def format_slug(title: str) -> str:
    return title.strip().lower().replace(" ", "-")
```

Keep diffs tightly scoped to the task and proportionate to the problem (extracting shared validation calls for one typed helper, not an event bus). Before flagging or removing seemingly unused code, confirm it is not a `Protocol` implementation, framework hook, public API, or external entry point.

## Tooling Verification Commands

Run formatting, linting, typing, and tests through `uv run`:

```bash
uv run ruff check .
uv run ruff format --check .
uv run ty check        # or pyright / mypy per project configuration
uv run pytest
```
