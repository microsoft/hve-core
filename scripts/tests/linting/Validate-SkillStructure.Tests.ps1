# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

#Requires -Modules Pester

BeforeAll {
    # Dot-source the main script
    $scriptPath = Join-Path $PSScriptRoot '../../linting/Validate-SkillStructure.ps1'
    . $scriptPath

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    # Temp directory for test isolation
    $script:TempTestDir = Join-Path ([System.IO.Path]::GetTempPath()) "SkillStructureTests_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $script:TempTestDir -Force | Out-Null

    function New-TestSkillDirectory {
        param(
            [string]$SkillName,
            [string]$FrontmatterContent,
            [switch]$NoSkillMd,
            [switch]$WithScriptsDir,
            [switch]$WithEmptyScriptsDir,
            [switch]$WithUnrecognizedDir,
            [switch]$WithPyprojectToml,
            [switch]$WithoutUvLock,
            [switch]$WithPythonScripts,
            [string]$WithPythonPackageDir,
            [string[]]$OptionalDirs = @()
        )

        $skillDir = Join-Path $script:TempTestDir $SkillName
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null

        if (-not $NoSkillMd) {
            $skillMdPath = Join-Path $skillDir 'SKILL.md'
            if ($FrontmatterContent) {
                Set-Content -Path $skillMdPath -Value $FrontmatterContent
            }
            else {
                Set-Content -Path $skillMdPath -Value '# Test Skill'
            }
        }

        if ($WithScriptsDir) {
            $scriptsDir = Join-Path $skillDir 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Set-Content -Path (Join-Path $scriptsDir 'test.sh') -Value '#!/bin/bash'
        }

        if ($WithEmptyScriptsDir) {
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
        }

        if ($WithUnrecognizedDir) {
            New-Item -ItemType Directory -Path (Join-Path $skillDir 'random-dir') -Force | Out-Null
        }

        if ($WithPyprojectToml) {
            Set-Content -Path (Join-Path $skillDir 'pyproject.toml') -Value @"
[project]
name = "test-python-skill"
version = "0.0.0"
requires-python = ">=3.11"

[dependency-groups]
dev = ["ruff", "pytest"]

[tool.ruff]
line-length = 88
target-version = "py311"

[tool.ruff.lint]
select = ["E", "F", "I", "W"]
"@
            if (-not $WithoutUvLock) {
                Set-Content -Path (Join-Path $skillDir 'uv.lock') -Value 'version = 1'
            }
        }

        if ($WithPythonScripts) {
            $scriptsDir = Join-Path $skillDir 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Set-Content -Path (Join-Path $scriptsDir 'main.py') -Value '# Python script'
        }

        if ($WithPythonPackageDir) {
            $pkgDir = Join-Path $skillDir $WithPythonPackageDir
            New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null
            Set-Content -Path (Join-Path $pkgDir '__init__.py') -Value '# Package init'
        }

        foreach ($dir in $OptionalDirs) {
            New-Item -ItemType Directory -Path (Join-Path $skillDir $dir) -Force | Out-Null
        }

        return Get-Item $skillDir
    }
}

