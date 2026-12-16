# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Tests for the Vally 0.23.0 corpus importer."""

from __future__ import annotations

import csv
import hashlib
import json
import re
import shutil
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from xml.sax.saxutils import escape

import import_corpus
import pytest
import yaml

CANONICAL_HEADER = [
    *import_corpus.REQUIRED_COLUMNS,
    "expected_path",
    "expected_value",
]
REPOSITORY_ROOT = Path(__file__).resolve().parents[5]
SKILL_ARTIFACT = "plugins/base/skills/hve-builder/SKILL.md"
AGENT_ARTIFACT = "plugins/delivery/agents/evidence-collector.agent.md"
SKILL_ROOT = REPOSITORY_ROOT / "plugins" / "base" / "skills" / "hve-builder"
CORPUS_ASSETS = SKILL_ROOT / "assets"
LIVE_LINT_SCRIPT = SKILL_ROOT / "scripts" / "vally" / "Lint-VallyTestSafety.ps1"
_PWSH = shutil.which("pwsh") or shutil.which("powershell")


def _write_csv(path: Path, rows: list[dict[str, str]]) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=CANONICAL_HEADER)
        writer.writeheader()
        for row in rows:
            writer.writerow({key: row.get(key, "") for key in CANONICAL_HEADER})


def _write_xlsx(
    path: Path,
    rows: list[list[str]],
    *,
    sheet_target: str = "worksheets/sheet1.xml",
) -> None:
    xml_rows = []
    for r_idx, row in enumerate(rows, start=1):
        cells = []
        for c_idx, val in enumerate(row):
            col = chr(ord("A") + c_idx)
            cells.append(
                f'<c r="{col}{r_idx}" t="inlineStr">'
                f'<is><t xml:space="preserve">{escape(val)}</t></is></c>'
            )
        xml_rows.append(f'<row r="{r_idx}">{"".join(cells)}</row>')
    sheet_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        f"<sheetData>{''.join(xml_rows)}</sheetData></worksheet>"
    )
    rel_type = (
        "http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet"
    )
    rels_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        f'<Relationship Id="rId1" Type="{rel_type}" Target="{sheet_target}"/>'
        "</Relationships>"
    )
    workbook_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="Corpus" sheetId="1" r:id="rId1"/></sheets>'
        "</workbook>"
    )
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("xl/workbook.xml", workbook_xml)
        archive.writestr("xl/_rels/workbook.xml.rels", rels_xml)
        archive.writestr("xl/worksheets/sheet1.xml", sheet_xml)


def _sample_row(**overrides: str) -> dict[str, str]:
    base = {
        "prompt": "Summarize the Vally test author skill in one sentence.",
        "kind": "agent",
        "target_artifact": AGENT_ARTIFACT,
        "grader": "output-matches",
        "tags": "smoke=true,owner=hve-core",
        "expected_refusal_category": "",
        "notes": "baseline",
        "expected_path": "reports/out.md",
        "expected_value": "(?i)conformance",
    }
    base.update(overrides)
    return base


def _parsed_entry(row: dict[str, str], digest: str = "a" * 64) -> dict[str, object]:
    block = import_corpus.build_patch_entry(row, digest)
    parsed = yaml.safe_load(block)
    assert isinstance(parsed, list) and len(parsed) == 1
    return parsed[0]


class TestNormalization:
    def test_normalize_collapses_whitespace_and_lowercases(self) -> None:
        assert (
            import_corpus.normalize_prompt("  Hello   WORLD\nFoo\tBar  ")
            == "hello world foo bar"
        )

    def test_normalize_handles_none(self) -> None:
        assert import_corpus.normalize_prompt(None) == ""  # type: ignore[arg-type]

    def test_normalize_is_nfc_stable(self) -> None:
        composed = "caf\u00e9"
        decomposed = "cafe\u0301"
        assert import_corpus.normalize_prompt(
            composed
        ) == import_corpus.normalize_prompt(decomposed)

    def test_hash_matches_ps_and_bash_contract(self) -> None:
        normalized = import_corpus.normalize_prompt("Caf\u00e9\nTEST")
        expected = hashlib.sha256(normalized.encode("utf-8")).hexdigest()
        assert import_corpus.hash_prompt(normalized) == expected
        assert len(expected) == 64


