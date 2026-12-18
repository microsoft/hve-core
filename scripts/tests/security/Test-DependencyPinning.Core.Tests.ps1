#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . $PSScriptRoot/../../security/Test-DependencyPinning.ps1
    # Re-import CIHelpers so Pester can resolve its commands for mocking.
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1') -Force

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    $script:FixturesPath = Join-Path $PSScriptRoot '../fixtures/Workflows'
    $script:SecurityFixturesPath = Join-Path $PSScriptRoot '../fixtures/Security'

    # Suppress console output and enable CI helper assertions.
    Mock Write-Host {}
    Mock Write-CIAnnotation {}
    Mock Write-CIStepSummary {}
    Mock Write-Host {} -ModuleName SecurityHelpers
    Mock Write-CIAnnotation {} -ModuleName SecurityHelpers
    Mock Write-CIStepSummary {} -ModuleName SecurityHelpers
}

Describe 'Test-DependencyPinned' -Tag 'Unit' {
    Context 'Valid SHA references for github-actions' {
        It 'Returns true for valid 40-char lowercase SHA' {
            Test-DependencyPinned -Version 'a5ac7e51b41094c92402da3b24376905380afc29' -Type 'github-actions' | Should -BeTrue
        }

        It 'Returns true for valid 40-char mixed case SHA' {
            Test-DependencyPinned -Version 'A5AC7E51B41094c92402da3b24376905380afc29' -Type 'github-actions' | Should -BeTrue
        }
    }

    Context 'Invalid SHA references for github-actions' {
        It 'Returns false for tag reference' {
            Test-DependencyPinned -Version 'v4' -Type 'github-actions' | Should -BeFalse
        }

        It 'Returns false for branch reference' {
            Test-DependencyPinned -Version 'main' -Type 'github-actions' | Should -BeFalse
        }

        It 'Returns false for 39-char reference' {
            Test-DependencyPinned -Version 'a5ac7e51b41094c92402da3b24376905380afc2' -Type 'github-actions' | Should -BeFalse
        }

        It 'Returns false for 41-char reference' {
            Test-DependencyPinned -Version 'a5ac7e51b41094c92402da3b24376905380afc291' -Type 'github-actions' | Should -BeFalse
        }

        It 'Returns false for non-hex characters' {
            Test-DependencyPinned -Version 'g5ac7e51b41094c92402da3b24376905380afc29' -Type 'github-actions' | Should -BeFalse
        }
    }

    Context 'Python package references' {
        It 'Returns true for an exact release version' {
            Test-DependencyPinned -Version '2.12.1' -Type 'pip' | Should -BeTrue
        }

        It 'Returns true for an exact prerelease version' {
            Test-DependencyPinned -Version '1.2.3rc1' -Type 'pip' | Should -BeTrue
        }

        It 'Returns true for an exact two-segment release version' {
            Test-DependencyPinned -Version '1.2' -Type 'pip' | Should -BeTrue
        }

        It 'Returns false for a wildcard version' {
            Test-DependencyPinned -Version '1.2.*' -Type 'pip' | Should -BeFalse
        }

        It 'Returns false for a release label without a numeric segment' -ForEach @(
            @{ Version = 'latest' }
            @{ Version = 'abc' }
        ) {
            Test-DependencyPinned -Version $Version -Type 'pip' | Should -BeFalse
        }
    }

    Context 'Unknown type' {
        It 'Returns false for unknown dependency type' {
            Test-DependencyPinned -Version 'a5ac7e51b41094c92402da3b24376905380afc29' -Type 'unknown-type' | Should -BeFalse
        }
    }
}

