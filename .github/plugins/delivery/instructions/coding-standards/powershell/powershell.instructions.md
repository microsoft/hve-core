---
description: 'PowerShell 7.4+ scripting, module, copyright header, CI helper, and PSScriptAnalyzer conventions'
applyTo: '**/*.ps1, **/*.psm1, **/*.psd1'
---

# PowerShell Script Instructions

Conventions for `.ps1` scripts, `.psm1` modules, and `.psd1` data files targeting PowerShell 7.4+.

## Copyright Headers and Preamble

Every PowerShell file requires two copyright lines:

```powershell
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
```

* **Scripts (`.ps1`):** `#!/usr/bin/env pwsh` → copyright header → `#Requires -Version 7.4` → block comment-based help (`.SYNOPSIS`, `.DESCRIPTION`, `.PARAMETER`, `.EXAMPLE`, `.NOTES`).
* **Modules (`.psm1`):** copyright header → purpose comment → `#Requires -Version 7.4` (no shebang).
* **Tests (`.Tests.ps1`):** `#Requires -Modules Pester` → copyright header.
* **Data files (`.psd1`):** copyright header first (no shebang).

## Script and Module Structure

Production `.ps1` scripts follow this exact order after help:

1. `[CmdletBinding()]` with typed `param()` block and parameter validation attributes (`[ValidateNotNullOrEmpty()]`, `[ValidateSet()]`, `[ValidateScript()]`).
2. `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`.
3. Module imports using `Import-Module (Join-Path $PSScriptRoot '...') -Force`.
4. `#region Functions` / `#endregion Functions` with approved Verb-Noun `PascalCase` names, comment-based help, `[CmdletBinding()]`, and `[OutputType()]`.
5. `#region Main Execution` wrapped in the dot-source testability guard:

```powershell
if ($MyInvocation.InvocationName -ne '.') {
    try {
        $result = Invoke-CoreFunction -RepoRoot $RepoRoot
        $result | ConvertTo-Json -Depth 10 | Set-Content -Path $OutputPath -Encoding UTF8
        exit 0
    }
    catch {
        Write-Error -ErrorAction Continue "Script failed: $($_.Exception.Message)"
        exit 1
    }
}
```

For `.psm1` modules, explicitly end with `Export-ModuleMember -Function @(...)`. For class-only modules, use `Export-ModuleMember -Function @()` and import via `using module './Classes.psm1'`.

## Error Handling, Output, and CI Integration

* Check `$LASTEXITCODE` after external executables (`git`, `npm`, `pwsh`); `throw` on validation failures inside functions; reserve `-ErrorAction SilentlyContinue` for optional probes.
* `Write-Host` with `-ForegroundColor` is permitted for local feedback (`PSAvoidUsingWriteHost` is excluded).
* For CI integration, import `scripts/lib/Modules/CIHelpers.psm1` and use `Write-CIAnnotation`, `Set-CIOutput`, `Write-CIStepSummary`, and `Set-CIEnv`. Write structured JSON outputs under `logs/` with `-Encoding UTF8`.

## PSScriptAnalyzer Compliance

Run the repository's PowerShell linter (`npm run lint:ps` or `Invoke-ScriptAnalyzer` with the repo `.psd1` config). Key enforced rules:

* `PSUseApprovedVerbs`, `PSProvideCommentHelp`, `PSUseOutputTypeCorrectly`, `PSAvoidUsingCmdletAliases`, `PSUseCompatibleSyntax` (targeting 7.4).
* Allowed repo exceptions: `PSAvoidUsingWriteHost`, `PSAvoidUsingPositionalParameters`, and `PSUseSingularNouns` are disabled.
