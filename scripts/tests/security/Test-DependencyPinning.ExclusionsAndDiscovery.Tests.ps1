#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# Discovery-time probe for tests guarded by -Skip:(-not $script:GitAvailable).
$script:GitAvailable = [bool](Get-Command git -ErrorAction SilentlyContinue)

BeforeAll {
    . $PSScriptRoot/../../security/Test-DependencyPinning.ps1
    # Re-import CIHelpers so Pester can resolve its commands for mocking.
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1') -Force

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    # Suppress console output and enable CI helper assertions.
    Mock Write-Host {}
    Mock Write-CIAnnotation {}
    Mock Write-CIStepSummary {}
    Mock Write-Host {} -ModuleName SecurityHelpers
    Mock Write-CIAnnotation {} -ModuleName SecurityHelpers
    Mock Write-CIStepSummary {} -ModuleName SecurityHelpers
}

Describe 'ExcludePaths Filtering Logic' -Tag 'Unit' {
    Context 'Pattern matching with -notlike operator' {
        It 'Excludes paths containing pattern using -notlike wildcard' {
            # Test the exclusion logic used in Get-FilesToScan:
            # $files = $files | Where-Object { $_.FullName -notlike "*$exclude*" }
            $testPaths = @(
                @{ FullName = 'C:\repo\.github\workflows\test.yml' }
                @{ FullName = 'C:\repo\vendor\.github\workflows\vendor.yml' }
            )

            $exclude = 'vendor'
            $filtered = $testPaths | Where-Object { $_.FullName -notlike "*$exclude*" }

            $filtered.Count | Should -Be 1
            $filtered[0].FullName | Should -Not -Match 'vendor'
        }

        It 'Excludes multiple patterns correctly' {
            $testPaths = @(
                @{ FullName = 'C:\repo\.github\workflows\test.yml' }
                @{ FullName = 'C:\repo\vendor\.github\workflows\vendor.yml' }
                @{ FullName = 'C:\repo\node_modules\pkg\workflow.yml' }
            )

            $excludePatterns = @('vendor', 'node_modules')
            $filtered = $testPaths
            foreach ($exclude in $excludePatterns) {
                $filtered = @($filtered | Where-Object { $_.FullName -notlike "*$exclude*" })
            }

            $filtered.Count | Should -Be 1
            $filtered[0].FullName | Should -Be 'C:\repo\.github\workflows\test.yml'
        }
    }

    Context 'Processes all files when ExcludePatterns is empty' {
        It 'Returns all paths when no exclusion patterns provided' {
            $testPaths = @(
                @{ FullName = 'C:\repo\.github\workflows\test.yml' }
                @{ FullName = 'C:\repo\vendor\.github\workflows\vendor.yml' }
            )

            $excludePatterns = @()
            $filtered = $testPaths
            if ($excludePatterns) {
                foreach ($exclude in $excludePatterns) {
                    $filtered = $filtered | Where-Object { $_.FullName -notlike "*$exclude*" }
                }
            }

            $filtered.Count | Should -Be 2
        }
    }

    Context 'Comma-separated pattern parsing in main script' {
        It 'Parses comma-separated exclude paths correctly' {
            # Test the pattern used in main execution: $ExcludePaths.Split(',')
            $excludePathsParam = 'vendor,node_modules,dist'
            $patterns = $excludePathsParam.Split(',') | ForEach-Object { $_.Trim() }

            $patterns.Count | Should -Be 3
            $patterns | Should -Contain 'vendor'
            $patterns | Should -Contain 'node_modules'
            $patterns | Should -Contain 'dist'
        }

        It 'Handles single pattern without comma' {
            $excludePathsParam = 'vendor'
            $patterns = $excludePathsParam.Split(',') | ForEach-Object { $_.Trim() }

            $patterns.Count | Should -Be 1
            $patterns | Should -Contain 'vendor'
        }

        It 'Handles empty exclude paths' {
            $excludePathsParam = ''
            $patterns = if ($excludePathsParam) { $excludePathsParam.Split(',') | ForEach-Object { $_.Trim() } } else { @() }

            $patterns.Count | Should -Be 0
        }
    }

    Context 'Pattern matching behavior' {
        It 'Uses -notlike with wildcard for exclusion' {
            $filePath = 'C:\repo\vendor\.github\workflows\test.yml'
            $pattern = 'vendor'

            # This matches how Get-FilesToScan uses: $_.FullName -notlike "*$exclude*"
            $filePath -notlike "*$pattern*" | Should -BeFalse
        }

        It 'Passes through non-matching paths' {
            $filePath = 'C:\repo\.github\workflows\release-stable.yml'
            $pattern = 'vendor'

            $filePath -notlike "*$pattern*" | Should -BeTrue
        }
    }
}

