---
description: 'Pester 6.x PowerShell testing conventions, SUT import patterns, mocking, and isolation'
applyTo: '**/*.Tests.ps1'
---

# Pester Testing Instructions

Pester 6.x is the testing framework for all PowerShell code. Always invoke tests through the repository runner (`npm run test:ps`, or `npm run test:ps -- -TestPath <dir>`) and inspect structured JSON outputs under `logs/`.

## Naming, Location, and Header

* Name test files `<ProductionFile>.Tests.ps1`.
* Mirror production directories under `scripts/tests/{category}/`, or co-locate under `<package>/tests/` for self-contained skills/plugins.
* Place `#Requires -Modules Pester` BEFORE the copyright header:

```powershell
#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
```

## SUT Import and Setup

Import the system under test in file-level `BeforeAll`:

* `.ps1` scripts: `. (Join-Path $PSScriptRoot '../../path/Script.ps1')`
* `.psm1` modules: `Import-Module (Join-Path $PSScriptRoot '../../path/Module.psm1') -Force`
* Class modules: `using module ..\..\path\Classes.psm1` at top of file outside any block (parse-time resolution).

Clean up imported modules in `AfterAll` (`Remove-Module ... -Force -ErrorAction SilentlyContinue`) to prevent cross-file state leakage.

## Structure and Data-Driven Tests

* Tag `Describe` blocks with `-Tag 'Unit'` (`Integration` and `Slow` are excluded by default).
* Group scenarios with `Context` and test one behavior per `It`.
* Use `-ForEach @( @{ ... } )` on `It` for parameterized cases, and `$script:` scope to share `BeforeAll` setup across `It` blocks.

## Pester 6 Mocking Invariants

* Suppress console output with `Mock Write-Host {}`.
* Inject module-scoped mocks with `-ModuleName <Module>`.
* **Pester 6 filtered-mock rule:** A call throws when no `-ParameterFilter` matches and no unfiltered default mock exists. Always provide a default mock when unmatched calls can occur.
* To delegate unmatched calls to the real cmdlet without infinite recursion, capture the command BEFORE mocking:

```powershell
$realTestPath = Get-Command -Name Test-Path -CommandType Cmdlet
Mock Test-Path { & $realTestPath @PesterBoundParameters }
Mock Test-Path { $false } -ParameterFilter { $Path -like '*.missing' }
```

* Verify invocations with `Should -Invoke <Cmdlet> -ModuleName <Module> -Times 1 -Exactly`.

## Isolation and Environment Cleanup

* Prefer `$TestDrive` (auto-cleaned per `Describe`); fall back to `New-TemporaryFile` inside `try` / `finally`.
* Tests mutating CI environment variables must save and restore state using `GitMocks.psm1` (`Save-CIEnvironment` / `Restore-CIEnvironment` in `BeforeEach` / `AfterEach`).
