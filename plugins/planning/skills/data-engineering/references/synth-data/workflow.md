---
title: Synthetic Data Generation Workflow
description: User-gated Jupyter notebook synthetic dataset generation requiring passing SYNTHETIC_DATA_OPERATION_V1 preflight validation
---
<!-- cspell:ignore distinguishability tesseract pydatetime savefig scipy timedelta -->

# Synthetic Data Generation Workflow (`mode=synth-data`)

## Goal

Generate realistic, comprehensive synthetic data for `subject` in a Jupyter notebook only after an explicit user request and a passing `SYNTHETIC_DATA_OPERATION_V1` preflight validation. Use `example_data` when the user supplies an existing data source, schema, or file as a strict reference for structure and patterns.

## Inputs

* `subject`: Required. User description of the synthetic data subject.
* `example_data`: Optional. Existing data source, schema, or file used as a reference for structure and patterns.

## Required steps

### Step 0: Validate synthetic-data operation preflight

* Read `references/dataops/synthetic-data-operation-contract.md` first.
* Require an explicit user request and a `SYNTHETIC_DATA_OPERATION_V1` preflight record before creating a project, installing packages, creating a notebook, accessing a source, or generating data.
* Run `uv run --locked --project "<skill-root>/scripts/dataops" python "<skill-root>/scripts/dataops/scripts/synthetic_data_operation.py" validate --preflight <preflight.json>`. Continue only when the gate passes with a current approved applicable classification decision carrying `data-owner` authority.
* Treat protected-attribute generation and subgroup evaluation as inactive unless current qualified decision references explicitly mark them applicable. Protected-attribute generation requires privacy, Responsible AI or fairness, and domain-owner roles. Subgroup evaluation requires Responsible AI or fairness and domain-owner roles plus every activated subgroup reference.
* For `replace-local`, require one existing regular local file under a caller-approved root, a matching expected SHA-256 source digest, and current approved applicable `data-owner` replacement authority. Reject directories, links, remote stores, network shares, databases, APIs, and multi-target operations.
* If validation fails, stop before any write or source access. Report only stable categories, record identifiers, counts, and digests, plus the smallest qualified-owner action needed to resume. Never reproduce source values in chat or records.

### Step 1: Perform mandatory project setup

* After validated preflight, create the project folder `{parsed_subject}/` and notebook `{parsed_subject}/synth_{parsed_subject}.ipynb` with the host's notebook tool.
* Stop and confirm both are created before proceeding.

### Step 2: Validate data source

Skip when the user does not mention an existing data source, schema, or file.

* Locate and inspect the existing data in a separate inspection cell.
* If the source cannot be found, opened, or accessed, inform the user: `The specified data source '[name]' cannot be accessed. Please verify the file exists and is accessible. Cannot proceed with synthetic data generation.` Then stop.
* If found, use it as the strict reference for structure, schema, and patterns.

### Step 3: Select data operation mode

* Default to `new-output` and create one versioned export (`{project_folder}/synthetic_{parsed_subject}_data.csv`, or user-requested format) without modifying any existing source.
* Use `replace-local` only when Step 0 authorized it. Generate one candidate file beside the confirmed local target; notebook code must never write the original source directly.
* Produce a separate result record linked to the exact preflight revision recording observed source/output digests, actual field lineage, activated subgroup results, validation evidence, and proposed commit state.
* Recheck the target digest and obtain separate runtime overwrite confirmation immediately before commit. Route the final replacement through `uv run --locked --project "<skill-root>/scripts/dataops" python "<skill-root>/scripts/dataops/scripts/synthetic_data_operation.py" commit-local ...`, which creates a recoverable predecessor, validates synchronized staging, and performs one atomic replacement.
* On stale source, predecessor failure, staged-validation failure, denied confirmation, or interruption before replacement, stop and retain `unchanged-original` evidence. Do not create a variant target or retry silently.

### Step 4: Protect PII

* Never decide whether data or fields are sensitive. Use the qualified classification and protected-attribute applicability references from the validated preflight.
* Generate protected attributes only when the applicable qualified decision activates them. Use the approved generator reference and record field-level lineage without placing generated values in operation records or chat diagnostics.
* Use Faker or a similar generator only when permitted by the preflight and record generator and seed references.

### Step 5: Set up image processing (OCR only)

Skip when no image processing is requested.

* Verify Tesseract is installed before proceeding (`tesseract --version`). If unavailable, inform the user: `Tesseract OCR is required for image processing. Please install it first using: brew install tesseract (macOS) or appropriate package manager for your system.` and stop.

## Output & notebook requirements

* **Default export format:** CSV unless another format (JSON, Parquet, Excel) is requested; export once in the designated export cell.
* **Default data size:** At or below 10,000 rows/objects unless specified otherwise.
* **Seed reproducibility:** Generate a seed programmatically (e.g., `random.randint(1, 100000)` or `int(datetime.now().timestamp())`) rather than hardcoding constants like `42`.
* **Date/time handling:** Convert `pd.date_range` samples via `pd.Timestamp(day).date()` or `.to_pydatetime()` and cast numpy integers via `int(value)` before passing to `datetime.timedelta`.
* **Distinguishability & subgroup evidence:** Follow `distinguishability-and-comprehensiveness.md`. Label real-vs-synthetic AUC as global distinguishability evidence, never subgroup fairness evidence. Record each qualified activated subgroup explicitly as `passed`, `failed`, `insufficient`, or `not-measured`.
* **Inline visualizations:** End every visualization cell with `plt.show()`. Never call `plt.close()` before `plt.show()`.
* **Notebook structure:** Use `notebook-code-template.md` and `data-domain-patterns.md` covering: title, package install, imports, data structure narrative, candidate prep (if `replace-local`), generation function, parameter config, execution, single export, inline visualizations, summary statistics, validation checks, and distinguishability measurement.
* **Execution:** Create and execute cells continuously via notebook tools; stop after two failed attempts to fix a cell execution error.

## Stop rules

* Stop before any write, package installation, source access, notebook creation, or data generation when explicit user request or `SYNTHETIC_DATA_OPERATION_V1` preflight validation is missing or fails.
* Stop when an existing referenced data source cannot be accessed.
* Stop when an authorized `replace-local` operation loses source-digest freshness, predecessor creation, staged validation, runtime overwrite confirmation, or confinement.
* Stop when Tesseract is required and unavailable, or after two failed attempts to fix a notebook cell error.
