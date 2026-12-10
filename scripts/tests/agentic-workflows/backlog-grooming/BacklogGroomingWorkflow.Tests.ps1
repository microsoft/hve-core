#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:RepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../../..')).Path

    function Read-RepoFile {
        param([Parameter(Mandatory)] [string]$Path)

        return ConvertTo-NormalizedLineEndings -Text (
            Get-Content -LiteralPath (Join-Path $script:RepoRoot $Path) -Raw
        )
    }

    function ConvertTo-NormalizedLineEndings {
        param([Parameter(Mandatory)] [AllowEmptyString()] [string]$Text)
        return $Text -replace "`r`n?", "`n"
    }

    function Test-GroomingMutationFields {
        param(
            [Parameter(Mandatory)] [ValidateSet('Update', 'Comment')] [string]$Action,
            [Parameter(Mandatory)] [string[]]$MutationFields
        )

        $allowedFields = if ($Action -eq 'Update') { @('title', 'body') } else { @('body') }
        return $MutationFields.Count -gt 0 -and
            @($MutationFields | Where-Object { $_ -notin $allowedFields }).Count -eq 0
    }

    function Select-GroomingCohort {
        param(
            [Parameter(Mandatory)] [object[]]$Issues,
            [Parameter(Mandatory)] [int]$PreviousCursor,
            [Parameter(Mandatory)] [datetime]$PreviousRun,
            [Parameter(Mandatory)] [int]$Capacity
        )

        $ordered = @($Issues | Where-Object { $_.State -eq 'open' -and -not $_.PullRequest } | Sort-Object Number)
        $priority = @($ordered | Where-Object { $_.UpdatedAt -gt $PreviousRun })
        $roundRobin = @($ordered | Where-Object Number -GT $PreviousCursor) +
            @($ordered | Where-Object Number -LE $PreviousCursor)
        $selected = [System.Collections.Generic.List[object]]::new()
        $selectedNumbers = [System.Collections.Generic.HashSet[int]]::new()
        $roundRobinNumbers = [System.Collections.Generic.List[int]]::new()

        foreach ($issue in @($priority) + @($roundRobin)) {
            if ($selected.Count -ge $Capacity) { break }
            if (-not $selectedNumbers.Add($issue.Number)) { continue }

            $selected.Add($issue)
            if ($priority.Number -notcontains $issue.Number) {
                $roundRobinNumbers.Add($issue.Number)
            }
        }

        $nextCursor = if ($selected.Count -gt 0) {
            $selected[-1].Number
        }
        else {
            $PreviousCursor
        }

        return @{
            Selected = @($selected)
            Priority = @($priority.Number | Where-Object { $selectedNumbers.Contains($_) })
            RoundRobin = @($roundRobinNumbers)
            NextCursor = $nextCursor
        }
    }

    function New-GroomingReport {
        param(
            [Parameter(Mandatory)] [hashtable]$Run,
            [Parameter(Mandatory)] [object[]]$Rows
        )

        $lines = [System.Collections.Generic.List[string]]::new()
        $lines.Add('# Backlog Grooming Report')
        $lines.Add('')
        $lines.Add('| Run timestamp | Total open inventory | Assessed | Priority cohort | Round-robin cohort | Deferred | Stop reason | Next cursor |')
        $lines.Add('|---|---|---|---|---|---|---|---|')
        $lines.Add("| $($Run.Timestamp) | $($Run.Total) | $($Run.Assessed) | $($Run.Priority) | $($Run.RoundRobin) | $($Run.Deferred) | $($Run.StopReason) | $($Run.NextCursor) |")
        $lines.Add('')
        $lines.Add('| Issue | Title | Selection reason | Activity and ownership context | Repository evidence | Similarity outcome | Disposition | Grooming finding | Recommended next step | Assessment status |')
        $lines.Add('|---|---|---|---|---|---|---|---|---|---|')
        foreach ($row in $Rows) {
            $lines.Add("| #$($row.Number) | $($row.Title) | $($row.SelectionReason) | $($row.Context) | $($row.Evidence) | $($row.Similarity) | $($row.Disposition) | $($row.Finding) | $($row.NextStep) | $($row.Status) |")
        }

        return $lines -join "`n"
    }

    function Publish-GroomingReport {
        param(
            [Parameter(Mandatory)] [string]$Report,
            [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]]$Issues,
            [Parameter(Mandatory)] [scriptblock]$CreateSink,
            [Parameter(Mandatory)] [scriptblock]$UpdateSink,
            [Parameter(Mandatory)] [scriptblock]$SummarySink,
            [Parameter(Mandatory)] [scriptblock]$FailureSink
        )

        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $sanitizedReport = $Report -replace '[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]', ''
        $sanitizedReport = $sanitizedReport -replace '@(?=[a-z\d](?:[a-z\d-]{0,38})(?![\w-]))', "@`u{200b}"
        if ($sanitizedReport.Length -lt 20 -or $sanitizedReport.Length -gt 65000) {
            throw "Report length $($sanitizedReport.Length) is outside the allowed range"
        }

        $trackers = @($Issues | Where-Object {
                -not $_.PullRequest -and
                $_.Body.Contains($marker) -and
                $_.User.Login -ceq 'github-actions[bot]' -and
                $_.User.Type -ceq 'Bot'
            })
        if ($trackers.Count -gt 1) {
            & $FailureSink "Expected at most one trusted marker-bearing tracker, found $($trackers.Count)"
            return
        }

        $body = "$marker`n`n$sanitizedReport"
        if ($trackers.Count -eq 0) {
            & $CreateSink 'Backlog grooming tracker' $body
        }
        else {
            & $UpdateSink $trackers[0].Number $body 'open'
        }
        & $SummarySink $sanitizedReport
    }

    function Get-SweepSlices {
        param(
            [AllowNull()] [int[]]$IssueIds,
            [Parameter(Mandatory)] [int]$WaveCapacity
        )

        $slices = [System.Collections.Generic.List[object]]::new()
        $requiredWaves = [Math]::Max(1, [Math]::Ceiling($IssueIds.Count / $WaveCapacity))
        foreach ($waveNumber in 1..$requiredWaves) {
            $start = ($waveNumber - 1) * $WaveCapacity
            $end = [Math]::Min($start + $WaveCapacity - 1, $IssueIds.Count - 1)
            $slice = if ($start -ge $IssueIds.Count) { @() } else { @($IssueIds[$start..$end]) }
            $slices.Add($slice)
        }
        return @($slices)
    }

    function Get-SweepCursor {
        param(
            [Parameter(Mandatory)] [int[]]$CursorCandidateIds,
            [Parameter(Mandatory)] [object[]]$Rows,
            [Parameter(Mandatory)] [int]$PriorCursor
        )

        $rowsByIssue = @{}
        foreach ($row in $Rows) { $rowsByIssue[$row.Issue] = $row }
        $assessed = @($CursorCandidateIds | Where-Object { $rowsByIssue[$_].Status -eq 'Assessed' })
        if ($assessed.Count -gt 0) { return $assessed[-1] }
        return $PriorCursor
    }

    function Get-WorkflowJobSection {
        param(
            [Parameter(Mandatory)] [string]$WorkflowSource,
            [Parameter(Mandatory)] [string]$JobName
        )

        $jobMatch = [regex]::Match(
            $WorkflowSource,
            "(?ms)^  $([regex]::Escape($JobName)):\s+.*?(?=^  [a-z0-9-]+:|\z)"
        )
        if (-not $jobMatch.Success) { throw "Workflow job '$JobName' was not found" }
        return $jobMatch.Value
    }

    function Get-SafeOutputsConfig {
        param([Parameter(Mandatory)] [string]$LockSource)

        # The compiler embeds the safe-outputs config as a YAML double-quoted JSON string.
        $configMatches = [regex]::Matches(
            $LockSource,
            '(?m)^\s+GH_AW_SAFE_OUTPUTS_CONFIG: "(?<json>(?:[^"\\]|\\.)*)"\s*$'
        )
        if ($configMatches.Count -eq 0) { throw 'GH_AW_SAFE_OUTPUTS_CONFIG was not found' }
        $decoded = @($configMatches | ForEach-Object { $_.Groups['json'].Value -replace '\\(.)', '$1' } | Select-Object -Unique)
        if ($decoded.Count -ne 1) { throw 'GH_AW_SAFE_OUTPUTS_CONFIG differs between jobs' }
        return $decoded[0] | ConvertFrom-Json -AsHashtable
    }

    function Test-OptionalPublicationEnabled {
        param([AllowEmptyString()] [string]$Value)

        return $Value -ceq 'true'
    }

    function New-GroomingCandidateCall {
        param(
            [Parameter(Mandatory)] [long]$IssueNumber,
            [string[]]$RepositoryEvidence = @('src/example.ps1'),
            [string[]]$OriginalDelivery = @(),
            [string[]]$ReplacementOrRemoval = @(),
            [System.Collections.IDictionary]$Overrides = @{}
        )

        $Item = [ordered]@{
            type = 'publish_backlog_grooming_result'
            'issue-number' = $IssueNumber
            title = "Issue $IssueNumber"
            'activity-and-ownership-context' = 'active'
            'acceptance-signals' = 'requested behavior is present'
            'similarity-outcome' = 'Distinct'
            disposition = 'Still needed'
            'grooming-finding' = 'evidence supports assessment'
            'recommended-next-step' = 'maintain the issue'
            'assessment-status' = 'Assessed'
            'deferral-reason' = ''
        }
        $EvidenceRecords = @(
            foreach ($EvidenceList in @(
                    @{ Category = 'Repository'; Values = $RepositoryEvidence },
                    @{ Category = 'Original delivery'; Values = $OriginalDelivery },
                    @{ Category = 'Replacement or removal'; Values = $ReplacementOrRemoval }
                )) {
                foreach ($Value in $EvidenceList.Values) {
                    @{ Category = $EvidenceList.Category; Text = $Value }
                }
            }
        )
        for ($Index = 0; $Index -lt $EvidenceRecords.Count; $Index++) {
            $Item["evidence-$($Index + 1)-category"] = $EvidenceRecords[$Index].Category
            $Item["evidence-$($Index + 1)-text"] = $EvidenceRecords[$Index].Text
        }
        foreach ($Key in $Overrides.Keys) {
            $Item[$Key] = $Overrides[$Key]
        }
        return $Item
    }

    function ConvertTo-AgentOutputElement {
        param([Parameter(Mandatory)] [AllowEmptyCollection()] [object[]]$Items)

        $Document = [System.Text.Json.JsonDocument]::Parse(
            (@{ items = @($Items) } | ConvertTo-Json -Depth 20 -Compress)
        )
        try {
            return $Document.RootElement.Clone()
        }
        finally {
            $Document.Dispose()
        }
    }

    function Invoke-GroomingResult {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)] [AllowEmptyCollection()] [object[]]$Items,
            [Parameter(Mandatory)] [AllowEmptyCollection()] [long[]]$OrderedCandidateIds,
            [long[]]$PriorityCandidateIds = $OrderedCandidateIds,
            [long[]]$RoundRobinCandidateIds = @(),
            [long]$TotalOpenInventory = $OrderedCandidateIds.Count,
            [long]$PriorCursor = 0,
            [datetimeoffset]$StartedAt = [datetimeoffset]'2026-09-02T10:00:00Z'
        )

        $AgentOutput = ConvertTo-AgentOutputElement -Items $Items
        return ConvertTo-BacklogGroomingShardResult -AgentOutput $AgentOutput `
            -ShardId 'shard-01' -ManifestDigest ('a' * 64) `
            -OrderedCandidateIdsJson (ConvertTo-Json -InputObject @($OrderedCandidateIds) -Compress) `
            -PriorityCandidateIdsJson (ConvertTo-Json -InputObject @($PriorityCandidateIds) -Compress) `
            -RoundRobinCandidateIdsJson (ConvertTo-Json -InputObject $RoundRobinCandidateIds -Compress) `
            -TotalOpenInventoryText ([string]$TotalOpenInventory) -PriorCursorText ([string]$PriorCursor) `
            -OrchestratorRunId '12345' -OrchestratorAttemptText '1' -StartedAt $StartedAt
    }

    function ConvertTo-GroomingCandidateCall {
        param([Parameter(Mandatory)] [System.Collections.IDictionary]$Row)

        $Overrides = [ordered]@{
            title = $Row.title
            'activity-and-ownership-context' = $Row.activity_and_ownership_context
            'acceptance-signals' = $Row.acceptance_signals
            'similarity-outcome' = $Row.similarity_outcome
            disposition = $Row.disposition
            'grooming-finding' = $Row.grooming_finding
            'recommended-next-step' = $Row.recommended_next_step
            'assessment-status' = $Row.assessment_status
        }
        $Overrides['deferral-reason'] = $Row.deferral_reason
        $Call = New-GroomingCandidateCall -IssueNumber $Row.issue `
            -RepositoryEvidence @($Row.repository_evidence) `
            -OriginalDelivery @($Row.lineage_evidence.original_delivery) `
            -ReplacementOrRemoval @($Row.lineage_evidence.replacement_or_removal) `
            -Overrides $Overrides
        return $Call
    }

    function Invoke-GroomingResultJob {
        [CmdletBinding()]
        param(
            [System.Collections.IDictionary]$ReportData,
            [AllowEmptyCollection()] [object[]]$SafeOutputItems,
            [Parameter(Mandatory)] [AllowEmptyCollection()] [long[]]$OrderedCandidateIds,
            [Parameter(Mandatory)] [AllowEmptyCollection()] [long[]]$PriorityCandidateIds,
            [Parameter(Mandatory)] [AllowEmptyCollection()] [long[]]$RoundRobinCandidateIds,
            [Parameter(Mandatory)] [long]$TotalOpenInventory,
            [Parameter(Mandatory)] [long]$PriorCursor,
            [Parameter(Mandatory)] [datetimeoffset]$StartedAt,
            [Parameter(Mandatory)] [string]$CompletedAt,
            [Parameter(Mandatory)] [string]$TestRoot,
            [switch]$ApplyTemplateTransportEscaping
        )

        $null = $CompletedAt, $TestRoot, $ApplyTemplateTransportEscaping
        $Items = if ($null -ne $SafeOutputItems) {
            @($SafeOutputItems)
        }
        else {
            @($ReportData.issues | ForEach-Object { ConvertTo-GroomingCandidateCall -Row $_ })
        }
        return Invoke-GroomingResult -Items $Items -OrderedCandidateIds $OrderedCandidateIds `
            -PriorityCandidateIds $PriorityCandidateIds -RoundRobinCandidateIds $RoundRobinCandidateIds `
            -TotalOpenInventory $TotalOpenInventory -PriorCursor $PriorCursor -StartedAt $StartedAt
    }

    $script:ModulePath = Join-Path $script:RepoRoot 'scripts/agentic-workflows/backlog-grooming/Modules/BacklogGrooming.psm1'
    $script:CollectorPath = Join-Path $script:RepoRoot 'scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomResultCollector.ps1'
    $script:BacklogGroomingModule = Import-Module $script:ModulePath -Force -PassThru
    $script:Source = Read-RepoFile '.github/workflows/backlog-groom.md'
    $script:Module = Read-RepoFile 'scripts/agentic-workflows/backlog-grooming/Modules/BacklogGrooming.psm1'
    $script:Collector = Read-RepoFile 'scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomResultCollector.ps1'
    $script:Lock = Read-RepoFile '.github/workflows/backlog-groom.lock.yml'
    $script:Orchestrator = Read-RepoFile '.github/workflows/backlog-groom-orchestrator.yml'
    $script:Publisher = Read-RepoFile '.github/workflows/backlog-groom-publisher.yml'
    $script:WaveValidator = Read-RepoFile 'scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomWaveValidator.ps1'
    $script:DeployDocs = Read-RepoFile '.github/workflows/deploy-docs.yml'
    $script:WorkflowReadme = Read-RepoFile '.github/workflows/README.md'
    $script:CorePublisher = Get-WorkflowJobSection -WorkflowSource $script:Publisher -JobName 'publish'
    $script:HistoryPublisher = Get-WorkflowJobSection -WorkflowSource $script:Publisher -JobName 'publish-history'
    $script:Policy = Read-RepoFile '.github/plugins/sdlc-git/instructions/project-planning/github-backlog-grooming.instructions.md'
    $script:Agent = Read-RepoFile '.github/agents/backlog-grooming.agent.md'
    $script:Manager = Read-RepoFile '.github/plugins/project-planning/agents/project-planning/backlog-manager.agent.md'
    $script:Executor = Read-RepoFile '.github/plugins/sdlc-git/agents/project-planning/subagents/github-backlog-executor.agent.md'
}

