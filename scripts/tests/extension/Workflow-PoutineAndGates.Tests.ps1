#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:RepositoryRoot = Get-PackagingRepositoryRoot
}

Describe 'Poutine baseline triage and weekly coverage' -Tag 'Unit', 'Poutine' {
    BeforeAll {
        $script:PoutineConfig = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.poutine.yml') -Raw -Encoding utf8 |
            ConvertFrom-Yaml
    }

    It 'Acknowledges only the exact release-please package for its creator finding' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'github_action_from_unverified_creator_used' -and
                @($_['purl']) -contains 'pkg:githubactions/googleapis/release-please-action'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('purl', 'rule')
        @($exceptions[0]['rule']) | Should -Be @('github_action_from_unverified_creator_used')
        @($exceptions[0]['purl']) | Should -Be @('pkg:githubactions/googleapis/release-please-action')
    }

    It 'Keeps package-only creator acknowledgements exact' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'github_action_from_unverified_creator_used' -and
                -not $_.Contains('path')
            })
        foreach ($exception in $exceptions) {
            @($exception.Keys | Sort-Object) | Should -Be @('purl', 'rule')
            @($exception['rule']) | Should -Be @('github_action_from_unverified_creator_used')
            @($exception['purl']) | Should -HaveCount 1
            @('pkg:githubactions/googleapis/release-please-action', 'pkg:githubactions/astral-sh/setup-uv') |
                Should -Contain $exception['purl'][0]
        }
    }

    It 'Has no creator acknowledgement for the removed EndBug label sync action' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'github_action_from_unverified_creator_used' -and
                @($_['purl']) -like 'pkg:githubactions/endbug/label-sync*'
            })
        $exceptions | Should -BeNullOrEmpty

        $labelSync = Get-WorkflowText -Name 'label-sync.yml'
        $labelSync | Should -Not -Match 'EndBug/label-sync@'
        $labelSync | Should -Match 'run: \./scripts/ci/Sync-RepositoryLabels\.ps1'
        $labelSync | Should -Not -Match 'poutine:ignore'
    }

    It 'Scopes the backlog grooming checkout acknowledgement to activation only' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'untrusted_checkout_exec' -and
                @($_['path']) -contains '.github/workflows/backlog-groom.lock.yml'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('job', 'path', 'rule')
        @($exceptions[0]['rule']) | Should -Be @('untrusted_checkout_exec')
        @($exceptions[0]['path']) | Should -Be @('.github/workflows/backlog-groom.lock.yml')
        @($exceptions[0]['job']) | Should -Be @('activation')
    }

    It 'Scopes the PR review checkout acknowledgement to activation only' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'untrusted_checkout_exec' -and
                @($_['path']) -contains '.github/workflows/pr-review.lock.yml'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('job', 'path', 'rule')
        @($exceptions[0]['rule']) | Should -Be @('untrusted_checkout_exec')
        @($exceptions[0]['path']) | Should -Be @('.github/workflows/pr-review.lock.yml')
        @($exceptions[0]['job']) | Should -Be @('activation')
    }

    It 'Keeps the PR review activation checkout off the pull request head' {
        $activation = (Get-WorkflowDocument -Name 'pr-review.lock.yml')['jobs']['activation']
        $checkouts = @($activation['steps'] | Where-Object { [string]$_['uses'] -like 'actions/checkout@*' })
        $checkouts | Should -HaveCount 1
        $ref = [string]$checkouts[0]['with']['ref']
        $ref | Should -Match 'github\.event\.pull_request\.base\.sha \|\| github\.sha'
        $ref | Should -Not -Match 'head'
        foreach ($step in @($activation['steps'] | Where-Object { $_.Contains('run') })) {
            [string]$step['run'] | Should -Not -Match '(^|\s)(\./|npm |npx |node |pwsh |python)|GITHUB_WORKSPACE'
        }
    }

    It 'Has no repository-wide Poutine rule suppression' {
        @($script:PoutineConfig['skip'] | Where-Object {
                $_.Contains('rule') -and
                -not $_.Contains('path') -and
                -not $_.Contains('purl') -and
                -not $_.Contains('job')
            }) | Should -BeNullOrEmpty
    }

    It 'Scopes the marketplace checkout acknowledgment to preparation only' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['path']) -contains '.github/workflows/extension-marketplace-publish.yml'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('job', 'path', 'rule')
        @($exceptions[0]['rule']) | Should -Be @('untrusted_checkout_exec')
        @($exceptions[0]['path']) | Should -Be @('.github/workflows/extension-marketplace-publish.yml')
        @($exceptions[0]['job']) | Should -Be @('prepare-publisher')
    }

    It 'Binds acknowledged publisher preparation to read-only immutable main content' {
        $document = Get-WorkflowDocument -Name 'extension-marketplace-publish.yml'
        $job = $document['jobs']['prepare-publisher']
        @($job['permissions'].Keys) | Should -Be @('contents')
        $job['permissions']['contents'] | Should -BeExactly 'read'
        $job.Contains('environment') | Should -BeFalse
        $checkout = Get-NamedJobStep -Document $document -JobName 'prepare-publisher' -StepName 'Checkout protected publisher commit'
        $checkout['with']['ref'] | Should -BeExactly '${{ needs.validate-inputs.outputs.publisher-digest }}'
        $checkout['with']['persist-credentials'] | Should -BeFalse
        $verify = Get-NamedJobStep -Document $document -JobName 'prepare-publisher' -StepName 'Confirm protected publisher checkout'
        $verify['env']['PUBLISHER_DIGEST'] | Should -BeExactly '${{ needs.validate-inputs.outputs.publisher-digest }}'
        $verify['run'] | Should -Match 'git rev-parse HEAD'
        $verify['run'] | Should -Match 'PUBLISHER_DIGEST.*!=.*CHECKOUT_DIGEST'
        $steps = [string[]]@($job['steps'] | ForEach-Object { $_['name'] })
        $install = @($job['steps'] | Where-Object { $_['run'] -match 'npm ci' })
        $install | Should -HaveCount 1
        $steps.IndexOf('Confirm protected publisher checkout') | Should -BeLessThan $steps.IndexOf($install[0]['name'])
        $validation = Get-NamedJobStep -Document $document -JobName 'validate-inputs' -StepName 'Validate publication inputs'
        $validation['run'] | Should -Match 'git/ref/heads/main'
        $validation['run'] | Should -Match 'MAIN_TYPE.*!=.*commit'
        (Get-JobStepText -Document $document -JobName 'prepare-publisher') -join "`n" |
            Should -Not -Match 'secrets\.|azure/login@'
    }

    It 'Acknowledges only the empty-default PR-review permissions finding' {
        $exceptions = @($script:PoutineConfig['skip'] | Where-Object {
                @($_['rule']) -contains 'default_permissions_on_risky_events'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('path', 'rule')
        @($exceptions[0]['rule']) | Should -Be @('default_permissions_on_risky_events')
        @($exceptions[0]['path']) | Should -Be @('.github/workflows/pr-review.lock.yml')
        $document = Get-WorkflowDocument -Name 'pr-review.lock.yml'
        $document.Contains('permissions') | Should -BeTrue
        $document['permissions'] | Should -BeOfType [System.Collections.IDictionary]
        $document['permissions'].Count | Should -Be 0
    }

    It 'Reuses the advisory scanner weekly with minimum permissions and uploads' {
        $document = Get-WorkflowDocument -Name 'weekly-security-maintenance.yml'
        $document['on']['schedule'][0]['cron'] | Should -BeExactly '0 2 * * 0'
        $document['on'].Contains('workflow_dispatch') | Should -BeTrue
        $job = $document['jobs']['dangerous-workflow-scan']
        $job['uses'] | Should -BeExactly '$/.github/workflows/dangerous-workflow-scan.yml'
        @($job['permissions'].Keys | Sort-Object) | Should -Be @('contents', 'security-events')
        $job['permissions']['contents'] | Should -BeExactly 'read'
        $job['permissions']['security-events'] | Should -BeExactly 'write'
        foreach ($inputName in @('soft-fail', 'poutine-soft-fail', 'upload-sarif', 'upload-artifact')) {
            $job['with'][$inputName] | Should -BeTrue
        }
        $job.Contains('secrets') | Should -BeFalse
        @($document['jobs']['summary']['needs']) | Should -Contain 'dangerous-workflow-scan'

        $pinningDocument = Get-WorkflowDocument -Name 'dependency-pinning-scan.yml'
        $pinningDocument['on']['workflow_call']['outputs']['gate-error']['value'] |
            Should -BeExactly '${{ jobs.scan.outputs.gate-error }}'
        $pinningDocument['jobs']['scan']['outputs']['gate-error'] |
            Should -BeExactly '${{ steps.gate.outputs.gate-error }}'
        $summaryStep = Get-NamedJobStep -Document $document -JobName 'summary' -StepName 'Generate summary'
        $summaryStep['env']['GATE_ERROR'] | Should -BeExactly '${{ needs.validate-pinning.outputs.gate-error }}'
        $conclusionStep = Get-NamedJobStep -Document $document -JobName 'summary' -StepName 'Set workflow conclusion'
        $conclusionStep['env']['GATE_ERROR'] | Should -BeExactly '${{ needs.validate-pinning.outputs.gate-error }}'
    }

    It 'Reports dependency gate failures without success-shaped counts' {
        $document = Get-WorkflowDocument -Name 'weekly-security-maintenance.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'summary' -StepName 'Generate summary'
        $environment = @{
            THRESHOLD_DAYS      = '30'
            PINNING_SCORE       = '100'
            UNPINNED_COUNT      = '7'
            FAILING_COUNT       = ''
            EXCEPTED_COUNT      = ''
            EXCEPTION_ERROR_COUNT = ''
            GATE_ERROR              = 'true'
            STALE_COUNT             = '0'
            CODEQL_RESULT           = 'success'
            WORKFLOW_SCAN_RESULT    = 'success'
            ACTION_VERSION_RESULT   = 'success'
            ACTION_VERSION_COMPLIANT = 'true'
            GITLEAKS_RESULT         = 'success'
            GITLEAKS_LEAKS_FOUND    = 'false'
            EVENT_NAME              = 'schedule'
            SERVER_URL          = 'https://github.com'
            REPO                = 'example/repository'
            RUN_ID              = '1'
            GITHUB_STEP_SUMMARY = (Join-Path $TestDrive 'gate-error.md')
        }
        $savedEnvironment = @{}
        try {
            foreach ($key in $environment.Keys) {
                $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key)
                [Environment]::SetEnvironmentVariable($key, $environment[$key])
            }

            & ([scriptblock]::Create($step['run']))

            $summary = Get-Content -LiteralPath $environment['GITHUB_STEP_SUMMARY'] -Raw
            $summary | Should -Match 'Dependency Pinning Gate \| .+ Failed'
            $summary | Should -Match 'Gate did not produce a trusted count'
            $summary | Should -Match 'Dependency Gate Failure'
            $summary | Should -Not -Match '0 excused|Dependency Checks Clear'
        }
        finally {
            foreach ($key in $savedEnvironment.Keys) {
                [Environment]::SetEnvironmentVariable($key, $savedEnvironment[$key])
            }
        }
    }

    It 'Reports CodeQL <CodeqlResult> and advisory scan <ScanResult> with targeted next steps' -ForEach @(
        foreach ($codeqlResult in @('success', 'failure', 'cancelled', 'skipped')) {
            foreach ($scanResult in @('success', 'failure', 'cancelled', 'skipped')) {
                @{ CodeqlResult = $codeqlResult; ScanResult = $scanResult }
            }
        }
    ) {
        $document = Get-WorkflowDocument -Name 'weekly-security-maintenance.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'summary' -StepName 'Generate summary'
        $step['env']['CODEQL_RESULT'] | Should -BeExactly '${{ needs.codeql-analysis.result }}'
        $step['env']['WORKFLOW_SCAN_RESULT'] | Should -BeExactly '${{ needs.dangerous-workflow-scan.result }}'
        $step['run'] | Should -Match 'workflowScanResult -ne ''success''.*hasIssues = \$true'
        $step['run'] | Should -Match 'Advisory job success does not establish zero findings'
        $step['run'] | Should -Not -Match 'All Clear!|security posture is excellent'
        $environment = @{
            THRESHOLD_DAYS = '30'
            PINNING_SCORE = '100'
            UNPINNED_COUNT = '0'
            GATE_ERROR = ''
            STALE_COUNT = '0'
            CODEQL_RESULT = $CodeqlResult
            WORKFLOW_SCAN_RESULT = $ScanResult
            ACTION_VERSION_RESULT = 'success'
            ACTION_VERSION_COMPLIANT = 'true'
            GITLEAKS_RESULT = 'success'
            GITLEAKS_LEAKS_FOUND = 'false'
            EVENT_NAME = 'schedule'
            SERVER_URL = 'https://github.com'
            REPO = 'example/repository'
            RUN_ID = '1'
            GITHUB_STEP_SUMMARY = (Join-Path $TestDrive "$CodeqlResult-$ScanResult.md")
        }
        $savedEnvironment = @{}
        try {
            foreach ($key in $environment.Keys) {
                $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key)
                [Environment]::SetEnvironmentVariable($key, $environment[$key])
            }
            & ([scriptblock]::Create($step['run']))
            $summary = Get-Content -LiteralPath $environment['GITHUB_STEP_SUMMARY'] -Raw
            $summary | Should -Match ([regex]::Escape("$ScanResult (advisory; review logs and SARIF)"))
            $summary | Should -Match 'Advisory job success does not establish zero findings'
            if ($CodeqlResult -eq 'success' -and $ScanResult -eq 'success') {
                $summary | Should -Match 'Dependency Checks Clear'
                $summary | Should -Not -Match 'Next Steps'
            }
            else {
                $summary | Should -Not -Match 'Dependency Checks Clear|analysis jobs completed'
                $summary | Should -Match 'Next Steps'
            }
            if ($CodeqlResult -eq 'success') {
                $summary | Should -Not -Match 'CodeQL analysis result was'
            }
            else {
                $summary | Should -Match ([regex]::Escape("CodeQL analysis result was $CodeqlResult; review the codeql-analysis job logs"))
            }
            if ($ScanResult -eq 'success') {
                $summary | Should -Not -Match 'Dangerous workflow scan result was'
            }
            else {
                $summary | Should -Match ([regex]::Escape("Dangerous workflow scan result was $ScanResult; review the dangerous-workflow-scan job's scanner step logs and confirm the poutine-results artifact exists"))
            }
        }
        finally {
            foreach ($key in $savedEnvironment.Keys) {
                [Environment]::SetEnvironmentVariable($key, $savedEnvironment[$key])
            }
        }
    }

    It 'Reuses gitleaks and action-version-consistency weekly with minimum permissions and hardened SARIF uploads' {
        $document = Get-WorkflowDocument -Name 'weekly-security-maintenance.yml'

        $gitleaksJob = $document['jobs']['gitleaks-scan']
        $gitleaksJob['uses'] | Should -BeExactly '$/.github/workflows/gitleaks-scan.yml'
        @($gitleaksJob['permissions'].Keys | Sort-Object) | Should -Be @('contents', 'security-events')
        $gitleaksJob['permissions']['contents'] | Should -BeExactly 'read'
        $gitleaksJob['permissions']['security-events'] | Should -BeExactly 'write'
        $gitleaksJob['with']['change-mode'] | Should -BeExactly 'full'
        foreach ($inputName in @('soft-fail', 'upload-sarif', 'upload-artifact')) {
            $gitleaksJob['with'][$inputName] | Should -BeTrue
        }
        $gitleaksJob.Contains('secrets') | Should -BeFalse
        @($document['jobs']['summary']['needs']) | Should -Contain 'gitleaks-scan'

        $avcJob = $document['jobs']['action-version-consistency-scan']
        $avcJob['uses'] | Should -BeExactly '$/.github/workflows/action-version-consistency-scan.yml'
        @($avcJob['permissions'].Keys | Sort-Object) | Should -Be @('contents', 'security-events')
        $avcJob['permissions']['contents'] | Should -BeExactly 'read'
        $avcJob['permissions']['security-events'] | Should -BeExactly 'write'
        foreach ($inputName in @('soft-fail', 'upload-sarif', 'upload-artifact')) {
            $avcJob['with'][$inputName] | Should -BeTrue
        }
        $avcJob.Contains('secrets') | Should -BeFalse
        @($document['jobs']['summary']['needs']) | Should -Contain 'action-version-consistency-scan'

        $gitleaksDoc = Get-WorkflowDocument -Name 'gitleaks-scan.yml'
        $gitleaksDoc['on']['workflow_call']['outputs']['leaks-found']['value'] |
            Should -BeExactly '${{ jobs.scan.outputs.leaks-found }}'
        $gitleaksDoc['jobs']['scan']['outputs']['leaks-found'] |
            Should -BeExactly '${{ steps.gitleaks.outputs.leaks-found }}'
        $downloadStep = Get-NamedJobStep -Document $gitleaksDoc -JobName 'scan' -StepName 'Download and verify gitleaks'
        [string]$downloadStep['run'] | Should -Match 'RUNNER_TEMP'
        [string]$downloadStep['run'] | Should -Match 'rm -f "\$\{GITLEAKS_TARBALL\}"'

        $avcDoc = Get-WorkflowDocument -Name 'action-version-consistency-scan.yml'
        $avcUpload = Get-NamedJobStep -Document $avcDoc -JobName 'scan' -StepName 'Upload SARIF to Security tab'
        [string]$avcUpload['if'] | Should -Match ([regex]::Escape("hashFiles('logs/action-version-consistency-results.sarif') != ''"))
        [string]$avcUpload['if'] | Should -Match ([regex]::Escape("(github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository)"))
        $avcUpload.Contains('continue-on-error') | Should -BeFalse
    }

    It 'Escalates weekly summary issues for Gitleaks and Action Version Consistency findings or failures: <Name>' -ForEach @(
        @{ Name = 'Gitleaks leaks detected'; GitleaksResult = 'success'; LeaksFound = 'true'; AvcResult = 'success'; AvcCompliant = 'true'; ExpectedPattern = 'Secrets detected.*Gitleaks secret scan result was success \(leaks found: true\)' }
        @{ Name = 'Gitleaks job failed'; GitleaksResult = 'failure'; LeaksFound = ''; AvcResult = 'success'; AvcCompliant = 'true'; ExpectedPattern = 'Gitleaks secret scan result was failure' }
        @{ Name = 'Action Version Consistency non-compliant'; GitleaksResult = 'success'; LeaksFound = 'false'; AvcResult = 'success'; AvcCompliant = 'false'; ExpectedPattern = '2 mismatch\(es\), 1 missing comment\(s\).*Action version consistency result was success \(compliant: false\)' }
        @{ Name = 'Action Version Consistency job failed'; GitleaksResult = 'success'; LeaksFound = 'false'; AvcResult = 'failure'; AvcCompliant = ''; ExpectedPattern = 'Action version consistency result was failure' }
    ) {
        $document = Get-WorkflowDocument -Name 'weekly-security-maintenance.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'summary' -StepName 'Generate summary'
        $environment = @{
            THRESHOLD_DAYS                  = '30'
            PINNING_SCORE                   = '100'
            UNPINNED_COUNT                  = '0'
            GATE_ERROR                      = ''
            STALE_COUNT                     = '0'
            CODEQL_RESULT                   = 'success'
            WORKFLOW_SCAN_RESULT            = 'success'
            ACTION_VERSION_RESULT           = $AvcResult
            ACTION_VERSION_COMPLIANT        = $AvcCompliant
            ACTION_VERSION_MISMATCH_COUNT   = '2'
            ACTION_VERSION_MISSING_COMMENTS = '1'
            GITLEAKS_RESULT                 = $GitleaksResult
            GITLEAKS_LEAKS_FOUND            = $LeaksFound
            EVENT_NAME                      = 'schedule'
            SERVER_URL                      = 'https://github.com'
            REPO                            = 'example/repository'
            RUN_ID                          = '1'
            GITHUB_STEP_SUMMARY             = (Join-Path $TestDrive "weekly-$($Name -replace '[^A-Za-z0-9]', '-').md")
        }
        $savedEnvironment = @{}
        try {
            foreach ($key in $environment.Keys) {
                $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key)
                [Environment]::SetEnvironmentVariable($key, $environment[$key])
            }
            & ([scriptblock]::Create($step['run']))
            $summary = Get-Content -LiteralPath $environment['GITHUB_STEP_SUMMARY'] -Raw
            $summary | Should -Not -Match 'Dependency Checks Clear'
            $summary | Should -Match 'Next Steps'
            $summary | Should -Match "(?s)$ExpectedPattern"
        }
        finally {
            foreach ($key in $savedEnvironment.Keys) {
                [Environment]::SetEnvironmentVariable($key, $savedEnvironment[$key])
            }
        }
    }
}

