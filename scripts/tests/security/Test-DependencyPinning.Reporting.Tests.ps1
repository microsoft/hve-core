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

    # Suppress console output and enable CI helper assertions.
    Mock Write-Host {}
    Mock Write-Warning {}
    Mock Write-CIAnnotation {}
    Mock Write-CIStepSummary {}
    Mock Write-Host {} -ModuleName SecurityHelpers
    Mock Write-Warning {} -ModuleName SecurityHelpers
    Mock Write-CIAnnotation {} -ModuleName SecurityHelpers
    Mock Write-CIStepSummary {} -ModuleName SecurityHelpers
}

Describe 'Export-ComplianceReport' -Tag 'Unit' {
    BeforeEach {
        $script:TestOutputPath = Join-Path $TestDrive 'report'
        New-Item -ItemType Directory -Path $script:TestOutputPath -Force | Out-Null

        # Create a proper ComplianceReport class instance
        $script:MockReport = [ComplianceReport]::new()
        $script:MockReport.ScanPath = $script:FixturesPath
        $script:MockReport.ComplianceScore = 50
        $script:MockReport.TotalFiles = 3
        $script:MockReport.ScannedFiles = 3
        $script:MockReport.TotalDependencies = 4
        $script:MockReport.PinnedDependencies = 2
        $script:MockReport.UnpinnedDependencies = 2
        $script:MockReport.Violations = @(
            [PSCustomObject]@{
                File        = 'unpinned-workflow.yml'
                Line        = 10
                Type        = 'github-actions'
                Name        = 'actions/checkout'
                Version     = 'v4'
                Severity    = 'High'
                Description = 'Unpinned dependency'
                Remediation = 'Pin to SHA'
            }
        )
        $script:MockReport.Summary = @{
            'github-actions' = @{
                Total  = 4
                High   = 2
                Medium = 0
                Low    = 0
            }
        }
    }

    Context 'JSON format' {
        It 'Generates valid JSON report' {
            $outputFile = Join-Path $script:TestOutputPath 'report.json'

            Export-ComplianceReport -Report $script:MockReport -Format 'json' -OutputPath $outputFile

            Test-Path $outputFile | Should -BeTrue
            $content = Get-Content $outputFile -Raw | ConvertFrom-Json
            $content | Should -Not -BeNullOrEmpty
        }
    }

    Context 'SARIF format' {
        BeforeAll {
            $script:SarifFile = Join-Path $script:TestOutputPath 'report.sarif'

            # Add a Medium severity violation for severity mapping coverage
            $mediumViolation = [DependencyViolation]::new()
            $mediumViolation.File = 'requirements.txt'
            $mediumViolation.Line = 5
            $mediumViolation.Type = 'pip'
            $mediumViolation.Name = 'requests'
            $mediumViolation.Version = '2.31.*'
            $mediumViolation.Severity = 'Medium'
            $mediumViolation.Description = 'Version range not pinned'
            $mediumViolation.Remediation = 'Pin to exact version'
            $script:MockReport.Violations += $mediumViolation
            $script:MockReport.Metadata = @{ IncludedTypes = 'github-actions,pip,npm' }

            Export-ComplianceReport -Report $script:MockReport -Format 'sarif' -OutputPath $script:SarifFile
            $script:SarifContent = Get-Content $script:SarifFile -Raw | ConvertFrom-Json
        }

        It 'Uses a type-specific rule ID for each result' {
            @($script:SarifContent.runs[0].results | ForEach-Object ruleId | Sort-Object) |
                Should -Be @('dependency-not-pinned/github-actions', 'dependency-not-pinned/pip')
        }

        It 'Declares a rule for every included type, including types with no results' {
            @($script:SarifContent.runs[0].tool.driver.rules | ForEach-Object id | Sort-Object) |
                Should -Be @('dependency-not-pinned/github-actions', 'dependency-not-pinned/npm', 'dependency-not-pinned/pip')
        }

        It 'Has valid SARIF version 2.1.0' {
            $script:SarifContent.version | Should -BeExactly '2.1.0'
        }

        It 'References the SARIF 2.1.0 schema' {
            $script:SarifContent.'$schema' | Should -Match 'sarif-2\.1\.0'
        }

        It 'Identifies dependency-pinning-analyzer as the tool driver' {
            $script:SarifContent.runs[0].tool.driver.name | Should -BeExactly 'dependency-pinning-analyzer'
        }

        It 'Produces one result per violation' {
            $script:SarifContent.runs[0].results.Count | Should -Be 2
        }

        It 'Maps High severity to error level' {
            $highResult = $script:SarifContent.runs[0].results | Where-Object {
                $_.properties.dependencyName -eq 'actions/checkout'
            }
            $highResult.level | Should -BeExactly 'error'
        }

        It 'Maps Medium severity to warning level' {
            $mediumResult = $script:SarifContent.runs[0].results | Where-Object {
                $_.properties.dependencyName -eq 'requests'
            }
            $mediumResult.level | Should -BeExactly 'warning'
        }

        It 'Includes file location with startLine greater than zero' {
            $result = $script:SarifContent.runs[0].results[0]
            $result.locations[0].physicalLocation.artifactLocation.uri | Should -Not -BeNullOrEmpty
            $result.locations[0].physicalLocation.region.startLine | Should -BeGreaterThan 0
        }

        It 'Includes dependencyName and remediation in properties' {
            $result = $script:SarifContent.runs[0].results[0]
            $result.properties.dependencyName | Should -Not -BeNullOrEmpty
            $result.properties.remediation | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Exception gate integration' {
        BeforeAll {
            $script:GateScript = Join-Path $PSScriptRoot '../../security/Test-CodeQLSarifThreshold.ps1'

            function script:Invoke-PinningGate {
                param([object[]]$Violations, [string]$Rule, [string]$Name)
                $report = [ComplianceReport]::new()
                $report.ComplianceScore = 90
                $report.TotalDependencies = 10
                $report.UnpinnedDependencies = @($Violations).Count
                $report.Violations = @($Violations)
                $report.Metadata = @{ IncludedTypes = 'setup-action-versions,container-images' }
                $sarif = Join-Path $TestDrive "$Name.sarif"
                Export-ComplianceReport -Report $report -Format 'sarif' -OutputPath $sarif
                $register = Join-Path $TestDrive "$Name.yml"
                @(
                    'exceptions:'
                    '  - tool: dependency-pinning-analyzer'
                    "    rule: $Rule"
                    '    path: .github/workflows/sample.lock.yml'
                    '    count: 1'
                    '    kind: generated-code'
                    '    upstream: https://github.com/github/gh-aw/issues/1'
                    '    issue: 1'
                    '    owner: octocat'
                    '    reason: generated'
                    '    expires: 2026-12-01'
                ) | Set-Content -LiteralPath $register -Encoding utf8
                $output = & pwsh -NoProfile -File $script:GateScript -SarifPath $sarif -ExceptionsPath $register -Threshold All -CheckDate '2026-10-06' -SummaryPath (Join-Path $TestDrive "$Name.md") 2>&1
                return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = ($output -join "`n") }
            }

            function script:New-PinViolation {
                param([string]$Type)
                [PSCustomObject]@{
                    File = '.github/workflows/sample.lock.yml'; Line = 12; Type = $Type; Name = 'example'
                    Version = '24'; Severity = 'High'; Description = 'Unpinned'; Remediation = 'Pin'
                }
            }
        }

        It 'Reports a type-specific exception stale when its finding disappears' {
            $gate = Invoke-PinningGate -Violations @() -Rule 'dependency-not-pinned/setup-action-versions' -Name 'stale'
            $gate.ExitCode | Should -Be 1
            $gate.Output | Should -Match 'Stale exception: dependency-pinning-analyzer dependency-not-pinned/setup-action-versions'
        }

        It 'Does not excuse a different category in the same file' {
            $gate = Invoke-PinningGate -Violations @(New-PinViolation -Type 'container-images') -Rule 'dependency-not-pinned/setup-action-versions' -Name 'other-category'
            $gate.ExitCode | Should -Be 1
            $gate.Output | Should -Match 'dependency-not-pinned/container-images'
        }

        It 'Excuses the registered category' {
            $gate = Invoke-PinningGate -Violations @(New-PinViolation -Type 'setup-action-versions') -Rule 'dependency-not-pinned/setup-action-versions' -Name 'excused'
            $gate.ExitCode | Should -Be 0
        }
    }

    Context 'Table format' {
        It 'Generates table output without error' {
            $outputFile = Join-Path $script:TestOutputPath 'report.txt'

            { Export-ComplianceReport -Report $script:MockReport -Format 'table' -OutputPath $outputFile } | Should -Not -Throw
            Test-Path $outputFile | Should -BeTrue
        }
    }

    Context 'CSV format' {
        It 'Generates CSV report' {
            $outputFile = Join-Path $script:TestOutputPath 'report.csv'

            Export-ComplianceReport -Report $script:MockReport -Format 'csv' -OutputPath $outputFile

            Test-Path $outputFile | Should -BeTrue
        }
    }

    Context 'Markdown format' {
        It 'Generates Markdown report' {
            $outputFile = Join-Path $script:TestOutputPath 'report.md'

            Export-ComplianceReport -Report $script:MockReport -Format 'markdown' -OutputPath $outputFile

            Test-Path $outputFile | Should -BeTrue
            $content = Get-Content $outputFile -Raw
            $content | Should -Match '# Dependency Pinning Compliance Report'
        }
    }
}

