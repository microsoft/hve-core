#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4
#Requires -Modules Pester

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

BeforeAll {
    $script:SelectorPath = Join-Path $PSScriptRoot '../../ci/Select-ChangedWork.ps1'
    . $script:SelectorPath

    $script:PythonA = '.github/skills/python-a'
    $script:PythonB = '.github/skills/python-b'
    $script:DeletedPython = '.github/skills/deleted-python'
    $script:MuralProject = 'plugins/experimentation/skills/mural'
    $script:DiagramsProject = 'plugins/planning/skills/architecture/scripts/diagrams'
    $script:PresentationProject = 'plugins/planning/skills/presentation-media-production'
    $script:DemoMaterialProject = "$script:PresentationProject/scripts/demo-material"
    $script:PipAuditProject = 'scripts/tools/pip-audit'
    $script:WorkflowValidatorProject = 'scripts/linting/workflow-validator'
    $script:PluginTestProject = 'scripts/tests/plugins'

    function Invoke-SelectorGit {
        <#
        .SYNOPSIS
            Runs Git in a selector test repository.
        #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot,

            [Parameter(Mandatory = $true)]
            [string[]]$ArgumentList
        )

        $Output = & git -C $RepoRoot @ArgumentList 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Git command failed: git -C $RepoRoot $($ArgumentList -join ' ')`n$($Output -join "`n")"
        }
        return $Output
    }

    function Write-SelectorTestFile {
        <#
        .SYNOPSIS
            Creates or updates a file in a selector test repository.
        #>
        [CmdletBinding()]
        [OutputType([void])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot,

            [Parameter(Mandatory = $true)]
            [string]$Path,

            [Parameter(Mandatory = $true)]
            [string]$Content
        )

        $FilePath = Join-Path $RepoRoot $Path
        New-Item -ItemType Directory -Path (Split-Path -Parent $FilePath) -Force | Out-Null
        Set-Content -LiteralPath $FilePath -Value $Content -Encoding utf8NoBOM
    }

    function Save-SelectorCommit {
        <#
        .SYNOPSIS
            Commits the current fixture state and returns its commit ID.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot,

            [Parameter(Mandatory = $true)]
            [string]$Message
        )

        Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('add', '--all') | Out-Null
        Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('commit', '--quiet', '--message', $Message) | Out-Null
        return ([string](Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('rev-parse', 'HEAD'))).Trim()
    }

    function Get-SelectorRepository {
        <#
        .SYNOPSIS
            Creates a repository with all selector project families.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot
        )

        New-Item -ItemType Directory -Path $RepoRoot -Force | Out-Null
        Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('init', '--quiet', '--initial-branch=main') | Out-Null
        Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('config', 'user.name', 'Selector Tests') | Out-Null
        Invoke-SelectorGit -RepoRoot $RepoRoot -ArgumentList @('config', 'user.email', 'selector-tests@example.invalid') | Out-Null

        $PythonProjects = @(
            $script:PythonA
            $script:PythonB
            $script:DeletedPython
            $script:MuralProject
            $script:DiagramsProject
            $script:DemoMaterialProject
        )
        foreach ($Project in $PythonProjects) {
            Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$Project/pyproject.toml" -Content '[project]'
            Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$Project/app.py" -Content 'VALUE = 1'
        }
        foreach ($Project in @($script:PythonA, $script:PythonB, $script:DeletedPython, $script:MuralProject, $script:DemoMaterialProject)) {
            Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$Project/tests/fuzz_harness.py" -Content 'def main(): pass'
        }
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:PythonA/transfer.py" -Content 'TRANSFER = 1'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:PipAuditProject/pyproject.toml" -Content '[project]'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:PipAuditProject/uv.lock" -Content 'version = 1'

        $NodeTestFiles = @(
            "$script:WorkflowValidatorProject/tests/validator.test.mjs"
            "$script:PluginTestProject/local-plugin.test.mjs"
            "$script:PresentationProject/tests/slides.test.mjs"
            '.github/skills/session-log-canvas-update/tests/schema.test.mjs'
            'slides/alpha/tests/deck.test.mjs'
            'slides/beta/tests/deck.test.mjs'
            'plugins/base/skills/code-review/tests/review.test.mjs'
            'plugins/base/extensions/code-review/tests/review.test.mjs'
        )
        foreach ($Path in $NodeTestFiles) {
            Write-SelectorTestFile -RepoRoot $RepoRoot -Path $Path -Content 'test("fixture", () => {})'
        }
        foreach ($Marker in @(
                "$script:PresentationProject/SKILL.md"
                '.github/skills/session-log-canvas-update/SKILL.md'
                'plugins/base/skills/code-review/SKILL.md'
                'plugins/base/extensions/code-review/extension.mjs'
            )) {
            Write-SelectorTestFile -RepoRoot $RepoRoot -Path $Marker -Content '# fixture'
        }
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:WorkflowValidatorProject/package-lock.json" -Content '{"version":1}'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:WorkflowValidatorProject/src/runtime.js" -Content 'export const runtime = true'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:PresentationProject/templates/example.html" -Content '<main></main>'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path "$script:PresentationProject/references/example.md" -Content '# Reference'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path 'plugins/planning/skills/ux-design/SKILL.md' -Content '# UX'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path 'plugins/planning/skills/data-engineering/examples/northwind-catalog.md' -Content '# Catalog'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path 'scripts/plugins/local-plugin.mjs' -Content 'export {}'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path '.github/plugin/marketplace.json' -Content '{}'
        Write-SelectorTestFile -RepoRoot $RepoRoot -Path 'README.md' -Content '# Fixture'
        $BaseSha = Save-SelectorCommit -RepoRoot $RepoRoot -Message 'Create selector fixture'

        return [pscustomobject]@{
            RepoRoot = $RepoRoot
            BaseSha = $BaseSha
        }
    }

    function Get-FullSelectorResult {
        <#
        .SYNOPSIS
            Selects the fixture in full mode.
        #>
        [CmdletBinding()]
        [OutputType([pscustomobject])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$RepoRoot
        )

        return Select-ChangedWork -Mode 'full' -BaseSha '' -HeadSha '' -RepoRoot $RepoRoot
    }

    $script:ExpectedPythonProjects = [string[]]@(
        $script:DiagramsProject
        $script:DemoMaterialProject
        $script:MuralProject
        $script:PythonA
        $script:PythonB
        $script:DeletedPython
    ) | Sort-Object
    $script:ExpectedFuzzProjects = [string[]]@(
        $script:DemoMaterialProject
        $script:MuralProject
        $script:PythonA
        $script:PythonB
        $script:DeletedPython
    ) | Sort-Object
    $script:ExpectedPipAuditProjects = [string[]]@(
        $script:ExpectedPythonProjects
        $script:PipAuditProject
    ) | Sort-Object
    $script:ExpectedNodeProjects = [string[]]@(
        'plugins/base/extensions/code-review'
        'plugins/base/skills/code-review'
        $script:PresentationProject
        '.github/skills/session-log-canvas-update'
        $script:WorkflowValidatorProject
        $script:PluginTestProject
        'slides/alpha'
        'slides/beta'
    ) | Sort-Object
}

