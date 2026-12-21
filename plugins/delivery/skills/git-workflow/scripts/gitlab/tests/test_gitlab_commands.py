# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
"""Command-level tests for gitlab.py."""

from __future__ import annotations

import json
from collections.abc import Callable

import gitlab
import pytest
from conftest import RequestRecorder, StdinFactory
from test_constants import (
    FIELDS_JOB,
    FIELDS_MR,
    FIELDS_PIPELINE,
    TEST_API_URL,
    TEST_PROJECT_ENCODED,
    USAGE_JOB_LOG,
    USAGE_MR_COMMENT,
    USAGE_MR_CREATE,
    USAGE_MR_GET,
    USAGE_MR_NOTES,
    USAGE_MR_UPDATE,
    USAGE_PIPELINE_GET,
    USAGE_PIPELINE_JOBS,
    USAGE_PIPELINE_RUN,
)

CommandFn = Callable[[list[str]], None]

MR_LIST_DEFAULT_URL = (
    f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests?state=all&"
    "per_page=20&order_by=created_at&sort=desc"
)
MR_GET_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests/42"
MR_CREATE_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests"
MR_UPDATE_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests/9"
MR_COMMENT_URL = (
    f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests/5/notes"
)
MR_NOTES_URL = (
    f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/merge_requests/5/notes?"
    "per_page=100&sort=asc"
)
PIPELINE_GET_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/pipelines/10"
PIPELINE_RUN_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/pipelines"
PIPELINE_JOBS_URL = f"{TEST_API_URL}/projects/{TEST_PROJECT_ENCODED}/pipelines/10/jobs"
PIPELINE_JOBS_PAGE_URL = PIPELINE_JOBS_URL + "?per_page=100&page={page}"

MR_LIST_RESPONSE = [{"iid": 1, "title": "MR"}]
MR_GET_RESPONSE = {"iid": 42, "title": "MR"}
PIPELINE_RESPONSE = {"id": 10, "status": "success"}
PIPELINE_JOBS_RESPONSE = [{"id": 1, "name": "build"}]
FILTERED_NOTES = [
    {"body": "human", "system": False},
    {"body": "default-human"},
]


def _configure_command_test(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
    response: object | None = None,
) -> RequestRecorder:
    gitlab.api_url = TEST_API_URL
    request_recorder.response = response
    monkeypatch.setattr(gitlab, "project", lambda: TEST_PROJECT_ENCODED)
    monkeypatch.setattr(gitlab, "request", request_recorder)
    return request_recorder


def _capture_print_fields(monkeypatch: pytest.MonkeyPatch) -> list[object]:
    printed: list[object] = []
    monkeypatch.setattr(gitlab, "print_fields", printed.append)
    return printed


def _assert_usage_error(
    command: CommandFn,
    args: list[str],
    expected_message: str,
) -> None:
    with pytest.raises(gitlab.GitLabError) as exc_info:
        command(args)

    assert exc_info.value.exit_code == gitlab.EXIT_USAGE
    assert expected_message in str(exc_info.value)


@pytest.mark.parametrize(
    ("command", "args", "expected_message"),
    [
        (gitlab.cmd_mr_get, [], USAGE_MR_GET),
        (gitlab.cmd_mr_update, [], "usage: gitlab mr-update <mr-iid> <json>"),
        (gitlab.cmd_mr_comment, [], "usage: gitlab mr-comment <mr-iid> <body>"),
        (gitlab.cmd_mr_notes, [], USAGE_MR_NOTES),
        (gitlab.cmd_pipeline_get, [], USAGE_PIPELINE_GET),
        (gitlab.cmd_pipeline_run, [], USAGE_PIPELINE_RUN),
        (gitlab.cmd_pipeline_jobs, [], USAGE_PIPELINE_JOBS),
    ],
)
def test_commands_require_minimum_arguments(
    command: CommandFn,
    args: list[str],
    expected_message: str,
) -> None:
    _assert_usage_error(command, args, expected_message)


@pytest.mark.parametrize(
    ("command", "args", "expected_url"),
    [
        (gitlab.cmd_mr_get, ["42"], MR_GET_URL),
        (gitlab.cmd_pipeline_get, ["10"], PIPELINE_GET_URL),
    ],
)
def test_get_commands_build_expected_urls(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
    command: CommandFn,
    args: list[str],
    expected_url: str,
) -> None:
    recorder = _configure_command_test(monkeypatch, request_recorder, response={})

    command(args)

    assert recorder.calls[0].method == "GET"
    assert recorder.calls[0].url == expected_url
    assert recorder.calls[0].quiet is False