# Promotion validation reads through the API now, so the contracts that matter
# are the absence of pull-request Git transport and the immutability of the refs
# every read is pinned to.

Describe 'Copilot OTel static test selection' -Tag 'Unit' {
    BeforeAll {
        $script:PrValidation = Get-WorkflowDocument -Name 'pr-validation.yml'
        $script:StaticSelection = [string]$script:PrValidation['jobs']['pytest']['with']['changed-paths-pattern']
        $patternMatch = [regex]::Match($script:StaticSelection, "&& '([^']+)' \|\| ''")
        if (-not $patternMatch.Success) {
            throw 'Telemetry static changed-paths-pattern is not a conditional matrix expression'
        }
        $script:TelemetryStaticPattern = $patternMatch.Groups[1].Value
    }

    It 'Applies the custom pattern only to the telemetry matrix directory' {
        $script:StaticSelection |
            Should -Match "matrix\.directory == 'plugins/experimentation/skills/copilot-otel-metrics'"
        $script:StaticSelection | Should -Match "\|\| ''"
    }

    It 'Selects the non-slow telemetry run for <Path>' -ForEach @(
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/baseline.py' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/tests/test_local_config.py' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/uv.lock' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/pyproject.toml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/otel-collector-local.yaml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/compose.yaml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/dashboards/copilot-otel.json' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/main.bicep' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/main.tf' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/variables.tf' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/outputs.tf' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/otel-collector-config.yaml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/agent-host-relay/otel-collector-config.yaml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/agent-host-relay/compose.yaml' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/references/org-distribution.md' }
    ) {
        $Path | Should -Match $script:TelemetryStaticPattern
    }

    It 'Does not select the non-slow telemetry run for <Path>' -ForEach @(
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/versions.tf' }
        @{ Path = 'plugins/experimentation/skills/copilot-otel-metrics/examples/azure/deploy.sh' }
        @{ Path = '.github/workflows/pytest-tests.yml' }
        @{ Path = '.github/workflows/release-vsix-publish.yml' }
    ) {
        $Path | Should -Not -Match $script:TelemetryStaticPattern
    }

    It 'Leaves the strict runtime lane configuration unchanged' {
        $runtime = $script:PrValidation['jobs']['copilot-otel-runtime-tests']['with']
        $runtime['marker-expression'] | Should -Be 'slow'
        $runtime['strict-runtime'] | Should -BeTrue
        $runtime['artifact-suffix'] | Should -Be '-runtime'
        $runtime['pre-pull-compose-file'] | Should -Be 'examples/compose.yaml'
        $runtime['pre-pull-compose-service'] | Should -Be 'otel-collector'
        $runtime['changed-paths-pattern'] | Should -Be '^plugins/experimentation/skills/copilot-otel-metrics/(examples/.*\.(py|yaml)|examples/azure/agent-host-relay/.*\.yaml|tests/.*\.py|pyproject\.toml)$|^\.github/workflows/(pytest-tests|pr-validation)\.yml$'
    }
}