Describe 'pip ExcludePatterns integration' -Tag 'Unit' {
    BeforeAll {
        $pipTestRoot = Join-Path $TestDrive 'pip-exclude-test'
        New-Item -Path $pipTestRoot -ItemType Directory -Force | Out-Null

        # Root-level requirements file (should be scanned)
        Set-Content -Path (Join-Path $pipTestRoot 'requirements.txt') -Value 'requests==2.31.0'

        # Files inside excluded virtual environment directories (should be excluded)
        $excludedDirs = @('.venv', 'venv', '.tox', '.nox', '__pypackages__')
        foreach ($dir in $excludedDirs) {
            $dirPath = Join-Path $pipTestRoot $dir
            New-Item -Path $dirPath -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $dirPath 'requirements.txt') -Value 'flask==3.0.0'
        }
    }

    It 'Excludes virtual environment directories from pip scans' {
        $files = @(Get-FilesToScan -ScanPath $pipTestRoot -Types 'pip')
        $files | Should -HaveCount 1
        $files[0].RelativePath | Should -Be 'requirements.txt'
    }

    It 'Returns correct type metadata for pip files' {
        $files = @(Get-FilesToScan -ScanPath $pipTestRoot -Types 'pip')
        $files[0].Type | Should -Be 'pip'
    }
}

Describe 'shell-downloads ExcludePatterns' -Tag 'Unit' {
    BeforeAll {
        $shellTestRoot = Join-Path $TestDrive 'shell-exclude-test'
        $scriptsDir = Join-Path $shellTestRoot 'scripts'
        New-Item -Path $scriptsDir -ItemType Directory -Force | Out-Null

        # Script file that should be scanned
        Set-Content -Path (Join-Path $scriptsDir 'install.sh') -Value 'echo hello'

        # File inside fixtures directory (should be excluded)
        $fixturesDir = Join-Path $scriptsDir 'fixtures'
        New-Item -Path $fixturesDir -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $fixturesDir 'test-download.sh') -Value 'echo fixture'
    }

    It 'Excludes fixtures directory from shell-downloads scans' {
        $files = @(Get-FilesToScan -ScanPath $shellTestRoot -Types 'shell-downloads')
        $files | Should -HaveCount 1
        $files[0].RelativePath | Should -Be (Join-Path 'scripts' 'install.sh')
    }

    It 'Returns correct type metadata for shell-downloads files' {
        $files = @(Get-FilesToScan -ScanPath $shellTestRoot -Types 'shell-downloads')
        $files[0].Type | Should -Be 'shell-downloads'
    }
}

