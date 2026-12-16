#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Selects project matrices affected by an immutable Git change range.
.DESCRIPTION
    Invalid range inputs and Git failures select full validation.
.PARAMETER Mode
    Use range or full selection.
.PARAMETER BaseSha
    Immutable range base.
.PARAMETER HeadSha
    Immutable range head.
.PARAMETER RepoRoot
    Repository root containing the selected range.
#>

[CmdletBinding()]
param(
    [string]$Mode = 'full',
    [AllowEmptyString()][string]$BaseSha = '',
    [AllowEmptyString()][string]$HeadSha = '',
    [string]$RepoRoot = (Join-Path $PSScriptRoot '../..')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force
. (Join-Path $PSScriptRoot '../security/Assert-WorkflowProjectDirectory.ps1')

function ConvertTo-WorkflowPosixPath {
    [OutputType([string])]
    param(
        [string]$Path,
        [char]$NativeSeparator = [IO.Path]::DirectorySeparatorChar
    )
    return $Path.Replace($NativeSeparator, [char]'/')
}

function ConvertTo-RepositoryRelativePath {
    [OutputType([string])]
    param([string]$RepoRoot, [string]$Path)
    $RelativePath = [IO.Path]::GetRelativePath(
        [IO.Path]::GetFullPath($RepoRoot),
        [IO.Path]::GetFullPath($Path)
    )
    return ConvertTo-WorkflowPosixPath -Path $RelativePath
}

function Get-RepositoryProjectInventory {
    <#
    .SYNOPSIS
        Discovers and validates all repository-owned project matrices.
    #>
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory = $true)][string]$RepoRoot)

    $RepoRoot = (Resolve-Path -LiteralPath $RepoRoot).Path
    $Pyprojects = @(Get-ChildItem -Path $RepoRoot -Recurse -Force -File -Filter pyproject.toml -ErrorAction SilentlyContinue)
    $PipProjects = @(
        $Pyprojects |
            ForEach-Object { ConvertTo-RepositoryRelativePath -RepoRoot $RepoRoot -Path $_.DirectoryName } |
            Where-Object { $_ -notmatch '(^|/)(node_modules|\.venv|\.copilot-tracking)(/|$)' } |
            Sort-Object -Unique
    )
    $PythonProjects = @($PipProjects | Where-Object { $_ -notmatch '(^|/)scripts/tools(/|$)' })
    $FuzzProjects = @($PythonProjects | Where-Object {
            Test-Path -LiteralPath (Join-Path $RepoRoot "$_/tests/fuzz_harness.py") -PathType Leaf
        })

    $SkillRoots = @(Get-Item -Path @(
            (Join-Path $RepoRoot '.github/skills')
            (Join-Path $RepoRoot 'plugins/*/skills')
        ) -Force -ErrorAction SilentlyContinue)
    $ExtensionRoots = @(Get-Item -Path @(
            (Join-Path $RepoRoot '.github/extensions')
            (Join-Path $RepoRoot 'plugins/*/extensions')
        ) -Force -ErrorAction SilentlyContinue)
    $Candidates = @(
        @($SkillRoots | Get-ChildItem -Recurse -Force -File -Filter SKILL.md -ErrorAction SilentlyContinue |
            ForEach-Object { $_.DirectoryName }) +
        @($ExtensionRoots | Get-ChildItem -Recurse -Force -File -Filter extension.mjs -ErrorAction SilentlyContinue |
            ForEach-Object { $_.DirectoryName }) +
        @(Get-ChildItem -Path (Join-Path $RepoRoot 'slides') -Directory -Force -ErrorAction SilentlyContinue |
            ForEach-Object { $_.FullName }) +
        @(Get-Item -Path @(
                (Join-Path $RepoRoot 'scripts/linting/workflow-validator')
                (Join-Path $RepoRoot 'scripts/tests/plugins')
            ) -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    )
    $NodeProjects = @(
        $Candidates |
            Where-Object {
                @(Get-ChildItem -Path $_ -Recurse -Force -File -ErrorAction SilentlyContinue |
                    Where-Object {
                        $_.FullName -notmatch '[\\/]node_modules([\\/]|$)' -and
                        $_.Name -match '\.(test|spec)\.(mjs|cjs|js)$'
                    }).Count -gt 0
            } |
            ForEach-Object { ConvertTo-RepositoryRelativePath -RepoRoot $RepoRoot -Path $_ } |
            Sort-Object -Unique
    )

    $Result = [ordered]@{
        PythonProjects = [string[]]@($PythonProjects)
        FuzzProjects = [string[]]@($FuzzProjects)
        PipAuditProjects = [string[]]@($PipProjects)
        NodeProjects = [string[]]@($NodeProjects)
    }
    foreach ($Name in @($Result.Keys)) {
        $Result[$Name] = [string[]]@(Assert-WorkflowProjectDirectory -Path $Result[$Name])
    }
    return [pscustomobject]$Result
}