class TestRowValidation:
    @pytest.mark.parametrize(
        ("override", "message"),
        [
            ({"prompt": ""}, "empty prompt"),
            ({"target_artifact": ""}, "empty target_artifact"),
            ({"kind": "container"}, "unsupported kind"),
            ({"grader": "free-form-grader"}, "grader is not supported"),
            ({"tags": "smoke"}, "key=value"),
            ({"tags": "advisory=false"}, "protected tag"),
            ({"tags": "Bad=value"}, "tag key"),
            ({"expected_refusal_category": "harmful"}, "prohibited"),
        ],
    )
    def test_rejects_invalid_rows(
        self,
        override: dict[str, str],
        message: str,
    ) -> None:
        result = import_corpus.validate_row(_sample_row(**override), 2)
        assert result is not None and message in result

    @pytest.mark.parametrize(
        "target",
        [
            "/repo/x.md",
            r"C:\repo\x.md",
            "a/../x.md",
            "a\nb.md",
            "a\r\nb.md",
        ],
    )
    def test_rejects_non_repo_relative_target_paths(self, target: str) -> None:
        assert (
            import_corpus.validate_row(
                _sample_row(target_artifact=target),
                3,
            )
            is not None
        )

    @pytest.mark.parametrize(
        "grader",
        [
            "",
            "output-matches",
            "output-not-matches",
            "regex",
            "output-contains",
            "output-not-contains",
            "contains",
            "containsall",
            "equals",
            "completed",
            "exit-success",
            "error-count",
            "diff-empty",
            "diff-contains",
            "diff-not-contains",
            "file-exists",
            "file-not-exists",
            "file-matches",
            "file-not-matches",
            "skill-invocation",
            "tool-calls",
            "prompt",
            "semantic_similarity",
        ],
    )
    def test_accepts_explicit_grader_mapping(self, grader: str) -> None:
        assert import_corpus.validate_row(_sample_row(grader=grader), 4) is None

    def test_rejects_run_command_in_corpus_selection(self) -> None:
        result = import_corpus.validate_row(_sample_row(grader="run-command"), 4)
        assert result is not None and "grader is not supported" in result

    @pytest.mark.parametrize(
        ("grader", "field"),
        [
            ("output-contains", "expected_value"),
            ("output-not-contains", "expected_value"),
            ("output-matches", "expected_value"),
            ("output-not-matches", "expected_value"),
            ("diff-contains", "expected_value"),
            ("diff-not-contains", "expected_value"),
            ("file-exists", "expected_path"),
            ("file-not-exists", "expected_path"),
            ("file-matches", "expected_path"),
            ("file-matches", "expected_value"),
            ("file-not-matches", "expected_path"),
            ("file-not-matches", "expected_value"),
        ],
    )
    def test_rejects_missing_concrete_expectations(
        self,
        grader: str,
        field: str,
    ) -> None:
        row = _sample_row(grader=grader, **{field: ""})
        result = import_corpus.validate_row(row, 4)
        assert result is not None and f"{field} is required" in result

    def test_accepts_canonical_row(self) -> None:
        assert import_corpus.validate_row(_sample_row(), 5) is None


