#Requires -Modules Pester, powershell-yaml
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeDiscovery {
    $script:TrustedCheckoutSites = @(
        @{ Workflow = 'adr-consistency-validation.yml'; Job = 'detect-changes' }
        @{ Workflow = 'adr-consistency-validation.yml'; Job = 'validate' }
        @{ Workflow = 'asset-docs-validation.yml'; Job = 'validate' }
        @{ Workflow = 'docusaurus-tests.yml'; Job = 'detect-changes' }
        @{ Workflow = 'docusaurus-tests.yml'; Job = 'docusaurus' }
        @{ Workflow = 'frontmatter-validation.yml'; Job = 'frontmatter-validation' }
        @{ Workflow = 'fuzz-tests.yml'; Job = 'fuzz' }
        @{ Workflow = 'gitleaks-scan.yml'; Job = 'scan' }
        @{ Workflow = 'markdown-link-check.yml'; Job = 'markdown-link-check' }
        @{ Workflow = 'msdate-freshness-check.yml'; Job = 'msdate-freshness' }
        @{ Workflow = 'node-tests.yml'; Job = 'node-tests' }
        @{ Workflow = 'pip-audit.yml'; Job = 'pip-audit' }
        @{ Workflow = 'ps-script-analyzer.yml'; Job = 'psscriptanalyzer' }
        @{ Workflow = 'pytest-tests.yml'; Job = 'pytest' }
        @{ Workflow = 'python-lint.yml'; Job = 'python-lint' }
        @{ Workflow = 'skill-validation.yml'; Job = 'validate' }
        )

    # Trusted events may receive the custom eval token; every other event must not.
    $script:CredentialEventScenarios = @(
        @{ Name = 'a same-repository pull request'; Trusted = $true; EventName = 'pull_request'; HeadRepository = @{ full_name = 'microsoft/hve-core'; fork = $false } }
        @{ Name = 'a manual dispatch'; Trusted = $true; EventName = 'workflow_dispatch' }
        @{ Name = 'a merge group'; Trusted = $false; EventName = 'merge_group' }
        @{ Name = 'a fork pull request'; Trusted = $false; EventName = 'pull_request'; HeadRepository = @{ full_name = 'contributor/hve-core'; fork = $true } }
        @{ Name = 'a pull request whose head repository was deleted'; Trusted = $false; EventName = 'pull_request'; HeadRepository = $null }
        @{ Name = 'a same-repository pull_request_target'; Trusted = $false; EventName = 'pull_request_target'; HeadRepository = @{ full_name = 'microsoft/hve-core'; fork = $false } }
        @{ Name = 'a push'; Trusted = $false; EventName = 'push' }
        @{ Name = 'a schedule'; Trusted = $false; EventName = 'schedule' }
        @{ Name = 'an unlisted repository_dispatch'; Trusted = $false; EventName = 'repository_dispatch' }
    )

    $script:TestWorkflowNames = @(
        'pytest-tests.yml'
        'node-tests.yml'
        'docusaurus-tests.yml'
        'pester-tests.yml'
    )
    $script:CoverageLanes = @(
        @{ Workflow = 'pytest-tests.yml'; TestJob = 'pytest'; UploadJob = 'codecov-upload'; Flags = 'pytest'; Name = 'pytest-coverage-${{ inputs.working-directory }}${{ inputs.artifact-suffix }}' }
        @{ Workflow = 'node-tests.yml'; TestJob = 'node-tests'; UploadJob = 'codecov-upload'; Flags = 'node'; Name = 'node-coverage-${{ inputs.working-directory }}' }
        @{ Workflow = 'docusaurus-tests.yml'; TestJob = 'docusaurus'; UploadJob = 'codecov-upload'; Flags = 'docusaurus'; Name = 'docusaurus-coverage' }
        @{ Workflow = 'pester-tests.yml'; TestJob = 'pester'; UploadJob = 'codecov-upload'; Flags = 'pester'; Name = 'pester-coverage' }
        @{ Workflow = 'pester-tests.yml'; TestJob = 'pester-integration'; UploadJob = 'integration-codecov-upload'; Flags = 'pester'; Name = 'pester-integration-coverage' }
    )
}