AfterAll {
    if ($script:TempTestDir -and (Test-Path $script:TempTestDir)) {
        Remove-Item -Path $script:TempTestDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
    Remove-Module GitMocks -Force -ErrorAction SilentlyContinue
    Remove-Module LintingHelpers -Force -ErrorAction SilentlyContinue
}

#region Get-SkillFrontmatter Tests

Describe 'Get-SkillFrontmatter' -Tag 'Unit' {
    Context 'Valid frontmatter' {
        It 'Returns hashtable for valid frontmatter with name and description' {
            $content = @"
---
name: test-skill
description: A test skill for validation
---

# Test Skill
"@
            $filePath = Join-Path $script:TempTestDir 'valid-fm.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -Not -BeNullOrEmpty
            $result | Should -BeOfType [hashtable]
            $result['name'] | Should -BeExactly 'test-skill'
            $result['description'] | Should -BeExactly 'A test skill for validation'
        }

        It 'Strips single-quoted values correctly' {
            $content = @"
---
name: 'my-skill'
description: 'A skill with single quotes'
---

# Skill
"@
            $filePath = Join-Path $script:TempTestDir 'single-quoted.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['name'] | Should -BeExactly 'my-skill'
            $result['description'] | Should -BeExactly 'A skill with single quotes'
        }

        It 'Strips double-quoted values correctly' {
            $content = @"
---
name: "double-skill"
description: "A skill with double quotes"
---

# Skill
"@
            $filePath = Join-Path $script:TempTestDir 'double-quoted.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['name'] | Should -BeExactly 'double-skill'
            $result['description'] | Should -BeExactly 'A skill with double quotes'
        }

        It 'Returns all fields including optional ones' {
            $content = @"
---
name: advanced-skill
description: An advanced skill
user-invocable: true
disable-model-invocation: true
argument-hint: provide a URL
---

# Advanced Skill
"@
            $filePath = Join-Path $script:TempTestDir 'optional-fields.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['name'] | Should -BeExactly 'advanced-skill'
            $result['description'] | Should -BeExactly 'An advanced skill'
            $result['user-invocable'] | Should -BeTrue
            $result['disable-model-invocation'] | Should -BeTrue
            $result['argument-hint'] | Should -BeExactly 'provide a URL'
        }

        It 'Parses boolean values natively through YAML parsing' {
            $content = @"
---
name: bool-skill
description: Skill with booleans
user-invocable: false
disable-model-invocation: true
---

# Bool Skill
"@
            $filePath = Join-Path $script:TempTestDir 'bool-values.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['user-invocable'] | Should -BeOfType [bool]
            $result['user-invocable'] | Should -BeFalse
            $result['disable-model-invocation'] | Should -BeOfType [bool]
            $result['disable-model-invocation'] | Should -BeTrue
        }

        It 'Parses multi-line folded and literal descriptions' {
            $foldedPath = Join-Path $script:TempTestDir 'multiline-folded.md'
            Set-Content -Path $foldedPath -Value @"
---
name: multiline-skill
description: >
  A skill whose description spans
  multiple folded lines.
disable-model-invocation: true
---

# Multiline Skill
"@
            $folded = Get-SkillFrontmatter -Path $foldedPath
            $folded | Should -Not -BeNullOrEmpty
            $folded['name'] | Should -BeExactly 'multiline-skill'
            $folded['description'] | Should -Match 'spans multiple folded lines\.'
            $folded['disable-model-invocation'] | Should -BeTrue

            $literalPath = Join-Path $script:TempTestDir 'multiline-literal.md'
            Set-Content -Path $literalPath -Value @"
---
name: literal-skill
description: |
  First line of description.
  Second line of description.
---

# Literal Skill
"@
            $literal = Get-SkillFrontmatter -Path $literalPath
            $literal | Should -Not -BeNullOrEmpty
            $literal['description'] | Should -Match 'First line of description\.'
            $literal['description'] | Should -Match 'Second line of description\.'
        }

    }

    Context 'Invalid or missing frontmatter' {
        It 'Returns null for plain markdown without frontmatter' {
            $content = @"
# Just a Heading

Some content without frontmatter.
"@
            $filePath = Join-Path $script:TempTestDir 'no-frontmatter.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -BeNullOrEmpty
        }

        It 'Returns null for malformed frontmatter (missing closing ---)' {
            $content = @"
---
name: broken-skill
description: Missing closing delimiter

# Some content
"@
            $filePath = Join-Path $script:TempTestDir 'malformed-fm.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -BeNullOrEmpty
        }

        It 'Returns null for empty file' {
            $filePath = Join-Path $script:TempTestDir 'empty.md'
            Set-Content -Path $filePath -Value ''

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -BeNullOrEmpty
        }

        It 'Returns null when file does not exist' {
            $filePath = Join-Path $script:TempTestDir 'nonexistent-file.md'

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -BeNullOrEmpty
        }

        It 'Returns null for frontmatter block with no valid key-value pairs' {
            $content = @"
---
   just some random text
   no key value pairs here
---

# Content
"@
            $filePath = Join-Path $script:TempTestDir 'no-kv-pairs.md'
            Set-Content -Path $filePath -Value $content

            $result = Get-SkillFrontmatter -Path $filePath
            $result | Should -BeNullOrEmpty
        }
    }
}

#endregion

#region Test-SkillDirectory Tests

Describe 'Test-SkillDirectory' -Tag 'Unit' {
    BeforeAll {
        $script:SkillTestDir = Join-Path $script:TempTestDir 'skill-dir-tests'
        New-Item -ItemType Directory -Path $script:SkillTestDir -Force | Out-Null

        # Override TempTestDir for fixture helper within this Describe
        $script:TempTestDir = $script:SkillTestDir
    }

    AfterAll {
        $script:TempTestDir = (Split-Path $script:SkillTestDir -Parent)
    }

    Context 'Valid skill directory' {
        It 'Passes validation with proper SKILL.md and matching name' {
            $frontmatter = @"
---
name: test-skill
description: 'A test skill for validation'
---

# Test Skill
"@
            $dir = New-TestSkillDirectory -SkillName 'test-skill' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
            $result.Warnings | Should -HaveCount 0
            $result.SkillName | Should -BeExactly 'test-skill'
        }

        It 'Passes with valid optional directories and no warnings' {
            $frontmatter = @"
---
name: dirs-skill
description: 'Skill with optional dirs'
---

# Dirs Skill
"@
            $dir = New-TestSkillDirectory -SkillName 'dirs-skill' -FrontmatterContent $frontmatter -OptionalDirs @('scripts', 'references', 'assets', 'examples','tests', 'templates')
            # Add both script types so scripts/ passes validation
            Set-Content -Path (Join-Path $dir.FullName 'scripts/run.sh') -Value '#!/bin/bash'
            Set-Content -Path (Join-Path $dir.FullName 'scripts/run.ps1') -Value 'Write-Host "hello"'

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }
    }

    Context 'Missing SKILL.md' {
        It 'Reports error when SKILL.md is missing' {
            $dir = New-TestSkillDirectory -SkillName 'no-skillmd' -NoSkillMd

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike '*SKILL.md is missing*'
        }
    }

    Context 'Frontmatter issues' {
        It 'Reports error when SKILL.md has no frontmatter' {
            $dir = New-TestSkillDirectory -SkillName 'no-fm-skill'
            # Default content is just "# Test Skill" without frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike '*missing or malformed frontmatter*'
        }

        It 'Reports error when frontmatter is missing name field' {
            $frontmatter = @"
---
description: 'A skill without a name'
---

# No Name
"@
            $dir = New-TestSkillDirectory -SkillName 'missing-name' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain ($result.Errors | Where-Object { $_ -like "*missing required 'name'*" })
        }

        It 'Reports error when frontmatter is missing description field' {
            $frontmatter = @"
---
name: missing-desc
---

# Missing Desc
"@
            $dir = New-TestSkillDirectory -SkillName 'missing-desc' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain ($result.Errors | Where-Object { $_ -like "*missing required 'description'*" })
        }

        It 'Reports error when name does not match directory name' {
            $frontmatter = @"
---
name: wrong-name
description: 'Mismatched name skill'
---

# Wrong Name
"@
            $dir = New-TestSkillDirectory -SkillName 'actual-name' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain ($result.Errors | Where-Object { $_ -like "*does not match directory name*" })
        }

        It 'Reports both errors when name and description are missing' {
            $frontmatter = @"
---
some-other-key: value
---

# Both Missing
"@
            $dir = New-TestSkillDirectory -SkillName 'both-missing' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors.Count | Should -BeGreaterOrEqual 2
            $result.Errors | Where-Object { $_ -like "*missing required 'name'*" } | Should -Not -BeNullOrEmpty
            $result.Errors | Where-Object { $_ -like "*missing required 'description'*" } | Should -Not -BeNullOrEmpty
        }

        It 'Reports error when name is empty string' {
            $frontmatter = @"
---
name: ''
description: 'Has empty name'
---

# Empty Name
"@
            $dir = New-TestSkillDirectory -SkillName 'empty-name' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Where-Object { $_ -like "*missing required 'name'*" } | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Scripts subdirectory checks' {
        It 'Reports error when scripts/ directory is empty (no recognized script files)' {
            $frontmatter = @"
---
name: empty-scripts
description: 'Skill with empty scripts dir'
---

# Empty Scripts
"@
            $dir = New-TestSkillDirectory -SkillName 'empty-scripts' -FrontmatterContent $frontmatter -WithEmptyScriptsDir

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike '*scripts*no recognized script files*'
        }

        It 'Passes when scripts/ contains only .sh file' {
            $frontmatter = @"
---
name: sh-only-scripts
description: 'Skill with sh script only'
---

# SH Only Scripts
"@
            $dir = New-TestSkillDirectory -SkillName 'sh-only-scripts' -FrontmatterContent $frontmatter -WithScriptsDir

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Passes when scripts/ contains only .ps1 file' {
            $frontmatter = @"
---
name: ps1-only-scripts
description: 'Skill with ps1 script only'
---

# PS1 Only Scripts
"@
            $dir = New-TestSkillDirectory -SkillName 'ps1-only-scripts' -FrontmatterContent $frontmatter
            $scriptsDir = Join-Path $dir.FullName 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Set-Content -Path (Join-Path $scriptsDir 'run.ps1') -Value 'Write-Host "hello"'

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Passes when scripts/ contains both .ps1 and .sh files' {
            $frontmatter = @"
---
name: both-scripts
description: 'Skill with both script types'
---

# Both Scripts
"@
            $dir = New-TestSkillDirectory -SkillName 'both-scripts' -FrontmatterContent $frontmatter
            $scriptsDir = Join-Path $dir.FullName 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Set-Content -Path (Join-Path $scriptsDir 'run.ps1') -Value 'Write-Host "hello"'
            Set-Content -Path (Join-Path $scriptsDir 'run.sh') -Value '#!/bin/bash'

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Passes when no scripts/ directory exists (scripts are optional)' {
            $frontmatter = @"
---
name: no-scripts-dir
description: 'Skill without scripts directory'
---

# No Scripts Dir
"@
            $dir = New-TestSkillDirectory -SkillName 'no-scripts-dir' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }
    }

    Context 'Unrecognized subdirectories' {
        It 'Warns about unrecognized subdirectory' {
            $frontmatter = @"
---
name: unrecognized-dir
description: 'Skill with unknown dir'
---

# Unrecognized Dir
"@
            $dir = New-TestSkillDirectory -SkillName 'unrecognized-dir' -FrontmatterContent $frontmatter -WithUnrecognizedDir

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 1
            $result.Warnings[0] | Should -BeLike "*Unrecognized subdirectory 'random-dir'*"
        }

        It 'Does not warn about recognized optional directories' {
            $frontmatter = @"
---
name: recognized-dirs
description: 'Skill with recognized dirs'
---

# Recognized Dirs
"@
            $dir = New-TestSkillDirectory -SkillName 'recognized-dirs' -FrontmatterContent $frontmatter -OptionalDirs @('scripts', 'references', 'assets', 'examples','tests', 'templates')
            # Add both script types so scripts/ passes validation
            Set-Content -Path (Join-Path $dir.FullName 'scripts/run.sh') -Value '#!/bin/bash'
            Set-Content -Path (Join-Path $dir.FullName 'scripts/run.ps1') -Value 'Write-Host "hello"'

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }

        It 'Does not warn about tests/ subdirectory' {
            $frontmatter = @"
---
name: tests-dir-skill
description: 'Skill with co-located tests directory'
---

# Tests Dir Skill
"@
            $dir = New-TestSkillDirectory -SkillName 'tests-dir-skill' -FrontmatterContent $frontmatter -OptionalDirs @('tests')

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }

        It 'Does not warn about templates/ subdirectory' {
            $frontmatter = @"
---
name: templates-dir-skill
description: 'Skill with co-located templates directory'
---

# Templates Dir Skill
"@
            $dir = New-TestSkillDirectory -SkillName 'templates-dir-skill' -FrontmatterContent $frontmatter -OptionalDirs @('templates')

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }

        It 'Does not warn about Python environment directories in Python skills' {
            $frontmatter = @"
---
name: python-env-dirs
description: 'Python skill with environment directories'
---

# Python Env Dirs
"@
            $dir = New-TestSkillDirectory -SkillName 'python-env-dirs' -FrontmatterContent $frontmatter -WithPyprojectToml -OptionalDirs @('.hypothesis', '.pytest_cache', '.ruff_cache', '.venv')

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }

        It 'Still warns about Python environment directories in non-Python skills' {
            $frontmatter = @"
---
name: non-python-env-dir
description: 'Non-Python skill with venv directory'
---

# Non-Python Env Dir
"@
            $dir = New-TestSkillDirectory -SkillName 'non-python-env-dir' -FrontmatterContent $frontmatter -OptionalDirs @('.venv')

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 1
            $result.Warnings[0] | Should -BeLike "*Unrecognized subdirectory '.venv'*"
        }
    }

    Context 'Result object structure' {
        It 'Returns correct SkillPath as relative path' {
            $frontmatter = @"
---
name: path-check
description: 'Path check skill'
---

# Path Check
"@
            $dir = New-TestSkillDirectory -SkillName 'path-check' -FrontmatterContent $frontmatter

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:SkillTestDir
            $result.SkillPath | Should -BeExactly 'path-check'
        }
    }
}

#endregion

#region Get-ChangedSkillDirectories Tests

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

#endregion

#region Write-SkillValidationResults Tests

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

#endregion

#region Console output verification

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

#endregion

#region Invoke-SkillStructureValidation Tests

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

    Context 'Nested collection-based skill directories' {
        It 'Returns 0 for a valid skill nested under a collection-id directory' {
            $skillsDir = Join-Path $script:ValidationDir 'nested-valid'
            $skillDir = Join-Path $skillsDir 'my-collection/my-nested-skill'
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $content = @"
---
name: my-nested-skill
description: 'A valid nested skill under a collection directory'
---

# My Nested Skill
"@
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value $content

            Mock git {
                $global:LASTEXITCODE = 0
                return $script:ValidationDir
            } -ParameterFilter { $args[0] -eq 'rev-parse' }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'nested-valid'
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

Describe 'Node Skill Validation' -Tag 'Unit' {
    BeforeAll {
        $script:NodeTestDir = Join-Path $script:TempTestDir 'node-tests'
        New-Item -ItemType Directory -Path $script:NodeTestDir -Force | Out-Null

        # Override TempTestDir for fixture helper within this Describe
        $script:TempTestDir = $script:NodeTestDir
    }

    AfterAll {
        $script:TempTestDir = (Split-Path $script:NodeTestDir -Parent)
    }

    Context 'Test-NodeSkillConfig' {
        It 'Returns no errors when the skill has no scripts directory' {
            $dir = New-TestSkillDirectory -SkillName 'node-none' -FrontmatterContent @"
---
name: node-none
description: 'no scripts'
---
# Test
"@
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-none'
            $result.Errors | Should -HaveCount 0
        }

        It 'Ignores a scripts directory without .mjs modules' {
            $dir = New-TestSkillDirectory -SkillName 'node-py' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-py
description: 'py scripts'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/main.py') -Value '# py'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-py'
            $result.Errors | Should -HaveCount 0
        }

        It 'Errors when .mjs modules ship without any *.test.mjs' {
            $dir = New-TestSkillDirectory -SkillName 'node-untested' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-untested
description: 'untested node'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-untested'
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike '*unit tests*'
        }

        It 'Errors when a .js module ships without any test' {
            $dir = New-TestSkillDirectory -SkillName 'node-js-untested' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-js-untested
description: 'untested js'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/util.js') -Value 'module.exports = 1;'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-js-untested'
            $result.Errors | Should -HaveCount 1
            $result.Errors[0] | Should -BeLike '*unit tests*'
        }

        It 'Passes a .cjs module with a tests/ .test.cjs' {
            $dir = New-TestSkillDirectory -SkillName 'node-cjs' -OptionalDirs @('scripts', 'tests') -FrontmatterContent @"
---
name: node-cjs
description: 'cjs'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/lib.cjs') -Value 'module.exports = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'tests/lib.test.cjs') -Value 'const assert = require("node:assert");'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-cjs'
            $result.Errors | Should -HaveCount 0
            $result.Warnings | Should -HaveCount 0
        }

        It 'Accepts a .spec.js test as satisfying the requirement' {
            $dir = New-TestSkillDirectory -SkillName 'node-spec' -OptionalDirs @('scripts', 'tests') -FrontmatterContent @"
---
name: node-spec
description: 'spec'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/util.js') -Value 'export const x = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'tests/util.spec.js') -Value 'import assert from "node:assert";'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-spec'
            $result.Errors | Should -HaveCount 0
            $result.Warnings | Should -HaveCount 0
        }

        It 'Warns when a .spec.mjs test is not under tests/' {
            $dir = New-TestSkillDirectory -SkillName 'node-spec-loose' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-spec-loose
description: 'loose spec'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.spec.mjs') -Value 'import assert from "node:assert";'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-spec-loose'
            $result.Errors | Should -HaveCount 0
            $result.Warnings[0] | Should -BeLike '*tests/ directory*'
        }

        It 'Passes when .mjs modules have a tests/ unit test' {
            $dir = New-TestSkillDirectory -SkillName 'node-tested' -OptionalDirs @('scripts', 'tests') -FrontmatterContent @"
---
name: node-tested
description: 'tested node'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'tests/probe.test.mjs') -Value 'import assert from "node:assert";'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-tested'
            $result.Errors | Should -HaveCount 0
            $result.Warnings | Should -HaveCount 0
        }

        It 'Warns when a *.test.mjs exists outside a tests/ directory' {
            $dir = New-TestSkillDirectory -SkillName 'node-loose' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-loose
description: 'loose test'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.test.mjs') -Value 'import assert from "node:assert";'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-loose'
            $result.Errors | Should -HaveCount 0
            $result.Warnings | Should -Not -BeNullOrEmpty
            $result.Warnings[0] | Should -BeLike '*tests/ directory*'
        }

        It 'Ignores a scripts directory containing only test modules' {
            $dir = New-TestSkillDirectory -SkillName 'node-testonly' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-testonly
description: 'test only'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/only.test.mjs') -Value 'import assert from "node:assert";'
            $result = Test-NodeSkillConfig -SkillPath $dir.FullName -RelativePath 'node-testonly'
            $result.Errors | Should -HaveCount 0
        }
    }

    Context 'Test-SkillDirectory integration' {
        It 'Passes a Node skill with .mjs modules and a matching test' {
            $dir = New-TestSkillDirectory -SkillName 'node-skill' -OptionalDirs @('scripts', 'tests') -FrontmatterContent @"
---
name: node-skill
description: 'A node skill'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'tests/probe.test.mjs') -Value 'import assert from "node:assert";'
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:NodeTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Fails a Node skill that ships .mjs modules without tests' {
            $dir = New-TestSkillDirectory -SkillName 'node-skill-untested' -OptionalDirs @('scripts') -FrontmatterContent @"
---
name: node-skill-untested
description: 'A node skill'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/probe.mjs') -Value 'export const x = 1;'
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:NodeTestDir
            $result.IsValid | Should -BeFalse
            ($result.Errors -join "`n") | Should -BeLike '*unit tests*'
        }

        It 'Passes a Node skill with a .cjs module and a .test.cjs test' {
            $dir = New-TestSkillDirectory -SkillName 'node-cjs-skill' -OptionalDirs @('scripts', 'tests') -FrontmatterContent @"
---
name: node-cjs-skill
description: 'A node skill'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/lib.cjs') -Value 'module.exports = 1;'
            Set-Content -Path (Join-Path $dir.FullName 'tests/lib.test.cjs') -Value 'const assert = require("node:assert");'
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:NodeTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }
    }
}