Describe 'Node test discovery and selection for Copilot extensions' -Tag 'Unit' {
    BeforeAll {
        $script:PrValidation = Get-WorkflowDocument -Name 'pr-validation.yml'
        $script:NodeSelection = [string]$script:PrValidation['jobs']['node-tests']['with']['changed-paths-pattern']

        function Get-NodeSelectionPattern {
            <#
            .SYNOPSIS
            Returns the literal changed-paths pattern that one matrix condition selects.
            .PARAMETER Condition
            Exact condition text that precedes the pattern in the expression.
            .OUTPUTS
            [string] Extended regex for the matching lane.
            #>
            [CmdletBinding()]
            [OutputType([string])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$Condition
            )

            $match = [regex]::Match($script:NodeSelection, [regex]::Escape($Condition) + " && '([^']+)'")
            if (-not $match.Success) {
                throw "Node changed-paths-pattern has no branch for $Condition"
            }
            return $match.Groups[1].Value
        }

        $script:ExtensionPattern = Get-NodeSelectionPattern -Condition "(startsWith(matrix.directory, '.github/extensions/') || startsWith(matrix.directory, 'plugins/') && contains(matrix.directory, '/extensions/'))"
        $script:CanvasUpdatePattern = Get-NodeSelectionPattern -Condition "matrix.directory == '.github/skills/session-log-canvas-update'"

        # Run the discovery step against a fixture tree with every candidate kind.
        $fixture = Join-Path $TestDrive 'node-discovery'
        foreach ($file in @(
                '.github/skills/with-tests/SKILL.md'
                '.github/skills/with-tests/tests/skill.test.mjs'
                '.github/skills/no-tests/SKILL.md'
                'slides/deck/tests/deck.test.mjs'
                '.github/extensions/pkg/canvas/extension.mjs'
                '.github/extensions/pkg/canvas/tests/canvas.test.mjs'
                '.github/extensions/pkg/canvas/node_modules/dep/extension.mjs'
                '.github/extensions/pkg/canvas/node_modules/dep/dep.test.mjs'
                '.github/extensions/pkg/tool-only/extension.mjs'
                '.github/extensions/canvas/extension.mjs'
                'plugins/base/extensions/canvas/extension.mjs'
                'plugins/base/extensions/canvas/tests/canvas.test.mjs'
            )) {
            $path = Join-Path $fixture $file
            New-Item -ItemType Directory -Path (Split-Path -Parent $path) -Force | Out-Null
            Set-Content -LiteralPath $path -Value '' -Encoding utf8
        }
        $securityDirectory = Join-Path $fixture 'scripts/security'
        New-Item -ItemType Directory -Path $securityDirectory -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'scripts/security/Assert-WorkflowProjectDirectory.ps1') -Destination $securityDirectory

        $step = Get-NamedJobStep -Document $script:PrValidation -JobName 'discover-node-projects' -StepName 'Find Node projects'
        $outputPath = Join-Path $fixture 'github-output.txt'
        $stepPath = Join-Path $fixture 'step.ps1'
        Set-Content -LiteralPath $stepPath -Value ("`$env:GITHUB_OUTPUT = '$outputPath'`n" + [string]$step['run']) -Encoding utf8
        Push-Location -LiteralPath $fixture
        try {
            & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $stepPath | Out-Null
            $script:DiscoveryExitCode = $LASTEXITCODE
        } finally {
            Pop-Location
        }
        $directoriesLine = @(Get-Content -LiteralPath $outputPath -Encoding utf8 | Where-Object { $_ -like 'directories=*' })[0]
        $script:DiscoveredDirectories = [string[]]@(($directoriesLine -replace '^directories=', '') | ConvertFrom-Json)
    }

    It 'Discovers extensions that ship tests alongside skills and slide decks' {
        $script:DiscoveryExitCode | Should -Be 0
        $script:DiscoveredDirectories | Should -Be @('.github/extensions/pkg/canvas', '.github/skills/with-tests', 'plugins/base/extensions/canvas', 'slides/deck')
    }

    It 'Skips extension directories without tests, project entries, and dependencies' {
        $script:DiscoveredDirectories | Should -Not -Contain '.github/extensions/pkg/tool-only'
        $script:DiscoveredDirectories | Should -Not -Contain '.github/extensions/canvas'
        $script:DiscoveredDirectories | Should -Not -Contain '.github/extensions/pkg/canvas/node_modules/dep'
    }

    It 'Selects every extension lane for <Path>' -ForEach @(
        @{ Path = '.github/extensions/hve-core/session-log/lib/indexer.mjs' }
        @{ Path = 'plugins/base/extensions/session-log/lib/indexer.mjs' }
        @{ Path = '.github/extensions/hve-core/session-log/ui/styles.css' }
        @{ Path = '.github/extensions/hve-core/session-log/ui/index.html' }
        @{ Path = '.github/extensions/hve-core/session-log/README.md' }
        @{ Path = '.github/extensions/session-log/extension.mjs' }
    ) {
        $Path | Should -Match $script:ExtensionPattern
    }

    It 'Does not select extension lanes for <Path>' -ForEach @(
        @{ Path = '.github/skills/session-log-canvas-update/scripts/event-schema.mjs' }
        @{ Path = 'docs/plugins/hve-core.md' }
        @{ Path = 'plugin.json' }
    ) {
        $Path | Should -Not -Match $script:ExtensionPattern
    }

    It 'Selects the canvas update skill lane for <Path>' -ForEach @(
        @{ Path = '.github/skills/session-log-canvas-update/assets/event-shapes.json' }
        @{ Path = '.github/skills/session-log-canvas-update/scripts/event-schema.mjs' }
        @{ Path = '.github/extensions/hve-core/session-log/lib/indexer.mjs' }
        @{ Path = 'plugins/base/extensions/session-log/lib/indexer.mjs' }
    ) {
        $Path | Should -Match $script:CanvasUpdatePattern
    }

    It 'Does not select the canvas update skill lane for <Path>' -ForEach @(
        @{ Path = '.github/skills/session-log-canvas-update-extra/SKILL.md' }
        @{ Path = 'plugins/planning/skills/presentation-media-production/scripts/slides/build-decks.mjs' }
    ) {
        $Path | Should -Not -Match $script:CanvasUpdatePattern
    }

    It 'Keeps the slide deck branch and the JS-family default' {
        $script:NodeSelection | Should -Match ([regex]::Escape("startsWith(matrix.directory, 'slides/') || matrix.directory == 'plugins/planning/skills/presentation-media-production') && format('^{0}/|^plugins/planning/skills/presentation-media-production/', matrix.directory)"))
        $script:NodeSelection | Should -Match "\|\| '' \}\}$"
    }
}