function Get-ChangedPathsForRange {
    <#
    .SYNOPSIS
        Returns affected old and new paths for a verified range.
    .OUTPUTS
        A string array or no output when the range is invalid.
    #>
    [OutputType([string[]])]
    param(
        [string]$RepoRoot,
        [AllowEmptyString()][string]$BaseSha,
        [AllowEmptyString()][string]$HeadSha
    )

    if ($BaseSha -notmatch '^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$' -or
        $HeadSha -notmatch '^(?:[0-9a-fA-F]{40}|[0-9a-fA-F]{64})$') {
        return $null
    }
    $DiffBytes = [byte[]]@()
    try {
        $BaseCommit = (& git -C $RepoRoot rev-parse --verify --end-of-options "$BaseSha`^{commit}" 2>$null).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $BaseCommit) { return $null }
        $HeadCommit = (& git -C $RepoRoot rev-parse --verify --end-of-options "$HeadSha`^{commit}" 2>$null).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $HeadCommit) { return $null }

        $StartInfo = [System.Diagnostics.ProcessStartInfo]::new()
        $StartInfo.FileName = 'git'
        $StartInfo.UseShellExecute = $false
        $StartInfo.CreateNoWindow = $true
        $StartInfo.RedirectStandardOutput = $true
        $StartInfo.RedirectStandardError = $true
        foreach ($Argument in @(
                '-C'
                $RepoRoot
                '-c'
                'core.quotepath=false'
                'diff'
                '--name-status'
                '-M'
                '-z'
                "$BaseCommit..$HeadCommit"
                '--'
            )) {
            [void]$StartInfo.ArgumentList.Add([string]$Argument)
        }

        $Process = [System.Diagnostics.Process]::new()
        $OutputStream = [System.IO.MemoryStream]::new()
        try {
            $Process.StartInfo = $StartInfo
            if (-not $Process.Start()) {
                return $null
            }
            $ErrorTask = $Process.StandardError.ReadToEndAsync()
            $Process.StandardOutput.BaseStream.CopyTo($OutputStream)
            $Process.WaitForExit()
            [void]$ErrorTask.GetAwaiter().GetResult()
            if ($Process.ExitCode -ne 0) {
                return $null
            }
            $DiffBytes = $OutputStream.ToArray()
        }
        finally {
            $OutputStream.Dispose()
            $Process.Dispose()
        }
    }
    catch {
        return $null
    }

    $Fields = [System.Collections.Generic.List[string]]::new()
    if ($DiffBytes.Length -gt 0) {
        $Utf8 = [System.Text.UTF8Encoding]::new($false, $true)
        $Offset = 0
        while ($Offset -lt $DiffBytes.Length) {
            $End = [System.Array]::IndexOf($DiffBytes, [byte]0, $Offset)
            if ($End -lt 0 -or $End -eq $Offset) {
                return $null
            }
            try {
                $Fields.Add($Utf8.GetString($DiffBytes, $Offset, $End - $Offset))
            }
            catch {
                return $null
            }
            $Offset = $End + 1
        }
    }

    $Paths = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $Index = 0
    while ($Index -lt $Fields.Count) {
        $Status = $Fields[$Index]
        $Index++
        if ($Status -cmatch '^(A|M|D|T)$') {
            if ($Index -ge $Fields.Count) {
                return $null
            }
            $null = $Paths.Add((ConvertTo-WorkflowPosixPath -Path $Fields[$Index]))
            $Index++
        }
        elseif ($Status -cmatch '^(R|C)[0-9]{3}$') {
            if ($Index + 1 -ge $Fields.Count) {
                return $null
            }
            $null = $Paths.Add((ConvertTo-WorkflowPosixPath -Path $Fields[$Index]))
            $null = $Paths.Add((ConvertTo-WorkflowPosixPath -Path $Fields[$Index + 1]))
            $Index += 2
        }
        else {
            return $null
        }
    }
    return ,([string[]]@([string[]]$Paths | Sort-Object))
}

function Add-SelectedProject {
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [Collections.Generic.HashSet[string]]$Target,
        [AllowEmptyCollection()][string[]]$Project = @()
    )
    foreach ($Item in $Project) { $null = $Target.Add($Item) }
}

