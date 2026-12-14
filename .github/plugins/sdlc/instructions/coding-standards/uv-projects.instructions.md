---
description: 'Manage Python dependencies and run Python tools exclusively through uv'
applyTo: '**/*.py, **/*.ipynb'
---

# uv Project Management

Manage Python environments, dependencies, and tool execution exclusively through `uv` rather than bare `pip` or global `python`.

## Rules

* **Dependencies:** Use `uv add <package>` (or `uv add --dev <package>` for dev tools) and `uv remove <package>` instead of `pip install`. Install only packages the project actually requires.
* **Execution:** Run scripts, linters, type checkers, and tests through `uv run` (for example `uv run pytest`, `uv run ruff check`, `uv run ruff format`) rather than invoking global interpreters directly.
* **Environment layout:** Use `.venv` at the project root and honor the project's declared Python version (`.python-version` or `requires-python` in `pyproject.toml`).
* **Project bootstrap and sync:** Initialize new projects with `uv init`, create or update lockfiles with `uv lock`, and synchronize environments with `uv sync`.
* **Legacy migration:** When a project has `requirements.txt` without `pyproject.toml`, migrate with `uv init`, `uv add -r requirements.txt`, `uv sync`, and `uv lock`.