BeforeAll {
    Import-Module powershell-yaml -ErrorAction Stop

    function Get-WorkflowRangeContractViolation {
        <#
    .SYNOPSIS
        Finds selector jobs that bypass immutable resolver outputs.
    .PARAMETER WorkflowPath
        Workflow YAML file to inspect.
    .PARAMETER SelectorJobId
        Aggregate-owned changed-file job IDs that require the shared contract.
    .OUTPUTS
        [string[]] containing workflow contract violations.
    #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$WorkflowPath,

            [Parameter(Mandatory = $true)]
            [string[]]$SelectorJobId
        )

        $Workflow = Get-Content -Raw -Path $WorkflowPath | ConvertFrom-Yaml
        $Violations = [System.Collections.Generic.List[string]]::new()
        $RequiredReferences = @(
            'needs.change-range.outputs.mode'
            'needs.change-range.outputs.base-sha'
            'needs.change-range.outputs.head-sha'
        )
        $MovingRefPattern = 'github\.base_ref|github\.event\.pull_request\.base\.ref|origin/|HEAD\^'

        foreach ($JobId in $SelectorJobId) {
            $Job = if ($Workflow.jobs -is [System.Collections.IDictionary]) {
                $Workflow.jobs[$JobId]
            }
            else {
                $Workflow.jobs.PSObject.Properties[$JobId].Value
            }

            if ($null -eq $Job) {
                $Violations.Add("missing-selector-job:$JobId")
                continue
            }

            $JobJson = $Job | ConvertTo-Json -Depth 20 -Compress
            foreach ($RequiredReference in $RequiredReferences) {
                if ($JobJson -notmatch [regex]::Escape($RequiredReference)) {
                    $Violations.Add("missing-range-contract:${JobId}:$RequiredReference")
                }
            }

            if ($JobJson -match $MovingRefPattern) {
                $Violations.Add("moving-ref-fallback:$JobId")
            }
        }

        return $Violations.ToArray()
    }

    function Get-CheckoutTrustViolation {
        <#
    .SYNOPSIS
        Finds checkout steps whose ref is derived from caller inputs.
    .PARAMETER WorkflowPath
        Workflow YAML file to inspect.
    .OUTPUTS
        [string[]] containing input-derived checkout violations.
    #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$WorkflowPath
        )

        $Workflow = Get-Content -Raw -Path $WorkflowPath | ConvertFrom-Yaml
        $Violations = [System.Collections.Generic.List[string]]::new()
        if ($null -eq $Workflow -or -not $Workflow.Contains('jobs')) {
            return $Violations.ToArray()
        }

        foreach ($Job in $Workflow['jobs'].GetEnumerator()) {
            foreach ($Step in @($Job.Value['steps'])) {
                if ($null -eq $Step -or [string]$Step['uses'] -notlike 'actions/checkout@*' -or $null -eq $Step['with']) {
                    continue
                }

                if ([string]$Step['with']['ref'] -match '(?<![\w.-])inputs\.') {
                    $Violations.Add("input-derived-checkout:$($Job.Key)")
                }
            }
        }

        return $Violations.ToArray()
    }

    function Get-WorkflowExpressionToken {
        <#
    .SYNOPSIS
        Splits a GitHub Actions expression into literal, operator, and identifier tokens.
    .PARAMETER Expression
        Expression text without the ${{ }} wrapper.
    .OUTPUTS
        [hashtable[]] tokens with Type and Value keys. Unsupported syntax throws.
    #>
        [CmdletBinding()]
        [OutputType([hashtable[]])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowEmptyString()]
            [string]$Expression
        )

        $TokenPattern = [regex]::new("\G(?:(?<ws>\s+)|(?<str>'(?:[^']|'')*')|(?<op>&&|\|\||==|!=|!|\(|\))|(?<num>-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(?<id>[A-Za-z_][A-Za-z0-9_-]*(?:\.[A-Za-z_][A-Za-z0-9_-]*)*))")
        $Tokens = [System.Collections.Generic.List[hashtable]]::new()
        $Position = 0
        while ($Position -lt $Expression.Length) {
            $TokenMatch = $TokenPattern.Match($Expression, $Position)
            if (-not $TokenMatch.Success -or $TokenMatch.Length -eq 0) {
                throw "Unsupported expression syntax at position ${Position}: $Expression"
            }

            foreach ($Type in @('str', 'op', 'num', 'id')) {
                if ($TokenMatch.Groups[$Type].Success) {
                    $Tokens.Add(@{ Type = $Type; Value = $TokenMatch.Groups[$Type].Value })
                }
            }

            $Position += $TokenMatch.Length
        }

        return $Tokens.ToArray()
    }

    function ConvertTo-WorkflowExpressionNumber {
        <#
    .SYNOPSIS
        Coerces a value to a number using GitHub Actions loose-equality rules.
    .PARAMETER Value
        Null, boolean, number, or string value.
    .OUTPUTS
        [double] where null and empty string are 0, booleans are 0 or 1, and non-numeric values are NaN.
    #>
        [CmdletBinding()]
        [OutputType([double])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowNull()]
            [AllowEmptyString()]
            [object]$Value
        )

        if ($null -eq $Value) { return 0.0 }
        if ($Value -is [bool]) { return [double]$Value }
        if ($Value -is [string]) {
            if ($Value.Length -eq 0) { return 0.0 }
            if ($Value -match '^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$') {
                return [double]::Parse($Value, [System.Globalization.CultureInfo]::InvariantCulture)
            }
            return [double]::NaN
        }
        if ($Value -is [double] -or $Value -is [int] -or $Value -is [long]) { return [double]$Value }

        return [double]::NaN
    }

    function Test-WorkflowExpressionTruthy {
        <#
    .SYNOPSIS
        Applies GitHub Actions truthiness to an expression value.
    .PARAMETER Value
        Expression result.
    .OUTPUTS
        [bool] false for false, 0, NaN, empty string, and null; otherwise true.
    #>
        [CmdletBinding()]
        [OutputType([bool])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowNull()]
            [AllowEmptyString()]
            [object]$Value
        )

        if ($null -eq $Value) { return $false }
        if ($Value -is [bool]) { return $Value }
        if ($Value -is [string]) { return $Value.Length -gt 0 }
        if ($Value -is [double] -or $Value -is [int] -or $Value -is [long]) {
            return ([double]$Value -ne 0) -and -not [double]::IsNaN([double]$Value)
        }

        return $true
    }

    function Test-WorkflowExpressionEqual {
        <#
    .SYNOPSIS
        Compares two values with GitHub Actions loose equality.
    .PARAMETER Left
        Left operand.
    .PARAMETER Right
        Right operand.
    .OUTPUTS
        [bool] case-insensitive for strings; mismatched types are coerced to numbers and NaN is never equal.
    #>
        [CmdletBinding()]
        [OutputType([bool])]
        param(
            [Parameter(Mandatory = $true)]
            [AllowNull()]
            [AllowEmptyString()]
            [object]$Left,

            [Parameter(Mandatory = $true)]
            [AllowNull()]
            [AllowEmptyString()]
            [object]$Right
        )

        if ($null -eq $Left -and $null -eq $Right) { return $true }
        if ($Left -is [string] -and $Right -is [string]) {
            return [string]::Equals($Left, $Right, [System.StringComparison]::OrdinalIgnoreCase)
        }
        if ($Left -is [bool] -and $Right -is [bool]) { return $Left -eq $Right }

        $LeftNumber = ConvertTo-WorkflowExpressionNumber -Value $Left
        $RightNumber = ConvertTo-WorkflowExpressionNumber -Value $Right
        if ([double]::IsNaN($LeftNumber) -or [double]::IsNaN($RightNumber)) { return $false }

        return $LeftNumber -eq $RightNumber
    }

    function Read-WorkflowExpressionNode {
        <#
    .SYNOPSIS
        Evaluates one precedence level of a tokenized GitHub Actions expression.
    .PARAMETER State
        Parser state with Tokens, Index, and Resolver keys.
    .PARAMETER Level
        0 for ||, 1 for &&, 2 for == and !=, 3 for unary and primary terms.
    .OUTPUTS
        [object] expression value; && and || return an operand value as GitHub does.
    #>
        [CmdletBinding()]
        [OutputType([object])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$State,

            [Parameter(Mandatory = $false)]
            [int]$Level = 0
        )

        if ($Level -le 2) {
            $Operators = switch ($Level) {
                0 { @('||') }
                1 { @('&&') }
                2 { @('==', '!=') }
            }
            $Left = Read-WorkflowExpressionNode -State $State -Level ($Level + 1)
            while ($State.Index -lt $State.Tokens.Count -and
                $State.Tokens[$State.Index].Type -eq 'op' -and
                $State.Tokens[$State.Index].Value -in $Operators) {
                $Operator = $State.Tokens[$State.Index].Value
                $State.Index++
                $Right = Read-WorkflowExpressionNode -State $State -Level ($Level + 1)
                $LeftIsTruthy = Test-WorkflowExpressionTruthy -Value $Left
                $Left = switch ($Operator) {
                    '||' { if ($LeftIsTruthy) { $Left } else { $Right } }
                    '&&' { if ($LeftIsTruthy) { $Right } else { $Left } }
                    '==' { Test-WorkflowExpressionEqual -Left $Left -Right $Right }
                    '!=' { -not (Test-WorkflowExpressionEqual -Left $Left -Right $Right) }
                }
            }
            return $Left
        }

        if ($State.Index -ge $State.Tokens.Count) {
            throw 'Unexpected end of expression.'
        }

        $Token = $State.Tokens[$State.Index]
        $State.Index++
        switch ($Token.Type) {
            'str' { return $Token.Value.Substring(1, $Token.Value.Length - 2).Replace("''", "'") }
            'num' { return [double]::Parse($Token.Value, [System.Globalization.CultureInfo]::InvariantCulture) }
            'op' {
                if ($Token.Value -eq '!') {
                    $Operand = Read-WorkflowExpressionNode -State $State -Level 3
                    return -not (Test-WorkflowExpressionTruthy -Value $Operand)
                }
                if ($Token.Value -eq '(') {
                    $Inner = Read-WorkflowExpressionNode -State $State -Level 0
                    if ($State.Index -ge $State.Tokens.Count -or $State.Tokens[$State.Index].Value -ne ')') {
                        throw 'Expected a closing parenthesis.'
                    }
                    $State.Index++
                    return $Inner
                }
                throw "Unexpected operator '$($Token.Value)'."
            }
        }

        switch -CaseSensitive ($Token.Value) {
            'true' { return $true }
            'false' { return $false }
            'null' { return $null }
        }

        $IsCall = $State.Index -lt $State.Tokens.Count -and $State.Tokens[$State.Index].Value -eq '('
        if (-not $IsCall) {
            return & $State.Resolver $Token.Value
        }

        $State.Index++
        if ($State.Index -ge $State.Tokens.Count -or $State.Tokens[$State.Index].Value -ne ')') {
            throw "Unsupported arguments for function '$($Token.Value)'."
        }
        $State.Index++
        switch ($Token.Value) {
            'always' { return $true }
            'success' { return $true }
            'cancelled' { return $false }
            'failure' { return $false }
        }
        throw "Unsupported function '$($Token.Value)'."
    }

    function Invoke-WorkflowExpression {
        <#
    .SYNOPSIS
        Evaluates a GitHub Actions expression subset against a context resolver.
    .DESCRIPTION
        Supports string, boolean, null, and number literals; dotted context paths; !, ==, !=, &&, ||,
        and parentheses; and the always, success, cancelled, and failure status functions. Anything
        else throws so that contract tests fail closed instead of misreading a condition.
    .PARAMETER Expression
        Expression text, with or without the ${{ }} wrapper.
    .PARAMETER Resolver
        Script block that maps a dotted context path to its value.
    .OUTPUTS
        [object] expression value.
    #>
        [CmdletBinding()]
        [OutputType([object])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Expression,

            [Parameter(Mandatory = $true)]
            [scriptblock]$Resolver
        )

        $Text = $Expression.Trim()
        if ($Text -match '(?s)^\$\{\{(?<body>.*)\}\}$') {
            $Text = $Matches['body']
        }

        $State = @{
            Tokens   = @(Get-WorkflowExpressionToken -Expression $Text)
            Index    = 0
            Resolver = $Resolver
        }
        $Value = Read-WorkflowExpressionNode -State $State -Level 0
        if ($State.Index -lt $State.Tokens.Count) {
            throw "Unexpected token '$($State.Tokens[$State.Index].Value)'."
        }

        return $Value
    }

    function New-WorkflowEventResolver {
        <#
    .SYNOPSIS
        Builds a context resolver for one event scenario.
    .DESCRIPTION
        Resolves github.* from the scenario. Every needs output resolves to 'true', every needs result
        to 'success', every input to true, and every secret to a sentinel, so only the event gate can
        deny a condition.
    .PARAMETER Scenario
        Hashtable with EventName and an optional HeadRepository key whose value may be null.
    .OUTPUTS
        [scriptblock] resolver for Invoke-WorkflowExpression.
    #>
        [CmdletBinding()]
        [OutputType([scriptblock])]
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Scenario
        )

        $GitHubEvent = @{}
        if ($Scenario.Contains('HeadRepository')) {
            $GitHubEvent['pull_request'] = @{ head = @{ repo = $Scenario['HeadRepository'] } }
        }
        $Context = @{
            github = @{
                event_name = $Scenario['EventName']
                repository = 'microsoft/hve-core'
                event      = $GitHubEvent
            }
        }
        $SecretSentinel = $script:SecretSentinel

        return {
            param([string]$Path)

            $Segments = $Path.Split('.')
            switch ($Segments[0]) {
                'needs' { if ($Segments[-1] -eq 'result') { return 'success' } else { return 'true' } }
                'inputs' { return $true }
                'secrets' { return $SecretSentinel }
            }

            $Node = $Context
            foreach ($Segment in $Segments) {
                if ($Node -isnot [System.Collections.IDictionary] -or -not $Node.Contains($Segment)) {
                    return $null
                }
                $Node = $Node[$Segment]
            }

            return $Node
        }.GetNewClosure()
    }

    function Get-TokenReachableJob {
        <#
    .SYNOPSIS
        Finds jobs that can reach the custom eval token directly or through needs.
    .PARAMETER Workflow
        Parsed workflow document.
    .OUTPUTS
        [string[]] sorted job IDs that reference the token, inherit secrets, or need such a job.
    #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [System.Collections.IDictionary]$Workflow
        )

        $TokenReference = 'secrets\.copilot[-_]github[-_]token|secrets\s*\[|toJSON\(\s*secrets\s*\)'
        $Reachable = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($Job in $Workflow['jobs'].GetEnumerator()) {
            $JobJson = $Job.Value | ConvertTo-Json -Depth 30 -Compress
            if ($JobJson -match $TokenReference -or [string]$Job.Value['secrets'] -eq 'inherit') {
                [void]$Reachable.Add([string]$Job.Key)
            }
        }

        do {
            $Added = $false
            foreach ($Job in $Workflow['jobs'].GetEnumerator()) {
                if ($Reachable.Contains([string]$Job.Key)) { continue }
                foreach ($Need in @($Job.Value['needs'])) {
                    if ($null -ne $Need -and $Reachable.Contains([string]$Need)) {
                        [void]$Reachable.Add([string]$Job.Key)
                        $Added = $true
                        break
                    }
                }
            }
        } while ($Added)

        return @($Reachable | Sort-Object)
    }

    function Get-CredentialGateViolation {
        <#
    .SYNOPSIS
        Finds token-reachable jobs whose condition does not enforce the trusted-event gate.
    .PARAMETER Workflow
        Parsed workflow document.
    .PARAMETER UntrustedScenario
        Event scenarios in which every token-reachable job must be skipped.
    .PARAMETER TrustedScenario
        Event scenarios in which every token-reachable job must remain eligible to run.
    .OUTPUTS
        [string[]] containing credential gate violations.
    #>
        [CmdletBinding()]
        [OutputType([string[]])]
        param(
            [Parameter(Mandatory = $true)]
            [System.Collections.IDictionary]$Workflow,

            [Parameter(Mandatory = $false)]
            [hashtable[]]$UntrustedScenario = @(),

            [Parameter(Mandatory = $false)]
            [hashtable[]]$TrustedScenario = @()
        )

        $Violations = [System.Collections.Generic.List[string]]::new()
        $SameRepositoryPredicate = 'github.event.pull_request.head.repo.full_name == github.repository'

        if ($Workflow.Contains('env') -and ($Workflow['env'] | ConvertTo-Json -Depth 10 -Compress) -match 'secrets') {
            $Violations.Add('workflow-env-secret')
        }

        foreach ($JobId in (Get-TokenReachableJob -Workflow $Workflow)) {
            $Condition = [string]$Workflow['jobs'][$JobId]['if']
            if ([string]::IsNullOrWhiteSpace($Condition)) {
                $Violations.Add("ungated:$JobId")
                continue
            }

            if (-not ($Condition -replace '\s+', ' ').Contains($SameRepositoryPredicate)) {
                $Violations.Add("missing-same-repository-predicate:$JobId")
            }

            foreach ($Scenario in $UntrustedScenario) {
                $Result = Invoke-WorkflowExpression -Expression $Condition -Resolver (New-WorkflowEventResolver -Scenario $Scenario)
                if (Test-WorkflowExpressionTruthy -Value $Result) {
                    $Violations.Add("runs-untrusted:${JobId}:$($Scenario['Name'])")
                }
            }

            foreach ($Scenario in $TrustedScenario) {
                $Result = Invoke-WorkflowExpression -Expression $Condition -Resolver (New-WorkflowEventResolver -Scenario $Scenario)
                if (-not (Test-WorkflowExpressionTruthy -Value $Result)) {
                    $Violations.Add("blocks-trusted:${JobId}:$($Scenario['Name'])")
                }
            }
        }

        return $Violations.ToArray()
    }

    $script:SecretSentinel = 'copilot-token-sentinel'
    $script:WorkflowRoot = Join-Path $PSScriptRoot '../../../.github/workflows'
    $script:AggregateWorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/pr-validation.yml'
    $script:AggregateWorkflow = Get-Content -Raw -Path $script:AggregateWorkflowPath | ConvertFrom-Yaml

    # Every aggregate job that scopes work by change range, mapped to its reusable workflow file.
    $script:ChangedFileSelectorJobs = @{}
    foreach ($JobEntry in $script:AggregateWorkflow['jobs'].GetEnumerator()) {
        $With = $JobEntry.Value['with']
        if ($With -isnot [System.Collections.IDictionary]) { continue }
        if ($With['changed-files-only'] -eq $true -or $With.Contains('change-mode')) {
            $script:ChangedFileSelectorJobs[[string]$JobEntry.Key] = Split-Path -Leaf ([string]$JobEntry.Value['uses'])
        }
    }
}