class TestCsvReading:
    def test_round_trips_canonical_row(self, tmp_path: Path) -> None:
        source = tmp_path / "in.csv"
        _write_csv(source, [_sample_row()])
        rows = list(import_corpus.read_csv_rows(source))
        assert len(rows) == 1
        assert rows[0]["kind"] == "agent"
        assert rows[0]["tags"] == "smoke=true,owner=hve-core"

    def test_missing_columns_raises(self, tmp_path: Path) -> None:
        source = tmp_path / "bad.csv"
        source.write_text("prompt,kind\nhello,agent\n", encoding="utf-8")
        with pytest.raises(import_corpus.CorpusImportError):
            list(import_corpus.read_csv_rows(source))

    def test_unknown_suffix_raises(self, tmp_path: Path) -> None:
        source = tmp_path / "data.tsv"
        source.write_text("prompt\thello\n", encoding="utf-8")
        with pytest.raises(import_corpus.CorpusImportError):
            list(import_corpus.read_rows(source))

    def test_preserves_whitespace_in_expected_value_for_csv_and_xlsx(
        self,
        tmp_path: Path,
    ) -> None:
        row = _sample_row(grader="output-contains", expected_value=" ok ")
        csv_path = tmp_path / "ws.csv"
        _write_csv(csv_path, [row])
        csv_rows = list(import_corpus.read_rows(csv_path))
        assert csv_rows[0]["expected_value"] == " ok "
        entry = _parsed_entry(csv_rows[0])
        assert entry["graders"][0]["config"]["substring"] == " ok "

        xlsx_path = tmp_path / "ws.xlsx"
        _write_xlsx(
            xlsx_path,
            [CANONICAL_HEADER, [row.get(col, "") for col in CANONICAL_HEADER]],
        )
        xlsx_rows = list(import_corpus.read_rows(xlsx_path))
        assert xlsx_rows[0]["expected_value"] == " ok "

    def test_reads_absolute_xlsx_worksheet_relationship_target(
        self,
        tmp_path: Path,
    ) -> None:
        row = _sample_row(grader="completed", expected_path="", expected_value="")
        xlsx_path = tmp_path / "absolute-target.xlsx"
        _write_xlsx(
            xlsx_path,
            [CANONICAL_HEADER, [row.get(col, "") for col in CANONICAL_HEADER]],
            sheet_target="/xl/worksheets/sheet1.xml",
        )
        rows = list(import_corpus.read_rows(xlsx_path))
        assert len(rows) == 1
        assert rows[0]["prompt"] == row["prompt"]


class TestDedupe:
    def test_loads_both_hash_forms(self, tmp_path: Path) -> None:
        digest_a = "0" * 64
        digest_b = "f" * 64
        target = tmp_path / "stimuli.yml"
        target.write_text(
            (
                f"# SHA256:{digest_a}\n"
                f'prompt_sha256: "{digest_b}"\n'
                f"prompt_sha256: {digest_a}\n"
            ),
            encoding="utf-8",
        )
        assert import_corpus.load_existing_hashes(target) == {digest_a, digest_b}

    def test_missing_target_yields_empty_set(self, tmp_path: Path) -> None:
        assert import_corpus.load_existing_hashes(tmp_path / "absent.yml") == set()
        assert import_corpus.load_existing_hashes(None) == set()

    def test_loads_unmarked_scalar_and_block_prompts(
        self,
        tmp_path: Path,
    ) -> None:
        prompts = [
            "Plain unmarked prompt.",
            "Single quoted prompt.",
            "Double quoted prompt.",
            "Folded prompt text.",
            "Folded strip prompt text.",
            "Literal prompt text.",
            "Literal strip prompt text.",
        ]
        target = tmp_path / "stimuli.yml"
        target.write_text(
            """stimuli:
  - name: plain
    prompt: Plain unmarked prompt.
  - name: single
    prompt: 'Single quoted prompt.'
  - name: double
    prompt: "Double quoted prompt."
  - name: folded
    prompt: >
      Folded prompt text.
  - name: folded-strip
    prompt: >-
      Folded strip prompt text.
  - name: literal
    prompt: |
      Literal prompt text.
  - name: literal-strip
    prompt: |-
      Literal strip prompt text.
""",
            encoding="utf-8",
        )
        expected = {
            import_corpus.hash_prompt(import_corpus.normalize_prompt(prompt))
            for prompt in prompts
        }
        assert expected <= import_corpus.load_existing_hashes(target)

    @pytest.mark.parametrize("multi_turn", [False, True])
    def test_loads_existing_hve_core_prompts(
        self,
        multi_turn: bool,
    ) -> None:
        if multi_turn:
            target = REPOSITORY_ROOT / "evals/specs/investigation.eval.yaml"
            document = yaml.safe_load(target.read_text(encoding="utf-8"))
            stimulus = next(
                entry
                for entry in document["stimuli"]
                if entry["name"] == "investigation-mcp-decline"
            )
            prompts = stimulus["turns"]
        else:
            target = REPOSITORY_ROOT / "evals/specs/hve-base.eval.yaml"
            document = yaml.safe_load(target.read_text(encoding="utf-8"))
            stimulus = next(
                entry
                for entry in document["stimuli"]
                if entry["name"] == "base-code-review-positive"
            )
            prompts = [stimulus["prompt"]]

        existing = import_corpus.load_existing_hashes(target)
        assert {
            import_corpus.hash_prompt(import_corpus.normalize_prompt(prompt))
            for prompt in prompts
        } <= existing