Describe 'Select-ChangedWork' -Tag 'Unit' {
    BeforeEach {
        $script:Fixture = Get-SelectorRepository -RepoRoot (Join-Path $TestDrive ([guid]::NewGuid().ToString()))
    }

    It 'Emits every discovered project in full mode' {
        $Result = Get-FullSelectorResult -RepoRoot $script:Fixture.RepoRoot

        $Result.'effective-mode' | Should -BeExactly 'full'
        @($Result.'python-lint-dirs') | Should -BeExactly $script:ExpectedPythonProjects
        @($Result.'pytest-dirs') | Should -BeExactly $script:ExpectedPythonProjects
        @($Result.'fuzz-dirs') | Should -BeExactly $script:ExpectedFuzzProjects
        @($Result.'pip-audit-dirs') | Should -BeExactly $script:ExpectedPipAuditProjects
        @($Result.'node-test-dirs') | Should -BeExactly $script:ExpectedNodeProjects
        $Result.'has-eval-contracts' | Should -BeTrue
        $Result.'has-publisher-digest' | Should -BeTrue
    }

    It 'Selects no matrices for a documentation-only range' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path 'docs/guide.md' -Content '# Guide'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Add documentation'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        $Result.'effective-mode' | Should -BeExactly 'range'
        @($Result.'python-lint-dirs') | Should -BeNullOrEmpty
        @($Result.'pytest-dirs') | Should -BeNullOrEmpty
        @($Result.'fuzz-dirs') | Should -BeNullOrEmpty
        @($Result.'pip-audit-dirs') | Should -BeNullOrEmpty
        @($Result.'node-test-dirs') | Should -BeNullOrEmpty
        $Result.'has-eval-contracts' | Should -BeFalse
        $Result.'has-publisher-digest' | Should -BeFalse
    }

    It 'Selects the publisher digest check for <Path>' -ForEach @(
        @{ Path = 'scripts/extension/marketplace-publisher/package-lock.json' }
        @{ Path = 'scripts/extension/publisher-toolchain-digest.sh' }
        @{ Path = '.github/workflows/publisher-toolchain-digest.yml' }
        @{ Path = '.github/workflows/extension-marketplace-publish.yml' }
        @{ Path = '.github/workflows/extension-provenance-signer.yml' }
        @{ Path = '.node-version' }
        @{ Path = 'package.json' }
        @{ Path = 'scripts/ci/Select-ChangedWork.ps1' }
        @{ Path = 'scripts/ci/Resolve-WorkflowChangeRange.ps1' }
        @{ Path = '.github/workflows/pr-validation.yml' }
    ) {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path $Path -Content '# Updated'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update publisher digest input'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        $Result.'has-publisher-digest' | Should -BeTrue
    }

    It 'Selects eval contracts for <Path>' -ForEach @(
        @{ Path = 'evals/specs/example.eval.yaml' }
        @{ Path = '.github/workflows/evals.yml' }
        @{ Path = 'plugins/base/skills/example/SKILL.md' }
        @{ Path = 'scripts/linting/Test-Example.ps1' }
        @{ Path = 'plugin.json' }
    ) {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path $Path -Content '# Updated'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update eval contract input'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        $Result.'has-eval-contracts' | Should -BeTrue
    }

    It 'Selects a Node project for a package lock-only edit' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path "$script:WorkflowValidatorProject/package-lock.json" -Content '{"version":2}'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update workflow validator lock'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'node-test-dirs') | Should -BeExactly @($script:WorkflowValidatorProject)
    }

    It 'Selects Mural pytest for a caller documentation edit' {
        $CallerPath = 'plugins/planning/skills/ux-design/SKILL.md'
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path $CallerPath -Content '# Updated UX'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update UX guidance'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'pytest-dirs') | Should -BeExactly @($script:MuralProject)
    }

    It 'Selects architecture diagram pytest for the Northwind catalog' {
        $CatalogPath = 'plugins/planning/skills/data-engineering/examples/northwind-catalog.md'
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path $CatalogPath -Content '# Updated catalog'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update Northwind catalog'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'pytest-dirs') | Should -BeExactly @($script:DiagramsProject)
    }

    It 'Fans out presentation template changes to slides and demo material' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path "$script:PresentationProject/templates/example.html" -Content '<main>updated</main>'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update presentation template'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'node-test-dirs') | Should -BeExactly @(
            $script:PresentationProject
            'slides/alpha'
            'slides/beta'
        )
        @($Result.'pytest-dirs') | Should -BeExactly @($script:DemoMaterialProject)
    }

    It 'Selects demo material pytest for its render workflow' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot `
            -Path '.github/workflows/demo-material-render.yml' -Content 'name: Demo material'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot `
            -Message 'Update demo material render workflow'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha `
            -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'pytest-dirs') | Should -BeExactly @($script:DemoMaterialProject)
    }

    It 'Selects local plugin tests for <Path>' -ForEach @(
        @{ Path = 'scripts/plugins/local-plugin.mjs' }
        @{ Path = '.github/plugin/marketplace.json' }
    ) {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path $Path -Content '{"updated":true}'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update local plugin input'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'node-test-dirs') | Should -BeExactly @($script:PluginTestProject)
    }

    It 'Selects a Python project when a file is deleted' {
        Remove-Item -LiteralPath (Join-Path $script:Fixture.RepoRoot "$script:PythonA/app.py")
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Delete Python file'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'python-lint-dirs') | Should -BeExactly @($script:PythonA)
        @($Result.'pytest-dirs') | Should -BeExactly @($script:PythonA)
        @($Result.'fuzz-dirs') | Should -BeExactly @($script:PythonA)
    }

    It 'Selects a Node project when a file is deleted' {
        Remove-Item -LiteralPath (Join-Path $script:Fixture.RepoRoot "$script:WorkflowValidatorProject/src/runtime.js")
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Delete Node file'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'node-test-dirs') | Should -BeExactly @($script:WorkflowValidatorProject)
    }

    It 'Omits a project deleted from the current inventory' {
        Remove-Item -LiteralPath (Join-Path $script:Fixture.RepoRoot $script:DeletedPython) -Recurse -Force
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Delete Python project'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'python-lint-dirs') | Should -Not -Contain $script:DeletedPython
        @($Result.'pytest-dirs') | Should -Not -Contain $script:DeletedPython
        @($Result.'fuzz-dirs') | Should -Not -Contain $script:DeletedPython
        @($Result.'pip-audit-dirs') | Should -Not -Contain $script:DeletedPython
    }

    It 'Selects both projects for a renamed Python file' {
        Invoke-SelectorGit -RepoRoot $script:Fixture.RepoRoot -ArgumentList @(
            'mv'
            "$script:PythonA/transfer.py"
            "$script:PythonB/transferred.py"
        ) | Out-Null
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Move Python file'
        $Expected = [string[]]@($script:PythonA, $script:PythonB) | Sort-Object

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'python-lint-dirs') | Should -BeExactly $Expected
        @($Result.'pytest-dirs') | Should -BeExactly $Expected
        @($Result.'fuzz-dirs') | Should -BeExactly $Expected
    }

    It 'Selects the owning Python project for a filename containing <Name>' -ForEach @(
        @{ Name = 'a double quote'; Character = '"' }
        @{ Name = 'a tab'; Character = "`t" }
    ) -Skip:$IsWindows {
        Write-SelectorTestFile `
            -RepoRoot $script:Fixture.RepoRoot `
            -Path "$script:PythonA/tests/fixture-$Character.py" `
            -Content 'VALUE = 2'
        $HeadSha = Save-SelectorCommit `
            -RepoRoot $script:Fixture.RepoRoot `
            -Message 'Add special Python filename'

        $Result = Select-ChangedWork `
            -Mode 'range' `
            -BaseSha $script:Fixture.BaseSha `
            -HeadSha $HeadSha `
            -RepoRoot $script:Fixture.RepoRoot

        $Result.'effective-mode' | Should -BeExactly 'range'
        @($Result.'python-lint-dirs') | Should -BeExactly @($script:PythonA)
        @($Result.'pytest-dirs') | Should -BeExactly @($script:PythonA)
        @($Result.'fuzz-dirs') | Should -BeExactly @($script:PythonA)
    }

    It 'Fails safe to full mode for an invalid or missing SHA' -ForEach @(
        @{
            Label = 'invalid'
            BaseSha = 'not-a-sha'
        }
        @{
            Label = 'missing'
            BaseSha = ''
        }
    ) {
        $Result = Select-ChangedWork -Mode 'range' -BaseSha $BaseSha -HeadSha $script:Fixture.BaseSha -RepoRoot $script:Fixture.RepoRoot
        $Full = Get-FullSelectorResult -RepoRoot $script:Fixture.RepoRoot

        $Result.'effective-mode' | Should -BeExactly 'full'
        @($Result.'python-lint-dirs') | Should -BeExactly @($Full.'python-lint-dirs')
        @($Result.'pytest-dirs') | Should -BeExactly @($Full.'pytest-dirs')
        @($Result.'fuzz-dirs') | Should -BeExactly @($Full.'fuzz-dirs')
        @($Result.'pip-audit-dirs') | Should -BeExactly @($Full.'pip-audit-dirs')
        @($Result.'node-test-dirs') | Should -BeExactly @($Full.'node-test-dirs')
        $Result.'has-eval-contracts' | Should -BeTrue
        $Result.'has-publisher-digest' | Should -BeTrue
    }

    It 'Fails safe to full mode when the Git diff cannot be computed' {
        Mock Get-ChangedPathsForRange { return $null }

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $script:Fixture.BaseSha -RepoRoot $script:Fixture.RepoRoot

        $Result.'effective-mode' | Should -BeExactly 'full'
        @($Result.'pip-audit-dirs') | Should -BeExactly $script:ExpectedPipAuditProjects
        $Result.'has-eval-contracts' | Should -BeTrue
        $Result.'has-publisher-digest' | Should -BeTrue
    }

    It 'Routes pip-audit tool changes to every audit project only' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path "$script:PipAuditProject/uv.lock" -Content 'version = 2'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update pip audit lock'

        $Result = Select-ChangedWork -Mode 'range' -BaseSha $script:Fixture.BaseSha -HeadSha $HeadSha -RepoRoot $script:Fixture.RepoRoot

        @($Result.'pip-audit-dirs') | Should -BeExactly $script:ExpectedPipAuditProjects
        @($Result.'python-lint-dirs') | Should -BeNullOrEmpty
        @($Result.'pytest-dirs') | Should -BeNullOrEmpty
        @($Result.'fuzz-dirs') | Should -BeNullOrEmpty
    }

    It 'Writes a one-item selection as a JSON array' {
        Write-SelectorTestFile -RepoRoot $script:Fixture.RepoRoot -Path "$script:WorkflowValidatorProject/package-lock.json" -Content '{"version":2}'
        $HeadSha = Save-SelectorCommit -RepoRoot $script:Fixture.RepoRoot -Message 'Update workflow validator lock'
        $OutputPath = Join-Path $TestDrive 'selector-output.txt'
        $PreviousGitHubActions = $env:GITHUB_ACTIONS
        $PreviousGitHubOutput = $env:GITHUB_OUTPUT

        try {
            $env:GITHUB_ACTIONS = 'true'
            $env:GITHUB_OUTPUT = $OutputPath
            & pwsh -NoProfile -File $script:SelectorPath `
                -Mode 'range' `
                -BaseSha $script:Fixture.BaseSha `
                -HeadSha $HeadSha `
                -RepoRoot $script:Fixture.RepoRoot | Out-Null
            $ExitCode = $LASTEXITCODE

            $ExitCode | Should -Be 0
            $Line = @(Get-Content -LiteralPath $OutputPath | Where-Object { $_ -like 'node-test-dirs=*' })[0]
            $Line | Should -BeExactly 'node-test-dirs=["scripts/linting/workflow-validator"]'
            [string[]]@(ConvertFrom-Json ($Line -replace '^node-test-dirs=', '')) |
                Should -BeExactly @($script:WorkflowValidatorProject)
            Get-Content -LiteralPath $OutputPath | Should -Contain 'has-node-tests=true'
            Get-Content -LiteralPath $OutputPath | Should -Contain 'has-eval-contracts=true'
            Get-Content -LiteralPath $OutputPath | Should -Contain 'has-publisher-digest=false'
        }
        finally {
            $env:GITHUB_ACTIONS = $PreviousGitHubActions
            $env:GITHUB_OUTPUT = $PreviousGitHubOutput
        }
    }
}