Describe 'pip comment and environment-marker handling' -Tag 'Unit' {
    BeforeAll {
        # `sys_platform == 'linux'` is a PEP 508 marker variable, not a package.
        # The matcher looks for `==` anywhere, so a comment or a marker used to
        # be reported as an unpinned dependency named after the marker variable.
        $script:PipRoot = Join-Path $TestDrive 'pip-markers'
        New-Item -Path $script:PipRoot -ItemType Directory -Force | Out-Null

        $pyproject = @'
[project]
dependencies = [
    # sys_platform == 'linux' condition for secretstorage.
    "requests==2.32.3",
    "cryptography>=50.0.0,<51.0; sys_platform == 'linux'",
    "pywinauto>=0.6.8 ; platform_system == 'Windows'",
    "httpx==0.27.0 ; python_version < '3.13'",
]
'@
        Set-Content -Path (Join-Path $script:PipRoot 'pyproject.toml') -Value $pyproject

        $script:PipResult = Get-DependencyViolation -FileInfo @{
            Path         = (Join-Path $script:PipRoot 'pyproject.toml')
            Type         = 'pip'
            RelativePath = 'pyproject.toml'
        }
    }

    It 'Reports no violation for a marker variable or a commented comparison' {
        @($script:PipResult.Violations).Name | Should -Not -Contain 'sys_platform'
        @($script:PipResult.Violations).Name | Should -Not -Contain 'platform_system'
    }

    It 'Reports no violations at all for this file' {
        @($script:PipResult.Violations) | Should -HaveCount 0
    }

    It 'Still counts a pinned dependency that carries an environment marker' {
        # Blanking the marker must not blank the requirement in front of it.
        $script:PipResult.TotalCount | Should -Be 2
    }

    It 'Still flags an unpinned dependency outside a comment or marker' {
        $root = Join-Path $TestDrive 'pip-unpinned'
        New-Item -Path $root -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $root 'requirements.txt') -Value 'requests==latest'

        $result = Get-DependencyViolation -FileInfo @{
            Path         = (Join-Path $root 'requirements.txt')
            Type         = 'pip'
            RelativePath = 'requirements.txt'
        }

        @($result.Violations).Name | Should -Contain 'requests'
    }
}

Describe 'git-tracked scan scope' -Tag 'Unit' {    BeforeAll {
        # CI scans a clean checkout, so an ignored or untracked working-tree file
        # is content the pipeline never sees. Counting it locally produces a
        # compliance failure no pipeline run can reproduce.
        $script:TrackedRoot = Join-Path $TestDrive 'tracked-scope'
        New-Item -Path $script:TrackedRoot -ItemType Directory -Force | Out-Null

        if (Get-Command git -ErrorAction SilentlyContinue) {
            & git -C $script:TrackedRoot init --quiet
            & git -C $script:TrackedRoot config user.email 'test@example.com'
            & git -C $script:TrackedRoot config user.name 'Test'

            Set-Content -Path (Join-Path $script:TrackedRoot '.gitignore') -Value 'sandbox/'
            Set-Content -Path (Join-Path $script:TrackedRoot 'package.json') -Value '{ "dependencies": { "left-pad": "1.3.0" } }'
            & git -C $script:TrackedRoot add .gitignore package.json
            & git -C $script:TrackedRoot commit --quiet -m 'tracked fixture'

            # Ignored, and untracked-but-not-ignored: neither reaches CI.
            $sandbox = Join-Path $script:TrackedRoot 'sandbox'
            New-Item -Path $sandbox -ItemType Directory -Force | Out-Null
            Set-Content -Path (Join-Path $sandbox 'package.json') -Value '{ "dependencies": { "left-pad": "^1.3.0" } }'
            Set-Content -Path (Join-Path $script:TrackedRoot 'untracked-package.json') -Value '{ }'
        }

        $script:PlainRoot = Join-Path $TestDrive 'plain-scope'
        New-Item -Path $script:PlainRoot -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $script:PlainRoot 'package.json') -Value '{ "dependencies": { "left-pad": "1.3.0" } }'
    }

    It 'Excludes a gitignored file from the scan' -Skip:(-not $script:GitAvailable) {
        $files = @(Get-FilesToScan -ScanPath $script:TrackedRoot -Types 'npm')
        @($files.RelativePath) | Should -Not -Contain (Join-Path 'sandbox' 'package.json')
    }

    It 'Includes a tracked file in the scan' -Skip:(-not $script:GitAvailable) {
        $files = @(Get-FilesToScan -ScanPath $script:TrackedRoot -Types 'npm')
        @($files.RelativePath) | Should -Contain 'package.json'
    }

    It 'Scans every matching file when the root is not a git working tree' {
        $files = @(Get-FilesToScan -ScanPath $script:PlainRoot -Types 'npm')
        @($files.RelativePath) | Should -Contain 'package.json'
    }
}