Describe 'Trusted checkout contract' -Tag 'Unit' {
    BeforeAll {
        # Inline copies stay byte-identical per shell so a weakened comparison in any copy fails here.
        $script:CanonicalHeadVerificationBodies = @{
            pwsh = @'
$actualHeadSha = (git rev-parse HEAD).Trim()
if ($env:EXPECTED_HEAD_SHA -cnotmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64})$' -or $actualHeadSha -cne $env:EXPECTED_HEAD_SHA) {
  Write-Output "::error::Checked-out commit $actualHeadSha does not match the resolved head commit."
  exit 1
}
'@ -replace "`r`n", "`n"
            bash = @'
actual_head_sha="$(git rev-parse HEAD)"
if [[ ! "${EXPECTED_HEAD_SHA}" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ || "${actual_head_sha}" != "${EXPECTED_HEAD_SHA}" ]]; then
  echo "::error::Checked-out commit ${actual_head_sha} does not match the resolved head commit."
  exit 1
fi
'@ -replace "`r`n", "`n"
        }
    }

    It 'Reports a checkout ref derived from caller inputs, including compound expressions' {
        $WorkflowPath = Join-Path $TestDrive 'input-derived-checkout.yml'
        @'
jobs:
    selector:
        runs-on: ubuntu-latest
        steps:
            - uses: actions/checkout@0000000000000000000000000000000000000000
              with:
                  ref: ${{ inputs.change-mode == 'range' && inputs.head-sha || github.sha }}
'@ | Set-Content -Path $WorkflowPath -Encoding utf8NoBOM

        Get-CheckoutTrustViolation -WorkflowPath $WorkflowPath | Should -Contain 'input-derived-checkout:selector'
    }

    It 'Never derives a checkout ref from caller inputs in any workflow' {
        $Violations = foreach ($WorkflowFile in Get-ChildItem -Path $script:WorkflowRoot -Filter '*.yml') {
            Get-CheckoutTrustViolation -WorkflowPath $WorkflowFile.FullName | ForEach-Object { "$($WorkflowFile.Name):$_" }
        }

        $Violations | Should -BeNullOrEmpty
    }

    It 'Checks out the event commit and verifies the resolved head before other steps in <Workflow> job <Job>' -ForEach $script:TrustedCheckoutSites {
        $Document = Get-Content -Raw -Path (Join-Path $script:WorkflowRoot $Workflow) | ConvertFrom-Yaml
        $Steps = @($Document['jobs'][$Job]['steps'])
        $CheckoutIndex = [array]::FindIndex($Steps, [Predicate[object]] { param($Step) [string]$Step['uses'] -like 'actions/checkout@*' })
        $CheckoutStep = $Steps[$CheckoutIndex]
        $VerifyStep = $Steps[$CheckoutIndex + 1]

        # With no ref or repository, actions/checkout resolves the event's trusted commit (github.sha).
        $CheckoutStep['with'].Contains('ref') | Should -BeFalse
        $CheckoutStep['with'].Contains('repository') | Should -BeFalse
        $CheckoutStep['with']['persist-credentials'] | Should -BeFalse
        $VerifyStep.Contains('if') | Should -BeFalse
        $VerifyStep['env']['EXPECTED_HEAD_SHA'] |
            Should -BeExactly "`${{ inputs.change-mode == 'range' && inputs.head-sha || inputs.change-mode != 'range' && github.sha || '' }}"
        $VerifyStep.Contains('uses') | Should -BeFalse
        [string]$VerifyStep['run'] | Should -Match 'git rev-parse HEAD'
        [string]$VerifyStep['run'] | Should -Match 'exit 1'
        [string]$VerifyStep['run'] | Should -Not -Match '\$\{\{'
    }

    It 'Uses the canonical head-verification body for its shell in <Workflow> job <Job>' -ForEach $script:TrustedCheckoutSites {
        $Document = Get-Content -Raw -Path (Join-Path $script:WorkflowRoot $Workflow) | ConvertFrom-Yaml
        $VerifyStep = @($Document['jobs'][$Job]['steps']) | Where-Object { $_['name'] -eq 'Verify resolved head commit' }
        $Shell = [string]$VerifyStep['shell']
        $Body = ([string]$VerifyStep['run']) -replace "`r`n", "`n"

        $script:CanonicalHeadVerificationBodies.Keys | Should -Contain $Shell
        $Body.Trim() | Should -BeExactly $script:CanonicalHeadVerificationBodies[$Shell]
    }

    It 'Lists every workflow job that verifies a resolved head commit' -ForEach @(@{ Sites = $script:TrustedCheckoutSites }) {
        $DiscoveredSites = foreach ($WorkflowFile in Get-ChildItem -Path $script:WorkflowRoot -Filter '*.yml') {
            $Document = Get-Content -Raw -Path $WorkflowFile.FullName | ConvertFrom-Yaml
            if ($Document -isnot [System.Collections.IDictionary] -or $Document['jobs'] -isnot [System.Collections.IDictionary]) { continue }

            foreach ($JobEntry in $Document['jobs'].GetEnumerator()) {
                $Steps = @($JobEntry.Value['steps'])
                if (@($Steps | Where-Object { $_ -is [System.Collections.IDictionary] -and $_['name'] -eq 'Verify resolved head commit' }).Count -gt 0) {
                    "$($WorkflowFile.Name):$($JobEntry.Key)"
                }
            }
        }
        $ListedSites = foreach ($Site in $Sites) { "$($Site.Workflow):$($Site.Job)" }

        @($DiscoveredSites | Sort-Object) | Should -BeExactly @($ListedSites | Sort-Object)
    }
}

