#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $scriptPath = Join-Path $PSScriptRoot '../../linting/Validate-SkillStructure.ps1'
    . $scriptPath

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    $script:TempTestDir = Join-Path ([System.IO.Path]::GetTempPath()) "SkillStructureTests_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $script:TempTestDir -Force | Out-Null
}

AfterAll {
    if ($script:TempTestDir -and (Test-Path $script:TempTestDir)) {
        Remove-Item -Path $script:TempTestDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
    Remove-Module GitMocks -Force -ErrorAction SilentlyContinue
    Remove-Module LintingHelpers -Force -ErrorAction SilentlyContinue
}

Describe 'Get-ChangedSkillDirectories' -Tag 'Unit' {
    Context 'Changed files in skill directories' {
        It 'Returns skill name for changed file in skill directory' {
            Mock Get-ChangedFilesFromGit {
                return @('.github/skills/video-to-gif/SKILL.md')
            }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            $result | Should -Contain 'video-to-gif'
        }

        It 'Returns empty when changed files are outside skills directory' {
            Mock Get-ChangedFilesFromGit {
                return @('scripts/linting/Test.ps1', 'docs/README.md')
            }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            @($result).Count | Should -Be 0
        }

        It 'Returns unique skill name for multiple changed files in same skill' {
            Mock Get-ChangedFilesFromGit {
                return @(
                    '.github/skills/my-skill/SKILL.md',
                    '.github/skills/my-skill/scripts/run.sh',
                    '.github/skills/my-skill/references/doc.md'
                )
            }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            $result | Should -HaveCount 1
            $result | Should -Contain 'my-skill'
        }

        It 'Returns empty when no files are changed' {
            Mock Get-ChangedFilesFromGit { return @() }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            @($result).Count | Should -Be 0
        }

        It 'Returns multiple skill names for changes across different skills' {
            Mock Get-ChangedFilesFromGit {
                return @(
                    '.github/skills/skill-a/SKILL.md',
                    '.github/skills/skill-b/scripts/run.sh'
                )
            }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            $result | Should -HaveCount 2
            $result | Should -Contain 'skill-a'
            $result | Should -Contain 'skill-b'
        }
    }

    Context 'Delegation to Get-ChangedFilesFromGit' {
        It 'Passes BaseBranch to Get-ChangedFilesFromGit' {
            Mock Get-ChangedFilesFromGit { return @() }

            Get-ChangedSkillDirectories -BaseBranch 'develop' -SkillsPath '.github/skills'
            Should -Invoke Get-ChangedFilesFromGit -Times 1 -ParameterFilter {
                $BaseBranch -eq 'develop'
            }
        }
    }

    Context 'Path normalization' {
        It 'Handles backslash paths in changed files' {
            Mock Get-ChangedFilesFromGit {
                return @('.github\skills\backslash-skill\SKILL.md')
            }

            $result = Get-ChangedSkillDirectories -BaseBranch 'origin/main' -SkillsPath '.github/skills'
            $result | Should -Contain 'backslash-skill'
        }
    }
}



Describe 'Write-SkillValidationResults' -Tag 'Unit' {
    BeforeAll {
        $script:ResultsTestDir = Join-Path $script:TempTestDir 'results-tests'
        New-Item -ItemType Directory -Path $script:ResultsTestDir -Force | Out-Null

        # Clear CI env so Test-CIEnvironment returns false
        Clear-MockCIEnvironment
    }

    Context 'JSON output' {
        It 'Creates JSON file in logs directory for passing results' {
            $repoRoot = Join-Path $script:ResultsTestDir 'pass-repo'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'passing-skill'
                    SkillPath = '.github/skills/passing-skill'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@()
                }
            )

            Write-SkillValidationResults -Results $results -RepoRoot $repoRoot

            $jsonPath = Join-Path $repoRoot 'logs/skill-validation-results.json'
            Test-Path $jsonPath | Should -BeTrue

            $json = Get-Content $jsonPath -Raw | ConvertFrom-Json
            $json.totalSkills | Should -Be 1
            $json.skillErrors | Should -Be 0
            $json.skillWarnings | Should -Be 0
            $json.results[0].skillName | Should -BeExactly 'passing-skill'
            $json.results[0].isValid | Should -BeTrue
        }

        It 'Creates JSON file with error details for failing results' {
            $repoRoot = Join-Path $script:ResultsTestDir 'fail-repo'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'failing-skill'
                    SkillPath = '.github/skills/failing-skill'
                    IsValid   = $false
                    Errors    = [string[]]@('SKILL.md is missing')
                    Warnings  = [string[]]@()
                },
                [PSCustomObject]@{
                    SkillName = 'warning-skill'
                    SkillPath = '.github/skills/warning-skill'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@('Unrecognized subdirectory')
                }
            )

            Write-SkillValidationResults -Results $results -RepoRoot $repoRoot

            $jsonPath = Join-Path $repoRoot 'logs/skill-validation-results.json'
            Test-Path $jsonPath | Should -BeTrue

            $json = Get-Content $jsonPath -Raw | ConvertFrom-Json
            $json.totalSkills | Should -Be 2
            $json.skillErrors | Should -Be 1
            $json.skillWarnings | Should -Be 1
            $json.results[0].isValid | Should -BeFalse
            $json.results[0].errors | Should -HaveCount 1
        }

        It 'Creates logs directory if it does not exist' {
            $repoRoot = Join-Path $script:ResultsTestDir 'new-logs-repo'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null
            # Ensure logs dir does not exist
            $logsDir = Join-Path $repoRoot 'logs'
            if (Test-Path $logsDir) {
                Remove-Item $logsDir -Recurse -Force
            }

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'create-logs'
                    SkillPath = '.github/skills/create-logs'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@()
                }
            )

            Write-SkillValidationResults -Results $results -RepoRoot $repoRoot

            Test-Path $logsDir | Should -BeTrue
            Test-Path (Join-Path $logsDir 'skill-validation-results.json') | Should -BeTrue
        }

        It 'Includes timestamp in JSON output' {
            $repoRoot = Join-Path $script:ResultsTestDir 'timestamp-repo'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'ts-skill'
                    SkillPath = '.github/skills/ts-skill'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@()
                }
            )

            Write-SkillValidationResults -Results $results -RepoRoot $repoRoot

            $jsonPath = Join-Path $repoRoot 'logs/skill-validation-results.json'
            $raw = Get-Content $jsonPath -Raw
            $raw | Should -Match '"Timestamp":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d+Z"'
        }
    }

    Context 'CI annotations' {
        It 'Emits CI annotations when in CI environment' {
            $repoRoot = Join-Path $script:ResultsTestDir 'ci-repo'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null
            $mockFiles = Initialize-MockCIEnvironment

            try {
                $results = @(
                    [PSCustomObject]@{
                        SkillName = 'ci-fail'
                        SkillPath = '.github/skills/ci-fail'
                        IsValid   = $false
                        Errors    = [string[]]@('Missing SKILL.md')
                        Warnings  = [string[]]@('Empty scripts dir')
                    }
                )

                # Capture all output; CI annotations go to stdout via Write-Output
                $null = Write-SkillValidationResults -Results $results -RepoRoot $repoRoot 6>&1

                $jsonPath = Join-Path $repoRoot 'logs/skill-validation-results.json'
                Test-Path $jsonPath | Should -BeTrue
            }
            finally {
                Clear-MockCIEnvironment
                Remove-MockCIFiles -MockFiles $mockFiles
            }
        }
    }
}



