#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . $PSScriptRoot/../../security/Test-DependencyPinning.ps1
    # Re-import CIHelpers so Pester can resolve its commands for mocking.
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1') -Force

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    $script:SecurityFixturesPath = Join-Path $PSScriptRoot '../fixtures/Security'

    # Suppress console output and enable CI helper assertions.
    Mock Write-Host {}
    Mock Write-CIAnnotation {}
    Mock Write-CIStepSummary {}
    Mock Write-Host {} -ModuleName SecurityHelpers
    Mock Write-CIAnnotation {} -ModuleName SecurityHelpers
    Mock Write-CIStepSummary {} -ModuleName SecurityHelpers
}

Describe 'Get-NpmDependencyViolations' -Tag 'Unit' {
    BeforeAll {
        . $PSScriptRoot/../../security/Test-DependencyPinning.ps1
        $script:FixturesPath = Join-Path $PSScriptRoot '../fixtures/Npm'
    }

    Context 'Metadata-only package.json' {
        It 'Returns zero violations for package with no dependencies' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'metadata-only-package.json'
                Type         = 'npm'
                RelativePath = 'metadata-only-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'Package.json with dependencies' {
        It 'Detects unpinned dependencies in all sections' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'with-dependencies-package.json'
                Type         = 'npm'
                RelativePath = 'with-dependencies-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations.Count | Should -BeGreaterThan 0
        }

        It 'Identifies correct dependency sections' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'with-dependencies-package.json'
                Type         = 'npm'
                RelativePath = 'with-dependencies-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo
            $sections = $result.Violations | ForEach-Object { $_.Metadata.Section } | Sort-Object -Unique

            $sections | Should -Contain 'dependencies'
            $sections | Should -Contain 'devDependencies'
        }

        It 'Captures package name and version in violations' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'with-dependencies-package.json'
                Type         = 'npm'
                RelativePath = 'with-dependencies-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo
            $lodashViolation = $result.Violations | Where-Object { $_.Name -eq 'lodash' }

            $lodashViolation | Should -Not -BeNullOrEmpty
            $lodashViolation.Name | Should -Be 'lodash'
            $lodashViolation.Version | Should -Be '^4.17.21'
            $lodashViolation.Severity | Should -Be 'Medium'
            $lodashViolation.ViolationType | Should -Be 'Unpinned'
        }

        It 'Assigns valid line numbers to violations' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'with-dependencies-package.json'
                Type         = 'npm'
                RelativePath = 'with-dependencies-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations | ForEach-Object { $_.Line | Should -BeGreaterOrEqual 1 }
        }

        It 'Excludes exact-version dependencies from violations' {
            $fileInfo = @{
                Path         = Join-Path $script:FixturesPath 'with-dependencies-package.json'
                Type         = 'npm'
                RelativePath = 'with-dependencies-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo
            $packageNames = $result.Violations | ForEach-Object { $_.Name }

            $packageNames | Should -Not -Contain 'jest'
        }
    }

    Context 'Non-existent file' {
        It 'Returns empty array for missing file' {
            $fileInfo = @{
                Path         = 'C:\nonexistent\package.json'
                Type         = 'npm'
                RelativePath = 'nonexistent/package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'When package.json contains invalid JSON' {
        BeforeAll {
            $script:invalidJsonPath = Join-Path $script:FixturesPath 'invalid-json-package.json'
        }

        It 'Returns empty violations array on parse failure' {
            $fileInfo = @{
                Path         = $script:invalidJsonPath
                Type         = 'npm'
                RelativePath = 'invalid-json-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations | Should -HaveCount 0
        }

        It 'Emits a warning about parse failure' {
            $fileInfo = @{
                Path         = $script:invalidJsonPath
                Type         = 'npm'
                RelativePath = 'invalid-json-package.json'
            }

            $output = Get-NpmDependencyViolations -FileInfo $fileInfo 3>&1
            $warnings = $output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }

            $warnings | Should -Not -BeNullOrEmpty
            $warnings | Should -Match 'Failed to parse.*as JSON'
        }
    }

    Context 'When package.json contains empty or whitespace versions' {
        BeforeAll {
            $script:emptyVersionPath = Join-Path $script:FixturesPath 'empty-version-package.json'
        }

        It 'Skips dependencies with empty versions' {
            $fileInfo = @{
                Path         = $script:emptyVersionPath
                Type         = 'npm'
                RelativePath = 'empty-version-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo
            $packageNames = $result.Violations | ForEach-Object { $_.Name }

            $packageNames | Should -Not -Contain 'empty-version'
            $packageNames | Should -Not -Contain 'whitespace-version'
        }

        It 'Reports violations for valid non-pinned versions in same file' {
            $fileInfo = @{
                Path         = $script:emptyVersionPath
                Type         = 'npm'
                RelativePath = 'empty-version-package.json'
            }

            $result = Get-NpmDependencyViolations -FileInfo $fileInfo

            $result.Violations.Count | Should -BeGreaterThan 0
            $result.Violations | Where-Object { $_.Name -eq 'valid-package' } | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'Get-DependencyViolation with ValidationFunc' -Tag 'Unit' {
    Context 'npm type triggers ValidationFunc path' {
        BeforeAll {
            $script:npmFixturePath = Join-Path $script:SecurityFixturesPath 'npm-violations'
            if (-not (Test-Path $script:npmFixturePath)) {
                New-Item -ItemType Directory -Path $script:npmFixturePath -Force | Out-Null
            }
            $script:pkgPath = Join-Path $script:npmFixturePath 'test-pkg.json'
            Set-Content -Path $script:pkgPath -Value '{"dependencies":{"lodash":"^4.17.21"}}'
        }

        It 'Uses ValidationFunc instead of regex patterns' {
            $fileInfo = @{
                Path         = $script:pkgPath
                Type         = 'npm'
                RelativePath = 'test-pkg.json'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | Should -Not -BeNullOrEmpty
            $result.Violations[0].GetType().Name | Should -Be 'DependencyViolation'
            $result.Violations[0].ViolationType | Should -Be 'Unpinned'
        }

        It 'Sets File from FileInfo when missing' {
            $fileInfo = @{
                Path         = $script:pkgPath
                Type         = 'npm'
                RelativePath = 'test-pkg.json'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | ForEach-Object { $_.File | Should -Not -BeNullOrEmpty }
        }
    }
}

Describe 'Get-WorkflowNpmCommandViolations' -Tag 'Unit' {
    BeforeAll {
        # Source the script to get functions
        . $PSScriptRoot/../../security/Test-DependencyPinning.ps1

        $script:fixtureDir = Join-Path $PSScriptRoot '../fixtures/Workflows'
    }

    Context 'when workflow contains npm install commands' {
        It 'should detect npm install in single-line run step' {
            $fileInfo = @{
                Path         = Join-Path $script:fixtureDir 'workflow-npm-install.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'workflow-npm-install.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 4
        }

        It 'should return DependencyViolation objects' {
            $fileInfo = @{
                Path         = Join-Path $script:fixtureDir 'workflow-npm-install.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'workflow-npm-install.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | ForEach-Object {
                $_.GetType().Name | Should -Be 'DependencyViolation'
                $_.Type | Should -Be 'workflow-npm-commands'
                $_.Severity | Should -Be 'Medium'
                $_.ViolationType | Should -Be 'Unpinned'
            }
        }

        It 'should report accurate line numbers' {
            $fileInfo = @{
                Path         = Join-Path $script:fixtureDir 'workflow-npm-install.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'workflow-npm-install.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | ForEach-Object {
                $_.Line | Should -BeGreaterThan 0
            }
        }
    }

    Context 'when workflow contains only safe npm commands' {
        It 'should return no violations for npm ci and npm run' {
            $fileInfo = @{
                Path         = Join-Path $script:fixtureDir 'workflow-npm-ci-only.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'workflow-npm-ci-only.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'when file does not exist' {
        It 'should return empty array' {
            $fileInfo = @{
                Path         = '/tmp/nonexistent-workflow.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'nonexistent.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'edge cases with inline test data' {
        It 'should not flag commented-out npm install' {
            $yaml = @'
name: test
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Build
        run: |
          # npm install
          npm ci
'@
            $tempFile = Join-Path $TestDrive 'commented-npm.yml'
            Set-Content -Path $tempFile -Value $yaml
            $fileInfo = @{
                Path         = $tempFile
                Type         = 'workflow-npm-commands'
                RelativePath = 'commented-npm.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'should detect npm install in multi-line block alongside safe commands' {
            $yaml = @'
name: test
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Setup
        run: |
          npm install
          npm run build
'@
            $tempFile = Join-Path $TestDrive 'mixed-npm.yml'
            Set-Content -Path $tempFile -Value $yaml
            $fileInfo = @{
                Path         = $tempFile
                Type         = 'workflow-npm-commands'
                RelativePath = 'mixed-npm.yml'
            }
            $result = Get-WorkflowNpmCommandViolations -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Name | Should -BeLike 'npm install*'
        }
    }

    Context 'when workflow uses list-item run steps and npm options' {
        BeforeAll {
            $fileInfo = @{
                Path         = Join-Path $script:fixtureDir 'workflow-npm-list-item.yml'
                Type         = 'workflow-npm-commands'
                RelativePath = 'workflow-npm-list-item.yml'
            }
            $script:listItemViolations = @((Get-WorkflowNpmCommandViolations -FileInfo $fileInfo).Violations)
        }

        It 'should detect npm install in a one-line list-item run step' {
            ($script:listItemViolations | Where-Object Line -EQ 7).Name | Should -Be 'npm install'
        }

        It 'should detect npm install inside a list-item run block' {
            ($script:listItemViolations | Where-Object Line -EQ 9).Name | Should -Be 'npm install'
        }

        It 'should detect npm install when npm options precede the subcommand' {
            ($script:listItemViolations | Where-Object Line -EQ 16).Name | Should -Be 'npm --prefix scripts/extension install'
        }

        It 'should not treat sibling keys or the next step as list-item block content' {
            $script:listItemViolations.Line | Should -Not -Contain 12
            $script:listItemViolations.Line | Should -Not -Contain 13
        }

        It 'should not flag npm ci with options or non-npm list-item steps' {
            $script:listItemViolations.Line | Should -Not -Contain 17
            $script:listItemViolations.Line | Should -Not -Contain 18
        }

        It 'should keep scanning a run block after a heredoc line that looks like a run key' {
            ($script:listItemViolations | Where-Object Line -EQ 24).Name | Should -Be 'npm install'
            $script:listItemViolations.Line | Should -Not -Contain 22
        }

        It 'should report only the four unpinned commands' {
            $script:listItemViolations.Line | Should -Be @(7, 9, 16, 24)
        }
    }
}

Describe 'Test-NpmCommandLine' -Tag 'Unit' {
    It 'Matches <Line> when npm options precede the subcommand' -ForEach @(
        @{ Line = 'npm --prefix scripts/extension install'; Expected = 'npm --prefix scripts/extension install' }
        @{ Line = 'npm --prefix=dir install'; Expected = 'npm --prefix=dir install' }
        @{ Line = 'npm -g install foo'; Expected = 'npm -g install' }
        @{ Line = 'npm --prefix dir i'; Expected = 'npm --prefix dir i' }
        @{ Line = 'npm --prefix ${{ matrix.dir }} install'; Expected = 'npm --prefix ${{ matrix.dir }} install' }
        @{ Line = 'npm --prefix "${{ github.workspace }}/ext" install'; Expected = 'npm --prefix "${{ github.workspace }}/ext" install' }
        @{ Line = 'npm --prefix="${{ matrix.dir }}" install'; Expected = 'npm --prefix="${{ matrix.dir }}" install' }
        @{ Line = 'npm --omit dev install'; Expected = 'npm --omit dev install' }
    ) {
        Test-NpmCommandLine -Line $Line | Should -Be $Expected
    }

    It 'Does not match <Line>' -ForEach @(
        @{ Line = 'npm ci' }
        @{ Line = 'npm --prefix dir ci' }
        @{ Line = 'npm --prefix ${{ matrix.dir }} ci' }
        @{ Line = 'npm --prefix update-dir ci' }
        @{ Line = 'npm --silent ci' }
        @{ Line = 'npm --prefix docs run build' }
        @{ Line = 'npm run install-deps' }
        @{ Line = 'npm -s run update-snapshots' }
        @{ Line = 'npm --silent run install-deps' }
        @{ Line = 'npm --workspaces --if-present run update:version' }
        @{ Line = 'npm --yes exec -- playwright install --with-deps chromium' }
        @{ Line = 'npm --prefix install ci' }
        @{ Line = 'npm --version' }
        @{ Line = 'npx playwright install' }
        @{ Line = 'pnpm install' }
    ) {
        Test-NpmCommandLine -Line $Line | Should -BeNullOrEmpty
    }
}

Describe 'Expanded pinning rules' -Tag 'Unit' {
    BeforeAll {
        function script:Invoke-Rule {
            param([string]$Function, [string]$Type, [string]$Name, [string[]]$Content)
            $path = Join-Path $TestDrive $Name
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value $Content
            return & $Function -FileInfo @{ Path = $path; Type = $Type; RelativePath = $Name }
        }
        $script:Sha = 'a' * 40
    }

    Context 'setup-action-versions' {
        It 'accepts exact versions and version files' {
            $result = Invoke-Rule Get-SetupActionVersionViolations 'setup-action-versions' 'ok.yml' @(
                'jobs:'
                '  build:'
                '    steps:'
                "      - uses: actions/setup-node@$script:Sha # v7.0.0"
                '        with:'
                '          node-version-file: .node-version'
                "      - uses: actions/setup-go@$script:Sha"
                '        with:'
                '          go-version: "1.24.3"'
                "      - name: Setup gh-aw"
                "        uses: github/gh-aw-actions/setup-cli@$script:Sha"
                '        with:'
                '          version: v0.86.2'
            )
            $result.TotalCount | Should -Be 3
            $result.Violations | Should -HaveCount 0
        }

        It 'flags <Name>' -ForEach @(
            @{ Name = 'a floating major'; With = @('        with:', "          node-version: '24'"); Pattern = "floating version '24'" }
            @{ Name = 'an lts alias'; With = @('        with:', '          node-version: lts/*'); Pattern = 'floating version' }
            @{ Name = 'an expression'; With = @('        with:', '          node-version: ${{ matrix.node }}'); Pattern = 'floating version' }
            @{ Name = 'no version input'; With = @('        with:', '          cache: npm'); Pattern = 'installs no pinned version' }
        ) {
            $result = Invoke-Rule Get-SetupActionVersionViolations 'setup-action-versions' "bad-$($Name -replace '\W','-').yml" (@('jobs:', '  build:', '    steps:', "      - uses: actions/setup-node@$script:Sha") + $With)
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Description | Should -Match ([regex]::Escape($Pattern))
            $result.Violations[0].Line | Should -Be 4
        }

        It 'flags an unregistered setup or installer action' {
            $result = Invoke-Rule Get-SetupActionVersionViolations 'setup-action-versions' 'unknown.yml' @(
                'jobs:', '  build:', '    steps:'
                "      - uses: example/setup-thing@$script:Sha"
                '        with:'
                '          version: 1.2.3'
                "      - uses: example/tool-installer@$script:Sha"
            )
            $result.Violations | Should -HaveCount 2
            $result.Violations[0].Description | Should -Match 'no registered version input'
        }

        It 'ignores local composites and non-setup actions' {
            $result = Invoke-Rule Get-SetupActionVersionViolations 'setup-action-versions' 'local.yml' @(
                'jobs:', '  build:', '    steps:'
                '      - uses: ./.github/actions/setup-uv'
                '      - uses: $/.github/actions/setup-uv'
                "      - uses: actions/checkout@$script:Sha"
            )
            $result.TotalCount | Should -Be 0
        }
    }

    Context 'python-tool-runs' {
        It 'flags <Name>' -ForEach @(
            @{ Name = 'uvx with a pinned top-level package'; Line = '          uvx pip-audit@2.10.0 -r req.txt' }
            @{ Name = 'uv tool install'; Line = '          uv tool install "pip-audit==2.10.0"' }
            @{ Name = 'uv tool run'; Line = '          uv tool run ruff check .' }
            @{ Name = 'pipx run'; Line = '          pipx run black .' }
        ) {
            $result = Invoke-Rule Get-PythonToolRunViolations 'python-tool-runs' 'tool.yml' @('steps:', '  - run: |', $Line)
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Line | Should -Be 3
        }

        It 'accepts locked runs, version queries, comments, and file names' {
            $result = Invoke-Rule Get-PythonToolRunViolations 'python-tool-runs' 'ok.sh' @(
                'uv run --locked --project scripts/tools/pip-audit pip-audit -r req.txt'
                'uv sync --locked --project scripts/tools/pip-audit'
                'uvx --version'
                '# uvx pip-audit'
                'tar -xzf uv.tar.gz "uv-x86_64/uvx"'
                'uv tool dir --bin'
            )
            $result.TotalCount | Should -Be 0
        }
    }

    Context 'container-images' {
        It 'resolves Dockerfile ARG and default expansions and skips stages and scratch' {
            $digest = 'b' * 64
            $result = Invoke-Rule Get-ContainerImageViolations 'container-images' 'img/Dockerfile' @(
                "ARG BASE=mcr.microsoft.com/devcontainers/base@sha256:$digest"
                'FROM ${BASE} AS build'
                'FROM ${OTHER:-node:24}'
                'FROM build'
                'FROM scratch'
                'FROM --platform=linux/amd64 alpine:3.20 AS final'
            )
            $result.TotalCount | Should -Be 3
            @($result.Violations.Name) | Should -Be @('node:24', 'alpine:3.20')
        }

        It 'checks compose and workflow image references' {
            $digest = 'c' * 64
            $result = Invoke-Rule Get-ContainerImageViolations 'container-images' 'compose.yaml' @(
                'services:'
                '  ok:'
                "    image: otel/collector@sha256:$digest"
                '  bad:'
                '    image: grafana/otel-lgtm:latest'
                '  # image: commented/out:1'
            )
            $result.TotalCount | Should -Be 2
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Line | Should -Be 5
        }

        It 'checks container:, docker:// actions, and registry images on docker lines' {
            $digest = 'd' * 64
            $result = Invoke-Rule Get-ContainerImageViolations 'container-images' 'wf.yml' @(
                'jobs:'
                '  a:'
                '    container: node:24'
                '    steps:'
                '      - uses: docker://alpine:3.20'
                "      - run: docker pull ghcr.io/org/tool:1.0@sha256:$digest"
                '      - run: docker run --rm -p 127.0.0.1:80:80 ghcr.io/org/server:v1.2'
                '      - run: docker pull "$image"'
            )
            $result.TotalCount | Should -Be 4
            @($result.Violations.Name) | Should -Be @('node:24', 'alpine:3.20', 'ghcr.io/org/server:v1.2')
        }
    }

    Context 'install-hints' {
        It 'flags <Name>' -ForEach @(
            @{ Name = 'a download piped to sh'; Line = 'err "Install with: curl -LsSf https://example.com/install.sh | sh"' }
            @{ Name = 'a download piped to sudo bash'; Line = '# wget -qO- https://example.com/i.sh | sudo bash' }
            @{ Name = 'irm piped to iex'; Line = 'throw "Run: irm https://example.com/install.ps1 | iex"' }
            @{ Name = 'a floating latest tag'; Line = ('    - Linux: go install example.com/tool@' + 'latest') }
            @{ Name = 'an unversioned pip install'; Line = '"PyMuPDF is required. Install via: pip install pymupdf"' }
        ) {
            $result = Invoke-Rule Get-InstallHintViolations 'install-hints' 'hint.ps1' @('# header', $Line)
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Line | Should -Be 2
        }

        It 'accepts verified and pinned hints' {
            $result = Invoke-Rule Get-InstallHintViolations 'install-hints' 'ok.ps1' @(
                'throw "Install with winget install --id astral-sh.uv -e or brew install uv"'
                '"Run: pip install pymupdf==1.27.1"'
                '"Run: pip install -r requirements.txt"'
                '"Run uv sync --locked in the skill directory"'
                'curl -fsSL -o tool.tgz https://example.com/tool.tgz'
            )
            $result.Violations | Should -HaveCount 0
        }

        It 'does not match its own rule source' {
            $rule = Join-Path $PSScriptRoot '../../security/Test-DependencyPinning.ps1'
            $result = Get-InstallHintViolations -FileInfo @{ Path = $rule; Type = 'install-hints'; RelativePath = 'Test-DependencyPinning.ps1' }
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'file selection' {
        It 'scans nested and skill shell scripts and workflows for downloads but skips tests and fixtures' {
            $root = Join-Path $TestDrive 'scan-root'
            foreach ($relative in 'scripts/a.sh', 'scripts/nested/b.sh', '.github/skills/x/scripts/c.sh', '.github/workflows/w.yml', 'scripts/tests/d.sh', 'scripts/fixtures/e.sh') {
                $path = Join-Path $root $relative
                New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
                Set-Content -LiteralPath $path -Value 'echo hi'
            }
            $files = @(Get-FilesToScan -ScanPath $root -Types 'shell-downloads' | ForEach-Object { $_.RelativePath -replace '\\', '/' } | Sort-Object)
            $files | Should -Be @('.github/skills/x/scripts/c.sh', '.github/workflows/w.yml', 'scripts/a.sh', 'scripts/nested/b.sh')
        }
    }
}
