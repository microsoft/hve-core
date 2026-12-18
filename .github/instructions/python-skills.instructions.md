---
description: 'Python skill configuration requirements for pyproject.toml, ruff, pytest, fuzz harnesses, and uv.lock'
applyTo: '**/skills/**/pyproject.toml, **/skills/**/*.py'
---

# Python Skill Configuration

Python skills include a `pyproject.toml` validated by `npm run validate:skills` (`Test-PythonSkillConfig`) and linted by `npm run lint:py`.

## Required and Recommended Sections

* `[tool.ruff]` - Required. Enables `npm run lint:py` compatibility across all Python skills.
* `[tool.ruff.lint]` - Recommended. Configures rule selection (for example `select = ["E", "F", "I", "W"]`; `"I"` is required when a `tests/` directory exists).
* `[tool.pytest.ini_options]` - Required when the skill contains a `tests/` directory.
* `tests/fuzz_harness.py` - Optional. When present for OSSF Scorecard fuzzing, pair it with a `fuzz` dependency group (`atheris>=3.0`, kept separate from `dev`) and `python_files = ["test_*.py", "fuzz_harness.py"]`.
* `ruff` in dev dependencies - Recommended. Ensures the linter is available in the skill's virtual environment.
* `uv.lock` - Required at the skill root when Python dependencies exist so Dependabot can resolve and patch vulnerable dependencies (enforced by `npm run validate:skills` under `-WarningsAsErrors`).

## Validation

Run targeted checks after changing Python skill configuration or code:

* `npm run validate:skills`
* `npm run lint:py`
* `npm run test:py`

This root-level instruction is repository-specific. Do not add it to marketplace package membership or generated plugin and extension outputs.