Describe 'Get-ComplianceReportData' -Tag 'Unit' {
    BeforeAll {
        . $PSScriptRoot/../../security/Test-DependencyPinning.ps1
    }

    Context 'Array coercion operations' {
        It 'Handles empty violations array' {
            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations @() -ScannedFiles @() -TotalDependencies 0

            $result.TotalDependencies | Should -Be 0
            $result.UnpinnedDependencies | Should -Be 0
            $result.PinnedDependencies | Should -Be 0
            $result.ComplianceScore | Should -Be 100.0
        }

        It 'Counts violations correctly with array coercion' {
            $v1 = [DependencyViolation]::new()
            $v1.Type = 'github-actions'
            $v1.Severity = 'High'

            $v2 = [DependencyViolation]::new()
            $v2.Type = 'github-actions'
            $v2.Severity = 'Medium'

            $v3 = [DependencyViolation]::new()
            $v3.Type = 'npm'
            $v3.Severity = 'High'

            $violations = @($v1, $v2, $v3)
            $scannedFiles = @(@{ Path = 'test1.yml' }, @{ Path = 'test2.json' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 3

            $result.TotalDependencies | Should -Be 3
            $result.UnpinnedDependencies | Should -Be 3
        }

        It 'Groups violations by type with array coercion' {
            $v1 = [DependencyViolation]::new()
            $v1.Type = 'github-actions'
            $v1.Severity = 'High'

            $v2 = [DependencyViolation]::new()
            $v2.Type = 'github-actions'
            $v2.Severity = 'Low'

            $v3 = [DependencyViolation]::new()
            $v3.Type = 'npm'
            $v3.Severity = 'Medium'

            $violations = @($v1, $v2, $v3)
            $scannedFiles = @(@{ Path = 'test.yml' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 3

            $result.Summary.Keys | Should -Contain 'github-actions'
            $result.Summary.Keys | Should -Contain 'npm'
            $result.Summary['github-actions'].Total | Should -Be 2
            $result.Summary['npm'].Total | Should -Be 1
        }

        It 'Counts severity levels correctly with array coercion' {
            $violations = @()
            for ($i = 0; $i -lt 4; $i++) {
                $v = [DependencyViolation]::new()
                $v.Type = 'github-actions'
                $v.Severity = switch ($i) {
                    0 { 'High' }
                    1 { 'High' }
                    2 { 'Medium' }
                    3 { 'Low' }
                }
                $violations += $v
            }
            $scannedFiles = @(@{ Path = 'test.yml' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 4

            $result.Summary['github-actions'].High | Should -Be 2
            $result.Summary['github-actions'].Medium | Should -Be 1
            $result.Summary['github-actions'].Low | Should -Be 1
        }

        It 'Handles single violation without PowerShell unrolling' {
            $v = [DependencyViolation]::new()
            $v.Type = 'github-actions'
            $v.Severity = 'High'

            $violations = @($v)
            $scannedFiles = @(@{ Path = 'test.yml' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 1

            $result.TotalDependencies | Should -Be 1
            $result.Summary['github-actions'].Total | Should -Be 1
            $result.Summary['github-actions'].High | Should -Be 1
        }
    }

    Context 'Partial compliance scoring' {
        It 'Computes 60% score for 2 violations out of 5 dependencies' {
            $v1 = [DependencyViolation]::new()
            $v1.Type = 'github-actions'
            $v1.Severity = 'High'
            $v2 = [DependencyViolation]::new()
            $v2.Type = 'github-actions'
            $v2.Severity = 'Medium'

            $violations = @($v1, $v2)
            $scannedFiles = @(@{ Path = 'test.yml' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 5

            $result.ComplianceScore | Should -Be 60.0
            $result.TotalDependencies | Should -Be 5
            $result.PinnedDependencies | Should -Be 3
            $result.UnpinnedDependencies | Should -Be 2
        }

        It 'Computes 90% score for 1 violation out of 10 dependencies' {
            $v = [DependencyViolation]::new()
            $v.Type = 'npm'
            $v.Severity = 'Low'

            $violations = @($v)
            $scannedFiles = @(@{ Path = 'package.json' })

            $result = Get-ComplianceReportData -ScanPath 'TestDrive:/' -Violations $violations -ScannedFiles $scannedFiles -TotalDependencies 10

            $result.ComplianceScore | Should -Be 90.0
            $result.TotalDependencies | Should -Be 10
            $result.PinnedDependencies | Should -Be 9
            $result.UnpinnedDependencies | Should -Be 1
        }
    }
}

Describe 'Main Script Execution' {
    BeforeAll {
        $script:TestScript = Join-Path $PSScriptRoot '../../security/Test-DependencyPinning.ps1'
        $script:TestWorkspaceDir = Join-Path $TestDrive 'test-workspace'
        New-Item -ItemType Directory -Path $script:TestWorkspaceDir -Force | Out-Null

        # Create .github/workflows directory
        $workflowDir = Join-Path $script:TestWorkspaceDir '.github/workflows'
        New-Item -ItemType Directory -Path $workflowDir -Force | Out-Null
    }

    Context 'Array coercion in main execution block' {
        It 'Executes array coercion when scanning files' {
            # Create test workflow file
            $workflowContent = @'
name: Test
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
'@
            Set-Content -Path (Join-Path $script:TestWorkspaceDir '.github/workflows/test.yml') -Value $workflowContent

            $jsonPath = Join-Path $TestDrive 'scan-output.json'

            # Execute script with array coercion operations
            Invoke-DependencyPinningAnalysis -Path $script:TestWorkspaceDir -Format 'json' -OutputPath $jsonPath *>&1 | Out-Null

            # Verify output was created (proves array operations executed)
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            $result.PSObject.Properties.Name | Should -Contain 'ComplianceScore'
        }

        It 'Handles empty scan results with array coercion' {
            # Remove workflow files
            Remove-Item -Path (Join-Path $script:TestWorkspaceDir '.github/workflows/*.yml') -Force -ErrorAction SilentlyContinue

            # Create pinned workflow
            $pinnedContent = @'
name: Pinned
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@8e5e7e5ab8b370d6c329ec480221332ada57f0ab
'@
            Set-Content -Path (Join-Path $script:TestWorkspaceDir '.github/workflows/pinned.yml') -Value $pinnedContent

            $jsonPath = Join-Path $TestDrive 'empty-output.json'

            # Execute with all dependencies pinned (tests zero count array coercion)
            Invoke-DependencyPinningAnalysis -Path $script:TestWorkspaceDir -Format 'json' -OutputPath $jsonPath *>&1 | Out-Null

            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            $result.UnpinnedDependencies | Should -Be 0
        }
    }
}

Describe 'Get-RemediationSuggestion' -Tag 'Unit' {
    Context 'Without -Remediate flag' {
        It 'Returns enable-flag message' {
            $v = [DependencyViolation]::new('f.yml', 1, 'github-actions', 'actions/checkout', 'High', 'desc')
            $v.Version = 'v4'
            $result = Get-RemediationSuggestion -Violation $v
            $result | Should -BeLike '*Enable -Remediate flag*'
        }
    }

    Context 'GitHub Actions with -Remediate' {
        It 'Resolves SHA from API and returns pin suggestion' {
            $v = [DependencyViolation]::new('f.yml', 1, 'github-actions', 'actions/checkout', 'High', 'desc')
            $v.Version = 'v4'
            $fakeSha = 'a'.PadRight(40, 'b')
            Mock Invoke-RestMethod { return @{ sha = $fakeSha } }
            $result = Get-RemediationSuggestion -Violation $v -Remediate
            $result | Should -BeLike "Pin to SHA: uses: actions/checkout@$fakeSha*"
        }

        It 'Returns manual fallback when API throws' {
            $v = [DependencyViolation]::new('f.yml', 1, 'github-actions', 'actions/checkout', 'High', 'desc')
            $v.Version = 'v4'
            Mock Invoke-RestMethod { throw 'API error' }
            Mock Write-SecurityLog {}
            $result = Get-RemediationSuggestion -Violation $v -Remediate
            $result | Should -Be 'Manually research and pin to immutable reference'
        }
    }

    Context 'Non-github-actions type with -Remediate' {
        It 'Returns generic research message' {
            $v = [DependencyViolation]::new('req.txt', 1, 'pip', 'requests', 'Medium', 'desc')
            $v.Version = '2.31.0'
            $result = Get-RemediationSuggestion -Violation $v -Remediate
            $result | Should -BeLike '*Research and pin*pip*'
        }
    }
}
