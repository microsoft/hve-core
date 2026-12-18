# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Refinement records share the reviews/logs area and the review rules."""

from __future__ import annotations

import pytest
from builders import (
    AS_OF,
    DAY,
    T,
    Workspace,
    details,
    refinement_text,
    research_text,
    review_text,
    rules_of,
    state_obj,
)
from rpi_tracking_audit._audit import Audit
from rpi_tracking_audit._discovery import classify_file
from rpi_tracking_audit._render import to_json

REFINEMENT = f"{T}/reviews/logs/{DAY}/alpha-refinement.md"
PLAN = f"{T}/plans/{DAY}/alpha-plan.md"
NO_FINDINGS = {"findings": (), "decisions": (), "outcome": "Clean"}


def _row(ws: Workspace) -> dict:
    return ws.audit().board[0]


@pytest.mark.parametrize(
    ("name", "kind", "n"),
    [
        ("alpha-refinement.md", "refinement", None),
        ("alpha-refinement-2.md", "refinement", 2),
        ("alpha-review.md", "review", None),
        ("alpha-review-3.md", "review", 3),
    ],
)
def test_given_reviews_logs_file_when_classified_then_kind_follows_the_suffix(
    name: str, kind: str, n: int | None
) -> None:
    # Arrange
    rel = f"reviews/logs/{DAY}/{name}"

    # Act
    info = classify_file(rel)

    # Assert
    assert info[:4] == ("current", "reviews/logs", kind, "alpha")
    assert info[5] == n
    assert info[7] is True


