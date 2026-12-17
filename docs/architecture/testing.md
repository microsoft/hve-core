# Testing Architecture

HVE Core verifies code, documentation, plugin manifests, and skills through modular validation layers and narrow language-specific test runners before escalating to full suites.

## Modular Validation Layers

Start with the smallest runner that covers your change rather than running every suite by default:

| Layer                 | Primary Commands                                                                                                                            | Scope                                                                    |
|-----------------------|---------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------|
| Static & schema lint  | `npm run lint:md`, `npm run lint:tables`, `npm run lint:frontmatter`, `npm run lint:ps`, `npm run lint:py`, `npm run lint:ts`               | Markdown, tables, typed frontmatter/footers, PowerShell, Python, TS      |
| Plugin & skill checks | `npm run plugin:validate`, `npm run validate:skills`, `npm run lint:artifact-portability`, `npm run lint:asset-docs`                        | Manifest sync, hook schema, skill layout, portability, asset docs        |
| Node.js suites        | `npm run test:extensions`, `npm run test:code-review`, `npm run test:setup-local-dev`, `npm run test:slides`, `npm run test:a11y:contracts` | Canvas extensions, skills, local-plugin CLI, slide decks, a11y contracts |
| Python suites         | `npm run test:py`                                                                                                                           | pytest and Atheris polyglot fuzz harnesses across Python skills          |
| Eval contracts        | `npm --prefix evals run lint:eval-specs`, `npm --prefix evals run test:eval-contracts`                                                      | Offline Vally `0.23.0` spec lint and deterministic contract tests        |
| Docs site checks      | `npm run validate:docs`, `npm run docs:build`                                                                                               | Docusaurus a11y lint, label registry, typecheck, Jest tests, site build  |
| PowerShell Pester     | `npm run test:ps -- -TestPath <dir>`                                                                                                        | Targeted or full Pester 6.x unit and integration tests                   |

Always run PowerShell tests through `npm run test:ps` rather than raw `Invoke-Pester`, and inspect `logs/pester-summary.json` and `logs/pester-failures.json` afterward. See [Validation Commands and CI-Owned Lanes](../contributing/validation) for CI-owned lanes and package-root setup.

## PowerShell Pester Internals

HVE Core uses Pester 6.x for PowerShell testing with a mirror directory structure that maps production scripts to their corresponding test files. The test infrastructure supports isolated unit testing through mock utilities and enforces an 80% code coverage threshold.

### Directory Structure

Test files follow a mirror pattern where each script directory has a corresponding `tests/` subdirectory:

```text
scripts/
├── extension/
│   ├── Package-Extension.ps1
│   └── Prepare-Extension.ps1
├── lib/
│   └── Get-VerifiedDownload.ps1
├── linting/
│   └── *.ps1
├── plugins/
│   └── *.ps1
├── security/
│   └── *.ps1
└── tests/
    ├── extension/
    ├── lib/
    ├── linting/
    ├── plugins/
    ├── security/
    ├── Fixtures/
    ├── Mocks/
    │   └── GitMocks.psm1
    └── pester.config.ps1
```

Test files use the `.Tests.ps1` suffix convention, enabling automatic discovery by Pester.

### Pester Configuration