Describe 'Aggregate changed-file workflow contract' -Tag 'Unit' {
    It 'Reports a selector job that bypasses the shared range contract' {
        $WorkflowPath = Join-Path $TestDrive 'bypassed-contract.yml'
        @'
jobs:
    selector:
        runs-on: ubuntu-latest
        steps:
            - run: git diff --name-only base..head
'@ | Set-Content -Path $WorkflowPath -Encoding utf8NoBOM

        $Violations = Get-WorkflowRangeContractViolation -WorkflowPath $WorkflowPath -SelectorJobId 'selector'

        $Violations | Should -Contain 'missing-range-contract:selector:needs.change-range.outputs.mode'
        $Violations | Should -Contain 'missing-range-contract:selector:needs.change-range.outputs.base-sha'
        $Violations | Should -Contain 'missing-range-contract:selector:needs.change-range.outputs.head-sha'
    }

    It 'Reports a selector job that reintroduces a moving-ref fallback' {
        $WorkflowPath = Join-Path $TestDrive 'moving-ref-fallback.yml'
        @'
jobs:
    selector:
        needs: change-range
        runs-on: ubuntu-latest
        env:
            MODE: ${{ needs.change-range.outputs.mode }}
            BASE_SHA: ${{ needs.change-range.outputs.base-sha }}
            HEAD_SHA: ${{ needs.change-range.outputs.head-sha }}
        steps:
            - run: git diff --name-only origin/main..HEAD
'@ | Set-Content -Path $WorkflowPath -Encoding utf8NoBOM

        $Violations = Get-WorkflowRangeContractViolation -WorkflowPath $WorkflowPath -SelectorJobId 'selector'

        $Violations | Should -Contain 'moving-ref-fallback:selector'
    }

    It 'Routes every changed-file aggregate job through the range contract' {
        $ChangedFileJobs = @($script:ChangedFileSelectorJobs.Keys)
        $ChangedFilesOnlyJobs = @(
            $script:AggregateWorkflow['jobs'].GetEnumerator() |
                Where-Object { $_.Value['with'] -is [System.Collections.IDictionary] -and $_.Value['with']['changed-files-only'] -eq $true } |
                ForEach-Object { [string]$_.Key }
        )

        $ChangedFileJobs | Should -Not -BeNullOrEmpty
        foreach ($JobId in $ChangedFilesOnlyJobs) {
            $ChangedFileJobs | Should -Contain $JobId
        }
        Get-WorkflowRangeContractViolation -WorkflowPath $script:AggregateWorkflowPath -SelectorJobId $ChangedFileJobs |
            Should -BeNullOrEmpty
    }

    It 'Defines full-or-range inputs without moving-ref fallbacks in every changed-file workflow' {
        $WorkflowNames = @($script:ChangedFileSelectorJobs.Values | Sort-Object -Unique)

        $WorkflowNames | Should -Not -BeNullOrEmpty
        foreach ($WorkflowName in $WorkflowNames) {
            $WorkflowPath = Join-Path $PSScriptRoot "../../../.github/workflows/$WorkflowName"
            $WorkflowText = Get-Content -Raw -Path $WorkflowPath
            $Workflow = $WorkflowText | ConvertFrom-Yaml
            $Inputs = $Workflow['on']['workflow_call']['inputs']

            $Inputs['change-mode']['default'] | Should -BeExactly 'full' -Because "$WorkflowName must default to full validation"
            $Inputs.Contains('base-sha') | Should -BeTrue -Because "$WorkflowName must accept the resolved base"
            $Inputs.Contains('head-sha') | Should -BeTrue -Because "$WorkflowName must accept the resolved head"
            $WorkflowText | Should -Match 'inputs\.base-sha' -Because "$WorkflowName must use the resolved base"
            $WorkflowText | Should -Not -Match 'inputs\.base-branch|github\.base_ref|github\.event\.before|origin/main|origin/\$' -Because "$WorkflowName must not fall back to a moving ref"
        }
    }

    It 'Lets change-range errors fail the step unless the caller opts into soft-fail' {
        $Violations = foreach ($WorkflowName in @($script:ChangedFileSelectorJobs.Values | Sort-Object -Unique)) {
            $Workflow = Get-Content -Raw -Path (Join-Path $PSScriptRoot "../../../.github/workflows/$WorkflowName") | ConvertFrom-Yaml
            foreach ($JobEntry in $Workflow['jobs'].GetEnumerator()) {
                foreach ($Step in @($JobEntry.Value['steps'])) {
                    if ($Step -isnot [System.Collections.IDictionary]) { continue }
                    if ([string]$Step['run'] -notmatch 'CHANGE_MODE|BASE_SHA') { continue }
                    if ($Step['continue-on-error'] -is [bool] -and $Step['continue-on-error']) {
                        "$($WorkflowName):$($JobEntry.Key):$($Step['name'])"
                    }
                }
            }
        }

        $Violations | Should -BeNullOrEmpty
    }
    It 'Reports ms.date freshness as advisory in full mode for changed-files callers only' {
        $WorkflowRoot = Join-Path $PSScriptRoot '../../../.github/workflows'
        $Workflow = Get-Content -Raw -Path (Join-Path $WorkflowRoot 'msdate-freshness-check.yml') | ConvertFrom-Yaml
        $CheckStep = @($Workflow['jobs']['msdate-freshness']['steps']) | Where-Object { $_['name'] -eq 'Run ms.date freshness check' }
        $WeeklyWorkflow = Get-Content -Raw -Path (Join-Path $WorkflowRoot 'weekly-validation.yml') | ConvertFrom-Yaml
        $AggregateCaller = $script:AggregateWorkflow['jobs']['msdate-freshness']['with']
        $WeeklyCaller = @($WeeklyWorkflow['jobs'].Values | Where-Object { $_['uses'] -eq '$/.github/workflows/msdate-freshness-check.yml' })

        $CheckStep['run'] | Should -Match "(?s)CHANGED_FILES_ONLY -eq 'true' -and \`$env:INPUT_CHANGE_MODE -eq 'full'\) \{\s+Write-Output '::warning::[^']+'\s+& scripts/linting/Invoke-MsDateFreshnessCheck\.ps1 @params\s+exit 0\s+\}"
        $AggregateCaller['changed-files-only'] | Should -BeTrue
        $AggregateCaller['soft-fail'] | Should -BeFalse
        $WeeklyCaller | Should -HaveCount 1
        $WeeklyCaller[0]['with']['changed-files-only'] | Should -BeFalse
        $WeeklyCaller[0]['with']['soft-fail'] | Should -BeFalse
    }

    It 'Preserves repository-wide internal markdown-link validation' {
        $WorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/markdown-link-check.yml'
        $WorkflowText = Get-Content -Raw -Path $WorkflowPath

        $WorkflowText | Should -Match 'internal links are always validated repository-wide'
        $WorkflowText | Should -Match '\$params\[''ChangedFilesOnly''\] = \$true'
        $WorkflowText | Should -Match '\$params\[''BaseBranch''\] = \$env:INPUT_BASE_SHA'
    }

    It 'Scopes gitleaks to exact SHAs in range mode and to candidate history in full mode' {
        $WorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/gitleaks-scan.yml'
        $WorkflowText = Get-Content -Raw -Path $WorkflowPath
        $Workflow = $WorkflowText | ConvertFrom-Yaml
        $AllSteps = @($Workflow['jobs']['scan']['steps'])
        $ScanStep = $AllSteps | Where-Object { $_['id'] -eq 'gitleaks' }
        $UploadStep = @($AllSteps | Where-Object { $_['name'] -eq 'Upload SARIF to Security tab' })
        $NonUploadSteps = @($AllSteps | Where-Object { $_['name'] -ne 'Upload SARIF to Security tab' })
        $Inputs = $Workflow['on']['workflow_call']['inputs']

        $Inputs['change-mode']['default'] | Should -BeExactly 'full'
        $Inputs.Contains('log-opts') | Should -BeFalse
        $ScanStep['run'] | Should -Match ([regex]::Escape('"--log-opts=--diff-merges=first-parent ${INPUT_BASE_SHA}..${INPUT_HEAD_SHA}"'))
        $ScanStep['run'] | Should -Match "INPUT_CHANGE_MODE.*= 'full'"
        $ScanStep['run'] | Should -Match ([regex]::Escape('"--log-opts=--full-history --diff-filter=tuxdb --diff-merges=first-parent HEAD"'))
        $ScanStep['run'] | Should -Not -Match '--all'

        @($NonUploadSteps | ForEach-Object { $_['name'] }) | Should -Contain 'Verify resolved head commit'
        @($NonUploadSteps | ForEach-Object { $_['name'] }) | Should -Contain 'Run gitleaks scan'
        ($NonUploadSteps | ConvertTo-Json -Depth 10) | Should -Not -Match 'github\.event\.pull_request'

        $UploadStep | Should -HaveCount 1
        [string]$UploadStep[0]['if'] | Should -Match ([regex]::Escape("hashFiles('logs/gitleaks-results.sarif') != ''"))
        [string]$UploadStep[0]['if'] | Should -Match ([regex]::Escape("(github.event_name != 'pull_request' || github.event.pull_request.head.repo.full_name == github.repository)"))
        $UploadStep[0].Contains('continue-on-error') | Should -BeFalse
    }
}

Describe 'Credential boundary helpers' -Tag 'Unit' {
    BeforeAll {
        $script:MergeGroupResolver = New-WorkflowEventResolver -Scenario @{ EventName = 'merge_group' }
    }

    Context 'Expression evaluator' {
        It 'Coerces a missing value and false to the same number, as GitHub loose equality does' {
            Invoke-WorkflowExpression -Expression 'github.event.absent == false' -Resolver $script:MergeGroupResolver | Should -BeTrue
            Invoke-WorkflowExpression -Expression 'github.event.absent == github.repository' -Resolver $script:MergeGroupResolver | Should -BeFalse
            Invoke-WorkflowExpression -Expression "'Microsoft/HVE-Core' == github.repository" -Resolver $script:MergeGroupResolver | Should -BeTrue
        }

        It 'Returns operand values from && and ||' {
            Invoke-WorkflowExpression -Expression "`${{ github.event_name == 'pull_request' && 'yes' || 'no' }}" -Resolver $script:MergeGroupResolver | Should -BeExactly 'no'
            Invoke-WorkflowExpression -Expression "!cancelled() && always() && 'run'" -Resolver $script:MergeGroupResolver | Should -BeExactly 'run'
        }

        It 'Rejects unsupported syntax instead of guessing' {
            { Invoke-WorkflowExpression -Expression 'github.event.commits[0]' -Resolver $script:MergeGroupResolver } | Should -Throw
            { Invoke-WorkflowExpression -Expression "contains(github.ref, 'main')" -Resolver $script:MergeGroupResolver } | Should -Throw
        }
    }

    Context 'Token-reachable jobs' {
        It 'Reports token jobs that forget, bypass, or widen the trusted-event gate' -ForEach @(@{ Untrusted = @($script:CredentialEventScenarios | Where-Object { -not $_.Trusted }) }) {
            $ForkFlagPath = @('github', 'event', 'pull_request', 'head', 'repo', 'fork') -join '.'
            $Workflow = @{
                env  = @{ LEAKED = '${{ secrets.copilot-github-token }}' }
                jobs = @{
                    'direct-ungated' = @{ steps = @(@{ env = @{ COPILOT_GITHUB_TOKEN = '${{ secrets.copilot-github-token }}' } }) }
                    'transitive-always' = @{ needs = @('direct-ungated'); 'if' = 'always()' }
                    'fork-flag' = @{ needs = 'direct-ungated'; 'if' = "github.event_name == 'pull_request' && $ForkFlagPath == false" }
                    'inherited-secrets' = @{ uses = './.github/workflows/other.yml'; secrets = 'inherit'; 'if' = "github.event_name != 'merge_group'" }
                    'unprivileged' = @{ steps = @(@{ run = 'echo lint' }) }
                }
            }

            $Violations = Get-CredentialGateViolation -Workflow $Workflow -UntrustedScenario $Untrusted

            $Violations | Should -Contain 'workflow-env-secret'
            $Violations | Should -Contain 'ungated:direct-ungated'
            $Violations | Should -Contain 'missing-same-repository-predicate:transitive-always'
            $Violations | Should -Contain 'runs-untrusted:transitive-always:a merge group'
            $Violations | Should -Contain 'missing-same-repository-predicate:fork-flag'
            $Violations | Should -Contain 'runs-untrusted:fork-flag:a pull request whose head repository was deleted'
            $Violations | Should -Not -Contain 'runs-untrusted:fork-flag:a fork pull request'
            $Violations | Should -Contain 'runs-untrusted:inherited-secrets:a push'
            ($Violations -join "`n") | Should -Not -Match 'unprivileged'
        }

        It 'Never uses the fail-open fork flag in pr-validation.yml' {
            Get-Content -Raw -Path (Join-Path $script:WorkflowRoot 'pr-validation.yml') | Should -Not -Match 'head\.repo\.fork'
        }
    }
}