Describe 'Python Skill Validation' -Tag 'Unit' {
    BeforeAll {
        $script:PythonTestDir = Join-Path $script:TempTestDir 'python-tests'
        New-Item -ItemType Directory -Path $script:PythonTestDir -Force | Out-Null

        # Override TempTestDir for fixture helper within this Describe
        $script:TempTestDir = $script:PythonTestDir
    }

    AfterAll {
        $script:TempTestDir = (Split-Path $script:PythonTestDir -Parent)
    }

    Context 'Python skill with scripts directory' {
        It 'Passes validation for Python skill with .py-only scripts directory' {
            $dir = New-TestSkillDirectory -SkillName 'py-only-scripts' -WithPyprojectToml -WithPythonScripts -FrontmatterContent @"
---
name: py-only-scripts
description: 'Test Python skill with .py-only scripts'
---
# Test
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Passes validation for Python skill with hybrid scripts (.py + .ps1 + .sh)' {
            $dir = New-TestSkillDirectory -SkillName 'py-hybrid-scripts' -WithPyprojectToml -WithPythonScripts -WithScriptsDir -FrontmatterContent @"
---
name: py-hybrid-scripts
description: 'Test Python skill with hybrid scripts'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'scripts/helper.ps1') -Value 'Write-Host "hello"'
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Passes validation for Python skill with no scripts directory' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-scripts' -WithPyprojectToml -FrontmatterContent @"
---
name: py-no-scripts
description: 'Test Python skill without scripts dir'
---
# Test
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }
    }

    Context 'Python skill with package directories' {
        It 'Produces no warning for Python package directory with __init__.py' {
            $dir = New-TestSkillDirectory -SkillName 'py-pkg-dir' -WithPyprojectToml -WithPythonPackageDir 'my_utils' -FrontmatterContent @"
---
name: py-pkg-dir
description: 'Test Python skill with package directory'
---
# Test
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -HaveCount 0
        }

        It 'Still warns on unrecognized directory without __init__.py in Python skill' {
            $dir = New-TestSkillDirectory -SkillName 'py-bad-dir' -WithPyprojectToml -WithUnrecognizedDir -FrontmatterContent @"
---
name: py-bad-dir
description: 'Test Python skill with unrecognized dir'
---
# Test
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -Not -BeNullOrEmpty
            $result.Warnings[0] | Should -Match 'Unrecognized subdirectory'
        }
    }

    Context 'Standalone Python script without pyproject.toml' {
        It 'Passes validation when scripts/ contains a recognized .py helper without pyproject.toml' {
            $skillName = 'non-py-with-py-scripts'
            $dir = New-TestSkillDirectory -SkillName $skillName -FrontmatterContent @"
---
name: $skillName
description: 'Skill with standalone Python helper script'
---
# Test
"@
            $scriptsDir = Join-Path $dir.FullName 'scripts'
            New-Item -ItemType Directory -Path $scriptsDir -Force | Out-Null
            Set-Content -Path (Join-Path $scriptsDir 'helper.py') -Value '# helper'
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }
    }

    Context 'pyproject.toml content validation' {
        It 'Errors when pyproject.toml is empty' {
            $dir = New-TestSkillDirectory -SkillName 'py-empty-toml' -FrontmatterContent @"
---
name: py-empty-toml
description: 'Python skill with empty pyproject.toml'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value ''
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain "pyproject.toml is empty in 'py-empty-toml'"
        }

        It 'Errors when pyproject.toml missing [tool.ruff] section' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-ruff' -FrontmatterContent @"
---
name: py-no-ruff
description: 'Python skill without ruff config'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "no-ruff"
version = "0.0.0"
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain "pyproject.toml missing [tool.ruff] section in 'py-no-ruff' (required for lint:py)"
        }

        It 'Warns when pyproject.toml missing [tool.ruff.lint] section' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-ruff-lint' -FrontmatterContent @"
