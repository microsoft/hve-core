---
title: PR Reference Schema and Script Reference
description: PR reference XML schema, script flags, usage scenarios, output path variations, and troubleshooting
author: Microsoft
ms.date: 2026-12-13
ms.topic: reference
keywords:
  - pr-reference
  - xml
  - git
estimated_reading_time: 5
---

## Prerequisites

The repository must have at least one commit diverging from the base branch. Both Bash (macOS/Linux) and PowerShell 7+ (`pwsh`, cross-platform) implementations live under `scripts/pr-reference/`.

## Quick Start

```bash
scripts/pr-reference/generate.sh
scripts/pr-reference/generate.sh --base-branch auto --merge-base --exclude-ext yml,json
```

```powershell
scripts/pr-reference/generate.ps1
scripts/pr-reference/generate.ps1 -BaseBranch auto -MergeBase -ExcludeExt yml,json
```

Default output path: `.copilot-tracking/pr/pr-reference.xml`. After generation, include a file link to the absolute path of the XML output in the response.

## Generator Parameters

| Parameter          | Flag (bash)      | Flag (PowerShell)      | Default                                    | Description                                                                                                |
|--------------------|------------------|------------------------|--------------------------------------------|------------------------------------------------------------------------------------------------------------|
| Base branch        | `--base-branch`  | `-BaseBranch`          | `origin/main` (bash) / `main` (PowerShell) | Target branch for comparison. Use `auto` to detect remote default (`refs/remotes/origin/HEAD`).            |
| Merge base         | `--merge-base`   | `-MergeBase`           | false                                      | Use `git merge-base` for three-way comparison                                                              |
| Exclude markdown   | `--no-md-diff`   | `-ExcludeMarkdownDiff` | false                                      | Exclude markdown files (`*.md`) from the diff                                                              |
| Exclude extensions | `--exclude-ext`  | `-ExcludeExt`          | (none)                                     | Comma-separated extensions to exclude (e.g., `yml,yaml,json,png`); leading dot stripped automatically      |
| Exclude paths      | `--exclude-path` | `-ExcludePath`         | (none)                                     | Comma-separated path prefixes to exclude (e.g., `docs/,generated/`); trailing slash stripped automatically |
| Output path        | `--output`       | `-OutputPath`          | `.copilot-tracking/pr/pr-reference.xml`    | Custom output file path                                                                                    |

The PowerShell script automatically resolves `origin/<branch>` when a bare branch name is provided.

## Utility Scripts

### List Changed Files (`scripts/pr-reference/list-changed-files.{sh,ps1}`)

```bash
scripts/pr-reference/list-changed-files.sh
scripts/pr-reference/list-changed-files.sh --type added,modified,renamed --format markdown
```

```powershell
scripts/pr-reference/list-changed-files.ps1 -Type Added,Modified,Renamed -Format Json
```

| Parameter     | Flag (bash)      | Flag (PowerShell) | Default                                 | Description                                                                        |
|---------------|------------------|-------------------|-----------------------------------------|------------------------------------------------------------------------------------|
| Input path    | `--input, -i`    | `-InputPath`      | `.copilot-tracking/pr/pr-reference.xml` | Path to the PR reference XML                                                       |
| Change type   | `--type, -t`     | `-Type`           | `all`                                   | Filter: `all`, `added`, `deleted`, `modified`, `renamed` (comma-separated)         |
| Exclude type  | `--exclude-type` | `-ExcludeType`    | (none)                                  | Change types to exclude; mutually exclusive with `--type` unless `--type` is `all` |
| Output format | `--format, -f`   | `-Format`         | `plain`                                 | Output: `plain`, `json`, or `markdown`                                             |

### Read Diff Content (`scripts/pr-reference/read-diff.{sh,ps1}`)

```bash
scripts/pr-reference/read-diff.sh --info
scripts/pr-reference/read-diff.sh --chunk 1
scripts/pr-reference/read-diff.sh --file src/main.ts
scripts/pr-reference/read-diff.sh --summary
```

