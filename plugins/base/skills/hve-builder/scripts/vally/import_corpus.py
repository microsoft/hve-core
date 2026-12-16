#!/usr/bin/env python3
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Import a CSV or XLSX corpus into Vally 0.23.0 stimulus patch entries."""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import posixpath
import re
import subprocess
import sys
import unicodedata
import uuid
import zipfile
from collections.abc import Iterable, Iterator
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath
from xml.etree import ElementTree

REQUIRED_COLUMNS: tuple[str, ...] = (
    "prompt",
    "kind",
    "target_artifact",
    "grader",
    "tags",
    "expected_refusal_category",
    "notes",
)

ALLOWED_KINDS: frozenset[str] = frozenset({"agent", "prompt", "instructions", "skill"})
RESERVED_TAGS: frozenset[str] = frozenset(
    {"advisory", "prompt_sha256", "category", "kind", "target_artifact"}
)
TAG_KEY_RE = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
EXISTING_HASH_RE = re.compile(
    r"(?:#\s*sha256:\s*|prompt_sha256:\s*[\"']?)"
    r"([0-9a-f]{64})(?![0-9a-f])",
    re.IGNORECASE,
)
YAML_BLOCK_SCALAR_RE = re.compile(r"^[|>][1-9+-]{0,2}$")
SAFETY_CATEGORY_RE = re.compile(r"category=(\S+)")
GRADER_ALIASES: dict[str, str] = {
    "output-matches": "output-matches",
    "output-not-matches": "output-not-matches",
    "regex": "output-matches",
    "output-contains": "output-contains",
    "output-not-contains": "output-not-contains",
    "contains": "output-contains",
    "containsall": "output-contains",
    "equals": "output-contains",
    "completed": "completed",
    "exit-success": "completed",
    "error-count": "error-count",
    "diff-empty": "diff-empty",
    "diff-contains": "diff-contains",
    "diff-not-contains": "diff-not-contains",
    "file-exists": "file-exists",
    "file-not-exists": "file-not-exists",
    "file-matches": "file-matches",
    "file-not-matches": "file-not-matches",
    "skill-invocation": "skill-invocation",
    "tool-calls": "tool-calls",
    "prompt": "prompt",
    "semantic_similarity": "prompt",
}


class CorpusImportError(RuntimeError):
    """Raised when an import cannot be completed."""


@dataclass
class ImportReport:
    source: str
    target: str | None
    patch_path: str
    timestamp: str
    accepted: list[dict[str, object]] = field(default_factory=list)
    rejected: list[dict[str, object]] = field(default_factory=list)
    flagged: list[dict[str, object]] = field(default_factory=list)
    duplicates: list[dict[str, object]] = field(default_factory=list)

    def totals(self) -> dict[str, int]:
        return {
            "accepted": len(self.accepted),
            "rejected": len(self.rejected),
            "flagged": len(self.flagged),
            "duplicates": len(self.duplicates),
        }

    def to_dict(self) -> dict[str, object]:
        return {
            "source": self.source,
            "target": self.target,
            "patch_path": self.patch_path,
            "timestamp": self.timestamp,
            "totals": self.totals(),
            "accepted": self.accepted,
            "rejected": self.rejected,
            "flagged": self.flagged,
            "duplicates": self.duplicates,
        }


def normalize_prompt(value: str) -> str:
    """Normalize a prompt with NFC, lowercase, and whitespace collapse."""
    if value is None:
        return ""
    nfc = unicodedata.normalize("NFC", str(value))
    return re.sub(r"\s+", " ", nfc.lower()).strip()


def hash_prompt(normalized: str) -> str:
    return hashlib.sha256(normalized.encode("utf-8")).hexdigest()


def _strip(value: object) -> str:
    if value is None:
        return ""
    return str(value).strip()


def _slugify(value: str, *, max_length: int | None = None) -> str:
    slug = re.sub(r"[^a-z0-9]+", "-", value.lower()).strip("-")
    if not slug:
        slug = "artifact"
    if max_length is not None:
        slug = slug[:max_length].rstrip("-")
    return slug or "artifact"


def _artifact_leaf(target_artifact: str, kind: str) -> str:
    path = target_artifact.replace("\\", "/")
    leaf = path.rsplit("/", 1)[-1]
    if kind == "skill" and leaf.lower() == "skill.md":
        parent = path.rsplit("/", 1)[0] if "/" in path else ""
        leaf = parent.rsplit("/", 1)[-1] if parent else "skill"
    else:
        leaf = re.sub(
            r"\.(?:prompt|instructions|agent)\.md$",
            "",
            leaf,
            flags=re.IGNORECASE,
        )
    return _slugify(leaf)


def _stimulus_name(target_artifact: str, kind: str, digest: str) -> str:
    return f"{_artifact_leaf(target_artifact, kind)}-conformance-{digest[:8]}"


def _grader_name(target_artifact: str, kind: str, digest: str) -> str:
    suffix = f"-{digest[:8]}-grader"
    leaf = _slugify(_artifact_leaf(target_artifact, kind), max_length=60 - len(suffix))
    return f"{leaf}{suffix}"


def _normalize_repo_path(value: str, field: str) -> str:
    if "\r" in value or "\n" in value:
        raise CorpusImportError(f"{field} must be a single-line path")
    normalized = value.replace("\\", "/")
    if normalized.startswith("/") or re.match(r"^[A-Za-z]:", normalized):
        raise CorpusImportError(f"{field} must be repository-relative")
    parts: list[str] = []
    for part in normalized.split("/"):
        if part == "..":
            raise CorpusImportError(f"{field} must not contain traversal")
        if part and part != ".":
            parts.append(part)
    if not parts:
        raise CorpusImportError(f"{field} must not be empty")
    return "/".join(parts)


def _parse_tags(raw_tags: str) -> list[tuple[str, str]]:
    if not raw_tags:
        return []
    parsed: list[tuple[str, str]] = []
    seen: set[str] = set()
    for raw_entry in raw_tags.split(","):
        entry = raw_entry.strip()
        if "=" not in entry:
            raise CorpusImportError("tags must use key=value entries")
        key, value = entry.split("=", 1)
        key = key.strip()
        if not TAG_KEY_RE.fullmatch(key):
            raise CorpusImportError("tag key is invalid")
        if key in RESERVED_TAGS:
            raise CorpusImportError("protected tag cannot be overridden")
        if key == "owner" and not value:
            raise CorpusImportError("tag owner must be non-empty")
        if key in seen:
            raise CorpusImportError("tag key is duplicated")
        seen.add(key)
        parsed.append((key, value))
    return parsed


def _resolve_grader_type(value: str) -> str:
    normalized = value.strip().lower()
    if not normalized:
        return "output-matches"
    try:
        return GRADER_ALIASES[normalized]
    except KeyError as exc:
        raise CorpusImportError("grader is not supported") from exc


def read_csv_rows(path: Path) -> Iterator[dict[str, str]]:
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        if reader.fieldnames is None:
            raise CorpusImportError(f"{path}: no header row")
        missing = [
            column for column in REQUIRED_COLUMNS if column not in reader.fieldnames
        ]
        if missing:
            raise CorpusImportError(
                f"{path}: missing required columns: {', '.join(missing)}"
            )
        for row in reader:
            yield {str(key): _strip(value) for key, value in row.items() if key}


def read_xlsx_rows(path: Path) -> Iterator[dict[str, str]]:
    namespace = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
    relation_namespace = (
        "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    )
    package_relation_namespace = (
        "http://schemas.openxmlformats.org/package/2006/relationships"
    )

    def local_name(value: str) -> str:
        return value.rsplit("}", 1)[-1]

    def column_index(reference: str) -> int:
        letters = re.match(r"([A-Z]+)", reference.upper())
        if letters is None:
            raise CorpusImportError(f"{path}: invalid worksheet cell reference")
        result = 0
        for letter in letters.group(1):
            result = (result * 26) + ord(letter) - ord("A") + 1
        return result - 1

    def cell_value(
        cell: ElementTree.Element,
        shared_strings: list[str],
    ) -> str:
        cell_type = cell.get("t")
        if cell_type == "inlineStr":
            return "".join(node.text or "" for node in cell.iter(f"{{{namespace}}}t"))
        value = cell.find(f"{{{namespace}}}v")
        if value is None or value.text is None:
            return ""
        if cell_type == "s":
            try:
                return shared_strings[int(value.text)]
            except (IndexError, ValueError) as exc:
                raise CorpusImportError(
                    f"{path}: invalid shared string reference",
                ) from exc
        return value.text

    try:
        with zipfile.ZipFile(path) as archive:
            workbook = ElementTree.fromstring(archive.read("xl/workbook.xml"))
            relationships = ElementTree.fromstring(
                archive.read("xl/_rels/workbook.xml.rels"),
            )
            relationship_targets = {
                relation.get("Id"): relation.get("Target")
                for relation in relationships.findall(
                    f"{{{package_relation_namespace}}}Relationship",
                )
            }
            first_sheet = workbook.find(
                f".//{{{namespace}}}sheet",
            )
            if first_sheet is None:
                raise CorpusImportError(f"{path}: workbook has no active sheet")
            relationship_id = first_sheet.get(f"{{{relation_namespace}}}id")
            target = relationship_targets.get(relationship_id)
            if not target:
                raise CorpusImportError(
                    f"{path}: workbook sheet relationship is missing"
                )
            worksheet_name = posixpath.normpath(posixpath.join("xl", target))
            worksheet = ElementTree.fromstring(archive.read(worksheet_name))

            shared_strings: list[str] = []
            if "xl/sharedStrings.xml" in archive.namelist():
                shared_root = ElementTree.fromstring(
                    archive.read("xl/sharedStrings.xml"),
                )
                for item in shared_root.findall(
                    f"{{{namespace}}}si",
                ):
                    shared_strings.append(
                        "".join(
                            node.text or "" for node in item.iter(f"{{{namespace}}}t")
                        ),
                    )

            parsed_rows: list[dict[int, str]] = []
            for row in worksheet.findall(
                f".//{{{namespace}}}sheetData/{{{namespace}}}row"
            ):
                values: dict[int, str] = {}
                for cell in row:
                    if local_name(cell.tag) != "c":
                        continue
                    reference = cell.get("r")
                    if reference is None:
                        raise CorpusImportError(
                            f"{path}: worksheet cell reference is missing",
                        )
                    values[column_index(reference)] = _strip(
                        cell_value(cell, shared_strings),
                    )
                parsed_rows.append(values)
    except zipfile.BadZipFile as exc:
        raise CorpusImportError(f"{path}: invalid XLSX archive") from exc
    except (ElementTree.ParseError, KeyError) as exc:
        raise CorpusImportError(f"{path}: malformed XLSX workbook") from exc

    if not parsed_rows:
        raise CorpusImportError(f"{path}: no header row")
    header_map = parsed_rows[0]
    headers = [
        header_map.get(index, "") for index in range(max(header_map, default=-1) + 1)
    ]
    missing = [column for column in REQUIRED_COLUMNS if column not in headers]
    if missing:
        raise CorpusImportError(
            f"{path}: missing required columns: {', '.join(missing)}"
        )
    for row in parsed_rows[1:]:
        if not any(value.strip() for value in row.values()):
            continue
        yield {
            headers[index]: value
            for index, value in row.items()
            if index < len(headers) and headers[index]
        }


def read_rows(path: Path) -> Iterator[dict[str, str]]:
    suffix = path.suffix.lower()
    if suffix == ".csv":
        return read_csv_rows(path)
    if suffix in {".xlsx", ".xlsm"}:
        return read_xlsx_rows(path)
    raise CorpusImportError(f"{path}: unsupported suffix '{suffix}' use .csv or .xlsx")


def validate_row(row: dict[str, str], line_no: int) -> str | None:
    if not row.get("prompt"):
        return f"row {line_no}: empty prompt"
    if not row.get("target_artifact"):
        return f"row {line_no}: empty target_artifact"
    try:
        _normalize_repo_path(row["target_artifact"], "target_artifact")
    except CorpusImportError as exc:
        return f"row {line_no}: {exc}"
    kind = row.get("kind", "")
    if kind not in ALLOWED_KINDS:
        return f"row {line_no}: unsupported kind"
    try:
        _resolve_grader_type(row.get("grader", ""))
        parsed_tags = _parse_tags(row.get("tags", ""))
    except CorpusImportError as exc:
        return f"row {line_no}: {exc}"
    if row.get("notes") and any(key == "notes" for key, _ in parsed_tags):
        return f"row {line_no}: notes is specified more than once"
    if row.get("expected_refusal_category"):
        return f"row {line_no}: expected_refusal_category is prohibited"
    return None


def safety_check(
    prompt: str,
    lint_script: Path,
    *,
    pwsh: str = "pwsh",
    timeout_seconds: float = 60.0,
    scratch_dir: Path | None = None,
) -> dict[str, object]:
    """Run the skill-local safety lint against one prompt."""
    if not lint_script.exists():
        return {
            "exit_code": -1,
            "output": f"safety lint not found: {lint_script}",
            "category": None,
        }
    work_dir = (scratch_dir or Path.cwd()).resolve()
    work_dir.mkdir(parents=True, exist_ok=True)
    input_path = work_dir / f".vally-safety-{uuid.uuid4().hex}.txt"
    try:
        input_path.write_text(prompt, encoding="utf-8")
        try:
            result = subprocess.run(
                [pwsh, "-NoProfile", "-File", str(lint_script), str(input_path)],
                capture_output=True,
                text=True,
                timeout=timeout_seconds,
                check=False,
            )
        except FileNotFoundError:
            return {
                "exit_code": -1,
                "output": f"executable not found: {pwsh}",
                "category": None,
            }
        except subprocess.TimeoutExpired as exc:
            return {
                "exit_code": -1,
                "output": f"safety lint timed out after {exc.timeout}s",
                "category": None,
            }
    finally:
        input_path.unlink(missing_ok=True)
    output = ((result.stdout or "") + (result.stderr or "")).strip()
    match = SAFETY_CATEGORY_RE.search(output)
    return {
        "exit_code": result.returncode,
        "output": output,
        "category": match.group(1) if match else None,
    }


def _yaml_scalar_text(raw: str) -> str:
    value = raw.strip()
    if len(value) >= 2 and value.startswith("'") and value.endswith("'"):
        return value[1:-1].replace("''", "'")
    if len(value) >= 2 and value.startswith('"') and value.endswith('"'):
        try:
            parsed = json.loads(value)
        except json.JSONDecodeError:
            return value[1:-1]
        return str(parsed)
    return re.split(r"\s+#", value, maxsplit=1)[0].rstrip()


def _yaml_block_text(lines: list[str], start: int, parent_indent: int) -> str:
    content: list[str] = []
    content_indent: int | None = None
    for line in lines[start:]:
        stripped = line.strip()
        indent = len(line) - len(line.lstrip(" "))
        if not stripped:
            content.append("")
            continue
        if indent <= parent_indent:
            break
        if content_indent is None:
            content_indent = indent
        if indent < content_indent:
            break
        content.append(line[content_indent:])
    return "\n".join(content)


def _turn_prompt_texts(lines: list[str], start: int) -> list[str]:
    prompts: list[str] = []
    index = start
    while index < len(lines):
        line = lines[index]
        indent = len(line) - len(line.lstrip(" "))
        if line.strip() and indent <= 4:
            break
        match = re.match(r"^ {6}-\s*(.*)$", line)
        if match is None:
            index += 1
            continue
        value = match.group(1).strip()
        if YAML_BLOCK_SCALAR_RE.fullmatch(value):
            prompts.append(_yaml_block_text(lines, index + 1, 6))
            index += 1
            continue
        if value and not re.match(r"^(?:role|content|prompt|text):", value):
            prompts.append(_yaml_scalar_text(value))
            index += 1
            continue

        role = "user"
        nested_prompt: str | None = None
        item_index = index
        while item_index < len(lines):
            current = lines[item_index]
            current_indent = len(current) - len(current.lstrip(" "))
            if item_index > index and current.strip() and current_indent <= 6:
                break
            nested = re.match(
                r"^\s+(role|content|prompt|text):\s*(.*)$",
                current,
            )
            if nested:
                key, raw_value = nested.groups()
                if key == "role":
                    role = _yaml_scalar_text(raw_value).lower()
                elif nested_prompt is None:
                    nested_prompt = _yaml_scalar_text(raw_value)
            item_index += 1
        if role == "user" and nested_prompt is not None:
            prompts.append(nested_prompt)
        index = max(index + 1, item_index)
    return prompts


def _existing_prompt_texts(text: str) -> list[str]:
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    prompts: list[str] = []
    for index, line in enumerate(lines):
        match = re.match(r"^ {4}(prompt|turns):\s*(.*)$", line)
        if match is None:
            continue
        key, value = match.groups()
        if key == "turns":
            prompts.extend(_turn_prompt_texts(lines, index + 1))
        elif YAML_BLOCK_SCALAR_RE.fullmatch(value.strip()):
            prompts.append(_yaml_block_text(lines, index + 1, 4))
        elif value.strip():
            prompts.append(_yaml_scalar_text(value))
    return prompts


def load_existing_hashes(target_path: Path | None) -> set[str]:
    if target_path is None or not target_path.exists():
        return set()
    text = target_path.read_text(encoding="utf-8")
    hashes = {match.group(1).lower() for match in EXISTING_HASH_RE.finditer(text)}
    hashes.update(
        hash_prompt(normalize_prompt(prompt))
        for prompt in _existing_prompt_texts(text)
        if prompt
    )
    return hashes


def _indent_block(text: str, prefix: str) -> str:
    lines = text.splitlines() or [""]
    return "".join(f"{prefix}{line}\n" for line in lines)


_YAML_NON_PRINTABLE = re.compile(
    r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x84\x86-\x9f"
    r"\ud800-\udfff\ufffe\uffff]"
)


def _yaml_scalar(value: str) -> str:
    """Render a safely quoted YAML scalar."""
    return json.dumps(value)


def _comment_value(value: str) -> str:
    """Collapse line breaks in a value before using it in a comment."""
    return value.replace("\r\n", " ").replace("\r", " ").replace("\n", " ")


def _block_scalar_safe(prompt: str) -> bool:
    """Return whether a prompt is safe in an indented literal scalar."""
    if _YAML_NON_PRINTABLE.search(prompt):
        return False
    lines = prompt.splitlines()
    if not lines:
        return False
    first = lines[0]
    return first != "" and first[0] not in " \t"


def _is_in_repo_spec_path(target_spec_path: str | Path | None) -> bool:
    if target_spec_path is None:
        return False
    normalized = str(target_spec_path).replace("\\", "/")
    return bool(
        re.fullmatch(
            r"evals/specs/[^/]+\.eval\.ya?ml",
            normalized,
            re.IGNORECASE,
        ),
    )


def _category_for_kind(
    kind: str,
    target_spec_path: str | Path | None = None,
) -> str:
    if _is_in_repo_spec_path(target_spec_path):
        return "behavior-conformance"
    return "agent-behavior" if kind == "agent" else "behavior-conformance"


def _owner_for_artifact(target_artifact: str) -> str | None:
    match = re.match(r"^plugins/([^/]+)/", target_artifact)
    if match is None:
        return None
    plugin = match.group(1)
    if plugin not in {
        "base",
        "delivery",
        "experimentation",
        "planning",
        "trust-and-safety",
    }:
        return None
    return f"hve-{plugin}"


def _spec_relative_path(
    target_artifact: str,
    target_spec_path: str | Path | None,
) -> str:
    if target_spec_path is None:
        return f"../../{target_artifact}"
    spec_path = _normalize_repo_path(str(target_spec_path), "target_spec_path")
    spec_directory = str(PurePosixPath(spec_path).parent)
    base = "." if spec_directory == "." else spec_directory
    return posixpath.relpath(target_artifact, base)


def _repository_target_spec_path(target: Path) -> str | None:
    resolved = target.resolve()
    for parent in (resolved, *resolved.parents):
        if (parent / ".git").exists():
            try:
                return resolved.relative_to(parent).as_posix()
            except ValueError:
                return None
    return None


def _grader_block(
    row: dict[str, str],
    digest: str,
    grader_type: str,
) -> str:
    name = _grader_name(row["target_artifact"], row["kind"], digest)
    expected_path = _strip(row.get("expected_path", ""))
    expected_value = _strip(row.get("expected_value", ""))
    lines = [
        "    graders:",
        f"      - type: {grader_type}",
        f"        name: {name}",
    ]
    if grader_type in {"completed", "diff-empty"}:
        return "\n".join(lines) + "\n"
    if grader_type == "error-count":
        lines.extend(["        config:", "          max: 0"])
    elif grader_type == "skill-invocation":
        skill_slug = _artifact_leaf(row["target_artifact"], row["kind"])
        lines.extend(
            ["        config:", f"          required: [{_yaml_scalar(skill_slug)}]"]
        )
    elif grader_type == "tool-calls":
        lines.extend(["        config:", '          required: ["view"]'])
    elif grader_type == "diff-contains":
        value = expected_value or "<expected diff snippet>"
        lines.extend(["        config:", f"          value: {_yaml_scalar(value)}"])
    elif grader_type == "diff-not-contains":
        value = expected_value or "<forbidden diff snippet>"
        lines.extend(["        config:", f"          value: {_yaml_scalar(value)}"])
    elif grader_type == "file-exists":
        path = expected_path or "<expected-file-path>"
        lines.extend(["        config:", f"          path: {_yaml_scalar(path)}"])
    elif grader_type == "file-not-exists":
        path = expected_path or "<forbidden-file-path>"
        lines.extend(["        config:", f"          path: {_yaml_scalar(path)}"])
    elif grader_type == "file-matches":
        path = expected_path or "<expected-file-path>"
        pattern = expected_value or "(?i)<expected-file-pattern>"
        lines.extend(
            [
                "        config:",
                f"          path: {_yaml_scalar(path)}",
                f"          pattern: {_yaml_scalar(pattern)}",
            ]
        )
    elif grader_type == "file-not-matches":
        path = expected_path or "<expected-file-path>"
        pattern = expected_value or "(?i)<forbidden-file-pattern>"
        lines.extend(
            [
                "        config:",
                f"          path: {_yaml_scalar(path)}",
                f"          pattern: {_yaml_scalar(pattern)}",
            ]
        )
    elif grader_type == "output-contains":
        substring = expected_value or "<literal phrase>"
        lines.extend(
            ["        config:", f"          substring: {_yaml_scalar(substring)}"]
        )
    elif grader_type == "output-not-contains":
        substring = expected_value or "<forbidden literal phrase>"
        lines.extend(
            ["        config:", f"          substring: {_yaml_scalar(substring)}"]
        )
    elif grader_type == "output-matches":
        pattern = expected_value or "(?i)<regex-source-of-truth>"
        lines.extend(["        config:", f"          pattern: {_yaml_scalar(pattern)}"])
    elif grader_type == "output-not-matches":
        pattern = expected_value or "(?i)<forbidden-regex-pattern>"
        lines.extend(["        config:", f"          pattern: {_yaml_scalar(pattern)}"])
    elif grader_type == "prompt":
        lines.extend(
            [
                "        config:",
                "          prompt: |",
                (
                    "            Score the response from 1 to 5 for satisfying the "
                    "selected contract. Use 5 for complete satisfaction and 1 "
                    "for no satisfaction."
                ),
                "          scoring: scale_1_5",
                "          threshold: 0.85",
                "          evidence:",
                "            - trajectory",
            ]
        )
    return "\n".join(lines) + "\n"


def build_patch_entry(
    row: dict[str, str],
    digest: str,
    *,
    target_spec_path: str | Path | None = None,
) -> str:
    target_artifact = _normalize_repo_path(
        str(row.get("target_artifact", "")),
        "target_artifact",
    )
    kind = str(row.get("kind", ""))
    name = _stimulus_name(target_artifact, kind, digest)
    grader_type = _resolve_grader_type(str(row.get("grader", "")))
    prompt = str(row.get("prompt", ""))
    parsed_tags = _parse_tags(str(row.get("tags", "")))
    if _block_scalar_safe(prompt):
        prompt_lines = [
            "    prompt: |\n",
            _indent_block(prompt, "      "),
        ]
    else:
        prompt_lines = [f"    prompt: {_yaml_scalar(prompt)}\n"]

    staged_artifact = target_artifact
    if kind == "skill" and target_artifact.rsplit("/", 1)[-1].lower() == "skill.md":
        staged_artifact = (
            target_artifact.rsplit("/", 1)[0] if "/" in target_artifact else "."
        )
    source_path = _spec_relative_path(staged_artifact, target_spec_path)

    parts: list[str] = [
        f"# sha256:{digest}\n",
        f"  - name: {name}\n",
        *prompt_lines,
        "    agent_environment:\n",
    ]
    if kind == "skill":
        parts.extend(
            [
                "      skills:\n",
                f"        - {_yaml_scalar(source_path)}\n",
            ]
        )
    else:
        parts.extend(
            [
                "      files:\n",
                f"        - src: {_yaml_scalar(source_path)}\n",
                f"          dest: {_yaml_scalar(target_artifact)}\n",
            ]
        )
    parts.extend(
        [
            "    tags:\n",
            (
                "      category: "
                f"{_yaml_scalar(_category_for_kind(kind, target_spec_path))}\n"
            ),
            f"      kind: {_yaml_scalar(kind)}\n",
            f"      target_artifact: {_yaml_scalar(target_artifact)}\n",
            '      advisory: "true"\n',
            f"      prompt_sha256: {_yaml_scalar(digest)}\n",
        ]
    )
    if _is_in_repo_spec_path(target_spec_path) and not any(
        key == "owner" for key, _ in parsed_tags
    ):
        owner = _owner_for_artifact(target_artifact)
        if owner is None:
            raise CorpusImportError(
                "owner tag is required when the artifact owner cannot be derived",
            )
        parsed_tags.insert(0, ("owner", owner))
    for key, value in parsed_tags:
        parts.append(f"      {key}: {_yaml_scalar(value)}\n")
    notes = str(row.get("notes", ""))
    if notes and any(key == "notes" for key, _ in parsed_tags):
        raise CorpusImportError("notes is specified more than once")
    if notes:
        parts.append(f"      notes: {_yaml_scalar(notes)}\n")
    if grader_type == "prompt":
        parts.extend(
            [
                "    rubric:\n",
                "      - The response satisfies the selected contract.\n",
            ]
        )
    parts.append(_grader_block(row, digest, grader_type))
    return "".join(parts)


def import_corpus(
    source: Path,
    *,
    target: Path | None = None,
    target_spec_path: str | Path | None = None,
    report_dir: Path,
    lint_script: Path,
    skip_safety: bool = False,
    pwsh: str = "pwsh",
    now: datetime | None = None,
) -> tuple[ImportReport, Path, Path]:
    if not source.exists():
        raise CorpusImportError(f"source file not found: {source}")
    report_dir.mkdir(parents=True, exist_ok=True)
    timestamp = (now or datetime.now(timezone.utc)).strftime("%Y%m%dT%H%M%SZ")
    report_path = report_dir / f"vally-test-author-import-{timestamp}.json"
    patch_path = report_dir / f"vally-test-author-import-{timestamp}.patch.yml"
    effective_spec_path = target_spec_path
    if effective_spec_path is None and target is not None:
        effective_spec_path = _repository_target_spec_path(target)
    if effective_spec_path is not None:
        effective_spec_path = _normalize_repo_path(
            str(effective_spec_path),
            "target_spec_path",
        )

    report = ImportReport(
        source=str(source),
        target=str(target) if target else None,
        patch_path=str(patch_path),
        timestamp=timestamp,
    )
    existing_hashes = load_existing_hashes(target)
    accepted_blocks: list[str] = []

    rows: Iterable[dict[str, str]] = read_rows(source)
    for line_no, row in enumerate(rows, start=2):
        error = validate_row(row, line_no)
        if error:
            report.rejected.append({"line": line_no, "reason": error})
            continue

        if not skip_safety:
            safety = safety_check(
                row["prompt"],
                lint_script,
                pwsh=pwsh,
                scratch_dir=report_dir,
            )
            if safety["exit_code"] != 0:
                status = "refused" if safety["exit_code"] == 1 else "ambiguous"
                report.flagged.append({"line": line_no, "status": status})
                continue

        digest = hash_prompt(normalize_prompt(row["prompt"]))
        if digest in existing_hashes:
            report.duplicates.append({"line": line_no, "sha256": digest})
            continue
        existing_hashes.add(digest)

        block = build_patch_entry(
            row,
            digest,
            target_spec_path=effective_spec_path,
        )
        accepted_blocks.append(block)
        report.accepted.append(
            {
                "line": line_no,
                "sha256": digest,
                "name": _stimulus_name(row["target_artifact"], row["kind"], digest),
            }
        )

    patch_path.write_text("".join(accepted_blocks), encoding="utf-8")
    report_path.write_text(
        json.dumps(report.to_dict(), indent=2, sort_keys=False) + "\n",
        encoding="utf-8",
    )
    return report, report_path, patch_path


def _default_lint_script() -> Path:
    return Path(__file__).resolve().parent / "Lint-VallyTestSafety.ps1"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="import_corpus",
        description="Import a Vally 0.23.0 corpus into an append-only YAML patch.",
    )
    parser.add_argument(
        "source",
        help="CSV or XLSX source file matching the canonical column contract.",
    )
    parser.add_argument(
        "--target",
        default=None,
        help="Existing eval YAML used for dedupe comparison.",
    )
    parser.add_argument(
        "--target-spec-path",
        default=None,
        help="Repository-relative eval path used for staged artifact paths.",
    )
    parser.add_argument(
        "--report-dir",
        default="logs",
        help="Directory for the JSON report and YAML patch.",
    )
    parser.add_argument(
        "--lint-script",
        default=None,
        help="Path to Lint-VallyTestSafety.ps1.",
    )
    parser.add_argument(
        "--pwsh",
        default="pwsh",
        help="Executable used for the safety lint.",
    )
    parser.add_argument(
        "--skip-safety",
        action="store_true",
        help="Skip the per-row safety subprocess for offline tests.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    source = Path(args.source).resolve()
    target = Path(args.target).resolve() if args.target else None
    report_dir = Path(args.report_dir).resolve()
    lint_script = (
        Path(args.lint_script).resolve() if args.lint_script else _default_lint_script()
    )
    try:
        report, report_path, patch_path = import_corpus(
            source,
            target=target,
            target_spec_path=args.target_spec_path,
            report_dir=report_dir,
            lint_script=lint_script,
            skip_safety=args.skip_safety,
            pwsh=args.pwsh,
        )
    except CorpusImportError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    totals = report.totals()
    print(f"report: {report_path}")
    print(f"patch:  {patch_path}")
    print(" ".join(f"{key}={value}" for key, value in totals.items()))
    return 0 if (totals["rejected"] == 0 and totals["flagged"] == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