The configuration file at [scripts/tests/pester.config.ps1](https://github.com/microsoft/hve-core/blob/main/scripts/tests/pester.config.ps1) defines test execution behavior:

```powershell
# Key configuration settings
$configuration.Run.TestExtension = '.Tests.ps1'
$configuration.Filter.ExcludeTag = @('Integration', 'Slow')
$configuration.CodeCoverage.CoveragePercentTarget = 80
```

#### Coverage Configuration

Code coverage analyzes scripts in production directories while excluding test files:

| Setting           | Value               |
|-------------------|---------------------|
| Coverage target   | 80% minimum         |
| Output format     | JaCoCo XML          |
| Output path       | `logs/coverage.xml` |
| Excluded patterns | `*.Tests.ps1`       |

Coverage directories include `linting/`, `security/`, `lib/`, `extension/`, `plugins/`, and `tests/`, plus skill scripts under `.github/skills/` and `plugins/*/skills/` (resolved separately further down in the config).

When code coverage is enabled, the
[pester-tests.yml](https://github.com/microsoft/hve-core/blob/main/.github/workflows/pester-tests.yml)
workflow enforces the coverage target through its **Coverage Threshold Check**
step, reading `CoveragePercent` and `CoverageTarget` from
`logs/pester-summary.json` written by
[Invoke-PesterTests.ps1](https://github.com/microsoft/hve-core/blob/main/scripts/tests/Invoke-PesterTests.ps1).
The integration job uploads coverage under the same `pester` flag so Codecov
merges unit and integration coverage.

#### Test Output

| Output Type     | Format   | Path                        |
|-----------------|----------|-----------------------------|
| Summary         | JSON     | `logs/pester-summary.json`  |
| Failures        | JSON     | `logs/pester-failures.json` |
| Test results    | NUnitXml | `logs/pester-results.xml`   |
| Coverage report | JaCoCo   | `logs/coverage.xml`         |

## Test Utilities

### LintingHelpers Module

The [LintingHelpers.psm1](https://github.com/microsoft/hve-core/blob/main/scripts/linting/Modules/LintingHelpers.psm1) module provides shared functions for linting scripts and tests:

| Function                  | Purpose                                                         |
|---------------------------|-----------------------------------------------------------------|
| `Get-ChangedFilesFromGit` | Detects changed files using merge-base with fallback strategies |
| `Get-FilesRecursive`      | Finds files via `git ls-files` with `Get-ChildItem` fallback    |
| `Get-GitIgnorePatterns`   | Parses `.gitignore` into PowerShell wildcard patterns           |
| `Write-GitHubAnnotation`  | Writes GitHub Actions annotations for errors and warnings       |
| `Set-GitHubOutput`        | Sets GitHub Actions output variables                            |
| `Set-GitHubEnv`           | Sets GitHub Actions environment variables                       |

### GitMocks Module

The [GitMocks.psm1](https://github.com/microsoft/hve-core/blob/main/scripts/tests/Mocks/GitMocks.psm1) module provides reusable mock helpers for Git CLI and GitHub Actions testing.

#### Environment Management

| Function                           | Purpose                                                 |
|------------------------------------|---------------------------------------------------------|
| `Save-GitHubEnvironment`           | Saves current GitHub Actions environment variables      |
| `Restore-GitHubEnvironment`        | Restores saved environment state                        |
| `Initialize-MockGitHubEnvironment` | Creates mock GitHub Actions environment with temp files |
| `Clear-MockGitHubEnvironment`      | Removes GitHub Actions environment variables            |
| `Remove-MockGitHubFiles`           | Cleans up temp files from mock initialization           |

#### Git Mocks

| Function                      | Purpose                                           |
|-------------------------------|---------------------------------------------------|
| `Initialize-GitMocks`         | Sets up standard git command mocks for a module   |
| `Set-GitMockChangedFiles`     | Updates files returned by git diff mock           |
| `Set-GitMockMergeBaseFailure` | Simulates merge-base failure for fallback testing |

#### Test Data

| Function                  | Purpose                                           |
|---------------------------|---------------------------------------------------|
| `New-MockFileList`        | Generates mock file paths for testing             |
| `Get-MockGitDiffScenario` | Returns predefined scenarios for git diff testing |

### Environment Save/Restore Pattern

```powershell
BeforeAll {
    Import-Module "$PSScriptRoot/../Mocks/GitMocks.psm1" -Force
}

BeforeEach {
    Save-GitHubEnvironment
    $script:MockFiles = Initialize-MockGitHubEnvironment
}

AfterEach {
    Remove-MockGitHubFiles -MockFiles $script:MockFiles
    Restore-GitHubEnvironment
}
```

## Running Tests

### Targeted and Full npm Runners

| Command                              | Description                                                        |
|--------------------------------------|--------------------------------------------------------------------|
| `npm run test:ps -- -TestPath <dir>` | Run targeted PowerShell Pester tests                               |
| `npm run test:ps`                    | Run full PowerShell Pester test suite                              |
| `npm run test:py`                    | Run Python skill tests via pytest                                  |
| `npm run test:extensions`            | Run Node tests for Copilot extensions and canvases                 |
| `npm run test:code-review`           | Run Node tests for `code-review` skill and canvas                  |
| `npm run test:setup-local-dev`       | Run Node tests for `scripts/plugins/local-plugin.mjs`              |
| `npm run test:slides`                | Run Node tests for `presentation-media-production` slide utilities |
| `npm run test:a11y:contracts`        | Run Node contract tests for the `accessibility` runtime runner     |

### Test Utility Scripts

* `Invoke-PesterTests.ps1` orchestrates Pester runs with configuration loading, code coverage, CI formatting, and structured JSON output (`logs/pester-summary.json`, `logs/pester-failures.json`). `npm run test:ps` invokes this script.
* `Get-ChangedTestFiles.ps1` identifies Pester test files affected by recent changes.

See [scripts/tests/README.md](https://github.com/microsoft/hve-core/blob/main/scripts/tests/README.md) for parameters and usage details.

## Skills Testing

Skill scripts use a co-located test pattern inside `plugins/<pkg>/skills/<skill-name>/tests/` (or `.github/skills/<skill-name>/tests/` for repo-only skills):

```text
plugins/<pkg>/skills/<skill-name>/
├── scripts/
│   ├── convert.ps1
│   └── convert.sh
└── tests/
    └── convert.Tests.ps1
```

`scripts/tests/pester.config.ps1` scans `.github/skills` and `plugins/*/skills` from the repository root for coverage analysis. `Package-Extension.ps1` excludes co-located `tests/` directories from the VSIX extension package automatically.

<!-- markdownlint-disable MD036 -->
*🤖 Crafted with precision by ✨Copilot following brilliant human instruction,
then carefully refined by our team of discerning human reviewers.*
<!-- markdownlint-enable MD036 -->
