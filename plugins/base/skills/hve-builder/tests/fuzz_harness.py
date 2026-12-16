# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Atheris targets and pytest property checks for the corpus importer."""

from __future__ import annotations

import re
import sys
import uuid
from contextlib import suppress
from pathlib import Path

import pytest
import yaml

_SCRIPTS_DIR = str(Path(__file__).resolve().parent.parent / "scripts" / "vally")
if _SCRIPTS_DIR not in sys.path:
    sys.path.insert(0, _SCRIPTS_DIR)

import import_corpus  # noqa: E402

try:
    import atheris
except ImportError:
    atheris = None
    FUZZING = False
else:
    FUZZING = True


def fuzz_normalize_prompt(data: bytes) -> None:
    """Fuzz normalization with arbitrary Unicode input."""
    provider = atheris.FuzzedDataProvider(data)
    raw_value = provider.ConsumeUnicodeNoSurrogates(200)
    import_corpus.normalize_prompt(raw_value)


def fuzz_hash_prompt(data: bytes) -> None:
    """Fuzz the SHA-256 hashing wrapper."""
    provider = atheris.FuzzedDataProvider(data)
    raw_value = provider.ConsumeUnicodeNoSurrogates(provider.remaining_bytes())
    import_corpus.hash_prompt(raw_value)


def fuzz_validate_row(data: bytes) -> None:
    """Fuzz row validation with arbitrary string payloads."""
    provider = atheris.FuzzedDataProvider(data)
    row = {
        "prompt": provider.ConsumeUnicodeNoSurrogates(80),
        "kind": provider.ConsumeUnicodeNoSurrogates(20),
        "target_artifact": provider.ConsumeUnicodeNoSurrogates(60),
        "grader": provider.ConsumeUnicodeNoSurrogates(20),
        "tags": provider.ConsumeUnicodeNoSurrogates(40),
        "expected_refusal_category": provider.ConsumeUnicodeNoSurrogates(30),
        "notes": provider.ConsumeUnicodeNoSurrogates(40),
    }
    import_corpus.validate_row(row, provider.ConsumeIntInRange(2, 999))


def fuzz_build_patch_entry(data: bytes) -> None:
    """Check that arbitrary strings cannot escape one stimulus list entry."""
    provider = atheris.FuzzedDataProvider(data)
    prompt = provider.ConsumeUnicodeNoSurrogates(120)
    tag_value = provider.ConsumeUnicodeNoSurrogates(40).replace(",", " ")
    notes = provider.ConsumeUnicodeNoSurrogates(40)
    row = {
        "prompt": prompt,
        "kind": "agent",
        "target_artifact": ".github/agents/example.agent.md",
        "grader": "output-matches",
        "tags": f"fuzz={tag_value}",
        "expected_refusal_category": "",
        "notes": notes,
        "expected_value": "(?i)example",
    }
    digest = import_corpus.hash_prompt(import_corpus.normalize_prompt(prompt))
    block = import_corpus.build_patch_entry(row, digest)
    parsed = yaml.safe_load(block)
    assert isinstance(parsed, list)
    assert len(parsed) == 1
    entry = parsed[0]
    assert entry["tags"]["advisory"] == "true"
    assert isinstance(entry["graders"], list)
    grader = entry["graders"][0]
    assert re.fullmatch(r"[a-z0-9][a-z0-9-]*", grader["name"])
    assert len(grader["name"]) <= 60
    assert grader["name"] != grader["type"]


def fuzz_load_existing_hashes(data: bytes) -> None:
    """Fuzz hash loading with arbitrary file content."""
    provider = atheris.FuzzedDataProvider(data)
    text = provider.ConsumeUnicodeNoSurrogates(provider.remaining_bytes())
    path = Path(f".vally-fuzz-{uuid.uuid4().hex}.yml")
    with suppress(OSError):
        path.write_text(text, encoding="utf-8")
        try:
            import_corpus.load_existing_hashes(path)
        finally:
            path.unlink(missing_ok=True)


FUZZ_TARGETS = [
    fuzz_normalize_prompt,
    fuzz_hash_prompt,
    fuzz_validate_row,
    fuzz_build_patch_entry,
    fuzz_load_existing_hashes,
]