def _paged_jobs_request(
    monkeypatch: pytest.MonkeyPatch,
    pages: list[object],
) -> list[tuple[str, bool]]:
    """Serve one canned response per pipeline-jobs page request."""
    gitlab.api_url = TEST_API_URL
    monkeypatch.setattr(gitlab, "project", lambda: TEST_PROJECT_ENCODED)
    calls: list[tuple[str, bool]] = []

    def fake_request(
        method: str,
        url: str,
        data: object | None = None,
        quiet: bool = False,
    ) -> object | None:
        calls.append((url, quiet))
        index = len(calls) - 1
        return pages[index] if index < len(pages) else []

    monkeypatch.setattr(gitlab, "request", fake_request)
    return calls


def _jobs(start: int, stop: int) -> list[dict[str, object]]:
    return [{"id": job_id, "name": f"job-{job_id}"} for job_id in range(start, stop)]


def test_pipeline_jobs_requests_first_page_with_explicit_page_size(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    calls = _paged_jobs_request(monkeypatch, [PIPELINE_JOBS_RESPONSE])

    gitlab.cmd_pipeline_jobs(["10"])

    assert calls == [(PIPELINE_JOBS_PAGE_URL.format(page=1), True)]
    assert json.loads(capsys.readouterr().out) == PIPELINE_JOBS_RESPONSE


def test_pipeline_jobs_follows_pages_until_a_short_page(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    first_page = _jobs(0, 100)
    second_page = _jobs(100, 125)
    calls = _paged_jobs_request(monkeypatch, [first_page, second_page])

    gitlab.cmd_pipeline_jobs(["10"])

    assert [url for url, _ in calls] == [
        PIPELINE_JOBS_PAGE_URL.format(page=1),
        PIPELINE_JOBS_PAGE_URL.format(page=2),
    ]
    captured = capsys.readouterr()
    assert json.loads(captured.out) == first_page + second_page
    assert captured.err == ""


def test_pipeline_jobs_prints_selected_fields_across_pages(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    gitlab.selected_fields = FIELDS_JOB
    first_page = _jobs(0, 100)
    second_page = _jobs(100, 101)
    _paged_jobs_request(monkeypatch, [first_page, second_page])
    printed = _capture_print_fields(monkeypatch)

    gitlab.cmd_pipeline_jobs(["10"])

    assert printed == [first_page + second_page]


def test_pipeline_jobs_warns_when_the_page_cap_is_reached(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    pages: list[object] = [
        _jobs(page * 100, (page + 1) * 100) for page in range(gitlab.MAX_JOB_PAGES)
    ]
    calls = _paged_jobs_request(monkeypatch, pages)

    gitlab.cmd_pipeline_jobs(["10"])

    assert len(calls) == gitlab.MAX_JOB_PAGES
    captured = capsys.readouterr()
    assert len(json.loads(captured.out)) == gitlab.MAX_JOB_PAGES * 100
    assert "pipeline-jobs output truncated" in captured.err


def test_pipeline_jobs_keeps_collected_jobs_when_a_later_page_is_not_a_list(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    first_page = _jobs(0, 100)
    calls = _paged_jobs_request(monkeypatch, [first_page, None])

    gitlab.cmd_pipeline_jobs(["10"])

    assert len(calls) == 2
    captured = capsys.readouterr()
    assert json.loads(captured.out) == first_page
    assert captured.err == ""


def test_pipeline_jobs_passes_through_non_list_response(
    monkeypatch: pytest.MonkeyPatch,
    capsys: pytest.CaptureFixture[str],
) -> None:
    calls = _paged_jobs_request(monkeypatch, [{"message": "unexpected"}])

    gitlab.cmd_pipeline_jobs(["10"])

    assert len(calls) == 1
    assert json.loads(capsys.readouterr().out) == {"message": "unexpected"}


def test_mr_list_uses_default_state_and_page_size(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
) -> None:
    recorder = _configure_command_test(monkeypatch, request_recorder, response=[])

    gitlab.cmd_mr_list([])

    assert recorder.calls[0].method == "GET"
    assert recorder.calls[0].url == MR_LIST_DEFAULT_URL
    assert recorder.calls[0].quiet is False


@pytest.mark.parametrize(
    ("command", "args", "selected_fields", "response", "expected_printed"),
    [
        (
            gitlab.cmd_mr_list,
            ["opened", "5"],
            FIELDS_MR,
            MR_LIST_RESPONSE,
            MR_LIST_RESPONSE,
        ),
        (gitlab.cmd_mr_get, ["42"], FIELDS_MR, MR_GET_RESPONSE, MR_GET_RESPONSE),
        (
            gitlab.cmd_pipeline_get,
            ["10"],
            FIELDS_PIPELINE,
            PIPELINE_RESPONSE,
            PIPELINE_RESPONSE,
        ),
        (
            gitlab.cmd_pipeline_jobs,
            ["10"],
            FIELDS_JOB,
            PIPELINE_JOBS_RESPONSE,
            PIPELINE_JOBS_RESPONSE,
        ),
    ],
)
def test_read_commands_print_selected_fields(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
    command: CommandFn,
    args: list[str],
    selected_fields: list[str],
    response: object,
    expected_printed: object,
) -> None:
    gitlab.selected_fields = selected_fields
    recorder = _configure_command_test(monkeypatch, request_recorder, response=response)
    printed = _capture_print_fields(monkeypatch)

    command(args)

    assert recorder.calls[0].quiet is True
    assert printed == [expected_printed]


@pytest.mark.parametrize(
    ("command", "args", "expected_url", "expected_data"),
    [
        (
            gitlab.cmd_mr_create,
            ['{"title": "New MR"}'],
            MR_CREATE_URL,
            {"title": "New MR"},
        ),
        (
            gitlab.cmd_mr_update,
            ["9", '{"title": "Updated"}'],
            MR_UPDATE_URL,
            {"title": "Updated"},
        ),
        (
            gitlab.cmd_mr_comment,
            ["5", "Looks good"],
            MR_COMMENT_URL,
            {"body": "Looks good"},
        ),
        (gitlab.cmd_pipeline_run, ["main"], PIPELINE_RUN_URL, {"ref": "main"}),
    ],
)
def test_write_commands_forward_inline_payloads(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
    command: CommandFn,
    args: list[str],
    expected_url: str,
    expected_data: object,
) -> None:
    recorder = _configure_command_test(monkeypatch, request_recorder)

    command(args)

    assert recorder.calls[0].url == expected_url
    assert recorder.calls[0].data == expected_data


@pytest.mark.parametrize(
    ("command", "args", "stdin_text", "expected_url", "expected_data"),
    [
        (
            gitlab.cmd_mr_create,
            [],
            '{"title": "stdin MR"}',
            MR_CREATE_URL,
            {"title": "stdin MR"},
        ),
        (
            gitlab.cmd_mr_update,
            ["9"],
            '{"description": "from stdin"}',
            MR_UPDATE_URL,
            {"description": "from stdin"},
        ),
        (
            gitlab.cmd_mr_comment,
            ["5"],
            "Ready for review",
            MR_COMMENT_URL,
            {"body": "Ready for review"},
        ),
    ],
)
def test_write_commands_read_payloads_from_stdin(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
    stdin_factory: StdinFactory,
    command: CommandFn,
    args: list[str],
    stdin_text: str,
    expected_url: str,
    expected_data: object,
) -> None:
    recorder = _configure_command_test(monkeypatch, request_recorder)
    stdin_factory(stdin_text)

    command(args)

    assert recorder.calls[0].url == expected_url
    assert recorder.calls[0].data == expected_data


@pytest.mark.parametrize(
    ("command", "args", "usage_message"),
    [
        (gitlab.cmd_mr_create, [], USAGE_MR_CREATE),
        (gitlab.cmd_mr_update, ["9"], USAGE_MR_UPDATE),
        (gitlab.cmd_mr_comment, ["5"], USAGE_MR_COMMENT),
    ],
)
def test_write_commands_require_stdin_or_inline_content(
    stdin_factory: StdinFactory,
    command: CommandFn,
    args: list[str],
    usage_message: str,
) -> None:
    stdin_factory("")

    _assert_usage_error(command, args, usage_message)


def test_mr_notes_uses_default_max_results(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
) -> None:
    recorder = _configure_command_test(monkeypatch, request_recorder, response=[])

    gitlab.cmd_mr_notes(["5"])

    assert recorder.calls[0].url == MR_NOTES_URL


def test_mr_notes_filters_system_notes_before_printing(
    monkeypatch: pytest.MonkeyPatch,
    request_recorder: RequestRecorder,
) -> None:
    gitlab.selected_fields = ["body"]
    recorder = _configure_command_test(
        monkeypatch,
        request_recorder,
        response=[
            {"body": "human", "system": False},
            {"body": "system", "system": True},
            {"body": "default-human"},
        ],
    )
    printed = _capture_print_fields(monkeypatch)

    gitlab.cmd_mr_notes(["5", "2"])

    assert recorder.calls[0].quiet is True
    assert printed == [FILTERED_NOTES]


class TestCmdJobLog:
    """Tests for cmd_job_log."""

    def test_redacts_and_truncates_job_log_output(
        self,
        configured_gitlab,
        response_factory,
        capsys: pytest.CaptureFixture[str],
        mocker,
    ) -> None:
        payload = "token abc123\n" + ("x" * (gitlab.MAX_LOG_BYTES + 64))
        mocker.patch("gitlab._OPENER.open", return_value=response_factory(payload))

        gitlab.cmd_job_log(["99"])

        output = capsys.readouterr().out
        assert "token=[REDACTED]" in output
        assert "abc123" not in output
        assert "... [truncated]" in output

    def test_requires_job_id(self) -> None:
        with pytest.raises(gitlab.GitLabError) as exc_info:
            gitlab.cmd_job_log([])

        assert exc_info.value.exit_code == gitlab.EXIT_USAGE
        assert USAGE_JOB_LOG in str(exc_info.value)
