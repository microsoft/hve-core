# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Polyglot Atheris fuzz harness for the ADR Author skill scripts.

Runs as a standalone Atheris fuzzer when invoked from the command line and as
a regular pytest test (importable and executable smoke check) when discovered
by pytest.

Targets:

* ``validate_frontmatter``: extracting and validating arbitrary YAML frontmatter and body sections.
* ``normalize_template``: detecting missing anchors and normalizing arbitrary markdown.
* ``update_lineage``: validating arbitrary slug strings and splitting frontmatter.
* ``_utils``: path-traversal detection and allow-root resolution.
"""

from __future__ import annotations

import sys
from contextlib import suppress
from pathlib import Path

import yaml

try:
    import atheris
except ImportError:  # pragma: no cover - atheris is optional in pytest mode
    atheris = None  # type: ignore[assignment]
    FUZZING = False
else:
    FUZZING = True

# Ensure the sibling `scripts/` directory is importable under both direct
# pytest execution and standalone invocation (with or without PYTHONPATH=scripts).
_SKILL_ROOT = Path(__file__).resolve().parent.parent
_SCRIPTS_DIR = _SKILL_ROOT / "scripts"
if str(_SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

import _utils  # noqa: E402
import normalize_template  # noqa: E402
import update_lineage  # noqa: E402
import validate_frontmatter  # noqa: E402

# Fail fast at import time if any bound target function is renamed or removed.
_EXTRACT_FRONTMATTER = validate_frontmatter._extract_frontmatter
_VALIDATE_FRONTMATTER = validate_frontmatter.validate_frontmatter
_VALIDATE_BODY = validate_frontmatter.validate_body
_FIND_MISSING_ANCHORS = normalize_template.find_missing_anchors
_NORMALIZE_TEMPLATE = normalize_template.normalize
_SAFE_SLUG = update_lineage._safe_slug
_SPLIT_FRONTMATTER = update_lineage._split_frontmatter
_HAS_TRAVERSAL_SEGMENTS = _utils.has_traversal_segments
_SAFE_RESOLVE = _utils.safe_resolve


def _fuzz_validate_frontmatter(data: bytes) -> None:
    """Feed arbitrary bytes through frontmatter extraction and validation."""
    text = data.decode("utf-8", errors="replace")
    with suppress(ValueError, KeyError, TypeError, UnicodeDecodeError):
        fm = _EXTRACT_FRONTMATTER(text)
        if fm is not None:
            _VALIDATE_FRONTMATTER(fm)
        _VALIDATE_BODY(text)


def _fuzz_normalize_template(data: bytes) -> None:
    """Feed arbitrary markdown through anchor detection and normalization."""
    text = data.decode("utf-8", errors="replace")
    with suppress(ValueError, KeyError, TypeError, UnicodeDecodeError):
        _FIND_MISSING_ANCHORS(text)
        _NORMALIZE_TEMPLATE(text)


def _fuzz_update_lineage(data: bytes) -> None:
    """Feed arbitrary bytes through slug validation and frontmatter splitting."""
    text = data.decode("utf-8", errors="replace")
    with suppress(ValueError, TypeError, UnicodeDecodeError):
        _SAFE_SLUG(text)
    with suppress(ValueError, TypeError, UnicodeDecodeError, yaml.YAMLError):
        _SPLIT_FRONTMATTER(text)


def _fuzz_utils(data: bytes) -> None:
    """Feed arbitrary path bytes through the traversal guards."""
    candidate = Path(data.decode("utf-8", errors="replace"))
    with suppress(ValueError, TypeError, OSError, UnicodeDecodeError):
        _HAS_TRAVERSAL_SEGMENTS(candidate)
    with suppress(ValueError, TypeError, OSError, UnicodeDecodeError):
        _SAFE_RESOLVE(candidate, [_SKILL_ROOT])


FUZZ_TARGETS = (
    _fuzz_validate_frontmatter,
    _fuzz_normalize_template,
    _fuzz_update_lineage,
    _fuzz_utils,
)


def _entry(data: bytes) -> None:
    """Atheris entrypoint: dispatch to one target per iteration."""
    if not data:
        return
    target = FUZZ_TARGETS[data[0] % len(FUZZ_TARGETS)]
    target(data[1:])


def test_fuzz_harness_importable() -> None:
    """Pytest smoke test: the harness imports, binds real targets, and dispatches sample bytes."""
    assert callable(_entry)
    assert len(FUZZ_TARGETS) == 4

    samples = (
        b"---\nid: '0001'\ntitle: Test\nstatus: proposed\n---\n# Test\n## Context\n> cite\n",
        b"# Title\n## Context\n## Drivers\n## Options\n## Decision\n## Consequences\n## References\n",
        b"valid-slug",
        b"../traversal/path",
        b"~\x13",
        b"",
    )
    for idx, target in enumerate(FUZZ_TARGETS):
        assert callable(target)
        for sample in samples:
            target(sample)
            _entry(bytes([idx]) + sample)


if __name__ == "__main__" and FUZZING:  # pragma: no cover - exercised by Atheris
    atheris.Setup(sys.argv, _entry)
    atheris.Fuzz()
