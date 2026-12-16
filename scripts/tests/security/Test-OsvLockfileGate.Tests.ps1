#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../security/Test-OsvLockfileGate.ps1')

    $script:FixtureRoot = Join-Path $PSScriptRoot '../fixtures/osv-lockfile-gate'
    Mock Write-CIAnnotation {}
    Mock Write-Host {}

    function New-OsvDocument {
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [object]$Document
        )

        $path = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).json"
        [IO.File]::WriteAllText(
            $path,
            (ConvertTo-Json -InputObject $Document -Depth 20 -Compress),
            [Text.UTF8Encoding]::new($false)
        )
        return $path
    }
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

        It 'Fails for a MAL- identifier that appears only in a group' {
            $path = New-OsvDocument -Document @{
                results = @(
                    @{
                        packages = @(
                            @{
                                groups = @(@{ ids = @('MAL-2026-0003') })
                            }
                        )
                    }
                )
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.MalwareIdentifiers | Should -Be @('MAL-2026-0003')
        }
    }

    Context 'when the scan finds only ordinary vulnerabilities' {
        It 'Passes and leaves them with their existing owners' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'ordinary-vulnerability.json') -ScannerExitCode 1

            $verdict.Passed | Should -BeTrue
            $verdict.MalwareIdentifiers | Should -BeNullOrEmpty
            $verdict.AdvisoryCount | Should -Be 1
        }

        It 'Fails when exit 0 contradicts ordinary advisory records' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'ordinary-vulnerability.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'exited 0'
        }

        It 'Counts one vulnerability without counting an unrelated ordinary group identifier' {
            $path = New-OsvDocument -Document @{
                results = @(
                    @{
                        packages = @(
                            @{
                                vulnerabilities = @(@{ id = 'GHSA-aaaa-bbbb-cccc' })
                                groups = @(@{ ids = @('OSV-2026-0001') })
                            }
                        )
                    }
                )
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeTrue
            $verdict.AdvisoryCount | Should -Be 1
        }
    }

    Context 'when the scan is clean' {
        It 'Passes for an empty results array' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'clean.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeTrue
            $verdict.AdvisoryCount | Should -Be 0
        }

        It 'Rejects a single-element top-level array instead of treating it as the object inside' {
            $path = New-OsvDocument -Document @(@{ results = @() })

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'root must be a JSON object'
        }

        It 'Ignores unrelated metadata fields named id' {
            $path = New-OsvDocument -Document @{
                id      = 'MAL-metadata'
                results = @(
                    @{
                        id       = 'MAL-result-metadata'
                        metadata = @{ id = 'MAL-nested-metadata' }
                        packages = @()
                    }
                )
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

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

        It 'Fails when exit code 1 lists only an ordinary group identifier' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{
                                groups = @(@{ ids = @('OSV-2026-0002') })
                            })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'lists no advisories'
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

        It 'Fails strict JSON containing <Kind>' -ForEach @(
            @{ Kind = 'a trailing comma'; Json = '{"results":[],"metadata":{},}' }
            @{ Kind = 'a comment'; Json = '{"results":[] /* unsupported */}' }
        ) {
            $path = Join-Path $TestDrive "$([guid]::NewGuid().ToString('N')).json"
            Set-Content -LiteralPath $path -Value $Json -Encoding utf8NoBOM -NoNewline

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'not valid JSON'
        }

        It 'Fails when the document has no results array' {
            $verdict = Test-OsvLockfileGate -ResultPath (Join-Path $script:FixtureRoot 'no-results.json') -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'contain a results array'
        }

        It 'Fails when results is an object instead of an array' {
            $path = New-OsvDocument -Document @{ results = @{} }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'results array'
        }

        It 'Fails when a result record is not an object' {
            $path = New-OsvDocument -Document @{ results = @('not-an-object') }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'result 0 must be an object'
        }

        It 'Fails when a result record has no typed packages array' {
            $path = New-OsvDocument -Document @{ results = @(@{ packages = @{} }) }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'packages array'
        }

        It 'Fails when a package record is not an object' {
            $path = New-OsvDocument -Document @{ results = @(@{ packages = @('not-an-object') }) }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'package 0 must be an object'
        }

        It 'Fails when the nested package identity is a string' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ package = 'example-package' })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'package identity must be an object'
        }

        It 'Fails when supplied package identity <Field> is not a string' -ForEach @(
            @{ Field = 'name'; Value = 42 }
            @{ Field = 'ecosystem'; Value = @('npm') }
            @{ Field = 'purl'; Value = @{ package = 'example' } }
            @{ Field = 'version'; Value = $true }
        ) {
            $packageIdentity = @{}
            $packageIdentity[$Field] = $Value
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ package = $packageIdentity })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match "identity $Field must be a string"
        }

        It 'Accepts absent optional package identity fields' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ package = @{} })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 0

            $verdict.Passed | Should -BeTrue
        }

        It 'Fails when a vulnerability record is not an object' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ vulnerabilities = @('not-an-object') })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'vulnerability 0 must be an object'
        }

        It 'Fails when a vulnerability id is blank' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ vulnerabilities = @(@{ id = '   ' }) })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'id must be a nonblank string'
        }

        It 'Fails when aliases is not an array of strings' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{
                                vulnerabilities = @(@{ id = 'GHSA-aaaa-bbbb-cccc'; aliases = 'MAL-2026-0004' })
                            })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'aliases must be an array'
        }

        It 'Fails when a group record is malformed' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ groups = @(@{ ids = 'MAL-2026-0005' }) })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'group 0 must be an object with an ids array'
        }

        It 'Fails when a group id is blank' {
            $path = New-OsvDocument -Document @{
                results = @(@{
                        packages = @(@{ groups = @(@{ ids = @('') }) })
                    })
            }

            $verdict = Test-OsvLockfileGate -ResultPath $path -ScannerExitCode 1

            $verdict.Passed | Should -BeFalse
            $verdict.Reason | Should -Match 'id 0 must be a nonblank string'
        }
    }
}