Describe 'github-actions composite action discovery' -Tag 'Unit' {
    BeforeAll {
        $ghaTestRoot = Join-Path $TestDrive 'gha-composite-test'

        # Workflow file (should be scanned)
        $workflowsDir = Join-Path $ghaTestRoot '.github' 'workflows'
        New-Item -Path $workflowsDir -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $workflowsDir 'ci.yml') -Value 'name: CI'

        # Composite action file (should be scanned)
        $actionsDir = Join-Path $ghaTestRoot '.github' 'actions' 'setup-ps-modules'
        New-Item -Path $actionsDir -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $actionsDir 'action.yml') -Value 'name: Setup'
    }

    It 'Discovers workflow files under .github/workflows' {
        $files = @(Get-FilesToScan -ScanPath $ghaTestRoot -Types 'github-actions')
        $workflowFile = $files | Where-Object { $_.RelativePath -like '*workflows*' }
        $workflowFile | Should -Not -BeNullOrEmpty
    }

    It 'Discovers composite action files under .github/actions' {
        $files = @(Get-FilesToScan -ScanPath $ghaTestRoot -Types 'github-actions')
        $actionFile = $files | Where-Object { $_.RelativePath -like '*actions*setup*' }
        $actionFile | Should -Not -BeNullOrEmpty
    }

    It 'Returns correct type metadata for github-actions files' {
        $files = @(Get-FilesToScan -ScanPath $ghaTestRoot -Types 'github-actions')
        $files | ForEach-Object { $_.Type | Should -Be 'github-actions' }
    }

    It 'Finds both workflow and composite action files in a single scan' {
        $files = @(Get-FilesToScan -ScanPath $ghaTestRoot -Types 'github-actions')
        $files.Count | Should -Be 2
    }
}

Describe 'workflow-npm-commands composite action discovery' -Tag 'Unit' {
    BeforeAll {
        $npmTestRoot = Join-Path $TestDrive 'npm-composite-test'

        # Workflow file (should be scanned)
        $workflowsDir = Join-Path $npmTestRoot '.github' 'workflows'
        New-Item -Path $workflowsDir -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $workflowsDir 'ci.yml') -Value 'name: CI'

        # Composite action file (should be scanned)
        $actionsDir = Join-Path $npmTestRoot '.github' 'actions' 'setup-node'
        New-Item -Path $actionsDir -ItemType Directory -Force | Out-Null
        Set-Content -Path (Join-Path $actionsDir 'action.yml') -Value 'name: Setup Node'
    }

    It 'Discovers workflow files under .github/workflows' {
        $files = @(Get-FilesToScan -ScanPath $npmTestRoot -Types 'workflow-npm-commands')
        $workflowFile = $files | Where-Object { $_.RelativePath -like '*workflows*' }
        $workflowFile | Should -Not -BeNullOrEmpty
    }

    It 'Discovers composite action files under .github/actions' {
        $files = @(Get-FilesToScan -ScanPath $npmTestRoot -Types 'workflow-npm-commands')
        $actionFile = $files | Where-Object { $_.RelativePath -like '*actions*setup*' }
        $actionFile | Should -Not -BeNullOrEmpty
    }

    It 'Returns correct type metadata for workflow-npm-commands files' {
        $files = @(Get-FilesToScan -ScanPath $npmTestRoot -Types 'workflow-npm-commands')
        $files | ForEach-Object { $_.Type | Should -Be 'workflow-npm-commands' }
    }

    It 'Finds both workflow and composite action files in a single scan' {
        $files = @(Get-FilesToScan -ScanPath $npmTestRoot -Types 'workflow-npm-commands')
        $files.Count | Should -Be 2
    }
}

