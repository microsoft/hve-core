#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $scriptPath = Join-Path $PSScriptRoot '../../linting/Validate-SkillStructure.ps1'
    . $scriptPath

    Import-Module (Join-Path $PSScriptRoot 'SkillStructureTestHelpers.psm1') -Force

    $script:TempTestDir = Join-Path ([System.IO.Path]::GetTempPath()) "SkillStructureTests_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $script:TempTestDir -Force | Out-Null

    function New-TestSkillDirectory {
        New-SkillDirectoryFixture -BasePath $script:TempTestDir @args
    }
}

AfterAll {
    if ($script:TempTestDir -and (Test-Path $script:TempTestDir)) {
        Remove-Item -Path $script:TempTestDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
    Remove-Module SkillStructureTestHelpers -Force -ErrorAction SilentlyContinue
    Remove-Module LintingHelpers -Force -ErrorAction SilentlyContinue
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