---
name: py-no-ruff-lint
description: 'Python skill without ruff.lint config'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "no-ruff-lint"
version = "0.0.0"

[dependency-groups]
dev = ["ruff"]

[tool.ruff]
line-length = 88
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -Contain "pyproject.toml missing [tool.ruff.lint] section in 'py-no-ruff-lint'"
        }

        It 'Errors when tests/ exists but pyproject.toml missing [tool.pytest] section' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-pytest' -FrontmatterContent @"
---
name: py-no-pytest
description: 'Python skill with tests dir but no pytest config'
---
# Test
"@
            $testsDir = Join-Path $dir.FullName 'tests'
            New-Item -ItemType Directory -Path $testsDir -Force | Out-Null
            Set-Content -Path (Join-Path $testsDir 'test_example.py') -Value '# test'
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "no-pytest"
version = "0.0.0"

[dependency-groups]
dev = ["ruff"]

[tool.ruff]
line-length = 88

[tool.ruff.lint]
select = ["E", "F"]
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain "pyproject.toml missing [tool.pytest.ini_options] section in 'py-no-pytest' (tests/ directory exists)"
        }

        It 'Errors when tests/ exists but [tool.ruff.lint].select missing isort ("I")' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-isort' -FrontmatterContent @"
---
name: py-no-isort
description: 'Python skill with tests dir but missing isort rule'
---
# Test
"@
            $testsDir = Join-Path $dir.FullName 'tests'
            New-Item -ItemType Directory -Path $testsDir -Force | Out-Null
            Set-Content -Path (Join-Path $testsDir 'test_example.py') -Value '# test'
            Set-Content -Path (Join-Path $testsDir 'fuzz_harness.py') -Value '# fuzz'
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "no-isort"
version = "0.0.0"