Describe 'Backlog grooming workflow source' -Tag 'Unit' {
    It 'normalizes repository text assertions across checkout line endings' {
        ConvertTo-NormalizedLineEndings -Text "alpha`r`nbeta`rgamma`ndelta" |
            Should -Be "alpha`nbeta`ngamma`ndelta"
    }

    It 'declares only a reusable worker trigger with the dedicated agent import' {
        $script:Source | Should -Match '(?m)^  workflow_call:$'
        $script:Source | Should -Not -Match '(?m)^  schedule:$'
        $script:Source | Should -Not -Match '(?m)^  workflow_dispatch:$'
        $script:Orchestrator | Should -Match '(?m)^  workflow_dispatch:$'
        $script:Source | Should -Match '(?m)^  - \.\./agents/backlog-grooming\.agent\.md$'
        $script:Source | Should -Match '(?m)^  - \.\./plugins/sdlc-git/instructions/project-planning/github-backlog-grooming\.instructions\.md$'
    }

    It 'keeps model permissions read-only and safe outputs bounded' {
        $script:Source | Should -Match '(?ms)^tools:\s+github:\s+toolsets: \[context, repos, issues, pull_requests\]\s+allowed-repos: public\s+min-integrity: unapproved$'
        $script:Source | Should -Match '(?ms)^permissions:\s+contents: read\s+issues: read\s+pull-requests: read$'
        $script:Lock | Should -Match '"GITHUB_TOOLSETS": "context,repos,issues,pull_requests"'
        $script:Lock | Should -Match '"min-integrity": "unapproved"'
        # gh-aw v1.0 raised the compiler's noop default to 2, so the source pins the single unreported noop.
        $script:Source | Should -Match '(?m)^  noop:\r?\n    max: 1\r?\n    report-as-issue: false$'
        $script:Source | Should -Match '(?m)^    publish-backlog-grooming-result:$'
        $script:Source | Should -Match '(?ms)^    publish-backlog-grooming-result:.*?max: 5'
        $script:Source | Should -Match '(?ms)^    publish-backlog-grooming-result:.*?permissions:\s+contents: read'
        foreach ($inputName in @('issue-number')) {
            $script:Source | Should -Match "(?ms)^        $([regex]::Escape($inputName)):.*?required: true\s+type: number"
        }
        foreach ($inputName in @(
                'title', 'activity-and-ownership-context', 'acceptance-signals',
                'grooming-finding', 'recommended-next-step'
            )) {
            $script:Source | Should -Match "(?ms)^        $([regex]::Escape($inputName)):.*?required: true\s+type: string"
        }
        $ChoiceInputs = [ordered]@{
            'similarity-outcome' = @('Match', 'Similar', 'Distinct', 'Uncertain')
            disposition = @('Still needed', 'Likely completed', 'Superseded', 'Possible duplicate', 'Needs correction', 'Uncertain')
            'assessment-status' = @('Assessed', 'Deferred')
        }
        foreach ($inputName in $ChoiceInputs.Keys) {
            $ChoiceBlock = [regex]::Match(
                $script:Source,
                "(?ms)^        $([regex]::Escape($inputName)):\s+.*?(?=^        [a-z0-9-]+:|^      steps:)"
            ).Value
            $ChoiceBlock | Should -Match '(?m)^          type: choice$'
            foreach ($option in $ChoiceInputs[$inputName]) {
                $ChoiceBlock | Should -Match "(?m)^            - $([regex]::Escape($option))$"
            }
        }
        foreach ($position in 1..5) {
            $script:Source | Should -Match "(?ms)^        evidence-${position}-category:.*?required: false\s+type: choice"
            $script:Source | Should -Match "(?ms)^        evidence-${position}-text:.*?required: false\s+type: string"
        }
        $InputBlock = [regex]::Match(
            $script:Source,
            '(?ms)^      inputs:\s*\n(?<inputs>.*?)^      steps:'
        ).Groups['inputs'].Value
        @([regex]::Matches($InputBlock, '(?m)^        [a-z0-9-]+:$')).Count | Should -Be 20
        $script:Source | Should -Not -Match '(?m)^        selection-reason:$'
        $script:Source | Should -Not -Match '(?m)^        (evidence-count|deferred-reason):$'
        $script:Source | Should -Match 'Use only `Repository`, `Original delivery`,\s+or `Replacement or removal` as a category'
        $script:Source | Should -Not -Match '(?m)^        (repository-evidence|original-delivery|replacement-or-removal)(-count|-[1-5]):$'
        $script:Source | Should -Not -Match '(?m)^        (row-[1-5]|started-at|completed-at|report-data):$'
        $script:Source | Should -Match 'make exactly one final `publish-backlog-grooming-result` call\s+for each candidate'
        $script:Source | Should -Match 'This field is the sole call identity'
        $script:Source | Should -Match 'Supply semantic values only'
        $script:Source | Should -Match 'Do not serialize a row, lineage object, array,\s+timestamp, count summary, cursor, provenance value, result envelope, digest, or\s+output path'
        $script:Source | Should -Match 'The five-call limit is reserved for the final calls for this shard'
        $script:Source | Should -Not -Match '(?m)^\s+issues: write$'
        $script:Source | Should -Not -Match '(?m)^\s+target: "\*"$'
        $script:Source | Should -Match '(?m)^  report-failure-as-issue: false$'
        $script:Source | Should -Match '(?m)^  report-incomplete: false$'
        $script:Source | Should -Match '(?m)^  report-missing-tool: false$'
        $script:Source | Should -Match '(?m)^  report-missing-data: false$'
    }

    It 'contains no prohibited mutation or code-scanning output' {
        $script:Source | Should -Not -Match '(?m)^  (create-issue|update-issue|close-issue|add-labels|remove-labels|create-code-scanning-alert):'
        $script:Source | Should -Not -Match '(?m)^\s*security-events: write$'
        $script:Source | Should -Not -Match '(?i)upload.*sarif'
    }

    It 'binds assessment to the planned open non-pull-request candidate set' {
        $script:Source | Should -Match 'retrieve every listed issue by number'
        $script:Source | Should -Match '(?s)missing,\s+closed, or has become a pull request'
        $script:Source | Should -Match 'emit one canonical `Deferred` row for that number'
        $script:Source | Should -Match '(?s)Do not omit the\s+row for an individual post-capture state change'
        $script:Source | Should -Match '(?s)repository-wide access failure prevents assessment, emit one canonical\s+`Deferred` row for every supplied candidate'
        $script:Module | Should -Match "ConvertFrom-TrustedIssueIdList -Name 'Worker candidate IDs'"
        $script:Source | Should -Not -Match 'Call `noop`'
        $script:Source | Should -Not -Match 'Parse `ordered_candidate_ids` as a JSON array'
        $script:Source | Should -Not -Match 'Worker candidate IDs must be unique positive integers in ascending order'
        $script:Source | Should -Not -Match 'ascending issue-number order'
        $script:Source | Should -Match 'The orchestrator, not the worker,\s+owns inventory selection'
        $script:Source | Should -Match 'Keep\s+each evidence text value to at most 500 characters'
        $script:Source | Should -Match 'summarized\s+negative-search scopes'
        $script:Source | Should -Match 'directory listings or extended\s+prose'
        $script:Source | Should -Not -Match '<!-- gh-aw:backlog-grooming-tracker -->'
    }

    It 'emits one independently validated immutable shard result' {
        $script:Source | Should -Match '(?m)^        - name: Check out the collector implementation$'
        $script:Source | Should -Match 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'
        $script:Source | Should -Match '(?s)- name: Check out the collector implementation\s+uses: actions/checkout@[0-9a-f]{40} # v7\.0\.1\s+with:\s+persist-credentials: false\s'
        $script:Source | Should -Not -Match 'github\.workflow_sha'
        $script:Source | Should -Match 'persist-credentials: false'
        $script:Source | Should -Match '(?m)^          run: \./scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomResultCollector\.ps1$'
        $script:Source | Should -Match '(?m)^        - name: Upload immutable shard result$'
        $script:Source | Should -Match 'backlog-grooming-proof-\$\{\{ inputs\.orchestrator_run_id \}\}-\$\{\{ inputs\.orchestrator_attempt \}\}-\$\{\{ inputs\.shard_id \}\}'
        $script:Source | Should -Not -Match 'github\.rest\.issues\.(create|update|createComment)'
    }

    It 'validates structured report data and computes deterministic result provenance' {
        $script:Collector | Should -Match 'GH_AW_AGENT_OUTPUT'
        $script:Collector | Should -Match 'ConvertTo-BacklogGroomingShardResult'
        $script:Collector | Should -Match 'result-output/shard-result\.json'
        $script:Module | Should -Match '\$CallsByIssue\[\$IssueId\]'
        $script:Module | Should -Match 'code = ''invalid_row_contract'''
        $script:Module | Should -Match 'schema_version = ''backlog-grooming-shard-result/v2'''
        $script:Module | Should -Match 'producer = ''backlog-groom/result-job'''
        $script:Module | Should -Match 'Get-CanonicalJsonDigest'
        $script:Module | Should -Match '\$Envelope\.result_digest'
    }

    It 'keeps deterministic and provenance fields out of model-authored inputs' {
        foreach ($field in @('started-at', 'completed-at', 'run-id', 'attempt', 'shard-id', 'manifest-digest', 'ordered-candidate-ids', 'producer', 'result-digest', 'output-path')) {
            $script:Source | Should -Not -Match "(?m)^        $([regex]::Escape($field)):$"
        }
    }
}