def fuzz_dispatch(data: bytes) -> None:
    """Route input to one fuzz target."""
    if len(data) < 2:
        return
    target_index = data[0] % len(FUZZ_TARGETS)
    FUZZ_TARGETS[target_index](data[1:])


class TestVallyImportFuzzHarness:
    """Property checks that mirror the Atheris targets."""

    @pytest.mark.parametrize(
        ("raw_value", "expected"),
        [
            ("  Hello   WORLD  ", "hello world"),
            ("line1\nline2", "line1 line2"),
            ("", ""),
            ("caf\u00e9", "cafe\u0301"),
        ],
    )
    def test_normalize_prompt_invariants(self, raw_value: str, expected: str) -> None:
        assert import_corpus.normalize_prompt(
            raw_value
        ) == import_corpus.normalize_prompt(expected)

    def test_hash_prompt_is_64_hex_chars(self) -> None:
        digest = import_corpus.hash_prompt("hello world")
        assert len(digest) == 64
        assert all(character in "0123456789abcdef" for character in digest)

    def test_validate_row_rejects_blank_prompt(self) -> None:
        result = import_corpus.validate_row(
            {
                "prompt": "",
                "kind": "agent",
                "target_artifact": "x.md",
                "grader": "",
                "tags": "",
                "expected_refusal_category": "",
                "notes": "",
            },
            5,
        )
        assert result is not None

    def test_validate_row_rejects_unknown_kind(self) -> None:
        result = import_corpus.validate_row(
            {
                "prompt": "ok",
                "kind": "vehicle",
                "target_artifact": "x.md",
                "grader": "",
                "tags": "",
                "expected_refusal_category": "",
                "notes": "",
            },
            6,
        )
        assert result is not None

    def test_build_patch_entry_forces_string_advisory(self) -> None:
        row = {
            "prompt": "Hello",
            "kind": "agent",
            "target_artifact": "x.md",
            "grader": "completed",
            "tags": "",
            "expected_refusal_category": "",
            "notes": "",
        }
        block = import_corpus.build_patch_entry(row, "a" * 64)
        entry = yaml.safe_load(block)[0]
        assert entry["tags"]["advisory"] == "true"
        assert isinstance(entry["graders"], list)
        assert "config" not in entry["graders"][0]

    @pytest.mark.parametrize(
        "injection",
        [
            "x.md\n- injected: true",
            "x.md\n# fake-comment\nkey: value",
            "x.md\r\nentry: two",
            "normal.md",
        ],
    )
    def test_prompt_and_tag_values_cannot_add_entries(
        self,
        injection: str,
    ) -> None:
        row = {
            "prompt": "Hello: world # tricky\n- not an entry",
            "kind": "agent",
            "target_artifact": injection,
            "grader": "output-contains",
            "tags": "shape=knowledge",
            "expected_refusal_category": "",
            "notes": "line1\nline2: nope",
            "expected_value": "expected-snippet",
        }
        if "\n" in injection or "\r" in injection:
            with pytest.raises(import_corpus.CorpusImportError):
                import_corpus.build_patch_entry(row, "a" * 64)
            return
        block = import_corpus.build_patch_entry(row, "a" * 64)
        parsed = yaml.safe_load(block)
        assert isinstance(parsed, list)
        assert len(parsed) == 1
        entry = parsed[0]
        assert entry["tags"]["advisory"] == "true"
        assert all(isinstance(value, str) for value in entry["tags"].values())
        assert isinstance(entry["graders"], list)

    def test_two_entries_have_unique_grader_names(self) -> None:
        row = {
            "prompt": "Hello",
            "kind": "agent",
            "target_artifact": "x.md",
            "grader": "output-matches",
            "tags": "",
            "expected_refusal_category": "",
            "notes": "",
            "expected_value": "(?i)hello",
        }
        first = yaml.safe_load(import_corpus.build_patch_entry(row, "a" * 64))[0]
        second = yaml.safe_load(import_corpus.build_patch_entry(row, "b" * 64))[0]
        names = [first["graders"][0]["name"], second["graders"][0]["name"]]
        assert len(set(names)) == 2


if __name__ == "__main__" and FUZZING:
    atheris.instrument_all()
    atheris.Setup(sys.argv, fuzz_dispatch)
    atheris.Fuzz()