[dependency-groups]
dev = ["ruff", "pytest"]
fuzz = ["atheris>=3.0"]

[tool.ruff]
line-length = 88

[tool.ruff.lint]
select = ["E", "F", "W"]

[tool.pytest.ini_options]
testpaths = ["tests"]
python_files = ["test_*.py", "fuzz_harness.py"]
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain "pyproject.toml [tool.ruff.lint].select must include 'I' (isort) in 'py-no-isort' (tests/ directory exists)"
        }

        It 'Passes when tests/ exists without optional fuzz_harness.py' {
            $dir = New-TestSkillDirectory -SkillName 'py-tests-no-fuzz' -FrontmatterContent @"
---
name: py-tests-no-fuzz
description: 'Python skill with unit tests and no fuzz harness'
---
# Test
"@
            $testsDir = Join-Path $dir.FullName 'tests'
            New-Item -ItemType Directory -Path $testsDir -Force | Out-Null
            Set-Content -Path (Join-Path $testsDir 'test_example.py') -Value '# test'
            Set-Content -Path (Join-Path $dir.FullName 'uv.lock') -Value '# lock'
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "tests-no-fuzz"
version = "0.0.0"

[dependency-groups]
dev = ["ruff", "pytest"]

[tool.ruff]
line-length = 88

[tool.ruff.lint]
select = ["E", "F", "I"]

[tool.pytest.ini_options]
testpaths = ["tests"]
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Validates nested scripts/<component>/pyproject.toml projects and reports missing ruff or uv.lock' {
            $dir = New-TestSkillDirectory -SkillName 'py-nested-project' -FrontmatterContent @"
---
name: py-nested-project
description: 'Skill with nested Python component projects'
---
# Test
"@
            $componentDir = Join-Path $dir.FullName 'scripts/component'
            New-Item -ItemType Directory -Path (Join-Path $componentDir 'scripts') -Force | Out-Null
            New-Item -ItemType Directory -Path (Join-Path $componentDir 'tests') -Force | Out-Null
            Set-Content -Path (Join-Path $componentDir 'scripts/tool.py') -Value '# tool'
            Set-Content -Path (Join-Path $componentDir 'tests/test_tool.py') -Value '# test'
            Set-Content -Path (Join-Path $componentDir 'pyproject.toml') -Value @"
[project]
name = "nested-component"
version = "0.0.0"
"@

            # Excluded tree pyproject.toml must be ignored
            $venvDir = Join-Path $componentDir '.venv/pkg'
            New-Item -ItemType Directory -Path $venvDir -Force | Out-Null
            Set-Content -Path (Join-Path $venvDir 'pyproject.toml') -Value ''

            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            $result.Errors | Should -Contain "pyproject.toml missing [tool.ruff] section in 'py-nested-project/scripts/component' (required for lint:py)"
            $result.Errors | Should -Contain "pyproject.toml missing [tool.pytest.ini_options] section in 'py-nested-project/scripts/component' (tests/ directory exists)"
            $result.Warnings | Should -Contain "pyproject.toml present without committed uv.lock in 'py-nested-project/scripts/component' (required for Dependabot uv coverage)"
            ($result.Errors | Where-Object { $_ -like '*.venv*' }) | Should -BeNullOrEmpty
        }

        It 'Errors when fuzz_harness.py exists without companion fuzz config' {
            $dir = New-TestSkillDirectory -SkillName 'py-fuzz-missing-config' -FrontmatterContent @"
---
name: py-fuzz-missing-config
description: 'Python skill with fuzz harness missing companion config'
---
# Test
"@
            $testsDir = Join-Path $dir.FullName 'tests'
            New-Item -ItemType Directory -Path $testsDir -Force | Out-Null
            Set-Content -Path (Join-Path $testsDir 'fuzz_harness.py') -Value '# fuzz'
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "fuzz-missing-config"
version = "0.0.0"

[dependency-groups]
dev = ["ruff", "pytest"]

[tool.ruff]
line-length = 88

[tool.ruff.lint]
select = ["E", "F", "I"]

[tool.pytest.ini_options]
testpaths = ["tests"]
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeFalse
            ($result.Errors -join "`n") | Should -Match "missing 'fuzz' dependency group"
            ($result.Errors -join "`n") | Should -Match "fuzz_harness\.py"
        }

        It 'Passes when pyproject.toml has all required sections' {
            $dir = New-TestSkillDirectory -SkillName 'py-complete' -WithPyprojectToml -FrontmatterContent @"
---
name: py-complete
description: 'Python skill with complete pyproject.toml'
---
# Test
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Errors | Should -HaveCount 0
        }

        It 'Warns when ruff not in dev dependencies' {
            $dir = New-TestSkillDirectory -SkillName 'py-no-ruff-dep' -FrontmatterContent @"
---
name: py-no-ruff-dep
description: 'Python skill without ruff in dev deps'
---
# Test
"@
            Set-Content -Path (Join-Path $dir.FullName 'pyproject.toml') -Value @"
[project]
name = "no-ruff-dep"
version = "0.0.0"

[dependency-groups]
dev = ["pytest"]

[tool.ruff]
line-length = 88

[tool.ruff.lint]
select = ["E", "F"]
"@
            $result = Test-SkillDirectory -Directory $dir -RepoRoot $script:PythonTestDir
            $result.IsValid | Should -BeTrue
            $result.Warnings | Should -Contain "pyproject.toml does not list ruff in dev dependencies in 'py-no-ruff-dep'"
        }
    }
}

