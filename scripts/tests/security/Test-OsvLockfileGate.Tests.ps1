#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../security/Test-OsvLockfileGate.ps1')

    $script:FixtureRoot = Join-Path $PSScriptRoot '../fixtures/osv-lockfile-gate'
    Mock Write-CIAnnotation {}
    Mock Write-Host {}
}

Describe 'Test-OsvLockfileGate' -Tag 'Unit' {
    Context 'when the scan finds a malicious package' {
        It 'Fails for a MAL- advisory identifier' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'malware-id.json') -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.MalwareIdentifiers | Should -Be @('MAL-2026-0001')
        }

        It 'Names the identifier, package, and lockfile in the reason' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'malware-id.json') -ScannerExitCode 1

            $verdict.Reason | Should -Match 'MAL-2026-0001 \(example-malicious-package@1\.0\.0 in package-lock\.json\)'
        }

        It 'Fails for a MAL- alias attached to an ordinary advisory' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'malware-alias.json') -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.MalwareIdentifiers | Should -Be @('MAL-2026-0002')
        }

        It 'Decides from the document when the exit code reports a clean scan' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'malware-id.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
        }
    }

    Context 'when the scan finds only ordinary vulnerabilities' {
        It 'Passes and leaves them with their existing owners' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'ordinary-vulnerability.json') -ScannerExitCode 1

            $verdict.Passed | Should -BeTrue
            $verdict.MalwareIdentifiers | Should -BeNullOrEmpty
            $verdict.AdvisoryCount | Should -Be 1
        }
    }

    Context 'when the scan is clean' {
        It 'Passes for an empty results array' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'clean.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeTrue
            $verdict.AdvisoryCount | Should -Be 0
        }
    }

    Context 'when the scanner did not complete' {
        It 'Fails for exit code <_> even when the document looks clean' -ForEach @(127, 128, 2) {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'clean.json') -ScannerExitCode $_

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match "exited with code $_"
        }

        It 'Fails when exit code 1 reports findings but lists no advisories' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'clean.json') -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
        }

        It 'Fails when the result file is missing' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $TestDrive 'absent-results.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'no result file'
        }

        It 'Fails when the result file is empty rather than treating it as clean' {
            $emptyPath = Join-Path $TestDrive 'empty-results.json'
            Set-Content -LiteralPath $emptyPath -Value '' -NoNewline

            $verdict = Test-OsvLockfileGate -ResultPath $emptyPath -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'is empty'
        }

        It 'Fails when the output is not parseable JSON' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'invalid-unparsable.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'not valid JSON'
        }

        It 'Fails when the document has no results array' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'no-results.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'no results array'
        }
    }
}