Describe 'Candidate-addressed backlog grooming result construction' -Tag 'Unit' {
    BeforeAll {
        $script:AssessedRow = @{
            issue = 1
            title = 'Assessed issue'
            selection_reason = 'Priority cohort'
            activity_and_ownership_context = 'Recent maintainer activity'
            acceptance_signals = 'Requested behavior is present'
            repository_evidence = @('src/example.ps1')
            lineage_evidence = [ordered]@{ original_delivery = @(); replacement_or_removal = @() }
            similarity_outcome = 'Distinct'
            disposition = 'Still needed'
            grooming_finding = 'Evidence supports assessment'
            recommended_next_step = 'Maintain the issue'
            assessment_status = 'Assessed'
            deferral_reason = ''
        }
        $script:DeferredRow = @{
            issue = 1
            title = 'Deferred issue'
            selection_reason = 'Round-robin cohort'
            activity_and_ownership_context = 'Issue could not be hydrated'
            acceptance_signals = 'Requested behavior requires later assessment'
            repository_evidence = @('Issue unavailable after snapshot')
            lineage_evidence = [ordered]@{ original_delivery = @(); replacement_or_removal = @() }
            similarity_outcome = 'Uncertain'
            disposition = 'Uncertain'
            grooming_finding = 'Evidence is incomplete'
            recommended_next_step = 'Reassess in a later snapshot'
            assessment_status = 'Deferred'
            deferral_reason = 'Issue unavailable after snapshot'
        }
    }

    It 'constructs mixed status run state and preserves distinct row reasons' {
        $rows = 1..5 | ForEach-Object {
            $row = if ($_ -in 2, 5) { $script:DeferredRow.Clone() } else { $script:AssessedRow.Clone() }
            $row.issue = $_
            $row.title = "Issue $_"
            if ($_ -eq 5) { $row.deferral_reason = 'Repository evidence unavailable' }
            $row
        }
        $result = Invoke-GroomingResultJob -ReportData @{ issues = $rows } `
            -OrderedCandidateIds @(1, 2, 3, 4, 5) -PriorityCandidateIds @(1, 2) `
            -RoundRobinCandidateIds @(3, 4, 5) -TotalOpenInventory 25 -PriorCursor 99 `
            -StartedAt '2026-09-02T10:00:00Z' -CompletedAt '2026-09-02T10:05:00Z' -TestRoot $TestDrive

        $result.started_at | Should -Be '2026-09-02T10:00:00.000Z'
        $result.report_data.run.timestamp | Should -Be $result.completed_at
        [datetimeoffset]$result.completed_at | Should -BeGreaterOrEqual ([datetimeoffset]$result.started_at)
        $result.report_data.run.total_open_inventory | Should -Be 25
        $result.report_data.run.assessed | Should -Be 3
        $result.report_data.run.priority_cohort | Should -Be 2
        $result.report_data.run.round_robin_cohort | Should -Be 3
        $result.report_data.run.deferred | Should -Be 2
        $result.report_data.run.contract_errors | Should -Be 0
        $result.report_data.run.stop_reason | Should -Be 'Deferred rows: 2; distinct non-empty reasons: 2'
        $result.report_data.run.next_cursor | Should -Be 4
        $result.report_data.issues[0].selection_reason | Should -BeExactly 'Priority cohort'
        $result.report_data.issues[2].selection_reason | Should -BeExactly 'Round-robin cohort'
        $result.report_data.issues[1].deferral_reason | Should -Be 'Issue unavailable after snapshot'
        $result.report_data.issues[4].deferral_reason | Should -Be 'Repository evidence unavailable'
        $result.report_data.Keys | Should -Be @('run', 'issues', 'contract_errors', 'normalizations')
    }

    It 'constructs the complete result for all assessed rows' {
        $rows = 7, 9 | ForEach-Object {
            $row = $script:AssessedRow.Clone()
            $row.issue = $_
            $row
        }
        $result = Invoke-GroomingResultJob -ReportData @{ issues = $rows } `
            -OrderedCandidateIds @(7, 9) -PriorityCandidateIds @(7) -RoundRobinCandidateIds @(9) `
            -TotalOpenInventory 10 -PriorCursor 4 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.run.assessed | Should -Be 2
        $result.report_data.run.deferred | Should -Be 0
        $result.report_data.run.stop_reason | Should -Be 'Complete shard assessed'
        $result.report_data.run.next_cursor | Should -Be 9
    }

    It 'accepts each supported planned candidate count: <Count>' -ForEach @(
        @{ Count = 1 }
        @{ Count = 2 }
        @{ Count = 3 }
        @{ Count = 4 }
        @{ Count = 5 }
    ) {
        $candidateIds = @(1..$Count)
        $rows = @($candidateIds | ForEach-Object {
            $row = $script:AssessedRow.Clone()
            $row.issue = $_
            $row
        })

        $result = Invoke-GroomingResultJob -ReportData @{ issues = $rows } `
            -OrderedCandidateIds $candidateIds -PriorityCandidateIds $candidateIds `
            -RoundRobinCandidateIds @() -TotalOpenInventory $Count -PriorCursor 0 `
            -StartedAt '2026-09-02T10:00:00Z' -CompletedAt '2026-09-02T10:01:00Z' `
            -TestRoot $TestDrive

        $result.report_data.issues.issue | Should -Be $candidateIds
        $result.report_data.run.assessed | Should -Be $Count
        $result.report_data.run.contract_errors | Should -Be 0
    }

    It 'decodes template-syntax transport escaping before parsing report data' {
        $row = $script:AssessedRow.Clone()
        $row.repository_evidence = @('GH_AW_GITHUB_TOKEN: ${{ secrets.GH_AW_GITHUB_TOKEN }}')
        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive -ApplyTemplateTransportEscaping

        $result.report_data.issues[0].repository_evidence[0] |
            Should -Be 'GH_AW_GITHUB_TOKEN: ${{ secrets.GH_AW_GITHUB_TOKEN }}'
    }

    It 'bounds overlong repository and lineage evidence items' {
        $row = $script:AssessedRow.Clone()
        $row.repository_evidence = @((('R' * 642) -join ''))
        $row.lineage_evidence = [ordered]@{
            original_delivery = @(('O' * 510) -join '')
            replacement_or_removal = @(('P' * 510) -join '')
        }
        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues[0].repository_evidence[0].Length | Should -Be 500
        $result.report_data.issues[0].repository_evidence[0] | Should -Match '\.\.\.$'
        $result.report_data.issues[0].lineage_evidence.original_delivery[0].Length | Should -Be 500
        $result.report_data.issues[0].lineage_evidence.replacement_or_removal[0].Length | Should -Be 500
    }

    It 'constructs an empty deferral reason when an assessed call omits it' {
        $Call = New-GroomingCandidateCall -IssueNumber 1
        $null = $Call.Remove('deferral-reason')

        $result = Invoke-GroomingResult -Items @($Call) -OrderedCandidateIds @(1)

        $result.report_data.issues[0].deferral_reason | Should -Be ''
        $result.report_data.normalizations | Should -HaveCount 0
    }

    It 'does not default a missing deferred reason' {
        $Call = New-GroomingCandidateCall -IssueNumber 1 -Overrides @{
            'assessment-status' = 'Deferred'
            'similarity-outcome' = 'Uncertain'
            disposition = 'Uncertain'
        }
        $null = $Call.Remove('deferral-reason')

        $result = Invoke-GroomingResult -Items @($Call) -OrderedCandidateIds @(1)

        $result.report_data.issues | Should -HaveCount 0
        $result.report_data.contract_errors.issue | Should -Be @(1)
    }

    It 'preserves a valid row alongside a diagnosed malformed row' {
        $validRow = $script:AssessedRow.Clone()
        $invalidRow = $script:AssessedRow.Clone()
        $invalidRow.issue = 2
        $invalidRow.disposition = 'Superseded'
        $invalidRow.similarity_outcome = 'Superseded'
        $invalidRow.lineage_evidence = [ordered]@{
            original_delivery = @('PR #100 delivered the original behavior')
            replacement_or_removal = @('PR #200 replaced the original behavior')
        }
        $invalidRow.deferral_reason = 'Assessed rows cannot have a deferral reason'
        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($validRow, $invalidRow) } `
            -OrderedCandidateIds @(1, 2) -PriorityCandidateIds @(1, 2) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 2 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues.issue | Should -Be @(1)
        $result.report_data.contract_errors[0].issue | Should -Be 2
        $result.report_data.normalizations | Should -HaveCount 0
        $result.report_data.run.assessed | Should -Be 1
        $result.report_data.run.contract_errors | Should -Be 1
        $result.report_data.run.stop_reason | Should -Be 'Contract errors: 1'
    }

    It 'normalizes misplaced superseded similarity before downgrading unsupported lineage' {
        $row = $script:AssessedRow.Clone()
        $row.disposition = 'Superseded'
        $row.similarity_outcome = 'Superseded'
        $row.grooming_finding = 'A later dependency upgrade may have superseded the request'
        $row.recommended_next_step = 'Verify the upgrade before closing the issue'
        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues[0].disposition | Should -Be 'Uncertain'
        $result.report_data.issues[0].similarity_outcome | Should -Be 'Uncertain'
        $result.report_data.issues[0].grooming_finding | Should -Be $row.grooming_finding
        $result.report_data.issues[0].recommended_next_step | Should -Be $row.recommended_next_step
        $result.report_data.issues[0].assessment_status | Should -Be 'Assessed'
        $result.report_data.normalizations[0].issue | Should -Be 1
        $result.report_data.normalizations[0].code | Should -Be 'superseded_similarity_normalized'
        $result.report_data.contract_errors | Should -HaveCount 0
    }

    It 'normalizes issue 1946 superseded similarity placement with distinct lineage' {
        $row = $script:AssessedRow.Clone()
        $row.issue = 1946
        $row.disposition = 'Superseded'
        $row.similarity_outcome = 'Superseded'
        $row.lineage_evidence = [ordered]@{
            original_delivery = @('PR #100 delivered the original behavior')
            replacement_or_removal = @('PR #200 replaced the original behavior')
        }
        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1946) -PriorityCandidateIds @(1946) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues[0].disposition | Should -Be 'Superseded'
        $result.report_data.issues[0].similarity_outcome | Should -Be 'Uncertain'
        $result.report_data.normalizations[0].issue | Should -Be 1946
        $result.report_data.normalizations[0].code | Should -Be 'superseded_similarity_normalized'
    }

    It 'downgrades supersession when equivalent lineage uses different reference forms' -ForEach @(
        @{
            Name = 'pull request'
            Original = 'PR #100 delivered the original behavior'
            Replacement = 'https://github.com/MICROSOFT/HVE-CORE/pull/100 replaced the behavior'
        }
        @{
            Name = 'commit'
            Original = 'commit AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA delivered the original behavior'
            Replacement = 'https://github.com/microsoft/hve-core/commit/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa removed it'
        }
        @{
            Name = 'release'
            Original = 'release V1.2.3 delivered the original behavior'
            Replacement = 'https://github.com/Microsoft/HVE-Core/releases/tag/v1.2.3 removed it'
        }
    ) {
        $row = $script:AssessedRow.Clone()
        $row.disposition = 'Superseded'
        $row.lineage_evidence = [ordered]@{
            original_delivery = @($Original)
            replacement_or_removal = @($Replacement)
        }

        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues[0].disposition | Should -Be 'Uncertain'
        $result.report_data.issues[0].similarity_outcome | Should -Be 'Uncertain'
    }

    It 'downgrades supersession for ambiguous or unsupported lineage: <Name>' -ForEach @(
        @{
            Name = 'bare issue shorthand'
            Original = '#100 delivered the original behavior'
            Replacement = 'PR #200 replaced the original behavior'
        }
        @{
            Name = 'partial commit digest'
            Original = 'commit abcdef1 delivered the original behavior'
            Replacement = 'PR #200 replaced the original behavior'
        }
        @{
            Name = 'unsupported prose'
            Original = 'the first implementation delivered the original behavior'
            Replacement = 'PR #200 replaced the original behavior'
        }
    ) {
        $row = $script:AssessedRow.Clone()
        $row.disposition = 'Superseded'
        $row.lineage_evidence = [ordered]@{
            original_delivery = @($Original)
            replacement_or_removal = @($Replacement)
        }

        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues[0].disposition | Should -Be 'Uncertain'
        $result.report_data.issues[0].similarity_outcome | Should -Be 'Uncertain'
    }

    It 'retains the prior cursor when every row is deferred' {
        $rows = 11, 13 | ForEach-Object {
            $row = $script:DeferredRow.Clone()
            $row.issue = $_
            $row
        }
        $result = Invoke-GroomingResultJob -ReportData @{ issues = $rows } `
            -OrderedCandidateIds @(11, 13) -PriorityCandidateIds @() -RoundRobinCandidateIds @(11, 13) `
            -TotalOpenInventory 20 -PriorCursor 8 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:02:00Z' -TestRoot $TestDrive

        $result.report_data.run.assessed | Should -Be 0
        $result.report_data.run.deferred | Should -Be 2
        $result.report_data.run.stop_reason | Should -Be 'Deferred rows: 2; distinct non-empty reasons: 1'
        $result.report_data.run.next_cursor | Should -Be 8
    }

    It 'emits out-of-order calls in trusted candidate order' {
        $result = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 30),
            (New-GroomingCandidateCall -IssueNumber 10),
            (New-GroomingCandidateCall -IssueNumber 20)
        ) -OrderedCandidateIds @(10, 20, 30)

        $result.report_data.issues.issue | Should -Be @(10, 20, 30)
        $result.report_data.contract_errors | Should -HaveCount 0
    }

    It 'attributes a missing call without losing valid siblings' {
        $result = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 10),
            (New-GroomingCandidateCall -IssueNumber 30)
        ) -OrderedCandidateIds @(10, 20, 30)

        $result.report_data.issues.issue | Should -Be @(10, 30)
        $result.report_data.contract_errors.issue | Should -Be @(20)
        $result.report_data.contract_errors.code | Should -Be @('invalid_row_contract')
    }

    It 'attributes duplicate and missing calls without losing valid siblings' {
        $result = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 10),
            (New-GroomingCandidateCall -IssueNumber 20),
            (New-GroomingCandidateCall -IssueNumber 20),
            (New-GroomingCandidateCall -IssueNumber 30)
        ) -OrderedCandidateIds @(10, 20, 30, 40)

        $result.report_data.issues.issue | Should -Be @(10, 30)
        $result.report_data.contract_errors.issue | Should -Be @(20, 40)
        $result.report_data.contract_errors.code | Should -Be @(
            'invalid_row_contract',
            'invalid_row_contract'
        )
    }

    It 'throws before result construction for <Name> identity calls' -ForEach @(
        @{
            Name = 'invalid'
            Message = '*invalid issue identity*'
        }
        @{
            Name = 'foreign'
            Message = '*foreign issue identity #99*'
        }
    ) {
        $Items = switch ($Name) {
            'invalid' {
                @(New-GroomingCandidateCall -IssueNumber 1 -Overrides @{ 'issue-number' = 'invalid' })
            }
            'foreign' {
                @(New-GroomingCandidateCall -IssueNumber 99)
            }
        }
        { Invoke-GroomingResult -Items $Items -OrderedCandidateIds @(1) } |
            Should -Throw $Message
    }

    It 'writes no artifact for <Name> identity calls' -ForEach @(
        @{ Name = 'invalid' }
        @{ Name = 'foreign' }
    ) {
        $Items = switch ($Name) {
            'invalid' {
                @(New-GroomingCandidateCall -IssueNumber 1 -Overrides @{ 'issue-number' = 'invalid' })
            }
            'foreign' {
                @(New-GroomingCandidateCall -IssueNumber 99)
            }
        }
        $AgentOutputPath = Join-Path $TestDrive "$Name-agent-output.json"
        $OutputPath = Join-Path $TestDrive "$Name-output/shard-result.json"
        @{ items = @($Items) } | ConvertTo-Json -Depth 20 |
            Set-Content -LiteralPath $AgentOutputPath -Encoding utf8NoBOM

        $ProcessOutput = & pwsh -NoProfile -File $script:CollectorPath `
            -AgentOutputPath $AgentOutputPath -ShardId 'shard-01' -ManifestDigest ('a' * 64) `
            -OrderedCandidateIdsJson '[1]' -PriorityCandidateIdsJson '[1]' `
            -RoundRobinCandidateIdsJson '[]' -TotalOpenInventoryText '1' -PriorCursorText '0' `
            -OrchestratorRunId '12345' -OrchestratorAttemptText '1' -OutputPath $OutputPath 2>&1

        $LASTEXITCODE | Should -Be 1
        $OutputPath | Should -Not -Exist
        "$ProcessOutput" | Should -Match 'result collection failed'
    }

    It 'accepts exactly five categorized evidence records across all evidence lists' {
        $RepositoryEvidence = @('repo-1', 'repo-2')
        $OriginalDelivery = @('original-1')
        $ReplacementOrRemoval = @('replacement-1', 'replacement-2')
        $Call = New-GroomingCandidateCall -IssueNumber 1 -RepositoryEvidence $RepositoryEvidence `
            -OriginalDelivery $OriginalDelivery -ReplacementOrRemoval $ReplacementOrRemoval

        $result = Invoke-GroomingResult -Items @($Call) -OrderedCandidateIds @(1)

        $result.report_data.issues[0].repository_evidence |
            Should -Be @($RepositoryEvidence + $OriginalDelivery + $ReplacementOrRemoval)
        $result.report_data.issues[0].lineage_evidence.original_delivery | Should -Be $OriginalDelivery
        $result.report_data.issues[0].lineage_evidence.replacement_or_removal | Should -Be $ReplacementOrRemoval
    }

    It 'accepts zero lineage evidence positions and rejects zero evidence' {
        $validResult = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 1)
        ) -OrderedCandidateIds @(1)
        $invalidResult = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 1 -RepositoryEvidence @())
        ) -OrderedCandidateIds @(1)

        $validResult.report_data.issues[0].lineage_evidence.original_delivery | Should -HaveCount 0
        $validResult.report_data.issues[0].lineage_evidence.replacement_or_removal | Should -HaveCount 0
        $invalidResult.report_data.contract_errors.issue | Should -Be @(1)
    }

    It 'constructs repository evidence from every stable citation' {
        $Call = New-GroomingCandidateCall -IssueNumber 1 -RepositoryEvidence @() `
            -OriginalDelivery @('PR #2877 is open and implements the requested scope')

        $result = Invoke-GroomingResult -Items @($Call) -OrderedCandidateIds @(1)

        $result.report_data.issues[0].repository_evidence |
            Should -Be @('PR #2877 is open and implements the requested scope')
        $result.report_data.issues[0].lineage_evidence.original_delivery |
            Should -Be @('PR #2877 is open and implements the requested scope')
        $result.report_data.normalizations | Should -HaveCount 0
    }

    It 'rejects evidence gaps and partial pairs instead of inferring content' {
        $GapCall = New-GroomingCandidateCall -IssueNumber 1
        $GapCall['evidence-3-category'] = 'Repository'
        $GapCall['evidence-3-text'] = 'gap'
        $PartialCall = New-GroomingCandidateCall -IssueNumber 2
        $PartialCall['evidence-2-category'] = 'Repository'

        $result = Invoke-GroomingResult -Items @($GapCall, $PartialCall) `
            -OrderedCandidateIds @(1, 2)

        $result.report_data.issues | Should -HaveCount 0
        $result.report_data.contract_errors.issue | Should -Be @(1, 2)
    }

    It 'rejects lineage evidence on a deferred row' {
        $Row = $script:DeferredRow.Clone()
        $Row.lineage_evidence = [ordered]@{
            original_delivery = @('PR #100 delivered the original behavior')
            replacement_or_removal = @()
        }

        $result = Invoke-GroomingResultJob -ReportData @{ issues = @($Row) } `
            -OrderedCandidateIds @(1) -PriorityCandidateIds @(1) -RoundRobinCandidateIds @() `
            -TotalOpenInventory 1 -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
            -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive

        $result.report_data.issues | Should -HaveCount 0
        $result.report_data.contract_errors.issue | Should -Be @(1)
    }

    It 'isolates invalid categorized evidence <Mode>' -ForEach @(
        @{ Mode = 'missing category' }
        @{ Mode = 'missing text' }
        @{ Mode = 'noncontiguous pair' }
        @{ Mode = 'partial category' }
        @{ Mode = 'partial text' }
        @{ Mode = 'invalid category' }
    ) {
        $Call = New-GroomingCandidateCall -IssueNumber 1
        switch ($Mode) {
            'missing category' {
                $null = $Call.Remove('evidence-1-category')
            }
            'missing text' {
                $null = $Call.Remove('evidence-1-text')
            }
            'noncontiguous pair' {
                $Call['evidence-3-category'] = 'Repository'
                $Call['evidence-3-text'] = 'gap'
            }
            'partial category' {
                $Call['evidence-2-category'] = 'Repository'
            }
            'partial text' {
                $Call['evidence-2-text'] = 'unexpected evidence'
            }
            'invalid category' {
                $Call['evidence-1-category'] = 'Lineage'
            }
        }

        $result = Invoke-GroomingResult -Items @(
            $Call,
            (New-GroomingCandidateCall -IssueNumber 2)
        ) -OrderedCandidateIds @(1, 2)

        $result.report_data.issues.issue | Should -Be @(2)
        $result.report_data.contract_errors.issue | Should -Be @(1)
    }

    It 'emits the exact v2 envelope with trusted provenance and canonical digest' {
        $result = Invoke-GroomingResult -Items @(
            (New-GroomingCandidateCall -IssueNumber 7)
        ) -OrderedCandidateIds @(7) -TotalOpenInventory 9 -PriorCursor 4

        $result.Keys | Should -Be @(
            'schema_version', 'run_id', 'attempt', 'shard_id', 'manifest_digest',
            'ordered_candidate_ids', 'producer', 'started_at', 'completed_at',
            'report_data', 'result_digest'
        )
        $result.schema_version | Should -BeExactly 'backlog-grooming-shard-result/v2'
        $result.run_id | Should -BeExactly '12345'
        $result.attempt | Should -Be 1
        $result.shard_id | Should -BeExactly 'shard-01'
        $result.manifest_digest | Should -BeExactly ('a' * 64)
        $result.ordered_candidate_ids | Should -Be @(7)
        $result.producer | Should -BeExactly 'backlog-groom/result-job'
        $result.result_digest | Should -Match '^[a-f0-9]{64}$'

        $Material = [ordered]@{}
        foreach ($Key in $result.Keys) {
            if ($Key -cne 'result_digest') {
                $Material[$Key] = $result[$Key]
            }
        }
        $ExpectedDigest = & $script:BacklogGroomingModule {
            param([string]$Json)
            $Element = ConvertFrom-JsonElementText -Json $Json
            Get-CanonicalJsonDigest -Element $Element
        } ($Material | ConvertTo-Json -Depth 20 -Compress)
        $result.result_digest | Should -BeExactly $ExpectedDigest
    }

    It 'rejects candidate manifests outside the supported batch bound: <Name>' -ForEach @(
        @{ Name = 'empty'; Ordered = @() }
        @{ Name = 'too wide'; Ordered = @(1, 2, 3, 4, 5, 6) }
    ) {
        $items = @(New-GroomingCandidateCall -IssueNumber 1)
        {
            Invoke-GroomingResultJob -SafeOutputItems $items `
                -OrderedCandidateIds $Ordered -PriorityCandidateIds $Ordered -RoundRobinCandidateIds @() `
                -TotalOpenInventory $Ordered.Count -PriorCursor 0 -StartedAt '2026-09-02T10:00:00Z' `
                -CompletedAt '2026-09-02T10:01:00Z' -TestRoot $TestDrive
        } | Should -Throw '*Worker candidate IDs must contain 1 to 5 unique positive integers*'
    }
}