def test_given_decided_refinement_when_audited_then_listed_and_clean(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(REFINEMENT, refinement_text(final_outcome="Clean", **NO_FINDINGS))

    # Act
    audit = ws.audit()

    # Assert
    assert rules_of(audit) == set()
    row = audit.board[0]
    assert row["artifacts"]["refinement"] == [REFINEMENT]
    assert row["refinement"] == "Complete / Clean"
    assert row["state"] == "accepted"
    assert row["next"] == "none; task accepted in the Parent Decision Record"


def test_given_accepted_refinement_route_when_boarded_then_it_is_the_next_action(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(REFINEMENT, refinement_text())

    # Act
    row = _row(ws)

    # Assert
    assert row["state"] == "accepted"
    assert row["next"].startswith(f"refinement: /rpi phase=implement plan={PLAN}")


def test_given_open_review_route_when_boarded_then_refinement_follows_it(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task(review=review_text(outcome="Defects found", final_outcome="pending"))
    ws.write(
        REFINEMENT,
        refinement_text(
            findings=(("RF-001", "Low", "plan"),),
            decisions=(("FD-001", "RF-001", "accepted", "plan"),),
        ),
    )

    # Act
    nxt = _row(ws)["next"]

    # Assert
    assert nxt.endswith("; refinement: /rpi phase=plan task=alpha")
    assert nxt.index("/rpi phase=implement") < nxt.index("refinement:")


def test_given_undecided_refinement_finding_when_audited_then_rv4_names_the_fd_event(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(REFINEMENT, refinement_text(decisions=()))

    # Act
    audit = ws.audit()

    # Assert
    assert details(audit, "RV4") == [
        "`RF-001` [Low] has no deciding FD event in Decision History"
    ]
    assert (
        f"decide RF-001 in the Parent Decision Record of {REFINEMENT}"
        in (audit.board[0]["next"])
    )


def test_given_refinement_finding_without_marker_when_audited_then_rv1(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    text = refinement_text().replace("<!-- rpi:refinement id=RF-001 -->\n", "")
    ws.write(REFINEMENT, text)

    # Act
    audit = ws.audit()

    # Assert
    assert details(audit, "RV1") == [
        "`RF-001` has no `<!-- rpi:refinement id=RF-001 -->` marker"
    ]


@pytest.mark.parametrize(
    ("change", "rule"),
    [
        ({"outcome": "Conformant"}, "RV3"),
        ({"findings": (("RF-001", "Low", "somewhere"),)}, "RV2"),
        ({"final_outcome": "pending parent decision"}, "RV7"),
        (
            {"execution": "{{x}}", "outcome": "{{y}}", "record_execution": "started"},
            "RV8",
        ),
    ],
)
def test_given_broken_refinement_when_audited_then_the_review_rule_reports_it(
    ws: Workspace, change: dict, rule: str
) -> None:
    # Arrange
    ws.full_task()
    ws.write(REFINEMENT, refinement_text(**change))

    # Act
    audit = ws.audit()

    # Assert
    assert {f.rule for f in audit.findings if f.artifact == REFINEMENT} == {rule}


def test_given_deferred_high_refinement_finding_when_audited_then_no_conformant_rule(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(
        REFINEMENT,
        refinement_text(
            outcome="Clean",
            final_outcome="Clean",
            findings=(("RF-001", "High", "implement"),),
            decisions=(("FD-001", "RF-001", "deferred", "implement"),),
        ),
    )

    # Act
    audit = ws.audit()

    # Assert
    assert "RV6" not in rules_of(audit)


def test_given_numbered_refinement_when_audited_then_older_findings_are_history(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(REFINEMENT, refinement_text(decisions=()))
    newer = REFINEMENT.replace("-refinement.md", "-refinement-2.md")
    ws.write(newer, refinement_text(final_outcome="Clean", **NO_FINDINGS))

    # Act
    audit = ws.audit()

    # Assert
    older = [f for f in audit.findings if f.artifact == REFINEMENT]
    assert [(f.rule, f.severity) for f in older] == [("RV4", "info")]
    assert older[0].detail.endswith(f"(superseded by {newer})")
    assert audit.board[0]["next"] == (
        "none; task accepted in the Parent Decision Record"
    )


def test_given_misnamed_file_in_reviews_logs_when_audited_then_ly4_names_both_suffixes(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    ws.write(f"{T}/reviews/logs/{DAY}/alpha-notes.md", "x")

    # Act
    audit = ws.audit()

    # Assert
    assert details(audit, "LY4") == [
        (
            "expected `{slug}-review.md` or `{slug}-refinement.md` in reviews/logs; "
            "the file is listed but not modeled"
        )
    ]


def test_given_refinement_task_id_differs_when_audited_then_tk4(ws: Workspace) -> None:
    # Arrange
    ws.full_task()
    ws.write(
        REFINEMENT,
        refinement_text(final_outcome="Clean", **NO_FINDINGS).replace(
            "* Task ID: alpha", "* Task ID: other"
        ),
    )

    # Act
    audit = ws.audit()

    # Assert
    assert details(audit, "TK4")[0].endswith("refinement `other`")


def test_given_state_names_unwritten_refinement_when_audited_then_no_missing_path(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    state = state_obj()
    state["artifact_paths"]["refinement"] = REFINEMENT
    state["documents"]["refinement"] = []
    ws.state(f"{T}/rpi-sessions/{DAY}/alpha-work/alpha-state.json", state)

    # Act
    audit = ws.audit()

    # Assert
    assert not {"TK7", "TK13"} & rules_of(audit)


def test_given_state_with_optional_phases_when_reported_then_contract_fields_are_kept(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task()
    skills = {"refine": {"status": "completed", "decided_by": "user", "reason": None}}
    ws.state(
        f"{T}/rpi-sessions/{DAY}/alpha-work/alpha-state.json",
        state_obj(optional_skills=skills, not_in_contract="dropped"),
    )

    # Act
    state = to_json(ws.audit(), "0.0.0")["state_files"][0]["state"]

    # Assert
    assert state["optional_skills"] == skills
    assert "not_in_contract" not in state


def test_given_single_refinement_file_when_run_then_only_its_own_rules(
    ws: Workspace,
) -> None:
    # Arrange
    path = ws.write(REFINEMENT, refinement_text(decisions=()))
    audit = Audit(ws.root, AS_OF, 30, single=True)

    # Act
    audit.run_single(path)
    audit.finalize()

    # Assert
    assert rules_of(audit) == {"RV4"}
    assert "RV5" in audit.not_evaluated


def test_given_route_named_by_its_retired_skill_when_modeled_then_read_as_the_phase(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task(
        review=review_text(
            outcome="Defects found",
            final_outcome="Defects found",
            findings=(("RV-001", "Low", "rpi-implement"),),
            decisions=(("RD-001", "RV-001", "accepted", "rpi_plan"),),
        )
    )

    # Act
    audit = ws.audit()

    # Assert
    finding = audit.tasks["alpha"]["review"][0].model["findings"][0]
    assert (finding["destination"], finding["final_destination"]) == (
        "implement",
        "plan",
    )
    assert "RV2" not in rules_of(audit)


def test_given_provided_research_when_audited_then_disposition_is_in_vocabulary(
    ws: Workspace,
) -> None:
    # Arrange
    ws.full_task(research=research_text(disposition="provided"))

    # Act
    audit = ws.audit()

    # Assert
    assert "RS3" not in rules_of(audit)
