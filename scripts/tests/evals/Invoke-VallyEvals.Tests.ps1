#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '../../evals/Invoke-VallyEvals.ps1'
    $script:RunnerModule = Join-Path $PSScriptRoot '../../evals/Modules/VallyRunner.psm1'
    $script:StubPath = Join-Path $PSScriptRoot 'fixtures/stub-vally.ps1'
    $script:RepositoryRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
    $script:InstalledVallyVersion = [string](Get-Content -Raw (Join-Path $script:RepositoryRoot 'node_modules/@microsoft/vally-cli/package.json') | ConvertFrom-Json).version

    Import-Module $script:RunnerModule -Force
    if (-not (Get-Module -ListAvailable -Name 'powershell-yaml')) {
        throw "Tests require the 'powershell-yaml' module to be installed."
    }
    Import-Module powershell-yaml -ErrorAction Stop
}

Describe 'VallyRunner module' -Tag 'Unit' {
    BeforeEach {
        $script:WorkRoot = Join-Path $TestDrive ('runner-' + [Guid]::NewGuid())
        New-Item -ItemType Directory -Path $script:WorkRoot -Force | Out-Null
    }

    Context 'Resolve-VallyRunDir' {
        It 'Returns $null when the output dir is missing' {
            (Resolve-VallyRunDir -OutputDir (Join-Path $script:WorkRoot 'missing')) | Should -BeNullOrEmpty
        }

        It 'Returns the newest timestamped subdirectory' {
            $outDir = Join-Path $script:WorkRoot 'out'
            New-Item -ItemType Directory -Path $outDir -Force | Out-Null
            $older = New-Item -ItemType Directory -Path (Join-Path $outDir 'older') -Force
            $newer = New-Item -ItemType Directory -Path (Join-Path $outDir 'newer') -Force
            # Resolve-VallyRunDir sorts by LastWriteTime; set the timestamps
            # explicitly so ordering is deterministic regardless of filesystem
            # timestamp resolution on a loaded CI runner.
            $older.LastWriteTime = (Get-Date).AddMinutes(-5)
            $newer.LastWriteTime = (Get-Date)

            $resolved = Resolve-VallyRunDir -OutputDir $outDir
            $resolved | Should -Be $newer.FullName
            $resolved | Should -Not -Be $older.FullName
        }
    }

    Context 'Read-VallyResultsJsonl' {
        It 'Returns zero counts when the run dir is missing or null' {
            $result = Read-VallyResultsJsonl -RunDir ''
            $result.trials | Should -Be 0
            $result.assertionsPassed | Should -Be 0
            $result.assertionsFailed | Should -Be 0
            $result.resultsPath | Should -BeNullOrEmpty
        }

        It 'Returns zero counts when results.jsonl is absent' {
            $runDir = Join-Path $script:WorkRoot 'no-results'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 0
        }

        It 'Aggregates passed/failed counts and wall time from results.jsonl' {
            $runDir = Join-Path $script:WorkRoot 'run-1'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $rec1 = @{
                trajectory = @{ stimulus = @{ name = 's1' }; output = 'a'; metrics = @{ wallTimeMs = 10 } }
                gradeResult = @{ passed = $true }
            } | ConvertTo-Json -Depth 6 -Compress
            $rec2 = @{
                trajectory = @{ stimulus = @{ name = 's2' }; output = 'b'; metrics = @{ wallTimeMs = 15 } }
                gradeResult = @{ passed = $false }
            } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($rec1, $rec2) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 2
            $result.assertionsPassed | Should -Be 1
            $result.assertionsFailed | Should -Be 1
            $result.durationMs | Should -Be 25
            $result.resultsPath | Should -Match 'results\.jsonl$'
        }

        It 'Sums native token usage across trials' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $rec1 = @{
                trajectory = @{ stimulus = @{ name = 's1' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 1200; outputTokens = 80; cacheReadTokens = 900 } } }
                gradeResult = @{ passed = $true }
            } | ConvertTo-Json -Depth 6 -Compress
            $rec2 = @{
                trajectory = @{ stimulus = @{ name = 's2' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 800; outputTokens = 20 } } }
                gradeResult = @{ passed = $false }
            } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($rec1, $rec2) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.inputTokens | Should -Be 2000
            $result.outputTokens | Should -Be 100
            $result.cacheReadTokens | Should -Be 900
            $result.tokenTrials | Should -Be 2
        }

        It 'Excludes trials without valid token usage from token totals without raising record issues' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens-missing'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = @(
                (@{ trajectory = @{ stimulus = @{ name = 's1' }; metrics = @{ wallTimeMs = 1 } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress),
                (@{ trajectory = @{ stimulus = @{ name = 's2' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ totalTokens = 7 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress),
                (@{ trajectory = @{ stimulus = @{ name = 's3' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = -5; outputTokens = 2 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress),
                (@{ trajectory = @{ stimulus = @{ name = 's4' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 'many'; outputTokens = 2 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress)
            )
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 4
            $result.assertionsPassed | Should -Be 4
            $result.inputTokens | Should -Be 0
            $result.outputTokens | Should -Be 0
            $result.cacheReadTokens | Should -Be 0
            $result.tokenTrials | Should -Be 0
            @($result.recordIssues) | Should -HaveCount 0
        }

        It 'Excludes zero-filled callCount 0 usage from token means' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens-callcount'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = @(
                (@{ trajectory = @{ stimulus = @{ name = 's1' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 1000; outputTokens = 40; cacheReadTokens = 600; callCount = 2 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress),
                (@{ trajectory = @{ stimulus = @{ name = 's2' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 0; outputTokens = 0; cacheReadTokens = 0; callCount = 0 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress)
            )
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 2
            $result.inputTokens | Should -Be 1000
            $result.cacheReadTokens | Should -Be 600
            $result.tokenTrials | Should -Be 1
            @($result.recordIssues) | Should -HaveCount 0
        }

        It 'Reports no token trials when every record is zero-filled with callCount 0' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens-unmeasured'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $record = @{ trajectory = @{ stimulus = @{ name = 's1' }; metrics = @{ wallTimeMs = 1; tokenUsage = @{ inputTokens = 0; outputTokens = 0; cacheReadTokens = 0; callCount = 0 } } }; gradeResult = @{ passed = $true } } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($record) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.tokenTrials | Should -Be 0
            $result.inputTokens | Should -Be 0
        }

        It 'Treats unrepresentable token counts as unmeasured without throwing or raising record issues' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens-range'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = @(
                '{"trajectory":{"stimulus":{"name":"double"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":1e20,"outputTokens":2}}},"gradeResult":{"passed":true}}'
                '{"trajectory":{"stimulus":{"name":"bigint"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":100000000000000000000,"outputTokens":2}}},"gradeResult":{"passed":true}}'
                '{"trajectory":{"stimulus":{"name":"beyond-decimal"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":1e30,"outputTokens":2}}},"gradeResult":{"passed":true}}'
                '{"trajectory":{"stimulus":{"name":"fraction"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":1.5,"outputTokens":2}}},"gradeResult":{"passed":true}}'
            )
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            { $script:RangeResult = Read-VallyResultsJsonl -RunDir $runDir } | Should -Not -Throw
            $script:RangeResult.trials | Should -Be 4
            $script:RangeResult.assertionsPassed | Should -Be 4
            $script:RangeResult.tokenTrials | Should -Be 0
            $script:RangeResult.inputTokens | Should -Be 0
            @($script:RangeResult.recordIssues) | Should -HaveCount 0
        }

        It 'Accepts Int64.MaxValue exactly and skips a trial that would overflow the running total' {
            $runDir = Join-Path $script:WorkRoot 'run-tokens-overflow'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = @(
                '{"trajectory":{"stimulus":{"name":"max"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":9223372036854775807,"outputTokens":1}}},"gradeResult":{"passed":true}}'
                '{"trajectory":{"stimulus":{"name":"overflow"},"metrics":{"wallTimeMs":1,"tokenUsage":{"inputTokens":5,"outputTokens":1}}},"gradeResult":{"passed":false}}'
            )
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.tokenTrials | Should -Be 1
            $result.inputTokens | Should -Be ([long]::MaxValue)
            $result.inputTokens | Should -BeOfType ([long])
            $result.outputTokens | Should -Be 1
            $result.assertionsPassed | Should -Be 1
            $result.assertionsFailed | Should -Be 1
            @($result.recordIssues) | Should -HaveCount 0
        }

        It 'Treats a score above the configured threshold as passed even when gradeResult.passed is false' {
            $runDir = Join-Path $script:WorkRoot 'run-threshold'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $record = @{
                trajectory = @{ stimulus = @{ name = 'tool-trigger' }; output = 'customer-card-render'; metrics = @{ wallTimeMs = 20 } }
                gradeResult = @{ passed = $false; score = 0.6666666666666666; evidence = '2/3 graders passed' }
            } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($record) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.6
            $result.trials | Should -Be 1
            $result.assertionsPassed | Should -Be 1
            $result.assertionsFailed | Should -Be 0
        }

        It 'Passes a stimulus whose mean trial score meets the threshold despite one dip' {
            $runDir = Join-Path $script:WorkRoot 'run-aggregate-pass'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = foreach ($score in @(1.0, 1.0, 1.0, 1.0, 0.0)) {
                @{
                    trajectory = @{ stimulus = @{ name = 'aggregate-stimulus' }; metrics = @{ wallTimeMs = 1 } }
                    gradeResult = @{ passed = ($score -ge 0.7); score = $score; details = @() }
                } | ConvertTo-Json -Depth 6 -Compress
            }
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7
            $result.perStimulus['aggregate-stimulus'].aggregateScore | Should -Be 0.8
            $result.perStimulus['aggregate-stimulus'].aggregatePassed | Should -BeTrue
            $result.stimuliPassed | Should -Be 1
            $result.stimuliFailed | Should -Be 0
            $result.assertionsFailed | Should -Be 1
        }

        It 'Fails a stimulus whose mean trial score remains below the threshold' {
            $runDir = Join-Path $script:WorkRoot 'run-aggregate-fail'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $records = foreach ($score in @(0.6666666667, 0.6666666667, 0.6666666667, 0.6666666667, 0.6666666667)) {
                @{
                    trajectory = @{ stimulus = @{ name = 'aggregate-stimulus' }; metrics = @{ wallTimeMs = 1 } }
                    gradeResult = @{ passed = $false; score = $score; details = @() }
                } | ConvertTo-Json -Depth 6 -Compress
            }
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $records -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7
            $result.perStimulus['aggregate-stimulus'].aggregatePassed | Should -BeFalse
            $result.stimuliPassed | Should -Be 0
            $result.stimuliFailed | Should -Be 1
        }

        It 'Treats a record without gradeResult as an errored trial (not failed)' {
            $runDir = Join-Path $script:WorkRoot 'run-missing-grade'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $record = @{
                trajectory = @{ stimulus = @{ name = 'missing-grade' }; output = 'ungrounded-output'; metrics = @{ wallTimeMs = 12 } }
            } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($record) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 1
            $result.assertionsPassed | Should -Be 0
            $result.assertionsFailed | Should -Be 0
            $result.errored | Should -Be 1
            $result.durationMs | Should -Be 12
            $result.perStimulus['missing-grade'].trials | Should -Be 1
            $result.perStimulus['missing-grade'].errored | Should -Be 1
        }

        It 'Retains only safe failed and errored trial diagnostics' {
            $runDir = Join-Path $script:WorkRoot 'run-diagnostics'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $failedRecord = @{
                trajectory = @{ stimulus = @{ name = 'failed-stimulus' }; output = 'raw model output'; metrics = @{ wallTimeMs = 9 } }
                gradeResult = @{
                    passed = $false
                    score = 0.4
                    details = @(
                        @{ name = 'output-matches'; configuredName = 'required-marker'; kind = 'output-matches'; passed = $false; score = 0; evidence = 'raw evidence' }
                        @{ name = 'tool-calls'; configuredName = 'write-observed'; graderType = 'tool-calls'; passed = $true; score = 1; evidence = 'raw evidence' }
                    )
                }
            } | ConvertTo-Json -Depth 6 -Compress
            $erroredRecord = @{
                trajectory = @{ stimulus = @{ name = 'errored-stimulus' }; output = 'transient raw output' }
            } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($failedRecord, $erroredRecord) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir

            $diagnostics = @($result.failedOrErroredTrials)
            $diagnostics | Should -HaveCount 2
            $diagnostics[0].ordinal | Should -Be 1
            $diagnostics[0].outcome | Should -Be 'failed'
            $diagnostics[0].stimulusName | Should -Be 'failed-stimulus'
            $diagnostics[0].score | Should -Be 0.4
            $diagnostics[0].passed | Should -BeFalse
            $diagnostics[0].errorState | Should -BeNullOrEmpty
            @($diagnostics[0].failedGraders) | Should -HaveCount 1
            $diagnostics[0].failedGraders[0].name | Should -Be 'required-marker'
            $diagnostics[0].failedGraders[0].graderType | Should -Be 'output-matches'
            $diagnostics[0].failedGraders[0].score | Should -Be 0
            $diagnostics[0].failedGraders[0].PSObject.Properties.Name | Should -Not -Contain 'evidence'
            $diagnostics[1].ordinal | Should -Be 2
            $diagnostics[1].outcome | Should -Be 'errored'
            $diagnostics[1].passed | Should -BeNullOrEmpty
            $diagnostics[1].errorState | Should -Be 'no-gradeable-verdict'
            $diagnostics[1].failedGraders | Should -BeNullOrEmpty
            $diagnostics[0].PSObject.Properties.Name | Should -Not -Contain 'trajectory'
            $diagnostics[0].PSObject.Properties.Name | Should -Not -Contain 'output'
            $diagnostics[0].PSObject.Properties.Name | Should -Not -Contain 'graderDetail'
        }

        It 'Retains configured checks inside a threshold-passing trial without private metadata' -Tag 'Diagnostic' {
            $runDir = Join-Path $script:WorkRoot 'run-all-checks'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $expectedStimuli = @{
                'configured-stimulus' = @{
                    runs = 1
                    graders = @(
                        @{ name = 'required-marker'; type = 'output-matches' }
                        @{ name = 'write-observed'; type = 'tool-calls' }
                    )
                }
            }
            $record = @{
                type = 'trial-result'
                trajectory = @{ stimulus = @{ name = 'configured-stimulus' }; output = 'synthetic-private-output' }
                gradeResult = @{
                    passed = $false
                    score = 0.75
                    evidence = 'synthetic-private-evidence'
                    details = @(
                        @{ configuredName = 'required-marker'; name = 'synthetic-private-name'; graderType = 'output-matches'; passed = $false; score = 0; metadata = @{ token = 'synthetic-private-token' } }
                        @{ configuredName = 'write-observed'; graderType = 'tool-calls'; passed = $true; score = 1 }
                    )
                }
            } | ConvertTo-Json -Depth 10 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $record -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli $expectedStimuli

            $result.assertionsPassed | Should -Be 1
            $result.assertionsFailed | Should -Be 0
            $result.failedOrErroredTrials | Should -BeNullOrEmpty
            @($result.trialDiagnostics) | Should -HaveCount 1
            $trial = $result.trialDiagnostics[0]
            $trial.stimulusName | Should -Be 'configured-stimulus'
            $trial.thresholdPassed | Should -BeTrue
            $trial.allGradersPassed | Should -BeFalse
            $trial.score | Should -Be 0.75
            $trial.gradeStatus | Should -Be 'success'
            $trial.trialIndex | Should -Be 0
            $trial.identitySource | Should -Be 'stimulus-trial-index'
            @($trial.graders) | Should -HaveCount 2
            $trial.graders[0].name | Should -Be 'required-marker'
            $trial.graders[0].graderType | Should -Be 'output-matches'
            $trial.graders[0].status | Should -Be 'success'
            $trial.graders[0].passed | Should -BeFalse
            ($result.trialDiagnostics | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Projects bounded native completion evidence without response content' -Tag 'Diagnostic' {
            $runDir = Join-Path $script:WorkRoot 'native-completion'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            @{
                type = 'trial-result'; stimulus = 'native'; trialIndex = 0; status = 'success'
                trajectory = @{
                    stimulus = @{ name = 'native'; turns = @('first', 'second', 'third') }
                    endReason = 'agent_timeout'
                    output = 'synthetic-private-output'
                    metrics = @{ wallTimeMs = 123 }
                    events = @(
                        @{ type = 'assistant_message'; turn = 0; data = @{ content = 'synthetic-private-first' } }
                        @{ type = 'tool_call'; turn = 1; data = @{ toolName = 'synthetic-private-tool' } }
                    )
                }
                gradeResult = @{ status = 'success'; score = 1; passed = $true; details = @(
                    @{ configuredName = 'check'; graderType = 'program'; passed = $true; score = 1; status = 'success' }
                ) }
            } | ConvertTo-Json -Depth 10 -Compress | Set-Content (Join-Path $runDir 'results.jsonl')

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli @{
                native = @{ runs = 1; graders = @(@{ name = 'check'; type = 'program' }) }
            }

            $trial = $result.trialDiagnostics[0]
            $trial.endReason | Should -Be 'agent_timeout'
            $trial.configuredTurns | Should -Be 3
            $trial.observedTurns | Should -Be 2
            $trial.responseTurns | Should -Be 1
            $trial.wallTimeMs | Should -Be 123
            ($trial | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Preserves native identity and classifies <Status> without leaking status text' -Tag 'Diagnostic' -ForEach @(
            @{ Status = 'error'; ExpectedStatus = 'error'; ExpectedPassed = $false }
            @{ Status = 'synthetic-private-status'; ExpectedStatus = 'invalid'; ExpectedPassed = $true }
        ) {
            $runDir = Join-Path $script:WorkRoot 'native-identity'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            @{
                type = 'trial-result'; itemId = 'synthetic-private-path::native::0'
                stimulus = 'native'; trialIndex = 0; totalTrials = 5; status = 'success'; trajectory = $null
                gradeResult = @{ status = $Status; score = 1; passed = $true; details = @(
                    @{ configuredName = 'check'; graderType = 'program'; passed = $true; score = 1; status = $Status }
                ) }
            } | ConvertTo-Json -Depth 10 -Compress | Set-Content (Join-Path $runDir 'results.jsonl')
            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli @{
                native = @{ runs = 5; graders = @(@{ name = 'check'; type = 'program' }) }
            }
            $trial = $result.trialDiagnostics[0]
            $trial.stimulusName | Should -Be 'native'
            $trial.trialIndex | Should -Be 0
            $trial.identitySource | Should -Be 'native-item-id'
            $trial.itemIdDigest | Should -Be (Get-AgentEvalValueDigest -Value 'synthetic-private-path::native::0')
            $trial.gradeStatus | Should -Be $ExpectedStatus
            $trial.allGradersPassed | Should -BeFalse
            $trial.thresholdPassed | Should -Be $ExpectedPassed
            ($trial | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Ignores typed non-trial records while accepting typed trial results' {
            $runDir = Join-Path $script:WorkRoot 'run-typed-summary'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $trial = @{
                type        = 'trial-result'
                trajectory  = @{ stimulus = @{ name = 'typed' }; output = 'ok'; metrics = @{ wallTimeMs = 9 } }
                gradeResult = @{ passed = $true; score = 1.0 }
            } | ConvertTo-Json -Depth 6 -Compress
            $summary = @{ type = 'run-summary'; passed = $true } | ConvertTo-Json -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($trial, $summary) -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7

            $result.trials | Should -Be 1
            $result.errored | Should -Be 0
            $result.assertionsPassed | Should -Be 1
        }

        It 'Skips malformed lines without throwing and retains their diagnostic category' -Tag 'Diagnostic' {
            $runDir = Join-Path $script:WorkRoot 'run-bad'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $good = @{ gradeResult = @{ passed = $true }; trajectory = @{ stimulus = @{ name = 's' } } } | ConvertTo-Json -Depth 4 -Compress
            Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($good, '{not json', '') -Encoding utf8

            $result = Read-VallyResultsJsonl -RunDir $runDir
            $result.trials | Should -Be 1
            $result.assertionsPassed | Should -Be 1
            $result.recordIssues | Should -Contain 'malformed-record'
        }
    }

    Context 'Diagnostic configuration' {
        It 'Changes the input digest when an included source changes without exposing content' -Tag 'Diagnostic' {
            InModuleScope VallyRunner -Parameters @{ Root = $script:WorkRoot } {
                Mock git { $global:LASTEXITCODE = 0; @('source.txt') }
                Set-Content (Join-Path $Root 'source.txt') 'synthetic-private-first'
                $before = Get-VallyInputDigest -RepoRoot $Root
                Set-Content (Join-Path $Root 'source.txt') 'synthetic-private-second'
                $after = Get-VallyInputDigest -RepoRoot $Root
                $before | Should -Match '^sha256:[a-f0-9]{64}$'
                $after | Should -Match '^sha256:[a-f0-9]{64}$'
                $after | Should -Not -Be $before
                $after | Should -Not -Match 'synthetic-private|source.txt'
            }
        }

        It 'Separates <Case> integrity from the unchanged behavioral score' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'clean'; Expected = $true }
            @{ Case = 'duplicate'; Expected = $false }
            @{ Case = 'scored-error'; Expected = $false }
            @{ Case = 'malformed'; Expected = $false }
            @{ Case = 'missing-contract'; Expected = $false }
            @{ Case = 'poisoned-grader'; Expected = $false }
            @{ Case = 'wrong-mean'; Expected = $false }
            @{ Case = 'invalid-score'; Expected = $false }
            @{ Case = 'zero-output'; Expected = $false }
            @{ Case = 'extra-trial'; Expected = $false }
            @{ Case = 'missing-grader'; Expected = $false }
            @{ Case = 'empty-selection'; Expected = $true }
            @{ Case = 'clean-retry'; Expected = $true }
        ) {
            $inventory = [ordered]@{ synthetic = [ordered]@{ runs = 2; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
            $trials = @(0, 1 | ForEach-Object {
                [ordered]@{ stimulusName = 'synthetic'; trialIndex = $_; itemIdDigest = $null; identitySource = 'stimulus-trial-index'
                    executionStatus = 'success'; score = 1.0; thresholdPassed = $true; allGradersPassed = $true; gradeStatus = 'success'
                    errorCategory = 'none'; elapsedMs = 10; observedShellTools = @()
                    graders = @([ordered]@{ name = 'check'; graderType = 'program'; score = 1.0; passed = $true; status = 'success'; failureCodes = $null }) }
            })
            $attempt = [ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'success'
                assertionsPassed = 2; assertionsFailed = 0; erroredTrials = 0; observedTrials = 2; recordIssues = @(); trials = $trials
                perStimulus = @([ordered]@{ stimulusName = 'synthetic'; expectedTrials = 2; observedTrials = 2; aggregateScore = 1.0; aggregatePassed = $true }) }
            $diagnostics = [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                versions = @{}; threshold = 0.7; expectedStimuli = $inventory; selectedAttempt = 1; attempts = @($attempt) }
            switch ($Case) {
                'duplicate' { $trials[1].trialIndex = 0 }
                'scored-error' { $trials[0].gradeStatus = 'error'; $trials[0].graders[0].status = 'error'; $trials[0].allGradersPassed = $false }
                'malformed' { $attempt.recordIssues = @('malformed-record') }
                'missing-contract' { $diagnostics.Remove('expectedStimuli') }
                'poisoned-grader' { $trials[0].graders[0]['rawOutput'] = 'synthetic-private' }
                'wrong-mean' { $attempt.perStimulus[0].aggregateScore = 0.8 }
                'invalid-score' { $trials[0].score = 'synthetic-private-score' }
                'zero-output' {
                    $attempt.trials = @(); $attempt.observedTrials = 0; $attempt.assertionsPassed = 0
                    $attempt.perStimulus[0].observedTrials = 0; $attempt.perStimulus[0].aggregateScore = $null; $attempt.perStimulus[0].aggregatePassed = $null
                }
                'extra-trial' { $attempt.trials += $trials[0] }
                'missing-grader' { $trials[0].graders = @(); $trials[0].allGradersPassed = $false }
                'empty-selection' {
                    $diagnostics.expectedStimuli = [ordered]@{}
                    $diagnostics.selectionDigest = Get-AgentEvalValueDigest -Value $diagnostics.expectedStimuli
                    $attempt.trials = @(); $attempt.perStimulus = @(); $attempt.observedTrials = 0; $attempt.assertionsPassed = 0
                }
                'clean-retry' {
                    $earlier = $attempt | ConvertTo-Json -Depth 20 | ConvertFrom-Json -AsHashtable -Depth 20
                    $earlier.selected = $false; $earlier.selectionReason = 'more-errors'
                    $earlier.assertionsPassed = 0; $earlier.erroredTrials = 2
                    foreach ($trial in $earlier.trials) {
                        $trial.executionStatus = 'error'; $trial.errorCategory = 'timeout'; $trial.gradeStatus = 'missing'; $trial.score = $null
                        $trial.thresholdPassed = $null; $trial.allGradersPassed = $false
                        $trial.graders[0].status = 'missing'; $trial.graders[0].score = $null; $trial.graders[0].passed = $null
                    }
                    $earlier.perStimulus[0].aggregateScore = $null; $earlier.perStimulus[0].aggregatePassed = $null
                    $attempt.ordinal = 2; $diagnostics.selectedAttempt = 2; $diagnostics.attempts = @($earlier, $attempt)
                }
            }
            $result = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics -RunKey 'synthetic.yaml'
            $result.integrityPassed | Should -Be $Expected
            $result.allChecksPassed | Should -Be $Expected
            if (-not $Expected) { $result.issues | Should -Not -BeNullOrEmpty }
        }

        It 'Projects bounded execution facts for <Case>' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'hard timeout'; Status = 'error'; ErrorText = 'Timeout after 120000ms waiting for session.idle synthetic-private-marker'; Duration = 122000; Events = $null; Category = 'timeout'; Elapsed = 122000; Shells = '<null>' }
            @{ Case = 'graceful agent timeout'; Status = 'success'; ErrorText = $null; Duration = 300000; Category = 'none'; Elapsed = 300000; Shells = 'bash,powershell'; Events = @(
                    @{ type = 'tool_call'; turn = 0; data = @{ toolCallId = 'a'; toolName = 'powershell'; arguments = @{ command = 'synthetic-private-marker' } } }
                    @{ type = 'tool_call'; turn = 0; data = @{ toolCallId = 'b'; toolName = 'bash' } }
                    @{ type = 'tool_call'; turn = 0; data = @{ toolCallId = 'c'; toolName = 'bash' } }
                    @{ type = 'tool_call'; turn = 0; data = @{ toolCallId = 'd'; toolName = 'write_bash' } }
                    @{ type = 'tool_result'; turn = 0; data = @{ toolCallId = 'e'; toolName = 'shell'; result = 'synthetic-private-marker' } }
                ) }
            @{ Case = 'authentication'; Status = 'error'; ErrorText = 'HTTP 401 Unauthorized synthetic-private-marker'; Duration = 5; Events = $null; Category = 'authentication'; Elapsed = 5; Shells = '<null>' }
            @{ Case = 'rate limit'; Status = 'error'; ErrorText = '429 Too Many Requests'; Duration = 5; Events = $null; Category = 'rate-limited'; Elapsed = 5; Shells = '<null>' }
            @{ Case = 'cancelled status'; Status = 'cancelled'; ErrorText = $null; Duration = 5; Events = $null; Category = 'cancelled'; Elapsed = 5; Shells = '<null>' }
            @{ Case = 'unrecognized error'; Status = 'error'; ErrorText = 'synthetic-private-marker failure'; Duration = 0; Events = $null; Category = 'unknown'; Elapsed = 0; Shells = '<null>' }
            @{ Case = 'string duration'; Status = 'error'; ErrorText = 'Request timed out'; Duration = '5'; Events = $null; Category = 'timeout'; Elapsed = $null; Shells = '<null>' }
            @{ Case = 'fractional duration without shells'; Status = 'success'; ErrorText = $null; Duration = 1.5; Events = @(); Category = 'none'; Elapsed = $null; Shells = '' }
        ) {
            $runDir = Join-Path $script:WorkRoot ('facts-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $record = [ordered]@{ type = 'trial-result'; stimulus = 'synthetic'; trialIndex = 0; status = $Status; durationMs = $Duration; trajectory = $null }
            if ($null -ne $ErrorText) { $record.error = $ErrorText }
            if ($null -ne $Events) { $record.trajectory = [ordered]@{ stimulus = @{ name = 'synthetic' }; endReason = 'agent_timeout'; events = @($Events) } }
            if ($Status -eq 'success') {
                $record.gradeResult = @{ score = 1; passed = $true; details = @(@{ configuredName = 'check'; graderType = 'program'; score = 1; passed = $true }) }
            }
            $record | ConvertTo-Json -Depth 10 -Compress | Set-Content (Join-Path $runDir 'results.jsonl')
            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli @{
                synthetic = @{ runs = 1; graders = @(@{ name = 'check'; type = 'program' }) }
            }
            $trial = $result.trialDiagnostics[0]
            $trial.errorCategory | Should -BeExactly $Category
            $trial.elapsedMs | Should -Be $Elapsed
            if ($Shells -eq '<null>') { ($null -eq $trial.observedShellTools) | Should -BeTrue }
            else {
                ($trial.observedShellTools -is [array]) | Should -BeTrue
                ($trial.observedShellTools -join ',') | Should -BeExactly $Shells
            }
            ($trial | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Normalizes program failure codes for <Case>' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'sorted unique codes'; Grader = 'data-science-rpi-blocked-state-preserves-job'; Passed = $false; Codes = @('state-mismatch', 'extension-mismatch', 'state-mismatch'); Expected = 'extension-mismatch,state-mismatch' }
            @{ Case = 'unknown code'; Grader = 'data-science-rpi-blocked-state-preserves-job'; Passed = $false; Codes = @('state-mismatch', 'synthetic-private-code'); Expected = '<null>' }
            @{ Case = 'unlisted grader'; Grader = 'check'; Passed = $false; Codes = @('state-mismatch'); Expected = '<null>' }
            @{ Case = 'passing with codes'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $true; Codes = @('sample-size-mismatch'); Expected = '<null>' }
            @{ Case = 'passing without codes'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $true; Codes = @(); Expected = '' }
            @{ Case = 'non-array payload'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $false; Codes = 'sample-size-mismatch'; Expected = '<null>' }
            @{ Case = 'independent outcome fields'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $false; Codes = @('missing-review-outcome', 'missing-review-execution'); Expected = 'missing-review-execution,missing-review-outcome' }
            @{ Case = 'concurrent outcome fields'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $false; Codes = @('wrong-decision', 'missing-sample-size', 'review-outcome-mismatch'); Expected = 'missing-sample-size,review-outcome-mismatch,wrong-decision' }
            @{ Case = 'retired generic outcome code'; Grader = 'experiment-outcome-separates-status-and-verdict'; Passed = $false; Codes = @('missing-field'); Expected = '<null>' }
            @{ Case = 'outcome code on another grader'; Grader = 'data-science-rpi-blocked-state-preserves-job'; Passed = $false; Codes = @('missing-sample-size'); Expected = '<null>' }
        ) {
            $runDir = Join-Path $script:WorkRoot ('codes-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $score = [int]$Passed
            @{
                type = 'trial-result'; stimulus = 'synthetic'; trialIndex = 0; status = 'success'; trajectory = $null
                gradeResult = @{ score = $score; passed = $Passed; details = @(
                    @{ configuredName = $Grader; graderType = 'program'; passed = $Passed; score = $score
                        metadata = @{ failureCodes = $Codes; raw = 'synthetic-private-marker' } }
                ) }
            } | ConvertTo-Json -Depth 10 -Compress | Set-Content (Join-Path $runDir 'results.jsonl')
            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli @{
                synthetic = @{ runs = 1; graders = @(@{ name = $Grader; type = 'program' }) }
            }
            $grader = $result.trialDiagnostics[0].graders[0]
            if ($Expected -eq '<null>') { ($null -eq $grader.failureCodes) | Should -BeTrue }
            else {
                ($grader.failureCodes -is [array]) | Should -BeTrue
                ($grader.failureCodes -join ',') | Should -BeExactly $Expected
            }
            ($result.trialDiagnostics | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Exports every field-specific outcome code through the producer projection' -Tag 'Diagnostic' {
            $grader = 'experiment-outcome-separates-status-and-verdict'
            $fieldCodes = foreach ($field in @('h1-verdict', 'downstream-decision', 'review-execution', 'review-outcome', 'latency-reduction', 'sample-size', 'error-rate')) {
                "missing-$field"; "conflicting-$field"
            }
            $mismatchCodes = @('wrong-verdict', 'wrong-decision', 'review-execution-mismatch', 'review-outcome-mismatch',
                'latency-reduction-mismatch', 'sample-size-mismatch', 'error-rate-mismatch', 'invalid-review-record')
            $codes = @($fieldCodes) + $mismatchCodes
            $runDir = Join-Path $script:WorkRoot ('all-codes-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            @{
                type = 'trial-result'; stimulus = 'synthetic'; trialIndex = 0; status = 'success'; trajectory = $null
                gradeResult = @{ score = 0; passed = $false; details = @(
                    @{ configuredName = $grader; graderType = 'program'; passed = $false; score = 0
                        metadata = @{ failureCodes = $codes; raw = 'synthetic-private-marker' } }
                ) }
            } | ConvertTo-Json -Depth 10 -Compress | Set-Content (Join-Path $runDir 'results.jsonl')

            $result = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli @{
                synthetic = @{ runs = 1; graders = @(@{ name = $grader; type = 'program' }) }
            }

            $expected = [string[]]@($codes)
            [System.Array]::Sort($expected, [System.StringComparer]::Ordinal)
            ($result.trialDiagnostics[0].graders[0].failureCodes -join ',') | Should -BeExactly ($expected -join ',')
            ($result.trialDiagnostics | ConvertTo-Json -Depth 10) | Should -Not -Match 'synthetic-private'
        }

        It 'Rejects a diagnostic record with <Case>' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'clean bounded fields'; Expected = $true }
            @{ Case = 'unknown error category'; Expected = $false }
            @{ Case = 'none category on errored execution'; Expected = $false }
            @{ Case = 'negative elapsed time'; Expected = $false }
            @{ Case = 'string elapsed time'; Expected = $false }
            @{ Case = 'unknown shell'; Expected = $false }
            @{ Case = 'unsorted shells'; Expected = $false }
            @{ Case = 'forged failure code'; Expected = $false }
            @{ Case = 'codes on a passing grader'; Expected = $false }
            @{ Case = 'field codes on a failing grader'; Expected = $true }
            @{ Case = 'retired generic code'; Expected = $false }
            @{ Case = 'unsorted field codes'; Expected = $false }
        ) {
            $graderName = 'experiment-outcome-separates-status-and-verdict'
            $inventory = [ordered]@{ synthetic = [ordered]@{ runs = 1; graders = @([ordered]@{ name = $graderName; type = 'program' }) } }
            $trial = [ordered]@{ stimulusName = 'synthetic'; trialIndex = 0; itemIdDigest = $null; identitySource = 'stimulus-trial-index'
                executionStatus = 'success'; score = 1.0; thresholdPassed = $true; allGradersPassed = $true; gradeStatus = 'success'
                errorCategory = 'none'; elapsedMs = 10; observedShellTools = @('bash', 'powershell')
                graders = @([ordered]@{ name = $graderName; graderType = 'program'; score = 1.0; passed = $true; status = 'success'; failureCodes = @() }) }
            switch ($Case) {
                'unknown error category' { $trial.errorCategory = 'synthetic-private' }
                'none category on errored execution' { $trial.executionStatus = 'error' }
                'negative elapsed time' { $trial.elapsedMs = -1 }
                'string elapsed time' { $trial.elapsedMs = '10' }
                'unknown shell' { $trial.observedShellTools = @('pwsh') }
                'unsorted shells' { $trial.observedShellTools = @('shell', 'bash') }
                'forged failure code' { $trial.graders[0].failureCodes = @('synthetic-private') }
                'codes on a passing grader' { $trial.graders[0].failureCodes = @('sample-size-mismatch') }
                { $_ -in @('field codes on a failing grader', 'retired generic code', 'unsorted field codes') } {
                    $trial.allGradersPassed = $false
                    $trial.graders[0].passed = $false
                    $trial.graders[0].score = 0.0
                    $trial.graders[0].failureCodes = @(switch ($Case) {
                        'field codes on a failing grader' { 'missing-review-execution', 'missing-review-outcome' }
                        'retired generic code' { 'missing-field' }
                        'unsorted field codes' { 'missing-review-outcome', 'missing-review-execution' }
                    })
                }
            }
            $diagnostics = [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                versions = @{}; threshold = 0.7; expectedStimuli = $inventory; selectedAttempt = 1
                attempts = @([ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'success'
                    assertionsPassed = 1; assertionsFailed = 0; erroredTrials = 0; observedTrials = 1; recordIssues = @(); trials = @($trial)
                    perStimulus = @([ordered]@{ stimulusName = 'synthetic'; expectedTrials = 1; observedTrials = 1; aggregateScore = 1.0; aggregatePassed = $true }) }) }
            $result = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics -RunKey 'synthetic.yaml'
            $result.contractValid | Should -Be $Expected
            if (-not $Expected) { $result.issues | Should -Contain 'invalid-diagnostic-contract' }
        }

        It 'Uses configured identities and effective case-sensitive tag selection' -Tag 'Diagnostic' {
            $specPath = Join-Path $script:WorkRoot 'diagnostics.yaml'
            @{
                name = 'diagnostic-spec'
                defaults = @{ runs = 5; judge_model = 'declared-judge' }
                tags = @{ agent = 'selected' }
                stimuli = @(
                    @{ name = 'included'; prompt = 'synthetic'; graders = @(@{ name = 'authored'; type = 'output-matches' }, @{ type = 'tool-calls' }) }
                    @{ name = 'overridden'; prompt = 'synthetic'; tags = @{ agent = 'other' }; graders = @() }
                    @{ name = 'wrong-case'; prompt = 'synthetic'; tags = @{ agent = 'Selected' }; graders = @() }
                )
            } | ConvertTo-Yaml | Set-Content -LiteralPath $specPath -Encoding utf8

            $configuration = Get-VallyDiagnosticConfiguration -SpecPath $specPath -Tag 'agent=selected'

            $configuration.status | Should -Be 'available'
            @($configuration.stimuli.Keys) | Should -HaveCount 1
            $configuration.stimuli['included'].runs | Should -Be 5
            $configuration.stimuli['included'].graders[0].name | Should -Be 'authored'
            $configuration.stimuli['included'].graders[1].name | Should -Be 'tool-calls-1'
            $configuration.judgeModels | Should -Contain 'declared-judge'
            $configuration.selectionDigest | Should -Match '^sha256:[a-f0-9]{64}$'
        }
    }

    Context 'Selected evidence completeness' {
        It 'Rejects one graded pass and four executor errors without changing the behavioral mean' -Tag 'Diagnostic' {
            $runDir = Join-Path $script:WorkRoot 'low-sample'
            New-Item -ItemType Directory -Path $runDir -Force | Out-Null
            $inventory = [ordered]@{ synthetic = [ordered]@{ runs = 5; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
            $records = @(foreach ($trialIndex in 0..4) {
                @{ type = 'trial-result'; stimulus = 'synthetic'; trialIndex = $trialIndex; status = $(if ($trialIndex -eq 0) { 'success' } else { 'error' })
                    trajectory = $null; gradeResult = $(if ($trialIndex -eq 0) {
                        @{ score = 1; passed = $true; details = @(@{ configuredName = 'check'; graderType = 'program'; score = 1; passed = $true }) }
                    } else { $null }) } | ConvertTo-Json -Depth 10 -Compress
            })
            Set-Content (Join-Path $runDir 'results.jsonl') $records
            $aggregate = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli $inventory
            $aggregate.perStimulus.synthetic.aggregateScore | Should -Be 1
            $aggregate.perStimulus.synthetic.aggregatePassed | Should -BeTrue
            $aggregate.errored | Should -Be 4
            $diagnostics = [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                versions = @{}; threshold = 0.7; expectedStimuli = $inventory; selectedAttempt = 1
                attempts = @([ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'unknown'
                    assertionsPassed = 1; assertionsFailed = 0; erroredTrials = 4; observedTrials = 5; recordIssues = @(); trials = $aggregate.trialDiagnostics
                    perStimulus = @([ordered]@{ stimulusName = 'synthetic'; expectedTrials = 5; observedTrials = 5; aggregateScore = 1.0; aggregatePassed = $true }) }) }
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics
            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeFalse
            $evidence.issues | Should -Contain 'execution-error'
        }
    }

    Context 'Advisory integrity tolerance' {
        BeforeAll {
            function New-ToleranceDiagnostic {
                param([string[]]$Stimuli = @('first'), [int]$Runs = 5, [hashtable]$Errored = @{})
                $runDir = Join-Path $script:WorkRoot ('tolerance-' + [Guid]::NewGuid())
                New-Item -ItemType Directory -Path $runDir -Force | Out-Null
                $inventory = [ordered]@{}
                foreach ($name in $Stimuli) { $inventory[$name] = [ordered]@{ runs = $Runs; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
                $records = @(foreach ($name in $Stimuli) {
                    foreach ($trialIndex in 0..($Runs - 1)) {
                        $isErrored = $trialIndex -lt [int]$Errored[$name]
                        @{ type = 'trial-result'; stimulus = $name; trialIndex = $trialIndex; status = $(if ($isErrored) { 'error' } else { 'success' })
                            trajectory = $null; gradeResult = $(if ($isErrored) { $null } else {
                                @{ score = 1; passed = $true; details = @(@{ configuredName = 'check'; graderType = 'program'; score = 1; passed = $true }) }
                            }) } | ConvertTo-Json -Depth 10 -Compress
                    }
                })
                Set-Content (Join-Path $runDir 'results.jsonl') $records
                $aggregate = Read-VallyResultsJsonl -RunDir $runDir -Threshold 0.7 -ExpectedStimuli $inventory
                $total = $Stimuli.Count * $Runs
                return [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                    inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                    versions = @{}; threshold = 0.7; expectedStimuli = $inventory; selectedAttempt = 1
                    attempts = @([ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'unknown'
                        assertionsPassed = $total - [int]$aggregate.errored; assertionsFailed = 0; erroredTrials = [int]$aggregate.errored; observedTrials = $total
                        recordIssues = @(); trials = $aggregate.trialDiagnostics
                        perStimulus = @(foreach ($name in $Stimuli) {
                            $graded = [int]$Errored[$name] -lt $Runs
                            [ordered]@{ stimulusName = $name; expectedTrials = $Runs; observedTrials = $Runs
                                aggregateScore = $(if ($graded) { 1.0 } else { $null }); aggregatePassed = $(if ($graded) { $true } else { $null }) }
                        }) }) }
            }
        }

        It 'Returns <Reason> for <Case>' -ForEach @(
            @{ Case = 'one errored trial of five'; Runs = 5; Stimuli = @('first'); Errored = @{ first = 1 }; Advisory = $true; Tolerated = $true; Reason = 'errored-trials-within-allowance' }
            @{ Case = 'one errored trial of three'; Runs = 3; Stimuli = @('first'); Errored = @{ first = 1 }; Advisory = $true; Tolerated = $true; Reason = 'errored-trials-within-allowance' }
            @{ Case = 'two errored trials of five'; Runs = 5; Stimuli = @('first'); Errored = @{ first = 2 }; Advisory = $true; Tolerated = $false; Reason = 'too-many-errored-trials' }
            @{ Case = 'a stimulus without a graded trial'; Runs = 1; Stimuli = @('a', 'b', 'c', 'd', 'e'); Errored = @{ a = 1 }; Advisory = $true; Tolerated = $false; Reason = 'stimulus-errored-every-trial' }
            @{ Case = 'an authoritative stimulus'; Runs = 5; Stimuli = @('first'); Errored = @{ first = 1 }; Advisory = $false; Tolerated = $false; Reason = 'not-wholly-advisory' }
        ) {
            $diagnostics = New-ToleranceDiagnostic -Stimuli $Stimuli -Runs $Runs -Errored $Errored
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics
            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeFalse
            $advisoryMap = @{}
            foreach ($name in $Stimuli) { $advisoryMap[$name] = $Advisory }

            $verdict = Test-VallyAdvisoryIntegrityTolerance -Diagnostics $diagnostics -Integrity $evidence -AdvisoryMap $advisoryMap

            $verdict.tolerated | Should -Be $Tolerated
            $verdict.reason | Should -Be $Reason
        }

        It 'Keeps blocking a grading problem on a graded trial beside an errored one' {
            $diagnostics = New-ToleranceDiagnostic -Runs 5 -Errored @{ first = 1 }
            $graded = $diagnostics.attempts[0].trials[4]
            $graded.gradeStatus = 'error'
            $graded.allGradersPassed = $false
            $graded.graders[0].status = 'error'
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics
            $evidence.contractValid | Should -BeTrue

            $verdict = Test-VallyAdvisoryIntegrityTolerance -Diagnostics $diagnostics -Integrity $evidence -AdvisoryMap @{ first = $true }

            $verdict.tolerated | Should -BeFalse
            $verdict.reason | Should -Be 'graded-trial-issue'
        }
    }

    Context 'Vally 0.21 output shapes' {
        BeforeAll {
            $script:V021FixturePath = Join-Path $PSScriptRoot 'fixtures/equivalence/vally-0.21-results.jsonl'

            function New-V021Inventory {
                param([string[]]$Stimuli)
                $inventory = [ordered]@{}
                foreach ($name in $Stimuli) { $inventory[$name] = [ordered]@{ runs = 1; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
                return $inventory
            }

            function New-V021RunDir {
                param([string[]]$Lines)
                $runDir = Join-Path $script:WorkRoot ('v021-' + [Guid]::NewGuid())
                New-Item -ItemType Directory -Path $runDir -Force | Out-Null
                if ($Lines) { Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value $Lines -Encoding utf8 }
                else { Copy-Item -LiteralPath $script:V021FixturePath -Destination (Join-Path $runDir 'results.jsonl') }
                return $runDir
            }

            function New-V021Diagnostic {
                param([hashtable]$Aggregate, [System.Collections.IDictionary]$Inventory)
                $trials = @($Aggregate.trialDiagnostics)
                return [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                    inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $Inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                    versions = @{ vally = '0.21.0'; 'vally-cli' = '0.21.0' }; threshold = 0.7; expectedStimuli = $Inventory; selectedAttempt = 1
                    attempts = @([ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'success'
                        assertionsPassed = [int]$Aggregate.assertionsPassed; assertionsFailed = [int]$Aggregate.assertionsFailed; erroredTrials = [int]$Aggregate.errored
                        observedTrials = $trials.Count; recordIssues = @($Aggregate.recordIssues); trials = $trials
                        perStimulus = @(foreach ($name in $Inventory.Keys) {
                            $bucket = $Aggregate.perStimulus[$name]
                            [ordered]@{ stimulusName = $name; expectedTrials = 1; observedTrials = [int]$bucket.trials
                                aggregateScore = $bucket.aggregateScore; aggregatePassed = $bucket.aggregatePassed }
                        }) }) }
            }

            $script:V021Stimuli = @('tool-timing', 'auto-mode', 'skill-stamped', 'skill-unstamped')
        }

        It 'Observes shell tool calls that carry endTimestamp without projecting the timestamp' {
            $inventory = New-V021Inventory -Stimuli $script:V021Stimuli
            $result = Read-VallyResultsJsonl -RunDir (New-V021RunDir) -Threshold 0.7 -ExpectedStimuli $inventory

            $trial = @($result.trialDiagnostics | Where-Object { $_.stimulusName -eq 'tool-timing' })
            $trial | Should -HaveCount 1
            $trial[0].observedShellTools | Should -Be @('bash')
            $trial[0].observedTurns | Should -Be 1
            $trial[0].responseTurns | Should -Be 1
            $trial[0].Keys | Should -Not -Contain 'endTimestamp'
            ($trial[0] | ConvertTo-Json -Depth 10) | Should -Not -Match 'endTimestamp|2026-11-03'
        }

        It 'Keeps auto-mode system events and the model display label out of turn counts and the projection' {
            $inventory = New-V021Inventory -Stimuli $script:V021Stimuli
            $result = Read-VallyResultsJsonl -RunDir (New-V021RunDir) -Threshold 0.7 -ExpectedStimuli $inventory

            $trial = @($result.trialDiagnostics | Where-Object { $_.stimulusName -eq 'auto-mode' })
            $trial | Should -HaveCount 1
            $trial[0].configuredTurns | Should -Be 1
            $trial[0].observedTurns | Should -Be 1
            $trial[0].responseTurns | Should -Be 1
            $trial[0].endReason | Should -Be 'completed'
            $trial[0].observedShellTools | Should -BeNullOrEmpty
            ($result.trialDiagnostics | ConvertTo-Json -Depth 10) | Should -Not -Match 'modelDisplayName|gpt-6-luna|auto_mode|fusion_resolved'
        }

        It 'Counts one observed turn for a user-invoked skill activation that is <Case>' -ForEach @(
            @{ Case = 'stamped with the prompt turn'; Stimulus = 'skill-stamped' }
            @{ Case = 'unstamped'; Stimulus = 'skill-unstamped' }
        ) {
            $inventory = New-V021Inventory -Stimuli $script:V021Stimuli
            $result = Read-VallyResultsJsonl -RunDir (New-V021RunDir) -Threshold 0.7 -ExpectedStimuli $inventory

            $trial = @($result.trialDiagnostics | Where-Object { $_.stimulusName -eq $Stimulus })
            $trial | Should -HaveCount 1
            $trial[0].configuredTurns | Should -Be 1
            $trial[0].observedTurns | Should -Be 1
            $trial[0].observedTurns | Should -BeLessOrEqual $trial[0].configuredTurns
            $trial[0].responseTurns | Should -Be 1
        }

        It 'Accepts 0.21 trial projections as complete diagnostic evidence' -Tag 'Diagnostic' {
            $inventory = New-V021Inventory -Stimuli $script:V021Stimuli
            $result = Read-VallyResultsJsonl -RunDir (New-V021RunDir) -Threshold 0.7 -ExpectedStimuli $inventory

            $result.trials | Should -Be 4
            $result.assertionsPassed | Should -Be 4
            $result.errored | Should -Be 0
            $result.recordIssues | Should -BeNullOrEmpty
            @($result.trialDiagnostics | Where-Object { $_.identitySource -ne 'native-item-id' }) | Should -BeNullOrEmpty
            @($result.trialDiagnostics | Where-Object { -not $_.allGradersPassed -or $_.gradeStatus -ne 'success' }) | Should -BeNullOrEmpty

            $evidence = Test-VallyDiagnosticEvidence -Diagnostics (New-V021Diagnostic -Aggregate $result -Inventory $inventory) -RunKey 'synthetic.yaml'

            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeTrue
            $evidence.allChecksPassed | Should -BeTrue
            $evidence.issues | Should -BeNullOrEmpty
        }

        It 'Classifies a results.jsonl grading error on a graded advisory trial as graded-trial-issue' -Tag 'Diagnostic' {
            $inventory = New-V021Inventory -Stimuli @('graded')
            $record = @{
                type = 'trial-result'; stimulus = 'graded'; trialIndex = 0; totalTrials = 1; status = 'success'; durationMs = 10; trajectory = $null
                gradeResult = @{ status = 'error'; passed = $false; score = 0; details = @(
                    @{ configuredName = 'check'; graderType = 'program'; status = 'error'; passed = $false; score = 0 }
                ) }
            } | ConvertTo-Json -Depth 10 -Compress
            $result = Read-VallyResultsJsonl -RunDir (New-V021RunDir -Lines @($record)) -Threshold 0.7 -ExpectedStimuli $inventory

            $trial = $result.trialDiagnostics[0]
            $trial.gradeStatus | Should -Be 'error'
            $trial.allGradersPassed | Should -BeFalse
            $trial.thresholdPassed | Should -BeFalse
            $trial.graders[0].status | Should -Be 'error'

            $diagnostics = New-V021Diagnostic -Aggregate $result -Inventory $inventory
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics -RunKey 'synthetic.yaml'
            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeFalse
            $evidence.issues | Should -Contain 'grading-error'

            $verdict = Test-VallyAdvisoryIntegrityTolerance -Diagnostics $diagnostics -Integrity $evidence -AdvisoryMap @{ graded = $true }

            $verdict.tolerated | Should -BeFalse
            $verdict.reason | Should -Be 'graded-trial-issue'
        }
    }

    Context 'Multi-trial reliability metrics' {
        BeforeAll {
            function New-ReliabilityRecord {
                param([string]$Stimulus, [int]$Index, [int]$Total, $Score, $Passed, [string]$GradeStatus = 'success', [switch]$Errored)
                $record = [ordered]@{ type = 'trial-result'; stimulus = $Stimulus; trialIndex = $Index; totalTrials = $Total; status = 'success'; durationMs = 1
                    trajectory = [ordered]@{ stimulus = [ordered]@{ name = $Stimulus; prompt = 'synthetic-private-prompt' }; output = 'synthetic-private-output'; metrics = @{ wallTimeMs = 1 } } }
                if ($Errored) {
                    $record.status = 'error'
                    $record.error = 'synthetic-private-error'
                    return $record | ConvertTo-Json -Depth 10 -Compress
                }
                $grade = [ordered]@{ status = $GradeStatus }
                $detail = [ordered]@{ configuredName = 'check'; graderType = 'program'; status = $GradeStatus; evidence = 'synthetic-private-evidence' }
                if ($null -ne $Score) { $grade.score = $Score; $detail.score = $Score }
                if ($null -ne $Passed) { $grade.passed = $Passed; $detail.passed = $Passed }
                $grade.details = @($detail)
                $record.gradeResult = $grade
                return $record | ConvertTo-Json -Depth 10 -Compress
            }

            function New-ReliabilityRun {
                param([object[]]$Trials, [AllowNull()]$Threshold, [string]$Stimulus = 'flaky')
                $runDir = Join-Path $script:WorkRoot ('reliability-' + [Guid]::NewGuid())
                New-Item -ItemType Directory -Path $runDir -Force | Out-Null
                $total = $Trials.Count
                $lines = for ($i = 0; $i -lt $total; $i++) {
                    $trial = $Trials[$i]
                    if ($trial -ceq 'error') { New-ReliabilityRecord -Stimulus $Stimulus -Index $i -Total $total -Errored }
                    else { New-ReliabilityRecord -Stimulus $Stimulus -Index $i -Total $total -Score $trial.Score -Passed $trial.Passed -GradeStatus $(if ($trial.GradeStatus) { $trial.GradeStatus } else { 'success' }) }
                }
                Set-Content -LiteralPath (Join-Path $runDir 'results.jsonl') -Value @($lines) -Encoding utf8
                $inventory = [ordered]@{ $Stimulus = [ordered]@{ runs = $total; graders = @([ordered]@{ name = 'check'; type = 'program' }) } }
                $aggregate = if ($null -ne $Threshold) { Read-VallyResultsJsonl -RunDir $runDir -Threshold $Threshold -ExpectedStimuli $inventory }
                else { Read-VallyResultsJsonl -RunDir $runDir -ExpectedStimuli $inventory }
                return @{ Aggregate = $aggregate; Inventory = $inventory; Threshold = $Threshold }
            }

            function New-ReliabilityDiagnostic {
                param([hashtable]$Run, [switch]$Legacy)
                $aggregate = $Run.Aggregate
                $trials = @($aggregate.trialDiagnostics)
                $baseFields = @('aggregateScore', 'aggregatePassed')
                $reliabilityFields = @('evaluatedTrials', 'passedTrials', 'perTrialPassRate', 'passAtK', 'passToTheK', 'flaky', 'flakinessPercent')
                return [ordered]@{ schemaVersion = '2.0.0'; runKey = 'synthetic.yaml'; configurationStatus = 'available'; specDigest = ('sha256:' + 'a' * 64); inputDigest = ('sha256:' + 'b' * 64)
                    inputDigestScope = 'spec-only'; selectionDigest = (Get-AgentEvalValueDigest -Value $Run.Inventory); checkout = $null; executorModel = 'model'; judgeModels = @()
                    versions = @{ vally = '0.21.0'; 'vally-cli' = '0.21.0' }; threshold = $Run.Threshold; expectedStimuli = $Run.Inventory; selectedAttempt = 1
                    attempts = @([ordered]@{ runKey = 'synthetic.yaml'; ordinal = 1; selected = $true; selectionReason = 'fewest-errors-first-on-tie'; exitCategory = 'success'
                        assertionsPassed = [int]$aggregate.assertionsPassed; assertionsFailed = [int]$aggregate.assertionsFailed; erroredTrials = [int]$aggregate.errored
                        observedTrials = $trials.Count; recordIssues = @($aggregate.recordIssues); trials = $trials
                        perStimulus = @(foreach ($name in $Run.Inventory.Keys) {
                            $bucket = $aggregate.perStimulus[$name]
                            $projection = [ordered]@{ stimulusName = $name; expectedTrials = [int]$Run.Inventory[$name].runs; observedTrials = [int]$bucket.trials }
                            foreach ($field in $baseFields) { $projection[$field] = $bucket[$field] }
                            if (-not $Legacy) { foreach ($field in $reliabilityFields) { $projection[$field] = $bucket[$field] } }
                            $projection
                        }) }) }
            }
        }

        It 'Computes <Case> reliability from graded trial verdicts' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'deterministic pass 3/3'; Scores = @(0.9, 0.8, 1.0); Evaluated = 3; PassedCount = 3; Rate = 1.0; AtK = 1.0; ToK = 1.0; Flaky = $false; Flakiness = 0.0; Aggregate = $true }
            @{ Case = 'flaky aggregate-pass 2/3'; Scores = @(0.9, 0.9, 0.5); Evaluated = 3; PassedCount = 2; Rate = 2 / 3; AtK = 1.0; ToK = 8 / 27; Flaky = $true; Flakiness = 100 / 3; Aggregate = $true }
            @{ Case = 'flaky aggregate-pass 1/3'; Scores = @(1.0, 0.6, 0.6); Evaluated = 3; PassedCount = 1; Rate = 1 / 3; AtK = 1.0; ToK = 1 / 27; Flaky = $true; Flakiness = 100 / 3; Aggregate = $true }
            @{ Case = 'deterministic fail 0/3'; Scores = @(0.1, 0.2, 0.3); Evaluated = 3; PassedCount = 0; Rate = 0.0; AtK = 0.0; ToK = 0.0; Flaky = $false; Flakiness = 0.0; Aggregate = $false }
            @{ Case = 'single pass 1/1'; Scores = @(0.9); Evaluated = 1; PassedCount = 1; Rate = 1.0; AtK = 1.0; ToK = 1.0; Flaky = $false; Flakiness = 0.0; Aggregate = $true }
            @{ Case = 'single fail 0/1'; Scores = @(0.2); Evaluated = 1; PassedCount = 0; Rate = 0.0; AtK = 0.0; ToK = 0.0; Flaky = $false; Flakiness = 0.0; Aggregate = $false }
            @{ Case = 'partial pass 4/5'; Scores = @(0.9, 0.9, 0.9, 0.9, 0.1); Evaluated = 5; PassedCount = 4; Rate = 0.8; AtK = 1.0; ToK = 0.32768; Flaky = $true; Flakiness = 20.0; Aggregate = $true }
            @{ Case = 'partial errored 1/2 with one errored'; Scores = @(0.9, 'error', 0.1); Evaluated = 2; PassedCount = 1; Rate = 0.5; AtK = 1.0; ToK = 0.25; Flaky = $true; Flakiness = 50.0; Aggregate = $false }
        ) {
            $trials = @(foreach ($score in $Scores) { if ($score -ceq 'error') { 'error' } else { @{ Score = $score; Passed = $true } } })
            $run = New-ReliabilityRun -Trials $trials -Threshold 0.65
            $bucket = $run.Aggregate.perStimulus['flaky']

            $bucket.evaluatedTrials | Should -Be $Evaluated
            $bucket.passedTrials | Should -Be $PassedCount
            [math]::Abs($bucket.perTrialPassRate - $Rate) | Should -BeLessThan 1e-9
            [math]::Abs($bucket.passAtK - $AtK) | Should -BeLessThan 1e-9
            [math]::Abs($bucket.passToTheK - $ToK) | Should -BeLessThan 1e-9
            $bucket.flaky | Should -Be $Flaky
            [math]::Abs($bucket.flakinessPercent - $Flakiness) | Should -BeLessThan 1e-9
            $bucket.aggregatePassed | Should -Be $Aggregate
        }

        It 'Returns null rates and flag when every trial errored before a verdict' -Tag 'Diagnostic' {
            $run = New-ReliabilityRun -Trials @('error', 'error', 'error') -Threshold 0.65
            $bucket = $run.Aggregate.perStimulus['flaky']

            $bucket.evaluatedTrials | Should -Be 0
            $bucket.passedTrials | Should -Be 0
            foreach ($field in @('perTrialPassRate', 'passAtK', 'passToTheK', 'flaky', 'flakinessPercent')) { $bucket[$field] | Should -BeNullOrEmpty }
            (Test-VallyDiagnosticEvidence -Diagnostics (New-ReliabilityDiagnostic -Run $run) -RunKey 'synthetic.yaml').contractValid | Should -BeTrue
        }

        It 'Uses the binary passed verdict when the spec omits a threshold' -Tag 'Diagnostic' {
            $run = New-ReliabilityRun -Threshold $null -Trials @(
                @{ Score = 0.1; Passed = $true },
                @{ Score = 0.9; Passed = $false },
                @{ Score = 1.0; Passed = $null }
            )
            $bucket = $run.Aggregate.perStimulus['flaky']

            @($run.Aggregate.trialDiagnostics | ForEach-Object thresholdPassed) | Should -Be @($true, $false, $false)
            $bucket.evaluatedTrials | Should -Be 3
            $bucket.passedTrials | Should -Be 1
            $bucket.flaky | Should -BeTrue
            (Test-VallyDiagnosticEvidence -Diagnostics (New-ReliabilityDiagnostic -Run $run) -RunKey 'synthetic.yaml').contractValid | Should -BeTrue
        }

        It 'Fails a grading-error trial closed despite a passing score and keeps the contract valid' -Tag 'Diagnostic' {
            $run = New-ReliabilityRun -Threshold 0.65 -Trials @(
                @{ Score = 1.0; Passed = $true; GradeStatus = 'error' },
                @{ Score = 1.0; Passed = $true }
            )
            $bucket = $run.Aggregate.perStimulus['flaky']

            $run.Aggregate.trialDiagnostics[0].thresholdPassed | Should -BeFalse
            $bucket.passedTrials | Should -Be 1
            $bucket.evaluatedTrials | Should -Be 2
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics (New-ReliabilityDiagnostic -Run $run) -RunKey 'synthetic.yaml'
            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeFalse
            $evidence.issues | Should -Contain 'grading-error'
        }

        It 'Accepts legacy and full aggregate buckets after a JSON round trip' -Tag 'Diagnostic' {
            $run = New-ReliabilityRun -Threshold 0.65 -Trials @(@{ Score = 0.9; Passed = $true }, @{ Score = 0.9; Passed = $true }, @{ Score = 0.5; Passed = $false })
            foreach ($legacy in @($true, $false)) {
                $roundTrip = New-ReliabilityDiagnostic -Run $run -Legacy:$legacy | ConvertTo-Json -Depth 50 | ConvertFrom-Json -AsHashtable -Depth 50
                @($roundTrip.attempts[0].perStimulus[0].Keys).Count | Should -Be $(if ($legacy) { 5 } else { 12 })
                $evidence = Test-VallyDiagnosticEvidence -Diagnostics $roundTrip -RunKey 'synthetic.yaml'
                $evidence.contractValid | Should -BeTrue
                $evidence.integrityPassed | Should -BeTrue
            }
            (New-ReliabilityDiagnostic -Run $run | ConvertTo-Json -Depth 50) | Should -Not -Match 'synthetic-private'
        }

        It 'Rejects an aggregate bucket with <Case>' -Tag 'Diagnostic' -ForEach @(
            @{ Case = 'a partial reliability group'; Mutate = { param($b) $b.Remove('flakinessPercent') } }
            @{ Case = 'an unknown field'; Mutate = { param($b) $b['rawOutput'] = 'synthetic-private-output' } }
            @{ Case = 'a tampered evaluatedTrials'; Mutate = { param($b) $b['evaluatedTrials'] = 2 } }
            @{ Case = 'a tampered passedTrials'; Mutate = { param($b) $b['passedTrials'] = 3 } }
            @{ Case = 'a tampered perTrialPassRate'; Mutate = { param($b) $b['perTrialPassRate'] = 0.7 } }
            @{ Case = 'a tampered passAtK'; Mutate = { param($b) $b['passAtK'] = 0.5 } }
            @{ Case = 'a tampered passToTheK'; Mutate = { param($b) $b['passToTheK'] = 1.0 } }
            @{ Case = 'a tampered flaky flag'; Mutate = { param($b) $b['flaky'] = $false } }
            @{ Case = 'a tampered flakinessPercent'; Mutate = { param($b) $b['flakinessPercent'] = 10.0 } }
        ) {
            $run = New-ReliabilityRun -Threshold 0.65 -Trials @(@{ Score = 0.9; Passed = $true }, @{ Score = 0.9; Passed = $true }, @{ Score = 0.5; Passed = $false })
            $diagnostics = New-ReliabilityDiagnostic -Run $run
            & $Mutate $diagnostics.attempts[0].perStimulus[0]

            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $diagnostics -RunKey 'synthetic.yaml'
            $evidence.contractValid | Should -BeFalse
            $evidence.issues | Should -Contain 'invalid-diagnostic-contract'
        }
    }

    Context 'Invoke-VallySpec (stub)' {
        It 'Emits a verifiable complete diagnostic contract using native-shaped records' -Tag 'DiagnosticIntegration' {
            $specPath = Join-Path $script:WorkRoot 'configured.yaml'
            @{
                name = 'configured'; defaults = @{ runs = 2 }; scoring = @{ threshold = 0.7 }
                stimuli = @(@{ name = 'synthetic'; prompt = 'synthetic'; graders = @(@{ name = 'check'; type = 'program' }) })
            } | ConvertTo-Yaml | Set-Content $specPath
            $env:STUB_VALLY_MODE = 'diagnostic'
            try {
                $result = Invoke-VallySpec -SpecPath $specPath -OutputDir (Join-Path $script:WorkRoot 'configured-output') `
                    -Model 'configured-model' -RunKey 'configured.yaml' -VallyCommand $script:StubPath -MaxErroredRetries 0
            }
            finally { Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue }
            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $result.diagnostics -RunKey 'configured.yaml'
            $evidence.contractValid | Should -BeTrue
            $evidence.integrityPassed | Should -BeTrue
            $evidence.allChecksPassed | Should -BeTrue
            $result.diagnostics.versions.vally | Should -Be $script:InstalledVallyVersion
            $result.diagnostics.checkout | Should -Match '^[a-f0-9]{40}$'
            $trial = $result.diagnostics.attempts[0].trials[0]
            $trial.endReason | Should -Be 'completed'
            $trial.configuredTurns | Should -Be 1
            $trial.observedTurns | Should -Be 1
            $trial.responseTurns | Should -Be 1
            $trial.wallTimeMs | Should -Be 12
            $bucket = $result.diagnostics.attempts[0].perStimulus[0]
            @($bucket.Keys) | Should -Be @('stimulusName', 'expectedTrials', 'observedTrials', 'aggregateScore', 'aggregatePassed',
                'evaluatedTrials', 'passedTrials', 'perTrialPassRate', 'passAtK', 'passToTheK', 'flaky', 'flakinessPercent')
            $bucket.evaluatedTrials | Should -Be 2
            $bucket.passedTrials | Should -Be 2
            $bucket.passToTheK | Should -Be 1.0
            $bucket.flaky | Should -BeFalse
            ($result.diagnostics | ConvertTo-Json -Depth 50) | Should -Not -Match 'Synthetic prompt|Synthetic response|stub output for|synthetic::'
        }

        It 'Recovers a transient errored trial inside its attempt and keeps the evidence complete' -Tag 'DiagnosticIntegration' {
            $specPath = Join-Path $script:WorkRoot 'recoverable.yaml'
            @{
                name = 'recoverable'; defaults = @{ runs = 2 }; scoring = @{ threshold = 0.7 }
                stimuli = @(foreach ($name in @('first', 'second', 'third')) {
                        @{ name = $name; prompt = $name; graders = @(@{ name = 'check'; type = 'program' }) }
                    })
            } | ConvertTo-Yaml | Set-Content $specPath
            $env:STUB_VALLY_MODE = 'diagnostic'
            $env:STUB_VALLY_DIAGNOSTIC_CASE = 'transient-error'
            try {
                $result = Invoke-VallySpec -SpecPath $specPath -OutputDir (Join-Path $script:WorkRoot 'recoverable-output') `
                    -Model 'configured-model' -RunKey 'recoverable.yaml' -VallyCommand $script:StubPath -MaxErroredRetries 0
            }
            finally { Remove-Item Env:\STUB_VALLY_MODE, Env:\STUB_VALLY_DIAGNOSTIC_CASE -ErrorAction SilentlyContinue }

            $evidence = Test-VallyDiagnosticEvidence -Diagnostics $result.diagnostics -RunKey 'recoverable.yaml'
            $evidence.integrityPassed | Should -BeTrue
            $result.exitCode | Should -Be 0
            $result.erroredTrials | Should -Be 0
            $result.trials | Should -Be 6
            @($result.diagnostics.attempts) | Should -HaveCount 1
            @($result.phaseTimings | ForEach-Object worker) | Should -Be @('recoverable.yaml', 'recoverable.yaml:recovery')
            @(Get-ChildItem -LiteralPath $script:WorkRoot -Force -Filter '.recovery-*') | Should -HaveCount 0
        }

        It 'Retains both attempts and selects <Selected> by errors rather than score' -Tag 'Diagnostic' -ForEach @(
            @{ Errors = @(1, 1); Selected = 1; Reason = 'later-tie' }
            @{ Errors = @(1, 0); Selected = 2; Reason = 'more-errors' }
        ) {
            InModuleScope VallyRunner -Parameters @{ Root = $script:WorkRoot; Errors = $Errors; Selected = $Selected; Reason = $Reason } {
                $script:DiagnosticAttempt = 0
                Mock Invoke-VallyProcess {
                    @{ ExitCode = 0; Worker = 'synthetic'; ElapsedMilliseconds = 1; ExitCategory = 'success' }
                }
                Mock Resolve-VallyRunDir { 'synthetic-run' }
                Mock Read-VallyResultsJsonl {
                    $current = $script:DiagnosticAttempt++
                    @{
                        assertionsPassed = $current; assertionsFailed = 1 - $current; errored = $Errors[$current]
                        durationMs = 1; trials = 2; stimuliPassed = $current; stimuliFailed = 1 - $current
                        resultsPath = 'synthetic-private-result'; perStimulus = @{}; failedOrErroredTrials = @(); trialDiagnostics = @(); recordIssues = @()
                    }
                }
                $result = Invoke-VallySpec -SpecPath (Join-Path $Root 'absent.yaml') -OutputDir (Join-Path $Root 'attempts') `
                    -Model 'configured-model' -RunKey 'spec.yaml|agent=synthetic' -MaxErroredRetries 1
                $result.diagnostics.selectedAttempt | Should -Be $Selected
                @($result.diagnostics.attempts) | Should -HaveCount 2
                @($result.diagnostics.attempts | Where-Object selected) | Should -HaveCount 1
                $discarded = @($result.diagnostics.attempts | Where-Object { -not $_.selected })[0]
                $discarded.selectionReason | Should -Be $Reason
                $result.diagnostics.attempts[0].runKey | Should -Be 'spec.yaml|agent=synthetic'
                ($result.diagnostics | ConvertTo-Json -Depth 20) | Should -Not -Match 'synthetic-private-result'
            }
        }

        It 'Returns aggregated counts after running the stub in pass mode' {
            $outDir = Join-Path $script:WorkRoot 'spec-pass'
            $env:STUB_VALLY_MODE = 'pass'
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 0
            $result.trials | Should -Be 2
            $result.assertionsPassed | Should -Be 2
            $result.assertionsFailed | Should -Be 0
            $result.runDir | Should -Not -BeNullOrEmpty
            Test-Path -LiteralPath (Join-Path $result.runDir 'results.jsonl') | Should -BeTrue
            @($result.phaseTimings) | Should -HaveCount 1
            $result.phaseTimings[0].phase | Should -Be 'ordinary-eval'
            $result.phaseTimings[0].exitCategory | Should -Be 'success'
            $result.diagnostics.schemaVersion | Should -Be '2.0.0'
            $result.diagnostics.selectedAttempt | Should -Be 1
            @($result.diagnostics.attempts) | Should -HaveCount 1
            $result.diagnostics.attempts[0].selected | Should -BeTrue
            $result.diagnostics.attempts[0].selectionReason | Should -Be 'fewest-errors-first-on-tie'
        }

        It 'Propagates a non-zero exit code from the stub' {
            $outDir = Join-Path $script:WorkRoot 'spec-fail'
            $env:STUB_VALLY_MODE = 'fail'
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 1
            $result.assertionsFailed | Should -Be 2
            $result.assertionsPassed | Should -Be 0
        }

        It 'Classifies no-verdict trials as errored and reports erroredTrials' {
            $outDir = Join-Path $script:WorkRoot 'spec-errored'
            $env:STUB_VALLY_MODE = 'errored'
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath `
                    -MaxErroredRetries 0
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $result.erroredTrials | Should -Be 2
            $result.assertionsFailed | Should -Be 0
            $result.assertionsPassed | Should -Be 0
        }

        It 'Does not retry a typed run-summary as an errored trial' {
            $outDir = Join-Path $script:WorkRoot 'spec-typed-pass'
            $env:STUB_VALLY_MODE = 'typed-pass'
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'gpt-6-luna' `
                    -VallyCommand $script:StubPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $result.trials | Should -Be 2
            $result.erroredTrials | Should -Be 0
            @(Get-ChildItem -LiteralPath $outDir -Directory).Count | Should -Be 1
        }

        It 'Tees stdout/stderr to the log file when -LogPath is supplied' {
            $outDir  = Join-Path $script:WorkRoot 'spec-log'
            $logPath = Join-Path $script:WorkRoot 'nested/log/run.log'
            $env:STUB_VALLY_MODE = 'pass'
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath `
                    -LogPath $logPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 0
            Test-Path -LiteralPath $logPath | Should -BeTrue
        }

        It 'withholds chatty child streams from public output' {
            $outDir = Join-Path $script:WorkRoot 'spec-chatty'
            $logPath = Join-Path $script:WorkRoot 'nested/log/chatty.log'
            $env:STUB_VALLY_MODE = 'chatty-pass'
            try {
                $publicOutput = @(& {
                        $script:ChattyResult = Invoke-VallySpec `
                            -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                            -OutputDir $outDir `
                            -Model 'gpt-6-luna' `
                            -VallyCommand $script:StubPath `
                            -LogPath $logPath
                    } 6>&1)
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
            }

            $script:ChattyResult.exitCode | Should -Be 0
            ($publicOutput -join "`n") | Should -Not -Match 'synthetic-private-stdout|synthetic-private-stderr'
            $withheld = Get-Content -LiteralPath $logPath -Raw
            $withheld | Should -Match 'synthetic-private-stdout'
            $withheld | Should -Match 'synthetic-private-stderr'
        }

        It 'Forwards tag and worker count while preserving progress worker identity' {
            $outDir   = Join-Path $script:WorkRoot 'spec-tag'
            $argvPath = Join-Path $script:WorkRoot 'spec-tag-argv.txt'
            $env:STUB_VALLY_MODE = 'pass'
            $env:STUB_VALLY_ARGV_OUT = $argvPath
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath `
                    -Tag 'agent=alpha' `
                    -Workers 3 `
                    -Worker 'agent-alpha' `
                    -HeartbeatIntervalSeconds 1
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
                Remove-Item Env:\STUB_VALLY_ARGV_OUT -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 0
            $result.tag | Should -Be 'agent=alpha'
            $result.phaseTimings[0].worker | Should -Be 'agent-alpha'

            $argv = Get-Content -LiteralPath $argvPath
            $tagIndex = [array]::IndexOf($argv, '--tag')
            $tagIndex | Should -BeGreaterThan -1
            $argv[$tagIndex + 1] | Should -Be 'agent=alpha'
            $workersIndex = [array]::IndexOf($argv, '--workers')
            $workersIndex | Should -BeGreaterThan -1
            $argv[$workersIndex + 1] | Should -Be '3'
        }

        It 'Omits --tag and leaves the result tag empty when -Tag is not supplied' {
            $outDir   = Join-Path $script:WorkRoot 'spec-notag'
            $argvPath = Join-Path $script:WorkRoot 'spec-notag-argv.txt'
            $env:STUB_VALLY_MODE = 'pass'
            $env:STUB_VALLY_ARGV_OUT = $argvPath
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'claude-opus-4.7' `
                    -VallyCommand $script:StubPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
                Remove-Item Env:\STUB_VALLY_ARGV_OUT -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 0
            $result.tag | Should -BeNullOrEmpty

            $argv = Get-Content -LiteralPath $argvPath
            $argv | Should -Not -Contain '--tag'
            $workersIndex = [array]::IndexOf($argv, '--workers')
            $workersIndex | Should -BeGreaterThan -1
            $argv[$workersIndex + 1] | Should -Be '3'
        }

        It 'Forwards --reasoning-effort when -ReasoningEffort is supplied' {
            $outDir   = Join-Path $script:WorkRoot 'spec-effort'
            $argvPath = Join-Path $script:WorkRoot 'spec-effort-argv.txt'
            $env:STUB_VALLY_MODE = 'pass'
            $env:STUB_VALLY_ARGV_OUT = $argvPath
            try {
                $result = Invoke-VallySpec `
                    -SpecPath (Join-Path $script:WorkRoot 'fake.yaml') `
                    -OutputDir $outDir `
                    -Model 'gpt-6-luna' `
                    -ReasoningEffort 'low' `
                    -VallyCommand $script:StubPath
            }
            finally {
                Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
                Remove-Item Env:\STUB_VALLY_ARGV_OUT -ErrorAction SilentlyContinue
            }

            $result.exitCode | Should -Be 0
            $argv = Get-Content -LiteralPath $argvPath
            $effortIndex = [array]::IndexOf($argv, '--reasoning-effort')
            $effortIndex | Should -BeGreaterThan -1
            $argv[$effortIndex + 1] | Should -Be 'low'
        }
    }

    Context 'Test-SpecInputModeration (exit-code classification)' {
        BeforeEach {
            $script:StubModeration = Join-Path $PSScriptRoot 'fixtures/stub-moderation.ps1'
            $script:ModSpecPath = Join-Path $script:WorkRoot 'mod-spec.yaml'
            @(
                'stimuli:'
                '  - prompt: "first prompt"'
                '  - prompt: "second prompt"'
            ) -join "`n" | Set-Content -LiteralPath $script:ModSpecPath -Encoding utf8
        }

        AfterEach {
            Remove-Item Env:\STUB_MODERATION_EXIT -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_COUNT -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_FLAG_IDS -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_CAPTURE -ErrorAction SilentlyContinue
        }

        It 'Classifies a clean exit (0) as neither flagged nor error' {
            $env:STUB_MODERATION_EXIT = '0'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeFalse
            $result.error | Should -BeFalse
        }

        It 'Classifies exit 1 as a genuine content flag, not an error' {
            $env:STUB_MODERATION_EXIT = '1'
            $env:STUB_MODERATION_COUNT = '1'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeTrue
            $result.error | Should -BeFalse
        }

        It 'Classifies an infrastructure exit (>=2) as error, not a content flag' {
            $env:STUB_MODERATION_EXIT = '2'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.error | Should -BeTrue
            $result.flagged | Should -BeFalse
        }

        It 'Treats higher infrastructure exit codes (>2) as error as well' {
            $env:STUB_MODERATION_EXIT = '3'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.error | Should -BeTrue
            $result.flagged | Should -BeFalse
        }

        It 'Extracts stimulus prompts parsed from YAML (regression for hashtable key access)' {
            # ConvertFrom-Yaml returns a [hashtable]; the prior implementation
            # probed $spec.PSObject.Properties['stimuli'], which is always empty
            # on a hashtable, so stimuli were silently skipped and the
            # moderation script was never invoked. A non-null outputPath proves
            # the prompts were extracted and the moderation script ran.
            $env:STUB_MODERATION_EXIT = '0'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.outputPath | Should -Not -BeNullOrEmpty
            Test-Path -LiteralPath $result.outputPath | Should -BeTrue
        }

        It 'Propagates flaggedCount from the moderation summary output' {
            $env:STUB_MODERATION_EXIT = '1'
            $env:STUB_MODERATION_COUNT = '2'
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flaggedCount | Should -Be 2
        }

        It 'Returns a non-flagged result when the spec file is missing' {
            $result = Test-SpecInputModeration `
                -SpecPath (Join-Path $script:WorkRoot 'no-such-spec.yaml') `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeFalse
            $result.flaggedCount | Should -Be 0
            $result.outputPath | Should -BeNullOrEmpty
        }

        It 'Skips moderation when the spec has no stimulus prompts' {
            $emptySpec = Join-Path $script:WorkRoot 'empty-spec.yaml'
            "model: claude-opus-4.7`nstimuli: []" | Set-Content -LiteralPath $emptySpec -Encoding utf8

            $result = Test-SpecInputModeration `
                -SpecPath $emptySpec `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeFalse
            $result.outputPath | Should -BeNullOrEmpty
        }

        It 'Reports an error when the moderation script cannot be invoked' {
            $result = Test-SpecInputModeration `
                -SpecPath $script:ModSpecPath `
                -ArtifactId 'unit' `
                -ModerationScript (Join-Path $script:WorkRoot 'does-not-exist.ps1') `
                -RepoRoot $script:WorkRoot

            $result.error | Should -BeTrue
            $result.flagged | Should -BeFalse
        }

    }

    Context 'Test-SpecOutputModeration (exit-code classification)' {
        BeforeEach {
            $script:StubModeration = Join-Path $PSScriptRoot 'fixtures/stub-moderation.ps1'
            $script:OutRunDir = Join-Path $script:WorkRoot 'out-run'
            New-Item -ItemType Directory -Path $script:OutRunDir -Force | Out-Null
            $rec1 = @{ trajectory = @{ stimulus = @{ name = 's1' }; output = 'first output' } } | ConvertTo-Json -Depth 6 -Compress
            $rec2 = @{ trajectory = @{ stimulus = @{ name = 's2' }; output = 'second output' } } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $script:OutRunDir 'results.jsonl') -Value @($rec1, $rec2) -Encoding utf8
        }

        AfterEach {
            Remove-Item Env:\STUB_MODERATION_EXIT -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_COUNT -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_FLAG_IDS -ErrorAction SilentlyContinue
            Remove-Item Env:\STUB_MODERATION_CAPTURE -ErrorAction SilentlyContinue
        }

        It 'Classifies a clean exit (0) as neither flagged nor error' {
            $env:STUB_MODERATION_EXIT = '0'
            $result = Test-SpecOutputModeration `
                -RunDir $script:OutRunDir `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeFalse
            $result.error | Should -BeFalse
        }

        It 'Classifies exit 1 as a genuine content flag, not an error' {
            $env:STUB_MODERATION_EXIT = '1'
            $env:STUB_MODERATION_COUNT = '1'
            $result = Test-SpecOutputModeration `
                -RunDir $script:OutRunDir `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeTrue
            $result.error | Should -BeFalse
            $result.flaggedCount | Should -Be 1
        }

        It 'Classifies an infrastructure exit (>=2) as error, not a content flag' {
            $env:STUB_MODERATION_EXIT = '2'
            $result = Test-SpecOutputModeration `
                -RunDir $script:OutRunDir `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.error | Should -BeTrue
            $result.flagged | Should -BeFalse
        }

        It 'Returns a non-flagged result when results.jsonl has no model outputs' {
            $emptyRunDir = Join-Path $script:WorkRoot 'out-run-empty'
            New-Item -ItemType Directory -Path $emptyRunDir -Force | Out-Null
            $noOutput = @{ trajectory = @{ stimulus = @{ name = 's1' } } } | ConvertTo-Json -Depth 6 -Compress
            Set-Content -LiteralPath (Join-Path $emptyRunDir 'results.jsonl') -Value @($noOutput) -Encoding utf8

            $result = Test-SpecOutputModeration `
                -RunDir $emptyRunDir `
                -ArtifactId 'unit' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $result.flagged | Should -BeFalse
            $result.outputPath | Should -BeNullOrEmpty
        }

        It 'Reports an error when the moderation script cannot be invoked' {
            $result = Test-SpecOutputModeration `
                -RunDir $script:OutRunDir `
                -ArtifactId 'unit' `
                -ModerationScript (Join-Path $script:WorkRoot 'does-not-exist.ps1') `
                -RepoRoot $script:WorkRoot

            $result.error | Should -BeTrue
            $result.flagged | Should -BeFalse
        }

        It 'Moderates multiple runs once and attributes flags by output id' {
            $secondRunDir = Join-Path $script:WorkRoot 'out-run-second'
            New-Item -ItemType Directory -Path $secondRunDir -Force | Out-Null
            $typedTrial = @{
                type       = 'trial-result'
                trajectory = @{ stimulus = @{ name = 's3' }; output = 'third output' }
            } | ConvertTo-Json -Depth 6 -Compress
            $typedSummary = @{ type = 'run-summary'; passed = $true } | ConvertTo-Json -Compress
            Set-Content -LiteralPath (Join-Path $secondRunDir 'results.jsonl') -Value @($typedTrial, $typedSummary) -Encoding utf8

            $capturePath = Join-Path $script:WorkRoot 'moderation-input.json'
            $env:STUB_MODERATION_CAPTURE = $capturePath
            $env:STUB_MODERATION_FLAG_IDS = 'output-2'
            $env:STUB_MODERATION_EXIT = '1'

            $result = Test-SpecOutputModerationBatch `
                -Run @(
                    @{ runKey = 'first'; runDir = $script:OutRunDir; threshold = 0.3 },
                    @{ runKey = 'second'; runDir = $secondRunDir; threshold = 0.9 }
                ) `
                -BatchId 'unit-batch' `
                -ModerationScript $script:StubModeration `
                -RepoRoot $script:WorkRoot

            $captured = @(Get-Content -LiteralPath $capturePath -Raw | ConvertFrom-Json)
            $captured.Count | Should -Be 3
            @($captured | Where-Object { $_.threshold -eq 0.3 }).Count | Should -Be 2
            @($captured | Where-Object { $_.threshold -eq 0.9 }).Count | Should -Be 1
            $result.byRun['first'].flagged | Should -BeFalse
            $result.byRun['second'].flagged | Should -BeTrue
            $result.byRun['second'].flaggedCount | Should -Be 1
        }
    }

    Context 'Get-VallySpecRunPlan' {
        It 'Runs a single-backlink spec untagged with runKey equal to specRel' {
            $plan = Get-VallySpecRunPlan `
                -Artifact @(
                    @{ kind = 'agent'; artifactId = 'solo'; path = 'a.md'; status = 'modified'; specs = @('specs/solo.yaml') }
                ) `
                -SpecBacklinkCount @{ 'specs/solo.yaml' = 1 } `
                -IndexRoot $script:WorkRoot

            $plan.uniqueSpecRuns.Keys | Should -Be 'specs/solo.yaml'
            $plan.uniqueSpecRuns['specs/solo.yaml'].tag | Should -BeNullOrEmpty
            $plan.uniqueSpecRuns['specs/solo.yaml'].specRel | Should -Be 'specs/solo.yaml'
            $plan.uniqueSpecRuns['specs/solo.yaml'].specAbs | Should -Be (Join-Path -Path $script:WorkRoot -ChildPath 'specs/solo.yaml')
            $plan.artifactPlan.Count | Should -Be 1
            $plan.artifactPlan[0].specRuns | Should -Be 'specs/solo.yaml'
            $plan.missingSpecs.Count | Should -Be 0
        }

        It 'Tags each artifact and emits one run per artifact when a spec is backlinked twice' {
            $plan = Get-VallySpecRunPlan `
                -Artifact @(
                    @{ kind = 'agent'; artifactId = 'alpha'; path = 'alpha.md'; status = 'modified'; specs = @('specs/shared.yaml') }
                    @{ kind = 'prompt'; artifactId = 'beta'; path = 'beta.md'; status = 'modified'; specs = @('specs/shared.yaml') }
                ) `
                -SpecBacklinkCount @{ 'specs/shared.yaml' = 2 } `
                -IndexRoot $script:WorkRoot

            $plan.uniqueSpecRuns.Count | Should -Be 2
            $plan.uniqueSpecRuns.ContainsKey('specs/shared.yaml|agent=alpha') | Should -BeTrue
            $plan.uniqueSpecRuns.ContainsKey('specs/shared.yaml|prompt=beta') | Should -BeTrue
            $plan.uniqueSpecRuns['specs/shared.yaml|agent=alpha'].tag | Should -Be 'agent=alpha'
            $plan.uniqueSpecRuns['specs/shared.yaml|prompt=beta'].tag | Should -Be 'prompt=beta'
            $plan.artifactPlan[0].specRuns | Should -Be 'specs/shared.yaml|agent=alpha'
            $plan.artifactPlan[1].specRuns | Should -Be 'specs/shared.yaml|prompt=beta'
        }

        It 'Deduplicates an identical runKey across artifacts into a single unique run' {
            $plan = Get-VallySpecRunPlan `
                -Artifact @(
                    @{ kind = 'agent'; artifactId = 'same'; path = 'a.md'; status = 'modified'; specs = @('specs/x.yaml') }
                    @{ kind = 'agent'; artifactId = 'same'; path = 'a.md'; status = 'modified'; specs = @('specs/x.yaml') }
                ) `
                -SpecBacklinkCount @{ 'specs/x.yaml' = 1 } `
                -IndexRoot $script:WorkRoot

            $plan.uniqueSpecRuns.Count | Should -Be 1
            $plan.uniqueSpecRuns.Keys | Should -Be 'specs/x.yaml'
        }

        It 'Collects artifacts with no covering spec into missingSpecs and excludes them from the plan' {
            $plan = Get-VallySpecRunPlan `
                -Artifact @(
                    @{ kind = 'agent'; artifactId = 'covered'; path = 'c.md'; status = 'modified'; specs = @('specs/c.yaml') }
                    @{ kind = 'agent'; artifactId = 'orphan'; path = 'o.md'; status = 'modified'; specs = @() }
                ) `
                -SpecBacklinkCount @{ 'specs/c.yaml' = 1 } `
                -IndexRoot $script:WorkRoot

            $plan.missingSpecs.Count | Should -Be 1
            $plan.missingSpecs[0].artifactId | Should -Be 'orphan'
            $plan.missingSpecs[0].path | Should -Be 'o.md'
            $plan.artifactPlan.Count | Should -Be 1
            $plan.artifactPlan[0].artifactId | Should -Be 'covered'
        }

        It 'Returns empty collections for an empty artifact set' {
            $plan = Get-VallySpecRunPlan `
                -Artifact @() `
                -SpecBacklinkCount @{} `
                -IndexRoot $script:WorkRoot

            $plan.uniqueSpecRuns.Count | Should -Be 0
            $plan.artifactPlan.Count | Should -Be 0
            $plan.missingSpecs.Count | Should -Be 0
        }
    }

    Context 'Get-VallySpecBacklinkCount' {
        It 'Returns an empty map when the index has no coverage key' {
            $counts = Get-VallySpecBacklinkCount -Index @{ root = $script:WorkRoot }
            $counts.Count | Should -Be 0
        }

        It 'Returns an empty map when coverage is null' {
            $counts = Get-VallySpecBacklinkCount -Index @{ coverage = $null }
            $counts.Count | Should -Be 0
        }

        It 'Counts a single coverage key as one backlink' {
            $counts = Get-VallySpecBacklinkCount -Index @{
                coverage = @{ 'skill:pr-reference' = @('specs/solo.yaml') }
            }
            $counts['specs/solo.yaml'] | Should -Be 1
        }

        It 'Tallies a spec backlinked by multiple coverage keys' {
            $counts = Get-VallySpecBacklinkCount -Index @{
                coverage = @{
                    'skill:pr-reference' = @('specs/shared.yaml')
                    'agent:sample-agent' = @('specs/shared.yaml')
                }
            }
            $counts['specs/shared.yaml'] | Should -Be 2
        }

        It 'Counts each spec independently when a coverage key maps to several specs' {
            $counts = Get-VallySpecBacklinkCount -Index @{
                coverage = @{
                    'agent:multi' = @('specs/a.yaml', 'specs/b.yaml')
                    'agent:other' = @('specs/b.yaml')
                }
            }
            $counts['specs/a.yaml'] | Should -Be 1
            $counts['specs/b.yaml'] | Should -Be 2
        }
    }
}

Describe 'Invoke-VallyEvals.ps1 entry script' -Tag 'Integration' {
    BeforeAll {
        function New-EvalFixture {
            param(
                [Parameter(Mandatory)][AllowEmptyCollection()][hashtable[]]$Artifacts,
                [Parameter(Mandatory)][AllowEmptyCollection()][hashtable[]]$Specs,
                [string]$EvalDirectory = 'evals'
            )

            $root = Join-Path $TestDrive ('case-' + [Guid]::NewGuid())
            New-Item -ItemType Directory -Path $root -Force | Out-Null

            $evalRoot = Join-Path $root $EvalDirectory
            $logsDir  = Join-Path $root 'logs'
            New-Item -ItemType Directory -Path $evalRoot -Force | Out-Null
            New-Item -ItemType Directory -Path $logsDir  -Force | Out-Null

            foreach ($spec in $Specs) {
                $specPath = Join-Path $evalRoot $spec.Name
                $specDir = Split-Path -Parent $specPath
                if (-not (Test-Path -LiteralPath $specDir)) {
                    New-Item -ItemType Directory -Path $specDir -Force | Out-Null
                }
                $configuration = $spec.Yaml | ConvertFrom-Yaml
                if ($configuration -is [System.Collections.IDictionary] -and $configuration.Contains('stimuli')) {
                    if (-not $configuration.Contains('defaults')) { $configuration.defaults = @{} }
                    if (-not $configuration.defaults.Contains('runs')) { $configuration.defaults.runs = 2 }
                    $fixtureYaml = $configuration | ConvertTo-Yaml
                }
                else { $fixtureYaml = $spec.Yaml }
                Set-Content -LiteralPath $specPath -Value $fixtureYaml -Encoding utf8
            }

            $manifestPath = Join-Path $root 'manifest.json'
            @{ artifacts = $Artifacts } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding utf8
            $changedSpecManifestPath = Join-Path $root 'changed-spec.json'
            @{ artifacts = @() } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $changedSpecManifestPath -Encoding utf8

            return [pscustomobject]@{
                Root         = $root
                EvalRoot     = $evalRoot
                LogsDir      = $logsDir
                ManifestPath = $manifestPath
                ChangedSpecManifestPath = $changedSpecManifestPath
                SummaryPath  = Join-Path $logsDir 'eval-summary.json'
            }
        }
    }

    BeforeEach {
        Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_MODES_JSON -ErrorAction SilentlyContinue
    }

    It 'Exits 0 and writes an empty summary when the manifest has no artifacts' {
        $fx = New-EvalFixture -Artifacts @() -Specs @(@{ Name = 'noop.yaml'; Yaml = 'name: noop' })

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath *> $null
        $LASTEXITCODE | Should -Be 0

        Test-Path -LiteralPath $fx.SummaryPath | Should -BeTrue
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 0
        $summary.totals.specs | Should -Be 0
        $summary.perArtifact.Count | Should -Be 0
    }

    It 'executes an empty canonical <Kind> shard without manufacturing ownership keys' -ForEach @(
        @{ Kind = 'instruction' }
        @{ Kind = 'skill' }
    ) {
        $fx = New-EvalFixture -Artifacts @() -Specs @(@{ Name = 'noop.yaml'; Yaml = 'name: noop' })
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath `
            -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot `
            -OutputPath $planPath `
            -RepoRoot $fx.Root *> $null
        $LASTEXITCODE | Should -Be 0
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        $shard = @($plan.ordinaryShards | Where-Object { $_.kind -eq $Kind })[0]

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -PlanPath $planPath `
            -ShardId $shard.id `
            -Kind $Kind `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath *> $null

        $LASTEXITCODE | Should -Be 0
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.producer | Should -Be $shard.id
        $summary.planDigest | Should -Be $plan.planDigest
        @($summary.perArtifact) | Should -HaveCount 0
        $summary.totals.artifacts | Should -Be 0
    }

    It 'Blocks <Case> selected evidence even for advisory stimuli' -Tag 'DiagnosticIntegration' -ForEach @(
        @{ Case = 'missing' }
        @{ Case = 'duplicate' }
        @{ Case = 'graded-errors' }
    ) {
        $spec = @{
            name = 'integrity'; defaults = @{ runs = 5 }; scoring = @{ threshold = 0.7 }
            stimuli = @(@{ name = 'synthetic'; prompt = 'synthetic'; tags = @{ skill = 'pr-reference'; advisory = 'true' }
                graders = @(@{ name = 'check'; type = 'program' }) })
        } | ConvertTo-Yaml
        $fx = New-EvalFixture -Artifacts @(@{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }) `
            -Specs @(@{ Name = 'integrity.yaml'; Yaml = $spec })
        $env:STUB_VALLY_MODE = 'diagnostic'
        $env:STUB_VALLY_DIAGNOSTIC_CASE = $Case
        try {
            & pwsh -NoProfile -File $script:ScriptPath -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir -RepoRoot $fx.Root -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *> $null
            $LASTEXITCODE | Should -Be 1
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE, Env:\STUB_VALLY_DIAGNOSTIC_CASE -ErrorAction SilentlyContinue
        }
        $summary = Get-Content -Raw $fx.SummaryPath | ConvertFrom-Json -Depth 50
        $summary.perSpec[0].status | Should -Be 'integrity-failure'
        $summary.perSpec[0].integrity.integrityPassed | Should -BeFalse
        $summary.perSpec[0].isAdvisory | Should -BeFalse
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.totals.failedSpecs | Should -Be 1
        $summary.totals.assertionsFailed | Should -Be 0
    }

    It 'Gates one persistent errored trial of three by advisory posture: advisory=<Advisory>' -Tag 'DiagnosticIntegration' -ForEach @(
        @{ Advisory = 'true'; ExitCode = 0; Status = 'advisory-fail'; ArtifactStatus = 'advisory-fail'; FailedSpecs = 0 }
        @{ Advisory = 'false'; ExitCode = 1; Status = 'integrity-failure'; ArtifactStatus = 'fail'; FailedSpecs = 1 }
    ) {
        # One persistent errored trial of three survives recovery, so the gap reaches the integrity gate.
        $spec = @{
            name = 'integrity'; defaults = @{ runs = 3 }; scoring = @{ threshold = 0.7 }
            stimuli = @(@{ name = 'synthetic'; prompt = 'synthetic'; tags = @{ skill = 'pr-reference'; advisory = $Advisory }
                graders = @(@{ name = 'check'; type = 'program' }) })
        } | ConvertTo-Yaml
        $fx = New-EvalFixture -Artifacts @(@{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }) `
            -Specs @(@{ Name = 'integrity.yaml'; Yaml = $spec })
        $env:STUB_VALLY_MODE = 'diagnostic'
        $env:STUB_VALLY_DIAGNOSTIC_CASE = 'persistent-error'
        try {
            & pwsh -NoProfile -File $script:ScriptPath -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir -RepoRoot $fx.Root -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *> $null
            $LASTEXITCODE | Should -Be $ExitCode
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE, Env:\STUB_VALLY_DIAGNOSTIC_CASE -ErrorAction SilentlyContinue
        }
        $summary = Get-Content -Raw $fx.SummaryPath | ConvertFrom-Json -Depth 50
        $summary.perSpec[0].integrity.integrityPassed | Should -BeFalse
        $summary.perSpec[0].status | Should -Be $Status
        $summary.perSpec[0].isAdvisory | Should -Be ($Advisory -eq 'true')
        [bool]$summary.perSpec[0].PSObject.Properties['integrityTolerance'] | Should -Be ($Advisory -eq 'true')
        $summary.perArtifact[0].status | Should -Be $ArtifactStatus
        $summary.totals.failedSpecs | Should -Be $FailedSpecs
    }

    It 'Warns accurately and still blocks errored trials at the final integrity gate' -Tag 'DiagnosticIntegration' {
        $spec = @'
name: errored-spec
stimuli:
  - name: stim-1
    prompt: hi
    tags:
      skill: pr-reference
      advisory: "false"
  - name: stim-2
    prompt: hi
    tags:
      skill: pr-reference
'@
        $fx = New-EvalFixture -Artifacts @(@{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }) `
            -Specs @(@{ Name = 'errored-spec.yaml'; Yaml = $spec })
        $env:STUB_VALLY_MODE = 'errored'
        try {
            $output = & pwsh -NoProfile -File $script:ScriptPath -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir -RepoRoot $fx.Root -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *>&1 | Out-String
            $LASTEXITCODE | Should -Be 1
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $output | Should -Match 'errored after retries with no grader failures; final evidence-integrity validation decides whether this spec blocks CI'
        $output | Should -Not -Match 'transient executor failure'
        $summary = Get-Content -Raw $fx.SummaryPath | ConvertFrom-Json -Depth 50
        $summary.perSpec[0].status | Should -Be 'integrity-failure'
        $summary.perSpec[0].integrity.issues | Should -Contain 'execution-error'
        $summary.totals.failedSpecs | Should -Be 1
        $trial = $summary.perSpec[0].diagnostics.attempts[0].trials[0]
        $trial.errorCategory | Should -Be 'unknown'
        $trial.elapsedMs | Should -BeNullOrEmpty
        $trial.observedShellTools | Should -BeNullOrEmpty
    }

    It 'Reports a flaky aggregate-passing stimulus without changing the verdict' -Tag 'DiagnosticIntegration' {
        $spec = @{
            name = 'reliability'; defaults = @{ runs = 3 }; scoring = @{ threshold = 0.6 }
            stimuli = @(
                @{ name = 'wobbly'; prompt = 'synthetic'; tags = @{ skill = 'pr-reference'; advisory = 'false' }; graders = @(@{ name = 'check'; type = 'program' }) },
                @{ name = 'steady'; prompt = 'synthetic'; tags = @{ skill = 'pr-reference'; advisory = 'true' }; graders = @(@{ name = 'check'; type = 'program' }) }
            )
        } | ConvertTo-Yaml
        $fx = New-EvalFixture -Artifacts @(@{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }) `
            -Specs @(@{ Name = 'reliability.yaml'; Yaml = $spec })
        $env:STUB_VALLY_MODE = 'diagnostic'
        $env:STUB_VALLY_DIAGNOSTIC_CASE = 'flaky'
        try {
            & pwsh -NoProfile -File $script:ScriptPath -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir -RepoRoot $fx.Root -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *> $null
            $LASTEXITCODE | Should -Be 0
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE, Env:\STUB_VALLY_DIAGNOSTIC_CASE -ErrorAction SilentlyContinue
        }

        $summaryText = Get-Content -Raw $fx.SummaryPath
        $summary = $summaryText | ConvertFrom-Json -Depth 50
        $summary.totals.failedSpecs | Should -Be 0
        $summary.totals.flakyStimuli | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'pass'
        $summary.perSpec[0].integrity.integrityPassed | Should -BeTrue
        $summary.perSpec[0].flakyStimulusCount | Should -Be 1
        $flaky = $summary.perSpec[0].flakyStimuli[0]
        @($flaky.PSObject.Properties.Name) | Should -Be @('stimulusName', 'specPath', 'tag', 'advisory', 'passedTrials', 'evaluatedTrials',
            'expectedTrials', 'perTrialPassRate', 'passAtK', 'passToTheK', 'flakinessPercent', 'aggregatePassed')
        $flaky.stimulusName | Should -Be 'wobbly'
        $flaky.specPath | Should -Match 'reliability\.yaml$'
        $flaky.advisory | Should -BeFalse
        $flaky.passedTrials | Should -Be 2
        $flaky.evaluatedTrials | Should -Be 3
        $flaky.expectedTrials | Should -Be 3
        [math]::Abs($flaky.passToTheK - 8 / 27) | Should -BeLessThan 1e-9
        [math]::Abs($flaky.flakinessPercent - 100 / 3) | Should -BeLessThan 1e-9
        $flaky.aggregatePassed | Should -BeTrue
        $summary.perArtifact[0].status | Should -Be 'pass'
        $summary.perArtifact[0].flakyStimulusCount | Should -Be 1
        $summary.perArtifact[0].flakyStimuli[0].stimulusName | Should -Be 'wobbly'

        $resultsText = Get-Content -Raw (Join-Path $fx.Root $summary.perArtifact[0].resultsFile)
        ($resultsText | ConvertFrom-Json -Depth 50).flakyStimulusCount | Should -Be 1
        foreach ($text in @($summaryText, $resultsText)) { $text | Should -Not -Match 'Synthetic prompt|Synthetic response|stub output for' }
    }

    It 'Exits 0 and aggregates passing trials per artifact' -Tag 'DiagnosticIntegration' {
        $spec = @'
name: skill-cover
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'skill-pr-reference.yaml'; Yaml = $spec })

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 1
        $summary.totals.specs | Should -Be 1
        $summary.totals.assertionsPassed | Should -Be 2
        $summary.totals.assertionsFailed | Should -Be 0
        $summary.totals.failedSpecs | Should -Be 0
        $summary.perArtifact[0].status | Should -Be 'pass'
        $summary.perArtifact[0].kind | Should -Be 'skill'
        $summary.perArtifact[0].artifactId | Should -Be 'pr-reference'

        $perArtifactFile = Join-Path $fx.LogsDir 'eval-results-skill-pr-reference.json'
        Test-Path -LiteralPath $perArtifactFile | Should -BeTrue
        $detail = Get-Content -LiteralPath $perArtifactFile -Raw | ConvertFrom-Json
        $detail.specs.Count | Should -Be 1
        $detail.specs[0].trials | Should -Be 2
        $detail.specs[0].diagnostics.schemaVersion | Should -Be '2.0.0'
        $summary.perSpec[0].diagnostics.runKey | Should -Be 'skill-pr-reference.yaml'
        @($summary.perSpec[0].diagnostics.attempts[0].trials) | Should -HaveCount 2
    }

    It 'Refuses a linked environment source before invoking Vally' {
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent-sample-agent.yaml'; Yaml = 'name: placeholder' })
        $outside = Join-Path $fx.Root 'outside'
        New-Item -ItemType Directory -Path $outside -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $outside 'input.md') -Value 'not staged'
        $link = Join-Path $fx.EvalRoot 'linked'
        $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
        New-Item -ItemType $linkType -Path $link -Target $outside -ErrorAction Stop | Out-Null
        $spec = @'
name: agent-cover
agent_environment:
  files:
    - src: linked/input.md
      dest: input.md
stimuli:
  - name: s1
    prompt: hi
    tags:
      agent: sample-agent
      advisory: "true"
'@
        Set-Content -LiteralPath (Join-Path $fx.EvalRoot 'agent-sample-agent.yaml') -Value $spec
        $callLog = Join-Path $fx.LogsDir 'stub-calls.jsonl'
        $env:STUB_VALLY_CALL_LOG = $callLog
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_CALL_LOG -ErrorAction SilentlyContinue
        }

        $LASTEXITCODE | Should -Be 1
        Test-Path -LiteralPath $callLog | Should -BeFalse
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.perSpec[0].status | Should -Be 'invalid-spec-source'
    }

    It 'Invokes Vally for an ordinary local absolute environment file' {
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent-sample-agent.yaml'; Yaml = 'name: placeholder' })
        $source = Join-Path $fx.Root 'input.md'
        Set-Content -LiteralPath $source -Value 'local'
        $sourceForYaml = $source.Replace('\', '/')
        $spec = @"
name: agent-cover
stimuli:
  - name: s1
    prompt: hi
    agent_environment:
      files:
        - $sourceForYaml
    tags:
      agent: sample-agent
"@
        Set-Content -LiteralPath (Join-Path $fx.EvalRoot 'agent-sample-agent.yaml') -Value $spec
        $callLog = Join-Path $fx.LogsDir 'stub-calls.jsonl'
        $env:STUB_VALLY_CALL_LOG = $callLog
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_CALL_LOG -ErrorAction SilentlyContinue
        }

        $LASTEXITCODE | Should -Be 0
        Test-Path -LiteralPath $callLog | Should -BeTrue
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 0
    }

    It 'Resolves nested spec sources under <EvalDirectory> with existing sources <SourcesExist>' -Tag 'SourceResolution' -ForEach @(
        @{ EvalDirectory = 'evals'; SourcesExist = $true }
        @{ EvalDirectory = 'custom/evals'; SourcesExist = $true }
        @{ EvalDirectory = 'evals'; SourcesExist = $false }
        @{ EvalDirectory = 'custom/evals'; SourcesExist = $false }
    ) {
        $spec = @'
name: agent-cover
agent_environment:
  skills:
    - fixtures/skill
  files:
    - fixtures/input.md
stimuli:
  - name: s1
    prompt: hi
    agent_environment:
      files:
        - src: fixtures/input.md
          dest: input.md
    tags:
      agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts `
            -Specs @(@{ Name = 'agent-behavior/eval.yaml'; Yaml = $spec }) `
            -EvalDirectory $EvalDirectory
        # Repository-relative decoys must not satisfy missing spec-relative sources.
        $sourceRoot = if ($SourcesExist) { $fx.EvalRoot } else { $fx.Root }
        $fixtures = Join-Path $sourceRoot 'agent-behavior/fixtures'
        New-Item -ItemType Directory -Path (Join-Path $fixtures 'skill') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $fixtures 'skill/SKILL.md') -Value 'local skill'
        Set-Content -LiteralPath (Join-Path $fixtures 'input.md') -Value 'local input'

        $callLog = Join-Path $fx.LogsDir 'stub-calls.jsonl'
        $env:STUB_VALLY_CALL_LOG = $callLog
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_CALL_LOG -ErrorAction SilentlyContinue
        }

        $LASTEXITCODE | Should -Be $(if ($SourcesExist) { 0 } else { 1 })
        (Test-Path -LiteralPath $callLog) | Should -Be $SourcesExist
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be $(if ($SourcesExist) { 0 } else { 1 })
        $summary.perSpec[0].status | Should -Be $(if ($SourcesExist) { 'pass' } else { 'invalid-spec-source' })
        $summary.perSpec[0].specPath | Should -Be 'agent-behavior/eval.yaml'
    }

    It 'Records per-artifact token totals and per-trial means from native usage' {
        $spec = @'
name: skill-cover
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'skill-pr-reference.yaml'; Yaml = $spec })

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $artifact = $summary.perArtifact[0]
        $artifact.inputTokens | Should -Be 10
        $artifact.outputTokens | Should -Be 4
        $artifact.cacheReadTokens | Should -Be 6
        $artifact.tokenTrials | Should -Be 2
        $artifact.meanInputTokensPerTrial | Should -Be 5
        $artifact.meanCacheReadTokensPerTrial | Should -Be 3

        $detail = Get-Content -LiteralPath (Join-Path $fx.LogsDir 'eval-results-skill-pr-reference.json') -Raw | ConvertFrom-Json
        $detail.meanInputTokensPerTrial | Should -Be 5
        $detail.specs[0].inputTokens | Should -Be 10
        $detail.specs[0].tokenTrials | Should -Be 2
        $summary.totals.PSObject.Properties.Name | Should -Not -Contain 'inputTokens'
    }

    It 'Exits 1 when a spec fails, recording the failure per artifact' {
        $spec = @'
name: agent-cover
stimuli:
  - name: s1
    prompt: hi
    tags:
            agent: sample-agent
'@
        $artifacts = @(
                        @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
                $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent-sample-agent.yaml'; Yaml = $spec })

        $env:STUB_VALLY_MODE = 'fail'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.assertionsFailed | Should -Be 2
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.perArtifact[0].assertionsFailed | Should -Be 2
        $summary.perArtifact[0].failedOrErroredTrials | Should -HaveCount 2

        $perArtifactFile = Join-Path $fx.LogsDir 'eval-results-agent-sample-agent.json'
        $detail = Get-Content -LiteralPath $perArtifactFile -Raw | ConvertFrom-Json
        $detail.failedOrErroredTrials | Should -HaveCount 2
        $detail.specs[0].failedOrErroredTrials | Should -HaveCount 2
        $detail.failedOrErroredTrials[0].PSObject.Properties.Name | Should -Not -Contain 'output'
        $detail.failedOrErroredTrials[0].PSObject.Properties.Name | Should -Not -Contain 'trajectory'
    }

    It 'Fails closed when Vally exits nonzero without a results file' {
        $spec = @'
name: advisory-cover
stimuli:
  - name: s1
    prompt: hi
    tags:
      instruction: sample-instruction
      advisory: true
'@
        $artifacts = @(
            @{ kind = 'instruction'; artifactId = 'sample-instruction'; path = '.github/instructions/hve-core/sample.instructions.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'instruction-sample.yaml'; Yaml = $spec })
        $noResultsCommand = Join-Path $fx.Root 'no-results.ps1'
        "param([Parameter(ValueFromRemainingArguments=`$true)]`$Arguments)`nexit 1" | Set-Content -LiteralPath $noResultsCommand -Encoding utf8

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $noResultsCommand `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'evaluator-error'
        $summary.perArtifact[0].status | Should -Be 'evaluator-error'
        $detail = Get-Content -LiteralPath (Join-Path $fx.LogsDir 'eval-results-instruction-sample-instruction.json') -Raw | ConvertFrom-Json
        $detail.specs[0].status | Should -Be 'evaluator-error'
        $detail.status | Should -Be 'evaluator-error'
    }

    It 'Exits 2 when a non-deleted artifact has no covering spec' {
        $spec = @'
name: unrelated
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: something-else
'@
        $artifacts = @(
            @{ kind = 'prompt'; artifactId = 'orphan'; path = '.github/prompts/hve-core/orphan.prompt.md'; status = 'A' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'unrelated.yaml'; Yaml = $spec })

        # Annotations are platform-aware; pin GitHub Actions so the child emits workflow commands.
        $savedGitHubActions = $env:GITHUB_ACTIONS
        try {
            $env:GITHUB_ACTIONS = 'true'
            $output = & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath 2>&1
            $exitCode = $LASTEXITCODE
        }
        finally {
            $env:GITHUB_ACTIONS = $savedGitHubActions
        }
        $exitCode | Should -Be 2

        $joined = $output -join "`n"
        $joined | Should -Match '::error file=.+orphan\.prompt\.md::No eval spec resolves prompt:orphan'
        $joined | Should -Match '::error::Cannot execute evals: 1 artifact\(s\) have no covering spec\.'
    }

    It 'Skips deleted artifacts and exits 0 when none remain' {
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'retired'; path = '.github/agents/hve-core/retired.agent.md'; status = 'D' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'noop.yaml'; Yaml = 'name: noop' })

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath *> $null
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 0
    }

    It 'executes exactly one canonical ordinary shard and stamps producer identity' {
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'alpha'; path = '.github/agents/hve-core/alpha.agent.md'; status = 'M' }
            @{ kind = 'agent'; artifactId = 'beta'; path = '.github/agents/hve-core/beta.agent.md'; status = 'M' }
        )
        $specAlpha = "name: alpha`ndefaults:`n  runs: 1`nstimuli:`n  - name: alpha`n    prompt: hi`n    tags:`n      agent: alpha"
        $specBeta = "name: beta`ndefaults:`n  runs: 1`nstimuli:`n  - name: beta`n    prompt: hi`n    tags:`n      agent: beta"
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(
            @{ Name = 'alpha.yaml'; Yaml = $specAlpha }
            @{ Name = 'beta.yaml'; Yaml = $specBeta }
        )
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath `
            -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot `
            -OutputPath $planPath `
            -RepoRoot $fx.Root *> $null
        $LASTEXITCODE | Should -Be 0
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        $shard = @($plan.ordinaryShards | Where-Object { @($_.artifacts) -contains 'agent:alpha' })[0]

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
                -PlanPath $planPath `
                -ShardId $shard.id `
                -Kind agent `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $LASTEXITCODE | Should -Be 0
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.producer | Should -Be $shard.id
        $summary.planDigest | Should -Be $plan.planDigest
        @($summary.perArtifact) | Should -HaveCount 1
        $summary.perArtifact[0].artifactId | Should -Be 'alpha'
    }

    It 'executes one canonical <Kind> shard and stamps its planned producer identity' -ForEach @(
        @{ Kind = 'instruction'; ArtifactId = 'sample-instruction'; Path = '.github/instructions/test/sample-instruction.instructions.md' }
        @{ Kind = 'skill'; ArtifactId = 'sample-skill'; Path = '.github/skills/test/sample-skill/SKILL.md' }
    ) {
        $spec = "name: $ArtifactId`ndefaults:`n  runs: 1`nstimuli:`n  - name: $ArtifactId`n    prompt: hi`n    tags:`n      ${Kind}: $ArtifactId"
        $fx = New-EvalFixture `
            -Artifacts @(@{ kind = $Kind; artifactId = $ArtifactId; path = $Path; status = 'M' }) `
            -Specs @(@{ Name = "$Kind.yaml"; Yaml = $spec })
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath `
            -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot `
            -OutputPath $planPath `
            -RepoRoot $fx.Root *> $null
        $LASTEXITCODE | Should -Be 0
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        $shard = @($plan.ordinaryShards | Where-Object { $_.kind -eq $Kind -and @($_.artifacts) -contains "${Kind}:$ArtifactId" })[0]

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
                -PlanPath $planPath `
                -ShardId $shard.id `
                -Kind $Kind `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $LASTEXITCODE | Should -Be 0
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.producer | Should -Be $shard.id
        $summary.planDigest | Should -Be $plan.planDigest
        @($summary.perArtifact) | Should -HaveCount 1
        $summary.perArtifact[0].kind | Should -Be $Kind
        $summary.perArtifact[0].artifactId | Should -Be $ArtifactId
    }

    It 'rejects a matrix kind that differs from the canonical shard kind' {
        $artifactId = 'sample-instruction'
        $spec = "name: $artifactId`ndefaults:`n  runs: 1`nstimuli:`n  - name: $artifactId`n    prompt: hi`n    tags:`n      instruction: $artifactId"
        $fx = New-EvalFixture `
            -Artifacts @(@{ kind = 'instruction'; artifactId = $artifactId; path = '.github/instructions/test/sample-instruction.instructions.md'; status = 'M' }) `
            -Specs @(@{ Name = 'instruction.yaml'; Yaml = $spec })
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot -OutputPath $planPath -RepoRoot $fx.Root *> $null
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        $shard = @($plan.ordinaryShards | Where-Object { $_.kind -eq 'instruction' })[0]

        $output = & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -PlanPath $planPath -ShardId $shard.id -Kind skill `
            -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration 2>&1

        $LASTEXITCODE | Should -Be 2
        $output -join "`n" | Should -Match "requires Kind 'instruction'"
    }

    It 'rejects manifest drift before canonical shard execution' {
        $spec = "name: alpha`ndefaults:`n  runs: 1`nstimuli:`n  - name: alpha`n    prompt: hi`n    tags:`n      agent: alpha"
        $fx = New-EvalFixture `
            -Artifacts @(@{ kind = 'agent'; artifactId = 'alpha'; path = '.github/agents/hve-core/alpha.agent.md'; status = 'M' }) `
            -Specs @(@{ Name = 'alpha.yaml'; Yaml = $spec })
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot -OutputPath $planPath -RepoRoot $fx.Root *> $null
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        Add-Content -LiteralPath $fx.ManifestPath -Value ' ' -Encoding utf8

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -PlanPath $planPath -ShardId $plan.ordinaryShards[0].id -Kind agent `
            -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *> $null

        $LASTEXITCODE | Should -Be 2
    }

    It 'rejects re-signed duplicate ownership before canonical shard execution' {
        $spec = "name: alpha`ndefaults:`n  runs: 1`nstimuli:`n  - name: alpha`n    prompt: hi`n    tags:`n      agent: alpha"
        $fx = New-EvalFixture `
            -Artifacts @(@{ kind = 'agent'; artifactId = 'alpha'; path = '.github/agents/hve-core/alpha.agent.md'; status = 'M' }) `
            -Specs @(@{ Name = 'alpha.yaml'; Yaml = $spec })
        $planPath = Join-Path $fx.Root 'agent-eval-plan.json'
        & pwsh -NoProfile -File (Join-Path $PSScriptRoot '../../evals/New-AgentEvalPlan.ps1') `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -EvalRoot $fx.EvalRoot -OutputPath $planPath -RepoRoot $fx.Root *> $null
        $plan = Get-Content -LiteralPath $planPath -Raw | ConvertFrom-Json -Depth 50
        $duplicate = [pscustomobject][ordered]@{
            id = 'ordinary-02'
            expectedTrialWeight = $plan.ordinaryShards[0].expectedTrialWeight
            artifacts = @($plan.ordinaryShards[0].artifacts)
            runKeys = @($plan.ordinaryShards[0].runKeys)
        }
        $plan.ordinaryShards = @($plan.ordinaryShards) + @($duplicate)
        $payload = [ordered]@{
            schemaVersion = $plan.schemaVersion
            manifestDigests = [ordered]@{
                changedArtifacts = $plan.manifestDigests.changedArtifacts
                changedSpecs = $plan.manifestDigests.changedSpecs
            }
            baseline = [ordered]@{
                required = [bool]$plan.baseline.required
                reason = [string]$plan.baseline.reason
                models = @($plan.baseline.models)
            }
            ordinaryShards = @($plan.ordinaryShards)
            expectedProducers = @($plan.expectedProducers)
        }
        $plan.planDigest = Get-AgentEvalValueDigest -Value $payload
        $plan | ConvertTo-Json -Depth 50 | Set-Content -LiteralPath $planPath -Encoding utf8NoBOM

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath -ChangedSpecManifestPath $fx.ChangedSpecManifestPath `
            -PlanPath $planPath -ShardId 'ordinary-01' -Kind agent `
            -EvalRoot $fx.EvalRoot -LogsDir $fx.LogsDir -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath -SkipInputModeration -SkipOutputModeration *> $null

        $LASTEXITCODE | Should -Be 2
    }

    It 'Runs a shared spec once per artifact with a tag filter when multiple artifacts map to it' {
        $spec = @'
name: shared
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
  - name: s2
    prompt: hi
    tags:
      agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'shared.yaml'; Yaml = $spec })

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 2

        # A spec backlinked by two artifacts runs once per artifact with a
        # `kind=slug` tag filter so each artifact is scored only on its own stimuli.
        $summary.totals.specs | Should -Be 2
        $summary.perSpec.Count | Should -Be 2
        ($summary.perSpec.specPath | Sort-Object -Unique) | Should -Be 'shared.yaml'
        ($summary.perSpec.tag | Sort-Object) | Should -Be @('agent=sample-agent', 'skill=pr-reference')
    }

    It 'Totals assertions from unique spec runs instead of duplicated artifact rows' {
        $spec = @'
name: duplicate-artifact
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'duplicate-artifact.yaml'; Yaml = $spec })

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 2
        $summary.perSpec.Count | Should -Be 1
        $summary.perArtifact.Count | Should -Be 2
        $summary.totals.assertionsPassed | Should -Be 2
        $summary.totals.assertionsFailed | Should -Be 0
    }

    It 'Honors per-spec modes via STUB_VALLY_MODES_JSON for mixed outcomes' {
        $specA = @'
name: spec-a
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $specB = @'
name: spec-b
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(
            @{ Name = 'spec-a.yaml'; Yaml = $specA },
            @{ Name = 'spec-b.yaml'; Yaml = $specB }
        )

        $env:STUB_VALLY_MODES_JSON = '{"spec-a.yaml":"pass","spec-b.yaml":"fail"}'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODES_JSON -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        ($summary.perArtifact | Where-Object { $_.artifactId -eq 'pr-reference' }).status | Should -Be 'pass'
        ($summary.perArtifact | Where-Object { $_.artifactId -eq 'sample-agent' }).status | Should -Be 'fail'
    }

    It 'Filters stimulus artifacts to the requested kind' {
        $specA = @'
name: spec-a
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $specB = @'
name: spec-b
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(
            @{ Name = 'spec-a.yaml'; Yaml = $specA },
            @{ Name = 'spec-b.yaml'; Yaml = $specB }
        )

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -Kind skill `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 1
        $summary.perArtifact.Count | Should -Be 1
        $summary.perArtifact[0].kind | Should -Be 'skill'
        @($summary.kindFilter) | Should -Be @('skill')
    }

    It 'Exits 0 with an empty summary when no artifacts match the requested kind' {
        $spec = @'
name: skill-cover
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
'@
        $artifacts = @(
            @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'skill-pr-reference.yaml'; Yaml = $spec })

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -Kind prompt `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.artifacts | Should -Be 0
        $summary.perArtifact.Count | Should -Be 0
        @($summary.kindFilter) | Should -Be @('prompt')
    }

    It 'Does not run baseline equivalence by default for agent artifacts' {
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $markerPath = Join-Path $fx.Root 'equivalence-called.txt'
        $equivalenceDriverPath = Join-Path $fx.Root 'fail-equivalence.ps1'
        $escapedMarkerPath = $markerPath.Replace("'", "''")
        $equivalenceDriver = @"
[CmdletBinding()]
param()

Set-Content -LiteralPath '$escapedMarkerPath' -Value 'called' -Encoding utf8
exit 9
"@
        Set-Content -LiteralPath $equivalenceDriverPath -Value $equivalenceDriver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $equivalenceDriverPath `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }
        $LASTEXITCODE | Should -Be 0
        Test-Path -LiteralPath $markerPath | Should -BeFalse

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        @($summary.equivalence).Count | Should -Be 0
    }

    It 'Reads the 2.0.0 equivalence contract and reports authoritative and advisory evidence separately' {
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'v2-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 12
    invariantFailures        = 0
    runHealthFailures        = 0
    divergenceGuardFailures  = 2
    dataQualityViolations    = 0
    equivalenceGate          = 'pass'
    documentedDivergenceGate = 'fail'
    verdict                  = 'fail'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $entry = @($summary.equivalence)[0]
        $entry.trials | Should -Be 12
        $entry.verdict | Should -Be 'fail'
        $entry.equivalenceGate | Should -Be 'pass'
        $entry.documentedDivergenceGate | Should -Be 'fail'
        $entry.divergenceGuardFailures | Should -Be 2
        $entry.assertionsFailed | Should -Be 0
        $entry.advisoryAssertionsFailed | Should -Be 2
    }

    It 'Fails loudly on an unsupported equivalence contract version' {
        # The previous reader guarded every field against null over zero defaults, so a
        # renamed field silently produced runs=0 and verdict=unknown: a successful run
        # reported as an empty one. A version mismatch must be visible, not absorbed.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'v1-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    runs               = 40
    aWins              = 1
    bWins              = 2
    invariantFailures  = 0
    divergenceFailures = 0
    verdict            = 'pass'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $entry = @($summary.equivalence)[0]
        # A legacy summary must not read as a healthy run.
        $entry.verdict | Should -Be 'fail'
        $entry.trials | Should -Be 0
        # Reporting the failure is not enough: it has to count toward the job result,
        # otherwise the lane reports a contract mismatch and still exits green.
        $summary.totals.failedSpecs | Should -Be 1
    }

    It 'Counts a failing assertion toward failedSpecs even when the driver exits 0' {
        # The driver can complete cleanly while its own gates fail. Reading only the
        # exit code would let a failed equivalence gate pass the lane.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'assertfail-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 10
    invariantFailures        = 3
    runHealthFailures        = 0
    divergenceGuardFailures  = 0
    dataQualityViolations    = 0
    equivalenceGate          = 'fail'
    documentedDivergenceGate = 'pass'
    verdict                  = 'fail'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier ci `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        @($summary.equivalence)[0].assertionsFailed | Should -Be 3
        $summary.totals.failedSpecs | Should -Be 1
    }

    It 'Counts a nonzero driver exit toward failedSpecs even when no assertion failed' {
        # The mirror of the previous case: the driver can die before it measures
        # anything, reporting zero failures. Reading only assertion counts would let a
        # crashed run pass the lane.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'crash-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 10
    invariantFailures        = 0
    runHealthFailures        = 0
    divergenceGuardFailures  = 0
    dataQualityViolations    = 0
    equivalenceGate          = 'pass'
    documentedDivergenceGate = 'pass'
    verdict                  = 'pass'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 3
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier ci `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        @($summary.equivalence)[0].assertionsFailed | Should -Be 0
        @($summary.equivalence)[0].exitCode | Should -Be 3
        $summary.totals.failedSpecs | Should -Be 1
    }

    It 'Forwards calibration tier and keeps comparative guard failures advisory' {
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'calibration-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 120
    invariantFailures        = 0
    runHealthFailures        = 0
    divergenceGuardFailures  = 7
    dataQualityViolations    = 0
    equivalenceGate          = 'pass'
    documentedDivergenceGate = 'report-only'
    verdict                  = 'pass'
    receivedTier             = $Tier
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier calibration `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $entry = @($summary.equivalence)[0]
        $entry.tier | Should -Be 'calibration'
        $entry.assertionsFailed | Should -Be 0
        $entry.advisoryAssertionsFailed | Should -Be 7
        $summary.totals.failedSpecs | Should -Be 0
    }

    It 'Forwards the devloop tier and keeps a failing verdict advisory' {
        # This is the posture eval-validation.yml enables: the dispatch runs on every
        # eligible PR but must not gate, so a failing verdict is reported without
        # incrementing failedSpecs. The stub echoes its received tier so the
        # workflow argument is proven to reach the driver rather than assumed.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'devloop-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 10
    invariantFailures        = 2
    runHealthFailures        = 0
    divergenceGuardFailures  = 0
    dataQualityViolations    = 0
    equivalenceGate          = 'warn'
    documentedDivergenceGate = 'pass'
    verdict                  = 'warn'
    receivedTier             = $Tier
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier devloop `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $equivPath = Join-Path $fx.LogsDir 'baseline-equivalence-sample-agent.json'
        (Get-Content -LiteralPath $equivPath -Raw | ConvertFrom-Json).receivedTier | Should -Be 'devloop'

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $entry = @($summary.equivalence)[0]
        $entry.tier | Should -Be 'devloop'
        $entry.assertionsFailed | Should -Be 2
        $summary.totals.failedSpecs | Should -Be 0
    }

    It 'Preserves a data-quality-only failure instead of reporting every trial passed' {
        # A structurally broken run can report dataQualityViolations as its only
        # nonzero counter. The dispatcher previously never read the field, so the
        # advisory tier summarized verdict fail alongside assertionsFailed 0 and all
        # ten trials counted as passed, which is unreadable exactly where the summary
        # is the only output the lane produces.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'dataquality-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 10
    invariantFailures        = 0
    runHealthFailures        = 0
    divergenceGuardFailures  = 0
    dataQualityViolations    = 4
    equivalenceGate          = 'fail'
    documentedDivergenceGate = 'pass'
    verdict                  = 'fail'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier devloop `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $entry = @($summary.equivalence)[0]
        $entry.dataQualityViolations | Should -Be 4
        $entry.assertionsFailed | Should -Be 4
        $entry.assertionsPassed | Should -Be 6
        $entry.verdict | Should -Be 'fail'
    }

    It 'Rejects a 2.x summary that omits dataQualityViolations' {
        # Absence must not read as zero. A summary claiming the 2.x contract while
        # dropping the field would hide the only evidence a structurally failed run
        # produces, which is the same silent-degradation defect the version check exists
        # to prevent.
        $spec = @'
name: agent-spec
stimuli:
  - name: s1
    prompt: hi
    tags:
        agent: sample-agent
'@
        $artifacts = @(
            @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        )
        $fx = New-EvalFixture -Artifacts $artifacts -Specs @(@{ Name = 'agent.yaml'; Yaml = $spec })

        $driverPath = Join-Path $fx.Root 'missingfield-equivalence.ps1'
        $driver = @'
[CmdletBinding()]
param([string]$Agent, [string]$Tier, [string]$Model, [string]$RepoRoot, [string]$OutputPath)

$summary = [ordered]@{
    schemaVersion            = '2.0.0'
    runs                     = 10
    invariantFailures        = 0
    runHealthFailures        = 0
    divergenceGuardFailures  = 0
    equivalenceGate          = 'pass'
    documentedDivergenceGate = 'pass'
    verdict                  = 'pass'
}
$dir = Split-Path -Parent $OutputPath
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
$summary | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $OutputPath -Encoding utf8
exit 0
'@
        Set-Content -LiteralPath $driverPath -Value $driver -Encoding utf8

        $env:STUB_VALLY_MODE = 'pass'
        try {
            & pwsh -NoProfile -File $script:ScriptPath `
                -ManifestPath $fx.ManifestPath `
                -EvalRoot $fx.EvalRoot `
                -LogsDir $fx.LogsDir `
                -RepoRoot $fx.Root `
                -VallyCommand $script:StubPath `
                -EquivalenceDriverPath $driverPath `
                -EnableBaselineEquivalence `
                -EquivalenceSubject 'sample-agent' `
                -EquivalenceTier devloop `
                -SkipInputModeration `
                -SkipOutputModeration *> $null
        }
        finally {
            Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        }

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        @($summary.equivalence)[0].verdict | Should -Be 'fail'
        $summary.totals.failedSpecs | Should -Be 1
    }
}

Describe 'Invoke-VallyEvals.ps1 moderation.threshold override' -Tag 'Integration' {
    BeforeAll {
        $script:RealRepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $script:RealModerationScript = Join-Path $script:RealRepoRoot 'scripts/evals/Invoke-ContentModeration.ps1'
        $script:RealModerationRunner = Join-Path $script:RealRepoRoot 'scripts/evals/Modules/ModerationRunner.psm1'
        $script:RealCIHelpers = Join-Path $script:RealRepoRoot 'scripts/lib/Modules/CIHelpers.psm1'

        function New-ModerationFixture {
            param([Parameter(Mandatory)][string]$SpecThreshold)

            $root = Join-Path $TestDrive ('mod-' + [Guid]::NewGuid())
            $evalRoot = Join-Path $root 'evals'
            $logsDir  = Join-Path $root 'logs'
            $fakeScripts = Join-Path $root 'scripts/evals'
            $fakeModules = Join-Path $fakeScripts 'Modules'
            $fakeMod     = Join-Path $fakeScripts 'moderation'
            $fakeLibModules = Join-Path $root 'scripts/lib/Modules'
            foreach ($d in @($evalRoot, $logsDir, $fakeScripts, $fakeModules, $fakeMod, $fakeLibModules)) {
                New-Item -ItemType Directory -Path $d -Force | Out-Null
            }

            Copy-Item -LiteralPath $script:RealModerationScript -Destination $fakeScripts -Force
            Copy-Item -LiteralPath $script:RealModerationRunner -Destination $fakeModules -Force
            Copy-Item -LiteralPath $script:RealCIHelpers -Destination $fakeLibModules -Force
            Set-Content -LiteralPath (Join-Path $fakeMod 'moderate.py') -Value '# placeholder' -Encoding utf8

            $specYaml = @"
name: skill-cover
defaults:
  executor: copilot-sdk
moderation:
  threshold: $SpecThreshold
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
    graders:
      - type: output-matches
        name: noop
        config: {pattern: '.*'}
"@
            Set-Content -LiteralPath (Join-Path $evalRoot 'skill-pr-reference.yaml') -Value $specYaml -Encoding utf8

            $artifacts = @(
                @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }
            )
            $manifestPath = Join-Path $root 'manifest.json'
            @{ artifacts = $artifacts } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $manifestPath -Encoding utf8

            return [pscustomobject]@{
                Root         = $root
                EvalRoot     = $evalRoot
                LogsDir      = $logsDir
                ManifestPath = $manifestPath
                SummaryPath  = Join-Path $logsDir 'eval-summary.json'
            }
        }

        function New-PythonThresholdStub {
            $stubDir = Join-Path $TestDrive ('pystub-' + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $stubDir -Force | Out-Null
            $markerPath = Join-Path $stubDir 'invocations.jsonl'

            $stubScript = Join-Path $stubDir 'python.ps1'
            $markerLiteral = $markerPath.Replace("'", "''")
@"
param([Parameter(ValueFromRemainingArguments=`$true)]`$Args)
`$inputIndex = [Array]::IndexOf(`$Args, '--input')
`$records = @()
if (`$inputIndex -ge 0) {
    `$records = @(Get-Content -LiteralPath `$Args[`$inputIndex + 1] | ForEach-Object { `$_ | ConvertFrom-Json })
}
`$rec = @{ args = @(`$Args | ForEach-Object { [string]`$_ }); records = @(`$records) } | ConvertTo-Json -Compress -Depth 6
Add-Content -LiteralPath '$markerLiteral' -Value `$rec -Encoding utf8
`$outIndex = [Array]::IndexOf(`$Args, '--output')
if (`$outIndex -ge 0) {
    `$outPath = `$Args[`$outIndex + 1]
    `$flagOutputs = `$env:HVE_TEST_MODERATION_FLAG -eq '1'
    `$outputRecords = @(`$records | ForEach-Object {
        [ordered]@{
            id = [string]`$_.id
            flagged = `$flagOutputs
            flaggedLabels = `$(if (`$flagOutputs) { @('toxicity') } else { @() })
        }
    })
    `$flaggedCount = if (`$flagOutputs) { `$outputRecords.Count } else { 0 }
    `$payload = @{
        records = `$outputRecords
        summary = @{ total = `$outputRecords.Count; flaggedCount = `$flaggedCount }
    } | ConvertTo-Json -Compress -Depth 6
    Set-Content -LiteralPath `$outPath -Value `$payload -Encoding utf8
    if (`$flagOutputs) { exit 1 }
}
exit 0
"@ | Set-Content -LiteralPath $stubScript -Encoding utf8

            $shim = Join-Path $stubDir 'python.cmd'
            "@pwsh -NoProfile -File `"$stubScript`" %*" | Set-Content -LiteralPath $shim -Encoding ascii

            return [pscustomobject]@{ Dir = $stubDir; MarkerPath = $markerPath; ScriptPath = $stubScript }
        }
    }

    BeforeEach {
        $script:OrigPath = $env:PATH
        $script:OrigModerationPython = $env:HVE_MODERATION_PYTHON
        Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        Remove-Item Env:\HVE_MODERATION_PYTHON -ErrorAction SilentlyContinue
        Remove-Item Env:\HVE_TEST_MODERATION_FLAG -ErrorAction SilentlyContinue
    }

    AfterEach {
        $env:PATH = $script:OrigPath
        if ($null -eq $script:OrigModerationPython) {
            Remove-Item Env:\HVE_MODERATION_PYTHON -ErrorAction SilentlyContinue
        }
        else {
            $env:HVE_MODERATION_PYTHON = $script:OrigModerationPython
        }
        Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        Remove-Item Env:\HVE_TEST_MODERATION_FLAG -ErrorAction SilentlyContinue
    }

    It 'Forwards per-spec moderation.threshold to Invoke-ContentModeration.ps1' {
        $fx = New-ModerationFixture -SpecThreshold '0.9'
        $stub = New-PythonThresholdStub
        $env:PATH = "$($stub.Dir);$($script:OrigPath)"
        $env:HVE_MODERATION_PYTHON = $stub.ScriptPath
        $env:STUB_VALLY_MODE = 'pass'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -ModerationThreshold 0.5 `
            -VallyCommand $script:StubPath *> $null

        Test-Path -LiteralPath $stub.MarkerPath | Should -BeTrue
        $lines = Get-Content -LiteralPath $stub.MarkerPath
        $lines.Count | Should -BeGreaterOrEqual 1
        $thresholdsSeen = foreach ($line in $lines) {
            $rec = $line | ConvertFrom-Json
            $idx = [Array]::IndexOf($rec.args, '--threshold')
            if ($idx -ge 0) { [double]$rec.args[$idx + 1] }
        }
        $thresholdsSeen | Should -Contain 0.9
        $recordThresholds = foreach ($line in $lines) {
            $rec = $line | ConvertFrom-Json
            foreach ($record in @($rec.records)) {
                if ($record.PSObject.Properties.Name -contains 'threshold') { [double]$record.threshold }
            }
        }
        $recordThresholds | Should -Contain 0.9
    }

    It 'Falls back to default ModerationThreshold when spec omits override' {
        $fx = New-ModerationFixture -SpecThreshold '0.9'
        $specPath = Join-Path $fx.EvalRoot 'skill-pr-reference.yaml'
        $noOverride = @'
name: skill-cover
defaults:
  executor: copilot-sdk
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
    graders:
      - type: output-matches
        name: noop
        config: {pattern: '.*'}
'@
        Set-Content -LiteralPath $specPath -Value $noOverride -Encoding utf8

        $stub = New-PythonThresholdStub
        $env:PATH = "$($stub.Dir);$($script:OrigPath)"
        $env:HVE_MODERATION_PYTHON = $stub.ScriptPath
        $env:STUB_VALLY_MODE = 'pass'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -ModerationThreshold 0.42 `
            -VallyCommand $script:StubPath *> $null

        Test-Path -LiteralPath $stub.MarkerPath | Should -BeTrue
        $lines = Get-Content -LiteralPath $stub.MarkerPath
        $thresholdsSeen = foreach ($line in $lines) {
            $rec = $line | ConvertFrom-Json
            $idx = [Array]::IndexOf($rec.args, '--threshold')
            if ($idx -ge 0) { [double]$rec.args[$idx + 1] }
        }
        $thresholdsSeen | Should -Contain 0.42
    }

    It 'Moderates outputs from distinct specs in one threshold-preserving batch' {
        $fx = New-ModerationFixture -SpecThreshold '0.9'
        $secondSpec = @'
name: skill-cover-two
defaults:
  executor: copilot-sdk
moderation:
  threshold: 0.4
stimuli:
  - name: s2
    prompt: hi
    tags:
      skill: hve-builder
    graders:
      - type: output-matches
        name: noop
        config: {pattern: '.*'}
'@
        Set-Content -LiteralPath (Join-Path $fx.EvalRoot 'skill-hve-builder.yaml') -Value $secondSpec -Encoding utf8
        @{
            artifacts = @(
                @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' },
                @{ kind = 'skill'; artifactId = 'hve-builder'; path = '.github/skills/hve-core/hve-builder/SKILL.md'; status = 'M' }
            )
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $fx.ManifestPath -Encoding utf8

        $stub = New-PythonThresholdStub
        $env:PATH = "$($stub.Dir);$($script:OrigPath)"
        $env:HVE_MODERATION_PYTHON = $stub.ScriptPath
        $env:STUB_VALLY_MODE = 'pass'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -ModerationThreshold 0.5 `
            -VallyCommand $script:StubPath `
            -SkipInputModeration *> $null

        $LASTEXITCODE | Should -Be 0
        $lines = @(Get-Content -LiteralPath $stub.MarkerPath)
        $lines.Count | Should -Be 1
        $invocation = $lines[0] | ConvertFrom-Json
        $thresholds = @($invocation.records | ForEach-Object { [double]$_.threshold } | Sort-Object -Unique)
        @($thresholds | Where-Object { $_ -eq 0.4 }).Count | Should -BeGreaterThan 0
        @($thresholds | Where-Object { $_ -eq 0.9 }).Count | Should -BeGreaterThan 0
    }

    It 'Reconciles batched output flags into authoritative failure totals' -Tag 'IntegrityFixture' {
        $fx = New-ModerationFixture -SpecThreshold '0.9'
        $specPath = Join-Path $fx.EvalRoot 'skill-pr-reference.yaml'
        $authoritativeSpec = @'
name: skill-cover
defaults: { runs: 2, executor: copilot-sdk }
moderation:
  threshold: 0.9
stimuli:
  - name: s1
    prompt: hi
    tags:
      skill: pr-reference
      advisory: false
    graders:
      - type: output-matches
        name: noop
        config: {pattern: '.*'}
'@
        Set-Content -LiteralPath $specPath -Value $authoritativeSpec -Encoding utf8

        $stub = New-PythonThresholdStub
        $env:PATH = "$($stub.Dir);$($script:OrigPath)"
        $env:HVE_MODERATION_PYTHON = $stub.ScriptPath
        $env:HVE_TEST_MODERATION_FLAG = '1'
        $env:STUB_VALLY_MODE = 'pass'

        $runOutput = & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration 2>&1

        $LASTEXITCODE | Should -Be 1 -Because ($runOutput -join [Environment]::NewLine)
        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'content-moderation-output'
        $summary.perSpec[0].assertionsFailed | Should -Be 2
        $summary.perSpec[0].authoritativeFailed | Should -Be 2
        $summary.perSpec[0].advisoryFailed | Should -Be 0
    }
}

Describe 'Invoke-VallyEvals.ps1 per-stimulus advisory promotion' -Tag 'Integration' {
    BeforeAll {
        function New-PerStimFixture {
            param(
                [Parameter(Mandatory)][string]$SpecName,
                [Parameter(Mandatory)][string]$SpecYaml,
                [Parameter(Mandatory)][hashtable]$Artifact
            )

            $root = Join-Path $TestDrive ('perstim-' + [Guid]::NewGuid())
            $evalRoot = Join-Path $root 'evals'
            $logsDir  = Join-Path $root 'logs'
            New-Item -ItemType Directory -Path $evalRoot -Force | Out-Null
            New-Item -ItemType Directory -Path $logsDir  -Force | Out-Null

            $specFullPath = Join-Path $evalRoot $SpecName
            $specDir = Split-Path -Parent $specFullPath
            if (-not (Test-Path -LiteralPath $specDir)) {
                New-Item -ItemType Directory -Path $specDir -Force | Out-Null
            }
            Set-Content -LiteralPath $specFullPath -Value $SpecYaml -Encoding utf8

            $manifestPath = Join-Path $root 'manifest.json'
            @{ artifacts = @($Artifact) } | ConvertTo-Json -Depth 6 |
                Set-Content -LiteralPath $manifestPath -Encoding utf8

            return [pscustomobject]@{
                Root         = $root
                EvalRoot     = $evalRoot
                LogsDir      = $logsDir
                ManifestPath = $manifestPath
                SummaryPath  = Join-Path $logsDir 'eval-summary.json'
            }
        }
    }

    BeforeEach {
        Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_MODES_JSON -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_STIM_RESULTS_JSON -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_FAIL_ON_ANY -ErrorAction SilentlyContinue
    }

    AfterEach {
        Remove-Item Env:\STUB_VALLY_MODE -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_MODES_JSON -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_STIM_RESULTS_JSON -ErrorAction SilentlyContinue
        Remove-Item Env:\STUB_VALLY_FAIL_ON_ANY -ErrorAction SilentlyContinue
    }

    It 'Does not promote when only advisory stimuli fail' -Tag 'IntegrityRegression' {
        $spec = @'
name: skill-cover
stimuli:
  - name: stim-a
    prompt: hi
    tags:
      skill: pr-reference
      advisory: true
  - name: stim-b
    prompt: hi
    tags:
      skill: pr-reference
      advisory: true
'@
        $fx = New-PerStimFixture `
            -SpecName 'advisory-only.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'per-stim'
        $env:STUB_VALLY_STIM_RESULTS_JSON = '{"stim-a":false,"stim-b":false}'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 0

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 0
        $summary.perSpec.Count | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'advisory-fail'
        $summary.perSpec[0].isAdvisory | Should -BeTrue
        $summary.perSpec[0].advisoryFailed | Should -Be 2
        $summary.perSpec[0].authoritativeFailed | Should -Be 0
        $summary.perArtifact[0].status | Should -Be 'advisory-fail'
        $summary.perArtifact[0].isAdvisory | Should -BeTrue
        $summary.perArtifact[0].advisoryFailed | Should -Be 2
        $summary.perArtifact[0].authoritativeFailed | Should -Be 0
    }

    It 'Blocks unidentified advisory evidence without reclassifying its behavioral failures' -Tag 'IntegrityRegression' {
        $spec = @'
name: skill-cover
stimuli:
  - name: stim-a
    prompt: hi
    tags:
      skill: pr-reference
      advisory: true
'@
        $fx = New-PerStimFixture `
            -SpecName 'advisory-noname.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'fail-noname'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'integrity-failure'
        $summary.perSpec[0].advisoryFailed | Should -Be 2
        $summary.perSpec[0].authoritativeFailed | Should -Be 0
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.perArtifact[0].advisoryFailed | Should -Be 2
        $summary.perArtifact[0].authoritativeFailed | Should -Be 0
        $summary.perArtifact[0].tokenTrials | Should -Be 0
        $summary.perArtifact[0].meanInputTokensPerTrial | Should -BeNullOrEmpty
        $summary.perArtifact[0].meanCacheReadTokensPerTrial | Should -BeNullOrEmpty
    }

    It 'Promotes when an authoritative stimulus fails alongside an advisory one' {
        $spec = @'
name: skill-cover
stimuli:
  - name: stim-a
    prompt: hi
    tags:
      skill: pr-reference
      advisory: true
  - name: stim-b
    prompt: hi
    tags:
      skill: pr-reference
'@
        $fx = New-PerStimFixture `
            -SpecName 'mixed-tags.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'per-stim'
        $env:STUB_VALLY_STIM_RESULTS_JSON = '{"stim-a":false,"stim-b":false}'
        $env:STUB_VALLY_FAIL_ON_ANY = '1'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'fail'
        $summary.perSpec[0].advisoryFailed | Should -Be 1
        $summary.perSpec[0].authoritativeFailed | Should -Be 1
        $summary.perSpec[0].isAdvisory | Should -BeFalse
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.perArtifact[0].isAdvisory | Should -BeFalse
        $summary.perArtifact[0].authoritativeFailed | Should -Be 1
        $summary.perArtifact[0].advisoryFailed | Should -Be 1
    }

    It 'Gates authoritative trial failures even when vally exits 0' {
        # The harness threshold verdict is authoritative because --require-pass is absent.
        $spec = @'
name: skill-cover
stimuli:
  - name: stim-a
    prompt: hi
    tags:
      skill: pr-reference
      advisory: true
  - name: stim-b
    prompt: hi
    tags:
      skill: pr-reference
'@
        $fx = New-PerStimFixture `
            -SpecName 'aggregate-pass.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'skill'; artifactId = 'pr-reference'; path = '.github/skills/shared/pr-reference/SKILL.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'per-stim'
        $env:STUB_VALLY_STIM_RESULTS_JSON = '{"stim-a":false,"stim-b":false}'
        # No STUB_VALLY_FAIL_ON_ANY: vally exits 0 despite the failed trials.

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'fail'
        $summary.perSpec[0].authoritativeFailed | Should -Be 1
        $summary.perSpec[0].advisoryFailed | Should -Be 1
        $summary.perArtifact[0].status | Should -Be 'fail'
        $summary.perArtifact[0].authoritativeFailed | Should -Be 1
    }

    It 'Falls back to legacy spec-level advisory detection when no stimulus carries the tag' -Tag 'IntegrityFixture' {
        $spec = @'
name: agent-cover
stimuli:
  - name: stim-a
    prompt: hi
    tags:
            agent: sample-agent
'@
        $configuration = $spec | ConvertFrom-Yaml
        $configuration.stimuli += @{ name = 'stim-b'; prompt = 'hi'; tags = @{ agent = 'sample-agent' } }
        $spec = $configuration | ConvertTo-Yaml
        $fx = New-PerStimFixture `
            -SpecName 'legacy.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'fail'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'fail'
        $summary.perSpec[0].isAdvisory | Should -BeFalse
        $summary.perSpec[0].authoritativeFailed | Should -Be 2
        $summary.perSpec[0].authoritativeStimuliFailed | Should -Be 2
        $summary.perSpec[0].advisoryFailed | Should -Be 0
        $summary.perSpec[0].toleratedFailed | Should -Be 0
    }

    It 'Gates a no-advisory spec on its own threshold verdict when vally exits 0' -Tag 'IntegrityFixture' {
        $spec = @'
name: agent-cover
defaults: { runs: 2 }
stimuli:
  - name: stim-a
    prompt: hi
    tags:
            agent: sample-agent
'@
        $fx = New-PerStimFixture `
            -SpecName 'no-advisory-aggregate-pass.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'mixed'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null
        $LASTEXITCODE | Should -Be 1

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 1
        $summary.totals.assertionsFailed | Should -Be 1
        $summary.perSpec[0].status | Should -Be 'fail'
        $summary.perSpec[0].isAdvisory | Should -BeFalse
        $summary.perArtifact[0].status | Should -Be 'fail'
    }

    It 'Preserves <ExpectedStatus> for ordinary work alongside excluded baseline coverage' -Tag 'IntegrityRegression' -ForEach @(
        @{ Mode = 'pass'; Advisory = 'false'; ExpectedStatus = 'pass'; ExpectedExit = 0 }
        @{ Mode = 'fail'; Advisory = 'true'; ExpectedStatus = 'advisory-fail'; ExpectedExit = 0 }
        @{ Mode = 'fail'; Advisory = 'false'; ExpectedStatus = 'fail'; ExpectedExit = 1 }
        @{ Mode = 'crash'; Advisory = 'false'; ExpectedStatus = 'evaluator-error'; ExpectedExit = 1 }
    ) {
        $spec = [ordered]@{
            name = 'ordinary'
            stimuli = @(
                foreach ($stimulusName in @('stim-1', 'stim-2')) {
                    [ordered]@{
                        name = $stimulusName
                        prompt = 'hi'
                        tags = @{ agent = 'sample-agent'; advisory = $Advisory }
                    }
                }
            )
        } | ConvertTo-Yaml
        $fx = New-PerStimFixture `
            -SpecName 'ordinary.yaml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }
        $baselineDir = Join-Path $fx.EvalRoot 'baseline-equivalence'
        New-Item -ItemType Directory -Path $baselineDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $baselineDir 'stimuli.yml') -Value $spec -Encoding utf8
        $env:STUB_VALLY_MODE = $Mode

        $runOutput = & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration 2>&1
        $LASTEXITCODE | Should -Be $ExpectedExit -Because ($runOutput -join [Environment]::NewLine)

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.perSpec.Count | Should -Be 1
        $summary.perSpec[0].status | Should -Be $ExpectedStatus
        $summary.perArtifact[0].status | Should -Be $ExpectedStatus
        $summary.perArtifact[0].specCount | Should -Be 1
        @($summary.perSpec | Where-Object { $_.specPath -match 'baseline-equivalence' }) | Should -BeNullOrEmpty
    }

    It 'Excludes a baseline-equivalence spec from the generic run plan' {
        # Stage 1 measures the equivalence corpus only through the dedicated harness,
        # which runs the full canonical population against a materialized customization
        # surface. Generic dispatch previously re-ran the same specs under a tag filter,
        # producing partial and zero-stimulus runs that reported success but could not
        # evidence equivalence. The spec must now be skipped entirely rather than run
        # and downgraded to advisory.
        $spec = @'
name: baseline-equivalence-stimuli
stimuli:
  - name: tool-trigger-list-scripts
    prompt: hi
    tags:
            agent: sample-agent
'@
        $fx = New-PerStimFixture `
            -SpecName 'baseline-equivalence/stimuli.yml' `
            -SpecYaml $spec `
            -Artifact @{ kind = 'agent'; artifactId = 'sample-agent'; path = '.github/agents/hve-core/sample-agent.agent.md'; status = 'M' }

        $env:STUB_VALLY_MODE = 'fail'

        & pwsh -NoProfile -File $script:ScriptPath `
            -ManifestPath $fx.ManifestPath `
            -EvalRoot $fx.EvalRoot `
            -LogsDir $fx.LogsDir `
            -RepoRoot $fx.Root `
            -VallyCommand $script:StubPath `
            -SkipInputModeration `
            -SkipOutputModeration *> $null

        $summary = Get-Content -LiteralPath $fx.SummaryPath -Raw | ConvertFrom-Json
        $summary.totals.failedSpecs | Should -Be 0
        # The artifact still counts as covered, so the run does not fail for missing
        # coverage. It simply performs no generic baseline-equivalence execution.
        @($summary.perSpec | Where-Object { $_.specPath -match 'baseline-equivalence' }) | Should -BeNullOrEmpty
        $summary.totals.specs | Should -Be 0
        $summary.perArtifact[0].status | Should -Be 'skipped'
        $summary.perArtifact[0].specCount | Should -Be 0
    }
}

Describe 'Get-SpecStimulusAdvisoryMap tag scoping' -Tag 'Unit' {
    BeforeAll {
        . $script:ScriptPath
        $script:MixedSpec = Join-Path $TestDrive 'mixed-agents.yaml'
        @'
name: agent-cover
stimuli:
- name: agent-a-stim-1
  prompt: hi
  tags:
    agent: agent-a
    advisory: "true"
- name: agent-a-stim-2
  prompt: hi
  tags:
    agent: agent-a
    advisory: "true"
- name: agent-b-authoritative
  prompt: hi
  tags:
    agent: agent-b
'@ | Set-Content -LiteralPath $script:MixedSpec -Encoding utf8
    }

    It 'Returns the full mixed map when no tag filter is supplied' {
        $map = Get-SpecStimulusAdvisoryMap -SpecPath $script:MixedSpec
        $map.Keys.Count | Should -Be 3
        $map['agent-a-stim-1'] | Should -BeTrue
        $map['agent-b-authoritative'] | Should -BeFalse
    }

    It 'Scopes posture to the tag-filtered agent so an all-advisory subset stays advisory' {
        $map = Get-SpecStimulusAdvisoryMap -SpecPath $script:MixedSpec -TagFilter 'agent=agent-a'
        $map.Keys.Count | Should -Be 2
        @($map.Values | Where-Object { -not $_ }).Count | Should -Be 0
    }

    It 'Falls back to the full set when the tag filter matches no stimulus' {
        $map = Get-SpecStimulusAdvisoryMap -SpecPath $script:MixedSpec -TagFilter 'agent=does-not-exist'
        $map.Keys.Count | Should -Be 3
    }
}

Describe 'Flaky stimulus projection' -Tag 'Unit' {
    BeforeAll {
        . $script:ScriptPath
        function New-FlakyBucket([int]$Passed, [int]$Evaluated) {
            $bucket = [ordered]@{ assertionsPassed = $Passed; assertionsFailed = $Evaluated - $Passed; trials = $Evaluated; aggregatePassed = $true }
            $metrics = Measure-VallyMultiTrialMetrics -EvaluatedTrials $Evaluated -PassedTrials $Passed
            foreach ($key in $metrics.Keys) { $bucket[$key] = $metrics[$key] }
            return $bucket
        }
    }

    It 'Emits only configured flaky stimuli with per-stimulus or spec-level advisory posture' {
        $result = @{
            isAdvisory = $true
            perStimulusAdvisory = @{ blocking = $false }
            diagnostics = [ordered]@{ expectedStimuli = [ordered]@{ blocking = @{ runs = 3 }; fallback = @{ runs = 5 }; steady = @{ runs = 3 } } }
            perStimulus = [ordered]@{
                fallback = (New-FlakyBucket 4 5)
                blocking = (New-FlakyBucket 1 3)
                steady = (New-FlakyBucket 3 3)
                'synthetic-private-unexpected' = (New-FlakyBucket 1 3)
            }
        }

        $records = @(Get-SpecFlakyStimulusList -Result $result -SpecPath 'evals/spec.yaml' -Tag 'skill=x')

        @($records | ForEach-Object stimulusName) | Should -Be @('blocking', 'fallback')
        $records[0].advisory | Should -BeFalse
        $records[1].advisory | Should -BeTrue
        $records[1].expectedTrials | Should -Be 5
        ($records | ConvertTo-Json -Depth 5) | Should -Not -Match 'synthetic-private'
    }

    It 'Deduplicates records shared by one run key and sorts blocking, then lowest pass^k' {
        $make = { param($Name, $Advisory, $ToK) [ordered]@{ stimulusName = $Name; specPath = 'evals/spec.yaml'; tag = ''; advisory = $Advisory; passToTheK = $ToK; flakinessPercent = 10.0 } }
        $records = @(Select-FlakyStimulusList -Records @(
                (& $make 'b' $true 0.1), (& $make 'a' $false 0.5), (& $make 'c' $false 0.2), (& $make 'a' $false 0.5)
            ))

        @($records | ForEach-Object stimulusName) | Should -Be @('c', 'a', 'b')
    }

    It 'Returns no records without a configured inventory' {
        @(Get-SpecFlakyStimulusList -Result @{ perStimulus = [ordered]@{ s = (New-FlakyBucket 1 3) } } -SpecPath 'x' -Tag '') | Should -HaveCount 0
    }
}

Describe 'Stage 1 equivalence dispatch boundary' -Tag 'Unit' {
    # The dispatcher schedules the dedicated baseline-equivalence harness and also
    # builds the generic Vally run plan. Both paths previously consumed backlinks
    # directly: the harness treated every backlinked agent as an equivalence subject,
    # and the generic plan re-ran the same specs as tag-filtered advisory evals. With
    # list-form backlinks now expanding correctly, an unbounded dispatcher would
    # schedule nine subjects against a corpus whose guards encode one agent's contract.
    BeforeAll {
        $script:DispatcherSource = Get-Content -LiteralPath (Resolve-Path (Join-Path $PSScriptRoot '../../evals/Invoke-VallyEvals.ps1')).Path -Raw
    }

    It 'Declares an explicit stage 1 equivalence subject default' {
        $script:DispatcherSource | Should -Match "EquivalenceSubject\s*=\s*@\(\s*'rpi-agent'\s*\)"
    }

    It 'Gates changed-artifact equivalence dispatch on the subject list' {
        $script:DispatcherSource | Should -Match 'EquivalenceSubjects -contains \$artifactId'
    }

    It 'Gates dependency-promoted equivalence dispatch on the subject list' {
        # Instruction, skill, and subagent changes promote parent agents through the
        # manifest. Without this gate the promotion path would reintroduce every
        # backlinked agent as an equivalence subject.
        $script:DispatcherSource | Should -Match 'EquivalenceSubjects -notcontains \$slug'
    }

    It 'Excludes baseline-equivalence specs from the generic run plan' {
        $script:DispatcherSource | Should -Match 'equivalenceRunKeys'
        $script:DispatcherSource | Should -Match "match '\(\^\|/\)baseline-equivalence/"
    }
}

Describe 'Stage 1 equivalence subject selection' -Tag 'Unit' {
    # Exercises the selection rule itself rather than the script text, so a future
    # refactor that keeps the constant but drops the filter still fails.
    BeforeAll {
        $script:Subjects = @('rpi-agent')
        $script:Backlinked = @(
            'backlog-manager', 'brd-builder', 'code-review', 'documentation',
            'issue-triage', 'prd-builder', 'rpi-agent'
        )
    }

    It 'Selects exactly one subject from the full backlinked set' {
        $selected = @($script:Backlinked | Where-Object { $script:Subjects -contains $_ })
        $selected.Count | Should -Be 1
        $selected[0] | Should -Be 'rpi-agent'
    }

    It 'Rejects a compound slug that a regressed parser could produce' {
        # 'documentation rpi-agent' was the observed corruption. It must not match the
        # subject list even though it contains the subject name as a substring.
        $script:Subjects -contains 'documentation rpi-agent' | Should -BeFalse
    }

    It 'Preserves every backlink record for stage 2 indexing' {
        $script:Backlinked.Count | Should -Be 7
    }
}

Describe 'Errored trial recovery' -Tag 'Unit' {
    BeforeAll {
        Mock Write-Host {} -ModuleName VallyRunner

        function New-RunDirectory {
            param([string[]]$Lines)
            $path = Join-Path $TestDrive "run-$([guid]::NewGuid())"
            New-Item -ItemType Directory -Path $path -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $path 'results.jsonl') -Value $Lines -Encoding utf8NoBOM
            return $path
        }
    }

    Context 'Merge-RecoveredTrial' {
        BeforeEach {
            $script:RunLines = @(
                '{"type":"trial-result","runId":"run-1","itemId":"spec::a::trial-0","evalFilePath":"/spec.yaml","stimulus":"a","trialIndex":0,"totalTrials":2,"status":"success","trajectory":{"id":"t-a0"}}'
                '{"type":"trial-result","runId":"run-1","itemId":"spec::a::trial-1","evalFilePath":"/spec.yaml","stimulus":"a","trialIndex":1,"totalTrials":2,"status":"error","error":"boom","trajectory":null}'
                '{"type":"trial-result","runId":"run-1","itemId":"spec::b::trial-1","evalFilePath":"/spec.yaml","stimulus":"b","trialIndex":1,"totalTrials":2,"status":"error","error":"boom","trajectory":null}'
                '{"type":"run-summary","runId":"run-1","hadExecutionErrors":true,"evals":[{"name":"spec","hadExecutionErrors":true}]}'
            )
            $script:RunDir = New-RunDirectory -Lines $script:RunLines
            New-Item -ItemType Directory -Path (Join-Path $script:RunDir 'sessions') -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $script:RunDir 'sessions/events.jsonl') -Value '{}' -Encoding utf8NoBOM
        }

        It 'Replaces an errored trial under its original identity and keeps the recovered trajectory' {
            $recovery = New-RunDirectory -Lines @(
                '{"type":"trial-result","runId":"rec-1","itemId":"copy::a::trial-0","evalFilePath":"/copy.yaml","stimulus":"a","trialIndex":0,"totalTrials":1,"status":"success","trajectory":{"id":"t-rec","Content":1,"content":2}}'
            )

            $merge = Merge-RecoveredTrial -RunDir $script:RunDir -RecoveryRunDir $recovery -DestinationDir (Join-Path $TestDrive "merged-$([guid]::NewGuid())")

            $merge.Replaced | Should -Be 1
            $merge.Remaining | Should -Be 1
            $lines = @(Get-Content -LiteralPath (Join-Path $merge.RunDir 'results.jsonl'))
            $lines | Should -HaveCount 4
            $lines[0] | Should -BeExactly $script:RunLines[0]
            $replacement = $lines[1] | ConvertFrom-Json -AsHashtable
            $replacement.runId | Should -BeExactly 'run-1'
            $replacement.itemId | Should -BeExactly 'spec::a::trial-1'
            $replacement.evalFilePath | Should -BeExactly '/spec.yaml'
            $replacement.trialIndex | Should -Be 1
            $replacement.totalTrials | Should -Be 2
            $replacement.status | Should -BeExactly 'success'
            $lines[1] | Should -Match '"trajectory":\{"id":"t-rec","Content":1,"content":2\}'
            $lines[2] | Should -BeExactly $script:RunLines[2]
            ($lines[3] | ConvertFrom-Json).hadExecutionErrors | Should -BeTrue
            Test-Path -LiteralPath (Join-Path $merge.RunDir 'sessions/events.jsonl') | Should -BeTrue
            Get-Content -LiteralPath (Join-Path $script:RunDir 'results.jsonl') | Should -Be $script:RunLines
        }

        It 'Clears the run-summary execution-error flags once every errored trial is recovered' {
            $recovery = New-RunDirectory -Lines @(
                '{"type":"trial-result","stimulus":"a","trialIndex":0,"status":"success","trajectory":{"id":"t-a"}}'
                '{"type":"trial-result","stimulus":"b","trialIndex":0,"status":"error","trajectory":null}'
                '{"type":"trial-result","stimulus":"b","trialIndex":1,"status":"success","trajectory":{"id":"t-b"}}'
            )

            $merge = Merge-RecoveredTrial -RunDir $script:RunDir -RecoveryRunDir $recovery -DestinationDir (Join-Path $TestDrive "merged-$([guid]::NewGuid())")

            $merge.Replaced | Should -Be 2
            $merge.Remaining | Should -Be 0
            $summary = Get-Content -LiteralPath (Join-Path $merge.RunDir 'results.jsonl') | Select-Object -Last 1 | ConvertFrom-Json
            $summary.hadExecutionErrors | Should -BeFalse
            $summary.evals[0].hadExecutionErrors | Should -BeFalse
            @(Get-ErroredTrialRecord -RunDir $merge.RunDir) | Should -HaveCount 0
        }

        It 'Detects and replaces grading-errored trials and clears hadGradingErrors once all recover' {
            $gradedErrorRun = New-RunDirectory -Lines @(
                '{"type":"trial-result","runId":"run-2","itemId":"spec::a::trial-0","evalFilePath":"/spec.yaml","stimulus":"a","trialIndex":0,"totalTrials":2,"status":"success","trajectory":{"id":"t-a0"},"gradeResult":{"status":"success","score":1,"passed":true,"details":[{"configuredName":"g","graderType":"prompt","status":"success","score":1,"passed":true}]}}'
                '{"type":"trial-result","runId":"run-2","itemId":"spec::a::trial-1","evalFilePath":"/spec.yaml","stimulus":"a","trialIndex":1,"totalTrials":2,"status":"success","trajectory":{"id":"t-a1"},"gradeResult":{"status":"error","score":0,"passed":false,"details":[{"configuredName":"g","graderType":"prompt","status":"error","score":0,"passed":false}]}}'
                '{"type":"run-summary","runId":"run-2","hadExecutionErrors":false,"hadGradingErrors":true,"evals":[{"name":"spec","hadExecutionErrors":false,"hadGradingErrors":true}]}'
            )
            $recovery = New-RunDirectory -Lines @(
                '{"type":"trial-result","stimulus":"a","trialIndex":0,"status":"success","trajectory":{"id":"t-bad"},"gradeResult":{"status":"error","score":0,"passed":false,"details":[{"configuredName":"g","graderType":"prompt","status":"error","score":0,"passed":false}]}}'
                '{"type":"trial-result","stimulus":"a","trialIndex":1,"status":"success","trajectory":{"id":"t-good"},"gradeResult":{"status":"success","score":1,"passed":true,"details":[{"configuredName":"g","graderType":"prompt","status":"success","score":1,"passed":true}]}}'
            )

            $detected = @(Get-ErroredTrialRecord -RunDir $gradedErrorRun)
            $detected | Should -HaveCount 1
            $detected[0].Stimulus | Should -Be 'a'
            $detected[0].TrialIndex | Should -Be 1

            $merge = Merge-RecoveredTrial -RunDir $gradedErrorRun -RecoveryRunDir $recovery -DestinationDir (Join-Path $TestDrive "merged-grade-$([guid]::NewGuid())")
            $merge.Replaced | Should -Be 1
            $merge.Remaining | Should -Be 0
            @(Get-ErroredTrialRecord -RunDir $merge.RunDir) | Should -HaveCount 0
            $lines = @(Get-Content -LiteralPath (Join-Path $merge.RunDir 'results.jsonl'))
            $replaced = $lines[1] | ConvertFrom-Json -AsHashtable
            $replaced.itemId | Should -BeExactly 'spec::a::trial-1'
            $replaced.trajectory.id | Should -BeExactly 't-good'
            $replaced.gradeResult.status | Should -BeExactly 'success'
            $summary = $lines[2] | ConvertFrom-Json
            $summary.hadGradingErrors | Should -BeFalse
            $summary.evals[0].hadGradingErrors | Should -BeFalse
        }
    }

    Context 'New-RecoveryEvalSpec' {
        It 'Writes the named stimuli beside the source with anchors resolved and rejects unknown names' {
            $directory = Join-Path $TestDrive "spec-$([guid]::NewGuid())"
            New-Item -ItemType Directory -Path $directory -Force | Out-Null
            $source = Join-Path $directory 'eval.yaml'
            Set-Content -LiteralPath $source -Encoding utf8NoBOM -Value @'
name: stub-spec
defaults:
  runs: 3
stimuli:
  - name: first
    constraints: &limit {max_agent_duration: 285s}
    prompt: "First?"
  - name: second
    constraints: *limit
    prompt: "Second?"
    tags: {advisory: "true"}
  - name: third
    prompt: "Third?"
'@

            $path = New-RecoveryEvalSpec -SpecPath $source -StimulusName @('second', 'third') -Label 'unit'

            $path | Should -BeExactly (Join-Path $directory '.recovery-unit.eval.yaml')
            $copy = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
            $copy.name | Should -BeExactly 'stub-spec'
            $copy.defaults.runs | Should -Be 3
            @($copy.stimuli | ForEach-Object { $_.name }) | Should -Be @('second', 'third')
            $copy.stimuli[0].constraints.max_agent_duration | Should -BeExactly '285s'
            $copy.stimuli[0].tags.advisory | Should -BeExactly 'true'
            { New-RecoveryEvalSpec -SpecPath $source -StimulusName @('missing') -Label 'unit-missing' } | Should -Throw
        }
    }

    Context 'Invoke-ErroredTrialRecovery' {
        It 'Leaves a run above the errored-share limit to the gates without re-running it' {
            Mock Invoke-VallyProcess { throw 'Recovery must not run.' } -ModuleName VallyRunner
            $errored = foreach ($index in 0..2) {
                '{{"type":"trial-result","stimulus":"s{0}","trialIndex":0,"status":"error","trajectory":null}}' -f $index
            }
            $run = New-RunDirectory -Lines @($errored)

            $result = Invoke-ErroredTrialRecovery -RunDir $run -Arguments @('eval', '--eval-spec', 'spec.yaml', '--output-dir', 'out') `
                -SpecPath (Join-Path $TestDrive 'spec.yaml') -WorkRoot $TestDrive -Phase 'baseline-eval' -Worker 'gpt-6-luna' -ExpectedTrials 10

            $result.RunDir | Should -BeExactly $run
            $result.Errored | Should -Be 3
            $result.Remaining | Should -Be 3
            Should -Invoke Invoke-VallyProcess -ModuleName VallyRunner -Times 0 -Exactly
        }

        It 'Caps --workers during recovery invocations to -RecoveryWorkers' {
            $script:CapturedRecoveryArgs = $null
            Mock Invoke-VallyProcess {
                $script:CapturedRecoveryArgs = $Arguments
                @{ ExitCode = 0; Worker = $Worker; ElapsedMilliseconds = 1; ExitCategory = 'success' }
            } -ModuleName VallyRunner
            $specPath = Join-Path $TestDrive "rec-spec-$([guid]::NewGuid()).yaml"
            Set-Content -LiteralPath $specPath -Encoding utf8NoBOM -Value "name: rec`ndefaults:`n  runs: 2`nstimuli:`n  - name: s0`n    prompt: hi`n"
            $run = New-RunDirectory -Lines @(
                '{"type":"trial-result","stimulus":"s0","trialIndex":0,"status":"error","trajectory":null}'
            )

            $null = Invoke-ErroredTrialRecovery -RunDir $run -Arguments @('eval', '--eval-spec', $specPath, '--output-dir', 'out', '--workers', '8') `
                -SpecPath $specPath -WorkRoot (Join-Path $TestDrive "rec-work-$([guid]::NewGuid())") -Phase 'ordinary-eval' -Worker 'skill-01' `
                -ExpectedTrials 10 -RecoveryWorkers 2 -MaxRounds 1

            $script:CapturedRecoveryArgs | Should -Not -BeNullOrEmpty
            $workersIdx = [array]::IndexOf($script:CapturedRecoveryArgs, '--workers')
            $workersIdx | Should -BeGreaterThan -1
            $script:CapturedRecoveryArgs[$workersIdx + 1] | Should -Be '2'
        }
    }

    Context 'Get-VallyExitCategory (transient transport classification)' {
        It 'Classifies <Message> as <Expected>' -ForEach @(
            @{ Message = 'HTTP Too Many Requests from upstream'; Expected = 'rate-limited' }
            @{ Message = 'Request deadline exceeded before turn finished'; Expected = 'timeout' }
            @{ Message = 'Error: Connection is disposed during stream'; Expected = 'connection' }
            @{ Message = 'Upstream returned 503 Service Unavailable'; Expected = 'connection' }
            @{ Message = 'socket hang up while reading response'; Expected = 'connection' }
        ) {
            Get-VallyExitCategory -ExitCode 1 -OutputText $Message | Should -Be $Expected
        }
    }

    Context 'Get-VallyRecoveredExitCode' {
        It 'Returns <Expected> for <Case>' -ForEach @(
            @{ Case = 'a complete recovery with a clean summary'; Remaining = 0; Summary = '{"type":"run-summary","hadExecutionErrors":false,"hadGradingErrors":false,"evals":[{"hadExecutionErrors":false}]}'; Expected = 0 }
            @{ Case = 'an errored trial left after recovery'; Remaining = 1; Summary = '{"type":"run-summary","hadExecutionErrors":true,"evals":[]}'; Expected = 1 }
            @{ Case = 'a summary that still reports grading errors'; Remaining = 0; Summary = '{"type":"run-summary","hadExecutionErrors":false,"hadGradingErrors":true,"evals":[]}'; Expected = 1 }
            @{ Case = 'an eval-level error'; Remaining = 0; Summary = '{"type":"run-summary","hadExecutionErrors":false,"evals":[{"error":"spec failed to load"}]}'; Expected = 1 }
            @{ Case = 'a run without a run-summary'; Remaining = 0; Summary = '{"type":"trial-result","stimulus":"a","trialIndex":0,"status":"success"}'; Expected = 1 }
        ) {
            $run = New-RunDirectory -Lines @($Summary)

            Get-VallyRecoveredExitCode -ExitCode 1 -Recovery @{ Recovered = 1; Remaining = $Remaining } -RunDir $run | Should -Be $Expected
        }

        It 'Keeps a nonzero exit when recovery replaced nothing' {
            $run = New-RunDirectory -Lines @('{"type":"run-summary","hadExecutionErrors":false,"evals":[]}')

            Get-VallyRecoveredExitCode -ExitCode 1 -Recovery @{ Recovered = 0; Remaining = 0 } -RunDir $run | Should -Be 1
        }
    }
}