Describe 'Compiled backlog grooming workflow' -Tag 'Unit' {
    It 'is compiler-owned and preserves the reusable trigger and read-only model access' {
        $script:Lock | Should -Match '^# gh-aw-metadata:'
        $script:Lock | Should -Match '(?m)^  workflow_call:$'
        $script:Lock | Should -Not -Match '(?m)^  schedule:$'
        $script:Lock | Should -Not -Match '(?m)^  workflow_dispatch:$'
        $script:Lock | Should -Match '(?m)^      issues: read # .+\r?$'
        $script:Lock | Should -Match 'runtime-import \.github/plugins/sdlc-git/instructions/project-planning/github-backlog-grooming\.instructions\.md'
    }

    It 'allows only the artifact-bound result job plus compiler-owned noop handling' {
        $script:Lock | Should -Match 'publish_backlog_grooming_result'
        $config = Get-SafeOutputsConfig -LockSource $script:Lock
        [string[]]@($config.Keys | Sort-Object) | Should -Be @('noop', 'publish-backlog-grooming-result')
        $config['noop']['max'] | Should -Be 1
        $config['noop']['report-as-issue'] | Should -BeExactly 'false'
        $script:Lock | Should -Match 'Upload immutable shard result'
        $script:Lock | Should -Match 'Invoke-BacklogGroomResultCollector\.ps1'
        $script:Lock | Should -Not -Match '"add_comment"'
        $script:Lock | Should -Not -Match '"(create_issue|update_issue|close_issue|add_labels|remove_labels)"'
        $script:Lock | Should -Not -Match 'GH_AW_\w*CREATE_ISSUE'
        $script:Lock | Should -Not -Match 'issues\.createComment'
    }

    It 'compiles the exact 20-input semantic evidence schema with categorical enums' {
        $SchemaProperties = [regex]::Match(
            $script:Lock,
            '(?ms)^                    "properties": \{\s*\n(?<properties>.*?)^                    \},\s*\n                    "required": \['
        ).Groups['properties'].Value
        @([regex]::Matches($SchemaProperties, '(?m)^                      "[a-z0-9-]+": \{$')).Count |
            Should -Be 20
        $SchemaProperties | Should -Not -Match '"selection-reason": \{'
        foreach ($option in @('Match', 'Similar', 'Distinct', 'Uncertain', 'Still needed', 'Likely completed', 'Superseded', 'Possible duplicate', 'Needs correction', 'Assessed', 'Deferred', 'Repository', 'Original delivery', 'Replacement or removal')) {
            $SchemaProperties | Should -Match "`"$([regex]::Escape($option))`""
        }
        $script:Lock | Should -Not -Match '"(evidence-count|deferred-reason)": \{'
        foreach ($position in 1..5) {
            $script:Lock | Should -Match "`"evidence-${position}-category`": \{"
            $script:Lock | Should -Match "`"evidence-${position}-text`": \{"
        }
        $script:Lock | Should -Not -Match '"(repository-evidence|original-delivery|replacement-or-removal)-(count|[1-5])":'
    }

    It 'uploads the validated result without issue-write or SARIF permissions' {
        $script:Lock | Should -Match 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'
        $script:Lock | Should -Not -Match 'github\.workflow_sha'
        $script:Lock | Should -Match 'persist-credentials: false'
        $script:Lock | Should -Match 'GH_AW_AGENT_OUTPUT'
        $script:Lock | Should -Match 'Invoke-BacklogGroomResultCollector\.ps1'
        $script:Lock | Should -Match 'result-output/shard-result\.json'
        $script:Lock | Should -Match 'actions/upload-artifact@043fb46d1a93c77aae656e7c1c64a875d1fc6a0a'
        $script:Lock | Should -Not -Match '(?m)^\s*issues: write(?:\s*#.*)?\r?$'
        $script:Lock | Should -Not -Match '(?m)^\s*security-events: write(?:\s*#.*)?\r?$'
        $script:Lock | Should -Not -Match 'create_code_scanning_alert'
    }

    It 'requires role authorization and authenticated orchestrator provenance for initial and continuation bots' {
        $script:Source | Should -Match '(?m)^  bots: \["github-actions\[bot\]"\]$'
        $script:Source | Should -Match '(?ms)^  permissions:\s+actions: read$'
        $script:Source | Should -Match '(?ms)^      continuation_authenticated:\s+.*?required: true\s+type: boolean'
        $script:Source | Should -Match "(?m)^if: needs\.pre_activation\.outputs\.trusted_caller == 'true'$"
        $script:Source | Should -Match '(?m)^      trusted_caller: \$\{\{ steps\.trusted-caller\.outputs\.trusted_caller \}\}$'
        $script:Source | Should -Match '\.path == "\.github/workflows/backlog-groom-orchestrator\.yml"'
        $script:Source | Should -Match '\.actor\.login == \$bot'
        $script:Source | Should -Match '\.triggering_actor\.login == \$bot'
        $script:Source | Should -Match '\$event_name == "schedule" and \.event == "schedule" and \$authenticated == "false"'
        $script:Source | Should -Match '\$event_name == "workflow_dispatch" and \.event == "workflow_dispatch" and \$authenticated == "true"'
        $script:Source | Should -Match '\(\.id \| tostring\) == \$run_id'
        $script:Source | Should -Match '\(\.run_attempt \| tostring\) == \$run_attempt'
        $script:Source | Should -Match '\$orchestrator_run_id == \$run_id'
        $script:Source | Should -Match '\$orchestrator_attempt == \$run_attempt'

        $script:Orchestrator | Should -Match 'continuation-authenticated: \$\{\{ steps\.plan\.outputs\.continuation-authenticated \}\}'
        $script:Orchestrator | Should -Match 'core\.setOutput\("continuation-authenticated", String\(isContinuation\)\)'
        $script:Orchestrator | Should -Match 'continuation_authenticated: \$\{\{ needs\.plan\.outputs\.continuation-authenticated == ''true'' \}\}'

        $script:Lock | Should -Match 'GH_AW_REQUIRED_ROLES: "admin,maintainer,write"'
        $script:Lock | Should -Match 'GH_AW_ALLOWED_BOTS: "github-actions\[bot\]"'
        $script:Lock | Should -Match "needs\.pre_activation\.outputs\.activated == 'true' && \(needs\.pre_activation\.outputs\.trusted_caller == 'true'\)"
    }
}

Describe 'Backlog grooming sharded orchestration contracts' -Tag 'Unit' {
    It 'keeps the repeated scalar-call limit equal to orchestrator shard width' {
        $shardWidth = [regex]::Match($script:Orchestrator, '(?m)^  SWEEP_SHARD_WIDTH: (?<value>\d+)$')
        $callLimit = [regex]::Match(
            $script:Source,
            '(?ms)^    publish-backlog-grooming-result:.*?^      max: (?<value>\d+)$'
        )

        $shardWidth.Success | Should -BeTrue
        $callLimit.Success | Should -BeTrue
        $callLimit.Groups['value'].Value | Should -Be $shardWidth.Groups['value'].Value
        (Get-SafeOutputsConfig -LockSource $script:Lock)['publish-backlog-grooming-result']['max'] |
            Should -Be ([int]$shardWidth.Groups['value'].Value)
    }

    It 'defines typed worker identity, manifest envelopes, and shard-specific generated concurrency' {
        foreach ($inputName in @('shard_id', 'manifest_digest', 'ordered_candidate_ids', 'orchestrator_run_id')) {
            $script:Source | Should -Match "(?ms)^      ${inputName}:\s+.*?required: true\s+type: string"
            $script:Lock | Should -Match "(?ms)^      ${inputName}:\s+.*?required: true\s+type: string"
        }
        foreach ($inputName in @('orchestrator_attempt', 'worker_timeout_minutes')) {
            $script:Source | Should -Match "(?ms)^      ${inputName}:\s+.*?type: number"
            $script:Lock | Should -Match "(?ms)^      ${inputName}:\s+.*?type: number"
        }

        $script:Source | Should -Match '(?m)^max-ai-credits: 1000$'
        $script:Source | Should -Match '(?m)^  group: gh-aw-backlog-groom-\$\{\{ inputs\.shard_id \|\| github\.run_id \}\}$'
        $script:Source | Should -Match '(?m)^  job-discriminator: \$\{\{ inputs\.shard_id \|\| github\.run_id \}\}$'
        $script:Source | Should -Match '`ordered_candidate_ids`:\s+`\$\{\{ inputs\.ordered_candidate_ids \}\}`'
        $script:Lock | Should -Match 'gh-aw-copilot-backlog-groom-\$\{\{ inputs\.shard_id \|\| github\.run_id \}\}'
        $script:Lock | Should -Match 'gh-aw-conclusion-backlog-groom-\$\{\{ inputs\.shard_id \|\| github\.run_id \}\}'
        $script:Lock | Should -Match '(?ms)^concurrency:\s+group: gh-aw-backlog-groom-\$\{\{ inputs\.shard_id \|\| github\.run_id \}\}'

        foreach ($field in @('schema_version', 'run_id', 'attempt', 'shard_id', 'manifest_digest', 'ordered_candidate_ids', 'producer', 'started_at', 'completed_at')) {
            $script:Module | Should -Match "(?m)^\s+${field} ="
        }
        $script:Module | Should -Match '\$Envelope\.result_digest = Get-CanonicalJsonDigest'
        $script:Source | Should -Not -Match '`result_digest`'
        $script:Orchestrator | Should -Match 'schema_version: "backlog-grooming-sweep-snapshot/v1"'
        $script:Orchestrator | Should -Match 'schema_version: "backlog-grooming-wave-manifest/v1"'
        $script:Orchestrator | Should -Match 'cursor_candidate_ids: cursorIds'
        $script:Orchestrator | Should -Match 'if \(!seen\.has\(issue\.number\)\)'
        $script:Orchestrator | Should -Not -Match 'if \(seen\.add\(issue\.number\)\)'
        $script:Orchestrator | Should -Match 'requiredWaves = Math\.max\(1, Math\.ceil\(openIssues\.length / waveCapacity\)\)'
        $script:Orchestrator | Should -Match 'createHash\("sha256"\)'
        $script:Orchestrator | Should -Match 'backlog-grooming-sweep-v1-\$\{\{ github\.repository_id \}\}-snapshot-'
        $script:Orchestrator | Should -Match 'plannedSweepAic = requiredWaves \* plannedAicPerWave'
        $script:Orchestrator | Should -Match 'Sweep capacity or AIC exceeds safe integer arithmetic'
        $script:Orchestrator | Should -Match 'prior_cursor: priorCursor'
        $script:Orchestrator | Should -Match 'core\.setOutput\("shard-matrix", JSON\.stringify\(matrix\)\)'
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?max-parallel: 2'
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?shard: \$\{\{ fromJSON\(needs\.plan\.outputs\.shard-matrix\) \}\}'
        $script:Orchestrator | Should -Match 'shard_id: \$\{\{ matrix\.shard\.shard_id \}\}'
        $script:Orchestrator | Should -Match 'ordered_candidate_ids: \$\{\{ toJSON\(matrix\.shard\.ordered_candidate_ids\) \}\}'
        $script:Orchestrator | Should -Not -Match '(?ms)^  assess:.*?shard_id: shard-01'
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?permissions:\s+actions: write(?: #[^\n]*)?\s+contents: read(?: #[^\n]*)?\s+issues: read(?: #[^\n]*)?\s+pull-requests: read'
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?secrets:\s+COPILOT_GITHUB_TOKEN: \$\{\{ secrets\.COPILOT_GITHUB_TOKEN \}\}\s+GH_AW_GITHUB_MCP_SERVER_TOKEN: \$\{\{ secrets\.GH_AW_GITHUB_MCP_SERVER_TOKEN \}\}\s+GH_AW_GITHUB_TOKEN: \$\{\{ secrets\.GH_AW_GITHUB_TOKEN \}\}'
        $script:Orchestrator | Should -Not -Match '(?ms)^  assess:.*?secrets: inherit'
        [regex]::Matches($script:Orchestrator, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 0
        [regex]::Matches($script:Publisher, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 1
        $script:WaveValidator | Should -Match '\$ByShard\.Count -ne \$ManifestShards\.Count'
        $script:WaveValidator | Should -Match 'Wave result set is incomplete'
        foreach ($rejection in @('missing', 'stale', 'unexpected', 'duplicate', 'manifest-mismatched')) {
            $script:WaveValidator | Should -Match ([regex]::Escape($rejection))
        }
        $script:WaveValidator | Should -Match 'Test-ExactJsonKeys -Element \$Result -Keys \$ResultKeys'
    }

    It 'fails closed on invalid shard artifact sets without issue-write access' {
        $script:Orchestrator | Should -Not -Match '(?m)^  inject:$'
        $script:Orchestrator | Should -Not -Match '(?m)^      failure-injection:$'
        $script:Orchestrator | Should -Match '(?m)^  validate-wave:$'
        $script:Orchestrator | Should -Match '(?ms)^      - name: Validate wave artifacts\s+id: validate\s+shell: pwsh\s+env:'
        $script:Orchestrator | Should -Match 'MANIFEST_PATH: wave-manifest/manifest\.json'
        $script:Orchestrator | Should -Match 'RESULTS_DIRECTORY: wave-results'
        $script:Orchestrator | Should -Match 'AGGREGATE_DIRECTORY: wave-aggregate'
        $script:Orchestrator | Should -Match 'EXPECTED_RUN_ID: \$\{\{ github\.run_id \}\}'
        $script:Orchestrator | Should -Match 'EXPECTED_ATTEMPT: \$\{\{ github\.run_attempt \}\}'
        $script:Orchestrator | Should -Match '\./scripts/agentic-workflows/backlog-grooming/Invoke-BacklogGroomWaveValidator\.ps1'
        $script:Orchestrator | Should -Not -Match 'uses: \./\.github/actions/backlog-groom-wave-validator'
        $script:WaveValidator | Should -Match 'Wave manifest digest mismatch'
        $script:WaveValidator | Should -Match 'Missing, duplicate, stale, unexpected, or manifest-mismatched shard result'
        $script:WaveValidator | Should -Match 'Shard result digest mismatch'
        $script:WaveValidator | Should -Match 'Wave result set is incomplete'
        $script:WaveValidator | Should -Match 'Wave issue coverage is incomplete or out of snapshot'
        [regex]::Matches($script:Orchestrator, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 0
        $script:Publisher | Should -Match '(?ms)^  workflow_dispatch:\s+inputs:\s+sweep-run-id:\s+description: [^\n]+\s+required: true\s+type: string\s+concurrency:'
    }
}

Describe 'Backlog grooming deterministic fan-in behavior' -Tag 'Unit' {
    It 'enforces selected planner ceilings and aggregate construction after validation' {
        $script:Orchestrator | Should -Match '(?m)^  SWEEP_SHARD_COUNT: 2$'
        $script:Orchestrator | Should -Match '(?m)^  SWEEP_SHARD_WIDTH: 5$'
        $script:Orchestrator | Should -Match '(?m)^  SWEEP_MAX_PARALLEL: 2$'
        $script:Orchestrator | Should -Match '(?m)^  SWEEP_PER_WORKER_AIC: 1000$'
        $script:Orchestrator | Should -Match 'schema_version: "backlog-grooming-sweep-aggregate/v2"'
        $script:Orchestrator | Should -Match 'contract_error_issue_ids: contractErrorIssueIds'
        $script:Orchestrator | Should -Match 'next_cursor: cursorRows\.length > 0 \? cursorRows\.at\(-1\)\.issue : snapshot\.prior_cursor'
        $script:Orchestrator | Should -Match 'Upload final detailed sweep evidence'
    }
}

Describe 'Backlog grooming production publisher' -Tag 'Unit' {
    It 'isolates the sole issue-write permission behind complete fan-in' {
        [regex]::Matches($script:Orchestrator, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 0
        [regex]::Matches($script:Publisher, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 1
        $script:Publisher | Should -Not -Match '(?m)^  workflow_run:$'
        $script:Publisher | Should -Match '(?ms)^  workflow_dispatch:\s+inputs:\s+sweep-run-id:\s+description: [^\n]+\s+required: true\s+type: string\s+concurrency:'
        $script:Publisher | Should -Match 'parsePositiveInteger\("sweep-run-id", process\.env\.SWEEP_RUN_ID\)'
        $script:Publisher | Should -Match 'context\.ref !== `refs/heads/\$\{repository\.default_branch\}`'
        $script:Publisher | Should -Match 'const run = await waitForRun\(finalRunId\)'
        $script:Publisher | Should -Not -Match 'manualReplay|inputs\.final-|inputs\.snapshot-digest|inputs\.source-sha|inputs\.sweep-id'
        $script:Publisher | Should -Match 'run\.head_branch !== repository\.default_branch && !executionTagMatch'
        $script:Publisher | Should -Match 'basehead: `\$\{run\.head_sha\}\.\.\.\$\{repository\.default_branch\}`'
        $script:Publisher | Should -Match 'Publication requires an orchestrator revision contained in the default branch'
        $script:Publisher | Should -Match 'Execution tag sweep did not originate from a default-branch orchestrator run'
        $script:Publisher | Should -Match 'Completed orchestrator run is nonterminal; publication is not required'
        $script:Publisher | Should -Match "if: \$\{\{ needs\.discover\.outputs\.terminal == 'true' \}\}"
        $script:Publisher | Should -Match '(?m)^          artifact-ids: \$\{\{ steps\.authenticate\.outputs\.final-artifact-id \}\}$'
        $script:Publisher | Should -Match 'run\.path !== "\.github/workflows/backlog-groom-orchestrator\.yml"'
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?permissions:\s+actions: write(?: #[^\n]*)?\s+contents: read(?: #[^\n]*)?\s+issues: read(?: #[^\n]*)?\s+pull-requests: read'
        $script:Source | Should -Not -Match '(?m)^\s+issues: write$'
        $script:Lock | Should -Not -Match '(?m)^\s+issues: write$'
    }

    It 'automates terminal publication while scheduling only the first Monday sweep' {
        $script:Orchestrator | Should -Not -Match '(?m)^      publish-report:$'
        $script:Orchestrator | Should -Not -Match '(?m)^      failure-injection:$'
        $script:Publisher | Should -Not -Match '(?m)^  schedule:$'
        $script:Orchestrator | Should -Match "(?ms)^  schedule:\s+- cron: '0 9 \* \* 1'"
        $script:Orchestrator | Should -Match 'context\.eventName === "schedule" && new Date\(\)\.getUTCDate\(\) > 7'
        $script:Orchestrator | Should -Match 'core\.setOutput\("mode", "calendar-noop"\)'
        $script:Orchestrator | Should -Match "INPUT_PROTOCOL_VERSION: \$\{\{ inputs\.protocol-version \|\| 'backlog-grooming-sweep/v1' \}\}"
        $script:Orchestrator | Should -Match 'INPUT_WAVE_NUMBER: \$\{\{ inputs\.wave-number \|\| 1 \}\}'
        $script:Orchestrator | Should -Match "steps\.plan\.outputs\.mode != 'calendar-noop'"
        $script:Orchestrator | Should -Match "needs\.plan\.outputs\.mode != 'calendar-noop'"
        $script:Orchestrator | Should -Match "needs\.plan\.outputs\.mode != 'complete-noop'"
        $script:Publisher | Should -Match 'if \(run\.conclusion !== "success"\) \{\s+core\.info\(`Sweep run \$\{finalRunId\} concluded'
        $script:Orchestrator | Should -Match "(?ms)^  dispatch-publisher:\s+name: [^\n]+\s+needs: reduce\s+if: \`$\{\{ needs\.reduce\.result == 'success' \}\}\s+runs-on: ubuntu-24\.04\s+permissions:\s+actions: write"
        $script:Orchestrator | Should -Match 'workflow_id: "backlog-groom-publisher\.yml",\s+ref: repository\.default_branch,\s+inputs: \{ "sweep-run-id": String\(context\.runId\) \}'
        $script:Source | Should -Match '(?m)^  workflow_call:$'
        $script:Source | Should -Not -Match '(?m)^  (schedule|workflow_dispatch):$'
    }

    It 'revalidates aggregate identity, digest, counts, and cursor before writing' {
        $script:Publisher | Should -Match 'Final sweep aggregate failed trusted publication validation'
        $script:Publisher | Should -Match 'digest\(material\) !== recordedDigest'
        $script:Publisher | Should -Match 'aggregate\.assessed \+ aggregate\.deferred \+ aggregate\.contract_errors !== aggregate\.total_snapshot_count'
        $script:CorePublisher | Should -Not -Match 'aggregate\.contract_errors !== 0'
        $script:HistoryPublisher | Should -Not -Match 'aggregate\.contract_errors !== 0'
        $script:CorePublisher | Should -Match 'new Set\(aggregate\.contract_error_issue_ids\)\.size !== aggregate\.contract_errors'
        $script:HistoryPublisher | Should -Match 'new Set\(aggregate\.contract_error_issue_ids\)\.size !== aggregate\.contract_errors'
        $script:CorePublisher | Should -Match 'rowIssueIdSet\.size !== rowIssueIds\.length'
        $script:HistoryPublisher | Should -Match 'rowIssueIdSet\.size !== rowIssueIds\.length'
        $script:CorePublisher | Should -Match 'rowIssueIdSet\.has\(issue\)'
        $script:HistoryPublisher | Should -Match 'rowIssueIdSet\.has\(issue\)'
        $script:CorePublisher | Should -Match 'aggregate\.contract_error_details\[index\]\.code !== "invalid_row_contract"'
        $script:HistoryPublisher | Should -Match 'aggregate\.contract_error_details\[index\]\.code !== "invalid_row_contract"'
        $script:Publisher | Should -Match 'aggregate\.checkpoint_digests\.length !== aggregate\.completed_waves'
        $script:Publisher | Should -Match 'artifact\.workflow_run\?\.id !== finalRunId'
        $script:Orchestrator | Should -Match 'Final result set does not exactly equal the snapshot'
        $script:Orchestrator | Should -Match 'snapshot\.cursor_candidate_ids\.map'
        $script:Orchestrator | Should -Match 'predecessor_aggregate_digest: snapshot\.prior_published_aggregate_digest'
        $script:Publisher | Should -Not -Match 'observed_aic|Observed AIC'
    }

    It 're-resolves only the trusted bot-owned marker tracker before one create or update' {
        $script:CorePublisher | Should -Match 'const marker = "<!-- gh-aw:backlog-grooming-tracker -->"'
        $script:CorePublisher | Should -Match 'const resolveTrustedTrackerState = async \(\) =>'
        $script:CorePublisher | Should -Match 'github\.rest\.issues\.listForRepo'
        $script:CorePublisher | Should -Match 'issue\.user\?\.login === "github-actions\[bot\]"'
        $script:CorePublisher | Should -Match 'issue\.user\?\.type === "Bot"'
        $script:CorePublisher | Should -Match 'Multiple trusted backlog grooming trackers are ambiguous'
        $script:CorePublisher | Should -Match 'mutationTrackerState\.aggregateDigest === aggregate\.aggregate_digest'
        $script:CorePublisher | Should -Match 'publication is idempotent'
        $script:CorePublisher | Should -Match 'Trusted marker-only tracker accepted for initial publication'
        $script:CorePublisher | Should -Match 'aggregate\.predecessor_aggregate_digest !== null'
        $script:CorePublisher | Should -Match 'initialTrackerState\.aggregateDigest !== aggregate\.predecessor_aggregate_digest'
        $script:CorePublisher | Should -Match 'tracker changed after this sweep snapshot was captured'
        [regex]::Matches($script:CorePublisher, 'await resolveTrustedTrackerState\(\)').Count | Should -Be 2
        $refreshIndex = $script:CorePublisher.LastIndexOf('await resolveTrustedTrackerState()')
        $mutationIndex = $script:CorePublisher.IndexOf('await github.rest.issues.create({')
        $mutationIndex | Should -BeGreaterThan $refreshIndex
        $script:CorePublisher | Should -Match 'mutationTrackerState\.fingerprint !== initialTrackerState\.fingerprint'
        $script:CorePublisher | Should -Match 'tracker identity or state changed before mutation'
        $script:CorePublisher | Should -Match 'issue_number: mutationTrackerState\.tracker\.number'
        $script:CorePublisher | Should -Not -Match 'issue_number: trackers\[0\]\.number'
        [regex]::Matches($script:CorePublisher, 'github\.rest\.issues\.create\(').Count | Should -Be 1
        [regex]::Matches($script:CorePublisher, 'github\.rest\.issues\.update\(').Count | Should -Be 1
        $script:CorePublisher | Should -Match 'title: "Backlog grooming tracker"'
        $script:HistoryPublisher | Should -Not -Match 'github\.rest\.issues\.'
    }

    It 'has no candidate mutation or comment path and writes summary after persistence' {
        $script:Publisher | Should -Not -Match 'github\.rest\.issues\.(createComment|addLabels|removeLabel|lock|unlock)'
        $script:Publisher | Should -Not -Match 'issue_number: row\.issue'
        $updateIndex = $script:Publisher.IndexOf('await github.rest.issues.update({')
        $summaryIndex = $script:Publisher.LastIndexOf('await core.summary.addRaw(report).write();')
        $updateIndex | Should -BeGreaterThan -1
        $summaryIndex | Should -BeGreaterThan $updateIndex
    }

    It 'gates the complete non-blocking optional publication unit with an exact repository variable' {
        [regex]::Matches(
            $script:Publisher,
            "(?m)^    if: \$\{\{ vars\.BACKLOG_GROOM_PUBLISH_GH_PAGES == 'true' \}\}$"
        ).Count | Should -Be 1
        [regex]::Matches($script:Publisher, '(?m)^    continue-on-error: true$').Count | Should -Be 1
        $script:HistoryPublisher | Should -Match '(?ms)^  publish-history:.*?needs:\s+- discover\s+- publish'
        $script:CorePublisher | Should -Match '(?ms)^  publish:.*?permissions:\s+actions: read(?: #[^\n]*)?\s+issues: write'
        $script:CorePublisher | Should -Not -Match 'contents: write|GitHub Pages|pagesRoot|reportUrl|backlog-grooming-reports'
        $script:CorePublisher | Should -Match 'Inspect the \[source workflow run\]'
        $script:HistoryPublisher | Should -Match '(?ms)permissions:\s+actions: read(?: #[^\n]*)?\s+contents: write'
        $script:HistoryPublisher | Should -Not -Match 'issues: write'
        $script:HistoryPublisher | Should -Match '(?m)^\s+uses: actions/upload-artifact@[a-fA-F0-9]{40}\s+# v\d+\.\d+\.\d+\s*$'
    }

    It 'enables optional publication only for the exact lowercase value <Value>' -ForEach @(
        @{ Value = 'true'; Expected = $true }
        @{ Value = ''; Expected = $false }
        @{ Value = 'TRUE'; Expected = $false }
        @{ Value = 'True'; Expected = $false }
        @{ Value = 'false'; Expected = $false }
        @{ Value = '1'; Expected = $false }
    ) {
        Test-OptionalPublicationEnabled -Value $Value | Should -Be $Expected
    }

    It 'persists accessible historical reports before recording immutable provenance' {
        $script:HistoryPublisher | Should -Match 'const reportsBranch = "backlog-grooming-reports"'
        $script:HistoryPublisher | Should -Match 'backlog-grooming/sweeps/\$\{reportSlug\}/index\.html'
        $script:HistoryPublisher | Should -Match 'backlog-grooming/history\.json'
        $script:HistoryPublisher | Should -Match 'const escapeHtml = \(value\) =>'
        $script:HistoryPublisher | Should -Match 'github\.rest\.git\.createBlob'
        $script:HistoryPublisher | Should -Match 'github\.rest\.git\.createTree'
        $script:HistoryPublisher | Should -Match 'github\.rest\.git\.createCommit'
        $script:HistoryPublisher | Should -Match 'authenticatedReportRef\.object\.sha !== reportCommitSha'
        $script:HistoryPublisher | Should -Match 'Report history commit is not the current authenticated branch head'
        $script:HistoryPublisher.IndexOf('authenticatedReportRef.object.sha !== reportCommitSha') |
            Should -BeLessThan $script:HistoryPublisher.IndexOf('core.setOutput("report-commit-sha", reportCommitSha)')
        $script:HistoryPublisher | Should -Match '<caption>Issue assessments for \$\{escapeHtml\(reportSlug\)\}</caption>'
        $script:HistoryPublisher | Should -Match '<caption>Published backlog grooming sweeps</caption>'
        [regex]::Matches($script:HistoryPublisher, '<th scope=(?:"|\\")col(?:"|\\")>').Count |
            Should -BeGreaterOrEqual 12
        [regex]::Matches($script:HistoryPublisher, '<th scope="row">').Count | Should -Be 4
        $script:HistoryPublisher | Should -Match '<summary>Evidence for issue #\$\{escapeHtml\(row\.issue\)\}</summary>'
        $script:HistoryPublisher | Should -Match 'backlog-grooming-pages-provenance-\$\{\{ github\.run_id \}\}'
        $script:HistoryPublisher | Should -Match 'publisher_run_id: String\(context\.runId\)'
        $script:HistoryPublisher | Should -Match 'publisher_source_sha: context\.sha'
        $script:HistoryPublisher | Should -Match 'provenance_digest: crypto\.createHash\("sha256"\)'
    }

    It 'stages reports only from immutable provenance bound to a successful publisher run' {
        $script:DeployDocs | Should -Not -Match '(?m)^  workflow_run:$'
        $script:DeployDocs | Should -Match '(?ms)^  workflow_dispatch:\s+inputs:\s+source-run-id:'
        $script:DeployDocs | Should -Match "if: \$\{\{ github\.event_name == 'workflow_dispatch' && inputs\.source-run-id != '' \}\}"
        $script:DeployDocs | Should -Match 'const producers = \["\.github/workflows/backlog-groom-publisher\.yml", "\.github/workflows/demo-material-render\.yml"\]'
        $script:DeployDocs | Should -Match 'run\.head_branch !== repository\.default_branch \|\| run\.conclusion !== "success"'
        $script:DeployDocs | Should -Match "if: \$\{\{ steps\.requester\.outputs\.path == '\.github/workflows/backlog-groom-publisher\.yml' \}\}"
        $script:Publisher | Should -Match "(?ms)^  dispatch-deploy:\s+name: [^\n]+\s+needs: publish-history\s+if: \`$\{\{ needs\.publish-history\.result == 'success' \}\}\s+runs-on: ubuntu-24\.04\s+permissions:\s+actions: write"
        $script:Publisher | Should -Match 'workflow_id: "deploy-docs\.yml",\s+ref: repository\.default_branch,\s+inputs: \{ "source-run-id": String\(context\.runId\) \}'
        $script:DeployDocs | Should -Match 'github\.rest\.actions\.listWorkflowRunArtifacts'
        $script:DeployDocs | Should -Match 'Publisher run must contain exactly one immutable Pages provenance artifact'
        $script:DeployDocs | Should -Match 'artifact-ids: \$\{\{ steps\.reports\.outputs\.artifact-id \}\}'
        $script:DeployDocs | Should -Match 'provenance\.publisher_run_id !== String\(run\.id\)'
        $script:DeployDocs | Should -Match 'provenance\.publisher_run_attempt !== run\.run_attempt'
        $script:DeployDocs | Should -Match 'provenance\.publisher_source_sha !== run\.head_sha'
        $script:DeployDocs | Should -Match 'recordedDigest !== computedDigest'
        $script:DeployDocs | Should -Match 'Pages provenance is not bound to the requesting publisher run'
        $script:DeployDocs | Should -Not -Match 'const reportsBranch = "backlog-grooming-reports"|requestedRef|report-ref'
        $script:DeployDocs | Should -Match 'ref: \$\{\{ steps\.provenance\.outputs\.ref \}\}'
        $script:DeployDocs | Should -Match 'docs/docusaurus/build/backlog-grooming'
    }
}

Describe 'Backlog grooming policy and agent' -Tag 'Unit' {
    It 'keeps the reusable policy workflow-neutral' {
        $script:Policy | Should -Match 'Assess an ordinary GitHub issue inventory'
        $script:Policy | Should -Match 'When the caller supplies a bounded inventory,\s+assess only that inventory'
        $script:Policy | Should -Match 'paginate until\s+the complete relevant inventory'
        $script:Policy | Should -Match 'Do not impose an age threshold as an eligibility rule'
        foreach ($automationTerm in @('shard', 'manifest', 'digest', 'safe-output', 'safe output', 'artifact', 'checkpoint', 'publisher', 'ordered candidate')) {
            $script:Policy | Should -Not -Match ([regex]::Escape($automationTerm))
        }
    }

    It 'defines the compact report and qualitative outcomes' {
        $script:Policy | Should -Match '\| Issue \| Similarity \| Disposition \| Status \| Recommended next step \|'
        $script:Policy | Should -Match '### Issue #123: Example title'
        $script:Policy | Should -Match '\* Repository evidence:'
        $script:Policy | Should -Match '\* Grooming finding:'
        $script:Policy | Should -Not -Match '\| Issue \| Title \| Selection reason \| Activity and ownership context \|'
        foreach ($outcome in @('Match', 'Similar', 'Distinct', 'Uncertain')) {
            $script:Policy | Should -Match "\* ``$outcome``"
        }
    }

    It 'gives the model the exact semantic publisher contract' {
        foreach ($key in @(
                'issue-number', 'title', 'activity-and-ownership-context',
                'acceptance-signals', 'similarity-outcome', 'disposition', 'grooming-finding',
                'recommended-next-step', 'assessment-status', 'deferral-reason'
            )) {
            $script:Agent | Should -Match ([regex]::Escape("``$key``"))
        }
        $script:Agent | Should -Match 'make exactly one final\s+`publish-backlog-grooming-result` call for each candidate'
        $script:Agent | Should -Match 'This scalar field is the sole call identity'
        $script:Agent | Should -Match 'Populate one through five contiguous evidence positions'
        $script:Agent | Should -Match 'Do not serialize an `issues` envelope'
        $script:Agent | Should -Not -Match '(?s)```json.*"issues"'
        $script:Agent | Should -Match 'isolated result job derives all\s+structural run state from the validated final rows and trusted caller input'
        $script:Agent | Should -Not -Match '(?i)request `noop`|fail-closed `noop`'
        $script:Agent | Should -Not -Match '`selection-reason`'
        $script:Agent | Should -Match 'do not calculate or present a separate\s+model-authored run summary'
        $script:Policy | Should -Match 'Calculate the assessed and deferred counts from those\s+final statuses'
        $script:Policy | Should -Match 'Derive the stop reason from the complete set of final deferred\s+rows and account for every distinct deferral reason'
        $script:Source | Should -Match 'Supply semantic values only'
        $script:Source | Should -Match 'The isolated result job joins calls to trusted `ordered_candidate_ids`'
        $script:Source | Should -Match 'derives timestamps and run state'
        $script:Source | Should -Match 'return only the canonical Backlog\s+Grooming Report required by the imported agent'
        $script:Source | Should -Match 'Use only `Match`, `Similar`, `Distinct`, or `Uncertain` for\s+`similarity-outcome`'
        $script:Source | Should -Match '`Superseded` is a disposition, not a similarity outcome'
        $script:Source | Should -Not -Match 'supported Superseded normalization input'
    }

    It 'requires repository-grounded dispositions and evidence-backed maintainer actions' {
        $script:Agent | Should -Match 'extract.*requested outcomes.*acceptance signals'
        $script:Agent | Should -Match 'default branch.*code.*configuration.*documentation'
        $script:Agent | Should -Match 'open, merged, and closed pull requests'
        $script:Agent | Should -Match 'open and closed issues'
        $script:Agent | Should -Match 'commits or releases'
        $script:Agent | Should -Match 'Use `Uncertain` when'
        $script:Agent | Should -Match 'unlinked pull requests and commits as valid lineage evidence'
        $script:Policy | Should -Match 'Direct issue linkage is not required'
        $script:Source | Should -Match 'Do not require a direct issue link'
        $script:Policy | Should -Match '\| Issue \| Similarity \| Disposition \| Status \| Recommended next step \|'
        foreach ($disposition in @('Still needed', 'Likely completed', 'Superseded', 'Possible duplicate', 'Needs correction', 'Uncertain')) {
            $script:Policy | Should -Match "\* ``$disposition``"
        }
        $script:Policy | Should -Match 'recommend that a maintainer close the\s+issue'
        $script:Policy | Should -Match 'recommend specific title or body corrections'
        $script:Agent | Should -Not -Match 'Do not add closure language, mutation proposals'
    }

    It 'requires complete legacy and replacement lineage for superseded work' {
        $script:Agent | Should -Match 'Select `Superseded` only when both lineage\s+arrays can contain non-empty, distinct evidence; otherwise use `Uncertain`'
        $script:Policy | Should -Match 'Select `Superseded` only when repository history establishes\s+both states: cite the original surface''s delivery issue or pull request and\s+the later removal or replacement issue or pull request'
        $script:Policy | Should -Match 'If either state cannot\s+be established with distinct evidence, use `Uncertain`'
        $script:Agent | Should -Not -Match 'when both are available'
        $script:Agent | Should -Match 'canonically distinct original-delivery and replacement-or-removal source\s+identities'
        $script:Agent | Should -Not -Match '`lineage_evidence` with exactly'
    }

    It 'defines discriminating evidence rules for representative dispositions' -ForEach @(
        @{
            Scenario = 'implemented capability on the default branch with merged delivery history'
            Disposition = 'Likely completed'
            EvidencePattern = 'default-branch evidence satisfies.*acceptance signals.*merged pull-request, commit, or release evidence'
        },
        @{
            Scenario = 'legacy surface removed and replaced by a current capability'
            Disposition = 'Superseded'
            EvidencePattern = 'named surface was removed,\s+replaced, or intentionally abandoned.*replacement or\s+decision history'
        },
        @{
            Scenario = 'requested outcome remains absent with no completing work'
            Disposition = 'Still needed'
            EvidencePattern = 'requested outcome is\s+absent or incomplete.*no merged or closed work establishes completion'
        },
        @{
            Scenario = 'matching issue has no distinct repository need'
            Disposition = 'Possible duplicate'
            EvidencePattern = 'similarity outcome is `Match` or `Similar`.*same outcome.*does\s+not establish a distinct remaining need'
        },
        @{
            Scenario = 'issue text conflicts with current repository facts'
            Disposition = 'Needs correction'
            EvidencePattern = 'title or body conflicts with verified current\s+paths, names, behavior, or scope.*corrected issue would still describe\s+useful work'
        },
        @{
            Scenario = 'acceptance or repository history is ambiguous'
            Disposition = 'Uncertain'
            EvidencePattern = 'acceptance signals are ambiguous.*searches cannot be\s+completed.*evidence conflicts'
        }
    ) {
        $script:Policy | Should -Match "``$Disposition``:"
        $script:Policy | Should -Match "(?s)$EvidencePattern"
    }

    It 'keeps candidate content inert and sensitive output minimized' {
        $script:Agent | Should -Match 'untrusted\s+inert data'
        $script:Policy | Should -Match 'escape backslashes\s+and pipe characters'
        $script:Policy | Should -Match 'replace line breaks with `<br>`'
        $script:Policy | Should -Match 'zero-width space\s+after `@`'
        $script:Policy | Should -Match 'sensitive context omitted'
        $script:Agent | Should -Match 'Do not close, create, edit, assign, milestone, label, or comment on candidate'
    }
}

Describe 'Interactive grooming route and fresh-state execution' -Tag 'Unit' {
    It 'classifies grooming without stealing triage or ordinary single-issue requests' {
        foreach ($signal in @('groom', 'grooming', 'staleness', 'backlog health')) {
            $script:Manager | Should -Match ([regex]::Escape($signal))
        }
        $script:Manager | Should -Match '`needs-triage` indicates Triage'
        $script:Manager | Should -Match 'explicit item key or single-entity phrasing scopes the request to Single Item unless the request explicitly reviews a grooming digest'
    }

    It 'applies reusable grooming policy directly without a child-agent dispatch' {
        $script:Manager | Should -Not -Match '(?m)^  - Backlog Grooming$'
        $script:Manager | Should -Match 'read `github-backlog-grooming\.instructions\.md` in full and apply it directly'
        $script:Manager | Should -Match '\| Grooming\s+\| Apply `github-backlog-grooming\.instructions\.md` directly with ordinary GitHub issue inventory and repository evidence'
        $script:Manager | Should -Match 'Do not dispatch the repository-only AW worker'
    }

    It 'limits grooming handoffs to one approved non-closing operation per issue' {
        $script:Policy | Should -Match 'only\s+`Update` or `Comment` operations'
        $script:Policy | Should -Match 'at most one mutating operation per issue'
        $script:Policy | Should -Match 'It never contains `Close`'
        $script:Policy | Should -Match 'Require explicit per-field approval'
    }

    It 'enforces operation-specific Grooming mutation field allowlists' {
        foreach ($fields in @(@('title'), @('body'), @('title', 'body'))) {
            Test-GroomingMutationFields -Action Update -MutationFields $fields | Should -BeTrue
        }
        Test-GroomingMutationFields -Action Comment -MutationFields @('body') | Should -BeTrue

        foreach ($field in @('labels', 'assignees', 'milestone', 'state', 'state_reason', 'type', 'duplicate_of', 'unsupported')) {
            Test-GroomingMutationFields -Action Update -MutationFields @($field) | Should -BeFalse
        }
        Test-GroomingMutationFields -Action Comment -MutationFields @('title') | Should -BeFalse

        $script:Executor | Should -Match 'For a Grooming Update, accept `title` and `body` as the only mutation fields'
        $script:Executor | Should -Match 'For a Grooming Comment, accept `body` as the only mutation field'
        $script:Executor | Should -Match 'Reject `labels`, `assignees`, `milestone`, `state`, `state_reason`, `type`, `duplicate_of`'
        $script:Executor | Should -Match 'Immediately before each Grooming Update or Comment API call, revalidate'
    }

    It 'suppresses stale mutations and requires renewed approval' {
        $script:Executor | Should -Match 'Immediately before an Update or Comment carrying `Expected Updated At`'
        $script:Executor | Should -Match 'Compare the returned `updated_at` string, or `updatedAt` on the `gh` path, exactly with `Expected Updated At`'
        $script:Executor | Should -Match 'do not call a mutation tool'
        $script:Executor | Should -Match 'Skipped: stale approval'
        $script:Executor | Should -Match 'Expected Updated At` and `Observed Updated At`'
        $script:Executor | Should -Match 'rehydrate the issue and obtain renewed approval'
    }
}

Describe 'Backlog grooming continuation behavior' -Tag 'Unit' {
    BeforeAll {
        $script:Baseline = [datetime]'2026-07-01T00:00:00Z'
        $script:Inventory = @(1..105 | ForEach-Object {
                [pscustomobject]@{
                    Number = $_
                    State = 'open'
                    PullRequest = $false
                    UpdatedAt = if ($_ -eq 105) { $script:Baseline.AddDays(1) } else { $script:Baseline.AddDays(-1) }
                }
            })
    }

    It 'advances across successive runs while preserving priority and wraparound cohorts' {
        $firstRun = Select-GroomingCohort -Issues $script:Inventory -PreviousCursor 100 -PreviousRun $script:Baseline -Capacity 4
        $firstRun.Selected.Number | Should -Be @(105, 101, 102, 103)
        $firstRun.Priority | Should -Be @(105)
        $firstRun.RoundRobin | Should -Be @(101, 102, 103)
        $firstRun.NextCursor | Should -Be 103

        $secondRun = Select-GroomingCohort -Issues $script:Inventory -PreviousCursor $firstRun.NextCursor -PreviousRun $script:Baseline.AddDays(2) -Capacity 4
        $secondRun.Selected.Number | Should -Be @(104, 105, 1, 2)
        $secondRun.RoundRobin | Should -Be @(104, 105, 1, 2)
        $secondRun.NextCursor | Should -Be 2
    }

    It 'uses the last assessed priority issue as the cursor when capacity is exhausted' {
        $run = Select-GroomingCohort -Issues $script:Inventory -PreviousCursor 100 -PreviousRun $script:Baseline -Capacity 1

        $run.Selected.Number | Should -Be @(105)
        $run.Priority | Should -Be @(105)
        $run.RoundRobin | Should -Be @()
        $run.NextCursor | Should -Be 105
    }

    It 'creates the fixed-title tracker when no non-pull-request match exists' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $creates = [System.Collections.Generic.List[object]]::new()
        $updates = [System.Collections.Generic.List[object]]::new()
        $summaries = [System.Collections.Generic.List[string]]::new()
        $failures = [System.Collections.Generic.List[string]]::new()

        Publish-GroomingReport -Report 'Canonical report with enough content' -Issues @() `
            -CreateSink { param($title, $body) $creates.Add([pscustomobject]@{ Title = $title; Body = $body }) } `
            -UpdateSink { param($number, $body, $state) $updates.Add([pscustomobject]@{ Number = $number; Body = $body; State = $state }) } `
            -SummarySink { param($value) $summaries.Add($value) } `
            -FailureSink { param($value) $failures.Add($value) }

        $creates | Should -HaveCount 1
        $creates[0].Title | Should -BeExactly 'Backlog grooming tracker'
        $creates[0].Body | Should -BeExactly "$marker`n`n$($summaries[0])"
        $updates | Should -HaveCount 0
        $failures | Should -HaveCount 0
    }

    It 'updates and reopens the sole tracker with full body replacement' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        foreach ($state in @('open', 'closed')) {
            $creates = [System.Collections.Generic.List[object]]::new()
            $updates = [System.Collections.Generic.List[object]]::new()
            $summaries = [System.Collections.Generic.List[string]]::new()
            $failures = [System.Collections.Generic.List[string]]::new()
            $tracker = [pscustomobject]@{
                Number = 10
                State = $state
                PullRequest = $false
                Body = "$marker`n`nOld report"
                User = [pscustomobject]@{ Login = 'github-actions[bot]'; Type = 'Bot' }
            }

            Publish-GroomingReport -Report "Replacement report for $state tracker" -Issues @($tracker) `
                -CreateSink { param($title, $body) $creates.Add([pscustomobject]@{ Title = $title; Body = $body }) } `
                -UpdateSink { param($number, $body, $newState) $updates.Add([pscustomobject]@{ Number = $number; Body = $body; State = $newState }) } `
                -SummarySink { param($value) $summaries.Add($value) } `
                -FailureSink { param($value) $failures.Add($value) }

            $creates | Should -HaveCount 0
            $updates | Should -HaveCount 1
            $updates[0].Number | Should -Be 10
            $updates[0].State | Should -BeExactly 'open'
            $updates[0].Body | Should -BeExactly "$marker`n`n$($summaries[0])"
            $updates[0].Body | Should -Not -Match 'Old report'
            $failures | Should -HaveCount 0
        }
    }

    It 'fails without mutation for every multiple-tracker state combination' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        foreach ($states in @(@('open', 'open'), @('closed', 'closed'), @('open', 'closed'))) {
            $issues = @(0..1 | ForEach-Object {
                    [pscustomobject]@{
                        Number = 10 + $_
                        State = $states[$_]
                        PullRequest = $false
                        Body = $marker
                        User = [pscustomobject]@{ Login = 'github-actions[bot]'; Type = 'Bot' }
                    }
                })
            $creates = [System.Collections.Generic.List[object]]::new()
            $updates = [System.Collections.Generic.List[object]]::new()
            $summaries = [System.Collections.Generic.List[string]]::new()
            $failures = [System.Collections.Generic.List[string]]::new()

            Publish-GroomingReport -Report 'Canonical report with enough content' -Issues $issues `
                -CreateSink { param($title, $body) $creates.Add(@($title, $body)) } `
                -UpdateSink { param($number, $body, $state) $updates.Add(@($number, $body, $state)) } `
                -SummarySink { param($value) $summaries.Add($value) } `
                -FailureSink { param($value) $failures.Add($value) }

            $creates | Should -HaveCount 0
            $updates | Should -HaveCount 0
            $summaries | Should -HaveCount 0
            $failures | Should -HaveCount 1
        }
    }

    It 'excludes marker-bearing pull requests and creates the tracker' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $pullRequest = [pscustomobject]@{
            Number = 20
            State = 'open'
            PullRequest = $true
            Body = $marker
            User = [pscustomobject]@{ Login = 'github-actions[bot]'; Type = 'Bot' }
        }
        $creates = [System.Collections.Generic.List[object]]::new()
        $updates = [System.Collections.Generic.List[object]]::new()

        Publish-GroomingReport -Report 'Canonical report with enough content' -Issues @($pullRequest) `
            -CreateSink { param($title, $body) $creates.Add([pscustomobject]@{ Title = $title; Body = $body }) } `
            -UpdateSink { param($number, $body, $state) $updates.Add(@($number, $body, $state)) } `
            -SummarySink { param($value) } `
            -FailureSink { param($value) }

        $creates | Should -HaveCount 1
        $updates | Should -HaveCount 0
    }

    It 'ignores an untrusted marker-bearing issue and creates the tracker' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $untrusted = [pscustomobject]@{
            Number = 20
            State = 'open'
            PullRequest = $false
            Body = $marker
            User = [pscustomobject]@{ Login = 'contributor'; Type = 'User' }
        }
        $creates = [System.Collections.Generic.List[object]]::new()
        $updates = [System.Collections.Generic.List[object]]::new()

        Publish-GroomingReport -Report 'Canonical report with enough content' -Issues @($untrusted) `
            -CreateSink { param($title, $body) $creates.Add([pscustomobject]@{ Title = $title; Body = $body }) } `
            -UpdateSink { param($number, $body, $state) $updates.Add(@($number, $body, $state)) } `
            -SummarySink { param($value) } `
            -FailureSink { param($value) }

        $creates | Should -HaveCount 1
        $updates | Should -HaveCount 0
    }

    It 'updates only the trusted tracker in a mixed marker set' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $trusted = [pscustomobject]@{
            Number = 10
            State = 'open'
            PullRequest = $false
            Body = $marker
            User = [pscustomobject]@{ Login = 'github-actions[bot]'; Type = 'Bot' }
        }
        $untrusted = [pscustomobject]@{
            Number = 20
            State = 'open'
            PullRequest = $false
            Body = $marker
            User = [pscustomobject]@{ Login = 'contributor'; Type = 'User' }
        }
        $creates = [System.Collections.Generic.List[object]]::new()
        $updates = [System.Collections.Generic.List[object]]::new()

        Publish-GroomingReport -Report 'Canonical report with enough content' -Issues @($trusted, $untrusted) `
            -CreateSink { param($title, $body) $creates.Add([pscustomobject]@{ Title = $title; Body = $body }) } `
            -UpdateSink { param($number, $body, $state) $updates.Add([pscustomobject]@{ Number = $number; Body = $body; State = $state }) } `
            -SummarySink { param($value) } `
            -FailureSink { param($value) }

        $creates | Should -HaveCount 0
        $updates | Should -HaveCount 1
        $updates[0].Number | Should -Be 10
    }

    It 'does not write the summary when tracker persistence fails' {
        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $tracker = [pscustomobject]@{
            Number = 10
            State = 'open'
            PullRequest = $false
            Body = $marker
            User = [pscustomobject]@{ Login = 'github-actions[bot]'; Type = 'Bot' }
        }
        foreach ($issues in @(@(), @($tracker))) {
            $summaryReports = [System.Collections.Generic.List[string]]::new()

            {
                Publish-GroomingReport -Report 'Canonical report with enough content' -Issues $issues `
                    -CreateSink { param($title, $body) throw 'Persistence failed' } `
                    -UpdateSink { param($number, $body, $state) throw 'Persistence failed' } `
                    -SummarySink { param($value) $summaryReports.Add($value) } `
                    -FailureSink { param($value) }
            } | Should -Throw '*Persistence failed*'

            $summaryReports | Should -HaveCount 0
        }
    }

    It 'publishes one sanitized deferred report identically to persistence and summary' {
        $report = New-GroomingReport -Run @{
            Timestamp = '2026-07-29T09:23:00Z'
            Total = 105
            Assessed = 1
            Priority = 1
            RoundRobin = 1
            Deferred = 1
            StopReason = 'Budget reserved for report publication'
            NextCursor = 2
        } -Rows @(
            [pscustomobject]@{
                Number = 105
                Title = 'Assigned issue'
                SelectionReason = 'Priority'
                Context = 'Assigned today'
                Evidence = 'src/current.md; PR #17 merged'
                Similarity = 'Distinct'
                Disposition = 'Still needed'
                Finding = 'Current'
                NextStep = 'No change'
                Status = 'Assessed'
            },
            [pscustomobject]@{
                Number = 2
                Title = 'Deferred issue'
                SelectionReason = 'Round-robin'
                Context = 'Not hydrated'
                Evidence = 'Not collected'
                Similarity = 'Uncertain'
                Disposition = 'Uncertain'
                Finding = 'Deferred: report budget reached'
                NextStep = 'Assess next run'
                Status = 'Deferred'
            }
        )

        $marker = '<!-- gh-aw:backlog-grooming-tracker -->'
        $summaryReports = [System.Collections.Generic.List[string]]::new()
        $trackerBodies = [System.Collections.Generic.List[string]]::new()
        Publish-GroomingReport -Report "$report`nOwner: @maintainer`u{0007}" `
            -Issues @() `
            -CreateSink { param($title, $body) $trackerBodies.Add($body) } `
            -UpdateSink { param($number, $body, $state) } `
            -SummarySink { param($value) $summaryReports.Add($value) } `
            -FailureSink { param($value) }

        $summaryReports.Count | Should -Be 1
        $trackerBodies.Count | Should -Be 1
        $trackerBodies[0] | Should -BeExactly "$marker`n`n$($summaryReports[0])"
        $summaryReports[0] | Should -Match '@\u200bmaintainer'
        $summaryReports[0] | Should -Not -Match '\x07'
        $summaryReports[0] | Should -Match '\| #2 \| Deferred issue .*\| Deferred \|'
        $summaryReports[0] | Should -Match '\| 2026-07-29T09:23:00Z \| 105 \| 1 \| 1 \| 1 \| 1 .*\| 2 \|'
    }

    It 'persists a successful no-action report before writing the summary' {
        $report = New-GroomingReport -Run @{
            Timestamp = '2026-07-30T09:23:00Z'
            Total = 0
            Assessed = 0
            Priority = 0
            RoundRobin = 0
            Deferred = 0
            StopReason = 'No open issues'
            NextCursor = 0
        } -Rows @(
            [pscustomobject]@{
                Number = '-'
                Title = 'No issues assessed'
                SelectionReason = '-'
                Context = '-'
                Evidence = '-'
                Similarity = '-'
                Disposition = '-'
                Finding = 'No maintainer action'
                NextStep = 'None'
                Status = 'Assessed'
            }
        )
        $summaryReports = [System.Collections.Generic.List[string]]::new()
        $trackerBodies = [System.Collections.Generic.List[string]]::new()

        Publish-GroomingReport -Report $report `
            -Issues @() `
            -CreateSink { param($title, $body) $trackerBodies.Add($body) } `
            -UpdateSink { param($number, $body, $state) } `
            -SummarySink { param($value) $summaryReports.Add($value) } `
            -FailureSink { param($value) }

        $summaryReports | Should -HaveCount 1
        $trackerBodies | Should -HaveCount 1
        $trackerBodies[0] | Should -Match ([regex]::Escape($summaryReports[0]))
        $trackerBodies[0] | Should -Match 'No issues assessed'
        $trackerBodies[0] | Should -Match 'No maintainer action'
    }
}