Describe 'Test-NpmExactVersion' -Tag 'Unit' {
    Context 'Exact versions' {
        It 'Returns true for simple semver' {
            Test-NpmExactVersion -Version '1.2.3' | Should -BeTrue
        }

        It 'Returns true for semver with prerelease tag' {
            Test-NpmExactVersion -Version '1.0.0-beta.1' | Should -BeTrue
        }

        It 'Returns true for semver with build metadata' {
            Test-NpmExactVersion -Version '2.0.0+build.42' | Should -BeTrue
        }
    }

    Context 'Local-path protocol references' {
        It 'Returns true for file: local path' {
            Test-NpmExactVersion -Version 'file:../..' | Should -BeTrue
        }

        It 'Returns true for link: local path' {
            Test-NpmExactVersion -Version 'link:../shared' | Should -BeTrue
        }
    }

    Context 'Range specifiers' {
        It 'Returns false for caret range' {
            Test-NpmExactVersion -Version '^4.17.21' | Should -BeFalse
        }

        It 'Returns false for tilde range' {
            Test-NpmExactVersion -Version '~4.18.2' | Should -BeFalse
        }

        It 'Returns false for wildcard' {
            Test-NpmExactVersion -Version '*' | Should -BeFalse
        }

        It 'Returns false for greater-than-or-equal range' {
            Test-NpmExactVersion -Version '>=17.0.0' | Should -BeFalse
        }

        It 'Returns false for URL dependency' {
            Test-NpmExactVersion -Version 'https://example.com/pkg.tgz' | Should -BeFalse
        }

        It 'Returns false for git dependency' {
            Test-NpmExactVersion -Version 'git+ssh://git@github.com/user/repo.git' | Should -BeFalse
        }

        It 'Returns false for dist-tag like latest' {
            Test-NpmExactVersion -Version 'latest' | Should -BeFalse
        }
    }
}