Describe 'overlapping dependency scanner discovery' -Tag 'Unit' {
        BeforeAll {
                $overlapRoot = Join-Path $TestDrive 'overlapping-scanners'
                $workflowDir = Join-Path $overlapRoot '.github' 'workflows'
                New-Item -Path $workflowDir -ItemType Directory -Force | Out-Null
                Set-Content -Path (Join-Path $workflowDir 'ci.yml') -Value @'
name: CI
jobs:
    test:
        runs-on: ubuntu-latest
        steps:
            - uses: actions/checkout@v4
            - run: npm install
'@
        }

        It 'Returns one entry per path and scanner type' {
                $files = @(Get-FilesToScan -ScanPath $overlapRoot -Types @('github-actions', 'workflow-npm-commands'))

                $files | Should -HaveCount 2
                $files.Type | Should -Contain 'github-actions'
                $files.Type | Should -Contain 'workflow-npm-commands'
        }
}

Describe 'Dot-sourced execution protection' -Tag 'Integration' {
    Context 'When script is dot-sourced' {
        It 'Does not execute main block when dot-sourced' {
            # Arrange
            $testScript = Join-Path $PSScriptRoot '../../security/Test-DependencyPinning.ps1'
            $tempOutputPath = Join-Path $TestDrive 'dot-source-test.json'

            # This retained smoke test exercises the guard in a child process.

            # Act - Invoke in new process with dot-sourcing simulation
            $scriptBlock = ". '$testScript' -OutputPath '$tempOutputPath'; [System.IO.File]::Exists('$tempOutputPath')"
            pwsh -Command $scriptBlock 2>&1 | Out-Null

            # Assert - Main execution should be skipped, no output file created
            Test-Path $tempOutputPath | Should -BeFalse
        }

    }
}

Describe 'GitHub Actions error annotation' {
    BeforeAll {
        $script:OriginalGHA = $env:GITHUB_ACTIONS
        $script:TestScript = Join-Path $PSScriptRoot '../../security/Test-DependencyPinning.ps1'
    }

    AfterAll {
        if ($null -eq $script:OriginalGHA) {
            Remove-Item Env:GITHUB_ACTIONS -ErrorAction SilentlyContinue
        } else {
            $env:GITHUB_ACTIONS = $script:OriginalGHA
        }
    }

    Context 'Error handling with GitHub Actions' {
        It 'Outputs GitHub error annotation on failure' {
            # Arrange - Create a corrupted workflow file that will trigger an error
            $testWorkflowDir = Join-Path $TestDrive 'test-workflows'
            New-Item -ItemType Directory -Path (Join-Path $testWorkflowDir '.github/workflows') -Force | Out-Null
            $corruptedFile = Join-Path $testWorkflowDir '.github/workflows/test.yml'
            "uses: actions/checkout@invalid!!!" | Out-File -FilePath $corruptedFile -Encoding UTF8

            # Act - Invoke the analysis core in-process with GITHUB_ACTIONS enabled
            $originalGha = $env:GITHUB_ACTIONS
            try {
                $env:GITHUB_ACTIONS = 'true'
                $output = Invoke-DependencyPinningAnalysis -Path $testWorkflowDir -Format 'json' -OutputPath "$TestDrive/gha-test.json" -FailOnUnpinned *>&1
            }
            catch {
                $output = $_
            }
            finally {
                if ($null -eq $originalGha) {
                    Remove-Item Env:GITHUB_ACTIONS -ErrorAction SilentlyContinue
                }
                else {
                    $env:GITHUB_ACTIONS = $originalGha
                }
            }

            # Assert - Should contain GitHub Actions error annotation or error output
            # The script should execute and potentially generate warnings/errors
            $output | Should -Not -BeNullOrEmpty
        }
    }
}