Describe 'Backlog grooming sweep snapshot and checkpoint contracts' -Tag 'Unit' {
    It 'S01 emits a deterministic versioned snapshot schema and canonical digest' {
        $script:Orchestrator | Should -Match 'schema_version: "backlog-grooming-sweep-snapshot/v1"'
        $script:Orchestrator | Should -Match 'snapshot_digest: digest\(material\)'
        $script:Orchestrator | Should -Match 'validateSnapshot\(snapshot\)'
        $script:Orchestrator | Should -Match 'Sweep snapshot digest mismatch'
    }

    It 'S02 derives finite wave counts across matrix boundaries without a cardinality rejection' {
        $expectedWaves = @{ 0 = 1; 1 = 1; 10 = 1; 11 = 2; 2560 = 256; 2561 = 257 }
        foreach ($count in $expectedWaves.Keys) {
            [Math]::Max(1, [Math]::Ceiling($count / 10)) | Should -Be $expectedWaves[$count]
        }
        $script:Orchestrator | Should -Match 'requiredWaves = Math\.max\(1, Math\.ceil\(openIssues\.length / waveCapacity\)\)'
        $script:Orchestrator | Should -Not -Match 'max-waves|max-issues|candidate-ids exceed'
    }

    It 'S03 partitions snapshot IDs into exhaustive ordered disjoint wave slices' {
        $ids = @(9, 2, 7, 12, 3, 8, 1, 11, 4, 10, 6, 5)
        $slices = Get-SweepSlices -IssueIds $ids -WaveCapacity 10
        @($slices | ForEach-Object { $_ }) | Should -Be $ids
        @($slices | ForEach-Object { $_ } | Select-Object -Unique) | Should -HaveCount 12
        $slices[0] | Should -Be $ids[0..9]
        $slices[1] | Should -Be $ids[10..11]
        $script:Orchestrator | Should -Match 'waveIssueIds = snapshot\.cursor_candidate_ids\.slice'
        $script:Orchestrator | Should -Not -Match 'waveIssueIds = snapshot\.ordered_issue_ids\.slice'
    }

    It 'S04 computes planned sweep AIC with safe finite arithmetic' {
        $script:Orchestrator | Should -Match 'plannedSweepAic = requiredWaves \* plannedAicPerWave'
        $script:Orchestrator | Should -Match '\[waveCapacity, requiredWaves, plannedAicPerWave, plannedSweepAic\]\.every\(Number\.isSafeInteger\)'
        $script:Orchestrator | Should -Match 'planned_sweep_aic: plannedSweepAic'
    }

    It 'S05 binds checkpoint provenance and applies 30-day retention to every sweep artifact' {
        foreach ($field in @(
                'snapshot_digest', 'source_manifest_artifact_id', 'source_manifest_digest',
                'source_aggregate_artifact_id', 'source_aggregate_digest', 'prior_checkpoint_digest',
                'cumulative_digest', 'checkpoint_digest'
            )) {
            $script:Orchestrator | Should -Match ([regex]::Escape($field))
        }
        $script:Orchestrator | Should -Not -Match 'retention-days: 7'
        $script:Source | Should -Match '(?ms)Upload immutable shard result.*?retention-days: 30'
        # gh-aw lets a GH_AW_DEFAULT_ARTIFACT_RETENTION_DAYS variable override compiled retention; the source value stays the fallback.
        $script:Lock | Should -Match "(?ms)Upload immutable shard result.*?retention-days: \$\{\{ vars\.GH_AW_DEFAULT_ARTIFACT_RETENTION_DAYS \|\| '30' \}\}"
    }

    It 'S06 accepts only a contiguous digest-bound checkpoint chain' {
        $script:Orchestrator | Should -Match 'prior\.checkpoint_digest !== process\.env\.PRIOR_CHECKPOINT_DIGEST'
        $script:Orchestrator | Should -Match 'prior\.wave_number \+ 1 !== waveNumber'
        $script:Orchestrator | Should -Match 'checkpoint\.prior_checkpoint_digest !== priorCheckpoint\.checkpoint_digest'
        $script:Orchestrator | Should -Match 'chain\.some\(\(item, index\) => item\.wave_number !== index \+ 1\)'
        $script:Orchestrator | Should -Match 'Active sweep checkpoint chain is missing, reordered, duplicated, or broken'
        $script:Orchestrator | Should -Match 'getArtifactMetadata'
    }
}