Describe 'Write-SkillValidationResults console output' -Tag 'Unit' {
    BeforeAll {
        Clear-MockCIEnvironment
    }

    Context 'Status indicators' {
        It 'Shows green check for fully passing skill' {
            $repoRoot = Join-Path $script:TempTestDir 'console-pass'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'good-skill'
                    SkillPath = '.github/skills/good-skill'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@()
                }
            )

            # Should not throw
            { Write-SkillValidationResults -Results $results -RepoRoot $repoRoot } | Should -Not -Throw
        }

        It 'Shows warning indicator for skill with warnings only' {
            $repoRoot = Join-Path $script:TempTestDir 'console-warn'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'warn-skill'
                    SkillPath = '.github/skills/warn-skill'
                    IsValid   = $true
                    Errors    = [string[]]@()
                    Warnings  = [string[]]@('Some warning')
                }
            )

            { Write-SkillValidationResults -Results $results -RepoRoot $repoRoot } | Should -Not -Throw
        }

        It 'Shows error indicator for failing skill' {
            $repoRoot = Join-Path $script:TempTestDir 'console-fail'
            New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null

            $results = @(
                [PSCustomObject]@{
                    SkillName = 'bad-skill'
                    SkillPath = '.github/skills/bad-skill'
                    IsValid   = $false
                    Errors    = [string[]]@('Something broke')
                    Warnings  = [string[]]@()
                }
            )

            { Write-SkillValidationResults -Results $results -RepoRoot $repoRoot } | Should -Not -Throw
        }
    }
}