function Select-ChangedWork {
    <#
    .SYNOPSIS
        Selects affected project matrices or fails safe to full validation.
    #>
    [OutputType([pscustomobject])]
    param(
        [string]$Mode,
        [AllowEmptyString()][string]$BaseSha,
        [AllowEmptyString()][string]$HeadSha,
        [string]$RepoRoot
    )

    $Inventory = Get-RepositoryProjectInventory -RepoRoot $RepoRoot
    $FamilyProjects = [ordered]@{
        PythonLint = $Inventory.PythonProjects
        Pytest = $Inventory.PythonProjects
        Fuzz = $Inventory.FuzzProjects
        PipAudit = $Inventory.PipAuditProjects
        Node = $Inventory.NodeProjects
    }
    $ChangedPaths = if ($Mode -ceq 'range') {
        Get-ChangedPathsForRange -RepoRoot $RepoRoot -BaseSha $BaseSha -HeadSha $HeadSha
    }
    else {
        $null
    }
    if ($Mode -cne 'range' -or $null -eq $ChangedPaths) {
        return [pscustomobject][ordered]@{
            'effective-mode' = 'full'
            'python-lint-dirs' = [string[]]@($Inventory.PythonProjects)
            'pytest-dirs' = [string[]]@($Inventory.PythonProjects)
            'fuzz-dirs' = [string[]]@($Inventory.FuzzProjects)
            'pip-audit-dirs' = [string[]]@($Inventory.PipAuditProjects)
            'node-test-dirs' = [string[]]@($Inventory.NodeProjects)
            'has-eval-contracts' = $true
            'has-publisher-digest' = $true
        }
    }

    $Selected = [ordered]@{}
    foreach ($Name in $FamilyProjects.Keys) {
        $Selected[$Name] = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    }
    $Otel = 'plugins/experimentation/skills/copilot-otel-metrics'
    $Mural = 'plugins/experimentation/skills/mural'
    $Diagrams = 'plugins/planning/skills/architecture/scripts/diagrams'
    $Presentation = 'plugins/planning/skills/presentation-media-production'
    $DemoMaterial = "$Presentation/scripts/demo-material"
    $WorkflowFamily = @{
        '.github/workflows/python-lint.yml' = 'PythonLint'
        '.github/workflows/pytest-tests.yml' = 'Pytest'
        '.github/workflows/fuzz-tests.yml' = 'Fuzz'
        '.github/workflows/pip-audit.yml' = 'PipAudit'
        '.github/workflows/node-tests.yml' = 'Node'
    }
    $HasEvalContracts = $false
    $HasPublisherDigest = $false

    foreach ($ChangedPath in $ChangedPaths) {
        if ($ChangedPath -clike 'scripts/extension/marketplace-publisher/*' -or
            @(
                'scripts/extension/publisher-toolchain-digest.sh'
                '.github/workflows/publisher-toolchain-digest.yml'
                '.github/workflows/extension-marketplace-publish.yml'
                '.github/workflows/extension-provenance-signer.yml'
                '.node-version'
                'package.json'
                'scripts/ci/Select-ChangedWork.ps1'
                'scripts/ci/Resolve-WorkflowChangeRange.ps1'
                '.github/workflows/pr-validation.yml'
            ) -ccontains $ChangedPath) {
            $HasPublisherDigest = $true
        }
        if (@(
                'scripts/ci/Resolve-WorkflowChangeRange.ps1'
                'scripts/ci/Select-ChangedWork.ps1'
                'scripts/security/Assert-WorkflowProjectDirectory.ps1'
                '.github/workflows/pr-validation.yml'
                '.node-version'
                '.github/workflows/evals.yml'
                'plugin.json'
                '.github/plugin/marketplace.json'
            ) -ccontains $ChangedPath -or
            $ChangedPath -clike 'evals/*' -or
            $ChangedPath -clike 'plugins/*' -or
            $ChangedPath -clike 'scripts/linting/*') {
            $HasEvalContracts = $true
        }
        if (@(
                'scripts/ci/Resolve-WorkflowChangeRange.ps1'
                'scripts/ci/Select-ChangedWork.ps1'
                'scripts/security/Assert-WorkflowProjectDirectory.ps1'
                '.github/workflows/pr-validation.yml'
            ) -ccontains $ChangedPath) {
            foreach ($Name in $Selected.Keys) {
                Add-SelectedProject -Target $Selected[$Name] -Project $FamilyProjects[$Name]
            }
        }
        if ($ChangedPath -ceq '.python-version' -or $ChangedPath -clike '.github/actions/setup-uv/*') {
            foreach ($Name in @('PythonLint', 'Pytest', 'Fuzz', 'PipAudit')) {
                Add-SelectedProject -Target $Selected[$Name] -Project $FamilyProjects[$Name]
            }
        }
        if (@('.node-version', 'scripts/ci/install-skill-node-deps.sh') -ccontains $ChangedPath) {
            Add-SelectedProject -Target $Selected.Node -Project $Inventory.NodeProjects
            Add-SelectedProject -Target $Selected.Pytest -Project $Inventory.PythonProjects
        }
        $WorkflowTarget = $WorkflowFamily[$ChangedPath]
        if ($WorkflowTarget) {
            Add-SelectedProject -Target $Selected[$WorkflowTarget] -Project $FamilyProjects[$WorkflowTarget]
        }
        if ($ChangedPath -clike 'scripts/tools/pip-audit/*') {
            Add-SelectedProject -Target $Selected.PipAudit -Project $Inventory.PipAuditProjects
        }

        foreach ($Project in $Inventory.PythonProjects) {
            if ($Project -eq '.') {
                $RelativePath = $ChangedPath
            }
            elseif ($ChangedPath.StartsWith("$Project/", [StringComparison]::Ordinal)) {
                $RelativePath = $ChangedPath.Substring($Project.Length + 1)
            }
            else {
                continue
            }
            if ($RelativePath -cmatch '(\.pyi?$|(^|/)pyproject\.toml$|(^|/)\.?ruff\.toml$)') {
                $null = $Selected.PythonLint.Add($Project)
            }
            if ($RelativePath -cmatch '(\.pyi?$|(^|/)pyproject\.toml$|(^|/)uv\.lock$|(^|/)requirements[^/]*\.txt$)' -or
                $RelativePath -cmatch '^(tests|scripts|schemas|examples|assets|templates)/' -or
                $Project -cmatch '(^|/)scripts/[^/]+$' -or
                ($Project -ceq $Otel -and $RelativePath -cmatch '^(examples/.*|references/org-distribution\.md)$') -or
                ($Project -ceq $Mural -and $RelativePath -cmatch '^(SKILL\.md|references/.*\.md)$')) {
                $null = $Selected.Pytest.Add($Project)
            }
            if ($Inventory.FuzzProjects -ccontains $Project -and
                $RelativePath -cmatch '(\.py$|(^|/)pyproject\.toml$|(^|/)uv\.lock$|(^|/)tests/corpus/)') {
                $null = $Selected.Fuzz.Add($Project)
            }
        }
        foreach ($Project in $Inventory.PipAuditProjects) {
            $IsProjectPath = $Project -eq '.' -or $ChangedPath.StartsWith("$Project/", [StringComparison]::Ordinal)
            if ($IsProjectPath -and $ChangedPath -cmatch
                '(^|/)(pyproject\.toml|uv\.lock|requirements[^/]*\.txt|pip-audit-known-vulnerabilities\.txt)$') {
                $null = $Selected.PipAudit.Add($Project)
            }
        }
        foreach ($Project in $Inventory.NodeProjects) {
            if ($Project -eq '.') {
                $RelativePath = $ChangedPath
            }
            elseif ($ChangedPath.StartsWith("$Project/", [StringComparison]::Ordinal)) {
                $RelativePath = $ChangedPath.Substring($Project.Length + 1)
            }
            else {
                continue
            }
            $SkillRoot = $Project.StartsWith('.github/skills/', [StringComparison]::Ordinal) -or
                $Project -cmatch '^plugins/[^/]+/skills/'
            if (-not $SkillRoot -or
                $RelativePath -cmatch '\.(mjs|cjs|js|html|css|json)$|^(templates|scripts|tests|assets)/') {
                $null = $Selected.Node.Add($Project)
            }
        }

        if ($ChangedPath -cmatch '^plugins/(planning/skills/(design-thinking|ux-design)|trust-and-safety/skills/responsible-ai)/' -and
            $Inventory.PythonProjects -ccontains $Mural) {
            $null = $Selected.Pytest.Add($Mural)
        }
        if ($ChangedPath -clike 'plugins/planning/skills/data-engineering/examples/*' -and
            $Inventory.PythonProjects -ccontains $Diagrams) {
            $null = $Selected.Pytest.Add($Diagrams)
        }
        if ($ChangedPath -clike "$Presentation/templates/*" -or
            $ChangedPath -clike "$Presentation/scripts/*" -or
            $ChangedPath -clike "$Presentation/tests/*" -or
            $ChangedPath -clike 'slides/*') {
            if ($Inventory.NodeProjects -ccontains $Presentation) { $null = $Selected.Node.Add($Presentation) }
            Add-SelectedProject -Target $Selected.Node -Project @($Inventory.NodeProjects |
                    Where-Object { $_.StartsWith('slides/', [StringComparison]::Ordinal) })
        }
        if (($ChangedPath -clike "$Presentation/templates/*" -or
                $ChangedPath -clike "$Presentation/scripts/*" -or
                $ChangedPath -clike "$Presentation/references/*" -or
                $ChangedPath -ceq '.github/workflows/demo-material-render.yml') -and
            $Inventory.PythonProjects -ccontains $DemoMaterial) {
            $null = $Selected.Pytest.Add($DemoMaterial)
        }
        if (@('scripts/plugins/local-plugin.mjs', '.github/plugin/marketplace.json') -ccontains $ChangedPath -and
            $Inventory.NodeProjects -ccontains 'scripts/tests/plugins') {
            $null = $Selected.Node.Add('scripts/tests/plugins')
        }
        if ($ChangedPath -clike '.github/extensions/*' -or
            $ChangedPath -cmatch '^plugins/[^/]+/extensions/') {
            Add-SelectedProject -Target $Selected.Node -Project @($Inventory.NodeProjects | Where-Object {
                    $_.StartsWith('.github/extensions/', [StringComparison]::Ordinal) -or
                    $_ -cmatch '^plugins/[^/]+/extensions/'
                })
            if ($Inventory.NodeProjects -ccontains '.github/skills/session-log-canvas-update') {
                $null = $Selected.Node.Add('.github/skills/session-log-canvas-update')
            }
        }
        if ($ChangedPath -clike 'plugins/base/skills/code-review/*' -and
            $Inventory.NodeProjects -ccontains 'plugins/base/extensions/code-review') {
            $null = $Selected.Node.Add('plugins/base/extensions/code-review')
        }
    }

    return [pscustomobject][ordered]@{
        'effective-mode' = 'range'
        'python-lint-dirs' = [string[]]@($Selected.PythonLint | Sort-Object)
        'pytest-dirs' = [string[]]@($Selected.Pytest | Sort-Object)
        'fuzz-dirs' = [string[]]@($Selected.Fuzz | Sort-Object)
        'pip-audit-dirs' = [string[]]@($Selected.PipAudit | Sort-Object)
        'node-test-dirs' = [string[]]@($Selected.Node | Sort-Object)
        'has-eval-contracts' = $HasEvalContracts
        'has-publisher-digest' = $HasPublisherDigest
    }
}