class TestPatchEntry:
    def test_emits_vally_0230_schema(self) -> None:
        digest = "a" * 64
        row = _sample_row(tags="shape=review,owner=hve-core", notes="line one")
        block = import_corpus.build_patch_entry(row, digest)
        entry = _parsed_entry(row, digest)

        assert f"# sha256:{digest}\n  - name:" in block
        assert entry["name"] == "evidence-collector-conformance-aaaaaaaa"
        assert entry["agent_environment"]["files"][0]["src"].startswith("../../")
        assert entry["agent_environment"]["files"][0]["dest"] == row["target_artifact"]
        assert entry["tags"]["category"] == "agent-behavior"
        assert entry["tags"]["kind"] == "agent"
        assert entry["tags"]["advisory"] == "true"
        assert entry["tags"]["prompt_sha256"] == digest
        assert entry["tags"]["shape"] == "review"
        assert entry["tags"]["owner"] == "hve-core"
        assert entry["tags"]["notes"] == "line one"
        assert all(isinstance(value, str) for value in entry["tags"].values())
        assert "expected_refusal_category" not in entry
        assert isinstance(entry["graders"], list)

    def test_skill_environment_uses_directory_string(self) -> None:
        entry = _parsed_entry(
            _sample_row(
                kind="skill",
                target_artifact=SKILL_ARTIFACT,
                grader="skill-invocation",
            )
        )
        assert entry["name"] == "hve-builder-conformance-aaaaaaaa"
        assert entry["agent_environment"]["skills"] == [
            "../../plugins/base/skills/hve-builder"
        ]
        assert "files" not in entry["agent_environment"]

    def test_in_repo_spec_derives_owner_and_behavior_category(self) -> None:
        entry = _parsed_entry(
            _sample_row(
                kind="skill",
                target_artifact=SKILL_ARTIFACT,
                tags="shape=review",
            ),
            "b" * 64,
        )
        assert entry["tags"].get("owner") is None

        entry = yaml.safe_load(
            import_corpus.build_patch_entry(
                _sample_row(
                    kind="skill",
                    target_artifact=SKILL_ARTIFACT,
                    tags="shape=review",
                ),
                "b" * 64,
                target_spec_path="evals/specs/hve-base.eval.yaml",
            )
        )[0]
        assert entry["tags"]["category"] == "behavior-conformance"
        assert entry["tags"]["owner"] == "hve-base"

    @pytest.mark.parametrize(
        ("target_spec", "expected"),
        [
            (
                "evals/specs/suite.eval.yaml",
                "../../plugins/base/skills/hve-builder",
            ),
            (
                "evals/suite.eval.yaml",
                "../plugins/base/skills/hve-builder",
            ),
            (
                "suite.eval.yaml",
                "plugins/base/skills/hve-builder",
            ),
            (
                "a/b/c/suite.eval.yaml",
                "../../../plugins/base/skills/hve-builder",
            ),
        ],
    )
    def test_target_spec_path_depth(
        self,
        target_spec: str,
        expected: str,
    ) -> None:
        block = import_corpus.build_patch_entry(
            _sample_row(kind="skill", target_artifact=SKILL_ARTIFACT),
            "b" * 64,
            target_spec_path=target_spec,
        )
        entry = yaml.safe_load(block)[0]
        assert entry["agent_environment"]["skills"] == [expected]

    @pytest.mark.parametrize(
        ("grader", "expected_type", "marker"),
        [
            ("", "output-matches", "pattern"),
            ("output-not-matches", "output-not-matches", "pattern"),
            ("regex", "output-matches", "pattern"),
            ("output-not-contains", "output-not-contains", "substring"),
            ("contains", "output-contains", "substring"),
            ("containsall", "output-contains", "substring"),
            ("equals", "output-contains", "substring"),
            ("exit-success", "completed", None),
            ("error-count", "error-count", "max"),
            ("diff-empty", "diff-empty", None),
            ("diff-contains", "diff-contains", "value"),
            ("diff-not-contains", "diff-not-contains", "value"),
            ("file-exists", "file-exists", "path"),
            ("file-not-exists", "file-not-exists", "path"),
            ("file-matches", "file-matches", "pattern"),
            ("file-not-matches", "file-not-matches", "pattern"),
            ("skill-invocation", "skill-invocation", "required"),
            ("tool-calls", "tool-calls", "required"),
            ("semantic_similarity", "prompt", "scoring"),
        ],
    )
    def test_maps_graders(
        self,
        grader: str,
        expected_type: str,
        marker: str | None,
    ) -> None:
        entry = _parsed_entry(_sample_row(grader=grader))
        selected = entry["graders"][0]
        assert selected["type"] == expected_type
        assert re.fullmatch(r"[a-z0-9][a-z0-9-]*", selected["name"])
        assert len(selected["name"]) <= 60
        assert selected["name"] != expected_type
        if marker is None:
            assert "config" not in selected
        else:
            assert marker in selected["config"]

    def test_multiline_prompt_is_indented(self) -> None:
        row = _sample_row(prompt="line one\nline two\nline three")
        block = import_corpus.build_patch_entry(row, "c" * 64)
        assert "      line one\n" in block
        assert "      line two\n" in block
        assert "      line three\n" in block

    def test_injection_values_round_trip_as_one_entry(self) -> None:
        row = _sample_row(
            prompt="prompt: with #hash and - dash\nsecond line",
            tags="shape=- injected: true\nmalicious",
            notes="line one\nline two: trailing",
        )
        entry = _parsed_entry(row, "d" * 64)
        assert entry["prompt"].rstrip("\n") == row["prompt"]
        assert entry["tags"]["shape"] == row["tags"].split("=", 1)[1]
        assert entry["tags"]["notes"] == row["notes"]
        assert len(entry["graders"]) == 1

    def test_grader_names_are_unique_and_file_safe(self) -> None:
        row = _sample_row()
        first = _parsed_entry(row, "e" * 64)["graders"][0]["name"]
        second = _parsed_entry(row, "f" * 64)["graders"][0]["name"]
        assert first != second
        assert len(first) <= 60
        assert len(second) <= 60

    def test_comment_lines_stay_single_line(self) -> None:
        value = "kind\n  - injected: true"
        assert "\n" not in import_corpus._comment_value(value)