#endregion

#region OutputPath Parameter Tests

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
#endregion OutputPath Parameter Tests

#region Default OutputPath Parameter Test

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
#endregion Default OutputPath Parameter Test

#region SECURITY.md Structure Tests

Describe 'Test-SecurityModelStructure' -Tag 'Unit' {
    BeforeAll {
        $script:SecModelDir = Join-Path $script:TempTestDir "secmodel_$([guid]::NewGuid().ToString('N'))"
        New-Item -ItemType Directory -Path $script:SecModelDir -Force | Out-Null

        # Variant A (canonical): no umbrella, buckets at H2, STRIDE and Risk Rating at H3.
        $script:VariantA = "# Skill Security Model`n`n## Bucket B1: Example`n`n### Spoofing`n`n* n/a`n`n### Risk Rating`n`n| Threat | Status |`n|--------|--------|`n| x | Mitigated |`n"

        # Variant B (deprecated): umbrella heading, buckets at H3, STRIDE/Risk Rating at H4.
        $script:VariantB = "# Skill Security Model`n`n## Trust Buckets`n`n### Bucket B1: Example`n`n#### Spoofing`n`n* n/a`n`n#### Risk Rating`n`n| Threat | Status |`n|--------|--------|`n| x | Mitigated |`n"

        function New-SecurityModelFile {
            param([string]$Name, [string]$Content)
            $path = Join-Path $script:SecModelDir "$Name.md"
            Set-Content -Path $path -Value $Content -NoNewline
            return $path
        }
    }

    It 'Returns no errors for a Variant A model' {
        $path = New-SecurityModelFile -Name 'good' -Content $script:VariantA
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/good'
        $errors | Should -BeNullOrEmpty
    }

    It 'Flags the deprecated ## Trust Buckets umbrella heading' {
        $content = "# M`n`n## Trust Buckets`n`n## Bucket B1: x`n`n### Spoofing`n`n* n/a`n"
        $path = New-SecurityModelFile -Name 'umbrella' -Content $content
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/umbrella'
        ($errors -join "`n") | Should -Match 'Trust Buckets'
    }

    It 'Flags H3 bucket headings' {
        $content = "# M`n`n### Bucket B1: x`n`n### Spoofing`n`n* n/a`n"
        $path = New-SecurityModelFile -Name 'h3bucket' -Content $content
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/h3bucket'
        ($errors -join "`n") | Should -Match 'H3'
    }

    It 'Flags H4 STRIDE headings' {
        $content = "# M`n`n## Bucket B1: x`n`n#### Spoofing`n`n* n/a`n"
        $path = New-SecurityModelFile -Name 'h4stride' -Content $content
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/h4stride'
        ($errors -join "`n") | Should -Match 'H4'
    }

    It 'Flags H4 Risk Rating headings' {
        $content = "# M`n`n## Bucket B1: x`n`n### Spoofing`n`n* n/a`n`n#### Risk Rating`n"
        $path = New-SecurityModelFile -Name 'h4rr' -Content $content
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/h4rr'
        ($errors -join "`n") | Should -Match 'H4'
    }

    It 'Reports all three violations for a full Variant B model' {
        $path = New-SecurityModelFile -Name 'variantb' -Content $script:VariantB
        $errors = Test-SecurityModelStructure -Path $path -RelativePath 'skills/variantb'
        @($errors).Count | Should -Be 3
    }

    It 'Fails Test-SkillDirectory when a skill ships a Variant B SECURITY.md' {
        $skillDir = Join-Path $script:SecModelDir 'wired-bad'
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
        Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value "---`nname: wired-bad`ndescription: test`n---`n# S"
        Set-Content -Path (Join-Path $skillDir 'SECURITY.md') -Value $script:VariantB -NoNewline
        $result = Test-SkillDirectory -Directory (Get-Item $skillDir) -RepoRoot $script:SecModelDir
        $result.IsValid | Should -BeFalse
        ($result.Errors -join "`n") | Should -Match 'Trust Buckets'
    }

    It 'Passes Test-SkillDirectory when a skill ships a Variant A SECURITY.md' {
        $skillDir = Join-Path $script:SecModelDir 'wired-good'
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
        Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value "---`nname: wired-good`ndescription: test`n---`n# S"
        Set-Content -Path (Join-Path $skillDir 'SECURITY.md') -Value $script:VariantA -NoNewline
        $result = Test-SkillDirectory -Directory (Get-Item $skillDir) -RepoRoot $script:SecModelDir
        ($result.Errors -join "`n") | Should -Not -Match 'SECURITY.md'
    }
}
#endregion SECURITY.md Structure Tests