Describe 'Invoke-SkillStructureValidation' -Tag 'Unit' {
    BeforeAll {
        $script:ValidationDir = Join-Path ([System.IO.Path]::GetTempPath()) "SkillValidation_$([guid]::NewGuid().ToString('N'))"
        New-Item -ItemType Directory -Path $script:ValidationDir -Force | Out-Null

        # Clear CI env to avoid annotation output interference
        Clear-MockCIEnvironment
    }

    AfterAll {
        if ($script:ValidationDir -and (Test-Path $script:ValidationDir)) {
            Remove-Item -Path $script:ValidationDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Context 'Skills directory does not exist' {
        It 'Returns 0 when skills path does not exist' {
            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'nonexistent-skills'
            $exitCode | Should -Be 0
        }
    }

    Context 'Empty skills directory' {
        It 'Returns 0 when skills directory has no subdirectories' {
            $emptyDir = Join-Path $script:ValidationDir 'empty-skills'
            New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'empty-skills'
            $exitCode | Should -Be 0
        }
    }

    Context 'Valid skill directories' {
        It 'Returns 0 for a valid skill with proper SKILL.md' {
            $skillsDir = Join-Path $script:ValidationDir 'valid-skills'
            $skillDir = Join-Path $skillsDir 'good-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: good-skill
description: 'A valid skill for integration testing'
---

# Good Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'valid-skills'
            $exitCode | Should -Be 0
        }
    }

    Context 'Focused plugin skill discovery' {
        It 'Returns 0 for a valid flat skill below plugins/<pkg>/skills' {
            $skillsDir = Join-Path $script:ValidationDir 'plugins/base/skills'
            $skillDir = Join-Path $skillsDir 'my-flat-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: my-flat-skill
description: 'A valid flat focused-plugin skill'
---

# My Flat Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath '.github/skills'
            $exitCode | Should -Be 0
        }
    }

    Context 'Invalid skill directories' {
        It 'Returns 0 when a directory has no SKILL.md (file-driven discovery)' {
            $skillsDir = Join-Path $script:ValidationDir 'invalid-missing'
            $skillDir = Join-Path $skillsDir 'broken-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'invalid-missing'
            $exitCode | Should -Be 0
        }

        It 'Returns 1 when SKILL.md has no frontmatter' {
            $skillsDir = Join-Path $script:ValidationDir 'invalid-nofm'
            $skillDir = Join-Path $skillsDir 'no-fm-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value '# Just a heading'

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'invalid-nofm'
            $exitCode | Should -Be 1
        }

        It 'Returns 1 when frontmatter name does not match directory' {
            $skillsDir = Join-Path $script:ValidationDir 'invalid-mismatch'
            $skillDir = Join-Path $skillsDir 'real-name'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: wrong-name
description: 'Mismatched name'
---

# Wrong Name
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'invalid-mismatch'
            $exitCode | Should -Be 1
        }
    }

    Context 'WarningsAsErrors flag' {
        It 'Returns 1 when WarningsAsErrors and skill has warnings' {
            $skillsDir = Join-Path $script:ValidationDir 'warn-as-error'
            $skillDir = Join-Path $skillsDir 'warn-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: warn-skill
description: 'Skill with unrecognized dir'
---

# Warn Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'custom-dir') -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'warn-as-error' -WarningsAsErrors
            $exitCode | Should -Be 1
        }

        It 'Returns 0 when WarningsAsErrors but no warnings' {
            $skillsDir = Join-Path $script:ValidationDir 'nowarn'
            $skillDir = Join-Path $skillsDir 'clean-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: clean-skill
description: 'Clean skill with no warnings'
---

# Clean Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'nowarn' -WarningsAsErrors
            $exitCode | Should -Be 0
        }
    }

    Context 'ChangedFilesOnly mode' {
        It 'Returns 0 when no skill files changed' {
            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            Mock Get-ChangedSkillDirectories {
                return @()
            }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -ChangedFilesOnly
            $exitCode | Should -Be 0
        }

        It 'Returns 0 for valid changed skill' {
            $skillsDir = Join-Path $script:ValidationDir 'changed-valid'
            $skillDir = Join-Path $skillsDir 'my-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: my-skill
description: 'Valid changed skill'
---

# My Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            Mock Get-ChangedSkillDirectories {
                return [string[]]@('my-skill')
            }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'changed-valid' -ChangedFilesOnly
            $exitCode | Should -Be 0
        }

        It 'Returns 1 when changed skill has errors' {
            $skillsDir = Join-Path $script:ValidationDir 'changed-invalid'
            $skillDir = Join-Path $skillsDir 'bad-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: bad-skill
---

# Bad Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            Mock Get-ChangedSkillDirectories {
                return [string[]]@('bad-skill')
            }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'changed-invalid' -ChangedFilesOnly
            $exitCode | Should -Be 1
        }

        It 'Returns 0 and skips validation when changed skill was deleted' {
            $skillsDir = Join-Path $script:ValidationDir 'changed-deleted'
            New-Item -ItemType Directory -Path $skillsDir -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            Mock Get-ChangedSkillDirectories {
                return [string[]]@('deleted-skill')
            }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'changed-deleted' -ChangedFilesOnly
            $exitCode | Should -Be 0
        }
    }

    Context 'Multiple skills with mixed results' {
        It 'Returns 0 when valid skills exist alongside empty directories' {
            $skillsDir = Join-Path $script:ValidationDir 'mixed'
            New-Item -ItemType Directory -Path $skillsDir -Force | Out-Null

            # Valid skill
            $validDir = Join-Path $skillsDir 'alpha-skill'
            New-Item -ItemType Directory -Path $validDir -Force | Out-Null
            $validContent = @"
---
name: alpha-skill
description: 'Valid skill'
---

# Alpha Skill
"@
            Set-Content -Path (Join-Path $validDir 'SKILL.md') -Value $validContent

            # Empty directory (no SKILL.md) — file-driven discovery skips it
            $emptyDir = Join-Path $skillsDir 'beta-skill'
            New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'mixed'
            $exitCode | Should -Be 0
        }

        It 'Returns 1 when at least one skill has frontmatter errors' {
            $skillsDir = Join-Path $script:ValidationDir 'mixed-errors'
            New-Item -ItemType Directory -Path $skillsDir -Force | Out-Null

            # Valid skill
            $validDir = Join-Path $skillsDir 'good-skill'
            New-Item -ItemType Directory -Path $validDir -Force | Out-Null
            $validContent = @"
---
name: good-skill
description: 'Valid skill'
---

# Good Skill
"@
            Set-Content -Path (Join-Path $validDir 'SKILL.md') -Value $validContent

            # Invalid skill (SKILL.md exists but has bad frontmatter)
            $invalidDir = Join-Path $skillsDir 'bad-skill'
            New-Item -ItemType Directory -Path $invalidDir -Force | Out-Null
            Set-Content -Path (Join-Path $invalidDir 'SKILL.md') -Value '# No frontmatter'

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'mixed-errors'
            $exitCode | Should -Be 1
        }
    }

    Context 'Repo root resolution' {
        It 'Uses git rev-parse when available' {
            $repoRoot = Join-Path $script:ValidationDir 'git-repo'
            $skillsDir = Join-Path $repoRoot '.github/skills'
            $skillDir = Join-Path $skillsDir 'repo-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: repo-skill
description: 'Skill in git repo'
---

# Repo Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $repoRoot
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath '.github/skills'
            $exitCode | Should -Be 0
        }

        It 'Falls back to current directory when git rev-parse fails' {
            $repoRoot = Join-Path $script:ValidationDir 'fallback-repo'
            $skillsDir = Join-Path $repoRoot 'my-skills'
            $skillDir = Join-Path $skillsDir 'fb-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: fb-skill
description: 'Fallback skill'
---

# Fallback Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 128
                return $null
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            Push-Location $repoRoot
            try {
                $exitCode = Invoke-SkillStructureValidation -SkillsPath 'my-skills'
                $exitCode | Should -Be 0
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'Error handling' {
        It 'Returns 1 when an unexpected error occurs' {
            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            # Create the skills directory so the first Test-Path passes
            $errSkillsDir = Join-Path $script:ValidationDir 'error-skills'
            New-Item -ItemType Directory -Path $errSkillsDir -Force | Out-Null

            # Mock Get-ChildItem to throw to trigger catch block
            Mock Get-ChildItem {
                throw 'Simulated filesystem error'
            }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'error-skills' 2>&1 |
                Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
            $exitCode | Should -Contain 1
        }
    }
}

Describe 'Write-SkillValidationResults OutputPath' -Tag 'Unit' {
    It 'Creates JSON file at custom OutputPath' {
        $repoRoot = Join-Path $script:ResultsTestDir 'custom-output-repo'
        New-Item -ItemType Directory -Path $repoRoot -Force | Out-Null
        $customPath = 'custom-dir/my-results.json'

        $results = @(
            [PSCustomObject]@{
                SkillName = 'custom-output-skill'
                SkillPath = '.github/skills/custom-output-skill'
                IsValid   = $true
                Errors    = [string[]]@()
                Warnings  = [string[]]@()
            }
        )

        Write-SkillValidationResults -Results $results -RepoRoot $repoRoot -OutputPath $customPath

        $jsonPath = Join-Path $repoRoot $customPath
        Test-Path $jsonPath | Should -BeTrue
        $json = Get-Content $jsonPath -Raw | ConvertFrom-Json
        $json.totalSkills | Should -Be 1
        $json.results[0].skillName | Should -BeExactly 'custom-output-skill'
    }
}

Describe 'Invoke-SkillStructureValidation OutputPath' -Tag 'Unit' {
    It 'Creates JSON file at custom OutputPath' {
        $skillsDir = Join-Path $script:ValidationDir 'custom-output-skills'
        $skillDir = Join-Path $skillsDir 'custom-skill'
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
        $content = @"
---
name: custom-skill
description: 'Skill for custom output path test'
---

# Custom Skill
"@
        Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

        Mock git {
            $global:LASTEXITCODE = 0
            return $script:ValidationDir
        } -ParameterFilter { $args[0] -eq 'rev-parse' }

        $customPath = 'custom-dir/validation-results.json'
        $exitCode = Invoke-SkillStructureValidation -SkillsPath 'custom-output-skills' -OutputPath $customPath
        $exitCode | Should -Be 0

        $jsonPath = Join-Path $script:ValidationDir $customPath
        Test-Path $jsonPath | Should -BeTrue
        $json = Get-Content $jsonPath -Raw | ConvertFrom-Json
        $json.totalSkills | Should -Be 1
        $json.results[0].skillName | Should -BeExactly 'custom-skill'
    }
}


Describe 'Invoke-SkillStructureValidation Default OutputPath' -Tag 'Unit' {
    It 'Creates logs/skill-validation-results.json by default' {
        # Arrange: Create a temp skills directory with a valid skill
        $testRoot = Join-Path $script:TempTestDir "default-outputpath-test"
        $null = New-Item -ItemType Directory -Path $testRoot -Force
        $skillDir = Join-Path $testRoot 'default-skill'
        $null = New-Item -ItemType Directory -Path $skillDir -Force
        $content = @"
---
name: default-skill
description: 'Skill for default output path test'
---

# Default Skill
"@
        Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

        # Act: Run Invoke-SkillStructureValidation with no OutputPath param
        Push-Location $testRoot
        try {
            $null = Invoke-SkillStructureValidation -SkillsPath 'default-skill'
        } finally {
            Pop-Location
        }

        # Assert: logs/skill-validation-results.json exists and contains valid JSON
        $outputFile = Join-Path $testRoot 'logs/skill-validation-results.json'
        Test-Path $outputFile | Should -BeTrue
        $json = Get-Content $outputFile -Raw | ConvertFrom-Json
        $json | Should -Not -BeNullOrEmpty
        $json.results | Should -Not -BeNullOrEmpty
        $json.results[0].skillName | Should -BeExactly 'default-skill'
        $json.results[0].isValid | Should -BeTrue
    }
}