function ConvertTo-JsonStringArray {
    [OutputType([string])]
    param([AllowEmptyCollection()][string[]]$Value = @())
    $Items = @($Value | ForEach-Object { $_ | ConvertTo-Json -Compress })
    return '[' + ($Items -join ',') + ']'
}

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $Result = Select-ChangedWork -Mode $Mode -BaseSha $BaseSha -HeadSha $HeadSha -RepoRoot $RepoRoot
        $Families = @(
            @{ Directory = 'python-lint-dirs'
                Has = 'has-python-lint'
                Values = [string[]]@($Result.'python-lint-dirs') }
            @{ Directory = 'pytest-dirs'
                Has = 'has-pytest'
                Values = [string[]]@($Result.'pytest-dirs') }
            @{ Directory = 'fuzz-dirs'
                Has = 'has-fuzz'
                Values = [string[]]@($Result.'fuzz-dirs') }
            @{ Directory = 'pip-audit-dirs'
                Has = 'has-pip-audit'
                Values = [string[]]@($Result.'pip-audit-dirs') }
            @{ Directory = 'node-test-dirs'
                Has = 'has-node-tests'
                Values = [string[]]@($Result.'node-test-dirs') }
        )
        foreach ($Family in $Families) {
            Set-CIOutput -Name $Family.Directory -Value (ConvertTo-JsonStringArray -Value $Family.Values)
            Set-CIOutput -Name $Family.Has -Value (@($Family.Values).Count -gt 0).ToString().ToLowerInvariant()
        }
        Set-CIOutput -Name 'has-eval-contracts' -Value ([bool]$Result.'has-eval-contracts').ToString().ToLowerInvariant()
        Set-CIOutput -Name 'has-publisher-digest' -Value ([bool]$Result.'has-publisher-digest').ToString().ToLowerInvariant()
        Set-CIOutput -Name 'effective-mode' -Value $Result.'effective-mode'
        Write-Output "Selected changed work in $($Result.'effective-mode') mode."
        exit 0
    }
    catch {
        Write-CIAnnotation -Level 'Error' -Message "Select-ChangedWork failed: $($_.Exception.Message)"
        Write-Error -ErrorAction Continue "Select-ChangedWork failed: $($_.Exception.Message)"
        exit 1
    }
}
