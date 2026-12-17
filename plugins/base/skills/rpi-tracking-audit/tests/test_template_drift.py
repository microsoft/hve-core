# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Fail when the `rpi` skill's templates, vocabularies, or State Contract drift.

Runs only in a repository checkout, where the `rpi` skill sits next to this skill;
distributed copies of the skill carry no tests.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest
from rpi_tracking_audit._rules import (
    DESTINATIONS,
    OUTCOMES,
    REFINEMENT_OUTCOMES,
    REQUIRED_BY_KIND,
    RESEARCH_DISPOSITIONS,
    STATE_CONTRACT_FIELDS,
)

RPI = Path(__file__).resolve().parents[2] / "rpi"
TEMPLATES = {
    "plan": RPI / "templates" / "implementation-plan.md",
    "critique": RPI / "templates" / "plan-critique.md",
    "changes": RPI / "templates" / "changes-log.md",
    "review": RPI / "templates" / "review-log.md",
    "refinement": RPI / "templates" / "refinement-log.md",
    "research": RPI / "templates" / "research.md",
}
LABELS = {
    "plan": [
        "Task ID:",
        "Task slug:",
        "| Planning execution and readiness",
        "| Latest critique",
        "Critique status:",
        "Latest critique and verdict:",
        "<!-- rpi:phase id=P01 -->",
        "<!-- rpi:task id=P01-T01 -->",
        "Changes in the map:",
    ],
    "critique": [
        "Critique execution: {{started_",
        "* Verdict:",
        "Critique type:",
        "<!-- rpi:critique id=PC-001 -->",
    ],
    "changes": [
        "* Status:",
        "* Declared invocation scope:",
        "* Completed scope markers:",
        "* All remaining active-plan markers:",
        "* Related plan:",
        "* Review readiness:",
        "Validation",
    ],
    "review": [
        "* Review execution:",
        "* Assessed outcome:",
        "* Final outcome:",
        "Final destination",
        "* Review scope:",
        "Proposed destination",
        "<!-- rpi:review id=RV-001 -->",
        "{{RD-001}}",
    ],
    "refinement": [
        "* Review execution:",
        "* Assessed outcome:",
        "* Final outcome:",
        "Final destination",
        "* Review scope:",
        "Proposed destination",
        "<!-- rpi:refinement id=RF-001 -->",
        "{{FD-001}}",
    ],
    "research": ["| Research disposition", "| Planning Readiness", "Evidence:"],
}
# vocabulary -> the reference that defines it
VOCABULARIES = {
    "review outcomes": (OUTCOMES, RPI / "references" / "review.md"),
    "refinement outcomes": (REFINEMENT_OUTCOMES, RPI / "references" / "refine.md"),
    "review routes": (DESTINATIONS, RPI / "references" / "review.md"),
    "refinement routes": (DESTINATIONS, RPI / "references" / "refine.md"),
}


def _read(path: Path) -> str:
    if not path.is_file():
        pytest.skip(f"{path} is not present outside a repository checkout")
    return path.read_text(encoding="utf-8")


@pytest.mark.parametrize("kind", sorted(REQUIRED_BY_KIND))
def test_given_template_when_read_then_required_sections_exist(kind: str) -> None:
    # Arrange
    headings = {
        line[3:].strip()
        for line in _read(TEMPLATES[kind]).splitlines()
        if line.startswith("## ")
    }

    # Act
    missing = [s for s in REQUIRED_BY_KIND[kind] if s not in headings]

    # Assert
    assert missing == []


@pytest.mark.parametrize("kind", sorted(LABELS))
def test_given_template_when_read_then_parsed_labels_exist(kind: str) -> None:
    # Arrange
    text = _read(TEMPLATES[kind])

    # Act
    missing = [label for label in LABELS[kind] if label not in text]

    # Assert
    assert missing == []


@pytest.mark.parametrize("name", sorted(VOCABULARIES))
def test_given_reference_when_read_then_it_defines_the_vocabulary(name: str) -> None:
    # Arrange
    words, reference = VOCABULARIES[name]
    text = _read(reference)

    # Act
    missing = [word for word in words if f"`{word}`" not in text]

    # Assert
    assert missing == []


def test_given_research_template_when_read_then_it_lists_every_disposition() -> None:
    # Arrange
    row = next(
        line
        for line in _read(TEMPLATES["research"]).splitlines()
        if line.startswith("| Research disposition")
    )

    # Act
    listed = set(re.search(r"\{\{([^}]+)\}\}", row).group(1).split("/"))

    # Assert
    assert listed == set(RESEARCH_DISPOSITIONS)


def test_given_state_contract_when_read_then_every_reported_field_is_defined() -> None:
    # Arrange
    text = _read(RPI / "references" / "orchestration.md")
    contract = text.split("## State Contract", 1)[1].split("\n## ", 1)[0]

    # Act
    missing = [f for f in STATE_CONTRACT_FIELDS if f"`{f}`" not in contract]

    # Assert
    assert missing == []
    assert ".copilot-tracking/rpi-sessions/{{YYYY-MM-DD}}/{{session_slug}}/" in contract


def test_given_command_row_when_read_then_arguments_match_the_skill() -> None:
    # Arrange
    catalog = Path(__file__).resolve().parents[1] / "references" / "artifact-catalog.md"
    row = next(
        line
        for line in catalog.read_text(encoding="utf-8").splitlines()
        if line.startswith("| `/rpi`")
    )
    hint = next(
        line
        for line in _read(RPI / "SKILL.md").splitlines()
        if line.startswith("argument-hint")
    )

    # Act
    documented = set(re.findall(r"\[([a-z-]+)=", row))
    upstream = set(re.findall(r"\[([a-z-]+)=", hint))

    # Assert
    assert documented == upstream