Describe 'Locked dependency audit routing' -Tag 'Unit' {
    BeforeAll {
        $script:SelectorPath = Join-Path $PSScriptRoot '../../ci/Select-ChangedWork.ps1'
        . $script:SelectorPath
    }

    It 'Discovers skill and scanner roots for audits without broadening Python matrices' {
        $fixture = Join-Path $TestDrive 'selector-audit-discovery'
        foreach ($directory in @(
                '.github/skills/example'
                'plugins/base/skills/example'
                'scripts/tools/pip-audit'
                'node_modules/ignored'
                '.venv/ignored'
                '.copilot-tracking/ignored'
            )) {
            $root = Join-Path $fixture $directory
            New-Item -ItemType Directory -Path $root -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $root 'pyproject.toml') -Value '' -Encoding utf8NoBOM
        }

        $result = Select-ChangedWork -Mode 'full' -BaseSha '' -HeadSha '' -RepoRoot $fixture

        @($result.'pip-audit-dirs') | Should -BeExactly @('.github/skills/example', 'plugins/base/skills/example', 'scripts/tools/pip-audit')
        @($result.'python-lint-dirs') | Should -BeExactly @('.github/skills/example', 'plugins/base/skills/example')
        @($result.'pytest-dirs') | Should -BeExactly @('.github/skills/example', 'plugins/base/skills/example')
        @($result.'fuzz-dirs') | Should -BeNullOrEmpty
    }

    It 'Preserves project identity with <Platform> separators' -ForEach @(
        @{
            Platform = 'Windows'
            NativePath = 'scripts\example\project'
            NativeSeparator = [char]'\'
        }
        @{
            Platform = 'POSIX'
            NativePath = 'scripts/example/project'
            NativeSeparator = [char]'/'
        }
    ) {
        $normalized = ConvertTo-WorkflowPosixPath -Path $NativePath -NativeSeparator $NativeSeparator
        $normalized | Should -BeExactly 'scripts/example/project'
        Assert-WorkflowProjectDirectory -Path $normalized | Should -BeExactly $normalized

        if ($Platform -eq 'POSIX') {
            $unsafe = ConvertTo-WorkflowPosixPath -Path 'scripts\example\project' -NativeSeparator $NativeSeparator
            { Assert-WorkflowProjectDirectory -Path $unsafe } | Should -Throw '*backslash*'
        }
    }

    It 'Routes every matrix through selector outputs with fail-closed gate consistency' {
        $routes = @(
            @{
                Job = 'python-lint'
                Has = 'has-python-lint'
                Directories = 'python-lint-dirs'
                Needs = @('change-range', 'osv-lockfile-gate')
            }
            @{
                Job = 'pytest'
                Has = 'has-pytest'
                Directories = 'pytest-dirs'
                Needs = @('change-range', 'osv-lockfile-gate')
            }
            @{
                Job = 'fuzz-tests'
                Has = 'has-fuzz'
                Directories = 'fuzz-dirs'
                Needs = @('change-range', 'osv-lockfile-gate')
            }
            @{
                Job = 'pip-audit'
                Has = 'has-pip-audit'
                Directories = 'pip-audit-dirs'
                Needs = @('change-range', 'osv-lockfile-gate')
            }
            @{
                Job = 'node-tests'
                Has = 'has-node-tests'
                Directories = 'node-test-dirs'
                Needs = @('change-range', 'discover-node-projects', 'osv-lockfile-gate')
            }
        )
        $select = @($script:AggregateWorkflow['jobs']['change-range']['steps'] | Where-Object { $_['id'] -eq 'select' })[0]
        $select['shell'] | Should -BeExactly 'pwsh'
        [string]$select['run'] | Should -Match 'Select-ChangedWork\.ps1'
        [string]$select['run'] | Should -Not -Match '\$\{\{'

        foreach ($route in $routes) {
            $job = $script:AggregateWorkflow['jobs'][$route.Job]
            @($job['needs']) | Should -BeExactly $route.Needs
            [string]$job['if'] | Should -BeExactly "needs.change-range.outputs.$($route.Has) == 'true'"
            [string]$job['strategy']['matrix']['directory'] |
                Should -BeExactly "`${{ fromJson(needs.change-range.outputs.$($route.Directories)) }}"
            $job['strategy']['fail-fast'] | Should -BeFalse
            $job['with']['changed-files-only'] | Should -BeFalse
        }

        [string]$script:AggregateWorkflow['jobs']['change-range']['outputs']['has-eval-contracts'] |
            Should -BeExactly '${{ steps.select.outputs.has-eval-contracts }}'
        [string]$script:AggregateWorkflow['jobs']['change-range']['outputs']['has-publisher-digest'] |
            Should -BeExactly '${{ steps.select.outputs.has-publisher-digest }}'
        $evalContracts = $script:AggregateWorkflow['jobs']['eval-contracts']
        @($evalContracts['needs']) | Should -BeExactly @('change-range', 'osv-lockfile-gate')
        [string]$evalContracts['if'] | Should -BeExactly "needs.change-range.outputs.has-eval-contracts == 'true'"
        [string]$evalContracts['uses'] | Should -BeExactly ('$/' + '.github/workflows/evals.yml')
        $evalContracts['with']['soft-fail'] | Should -BeFalse
        [string]$evalContracts['permissions']['contents'] | Should -BeExactly 'read'

        $script:AggregateWorkflow['jobs'].Contains('discover-python-projects') | Should -BeFalse
        $script:AggregateWorkflow['jobs'].Contains('discover-python-audit-projects') | Should -BeFalse
        $gate = $script:AggregateWorkflow['jobs']['pr-validation-success']
        $verify = @($gate['steps'] | Where-Object { $_['name'] -eq 'Verify all jobs succeeded' })[0]
        [string]$verify['env']['HAS_PYTHON_LINT'] | Should -BeExactly '${{ needs.change-range.outputs.has-python-lint }}'
        [string]$verify['env']['HAS_PYTEST'] | Should -BeExactly '${{ needs.change-range.outputs.has-pytest }}'
        [string]$verify['env']['HAS_FUZZ'] | Should -BeExactly '${{ needs.change-range.outputs.has-fuzz }}'
        [string]$verify['env']['HAS_PIP_AUDIT'] | Should -BeExactly '${{ needs.change-range.outputs.has-pip-audit }}'
        [string]$verify['env']['HAS_NODE_TESTS'] | Should -BeExactly '${{ needs.change-range.outputs.has-node-tests }}'
        [string]$verify['env']['HAS_EVAL_CONTRACTS'] | Should -BeExactly '${{ needs.change-range.outputs.has-eval-contracts }}'
        [string]$verify['env']['HAS_PUBLISHER_DIGEST'] | Should -BeExactly '${{ needs.change-range.outputs.has-publisher-digest }}'
        @($gate['needs']) | Should -Not -Contain 'discover-python-projects'
        @($gate['needs']) | Should -Not -Contain 'discover-python-audit-projects'
        @($gate['needs']) | Should -Contain 'eval-contracts'
        @($gate['needs']) | Should -Contain 'osv-lockfile-gate'
        @($gate['needs']) | Should -Contain 'publisher-toolchain-digest'
        @($gate['needs']) | Should -Contain 'gate-completeness-check'
    }

    It 'Executes the aggregate result gate against fail-closed synthetic needs' {
        $gate = $script:AggregateWorkflow['jobs']['pr-validation-success']
        $verify = @($gate['steps'] | Where-Object { $_['name'] -eq 'Verify all jobs succeeded' })[0]
        $stepBody = [string]$verify['run']
        $selectorJobs = [ordered]@{
            'python-lint'                = 'HAS_PYTHON_LINT'
            'pytest'                     = 'HAS_PYTEST'
            'fuzz-tests'                 = 'HAS_FUZZ'
            'pip-audit'                  = 'HAS_PIP_AUDIT'
            'node-tests'                 = 'HAS_NODE_TESTS'
            'eval-contracts'             = 'HAS_EVAL_CONTRACTS'
            'publisher-toolchain-digest' = 'HAS_PUBLISHER_DIGEST'
        }

        function New-GateNeeds {
            $needs = [ordered]@{}
            foreach ($job in @($gate['needs'])) {
                $result = if ($selectorJobs.Contains($job)) { 'skipped' } else { 'success' }
                $needs[$job] = [ordered]@{ result = $result }
            }
            return $needs
        }

        function Invoke-GateStep {
            param(
                [Parameter(Mandatory)]
                [System.Collections.IDictionary]$Needs,
                [hashtable]$FlagOverrides = @{}
            )

            $flags = [ordered]@{
                HAS_PYTHON_LINT     = 'false'
                HAS_PYTEST          = 'false'
                HAS_FUZZ            = 'false'
                HAS_PIP_AUDIT       = 'false'
                HAS_NODE_TESTS      = 'false'
                HAS_EVAL_CONTRACTS  = 'false'
                HAS_PUBLISHER_DIGEST = 'false'
            }
            foreach ($key in $FlagOverrides.Keys) {
                $flags[$key] = [string]$FlagOverrides[$key]
            }
            $variables = [ordered]@{
                NEEDS_JSON = ($Needs | ConvertTo-Json -Depth 5 -Compress)
            }
            foreach ($key in $flags.Keys) {
                $variables[$key] = [string]$flags[$key]
            }

            $previous = @{}
            try {
                foreach ($key in $variables.Keys) {
                    $previous[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
                    [Environment]::SetEnvironmentVariable($key, [string]$variables[$key], 'Process')
                }
                $output = @(& bash -c $stepBody 2>&1)
                return [pscustomobject]@{
                    ExitCode = $LASTEXITCODE
                    Output   = $output -join "`n"
                }
            }
            finally {
                foreach ($key in $previous.Keys) {
                    [Environment]::SetEnvironmentVariable($key, $previous[$key], 'Process')
                }
            }
        }

        (Invoke-GateStep -Needs (New-GateNeeds)).ExitCode | Should -Be 0

        foreach ($job in @($gate['needs'])) {
            $needs = New-GateNeeds
            [void]$needs.Remove($job)
            (Invoke-GateStep -Needs $needs).ExitCode | Should -Not -Be 0
        }

        $needs = New-GateNeeds
        $needs['osv-lockfile-gate'].result = 'skipped'
        (Invoke-GateStep -Needs $needs).ExitCode | Should -Not -Be 0

        $needs = New-GateNeeds
        $needs['pester-tests'].result = 'skipped'
        (Invoke-GateStep -Needs $needs).ExitCode | Should -Not -Be 0

        $needs = New-GateNeeds
        [void]$needs.Remove('pester-tests')
        (Invoke-GateStep -Needs $needs).ExitCode | Should -Not -Be 0

        (Invoke-GateStep -Needs (New-GateNeeds) -FlagOverrides @{ HAS_PYTEST = '' }).ExitCode |
            Should -Not -Be 0

        $needs = New-GateNeeds
        $blocked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        [void]$blocked.Add('change-range')
        do {
            $added = $false
            foreach ($jobEntry in $script:AggregateWorkflow['jobs'].GetEnumerator()) {
                if ($jobEntry.Key -ceq 'pr-validation-success' -or $blocked.Contains([string]$jobEntry.Key)) {
                    continue
                }
                if (@($jobEntry.Value['needs']) | Where-Object { $blocked.Contains([string]$_) }) {
                    [void]$blocked.Add([string]$jobEntry.Key)
                    $added = $true
                }
            }
        } while ($added)
        foreach ($job in $blocked) {
            if ($needs.Contains($job)) {
                $needs[$job].result = 'skipped'
            }
        }
        (Invoke-GateStep -Needs $needs).ExitCode | Should -Not -Be 0

        (Invoke-GateStep -Needs (New-GateNeeds) -FlagOverrides @{ HAS_PYTEST = 'true' }).ExitCode |
            Should -Not -Be 0
    }

    It 'Fails fuzz validation closed when results are invalid or non-zero' {
        $workflow = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot 'fuzz-tests.yml') | ConvertFrom-Yaml
        $steps = @($workflow['jobs']['fuzz']['steps'])
        $harness = @($steps | Where-Object { $_['name'] -eq 'Check for fuzz harness' })[0]
        [string]$harness['run'] | Should -Match "INPUT_CHANGED_FILES_ONLY -eq 'false'"
        [string]$harness['run'] | Should -Match 'does not contain tests/fuzz_harness\.py'
        [string]$harness['run'] | Should -Match 'exit 1'

        $upload = @($steps | Where-Object { $_['name'] -eq 'Upload crash artifacts' })[0]
        [string]$upload['if'] |
            Should -BeExactly "always() && env.SHOULD_FUZZ == 'true' && steps.fuzz.outputs.crash_count != '' && steps.fuzz.outputs.crash_count != '0'"

        $verify = @($steps | Where-Object { $_['name'] -eq 'Verify fuzz test results' })[0]
        [string]$verify['if'] | Should -BeExactly "always() && env.SHOULD_FUZZ == 'true' && !inputs.soft-fail"
        [string]$verify['run'] | Should -Match 'IsNullOrWhiteSpace\(\$env:FUZZ_CRASH_COUNT\)'
        [string]$verify['run'] | Should -Match 'FUZZ_CRASH_COUNT -notmatch.*\\d\+'
        [string]$verify['run'] | Should -Match '\[int\]\$env:FUZZ_CRASH_COUNT -gt 0'
        [string]$verify['run'] | Should -Match "FUZZ_OUTCOME -ne 'success'"
        [string]$verify['run'] | Should -Match "FUZZ_EXIT_CODE -ne '0'"
    }

    It 'Rejects failed or empty reusable-workflow lock exports and removes partial requirements' {
        # The workflow export is mocked; this test lane does not require uv.
        function uv { }
        $workflow = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot 'pip-audit.yml') | ConvertFrom-Yaml
        $export = @($workflow['jobs']['pip-audit']['steps'] | Where-Object { $_['name'] -eq 'Export locked dependencies' })[0]
        [string]$export['run'] | Should -Match 'uv export --locked'
        [string]$export['run'] | Should -Not -Match '--no-dev|--no-default-groups'
        $previousTemp = $env:RUNNER_TEMP
        $env:RUNNER_TEMP = $TestDrive
        try {
            foreach ($code in @(1, 0)) {
                Mock uv { '# incomplete export'; $global:LASTEXITCODE = $code }
                { & ([scriptblock]::Create([string]$export['run'])) } | Should -Throw 'Locked dependency export*'
                Test-Path -LiteralPath (Join-Path $TestDrive 'requirements.txt') | Should -BeFalse
            }
        } finally {
            $env:RUNNER_TEMP = $previousTemp
        }
        $audit = @($workflow['jobs']['pip-audit']['steps'] | Where-Object { $_['name'] -eq 'Run pip-audit' })[0]
        [string]$audit['run'] | Should -Match '(?s)finally\s*\{.*Remove-Item'
    }

    It 'Audits every tracked npm lock root exactly once' {
        $repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $package = Get-Content -Raw -LiteralPath (Join-Path $repositoryRoot 'package.json') |
            ConvertFrom-Json
        $trackedLocks = @(git -C $repositoryRoot ls-files -- 'package-lock.json' '**/package-lock.json')
        $LASTEXITCODE | Should -Be 0
        $expectedRoots = @($trackedLocks | ForEach-Object {
                $separator = $_.LastIndexOf('/')
                if ($separator -lt 0) { '.' } else { $_.Substring(0, $separator) }
            } | Sort-Object -CaseSensitive -Unique)

        $segments = @([string]$package.scripts.'audit:npm' -split '\s*&&\s*')
        $destinations = [System.Collections.Generic.List[string]]::new()
        foreach ($segment in $segments) {
            $match = [regex]::Match($segment, '^\s*npm\s+run\s+(?<name>[A-Za-z0-9:_-]+)\s*$')
            $match.Success | Should -BeTrue -Because "unsupported audit:npm sub-command '$segment'"
            $scriptName = $match.Groups['name'].Value
            $command = [string]$package.scripts.PSObject.Properties[$scriptName].Value
            $command | Should -Not -BeNullOrEmpty -Because "missing npm script '$scriptName'"
            $command | Should -Match '(^|\s)audit-ci(\s|$)' `
                -Because "$scriptName must invoke audit-ci"

            $directoryMatches = [regex]::Matches(
                $command,
                '(?:^|\s)--directory(?:=|\s+)(?:"(?<double>[^"]+)"|''(?<single>[^'']+)''|(?<plain>\S+))'
            )
            $directoryMatches.Count | Should -BeLessOrEqual 1 `
                -Because "$scriptName must resolve one audit destination"
            $directory = '.'
            if ($directoryMatches.Count -eq 1) {
                $directory = @(
                    $directoryMatches[0].Groups['double'].Value
                    $directoryMatches[0].Groups['single'].Value
                    $directoryMatches[0].Groups['plain'].Value
                ) | Where-Object { $_ } | Select-Object -First 1
            }

            $resolved = [System.IO.Path]::GetFullPath((Join-Path $repositoryRoot $directory))
            $relative = [System.IO.Path]::GetRelativePath($repositoryRoot, $resolved) -replace '\\', '/'
            $relative.StartsWith('../', [System.StringComparison]::Ordinal) | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $resolved 'package-lock.json') | Should -BeTrue `
                -Because "$scriptName must audit a tracked npm lock root"
            $destinations.Add($relative)
        }

        $duplicateRoots = @($destinations | Group-Object -CaseSensitive | Where-Object Count -ne 1 |
                ForEach-Object Name)
        $missingRoots = @($expectedRoots | Where-Object { $destinations -cnotcontains $_ })
        $unexpectedRoots = @($destinations | Where-Object { $expectedRoots -cnotcontains $_ })

        $duplicateRoots | Should -BeNullOrEmpty
        $missingRoots | Should -BeNullOrEmpty
        $unexpectedRoots | Should -BeNullOrEmpty
    }
}

Describe 'PR validation OSV lockfile gate' -Tag 'Unit', 'Security' {
    BeforeAll {
        $script:OsvGateJob = 'osv-lockfile-gate'
        $script:InstallRunPattern = '(?i)\bnpm\s+(ci|install)\b|\buv\s+sync\b|\bpip\s+install\b|install-skill-node-deps|\bInstall-(Module|PSModules)\b|Invoke-PSScriptAnalyzer\.ps1'
        $script:InstallUsesPattern = '(?i)setup-uv|setup-ps-modules|actions/cache'

        function Test-JobInstallsDependency {
            [CmdletBinding()]
            [OutputType([bool])]
            param(
                [Parameter(Mandatory = $true)]
                [AllowNull()]
                [object]$Job,

                [Parameter(Mandatory = $true)]
                [string]$WorkflowRoot,

                [Parameter(Mandatory = $true)]
                [int]$Depth
            )

            if ($Job -isnot [System.Collections.IDictionary] -or $Depth -gt 5) { return $false }

            foreach ($step in @($Job['steps'])) {
                if ($step -isnot [System.Collections.IDictionary]) { continue }
                $run = [string]$step['run']
                $uses = [string]$step['uses']
                if ($run -match $script:InstallRunPattern -or $uses -match $script:InstallUsesPattern) {
                    return $true
                }
                if ($uses -match '^actions/setup-node@' -and
                    $step['with'] -is [System.Collections.IDictionary] -and
                    $step['with'].Contains('cache')) {
                    return $true
                }
            }

            $called = [string]$Job['uses']
            if ($called -match '^\$/\.github/workflows/(.+\.yml)$') {
                $calleePath = Join-Path $WorkflowRoot $Matches[1]
                $callee = Get-Content -Raw -LiteralPath $calleePath | ConvertFrom-Yaml
                if ($callee -isnot [System.Collections.IDictionary] -or
                    $callee['jobs'] -isnot [System.Collections.IDictionary]) {
                    return $false
                }
                foreach ($calleeJob in $callee['jobs'].Values) {
                    if (Test-JobInstallsDependency -Job $calleeJob -WorkflowRoot $WorkflowRoot -Depth ($Depth + 1)) {
                        return $true
                    }
                }
            }

            return $false
        }

        function Get-OsvGateMissingJob {
            [CmdletBinding()]
            [OutputType([string[]])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$WorkflowPath,

                [Parameter(Mandatory = $true)]
                [string]$WorkflowRoot
            )

            $document = Get-Content -Raw -LiteralPath $WorkflowPath | ConvertFrom-Yaml
            $missing = [System.Collections.Generic.List[string]]::new()
            foreach ($job in $document['jobs'].GetEnumerator()) {
                if ($job.Key -in @($script:OsvGateJob, 'pr-validation-success')) { continue }
                if ((Test-JobInstallsDependency -Job $job.Value -WorkflowRoot $WorkflowRoot -Depth 0) -and
                    @($job.Value['needs']) -notcontains $script:OsvGateJob) {
                    $missing.Add($job.Key)
                }
            }
            return $missing.ToArray()
        }
    }

    It 'Runs the lockfile gate read-only without project dependencies or credentials' {
        $gate = $script:AggregateWorkflow['jobs'][$script:OsvGateJob]

        $gate | Should -Not -BeNullOrEmpty
        @($gate['permissions'].Keys) | Should -BeExactly @('contents')
        [string]$gate['permissions']['contents'] | Should -BeExactly 'read'
        (ConvertTo-Json -InputObject $gate -Depth 30 -Compress) | Should -Not -Match 'secrets\.|id-token'
        Test-JobInstallsDependency -Job $gate -WorkflowRoot $script:WorkflowRoot -Depth 0 |
            Should -BeFalse
        $checkout = @($gate['steps'] | Where-Object { [string]$_['uses'] -like 'actions/checkout@*' })
        $checkout | Should -HaveCount 1
        $checkout[0]['with']['persist-credentials'] | Should -BeFalse
    }

    It 'Blocks every PR validation job that installs or restores dependencies when the OSV gate fails' {
        Get-OsvGateMissingJob -WorkflowPath $script:AggregateWorkflowPath -WorkflowRoot $script:WorkflowRoot |
            Should -BeNullOrEmpty
    }

    It 'Classifies the PSScriptAnalyzer bootstrap as installation and gates it' {
        $job = $script:AggregateWorkflow['jobs']['psscriptanalyzer']

        Test-JobInstallsDependency -Job $job -WorkflowRoot $script:WorkflowRoot -Depth 0 |
            Should -BeTrue
        @($job['needs']) | Should -Contain $script:OsvGateJob
    }

    It 'Flags dependency installation that omits the OSV prerequisite' {
        $fixture = Join-Path $TestDrive 'osv-gate-omission.yml'
        @'
jobs:
  osv-lockfile-gate:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - run: echo scan
  unguarded-install:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - run: npm ci
  guarded-install:
    needs: osv-lockfile-gate
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - run: npm ci
  unguarded-reusable:
    permissions:
      contents: read
    uses: $/.github/workflows/pytest-tests.yml
  lint-only:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - run: echo lint
'@ | Set-Content -LiteralPath $fixture -Encoding utf8NoBOM

        $missing = Get-OsvGateMissingJob -WorkflowPath $fixture -WorkflowRoot $script:WorkflowRoot
        $missing | Should -Contain 'unguarded-install'
        $missing | Should -Contain 'unguarded-reusable'
        $missing | Should -Not -Contain 'guarded-install'
        $missing | Should -Not -Contain 'lint-only'
    }
}

Describe 'Coverage upload job scopes' -Tag 'Unit', 'Security' {
    It 'Isolates id-token in the five upload jobs and keeps test jobs read-only in <_>' -ForEach $script:TestWorkflowNames {
        $workflowName = $_
        $document = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot $workflowName) | ConvertFrom-Yaml
        $lanes = switch ($workflowName) {
            'pytest-tests.yml' { @(@{ TestJob = 'pytest'; UploadJob = 'codecov-upload' }) }
            'node-tests.yml' { @(@{ TestJob = 'node-tests'; UploadJob = 'codecov-upload' }) }
            'docusaurus-tests.yml' { @(@{ TestJob = 'docusaurus'; UploadJob = 'codecov-upload' }) }
            'pester-tests.yml' {
                @(
                    @{ TestJob = 'pester'; UploadJob = 'codecov-upload' }
                    @{ TestJob = 'pester-integration'; UploadJob = 'integration-codecov-upload' }
                )
            }
            default { throw "Unknown coverage workflow: $workflowName" }
        }
        $expectedUploadJobs = @($lanes | ForEach-Object { [string]$_['UploadJob'] } | Sort-Object -Unique)
        $idTokenJobs = @($document['jobs'].GetEnumerator() |
                Where-Object {
                    $_.Value['permissions'] -is [System.Collections.IDictionary] -and
                    [string]$_.Value['permissions']['id-token'] -ceq 'write'
                } |
                ForEach-Object { $_.Key } |
                Sort-Object)

        $idTokenJobs | Should -BeExactly $expectedUploadJobs
        foreach ($lane in $lanes) {
            $testPermissions = $document['jobs'][$lane.TestJob]['permissions']
            @($testPermissions.Keys) | Should -BeExactly @('contents')
            [string]$testPermissions['contents'] | Should -BeExactly 'read'

            $job = $document['jobs'][$lane.UploadJob]
            @($job['permissions'].Keys | Sort-Object) | Should -BeExactly @('contents', 'id-token')
            $uses = @($job['steps'] |
                    ForEach-Object { ([string]$_['uses']) -replace '@.*$', '' } |
                    Where-Object { $_ } |
                    Sort-Object -Unique)
            $uses | Should -BeExactly @('actions/checkout', 'actions/download-artifact', 'codecov/codecov-action')
            @($job['steps'] | Where-Object { $_.Contains('run') }) | Should -BeNullOrEmpty
        }
    }

    It 'Uploads <Flags> from <TestJob> through <UploadJob> with unchanged Codecov identity' -ForEach $script:CoverageLanes {
        $document = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot $Workflow) | ConvertFrom-Yaml
        $job = $document['jobs'][$UploadJob]
        $codecov = @($job['steps'] | Where-Object { [string]$_['uses'] -like 'codecov/codecov-action@*' })
        $download = @($job['steps'] | Where-Object { [string]$_['uses'] -like 'actions/download-artifact@*' })

        $document['jobs'][$TestJob]['outputs'].Contains('coverage-artifact-id') | Should -BeTrue
        @($job['needs']) | Should -Contain $TestJob
        [string]$job['if'] | Should -Match "needs\.$([regex]::Escape($TestJob))\.outputs\.coverage-artifact-id != ''"
        $download | Should -HaveCount 1
        [string]$download[0]['with']['artifact-ids'] |
            Should -BeExactly "`${{ needs.$TestJob.outputs.coverage-artifact-id }}"
        $codecov | Should -HaveCount 1
        $codecov[0]['with']['use_oidc'] | Should -BeTrue
        [string]$codecov[0]['with']['flags'] | Should -BeExactly $Flags
        [string]$codecov[0]['with']['name'] | Should -BeExactly $Name
    }

    It 'Keeps Node coverage artifacts unique by matrix entry and run attempt' {
        $workflow = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot 'node-tests.yml') | ConvertFrom-Yaml
        $step = @($workflow['jobs']['node-tests']['steps'] | Where-Object { $_['id'] -ceq 'artifact-name' })[0]

        [string]$step['run'] | Should -Match 'INPUT_WORKING_DIRECTORY'
        [string]$step['run'] | Should -Match 'GITHUB_RUN_ATTEMPT'
    }

    It 'Retains pytest artifact naming and emits coverage reports on failure' {
        $workflow = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot 'pytest-tests.yml') | ConvertFrom-Yaml
        $artifact = @($workflow['jobs']['pytest']['steps'] | Where-Object { $_['id'] -ceq 'coverage-artifact' })[0]
        $name = @($workflow['jobs']['pytest']['steps'] | Where-Object { $_['id'] -ceq 'artifact-name' })[0]

        [string]$artifact['if'] | Should -Match 'always\(\)'
        [string]$artifact['with']['path'] | Should -Match 'coverage\.xml'
        [string]$name['run'] | Should -Match 'INPUT_ARTIFACT_SUFFIX'
    }
}