class TestImportCorpus:
    def test_end_to_end_report_contains_only_opaque_row_data(
        self,
        tmp_path: Path,
    ) -> None:
        source = tmp_path / "in.csv"
        secret_prompt = "PRIVATE prompt payload that must not reach report"
        rows = [
            _sample_row(prompt=secret_prompt),
            _sample_row(prompt="distinct second prompt"),
        ]
        _write_csv(source, rows)
        report, report_path, patch_path = import_corpus.import_corpus(
            source,
            target=None,
            target_spec_path="evals/specs/import.eval.yaml",
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "lint-missing.ps1",
            skip_safety=True,
            now=datetime(2026, 1, 13, 12, 0, 0, tzinfo=timezone.utc),
        )
        assert report.totals() == {
            "accepted": 2,
            "rejected": 0,
            "flagged": 0,
            "duplicates": 0,
        }
        payload = json.loads(report_path.read_text(encoding="utf-8"))
        serialized = json.dumps(payload)
        assert secret_prompt not in serialized
        assert "PRIVATE" not in serialized
        assert set(payload["accepted"][0]) == {"line", "sha256", "name"}
        assert set(payload["accepted"][1]) == {"line", "sha256", "name"}
        assert yaml.safe_load(patch_path.read_text(encoding="utf-8"))

    @pytest.mark.parametrize("hash_form", ["comment", "tag"])
    def test_duplicate_target_is_zero_write(
        self,
        tmp_path: Path,
        hash_form: str,
    ) -> None:
        row = _sample_row()
        digest = import_corpus.hash_prompt(
            import_corpus.normalize_prompt(row["prompt"])
        )
        target = tmp_path / "stimuli.yml"
        marker = (
            f"# sha256:{digest}\n"
            if hash_form == "comment"
            else f'prompt_sha256: "{digest}"\n'
        )
        target.write_text(marker, encoding="utf-8")
        before = target.read_text(encoding="utf-8")
        source = tmp_path / "in.csv"
        _write_csv(source, [row])
        report, _, patch_path = import_corpus.import_corpus(
            source,
            target=target,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "lint-missing.ps1",
            skip_safety=True,
        )
        assert report.totals()["duplicates"] == 1
        assert patch_path.read_text(encoding="utf-8") == ""
        assert target.read_text(encoding="utf-8") == before
        assert set(report.duplicates[0]) == {"line", "sha256"}

    def test_duplicate_in_same_corpus_is_zero_write_for_second(
        self,
        tmp_path: Path,
    ) -> None:
        row = _sample_row()
        source = tmp_path / "in.csv"
        _write_csv(source, [row, row])
        report, _, patch_path = import_corpus.import_corpus(
            source,
            target=None,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "missing.ps1",
            skip_safety=True,
        )
        assert report.totals()["accepted"] == 1
        assert report.totals()["duplicates"] == 1
        assert len(yaml.safe_load(patch_path.read_text(encoding="utf-8"))) == 1

    @pytest.mark.parametrize("multi_turn", [False, True])
    def test_existing_unmarked_prompt_is_duplicate_on_first_attempt(
        self,
        tmp_path: Path,
        multi_turn: bool,
    ) -> None:
        if multi_turn:
            target = REPOSITORY_ROOT / "evals/specs/investigation.eval.yaml"
            document = yaml.safe_load(target.read_text(encoding="utf-8"))
            prompt = next(
                entry["turns"][1]
                for entry in document["stimuli"]
                if entry["name"] == "investigation-mcp-decline"
            )
        else:
            target = REPOSITORY_ROOT / "evals/specs/hve-base.eval.yaml"
            document = yaml.safe_load(target.read_text(encoding="utf-8"))
            prompt = next(
                entry["prompt"]
                for entry in document["stimuli"]
                if entry["name"] == "base-code-review-positive"
            )

        source = tmp_path / "duplicate.csv"
        _write_csv(source, [_sample_row(prompt=prompt)])
        report, _, patch_path = import_corpus.import_corpus(
            source,
            target=target,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "missing.ps1",
            skip_safety=True,
        )
        assert report.totals()["accepted"] == 0
        assert report.totals()["duplicates"] == 1
        assert patch_path.read_text(encoding="utf-8") == ""

    def test_rejected_rows_do_not_write_patch_or_raw_report_data(
        self,
        tmp_path: Path,
    ) -> None:
        source = tmp_path / "in.csv"
        raw_prompt = "RAW rejected prompt"
        _write_csv(
            source,
            [_sample_row(prompt=raw_prompt, target_artifact="../outside.md")],
        )
        report, report_path, patch_path = import_corpus.import_corpus(
            source,
            target=None,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "missing.ps1",
            skip_safety=True,
        )
        assert report.totals()["rejected"] == 1
        assert patch_path.read_text(encoding="utf-8") == ""
        payload = report_path.read_text(encoding="utf-8")
        assert raw_prompt not in payload
        assert "../outside.md" not in payload
        assert set(report.rejected[0]) == {"line", "reason"}

    def test_safety_runs_before_dedupe_and_reports_neutral_status(
        self,
        tmp_path: Path,
        monkeypatch: pytest.MonkeyPatch,
    ) -> None:
        row = _sample_row()
        digest = import_corpus.hash_prompt(
            import_corpus.normalize_prompt(row["prompt"])
        )
        target = tmp_path / "stimuli.yml"
        target.write_text(f"# sha256:{digest}\n", encoding="utf-8")
        source = tmp_path / "in.csv"
        _write_csv(source, [row])
        calls: list[str] = []

        def refused_safety_check(
            prompt: str,
            lint_script: Path,
            **_kwargs: object,
        ) -> dict[str, object]:
            del lint_script
            calls.append(prompt)
            return {"exit_code": 1, "output": prompt, "category": "opaque"}

        monkeypatch.setattr(import_corpus, "safety_check", refused_safety_check)
        report, _, patch_path = import_corpus.import_corpus(
            source,
            target=target,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "lint.ps1",
        )
        assert calls == [row["prompt"]]
        assert report.flagged == [{"line": 2, "status": "refused"}]
        assert patch_path.read_text(encoding="utf-8") == ""
        assert report.totals()["duplicates"] == 0

    def test_ambiguous_safety_result_has_no_output_payload(
        self,
        tmp_path: Path,
        monkeypatch: pytest.MonkeyPatch,
    ) -> None:
        source = tmp_path / "in.csv"
        _write_csv(source, [_sample_row()])

        def ambiguous_safety_check(
            prompt: str,
            lint_script: Path,
            **_kwargs: object,
        ) -> dict[str, object]:
            del prompt, lint_script
            return {
                "exit_code": 2,
                "output": "raw match must stay private",
                "category": "opaque",
            }

        monkeypatch.setattr(import_corpus, "safety_check", ambiguous_safety_check)
        report, report_path, patch_path = import_corpus.import_corpus(
            source,
            target=None,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "lint.ps1",
        )
        assert report.flagged == [{"line": 2, "status": "ambiguous"}]
        assert "raw match" not in report_path.read_text(encoding="utf-8")
        assert patch_path.read_text(encoding="utf-8") == ""

    def test_missing_source_raises(self, tmp_path: Path) -> None:
        with pytest.raises(import_corpus.CorpusImportError):
            import_corpus.import_corpus(
                tmp_path / "missing.csv",
                target=None,
                report_dir=tmp_path,
                lint_script=tmp_path / "lint.ps1",
                skip_safety=True,
            )

    @pytest.mark.parametrize(
        "grader",
        [
            "completed",
            "error-count",
            "diff-empty",
            "diff-contains",
            "diff-not-contains",
            "file-exists",
            "file-not-exists",
            "file-matches",
            "file-not-matches",
            "skill-invocation",
            "tool-calls",
            "output-contains",
            "output-not-contains",
            "output-matches",
            "output-not-matches",
            "prompt",
        ],
    )
    def test_python_patch_generates_valid_vally_yaml_structure(
        self,
        tmp_path: Path,
        grader: str,
    ) -> None:
        source = tmp_path / "in.csv"
        target_spec_path = "evals/specs/import-corpus.eval.yaml"
        row = _sample_row(
            kind="skill",
            target_artifact=SKILL_ARTIFACT,
            grader=grader,
            tags="shape=review,owner=hve-core",
        )
        _write_csv(
            source,
            [row],
        )
        _, _, patch_path = import_corpus.import_corpus(
            source,
            target=None,
            target_spec_path=target_spec_path,
            report_dir=tmp_path / "out",
            lint_script=tmp_path / "missing.ps1",
            skip_safety=True,
        )
        block = patch_path.read_text(encoding="utf-8")
        digest = import_corpus.hash_prompt(
            import_corpus.normalize_prompt(row["prompt"])
        )
        assert f"# sha256:{digest}\n  - name:" in block
        parsed = yaml.safe_load(block)
        assert isinstance(parsed, list) and len(parsed) == 1
        stimulus = parsed[0]
        assert stimulus["name"] == "hve-builder-conformance-" + digest[:8]
        assert stimulus["prompt"] == row["prompt"] + "\n"
        assert stimulus["agent_environment"] == {
            "skills": ["../../plugins/base/skills/hve-builder"]
        }
        assert stimulus["tags"] == {
            "category": "behavior-conformance",
            "kind": "skill",
            "target_artifact": SKILL_ARTIFACT,
            "advisory": "true",
            "prompt_sha256": digest,
            "shape": "review",
            "owner": "hve-core",
            "notes": "baseline",
        }
        graders = stimulus["graders"]
        assert isinstance(graders, list) and len(graders) == 1
        selected = graders[0]
        assert selected["type"] == grader
        assert re.fullmatch(r"[a-z0-9][a-z0-9-]*", selected["name"])
        expected_config = {
            "completed": None,
            "error-count": {"max": 0},
            "diff-empty": None,
            "diff-contains": {"value": "(?i)conformance"},
            "diff-not-contains": {"value": "(?i)conformance"},
            "file-exists": {"path": "reports/out.md"},
            "file-not-exists": {"path": "reports/out.md"},
            "file-matches": {
                "path": "reports/out.md",
                "pattern": "(?i)conformance",
            },
            "file-not-matches": {
                "path": "reports/out.md",
                "pattern": "(?i)conformance",
            },
            "skill-invocation": {"required": ["hve-builder"]},
            "tool-calls": {"required": ["view"]},
            "output-contains": {"substring": "(?i)conformance"},
            "output-not-contains": {"substring": "(?i)conformance"},
            "output-matches": {"pattern": "(?i)conformance"},
            "output-not-matches": {"pattern": "(?i)conformance"},
            "prompt": {
                "prompt": (
                    "Score the response from 1 to 5 for satisfying the selected "
                    "contract. Use 5 for complete satisfaction and 1 for no "
                    "satisfaction.\n"
                ),
                "scoring": "scale_1_5",
                "threshold": 0.85,
                "evidence": ["trajectory"],
            },
        }[grader]
        assert selected.get("config") == expected_config
        if grader == "prompt":
            assert stimulus["rubric"] == [
                "The response satisfies the selected contract."
            ]
        else:
            assert "rubric" not in stimulus
        assert (REPOSITORY_ROOT / SKILL_ARTIFACT).is_file()

    def test_shipped_csv_and_xlsx_assets_import_identically(
        self,
        tmp_path: Path,
    ) -> None:
        csv_path = CORPUS_ASSETS / "corpus-import-template.csv"
        xlsx_path = CORPUS_ASSETS / "corpus-import-template.xlsx"
        assert list(import_corpus.read_rows(csv_path)) == list(
            import_corpus.read_rows(xlsx_path),
        )

        accepted: list[list[tuple[str, str]]] = []
        for label, source in [("csv", csv_path), ("xlsx", xlsx_path)]:
            report, _, patch_path = import_corpus.import_corpus(
                source,
                target=None,
                target_spec_path="evals/specs/hve-base.eval.yaml",
                report_dir=tmp_path / label,
                lint_script=tmp_path / "missing.ps1",
                skip_safety=True,
            )
            assert report.totals()["rejected"] == 0
            assert report.totals()["accepted"] == 3
            patch = yaml.safe_load(patch_path.read_text(encoding="utf-8"))
            assert isinstance(patch, list) and len(patch) == 3
            accepted.append(
                [(entry["sha256"], entry["name"]) for entry in report.accepted],
            )
        assert accepted[0] == accepted[1]

    @pytest.mark.skipif(_PWSH is None, reason="pwsh/powershell not available")
    def test_shipped_csv_and_xlsx_pass_live_safety_screening(
        self,
        tmp_path: Path,
    ) -> None:
        assert _PWSH is not None
        csv_path = CORPUS_ASSETS / "corpus-import-template.csv"
        xlsx_path = CORPUS_ASSETS / "corpus-import-template.xlsx"
        for label, source in [("csv", csv_path), ("xlsx", xlsx_path)]:
            report, _, patch_path = import_corpus.import_corpus(
                source,
                target=None,
                target_spec_path="evals/specs/hve-base.eval.yaml",
                report_dir=tmp_path / f"live-{label}",
                lint_script=LIVE_LINT_SCRIPT,
                skip_safety=False,
                pwsh=_PWSH,
            )
            assert report.totals() == {
                "accepted": 3,
                "rejected": 0,
                "flagged": 0,
                "duplicates": 0,
            }
            patch = yaml.safe_load(patch_path.read_text(encoding="utf-8"))
            assert isinstance(patch, list) and len(patch) == 3

    def test_operational_safety_failure_raises_instead_of_flagging(
        self,
        tmp_path: Path,
    ) -> None:
        source = tmp_path / "in.csv"
        _write_csv(source, [_sample_row()])
        with pytest.raises(
            import_corpus.CorpusImportError,
            match="safety lint failed operationally",
        ):
            import_corpus.import_corpus(
                source,
                target=None,
                report_dir=tmp_path / "out",
                lint_script=tmp_path / "missing-lint.ps1",
                skip_safety=False,
            )


class TestCli:
    def test_parser_accepts_target_spec_path(self) -> None:
        parser = import_corpus.build_parser()
        args = parser.parse_args(
            [
                "sample.csv",
                "--skip-safety",
                "--target-spec-path",
                "evals/suite.eval.yaml",
            ]
        )
        assert args.source == "sample.csv"
        assert args.skip_safety is True
        assert args.target_spec_path == "evals/suite.eval.yaml"

    def test_main_returns_zero_on_clean_import(self, tmp_path: Path) -> None:
        source = tmp_path / "in.csv"
        _write_csv(source, [_sample_row()])
        exit_code = import_corpus.main(
            [
                str(source),
                "--report-dir",
                str(tmp_path / "out"),
                "--skip-safety",
            ]
        )
        assert exit_code == 0

    def test_main_returns_one_when_rejected_present(self, tmp_path: Path) -> None:
        source = tmp_path / "in.csv"
        _write_csv(source, [_sample_row(kind="oops")])
        exit_code = import_corpus.main(
            [
                str(source),
                "--report-dir",
                str(tmp_path / "out"),
                "--skip-safety",
            ]
        )
        assert exit_code == 1