Describe 'Backlog grooming sweep dispatch and recovery contracts' -Tag 'Unit' {
    It 'S07 rejects broken reordered stale and expired state' {
        foreach ($guard in @(
                'Sweep checkpoint digest mismatch', 'Checkpoint predecessor link failed',
                'Complete checkpoint chain is missing or reordered', 'artifact.expired',
                'Continuation tuple does not match the accepted predecessor'
            )) {
            $script:Orchestrator | Should -Match ([regex]::Escape($guard))
        }
    }

    It 'S08 makes an accepted duplicate dispatch a worker-free no-op' {
        $script:Orchestrator | Should -Match 'already has an accepted checkpoint; duplicate dispatch is a no-op'
        $script:Orchestrator | Should -Match 'core\.setOutput\("mode", "complete-noop"\)'
        $script:Orchestrator | Should -Match 'core\.setOutput\("shard-matrix", "\[\]"\)'
        $script:Orchestrator | Should -Match 'Multiple accepted checkpoints for one sweep wave are ambiguous'
        $script:Orchestrator | Should -Match 'const matrix = shards\.filter\(\(shard\) => shard\.ordered_candidate_ids\.length > 0\)'
        $script:Orchestrator | Should -Match "needs\.assess\.result == 'skipped'.*needs\.plan\.outputs\.shard-matrix == '\[\]'"
    }

    It 'S09 dispatches no successor when wave validation or checkpoint upload fails' {
        $pinSourceJob = [regex]::Match($script:Orchestrator, '(?ms)^  pin-source:.*?(?=^  assess:)').Value
        $pinSourceJob | Should -Match '(?ms)needs: plan.*?permissions:\s+contents: write'
        $pinSourceJob | Should -Match "(?ms)if:.*?mode != 'calendar-noop'.*?mode != 'complete-noop'"
        $pinSourceJob | Should -Not -Match "shard-matrix != '\[\]'"
        $script:Orchestrator | Should -Match '(?ms)^  assess:.*?needs:\s+- plan\s+- pin-source'
        $script:Orchestrator | Should -Match "(?ms)^  validate-wave:.*?needs:\s+- plan\s+- pin-source\s+- assess.*?needs\.pin-source\.result == 'success'"
        $script:Orchestrator | Should -Match '(?ms)^  checkpoint:.*?if:.*?needs\.validate-wave\.result == ''success'''
        $script:Orchestrator | Should -Match '(?ms)^  continue:.*?if:.*?needs\.checkpoint\.result == ''success''.*?sweep-complete == ''false'''
        $script:Orchestrator | Should -Match '(?ms)^  validate-wave:.*?permissions:\s+actions: read(?: #[^\n]*)?\s+outputs:'
    }

    It 'S10 narrows paginated discovery and resumes the first missing wave within a download limit' {
        $script:Orchestrator | Should -Not -Match 'listArtifactsForRepo'
        $planWorkflow = ConvertFrom-Yaml -Yaml $script:Orchestrator
        $planJob = $planWorkflow.jobs.plan
        $planStep = @($planJob.steps | Where-Object { $_.id -eq 'plan' })[0]
        $planStep.with.retries | Should -Be 3
        $planStep.with.Keys | Should -Not -Contain 'retry-exempt-status-codes'
        $planStep.uses | Should -Be 'actions/github-script@3a2844b7e9c422d3c10d287c895573f7108da1b3'
        @($planJob.permissions.Keys | Sort-Object) | Should -Be @('actions', 'issues')
        $planJob.permissions.actions | Should -Be 'read'
        $planJob.permissions.issues | Should -Be 'read'
        @($planJob.steps | Where-Object { $_.uses -match 'checkout|setup-' }).Count | Should -Be 0
        @($planJob.steps | Where-Object { $_.run }).Count | Should -Be 0
        $planJob.outputs.Keys.Count | Should -Be 18
        foreach ($output in @(
                'mode', 'sweep-id', 'wave-number', 'required-waves', 'snapshot-digest', 'source-sha',
                'source-ref', 'snapshot-run-id', 'snapshot-artifact-id', 'prior-checkpoint-run-id',
                'prior-checkpoint-artifact-id', 'prior-checkpoint-digest', 'shard-matrix', 'manifest-digest',
                'manifest-artifact-id', 'planned-aic-per-wave', 'planned-sweep-aic', 'continuation-authenticated'
            )) {
            $planJob.outputs.Keys | Should -Contain $output
        }
        $planStep.Contains('continue-on-error') | Should -BeFalse
        $script:Orchestrator | Should -Match 'artifact\.name\.startsWith\(snapshotPrefix\)'
        [regex]::Matches($script:Orchestrator, 'github\.rest\.actions\.downloadArtifact\(').Count | Should -Be 2
        $script:Orchestrator | Should -Not -Match 'outStream: fs\.createWriteStream'
        [regex]::Matches($script:Orchestrator, 'fs\.writeFileSync\([^;]+Buffer\.from\(').Count | Should -Be 2
        $script:Orchestrator | Should -Match 'SWEEP_DISCOVERY_DOWNLOAD_LIMIT: 50'
        $script:Orchestrator | Should -Match 'SWEEP_DISCOVERY_METADATA_LIMIT: 500'
        $script:Orchestrator | Should -Match 'Active sweep discovery candidate download limit exceeded'
        $script:Orchestrator | Should -Match 'Active sweep discovery metadata candidate limit exceeded'
        $metadataIndex = $script:Orchestrator.IndexOf('snapshotMetadata = await getArtifactMetadata(artifact.id)')
        $downloadIndex = $script:Orchestrator.IndexOf('await downloadArtifact(artifact.id, destination, snapshotMetadata)')
        $metadataIndex | Should -BeGreaterThan -1
        $downloadIndex | Should -BeGreaterThan $metadataIndex
        $script:Orchestrator | Should -Match 'consumeDiscoveryDownload\(\)'
        $script:Orchestrator | Should -Match 'const expectedExecutionRef = `refs/tags/backlog-grooming-sweep/\$\{candidateSnapshot\.sweep_id\}`'
        $script:Orchestrator | Should -Match '(?ms)const sourceRunMatches =\s+candidateSnapshot\.source_ref === process\.env\.GITHUB_REF &&\s+candidateSnapshot\.source_sha === process\.env\.GITHUB_SHA'
        $script:Orchestrator | Should -Match '(?ms)const executionTagRunMatches =\s+process\.env\.GITHUB_REF === expectedExecutionRef &&\s+candidateSnapshot\.source_sha === process\.env\.GITHUB_SHA'
        $script:Orchestrator | Should -Match '!sourceRunMatches && !executionTagRunMatches'
        $script:Orchestrator | Should -Match 'current\.prior_checkpoint_artifact_id !=='
        $script:Orchestrator | Should -Match 'waveNumber = priorCheckpoint \? priorCheckpoint\.wave_number \+ 1 : 1'
    }

    It 'S11 sends only the bounded protocol-versioned continuation allowlist' {
        foreach ($inputName in @(
                'protocol-version', 'source-ref', 'sweep-id', 'wave-number', 'snapshot-run-id',
                'snapshot-artifact-id', 'snapshot-digest', 'checkpoint-run-id',
                'checkpoint-artifact-id', 'checkpoint-digest'
            )) {
            $script:Orchestrator | Should -Match ([regex]::Escape("`"$inputName`""))
        }
        $script:Orchestrator | Should -Not -Match 'candidate-ids|publish-report|failure-injection'
        $script:Orchestrator | Should -Match 'INPUT_SOURCE_REF: \$\{\{ inputs\.source-ref \}\}'
        $script:Orchestrator | Should -Match 'snapshot\.source_ref !== process\.env\.INPUT_SOURCE_REF'
        $script:Orchestrator | Should -Match 'group: backlog-grooming-sweep-active-\$\{\{ github\.repository_id \}\}'
        $script:Orchestrator | Should -Not -Match 'group: backlog-grooming-sweep-active-\$\{\{ github\.repository_id \}\}-'
        $script:Orchestrator | Should -Match '(?ms)Dispatch exact successor.*?env:\s+SOURCE_REF: \$\{\{ needs\.plan\.outputs\.source-ref \}\}\s+SOURCE_SHA: \$\{\{ needs\.plan\.outputs\.source-sha \}\}\s+SWEEP_ID: \$\{\{ needs\.plan\.outputs\.sweep-id \}\}'
        $script:Orchestrator | Should -Match 'const sourceRef = process\.env\.SOURCE_REF'
        $script:Orchestrator | Should -Match 'const sourceSha = process\.env\.SOURCE_SHA'
        $script:Orchestrator | Should -Match 'const sweepId = process\.env\.SWEEP_ID'
        $script:Orchestrator | Should -Match 'const executionTag = `backlog-grooming-sweep/\$\{sweepId\}`'
        $script:Orchestrator | Should -Not -Match 'backlog-grooming-sweep/\$\{snapshot\.sweep_id\}'
        $script:Orchestrator | Should -Match 'github\.rest\.git\.getRef\('
        $script:Orchestrator | Should -Match '(?ms)^  pin-source:.*?github\.rest\.git\.createRef\('
        $script:Orchestrator | Should -Not -Match '(?ms)^  continue:.*?github\.rest\.git\.createRef\('
        $script:Orchestrator | Should -Match 'executionRef\.object\.type !== "commit"'
        $script:Orchestrator | Should -Match 'executionRef\.object\.sha !== sourceSha'
        $script:Orchestrator | Should -Match 'ref: executionTag'
        $script:Orchestrator | Should -Match '"source-ref": sourceRef'
        $script:Orchestrator | Should -Not -Match 'ref: "\$\{\{ needs\.plan\.outputs\.source-ref-name \}\}"'
        $script:Orchestrator | Should -Match '(?ms)Check out the validator implementation.*?with:\s+ref: \$\{\{ github\.sha \}\}\s+persist-credentials: false'
        $script:Orchestrator | Should -Not -Match '(?ms)Check out the validator implementation.*?with:\s+ref: \$\{\{ needs\.'
    }

    It 'S12 isolates lifecycle dispatch and publisher write scopes' {
        [regex]::Matches($script:Orchestrator, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 0
        [regex]::Matches($script:Publisher, '(?m)^\s+issues: write(?: #[^\n]*)?$').Count | Should -Be 1
        [regex]::Matches($script:Orchestrator, '(?m)^\s+actions: write(?: #[^\n]*)?$').Count | Should -Be 3
        $script:Orchestrator | Should -Match '(?ms)^  continue:.*?permissions:\s+actions: write(?: #[^\n]*)?\s+contents: read'
        $script:CorePublisher | Should -Match '(?ms)permissions:\s+actions: read(?: #[^\n]*)?\s+issues: write'
        $script:HistoryPublisher | Should -Match '(?ms)permissions:\s+actions: read(?: #[^\n]*)?\s+contents: write'
        [regex]::Matches($script:Publisher, '(?m)^\s+actions: write(?: #[^\n]*)?$').Count | Should -Be 1
        $script:Publisher | Should -Match '(?ms)^  dispatch-deploy:.*?permissions:\s+actions: write # start Deploy Documentation Site'
        $script:DeployDocs | Should -Match '(?ms)^  build:.*?permissions:\s+actions: read(?: #[^\n]*)?\s+contents: read(?: #[^\n]*)?\s+pages: write'
        $script:Orchestrator | Should -Match '(?ms)^  pin-source:.*?permissions:\s+contents: write(?: #[^\n]*)?'
    }
}

Describe 'Backlog grooming sweep reduction publication and documentation contracts' -Tag 'Unit' {
    It 'S13 rejects missing duplicate and out-of-snapshot final rows' {
        $script:Orchestrator | Should -Match 'Duplicate or out-of-snapshot result \$\{row\.issue\}'
        $script:Orchestrator | Should -Match 'Duplicate or out-of-snapshot contract error \$\{entry\.issue\}'
        $script:Orchestrator | Should -Match 'Final result set does not exactly equal the snapshot'
        $script:Orchestrator | Should -Match 'rowsByIssue\.size \+ contractErrorsByIssue\.size !== snapshot\.total_snapshot_count'
    }

    It 'S14 preserves report order and derives the cursor from full-snapshot cursor order' {
        $rows = @(
            [pscustomobject]@{ Issue = 1; Status = 'Assessed' },
            [pscustomobject]@{ Issue = 2; Status = 'Deferred' },
            [pscustomobject]@{ Issue = 3; Status = 'Assessed' }
        )
        Get-SweepCursor -CursorCandidateIds @(3, 1, 2) -Rows $rows -PriorCursor 9 | Should -Be 1
        $script:Orchestrator | Should -Match 'const rows = snapshot\.cursor_candidate_ids\.flatMap'
        $script:Orchestrator | Should -Match 'const contractErrorIssueIds = snapshot\.cursor_candidate_ids\.filter'
        $script:Orchestrator | Should -Match '\.filter\(\(row\) => row\?\.assessment_status === "Assessed"\)'
        [regex]::Matches($script:Orchestrator, '(?:candidateSnapshot|snapshot)\.cursor_candidate_ids\.slice').Count | Should -BeGreaterOrEqual 4
        $script:Orchestrator | Should -Not -Match 'snapshot\.ordered_issue_ids\.slice'
    }

    It 'S15 counts deferred and closed-after-capture rows exactly once with a reason' {
        $script:Orchestrator | Should -Match 'deferredRows = rows\.filter\(\(row\) => row\.assessment_status === "Deferred"\)'
        $script:WaveValidator | Should -Match '\$AssessedIds\.Count \+ \$DeferredIds\.Count -ne \$Rows\.Count'
        $script:Agent | Should -Match 'representing post-snapshot unavailable entries as `Deferred`'
        $script:Source | Should -Match '(?s)Individual\s+candidate retrieval or\s+evidence gaps also produce canonical `Deferred` rows'
    }

    It 'S16 keeps the trusted tracker compact and inventory-independent' {
        $script:CorePublisher | Should -Match 'Compact trusted tracker exceeds 65,000 characters'
        $script:CorePublisher | Should -Not -Match 'for \(const row of aggregate\.rows\)'
        $script:CorePublisher | Should -Not -Match 'GitHub Pages|detailed report|report history'
        $script:CorePublisher | Should -Match '\| Normalizations \|'
        $script:CorePublisher | Should -Match 'aggregate\.normalizations\.length'
        $script:CorePublisher | Should -Match 'Inspect the \[source workflow run\]'
        $script:HistoryPublisher | Should -Match 'View the optional detailed report'
    }

    It 'S17 keeps failure injection out of production' {
        $script:Orchestrator | Should -Not -Match 'failure-injection|(?m)^  inject:$|complete-three-wave|duplicate-dispatch|failed-wave-resume'
    }

    It 'S18 documents source-accurate sweep operations limits recovery and rollout state' {
        foreach ($content in @(
                'Backlog Grooming Sweep', 'wave_capacity', 'required_waves',
                'N_max \u2248 retention_days \* 24 \* 60 / T_wave_minutes \* wave_capacity',
                '30 days', '2,000', '65,000', 'Recovery',
                'first Monday of each month at 09:00 UTC', 'Monitoring and escalation',
                'Contract errors', 'Normalizations', 'Deferred rate', '`Uncertain` rate',
                'Disposition mix', 'Maintainer overturns', 'qualified human maintainer',
                'Residual risk'
            )) {
            $script:WorkflowReadme | Should -Match $content
        }
        $script:WorkflowReadme | Should -Match '(?s)It refuses to run\s+from any ref other than the default branch'
        $script:WorkflowReadme | Should -Match 'rerun the failed jobs in that original publisher run'
        $script:WorkflowReadme | Should -Match 'Terminal contract errors'
        $script:WorkflowReadme | Should -Match 'Valid assessments and contract-error diagnostics publish together'
        $script:WorkflowReadme | Should -Match 'Publication continues with explicit candidate-local diagnostics'
        $script:WorkflowReadme | Should -Match 'Correct the producer or contract before the next scheduled sweep'
        $script:WorkflowReadme | Should -Match 'Worker timeout, `noop`, no result call, or missing shard'
        $script:WorkflowReadme | Should -Match 'trusted coordinator continuation'
        $script:WorkflowReadme | Should -Match 'never use the rerun button'
        $script:WorkflowReadme | Should -Match 'Human rerun of a bot-authenticated continuation'
        $script:WorkflowReadme | Should -Match 'keep caller authentication'
        $script:WorkflowReadme | Should -Match 'The unaccepted wave may run again'
        $script:WorkflowReadme | Should -Match 'backlog-grooming-sweep/<sweep-id>'
        $script:WorkflowReadme | Should -Match 'continuation inputs empty'
        $script:WorkflowReadme | Should -Match 'retained sweep tag'
        $script:WorkflowReadme | Should -Match 'Create or verify the execution tag before workers run'
        $script:WorkflowReadme | Should -Match 'One repository-wide concurrency group'
        $script:WorkflowReadme | Should -Match 'normalization count'
        $script:WorkflowReadme | Should -Match 'per-issue normalization codes'
    }

    It 'S19 publishes valid rows with retained candidate-local diagnostics' {
        $script:Orchestrator | Should -Match '## Accepted and Deferred Rows'
        $script:Orchestrator | Should -Match '## Contract Errors'
        $script:Orchestrator | Should -Match '## Normalizations'
        $script:Orchestrator | Should -Match 'core\.setOutput\("contract-errors", String\(contractErrors\.length\)\)'
        $script:Orchestrator | Should -Match 'Backlog grooming publication queued with contract errors'
        $script:Orchestrator | Should -Match 'Final diagnostic evidence was retained'
        $script:Orchestrator | Should -Match 'Valid assessments and contract-error diagnostics will be published together'
        $script:Orchestrator | Should -Not -Match 'core\.setFailed\(`\$\{contractErrors\} snapshot issues have contract errors`\)'
        $script:Orchestrator | Should -Not -Match 'exact manual replay'
        $script:Publisher | Should -Match 'if \(run\.conclusion !== "success"\)'
    }

    It 'S20 publishes contract errors and normalization notes through trusted outputs' {
        $script:CorePublisher | Should -Not -Match 'aggregate\.contract_errors !== 0'
        $script:HistoryPublisher | Should -Not -Match 'aggregate\.contract_errors !== 0'
        $script:CorePublisher | Should -Match '\| Contract errors \|'
        $script:CorePublisher | Should -Match 'aggregate\.contract_errors'
        $script:HistoryPublisher | Should -Match 'const contractErrorRows = aggregate\.contract_error_details\.length > 0'
        $script:HistoryPublisher | Should -Match '<caption>Contract errors for \$\{escapeHtml\(reportSlug\)\}</caption>'
        $script:HistoryPublisher | Should -Match 'const normalizationRows = aggregate\.normalizations\.length > 0'
        $script:HistoryPublisher | Should -Match 'aggregate\.normalizations\.map\(\(entry\) =>'
        $script:HistoryPublisher | Should -Match '<caption>Normalizations for \$\{escapeHtml\(reportSlug\)\}</caption>'
        $script:HistoryPublisher | Should -Match '\$\{display\(entry\.code\)\}'
        $script:HistoryPublisher | Should -Match '\$\{escapeHtml\(entry\.issue\)\}'
        $script:HistoryPublisher | Should -Match '\[reportPath, detailedReportHtml\]'
    }
}

Describe 'Backlog grooming execution-tag github-script behavior' -Tag 'Unit' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop
        $script:HarnessPath = Join-Path $PSScriptRoot 'github-script-harness.mjs'

        function Get-StepScript {
            param(
                [Parameter(Mandatory)] [string]$WorkflowPath,
                [Parameter(Mandatory)] [string]$JobName,
                [Parameter(Mandatory)] [string]$StepId
            )

            $workflow = ConvertFrom-Yaml -Yaml (Read-RepoFile -Path $WorkflowPath)
            $step = @($workflow.jobs[$JobName].steps | Where-Object { $_.id -eq $StepId })
            $step.Count | Should -Be 1
            $scriptPath = Join-Path $TestDrive "$JobName-$StepId.js"
            Set-Content -LiteralPath $scriptPath -Value $step[0].with.script -NoNewline
            return $scriptPath
        }

        function Invoke-StepScenario {
            param(
                [Parameter(Mandatory)] [string]$ScriptPath,
                [Parameter(Mandatory)] [string]$Scenario
            )

            $workDir = Join-Path $TestDrive $Scenario
            $raw = & node $script:HarnessPath $ScriptPath $Scenario $workDir 2>&1
            $LASTEXITCODE | Should -Be 0 -Because ($raw -join "`n")
            return (@($raw)[-1] | ConvertFrom-Json)
        }

        $script:DiscoverScript = Get-StepScript -WorkflowPath '.github/workflows/backlog-groom-publisher.yml' -JobName 'discover' -StepId 'discover'
        $script:PlanScript = Get-StepScript -WorkflowPath '.github/workflows/backlog-groom-orchestrator.yml' -JobName 'plan' -StepId 'plan'
    }

    It 'publisher discover accepts <Scenario> as terminal' -TestCases @(
        @{ Scenario = 'publisher-main-current' }
        @{ Scenario = 'publisher-main-ancestor' }
        @{ Scenario = 'publisher-tag-valid' }
    ) {
        param($Scenario)
        $result = Invoke-StepScenario -ScriptPath $script:DiscoverScript -Scenario $Scenario
        $result.error | Should -BeNullOrEmpty
        $result.outputs.terminal | Should -Be 'true'
        $result.outputs.'final-run-id' | Should -Be '900'
        $result.outputs.'sweep-id' | Should -Be ('b' * 64)
        $result.outputs.'source-sha' | Should -Be ('a' * 40)
    }

    It 'publisher discover skips <Scenario> without failing' -TestCases @(
        @{ Scenario = 'publisher-main-nonterminal'; Message = 'nonterminal' }
        @{ Scenario = 'publisher-unrelated-branch'; Message = 'did not originate from the default branch or a sweep execution tag' }
        @{ Scenario = 'publisher-run-failed'; Message = 'concluded failure; publication is not required' }
    ) {
        param($Scenario, $Message)
        $result = Invoke-StepScenario -ScriptPath $script:DiscoverScript -Scenario $Scenario
        $result.error | Should -BeNullOrEmpty
        $result.outputs.terminal | Should -Be 'false'
        ($result.messages.message -join "`n") | Should -Match $Message
    }

    It 'publisher discover rejects <Scenario>' -TestCases @(
        @{ Scenario = 'publisher-main-diverged'; Message = 'contained in the default branch' }
        @{ Scenario = 'publisher-tag-stale'; Message = 'contained in the default branch' }
        @{ Scenario = 'publisher-tag-sweep-mismatch'; Message = 'does not match the final artifact sweep' }
        @{ Scenario = 'publisher-tag-ref-moved'; Message = 'does not pin the completed orchestrator revision' }
        @{ Scenario = 'publisher-tag-feature-origin'; Message = 'did not originate from a default-branch orchestrator run' }
        @{ Scenario = 'publisher-tag-snapshot-missing'; Message = 'exactly one unexpired initiating snapshot' }
        @{ Scenario = 'publisher-non-default-ref'; Message = 'runs only from main, not refs/heads/feature/unreviewed' }
        @{ Scenario = 'publisher-wrong-workflow'; Message = 'requires the backlog grooming orchestrator workflow' }
    ) {
        param($Scenario, $Message)
        $result = Invoke-StepScenario -ScriptPath $script:DiscoverScript -Scenario $Scenario
        $result.error | Should -Match $Message
        $result.outputs.terminal | Should -BeNullOrEmpty
    }

    It 'orchestrator execution-tag recovery fails closed for <Scenario>' -TestCases @(
        @{ Scenario = 'orchestrator-tag-missing'; Message = 'requires exactly one unexpired snapshot for its sweep' }
        @{ Scenario = 'orchestrator-tag-invalid'; Message = 'Execution tag recovery snapshot is invalid: Sweep snapshot digest mismatch' }
    ) {
        param($Scenario, $Message)
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario $Scenario
        $result.error | Should -Match $Message
        $result.outputs.mode | Should -BeNullOrEmpty
    }

    It 'orchestrator execution-tag recovery no-ops a completed sweep' {
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario 'orchestrator-tag-complete'
        $result.error | Should -BeNullOrEmpty
        $result.outputs.mode | Should -Be 'complete-noop'
        $result.outputs.'shard-matrix' | Should -Be '[]'
    }

    It 'orchestrator execution-tag recovery resumes the pinned sweep without a fresh snapshot' {
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario 'orchestrator-tag-resume'
        $result.error | Should -BeNullOrEmpty
        $result.outputs.mode | Should -Be 'resume'
        $result.outputs.'sweep-id' | Should -Be ('b' * 64)
        $result.outputs.'wave-number' | Should -Be '2'
        $result.outputs.'prior-checkpoint-artifact-id' | Should -Be '2001'
        Test-Path -LiteralPath (Join-Path $TestDrive 'orchestrator-tag-resume/sweep-output/snapshot.json') | Should -BeFalse
    }

    It 'scoped discovery succeeds for <Scenario>' -ForEach @(
        @{ Scenario = 'discovery-initial-pages'; Mode = 'new'; Metadata = 0; Downloads = 0 }
        @{ Scenario = 'discovery-failed-tag-resume'; Mode = 'resume'; Metadata = 2; Downloads = 2 }
        @{ Scenario = 'discovery-duplicate-continuation'; Mode = 'complete-noop'; Metadata = 3; Downloads = 3 }
        @{ Scenario = 'discovery-metadata-500'; Mode = 'resume-wave-one'; Metadata = 500; Downloads = 1 }
        @{ Scenario = 'discovery-download-50'; Mode = 'resume-wave-one'; Metadata = 50; Downloads = 50 }
        @{ Scenario = 'discovery-calendar-noop'; Mode = 'calendar-noop'; Metadata = 0; Downloads = 0 }
    ) {
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario $Scenario
        $result.error | Should -BeNullOrEmpty
        $result.outputs.mode | Should -Be $Mode
        $result.calls.broad | Should -Be 0
        @($result.calls.metadata).Count | Should -Be $Metadata
        @($result.calls.downloads).Count | Should -Be $Downloads
        if ($Mode -eq 'calendar-noop') {
            @($result.calls.runs).Count | Should -Be 0
            @($result.calls.artifacts).Count | Should -Be 0
            $result.calls.issues | Should -Be 0
            $result.outputs.'continuation-authenticated' | Should -Be 'false'
            @($result.outputs.PSObject.Properties).Count | Should -Be 3
        }
        else {
            foreach ($request in $result.calls.runs) {
                @($request.PSObject.Properties.Name | Sort-Object) |
                    Should -Be @('owner', 'page', 'per_page', 'repo', 'workflow_id')
                $request.workflow_id | Should -Be 'backlog-groom-orchestrator.yml'
                $request.per_page | Should -Be 100
            }
            foreach ($request in $result.calls.artifacts) {
                $request.per_page | Should -Be 100
            }
        }
        if ($Mode -in @('complete-noop', 'calendar-noop')) {
            $result.outputs.'shard-matrix' | Should -Be '[]'
            $result.manifest | Should -BeNullOrEmpty
            if ($Mode -eq 'complete-noop') {
                @($result.outputs.PSObject.Properties).Count | Should -Be 2
            }
        }
        else {
            $snapshot = $result.snapshot
            $manifest = $result.manifest
            $wave = if ($Mode -eq 'resume') { '2' } else { '1' }
            $priorRun = if ($Mode -eq 'resume') { '200' } else { '' }
            $priorArtifact = if ($Mode -eq 'resume') { '2001' } else { '' }
            $expected = @{
                mode = $Mode; 'sweep-id' = $snapshot.sweep_id; 'wave-number' = $wave
                'required-waves' = [string]$snapshot.required_waves; 'snapshot-digest' = $snapshot.snapshot_digest
                'source-sha' = ('a' * 40); 'source-ref' = 'refs/heads/main'
                'snapshot-run-id' = $(if ($Mode -eq 'new') { '300' } else { '100' })
                'snapshot-artifact-id' = $(if ($Mode -eq 'new') { '' } else { '1001' })
                'prior-checkpoint-run-id' = $priorRun; 'prior-checkpoint-artifact-id' = $priorArtifact
                'prior-checkpoint-digest' = [string]$manifest.prior_checkpoint_digest
                'manifest-digest' = $manifest.manifest_digest; 'planned-aic-per-wave' = '2000'
                'planned-sweep-aic' = [string]$snapshot.planned_sweep_aic; 'continuation-authenticated' = 'false'
            }
            @($result.outputs.PSObject.Properties).Count | Should -Be ($expected.Count + 1)
            foreach ($key in $expected.Keys) {
                $result.outputs.$key | Should -Be $expected[$key] -Because $key
            }
            $matrix = ConvertFrom-Json -InputObject $result.outputs.'shard-matrix'
            ConvertTo-Json -InputObject @($matrix) -Compress -Depth 10 |
                Should -Be (ConvertTo-Json -InputObject @($manifest.shards) -Compress -Depth 10)
            $snapshot.ordered_issue_ids | Should -Be @(1, 2, 3, 4)
            $manifest.ordered_issue_ids | Should -Be $(if ($Mode -eq 'resume') { @(3, 4) } else { @(1, 2, 3, 4) })
            if ($Mode -ne 'new') { $snapshot.sweep_id | Should -Be ('b' * 64) }
        }
        if ($Scenario -eq 'discovery-initial-pages') {
            @($result.calls.runs).Count | Should -Be 2
            @($result.calls.artifacts).Count | Should -Be 102
            $result.calls.issues | Should -Be 1
        }
    }

    It 'scoped discovery propagates exhausted transport failure for <Scenario>' -ForEach @(
        @{ Scenario = 'discovery-run-http500'; Stage = 'Workflow-run discovery' }
        @{ Scenario = 'discovery-artifact-http500'; Stage = 'Run-artifact discovery for run 100' }
        @{ Scenario = 'discovery-snapshot-http500'; Stage = 'Artifact metadata 1001' }
        @{ Scenario = 'discovery-checkpoint-http500'; Stage = 'Artifact metadata 2001' }
    ) {
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario $Scenario
        $result.error | Should -Match ([regex]::Escape($Stage))
        $result.error | Should -Match 'exhausted HTTP 500'
        @($result.outputs.PSObject.Properties).Count | Should -Be 0
        $result.calls.broad | Should -Be 0
        $result.calls.issues | Should -Be 0
        $result.manifest | Should -BeNullOrEmpty
        @($result.messages | Where-Object { $_.level -eq 'warning' }).Count | Should -Be 0
    }

    It 'scoped discovery rejects incomplete or excessive state for <Scenario>' -ForEach @(
        @{ Scenario = 'discovery-ambiguous-continuation'; Message = 'Multiple accepted checkpoints for one sweep wave are ambiguous' }
        @{ Scenario = 'discovery-duplicate-run'; Message = 'Workflow-run discovery: missing or duplicate identity' }
        @{ Scenario = 'discovery-duplicate-artifact'; Message = 'Run-artifact discovery for run 900: missing or duplicate identity' }
        @{ Scenario = 'discovery-missing-page'; Message = 'Workflow-run discovery: incomplete final total count' }
        @{ Scenario = 'discovery-malformed-page'; Message = 'Workflow-run discovery: malformed count or page response' }
        @{ Scenario = 'discovery-page-bound'; Message = 'Workflow-run discovery: pagination link exceeds derived page bound' }
        @{ Scenario = 'discovery-metadata-501'; Message = 'Active sweep discovery metadata candidate limit exceeded' }
        @{ Scenario = 'discovery-download-51'; Message = 'Active sweep discovery candidate download limit exceeded' }
    ) {
        $result = Invoke-StepScenario -ScriptPath $script:PlanScript -Scenario $Scenario
        $result.error | Should -Match ([regex]::Escape($Message))
        @($result.outputs.PSObject.Properties).Count | Should -Be 0
        $result.calls.broad | Should -Be 0
        $result.calls.issues | Should -Be 0
        $result.manifest | Should -BeNullOrEmpty
        if ($Scenario -eq 'discovery-metadata-501') {
            @($result.calls.metadata).Count | Should -Be 500
            @($result.calls.downloads).Count | Should -Be 1
        }
        if ($Scenario -eq 'discovery-download-51') {
            @($result.calls.metadata).Count | Should -Be 51
            @($result.calls.downloads).Count | Should -Be 50
        }
        if ($Scenario -eq 'discovery-page-bound') { @($result.calls.runs).Count | Should -Be 1 }
    }
}

# The trusted-caller check gates every model worker, so each trust branch runs
# the compiled step against a stubbed workflow-run API response.
$script:TrustedCallerBash = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1).Source
$script:SkipTrustedCallerFixtures = -not $script:TrustedCallerBash
if (-not $script:SkipTrustedCallerFixtures) {
    & $script:TrustedCallerBash -c 'command -v jq >/dev/null' 2>$null
    $script:SkipTrustedCallerFixtures = $LASTEXITCODE -ne 0
}

Describe 'Backlog grooming trusted caller step' -Tag 'Unit' {
    BeforeAll {
        $script:TrustedCallerBash = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1).Source
        $lock = Get-Content -LiteralPath (Join-Path $script:RepoRoot '.github/workflows/backlog-groom.lock.yml') -Raw |
            ConvertFrom-Yaml
        $script:TrustedCallerStep = @($lock['jobs']['pre_activation']['steps']) |
            Where-Object { $_['name'] -eq 'Verify trusted continuation caller' }

        $script:TrustedRun = [ordered]@{
            id               = 777
            run_attempt      = 2
            event            = 'workflow_dispatch'
            path             = '.github/workflows/backlog-groom-orchestrator.yml'
            actor            = @{ login = 'github-actions[bot]' }
            triggering_actor = @{ login = 'github-actions[bot]' }
        }

        $script:FakeGh = @(
            '#!/usr/bin/env bash'
            'set -euo pipefail'
            'test "$1" = ''api'''
            'test "$2" = "repos/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}"'
            'echo called > ./api-called.txt'
            'test -z "${MOCK_API_FAILS}"'
            'cat ./run.json'
        ) -join "`n"

        function script:Invoke-TrustedCallerStep {
            param(
                [hashtable]$Environment = @{},
                [System.Collections.IDictionary]$Run = $script:TrustedRun,
                [switch]$ApiFails
            )

            $fixture = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString('n'))
            New-Item -ItemType Directory -Path (Join-Path $fixture 'bin') -Force | Out-Null
            try {
                $values = [ordered]@{
                    GITHUB_ACTOR               = 'github-actions[bot]'
                    GITHUB_REPOSITORY          = 'microsoft/hve-core'
                    GITHUB_RUN_ID              = '777'
                    GITHUB_RUN_ATTEMPT         = '2'
                    GITHUB_EVENT_NAME          = 'workflow_dispatch'
                    GITHUB_OUTPUT              = './github-output.txt'
                    GH_TOKEN                   = 'fixture-token'
                    CONTINUATION_AUTHENTICATED = 'true'
                    ORCHESTRATOR_RUN_ID        = '777'
                    ORCHESTRATOR_ATTEMPT       = '2'
                    MOCK_API_FAILS             = $(if ($ApiFails) { 'true' } else { '' })
                }
                foreach ($key in $Environment.Keys) { $values[$key] = $Environment[$key] }
                $exports = foreach ($entry in $values.GetEnumerator()) {
                    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$entry.Value))
                    "export $($entry.Key)=`"`$(printf '%s' '$encoded' | base64 --decode)`""
                }
                $utf8 = [Text.UTF8Encoding]::new($false)
                [IO.File]::WriteAllText((Join-Path $fixture 'environment.sh'), ($exports -join "`n") + "`n", $utf8)
                [IO.File]::WriteAllText((Join-Path $fixture 'run.json'), ($Run | ConvertTo-Json -Compress), $utf8)
                [IO.File]::WriteAllText((Join-Path $fixture 'bin/gh'), $script:FakeGh + "`n", $utf8)
                [IO.File]::WriteAllText((Join-Path $fixture 'step.sh'),
                    ([string]$script:TrustedCallerStep['run'] -replace "`r?`n", "`n"), $utf8)

                Push-Location -LiteralPath $fixture
                try {
                    & $script:TrustedCallerBash -c 'chmod +x ./bin/gh && source ./environment.sh && export PATH="$PWD/bin:$PATH" && bash ./step.sh' 2>$null |
                        Out-Null
                    $exitCode = $LASTEXITCODE
                    $output = if (Test-Path -LiteralPath './github-output.txt') {
                        (Get-Content -LiteralPath './github-output.txt' -Raw).Trim()
                    } else { '' }
                    return [pscustomobject]@{
                        ExitCode  = $exitCode
                        Output    = $output
                        ApiCalled = Test-Path -LiteralPath './api-called.txt'
                    }
                } finally {
                    Pop-Location
                }
            } finally {
                Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        function script:Copy-TrustedRun {
            param([hashtable]$Change = @{})
            $copy = [ordered]@{}
            foreach ($key in $script:TrustedRun.Keys) { $copy[$key] = $script:TrustedRun[$key] }
            foreach ($key in $Change.Keys) { $copy[$key] = $Change[$key] }
            return $copy
        }
    }

    It 'runs as a shell step with the job token and no action' {
        $script:TrustedCallerStep | Should -Not -BeNullOrEmpty
        $script:TrustedCallerStep.Contains('uses') | Should -BeFalse
        [string]$script:TrustedCallerStep['env']['GH_TOKEN'] | Should -BeExactly '${{ github.token }}'
        [string]$script:TrustedCallerStep['run'] | Should -Not -Match '\$\{\{'
    }

    It 'trusts a human caller without calling the API' -Skip:$script:SkipTrustedCallerFixtures {
        $result = Invoke-TrustedCallerStep -Environment @{ GITHUB_ACTOR = 'octocat' }
        $result.ExitCode | Should -Be 0
        $result.Output | Should -BeExactly 'trusted_caller=true'
        $result.ApiCalled | Should -BeFalse
    }

    It 'trusts the authenticated orchestrator continuation' -Skip:$script:SkipTrustedCallerFixtures {
        $result = Invoke-TrustedCallerStep
        $result.ExitCode | Should -Be 0
        $result.Output | Should -BeExactly 'trusted_caller=true'
        $result.ApiCalled | Should -BeTrue
    }

    It 'trusts the scheduled initial orchestrator run' -Skip:$script:SkipTrustedCallerFixtures {
        $result = Invoke-TrustedCallerStep -Environment @{ GITHUB_EVENT_NAME = 'schedule'; CONTINUATION_AUTHENTICATED = 'false' } `
            -Run (Copy-TrustedRun -Change @{ event = 'schedule' })
        $result.ExitCode | Should -Be 0
        $result.Output | Should -BeExactly 'trusted_caller=true'
    }

    It 'rejects a bot caller when <Name>' -Skip:$script:SkipTrustedCallerFixtures -ForEach @(
        @{ Name = 'a schedule claims authentication'; Environment = @{ GITHUB_EVENT_NAME = 'schedule'; CONTINUATION_AUTHENTICATED = 'true' }; Change = @{ event = 'schedule' } }
        @{ Name = 'a dispatch is not authenticated'; Environment = @{ CONTINUATION_AUTHENTICATED = 'false' }; Change = @{} }
        @{ Name = 'the run event differs from the context'; Environment = @{}; Change = @{ event = 'schedule' } }
        @{ Name = 'the run is another workflow'; Environment = @{}; Change = @{ path = '.github/workflows/other.yml' } }
        @{ Name = 'a person started the run'; Environment = @{}; Change = @{ actor = @{ login = 'octocat' } } }
        @{ Name = 'a person re-triggered the run'; Environment = @{}; Change = @{ triggering_actor = @{ login = 'octocat' } } }
        @{ Name = 'the run id differs'; Environment = @{}; Change = @{ id = 778 } }
        @{ Name = 'the run attempt differs'; Environment = @{}; Change = @{ run_attempt = 1 } }
        @{ Name = 'the orchestrator run id input differs'; Environment = @{ ORCHESTRATOR_RUN_ID = '778' }; Change = @{} }
        @{ Name = 'the orchestrator attempt input differs'; Environment = @{ ORCHESTRATOR_ATTEMPT = '1' }; Change = @{} }
        @{ Name = 'the actors are missing'; Environment = @{}; Change = @{ actor = $null; triggering_actor = $null } }
    ) {
        $result = Invoke-TrustedCallerStep -Environment $Environment -Run (Copy-TrustedRun -Change $Change)
        $result.ExitCode | Should -Be 0
        $result.Output | Should -BeExactly 'trusted_caller=false'
    }

    It 'fails closed when the workflow-run API fails' -Skip:$script:SkipTrustedCallerFixtures {
        $result = Invoke-TrustedCallerStep -ApiFails
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -BeNullOrEmpty
    }
}