Describe 'Markdown link PR gate contract' -Tag 'Unit' {
    BeforeAll {
        $script:MarkdownLinkWorkflow = Get-WorkflowDocument -Name 'markdown-link-check.yml'
        $script:PrValidation = Get-WorkflowDocument -Name 'pr-validation.yml'
    }

    It 'Declares advisory external links as an opt-in reusable input' {
        $workflowInput = $script:MarkdownLinkWorkflow['on']['workflow_call']['inputs']['external-links-as-warnings']

        $workflowInput['type'] | Should -Be 'boolean'
        $workflowInput['default'] | Should -BeFalse
    }

    It 'Passes the advisory external-link input to the checker' {
        $step = Get-NamedJobStep `
            -Document $script:MarkdownLinkWorkflow `
            -JobName 'markdown-link-check' `
            -StepName 'Run markdown link check'

        [string]$step['env']['EXTERNAL_LINKS_AS_WARNINGS'] |
            Should -Be '${{ inputs.external-links-as-warnings }}'
        [string]$step['run'] | Should -Match "ExternalLinksAsWarnings"
    }

    It 'Hard-gates internal links while keeping external PR findings advisory' {
        $inputs = $script:PrValidation['jobs']['markdown-link-check']['with']

        $inputs['soft-fail'] | Should -BeFalse
        $inputs['changed-files-only'] | Should -BeTrue
        $inputs['external-links-as-warnings'] | Should -BeTrue
    }
}

Describe 'AI artifact portability gate contract' -Tag 'Unit' {
    BeforeAll {
        $script:AiArtifactWorkflow = Get-WorkflowDocument -Name 'ai-artifact-validation.yml'
    }

    It 'Runs portability validation before the final gate' {
        $portabilityStep = Get-NamedJobStep `
            -Document $script:AiArtifactWorkflow `
            -JobName 'ai-artifact-validation' `
            -StepName 'Validate artifact path portability'
        $gateStep = Get-NamedJobStep `
            -Document $script:AiArtifactWorkflow `
            -JobName 'ai-artifact-validation' `
            -StepName 'Check results'

        $portabilityStep['id'] | Should -Be 'artifact-portability'
        $portabilityStep['continue-on-error'] | Should -BeTrue
        [string]$portabilityStep['run'] | Should -Match 'Test-ArtifactPathPortability\.ps1'
        [string]$gateStep['if'] | Should -Match "steps\.artifact-portability\.outcome == 'failure'"
        [string]$gateStep['if'] | Should -Match '!inputs\.soft-fail'
    }

    It 'Uploads the AI artifact portability validation result file' {
        $uploadStep = Get-NamedJobStep `
            -Document $script:AiArtifactWorkflow `
            -JobName 'ai-artifact-validation' `
            -StepName 'Upload results'
        [string]$paths = $uploadStep['with']['path']

        $paths | Should -Match 'logs/artifact-path-portability-results\.json'
    }
}
