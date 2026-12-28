#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Pester tests for Get-ChangedTestFiles.ps1 script
.DESCRIPTION
    Tests for changed PowerShell file detection and test path resolution:
    - Empty diff returns no changes
    - Source file with matching test resolves correctly
    - Source file without matching test returns empty
    - Directly changed test files are included
    - Skill directory discovery at depth 1 and 2
    - No skills directory handles gracefully
    - Deduplication of discovered test paths
    - Git diff failure returns no changes
#>

BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot 'Get-ChangedTestFiles.ps1'
    $script:CIHelpersPath = Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1'

    # Import modules for mocking
    Import-Module $script:CIHelpersPath -Force

    # Dot-source the script to access Get-ChangedTestFilesCore
    . $script:ScriptPath
}

AfterAll {
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
}

Describe 'Get-ChangedTestFiles' -Tag 'Unit' {

    Context 'Empty diff returns no changes' {
        BeforeEach {
            Mock git {
                $global:LASTEXITCODE = 0
                return @()
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        It 'Returns HasChanges as false' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main'
            $result.HasChanges | Should -BeFalse
        }

        It 'Returns empty TestPaths' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main'
            $result.TestPaths | Should -BeNullOrEmpty
        }

        It 'Returns empty ChangedFiles' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main'
            $result.ChangedFiles | Should -BeNullOrEmpty
        }
    }

    Context 'Source file with matching test' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScript.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/MyScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Resolves matching test file path' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests')
            $result.TestPaths | Should -HaveCount 1
            $result.TestPaths[0] | Should -BeLike '*MyScript.Tests.ps1'
        }

        It 'Sets HasChanges to true' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests')
            $result.HasChanges | Should -BeTrue
        }
    }

    Context 'Source file with split suffixed test files' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScript.Core.Tests.ps1') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScript.Reporting.Tests.ps1') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScriptExtra.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/security/MyScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Resolves every split test file without matching unrelated prefixes' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
            $result.HasChanges | Should -BeTrue
            $result.TestPaths | Should -HaveCount 2
            @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @(
                'MyScript.Core.Tests.ps1'
                'MyScript.Reporting.Tests.ps1'
            )
        }
    }

    Context 'Literal stem matching with wildcard bracket characters' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'A[1].Core.Tests.ps1') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'A1.Core.Tests.ps1') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'A[1.Core.Tests.ps1') -Force | Out-Null
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Matches bracketed stems literally without wildcard expansion' {
            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/A[1].ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }

            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
            $result.HasChanges | Should -BeTrue
            @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @('A[1].Core.Tests.ps1')
        }

        It 'Handles an unmatched opening bracket without throwing WildcardPatternException' {
            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/A[1.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }

            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
            $result.HasChanges | Should -BeTrue
            @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @('A[1.Core.Tests.ps1')
        }

        It 'Includes a directly changed bracketed test file via LiteralPath' {
            $relPath = 'scripts/tests/A[1].Core.Tests.ps1'
            Mock git {
                $global:LASTEXITCODE = 0
                return @($relPath)
            } -ParameterFilter { $args[0] -eq 'diff' }

            Push-Location -LiteralPath $script:TempDir
            try {
                $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                    -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                    -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
                $result.HasChanges | Should -BeTrue
                @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @('A[1].Core.Tests.ps1')
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'Helper module changes resolve direct and transitive test consumers' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $helpersDir = Join-Path $script:TempDir 'scripts/tests/Helpers'
            $extDir = Join-Path $script:TempDir 'scripts/tests/extension'
            $lintDir = Join-Path $script:TempDir 'scripts/tests/linting'
            New-Item -ItemType Directory -Path $helpersDir, $extDir, $lintDir -Force | Out-Null

            Set-Content -LiteralPath (Join-Path $helpersDir 'WorkflowShellHelpers.psm1') -Value '# shell helper'
            Set-Content -LiteralPath (Join-Path $helpersDir 'WorkflowShellHelpers.Tests.ps1') -Value "Import-Module (Join-Path `$PSScriptRoot 'WorkflowShellHelpers.psm1') -Force"

            Set-Content -LiteralPath (Join-Path $extDir 'WorkflowPackagingTestHelpers.psm1') -Value "Import-Module (Join-Path `$PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force"
            Set-Content -LiteralPath (Join-Path $extDir 'Workflow-PackagingCore.Tests.ps1') -Value @"
Import-Module (Join-Path `$PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
Import-Module (Join-Path `$PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
"@
            Set-Content -LiteralPath (Join-Path $extDir 'Workflow-PoutineAndGates.Tests.ps1') -Value "Import-Module (Join-Path `$PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force"
            Set-Content -LiteralPath (Join-Path $extDir 'Publisher-Toolchain-Digest.Tests.ps1') -Value "Import-Module (Join-Path `$PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force"
            Set-Content -LiteralPath (Join-Path $extDir 'Unrelated.Tests.ps1') -Value '# unrelated'

            Set-Content -LiteralPath (Join-Path $lintDir 'SkillStructureTestHelpers.psm1') -Value '# skill helper'
            Set-Content -LiteralPath (Join-Path $lintDir 'Validate-SkillStructure.FrontmatterAndDirectory.Tests.ps1') -Value "Import-Module (Join-Path `$PSScriptRoot 'SkillStructureTestHelpers.psm1') -Force"
            Set-Content -LiteralPath (Join-Path $lintDir 'Validate-SkillStructure.NodeAndPython.Tests.ps1') -Value "Import-Module (Join-Path `$PSScriptRoot 'SkillStructureTestHelpers.psm1') -Force"
            Set-Content -LiteralPath (Join-Path $lintDir 'Validate-SkillStructure.SecurityModel.Tests.ps1') -Value '# no helper import'
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Selects all direct consumers when WorkflowPackagingTestHelpers.psm1 changes alone' {
            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/tests/extension/WorkflowPackagingTestHelpers.psm1')
            } -ParameterFilter { $args[0] -eq 'diff' }

            Push-Location -LiteralPath $script:TempDir
            try {
                $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                    -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                    -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
                $result.HasChanges | Should -BeTrue
                @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @(
                    'Workflow-PackagingCore.Tests.ps1'
                    'Workflow-PoutineAndGates.Tests.ps1'
                )
            }
            finally {
                Pop-Location
            }
        }

        It 'Selects all direct consumers when SkillStructureTestHelpers.psm1 changes alone' {
            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/tests/linting/SkillStructureTestHelpers.psm1')
            } -ParameterFilter { $args[0] -eq 'diff' }

            Push-Location -LiteralPath $script:TempDir
            try {
                $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                    -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                    -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
                $result.HasChanges | Should -BeTrue
                @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf }) | Should -Be @(
                    'Validate-SkillStructure.FrontmatterAndDirectory.Tests.ps1'
                    'Validate-SkillStructure.NodeAndPython.Tests.ps1'
                )
            }
            finally {
                Pop-Location
            }
        }

        It 'Selects direct and transitive consumers deduplicated when WorkflowShellHelpers.psm1 changes alone' {
            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/tests/Helpers/WorkflowShellHelpers.psm1')
            } -ParameterFilter { $args[0] -eq 'diff' }

            Push-Location -LiteralPath $script:TempDir
            try {
                $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                    -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                    -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
                $result.HasChanges | Should -BeTrue
                @($result.TestPaths | ForEach-Object { Split-Path -Path $_ -Leaf } | Sort-Object) | Should -Be @(
                    'Publisher-Toolchain-Digest.Tests.ps1'
                    'Workflow-PackagingCore.Tests.ps1'
                    'Workflow-PoutineAndGates.Tests.ps1'
                    'WorkflowShellHelpers.Tests.ps1'
                )
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'Source file without matching test' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/NoTestScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Returns HasChanges as false when no test found' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests')
            $result.HasChanges | Should -BeFalse
        }

        It 'Returns empty TestPaths' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests')
            $result.TestPaths | Should -BeNullOrEmpty
        }
    }

    Context 'Directly changed test file included' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'SomeScript.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/tests/SomeScript.Tests.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Includes directly changed test files' {
            Push-Location $script:TempDir
            try {
                $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests')
                $result.TestPaths | Should -HaveCount 1
                $result.TestPaths[0] | Should -BeLike '*SomeScript.Tests.ps1'
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'Skill directory discovery at depth 1' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"

            $testRoot = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testRoot -Force | Out-Null

            $skillDir = Join-Path $script:TempDir '.github/skills/skill1'
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'tests') -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $skillDir 'tests/SkillScript.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('.github/skills/skill1/scripts/SkillScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Discovers test files in skill directories at depth 1' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir '.github/skills')
            $result.HasChanges | Should -BeTrue
            $result.TestPaths | Should -HaveCount 1
            $result.TestPaths[0] | Should -BeLike '*SkillScript.Tests.ps1'
        }
    }

    Context 'Focused plugin skill internal discovery' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"

            $testRoot = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testRoot -Force | Out-Null

            $skillDir = Join-Path $script:TempDir 'plugins/planning/skills/skill1'
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'tests') -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $skillDir 'tests/DeepSkillScript.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('plugins/planning/skills/skill1/scripts/DeepSkillScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Discovers test files below a flat focused-plugin skill' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir 'plugins/*/skills')
            $result.HasChanges | Should -BeTrue
            $result.TestPaths | Should -HaveCount 1
            $result.TestPaths[0] | Should -BeLike '*DeepSkillScript.Tests.ps1'
        }
    }

    Context 'No skills directory handles gracefully' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScript.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/MyScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Works when skills directory does not exist' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
            $result.HasChanges | Should -BeTrue
            $result.TestPaths | Should -HaveCount 1
        }
    }

    Context 'Deduplication of discovered test paths' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'Shared.Tests.ps1') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/Shared.ps1', 'scripts/extension/Shared.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Returns unique test paths only' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests') -SkillsRoot (Join-Path $script:TempDir 'nonexistent/skills')
            $result.TestPaths | Should -HaveCount 1
        }
    }

    Context 'Git diff failure' {
        BeforeEach {
            Mock git {
                $global:LASTEXITCODE = 128
                return 'fatal: bad object'
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        It 'Returns no changes when git diff fails' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main'
            $result.HasChanges | Should -BeFalse
            $result.TestPaths | Should -BeNullOrEmpty
        }
    }

    Context 'Script guard execution' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testDir = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testDir -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $testDir 'MyScript.Tests.ps1') -Force | Out-Null

            $script:EnvFile = Join-Path $script:TempDir 'github_env'
            New-Item -ItemType File -Path $script:EnvFile -Force | Out-Null
            $env:GITHUB_ENV = $script:EnvFile
            $env:GITHUB_ACTIONS = 'true'

            Mock git {
                $global:LASTEXITCODE = 0
                return @('scripts/linting/MyScript.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            $env:GITHUB_ENV = $null
            $env:GITHUB_ACTIONS = $null
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Throws when BaseBranch is not provided' {
            { & $script:ScriptPath } | Should -Throw '*BaseBranch*'
        }

        It 'Writes HAS_CHANGES to GITHUB_ENV' {
            & $script:ScriptPath -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests') -SkillsRoot (Join-Path $script:TempDir 'nonexistent')
            $content = Get-Content $script:EnvFile -Raw
            $content | Should -Match 'HAS_CHANGES'
            $content | Should -Match 'True'
        }

        It 'Writes TEST_PATHS to GITHUB_ENV' {
            & $script:ScriptPath -BaseBranch 'main' -TestRoot (Join-Path $script:TempDir 'scripts/tests') -SkillsRoot (Join-Path $script:TempDir 'nonexistent')
            $content = Get-Content $script:EnvFile -Raw
            $content | Should -Match 'TEST_PATHS'
        }
    }

    Context 'Recursive plugin skill discovery and subtree exclusions' {
        BeforeEach {
            $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "pester-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
            $testRoot = Join-Path $script:TempDir 'scripts/tests'
            New-Item -ItemType Directory -Path $testRoot -Force | Out-Null

            $nestedTests = Join-Path $script:TempDir 'plugins/planning/skills/presentation-media-production/scripts/video/tests'
            New-Item -ItemType Directory -Path $nestedTests -Force | Out-Null
            New-Item -ItemType File -Path (Join-Path $nestedTests 'Invoke-AssembleVideo.Tests.ps1') -Force | Out-Null

            foreach ($excluded in @('node_modules', '.venv', '.pytest_cache', '.ruff_cache', '__pycache__', 'Fixtures', 'fixtures')) {
                $excludedDir = Join-Path $script:TempDir "plugins/planning/skills/presentation-media-production/$excluded"
                New-Item -ItemType Directory -Path $excludedDir -Force | Out-Null
                New-Item -ItemType File -Path (Join-Path $excludedDir 'Invoke-AssembleVideo.Tests.ps1') -Force | Out-Null
            }

            Mock git {
                $global:LASTEXITCODE = 0
                return @('plugins/planning/skills/presentation-media-production/scripts/video/scripts/Invoke-AssembleVideo.ps1')
            } -ParameterFilter { $args[0] -eq 'diff' }
        }

        AfterEach {
            Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        It 'Discovers nested skill test suites under plugin skills and excludes dependency, cache, and fixture trees' {
            $result = Get-ChangedTestFilesCore -BaseBranch 'main' `
                -TestRoot (Join-Path $script:TempDir 'scripts/tests') `
                -SkillsRoot @(
                    (Join-Path $script:TempDir '.github/skills'),
                    (Join-Path $script:TempDir 'plugins/*/skills')
                )
            $result.HasChanges | Should -BeTrue
            $result.TestPaths | Should -HaveCount 1
            $result.TestPaths[0] | Should -BeLike '*scripts*video*tests*Invoke-AssembleVideo.Tests.ps1'
        }
    }
}