Describe 'Test-ShellDownloadSecurity' -Tag 'Unit' {
    Context 'Insecure downloads' {
        It 'Detects curl without checksum verification' {
            $testFile = Join-Path $script:SecurityFixturesPath 'insecure-download.sh'
            $fileInfo = @{
                Path         = $testFile
                Type         = 'shell-downloads'
                RelativePath = 'insecure-download.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -Not -BeNullOrEmpty
            $result.Violations[0].Severity | Should -Be 'Medium'
        }

        It 'Detects both curl and wget violations in the same file' {
            $testFile = Join-Path $script:SecurityFixturesPath 'insecure-download.sh'
            $fileInfo = @{
                Path         = $testFile
                Type         = 'shell-downloads'
                RelativePath = 'insecure-download.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 2
        }

        It 'Populates violation object fields correctly' {
            $testFile = Join-Path $script:SecurityFixturesPath 'insecure-download.sh'
            $fileInfo = @{
                Path         = $testFile
                Type         = 'shell-downloads'
                RelativePath = 'insecure-download.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations[0].File | Should -Be 'insecure-download.sh'
            $result.Violations[0].Type | Should -Be 'shell-downloads'
            $result.Violations[0].Line | Should -BeGreaterThan 0
            $result.Violations[0].Description | Should -Be 'Download without checksum verification'
            $result.Violations[0].Name | Should -Match 'curl.*https://'
            $result.Violations[0].Severity | Should -Be 'Medium'
            $result.Violations[0].ViolationType | Should -Be 'Unpinned'
        }

        It 'Detects insecure download when checksum is beyond lookahead window' {
            $scriptPath = Join-Path $TestDrive 'beyond-lookahead.sh'
            # Download at line 1, checksum at line 12 (beyond the 10-line window)
            $content = @('curl -o /tmp/tool.tar.gz https://example.com/tool.tar.gz') +
                @(2..11 | ForEach-Object { "echo `"line $_`"" }) +
                @('sha256sum -c /tmp/tool.tar.gz.sha256')
            Set-Content -Path $scriptPath -Value $content
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'beyond-lookahead.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 1
        }
    }

    Context 'Secure downloads' {
        It 'Returns no violations for downloads with checksum verification' {
            $testFile = Join-Path $script:SecurityFixturesPath 'secure-download.sh'
            $fileInfo = @{
                Path         = $testFile
                Type         = 'shell-downloads'
                RelativePath = 'secure-download.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts sha256sum within lookahead window' {
            $scriptPath = Join-Path $TestDrive 'sha256sum-check.sh'
            Set-Content -Path $scriptPath -Value @(
                'curl -o /tmp/tool.tar.gz https://example.com/tool.tar.gz'
                'sha256sum -c /tmp/tool.tar.gz.sha256'
            )
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'sha256sum-check.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts shasum within lookahead window' {
            $scriptPath = Join-Path $TestDrive 'shasum-check.sh'
            Set-Content -Path $scriptPath -Value @(
                'wget https://example.com/tool.tar.gz -O /tmp/tool.tar.gz'
                'shasum -a 256 /tmp/tool.tar.gz'
            )
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'shasum-check.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts Get-FileHash within lookahead window' {
            $scriptPath = Join-Path $TestDrive 'get-filehash-check.sh'
            Set-Content -Path $scriptPath -Value @(
                'curl -o /tmp/tool.tar.gz https://example.com/tool.tar.gz'
                'Get-FileHash /tmp/tool.tar.gz'
            )
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'get-filehash-check.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts openssl dgst -sha256 within lookahead window' {
            $scriptPath = Join-Path $TestDrive 'openssl-check.sh'
            Set-Content -Path $scriptPath -Value @(
                'wget https://example.com/tool.zip -O /tmp/tool.zip'
                'openssl dgst -sha256 /tmp/tool.zip'
            )
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'openssl-check.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts checksum at lookahead boundary (line 10 after download)' {
            $scriptPath = Join-Path $TestDrive 'boundary-check.sh'
            # Download at line 1, checksum at line 11 (index 0+10 = within window)
            $content = @('curl -o /tmp/tool.tar.gz https://example.com/tool.tar.gz') +
                @(2..10 | ForEach-Object { "echo `"line $_`"" }) +
                @('sha256sum -c /tmp/tool.tar.gz.sha256')
            Set-Content -Path $scriptPath -Value $content
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'boundary-check.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'Edge cases' {
        It 'Detects a download from a variable URL by its output flag' {
            $scriptPath = Join-Path $TestDrive 'variable-url.sh'
            Set-Content -Path $scriptPath -Value @('curl --fail --location --output "${NAME}.onnx" "${BASE}/${NAME}.onnx"')
            $result = Test-ShellDownloadSecurity -FileInfo @{ Path = $scriptPath; Type = 'shell-downloads'; RelativePath = 'variable-url.sh' }
            $result.Violations | Should -HaveCount 1
        }

        It 'Skips commented downloads and API calls without an output flag' {
            $scriptPath = Join-Path $TestDrive 'api-call.sh'
            Set-Content -Path $scriptPath -Value @(
                '# curl -o /tmp/x https://example.com/x'
                'curl -sf -H "Accept: application/json" "${API}/status" | jq .'
            )
            $result = Test-ShellDownloadSecurity -FileInfo @{ Path = $scriptPath; Type = 'shell-downloads'; RelativePath = 'api-call.sh' }
            $result.TotalCount | Should -Be 0
        }

        It 'Returns empty array for empty file' {
            $scriptPath = Join-Path $TestDrive 'empty.sh'
            Set-Content -Path $scriptPath -Value ''
            $fileInfo = @{
                Path         = $scriptPath
                Type         = 'shell-downloads'
                RelativePath = 'empty.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'File not found' {
        It 'Returns empty array for non-existent file' {
            $fileInfo = @{
                Path         = 'TestDrive:/nonexistent/file.sh'
                Type         = 'shell-downloads'
                RelativePath = 'nonexistent/file.sh'
            }
            $result = Test-ShellDownloadSecurity -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }
}

Describe 'Get-DependencyViolation' -Tag 'Unit' {
    Context 'Pinned Python dependencies' {
        It 'Accepts exact versions embedded in a pyproject dependency array' {
            $pyprojectPath = Join-Path $TestDrive 'pyproject.toml'
            Set-Content -LiteralPath $pyprojectPath -Value @'
dependencies = [
    "detoxify==0.5.2",
    "torch==2.12.1",
]
'@
            $fileInfo = @{
                Path         = $pyprojectPath
                Type         = 'pip'
                RelativePath = 'pyproject.toml'
            }

            $result = Get-DependencyViolation -FileInfo $fileInfo

            $result.TotalCount | Should -Be 2
            $result.Violations | Should -HaveCount 0
        }

        It 'Accepts extras and whitespace in exact requirement declarations' {
            $requirementsPath = Join-Path $TestDrive 'requirements-extras.txt'
            Set-Content -LiteralPath $requirementsPath -Value @(
                'requests[security]==2.31.0'
                'urllib3 == 2.2.1'
            )
            $fileInfo = @{
                Path         = $requirementsPath
                Type         = 'pip'
                RelativePath = 'requirements-extras.txt'
            }

            $result = Get-DependencyViolation -FileInfo $fileInfo

            $result.TotalCount | Should -Be 2
            $result.Violations | Should -HaveCount 0
        }

        It 'Reports wildcard equality as unpinned' {
            $requirementsPath = Join-Path $TestDrive 'requirements.txt'
            Set-Content -LiteralPath $requirementsPath -Value 'requests==2.31.*'
            $fileInfo = @{
                Path         = $requirementsPath
                Type         = 'pip'
                RelativePath = 'requirements.txt'
            }

            $result = Get-DependencyViolation -FileInfo $fileInfo

            $result.TotalCount | Should -Be 1
            $result.Violations | Should -HaveCount 1
            $result.Violations[0].Version | Should -Be '2.31.*'
        }
    }

    Context 'Pinned workflows' {
        It 'Returns no violations for fully pinned workflow' {
            $pinnedPath = Join-Path $script:FixturesPath 'pinned-workflow.yml'
            $fileInfo = @{
                Path         = $pinnedPath
                Type         = 'github-actions'
                RelativePath = 'pinned-workflow.yml'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }

    Context 'Unpinned workflows' {
        It 'Detects unpinned action references' {
            $unpinnedPath = Join-Path $script:FixturesPath 'unpinned-workflow.yml'
            $fileInfo = @{
                Path         = $unpinnedPath
                Type         = 'github-actions'
                RelativePath = 'unpinned-workflow.yml'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | Should -Not -BeNullOrEmpty
            $result.Violations.Count | Should -BeGreaterThan 0
        }

        It 'Returns correct violation type for unpinned actions' {
            $unpinnedPath = Join-Path $script:FixturesPath 'unpinned-workflow.yml'
            $fileInfo = @{
                Path         = $unpinnedPath
                Type         = 'github-actions'
                RelativePath = 'unpinned-workflow.yml'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations[0].Type | Should -Be 'github-actions'
            $result.Violations[0].Severity | Should -Be 'High'
            $result.Violations[0].ViolationType | Should -Be 'Unpinned'
        }

        It 'Detects a remote uses: with no ref and ignores local, docker, and pinned references' {
            $path = Join-Path $TestDrive 'no-ref.yml'
            Set-Content -Path $path -Value @(
                'jobs:'
                '  a:'
                '    steps:'
                '      - uses: actions/checkout'
                "      - uses: 'owner/repo/sub/path' # no ref"
                '      - uses: ./.github/actions/local'
                '      - uses: $/.github/actions/local'
                '      - uses: docker://alpine@sha256:0000000000000000000000000000000000000000000000000000000000000000'
                "      - uses: actions/setup-node@$('a' * 40) # v1.0.0"
                '  b:'
                '    uses: org/repo/.github/workflows/x.yml'
                '  c:'
                '    uses: $/.github/workflows/y.yml'
            )
            $result = Get-DependencyViolation -FileInfo @{ Path = $path; Type = 'github-actions'; RelativePath = 'no-ref.yml' }
            @($result.Violations | ForEach-Object Name) | Should -Be @('actions/checkout', 'owner/repo/sub/path', 'org/repo/.github/workflows/x.yml')
            @($result.Violations | ForEach-Object Line) | Should -Be @(4, 5, 11)
        }

        It 'Catches the workflow validator uses-without-ref capability probe' {
            # The parser misses this case, and the probe watch relies on this rule to cover it.
            $probe = Join-Path $PSScriptRoot '../../linting/workflow-validator/probes/uses-without-ref.yml'
            $result = Get-DependencyViolation -FileInfo @{ Path = $probe; Type = 'github-actions'; RelativePath = 'uses-without-ref.yml' }
            @($result.Violations | ForEach-Object Name) | Should -Be @('actions/checkout')
        }
    }

    Context 'Mixed workflows' {
        It 'Detects only unpinned actions in mixed workflow' {
            $mixedPath = Join-Path $script:FixturesPath 'mixed-pinning-workflow.yml'
            $fileInfo = @{
                Path         = $mixedPath
                Type         = 'github-actions'
                RelativePath = 'mixed-pinning-workflow.yml'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | Should -Not -BeNullOrEmpty
            # Should only detect the unpinned setup-node action
            $result.Violations.Name | Should -Contain 'actions/setup-node'
        }
    }

    Context 'Non-existent file' {
        It 'Returns empty array for non-existent file' {
            $fileInfo = @{
                Path         = 'TestDrive:/nonexistent/file.yml'
                Type         = 'github-actions'
                RelativePath = 'file.yml'
            }
            $result = Get-DependencyViolation -FileInfo $fileInfo
            $result.Violations | Should -HaveCount 0
        }
    }
}