Describe 'Publisher digest aggregate contract' -Tag 'Unit' {
    It 'Selects and gates the reusable publisher digest check fail-closed' {
        $range = $script:AggregateWorkflow['jobs']['change-range']
        $publisher = $script:AggregateWorkflow['jobs']['publisher-toolchain-digest']
        $aggregate = $script:AggregateWorkflow['jobs']['pr-validation-success']
        $verify = @($aggregate['steps'] | Where-Object { $_['name'] -eq 'Verify all jobs succeeded' })[0]

        [string]$range['outputs']['has-publisher-digest'] |
            Should -BeExactly '${{ steps.select.outputs.has-publisher-digest }}'
        @($publisher['needs']) | Should -BeExactly @('change-range', 'osv-lockfile-gate')
        [string]$publisher['if'] | Should -BeExactly "needs.change-range.outputs.has-publisher-digest == 'true'"
        [string]$publisher['uses'] | Should -BeExactly ('$/' + '.github/workflows/publisher-toolchain-digest.yml')
        @($publisher['permissions'].Keys) | Should -BeExactly @('contents')
        [string]$publisher['permissions']['contents'] | Should -BeExactly 'read'
        @($aggregate['needs']) | Should -Contain 'publisher-toolchain-digest'
        [string]$verify['env']['HAS_PUBLISHER_DIGEST'] |
            Should -BeExactly '${{ needs.change-range.outputs.has-publisher-digest }}'
        [string]$verify['run'] | Should -Match 'check_selector_job publisher-toolchain-digest "\$HAS_PUBLISHER_DIGEST"'
    }
}