#region Skill Security Classification Tests

Describe 'Skill security classification' -Tag 'Unit' {
    BeforeAll {
        $script:ClassRoot = Join-Path $script:TempTestDir "classification_$([guid]::NewGuid().ToString('N'))"
        $script:ClassSkillsRoot = Join-Path $script:ClassRoot 'skills'
        New-Item -ItemType Directory -Path $script:ClassSkillsRoot -Force | Out-Null

        function New-ClassifiedSkill {
            param([string]$Key, [switch]$WithScript, [switch]$WithSecurityModel)
            $skillDir = Join-Path $script:ClassSkillsRoot $Key
            New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
            $name = Split-Path -Leaf $Key
            Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value "---`nname: $name`ndescription: test`n---`n# S"
            if ($WithScript) {
                New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
                Set-Content -Path (Join-Path $skillDir 'scripts/run.py') -Value 'print("x")'
            }
            if ($WithSecurityModel) {
                Set-Content -Path (Join-Path $skillDir 'SECURITY.md') -Value "# M`n`n## Bucket B1: x`n`n### Spoofing`n`n* n/a`n"
            }
            return Get-Item $skillDir
        }

        function New-ClassificationFile {
            param([string]$Text)
            $path = Join-Path $script:ClassRoot "classification-$([guid]::NewGuid().ToString('N')).json"
            Set-Content -Path $path -Value $Text -NoNewline
            return $path
        }

        function Invoke-ClassifiedSkillCheck {
            param([System.IO.DirectoryInfo]$Directory, [hashtable]$Entries)
            return Test-SkillDirectory -Directory $Directory -RepoRoot $script:ClassRoot `
                -SecurityClassification $Entries -SkillsRoot $script:ClassSkillsRoot
        }
    }

    It 'Rejects a classification file that is not strictly valid JSON' {
        $path = New-ClassificationFile -Text '{"schemaVersion": 1, "skills": {},}'
        $result = Get-SkillSecurityClassification -Path $path
        ($result.Errors -join "`n") | Should -Match 'not strictly valid JSON'
    }

    It 'Rejects a schemaVersion other than the integer 1' {
        $path = New-ClassificationFile -Text '{"schemaVersion": 2, "skills": {}}'
        $result = Get-SkillSecurityClassification -Path $path
        ($result.Errors -join "`n") | Should -Match 'schemaVersion must be the integer 1'
    }

    It 'Rejects an entry whose status is neither exempt nor pending' {
        $path = New-ClassificationFile -Text '{"schemaVersion": 1, "skills": {"a/b": {"status": "ignored"}}}'
        $result = Get-SkillSecurityClassification -Path $path
        ($result.Errors -join "`n") | Should -Match "status 'ignored'"
        $result.Skills.ContainsKey('a/b') | Should -BeFalse
    }

    It 'Rejects an exempt entry without a reason' {
        $path = New-ClassificationFile -Text '{"schemaVersion": 1, "skills": {"a/b": {"status": "exempt", "reason": " "}}}'
        $result = Get-SkillSecurityClassification -Path $path
        ($result.Errors -join "`n") | Should -Match 'exempt but has no reason'
    }

    It 'Rejects a pending entry without a positive integer issue number' {
        $path = New-ClassificationFile -Text '{"schemaVersion": 1, "skills": {"a/b": {"status": "pending", "issue": "3026"}, "a/c": {"status": "pending"}}}'
        $result = Get-SkillSecurityClassification -Path $path
        @($result.Errors | Where-Object { $_ -match 'pending but has no positive integer issue number' }).Count | Should -Be 2
    }

    It 'Fails a skill that ships scripts without a SECURITY.md or a classification entry' {
        $dir = New-ClassifiedSkill -Key 'pkg/unclassified' -WithScript
        $result = Invoke-ClassifiedSkillCheck -Directory $dir -Entries @{}
        $result.IsValid | Should -BeFalse
        ($result.Errors -join "`n") | Should -Match 'neither a SECURITY.md nor a skill security classification entry'
    }

    It 'Passes a skill that ships scripts and has a SECURITY.md' {
        $dir = New-ClassifiedSkill -Key 'pkg/modeled' -WithScript -WithSecurityModel
        $result = Invoke-ClassifiedSkillCheck -Directory $dir -Entries @{}
        ($result.Errors -join "`n") | Should -Not -Match 'classification'
    }

    It 'Passes a skill that ships scripts and is declared exempt' {
        $dir = New-ClassifiedSkill -Key 'pkg/exempt' -WithScript
        $result = Invoke-ClassifiedSkillCheck -Directory $dir -Entries @{ 'pkg/exempt' = @{ status = 'exempt'; reason = 'stdout only' } }
        ($result.Errors -join "`n") | Should -Not -Match 'classification'
    }

    It 'Passes a skill that ships scripts and has a pending model with an issue' {
        $dir = New-ClassifiedSkill -Key 'pkg/pending' -WithScript
        $result = Invoke-ClassifiedSkillCheck -Directory $dir -Entries @{ 'pkg/pending' = @{ status = 'pending'; issue = 42 } }
        ($result.Errors -join "`n") | Should -Not -Match 'classification'
    }

    It 'Fails a stale entry for a skill that now has a SECURITY.md' {
        $dir = New-ClassifiedSkill -Key 'pkg/stale' -WithScript -WithSecurityModel
        $result = Invoke-ClassifiedSkillCheck -Directory $dir -Entries @{ 'pkg/stale' = @{ status = 'pending'; issue = 42 } }
        $result.IsValid | Should -BeFalse
        ($result.Errors -join "`n") | Should -Match 'still listed as .pending.'
    }

    It 'Fails validation when the classification lists a path that is not a skill' {
        $repoRoot = Join-Path $script:ClassRoot 'repo-nonexistent'
        $skillDir = Join-Path $repoRoot 'skills/pkg/real'
        New-Item -ItemType Directory -Path $skillDir -Force | Out-Null
        Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value "---`nname: real`ndescription: test`n---`n# S"
        Set-Content -Path (Join-Path $repoRoot 'classification.json') -Value '{"schemaVersion": 1, "skills": {"pkg/ghost": {"status": "exempt", "reason": "gone"}}}' -NoNewline
        Mock git {
            $global:LASTEXITCODE = 0
            return $repoRoot
        } -ParameterFilter { $args[0] -eq 'rev-parse' }

        $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -SecurityClassificationPath 'classification.json' -OutputPath 'logs/results.json'

        $exitCode | Should -Be 1
        $json = Get-Content (Join-Path $repoRoot 'logs/results.json') -Raw | ConvertFrom-Json
        ($json.results | Where-Object { $_.skillName -eq 'skill-security-classification' }).errors | Should -Match "'pkg/ghost', which is not a skill directory"
    }

    It 'Fails a missing classification file even when no skill changed' {
        $repoRoot = Join-Path $script:ClassRoot 'repo-missing'
        New-Item -ItemType Directory -Path (Join-Path $repoRoot 'skills') -Force | Out-Null
        Mock git {
            $global:LASTEXITCODE = 0
            return $repoRoot
        } -ParameterFilter { $args[0] -eq 'rev-parse' }
        Mock Get-ChangedSkillDirectories { return @() }

        $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -ChangedFilesOnly -SecurityClassificationPath 'missing.json' -OutputPath 'logs/results.json'

        $exitCode | Should -Be 1
        (Get-Content (Join-Path $repoRoot 'logs/results.json') -Raw | ConvertFrom-Json).results[0].errors | Should -Match 'classification file not found'
    }

    Context 'Changed-files-only classification coverage' {
        BeforeAll {
            function New-CoverageRepo {
                param([string]$Name, [string]$ClassificationJson)
                $root = Join-Path $script:ClassRoot $Name
                foreach ($key in 'pkg/changed', 'other/unclassified') {
                    $skillDir = Join-Path $root "skills/$key"
                    New-Item -ItemType Directory -Path (Join-Path $skillDir 'scripts') -Force | Out-Null
                    Set-Content -Path (Join-Path $skillDir 'SKILL.md') -Value "---`nname: $(Split-Path -Leaf $key)`ndescription: test`n---`n# S"
                    Set-Content -Path (Join-Path $skillDir 'scripts/run.py') -Value 'print("x")'
                }
                Set-Content -Path (Join-Path $root 'classification.json') -Value $ClassificationJson -NoNewline
                return $root
            }
        }

        It 'Fails a skill in an unchanged collection that has no SECURITY.md or entry' {
            $repoRoot = New-CoverageRepo -Name 'coverage-gap' -ClassificationJson '{"schemaVersion": 1, "skills": {"pkg/changed": {"status": "exempt", "reason": "stdout only"}}}'
            Mock git {
                $global:LASTEXITCODE = 0
                return $repoRoot
            } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-ChangedSkillDirectories { return @() }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -ChangedFilesOnly -SecurityClassificationPath 'classification.json' -OutputPath 'logs/results.json'

            $exitCode | Should -Be 1
            $json = Get-Content (Join-Path $repoRoot 'logs/results.json') -Raw | ConvertFrom-Json
            ($json.results | Where-Object { $_.skillName -eq 'skill-security-classification' }).errors |
                Should -Match "'skills/other/unclassified' ships scripts but has neither"
        }

        It 'Passes when every skill is classified and no collection changed' {
            $repoRoot = New-CoverageRepo -Name 'coverage-clean' -ClassificationJson '{"schemaVersion": 1, "skills": {"pkg/changed": {"status": "exempt", "reason": "stdout only"}, "other/unclassified": {"status": "pending", "issue": 42}}}'
            Mock git {
                $global:LASTEXITCODE = 0
                return $repoRoot
            } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-ChangedSkillDirectories { return @() }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -ChangedFilesOnly -SecurityClassificationPath 'classification.json' -OutputPath 'logs/results.json'

            $exitCode | Should -Be 0
        }

        It 'Reports a changed skill once, on its own result rather than the classification result' {
            $repoRoot = New-CoverageRepo -Name 'coverage-changed' -ClassificationJson '{"schemaVersion": 1, "skills": {"other/unclassified": {"status": "pending", "issue": 42}}}'
            Mock git {
                $global:LASTEXITCODE = 0
                return $repoRoot
            } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-ChangedSkillDirectories { return [string[]]@('pkg') }

            $exitCode = Invoke-SkillStructureValidation -SkillsPath 'skills' -ChangedFilesOnly -SecurityClassificationPath 'classification.json' -OutputPath 'logs/results.json'

            $exitCode | Should -Be 1
            $json = Get-Content (Join-Path $repoRoot 'logs/results.json') -Raw | ConvertFrom-Json
            $json.results | Where-Object { $_.skillName -eq 'skill-security-classification' } | Should -BeNullOrEmpty
            $allErrors = @($json.results | ForEach-Object { $_.errors })
            @($allErrors | Where-Object { $_ -match "'skills/pkg/changed' ships scripts" }).Count | Should -Be 1
        }
    }
}
#endregion Skill Security Classification Tests