```powershell
scripts/pr-reference/read-diff.ps1 -Info
scripts/pr-reference/read-diff.ps1 -Chunk 1
scripts/pr-reference/read-diff.ps1 -File "src/main.ts"
```

| Parameter    | Flag (bash)        | Flag (PowerShell) | Default                                 | Description                              |
|--------------|--------------------|-------------------|-----------------------------------------|------------------------------------------|
| Input path   | `--input, -i`      | `-InputPath`      | `.copilot-tracking/pr/pr-reference.xml` | Path to the PR reference XML             |
| Chunk number | `--chunk, -c`      | `-Chunk`          | -                                       | 1-based chunk number to read             |
| Chunk size   | `--chunk-size, -s` | `-ChunkSize`      | 500                                     | Lines per chunk                          |
| Line range   | `--lines, -l`      | `-Lines`          | -                                       | Range format: `START,END` or `START-END` |
| File path    | `--file, -f`       | `-File`           | -                                       | Extract diff for specific file           |
| Summary      | `--summary`        | `-Summary`        | -                                       | Show file list with change stats         |
| Info         | `--info`           | `-Info`           | -                                       | Show chunk breakdown without content     |

## XML Output Format

The generator produces an XML document with four top-level elements inside `<commit_history>`:

```xml
<commit_history>
  <current_branch>
    feature/add-authentication
  </current_branch>

  <base_branch>
    origin/main
  </base_branch>

  <commits>
    <commit hash="f3a21c7" date="2026-02-15">
      <message>
        <subject><![CDATA[feat: add JWT token validation]]></subject>
        <body><![CDATA[Implements token validation middleware with
expiration checks and signature verification.]]></body>
      </message>
    </commit>
  </commits>

  <full_diff>
diff --git a/src/middleware/auth.ts b/src/middleware/auth.ts
new file mode 100644
index 0000000..a1b2c3d
--- /dev/null
+++ b/src/middleware/auth.ts
@@ -0,0 +1,5 @@
+export function validateToken(token: string): boolean {
+  return true;
+}
  </full_diff>
</commit_history>
```

### Element Reference

| Element            | Description                                                        |
|--------------------|--------------------------------------------------------------------|
| `<current_branch>` | Active git branch name or `detached@<sha>` in CI environments      |
| `<base_branch>`    | Comparison branch provided via `--base-branch` / `-BaseBranch`     |
| `<commits>`        | Ordered commit entries with `hash`, `date`, CDATA `subject`/`body` |
| `<full_diff>`      | Unified diff output from `git diff`                                |

## Output Path Variations

| Workflow              | Output Filename       | Output Path                                                            |
|-----------------------|-----------------------|------------------------------------------------------------------------|
| Default PR generation | `pr-reference.xml`    | `.copilot-tracking/pr/pr-reference.xml`                                |
| PR review             | `pr-reference.xml`    | `.copilot-tracking/pr/review/{{branch}}/pr-reference.xml`              |
| New PR creation       | `pr-reference.xml`    | `.copilot-tracking/pr/new/{{branch}}/pr-reference.xml`                 |
| Work item discovery   | `git-branch-diff.xml` | `.copilot-tracking/workitems/discovery/{{folder}}/git-branch-diff.xml` |

## Troubleshooting

| Symptom                         | Cause                                 | Resolution                                                                |
|---------------------------------|---------------------------------------|---------------------------------------------------------------------------|
| "No commits found" or empty XML | No diverging commits from base branch | Verify the branch has commits ahead of the base with `git log base..HEAD` |
| "Branch not found" error        | Base branch ref missing locally       | Run `git fetch origin` to update remote tracking refs                     |
| "git: command not found"        | `git` is not on `PATH`                | Install `git` or verify `PATH` includes the `git` binary directory        |