Describe 'Aggregate merge-group ownership' -Tag 'Unit' {
    It 'Subscribes to checks requested for merge groups targeting main' {
        $MergeGroupTrigger = $script:AggregateWorkflow['on']['merge_group']

        @($MergeGroupTrigger['types']) | Should -Contain 'checks_requested'
        @($MergeGroupTrigger['branches']) | Should -Contain 'main'
    }

    It 'Uses event-safe concurrency without pull-request-only fields' {
        $ConcurrencyGroup = $script:AggregateWorkflow['concurrency']['group']

        $ConcurrencyGroup | Should -BeExactly '${{ github.workflow }}-${{ github.event_name == ''workflow_dispatch'' && github.run_id || github.ref }}'
        $ConcurrencyGroup | Should -Not -Match 'pull_request'
    }

    It 'Keeps aggregate concurrency distinct from every called reusable workflow' {
        function Expand-ConcurrencyGroup {
            param(
                [Parameter(Mandatory)]
                [string]$Template,
                [Parameter(Mandatory)]
                [string]$EventName
            )

            $context = @{
                github = @{
                    workflow   = 'PR Validation'
                    event_name = $EventName
                    run_id     = '424242'
                    ref        = if ($EventName -ceq 'pull_request') {
                        'refs/pull/3665/merge'
                    }
                    elseif ($EventName -ceq 'merge_group') {
                        'refs/heads/gh-readonly-queue/main/pr-3665'
                    }
                    else {
                        'refs/heads/main'
                    }
                    event      = @{
                        pull_request = if ($EventName -ceq 'pull_request') { @{ number = 3665 } } else { $null }
                    }
                }
            }
            $resolver = {
                param([string]$Path)
                $node = $context
                foreach ($segment in $Path.Split('.')) {
                    if ($node -isnot [System.Collections.IDictionary] -or -not $node.Contains($segment)) {
                        return $null
                    }
                    $node = $node[$segment]
                }
                return $node
            }.GetNewClosure()

            return [regex]::Replace($Template, '\$\{\{(?<expression>.*?)\}\}', {
                    param($match)
                    [string](Invoke-WorkflowExpression `
                            -Expression $match.Groups['expression'].Value -Resolver $resolver)
                })
        }

        $calledWorkflows = @(
            $script:AggregateWorkflow['jobs'].Values |
                ForEach-Object { [string]$_['uses'] } |
                Where-Object { $_ -match '^\$/\.github/workflows/.+\.yml$' } |
                ForEach-Object { $_ -replace '^\$/\.github/workflows/', '' } |
                Sort-Object -Unique
        )
        $calledWorkflows | Should -Contain 'evals.yml'
        $calledWorkflows | Should -Contain 'publisher-toolchain-digest.yml'

        $callerTemplate = [string]$script:AggregateWorkflow['concurrency']['group']
        foreach ($eventName in @('pull_request', 'merge_group', 'workflow_dispatch')) {
            $callerGroup = Expand-ConcurrencyGroup -Template $callerTemplate -EventName $eventName
            foreach ($workflowName in $calledWorkflows) {
                $workflow = Get-Content -Raw -LiteralPath (Join-Path $script:WorkflowRoot $workflowName) |
                    ConvertFrom-Yaml
                if (-not $workflow.Contains('concurrency') -or
                    -not $workflow['concurrency'].Contains('group')) {
                    continue
                }
                $calleeTemplate = [string]$workflow['concurrency']['group']
                $calleeGroup = Expand-ConcurrencyGroup -Template $calleeTemplate -EventName $eventName
                $calleeGroup | Should -Not -BeExactly $callerGroup `
                    -Because "$workflowName must not deadlock with pr-validation.yml for $eventName"
            }
        }
    }

    It 'Exposes one resolver-owned immutable range decision' {
        $RangeJob = $script:AggregateWorkflow['jobs']['change-range']
        $ResolveStep = @($RangeJob['steps']) | Where-Object { $_['id'] -eq 'resolve' }
        $CheckoutStep = @($RangeJob['steps']) | Where-Object { $_['uses'] -like 'actions/checkout@*' }

        $RangeJob['outputs']['mode'] | Should -BeExactly '${{ steps.resolve.outputs.mode }}'
        $RangeJob['outputs']['base-sha'] | Should -BeExactly '${{ steps.resolve.outputs.base-sha }}'
        $RangeJob['outputs']['head-sha'] | Should -BeExactly '${{ steps.resolve.outputs.head-sha }}'
        $CheckoutStep['with']['ref'] | Should -BeExactly '${{ github.sha }}'
        $ResolveStep['env']['EVENT_NAME'] | Should -BeExactly '${{ github.event_name }}'
        $ResolveStep['env']['BASE_SHA'] | Should -Match "event_name == 'merge_group'.*merge_group\.base_sha"
        $ResolveStep['env']['BASE_SHA'] | Should -Not -Match 'pull_request\.base'
        $ResolveStep['env']['HEAD_SHA'] | Should -Match "event_name == 'merge_group'.*merge_group\.head_sha.*\|\| github\.sha"
        $ResolveStep['env']['PR_HEAD_SHA'] | Should -Match "event_name == 'pull_request'.*pull_request\.head\.sha"
        $ResolveStep['env']['DEFAULT_BRANCH'] | Should -BeExactly '${{ github.event.repository.default_branch }}'
        $ResolveStep['run'] | Should -Match 'scripts/ci/Resolve-WorkflowChangeRange\.ps1'
        $ResolveStep['run'] | Should -Not -Match '\$\{\{'
    }

    It 'Keeps the resolver in the stable aggregate gate' {
        @($script:AggregateWorkflow['jobs']['pr-validation-success']['needs']) | Should -Contain 'change-range'
    }

    It 'Keeps release-promotion checks limited to pull requests' {
        $GateSteps = @($script:AggregateWorkflow['jobs']['gate-completeness-check']['steps'])
        $PromotionSteps = @($GateSteps | Where-Object { $_['name'] -like 'Validate * promotion intent*' })

        $PromotionSteps | Should -HaveCount 2
        foreach ($PromotionStep in $PromotionSteps) {
            $PromotionStep['if'] | Should -Match "github\.event_name == 'pull_request'"
        }
    }

    It 'Bounds the write scopes and secrets reachable from merge_group' {
        # merge_group runs fork-originated code in the base-repository context, so every write grant is deliberate.
        $ExpectedWriteGrants = @(
            'action-pin-provenance-scan=security-events'
            'action-version-consistency-scan=security-events'
            'adr-consistency-validation=security-events'
            'codeql=security-events'
            'copilot-otel-runtime-tests=id-token'
            'dangerous-workflow-check=security-events'
            'dependency-pinning-check=security-events'
            'docusaurus-tests=id-token'
            'gitleaks-scan=security-events'
            'node-tests=id-token'
            'pester-tests=id-token'
            'pytest=id-token'
            'tool-version-consistency-scan=security-events'
            'workflow-permissions-check=security-events'
            'workflow-runner-check=security-events'
            'workflow-validation-scan=security-events'
            'zizmor-scan=security-events'
        )
        $TopLevelPermissions = $script:AggregateWorkflow['permissions']
        $NonMapPermissionJobs = [System.Collections.Generic.List[string]]::new()
        $ActualWriteGrants = foreach ($JobEntry in $script:AggregateWorkflow['jobs'].GetEnumerator()) {
            $Permissions = $JobEntry.Value['permissions']
            if ($null -eq $Permissions) { continue }
            if ($Permissions -isnot [System.Collections.IDictionary]) {
                $NonMapPermissionJobs.Add($JobEntry.Key)
                continue
            }

            foreach ($Scope in $Permissions.GetEnumerator()) {
                if ([string]$Scope.Value -eq 'write') { "$($JobEntry.Key)=$($Scope.Key)" }
            }
        }
        $AggregateText = Get-Content -Raw -Path $script:AggregateWorkflowPath
        $SecretNames = @([regex]::Matches($AggregateText, 'secrets\.([A-Za-z0-9_]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)

        $NonMapPermissionJobs | Should -BeNullOrEmpty
        $TopLevelPermissions | Should -BeOfType [System.Collections.IDictionary]
        @($TopLevelPermissions.Keys) | Should -BeExactly @('contents')
        $TopLevelPermissions['contents'] | Should -BeExactly 'read'
        @($ActualWriteGrants | Sort-Object) | Should -BeExactly @($ExpectedWriteGrants | Sort-Object)
        $SecretNames | Should -BeNullOrEmpty
        $AggregateText | Should -Not -Match 'secrets:\s*inherit'
    }
}
