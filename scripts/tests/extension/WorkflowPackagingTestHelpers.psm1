# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# WorkflowPackagingTestHelpers.psm1
# Purpose: Shared YAML inspection and Bash workflow-step fixture helpers for
# packaging and release contract Pester suites.

#Requires -Version 7.4

if (-not (Get-Module -Name 'WorkflowShellHelpers')) {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Global
}

$script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$script:WorkflowDirectory = Join-Path $script:RepositoryRoot '.github/workflows'
$script:CachedShellEnvironments = @{}

function Get-CachedWorkflowShellEnvironment {
    <#
    .SYNOPSIS
    Returns the cached Bash 4+ and required tool environment for workflow-step fixtures.
    .PARAMETER RequiredTools
    Required tools for the calling fixture group.
    .OUTPUTS
    [pscustomobject] Resolved WorkflowShellEnvironment object.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $false)]
        [ValidateSet('jq', 'pwsh', 'python3', 'find', 'sha256sum', 'sort', 'readlink')]
        [string[]]$RequiredTools = @('jq')
    )

    $key = (($RequiredTools | Select-Object -Unique | Sort-Object) -join ',')
    if (-not $script:CachedShellEnvironments.ContainsKey($key)) {
        $script:CachedShellEnvironments[$key] = Get-WorkflowShellEnvironment -RequiredTools $RequiredTools
    }
    return $script:CachedShellEnvironments[$key]
}

function Get-PackagingRepositoryRoot {
    <#
    .SYNOPSIS
    Returns the absolute repository root path.
    .OUTPUTS
    [string] Repository root path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return $script:RepositoryRoot
}

function Get-PackagingWorkflowDirectory {
    <#
    .SYNOPSIS
    Returns the absolute .github/workflows directory path.
    .OUTPUTS
    [string] Workflows directory path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return $script:WorkflowDirectory
}

function Get-PackagingWorkflowList {
    <#
    .SYNOPSIS
    Returns the list of workflows participating in building, attesting, publishing, or reconciling hve-core.
    .OUTPUTS
    [string[]] Workflow file names.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    return [string[]]@(
        'extension-provenance-signer.yml'
        'extension-marketplace-publish.yml'
        'release-marketplace-prerelease.yml'
        'release-marketplace-stable.yml'
        'release-prerelease.yml'
        'release-vsix-publish.yml'
        'release-stable-publish.yml'
        'release-prerelease-prepare.yml'
        'release-stable.yml'
        'pr-validation.yml'
    )
}

function Get-WorkflowText {
    <#
    .SYNOPSIS
    Reads raw workflow text.
    .PARAMETER Name
    Workflow file name.
    .OUTPUTS
    [string] Raw workflow content.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return Get-Content -LiteralPath (Join-Path $script:WorkflowDirectory $Name) -Raw -Encoding utf8
}

function Get-WorkflowDocument {
    <#
    .SYNOPSIS
    Parses one workflow file.
    .PARAMETER Name
    Workflow file name.
    .OUTPUTS
    [System.Collections.IDictionary] Parsed workflow.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    return (Get-WorkflowText -Name $Name | ConvertFrom-Yaml)
}

function Get-JobStepText {
    <#
    .SYNOPSIS
    Returns the run and uses text of every step in a job, in declaration order.
    .PARAMETER Document
    Parsed workflow.
    .PARAMETER JobName
    Job identifier.
    .OUTPUTS
    [string[]] Step text in order.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Document,

        [Parameter(Mandatory = $true)]
        [string]$JobName
    )

    $steps = @($Document['jobs'][$JobName]['steps'])
    return [string[]]@($steps | ForEach-Object {
            $run = if ($_.Contains('run')) { [string]$_['run'] } else { '' }
            $uses = if ($_.Contains('uses')) { [string]$_['uses'] } else { '' }
            "$uses`n$run"
        })
}

function Get-NamedJobStep {
    <#
    .SYNOPSIS
    Returns the single step of a job carrying an exact display name.
    .PARAMETER Document
    Parsed workflow.
    .PARAMETER JobName
    Job identifier.
    .PARAMETER StepName
    Step display name.
    .OUTPUTS
    [System.Collections.IDictionary] Matching step.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.IDictionary])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Document,

        [Parameter(Mandatory = $true)]
        [string]$JobName,

        [Parameter(Mandatory = $true)]
        [string]$StepName
    )

    $found = @($Document['jobs'][$JobName]['steps'] | Where-Object { [string]$_['name'] -eq $StepName })
    if ($found.Count -ne 1) {
        throw "Job '$JobName' must declare exactly one step named '$StepName' but declared $($found.Count)"
    }
    return $found[0]
}

function Invoke-BashFixtureStep {
    <#
    .SYNOPSIS
    Runs a Bash step body in a disposable fixture with GNU tool shims on PATH.
    .PARAMETER Body
    Step run text.
    .PARAMETER Environment
    Environment variables supplied to the step, including blank values.
    .PARAMETER Setup
    Optional fixture setup callback receiving the fixture path.
    .PARAMETER RequiredTools
    Required tools for this fixture step.
    .OUTPUTS
    [pscustomobject] Exit code, output, workflow output, and attempt count.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment,

        [Parameter(Mandatory = $false)]
        [scriptblock]$Setup,

        [Parameter(Mandatory = $false)]
        [ValidateSet('jq', 'pwsh', 'python3', 'find', 'sha256sum', 'sort', 'readlink')]
        [string[]]$RequiredTools = @('jq')
    )

    $shellEnv = Get-CachedWorkflowShellEnvironment -RequiredTools $RequiredTools
    if (-not $shellEnv.CanRun) {
        throw $shellEnv.SkipReason
    }

    $fixture = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString('n'))
    New-Item -ItemType Directory -Path $fixture -Force | Out-Null
    try {
        $null = New-GnuToolShimDirectory -ShellEnvironment $shellEnv -Path (Join-Path $fixture 'gnu-bin')
        if ($Setup) {
            & $Setup $fixture
        }
        $stepPath = Join-Path $fixture 'step.sh'
        [IO.File]::WriteAllText($stepPath, ($Body -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        $environmentPath = Join-Path $fixture 'environment.sh'
        $environmentLines = [string[]]@($Environment.GetEnumerator() | ForEach-Object {
                $encodedValue = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$_.Value))
                "export $($_.Key)=`"`$(printf '%s' '$encodedValue' | base64 --decode)`""
            })
        [IO.File]::WriteAllText($environmentPath, ($environmentLines -join "`n") + "`n", [Text.UTF8Encoding]::new($false))

        Push-Location -LiteralPath $fixture
        try {
            if (Test-Path -LiteralPath (Join-Path $fixture 'bin')) {
                & $shellEnv.BashPath -c 'chmod +x ./bin/*'
                if ($LASTEXITCODE -ne 0) {
                    throw 'Unable to make fixture commands executable'
                }
            }
            $output = & $shellEnv.BashPath -c 'source ./environment.sh; export PATH="$PWD/bin:$PWD/gnu-bin:$PATH"; bash ./step.sh' 2>$null
            $exitCode = $LASTEXITCODE
            $githubOutputPath = Join-Path $fixture 'github-output.txt'
            $attemptCountPath = Join-Path $fixture 'attempt-count.txt'
            return [pscustomobject]@{
                ExitCode     = $exitCode
                Output       = [string]::Join("`n", [string[]]@($output))
                GithubOutput = if (Test-Path -LiteralPath $githubOutputPath) {
                    Get-Content -LiteralPath $githubOutputPath -Raw -Encoding utf8
                }
                else { '' }
                AttemptCount = if (Test-Path -LiteralPath $attemptCountPath) {
                    [int](Get-Content -LiteralPath $attemptCountPath -Raw -Encoding utf8).Trim()
                }
                else { 0 }
            }
        }
        finally {
            Pop-Location
        }
    }
    finally {
        Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-WorkflowShellStep {
    <#
    .SYNOPSIS
    Runs a parsed bash step body in a disposable extension template fixture.
    .PARAMETER Body
    Step run text.
    .PARAMETER TemplateVersion
    Version committed to the fixture extension template.
    .PARAMETER Environment
    Step environment variables, which may hold blank values.
    .OUTPUTS
    [pscustomobject] Exit code and captured annotation output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [string]$TemplateVersion,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment
    )

    $setup = {
        param($FixturePath)
        $templateDirectory = Join-Path $FixturePath 'extension/templates'
        New-Item -ItemType Directory -Path $templateDirectory -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $templateDirectory 'package.template.json') `
            -Value "{`"name`":`"hve-core`",`"version`":`"$TemplateVersion`"}" -Encoding utf8
    }
    return Invoke-BashFixtureStep -Body $Body -Environment $Environment -Setup $setup
}

function Invoke-ReleaseAuthorizationShellStep {
    <#
    .SYNOPSIS
    Runs immutable signer authorization against deterministic App and ruleset responses.
    .PARAMETER Body
    Authorization step body.
    .PARAMETER Environment
    Trusted event and caller input environment.
    .PARAMETER RulesetList
    Summary list response for repository tag rulesets.
    .PARAMETER CreationRuleset
    Detailed creation-ruleset response.
    .PARAMETER ImmutableRuleset
    Detailed immutability-ruleset response.
    .PARAMETER ReleaseList
    Draft-capable release list JSON payload.
    .PARAMETER CompareStatus
    GitHub compare API status returned for channel containment checks.
    .OUTPUTS
    [pscustomobject] Exit code and captured annotation output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment,

        [Parameter(Mandatory = $true)]
        [string]$RulesetList,

        [Parameter(Mandatory = $true)]
        [string]$CreationRuleset,

        [Parameter(Mandatory = $true)]
        [string]$ImmutableRuleset,

        [Parameter(Mandatory = $false)]
        [string]$ReleaseList = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false,"author":{"login":"hve-core-release-please[bot]","id":254602402,"type":"Bot"}}]',

        [Parameter(Mandatory = $false)]
        [ValidateSet('ahead', 'identical', 'behind', 'diverged')]
        [string]$CompareStatus = 'ahead'
    )

    $setup = {
        param($FixturePath)
        $binDirectory = Join-Path $FixturePath 'bin'
        New-Item -ItemType Directory -Path $binDirectory -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $FixturePath 'ruleset-list.json'), $RulesetList, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $FixturePath 'release-list.json'), $ReleaseList, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $FixturePath 'creation.json'), $CreationRuleset, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $FixturePath 'immutable.json'), $ImmutableRuleset, [Text.UTF8Encoding]::new($false))
        $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
test "$1" = 'api'
shift
if [ "$1" = '--paginate' ] && [ "$2" = '--slurp' ]; then
    printf '['
    case "$3" in
        */releases?*)
            cat "$MOCK_RELEASE_LIST"
            ;;
        */rulesets?*)
            cat "$MOCK_RULESET_LIST"
            ;;
        *)
            exit 1
            ;;
    esac
    printf ']'
    exit 0
fi
case "$1" in
    /apps/hve-core-release-please)
        printf '%s\n' '{"id":2646666,"slug":"hve-core-release-please"}'
        ;;
    /users/hve-core-release-please%5Bbot%5D)
        printf '%s\n' '{"id":254602402,"login":"hve-core-release-please[bot]","type":"Bot"}'
        ;;
    */git/ref/tags/*)
        if [ "${3-}" = '.object.type + " " + .object.sha' ]; then
            printf '%s\n' 'commit 1111111111111111111111111111111111111111'
        else
            printf '%s\n' '{"object":{"type":"commit","sha":"1111111111111111111111111111111111111111"}}'
        fi
        ;;
    */git/ref/heads/release/stable)
        printf '%s\n' '{"object":{"sha":"3333333333333333333333333333333333333333"}}'
        ;;
    */compare/1111111111111111111111111111111111111111...3333333333333333333333333333333333333333)
        printf '{"status":"%s"}\n' "$MOCK_COMPARE_STATUS"
        ;;
    */rulesets/101?*)
        cat "$MOCK_CREATION_RULESET"
        ;;
    */rulesets/102?*)
        cat "$MOCK_IMMUTABLE_RULESET"
        ;;
    *)
        exit 1
        ;;
esac
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
    }
    $fixtureEnvironment = @{} + $Environment
    $fixtureEnvironment['MOCK_RULESET_LIST'] = './ruleset-list.json'
    $fixtureEnvironment['MOCK_RELEASE_LIST'] = './release-list.json'
    $fixtureEnvironment['MOCK_CREATION_RULESET'] = './creation.json'
    $fixtureEnvironment['MOCK_IMMUTABLE_RULESET'] = './immutable.json'
    $fixtureEnvironment['MOCK_COMPARE_STATUS'] = $CompareStatus
    $fixtureEnvironment['RUNNER_TEMP'] = '.'
    return Invoke-BashFixtureStep -Body $Body -Environment $fixtureEnvironment -Setup $setup
}

function Invoke-AttestationInputShellStep {
    <#
    .SYNOPSIS
    Runs the frozen attestation input validator against a disposable package artifact.
    .PARAMETER Body
    Attestation validation step body.
    .PARAMETER ManifestMutation
    Optional mutation applied to the otherwise valid package manifest.
    .PARAMETER ExtraFile
    Optional unexpected basename added to the package artifact.
    .OUTPUTS
    [pscustomobject] Exit code and captured annotation output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $false)]
        [scriptblock]$ManifestMutation,

        [Parameter(Mandatory = $false)]
        [string]$ExtraFile = ''
    )

    $setup = {
        param($FixturePath)
        $inputDirectory = Join-Path $FixturePath 'input'
        New-Item -ItemType Directory -Path $inputDirectory -Force | Out-Null
        $vsixPath = Join-Path $inputDirectory 'hve-core-3.4.0.vsix'
        $sbomPath = Join-Path $inputDirectory 'hve-core-3.4.0.vsix.spdx.json'
        $dependencySbomPath = Join-Path $inputDirectory 'dependencies.spdx.json'
        [IO.File]::WriteAllText($vsixPath, 'fixed vsix bytes', [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($sbomPath, '{"spdxVersion":"SPDX-2.3"}', [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText($dependencySbomPath, '{"spdxVersion":"SPDX-2.3"}', [Text.UTF8Encoding]::new($false))
        $manifest = [ordered]@{
            sourceSha  = '1111111111111111111111111111111111111111'
            releaseTag = 'v3.4.0'
            channel    = 'Stable'
            version    = '3.4.0'
            files      = @(
                [ordered]@{ name = 'hve-core-3.4.0.vsix'; sha256 = (Get-FileHash -LiteralPath $vsixPath -Algorithm SHA256).Hash.ToLowerInvariant() }
                [ordered]@{ name = 'hve-core-3.4.0.vsix.spdx.json'; sha256 = (Get-FileHash -LiteralPath $sbomPath -Algorithm SHA256).Hash.ToLowerInvariant() }
                [ordered]@{ name = 'dependencies.spdx.json'; sha256 = (Get-FileHash -LiteralPath $dependencySbomPath -Algorithm SHA256).Hash.ToLowerInvariant() }
            )
        }
        if ($ManifestMutation) {
            & $ManifestMutation $manifest
        }
        [IO.File]::WriteAllText((Join-Path $inputDirectory 'manifest.json'), ($manifest | ConvertTo-Json -Depth 10 -Compress), [Text.UTF8Encoding]::new($false))
        if ($ExtraFile) {
            [IO.File]::WriteAllText((Join-Path $inputDirectory $ExtraFile), 'unexpected', [Text.UTF8Encoding]::new($false))
        }
    }
    return Invoke-BashFixtureStep -Body $Body -Environment @{
        CHANNEL              = 'Stable'
        DEPENDENCY_SBOM_NAME = 'dependencies.spdx.json'
        RELEASE_TAG          = 'v3.4.0'
        SBOM_NAME            = 'hve-core-3.4.0.vsix.spdx.json'
        SOURCE_SHA           = '1111111111111111111111111111111111111111'
        VERSION              = '3.4.0'
        VSIX_NAME            = 'hve-core-3.4.0.vsix'
    } -Setup $setup -RequiredTools @('jq', 'find', 'sha256sum')
}

function Invoke-ReleaseDiscoveryShellStep {
    <#
    .SYNOPSIS
    Runs the release-discovery Bash body against deterministic API responses.
    .PARAMETER Body
    Release-discovery step run text.
    .PARAMETER Response
    JSON responses returned by successive paginated release list calls. The last response repeats.
    .PARAMETER Environment
    Expected release identity environment.
    .PARAMETER ApiFailureAttempt
    Optional discovery API attempt that returns a nonzero exit code.
    .PARAMETER RecheckJson
    JSON returned when the exact release is read after a prerelease flag patch.
    .OUTPUTS
    [pscustomobject] Exit code, output, workflow output, and discovery API attempt count.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]$Response,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment,

        [Parameter(Mandatory = $false)]
        [int]$ApiFailureAttempt = 0,

        [Parameter(Mandatory = $false)]
        [AllowEmptyString()]
        [string]$RecheckJson = ''
    )

    $setup = {
        param($FixturePath)
        $binDirectory = Join-Path $FixturePath 'bin'
        $responseDirectory = Join-Path $FixturePath 'responses'
        New-Item -ItemType Directory -Path $binDirectory, $responseDirectory -Force | Out-Null
        for ($attempt = 1; $attempt -le 20; $attempt++) {
            $responseIndex = [Math]::Min($attempt - 1, $Response.Count - 1)
            Set-Content -LiteralPath (Join-Path $responseDirectory "$attempt.json") `
                -Value $Response[$responseIndex] -Encoding utf8
        }
        [IO.File]::WriteAllText((Join-Path $FixturePath 'mock-recheck.json'), $RecheckJson, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $FixturePath 'mock-patch-log.txt'), '', [Text.UTF8Encoding]::new($false))
        $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" != 'api' ]; then
  exit 10
fi
if [ "${2-}" = '--paginate' ] && [ "${3-}" = '--slurp' ]; then
  if [ "$#" -ne 4 ] || [ "$4" != "/repos/$MOCK_REPOSITORY/releases?per_page=100" ]; then
    exit 11
  fi
  attempt=0
  if [ -f "$MOCK_COUNTER_FILE" ]; then
    attempt=$(cat "$MOCK_COUNTER_FILE")
  fi
  attempt=$((attempt + 1))
  printf '%s' "$attempt" > "$MOCK_COUNTER_FILE"
  if [ "$MOCK_API_FAILURE_ATTEMPT" -eq "$attempt" ]; then
    exit 1
  fi
  cat "$MOCK_RESPONSE_DIRECTORY/$attempt.json"
  exit 0
fi
if [ "${2-}" = '--method' ] && [ "${3-}" = 'PATCH' ]; then
  if [ "$#" -ne 6 ] || [ "$5" != '-F' ] || [ "$6" != 'prerelease=true' ]; then
    exit 12
  fi
  endpoint="$4"
  release_id="${endpoint##*/}"
  if [[ ! "$endpoint" == "/repos/$MOCK_REPOSITORY/releases/"* ]] || [[ ! "$release_id" =~ ^[0-9]+$ ]]; then
    exit 13
  fi
  printf 'PATCH %s prerelease=true
' "$endpoint" >> ./mock-patch-log.txt
  exit 0
fi
endpoint="${2-}"
if [[ "$endpoint" == "/repos/$MOCK_REPOSITORY/releases/"* ]] && [ "$#" -eq 2 ]; then
  release_id="${endpoint##*/}"
  if [[ "$release_id" =~ ^[0-9]+$ ]]; then
    cat ./mock-recheck.json
    exit 0
  fi
fi
exit 14
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        $sleepCommand = @'
#!/usr/bin/env bash
exit 0
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'sleep'), ($sleepCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
    }
    $fixtureEnvironment = @{} + $Environment
    $fixtureEnvironment['GITHUB_OUTPUT'] = './github-output.txt'
    $fixtureEnvironment['MOCK_API_FAILURE_ATTEMPT'] = $ApiFailureAttempt
    $fixtureEnvironment['MOCK_COUNTER_FILE'] = './attempt-count.txt'
    $fixtureEnvironment['MOCK_REPOSITORY'] = $Environment['REPOSITORY']
    $fixtureEnvironment['MOCK_RESPONSE_DIRECTORY'] = './responses'
    $fixtureEnvironment['RUNNER_TEMP'] = '.'
    $fixtureBody = "trap 'cat ./mock-patch-log.txt 2>/dev/null || true' EXIT`n$Body"
    return Invoke-BashFixtureStep -Body $fixtureBody -Environment $fixtureEnvironment -Setup $setup
}

function Invoke-ReleaseAssetShellStep {
    <#
    .SYNOPSIS
    Runs a release asset verification Bash body with mocked GitHub and PowerShell commands.
    .PARAMETER Body
    Release asset verification step run text.
    .PARAMETER AssetName
    Release asset names returned by the mocked API.
    .PARAMETER Environment
    Release identity environment supplied to the step.
    .OUTPUTS
    [pscustomobject] Exit code and captured command output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$AssetName,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment
    )

    $shellEnv = Get-CachedWorkflowShellEnvironment -RequiredTools @('pwsh')
    if (-not $shellEnv.CanRun) {
        throw $shellEnv.SkipReason
    }
    $setup = {
        param($FixturePath)
        $binDirectory = Join-Path $FixturePath 'bin'
        $releaseDirectory = Join-Path $FixturePath 'scripts/release'
        $moduleDirectory = Join-Path $FixturePath 'scripts/lib/Modules'
        New-Item -ItemType Directory -Path $binDirectory -Force | Out-Null
        New-Item -ItemType Directory -Path $releaseDirectory, $moduleDirectory -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'scripts/release/Assert-ReleaseAssetSet.ps1') `
            -Destination $releaseDirectory
        Copy-Item -LiteralPath (Join-Path $script:RepositoryRoot 'scripts/lib/Modules/CIHelpers.psm1') `
            -Destination $moduleDirectory
        $assetRows = for ($index = 0; $index -lt $AssetName.Count; $index++) {
            "$($index + 1)`t$($AssetName[$index])"
        }
        $assetNames = if ($AssetName.Count -gt 0) {
            ($AssetName -join "`n") + "`n"
        }
        else {
            ''
        }
        $assetResponse = if ($assetRows.Count -gt 0) {
            ($assetRows -join "`n") + "`n"
        }
        else {
            ''
        }
        [IO.File]::WriteAllText((Join-Path $FixturePath 'asset-response.names'), $assetNames, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $FixturePath 'asset-response.tsv'), $assetResponse, [Text.UTF8Encoding]::new($false))
        $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" = 'api' ]; then
    shift
    if [ "$1" != '--paginate' ]; then
        exit 2
    fi
    shift
    if [ "$1" != "$MOCK_EXPECTED_ASSET_ENDPOINT" ]; then
        exit 3
    fi
    shift
    if [ "$1" != '--jq' ] || [ "$#" -ne 2 ]; then
        exit 4
    fi
    case "$2" in
        '.[].name')
            cat "$MOCK_ASSET_NAME_RESPONSE"
            ;;
        '.[] | [.id, .name] | @tsv')
            cat "$MOCK_ASSET_TSV_RESPONSE"
            ;;
        *)
            exit 5
            ;;
    esac
    exit 0
fi
if [ "$1" = 'release' ] && [ "$2" = 'download' ]; then
    pattern=''
    destination='.'
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -p)
                pattern="$2"
                shift 2
                ;;
            -D)
                destination="$2"
                shift 2
                ;;
            *)
                shift
                ;;
        esac
    done
    mkdir -p "$destination"
    printf '%s' 'fixture bytes' > "$destination/$pattern"
    exit 0
fi
exit 1
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        $pwshCommand = @'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$*" == *'Assert-ReleaseAssetSet.ps1'* ]]; then
    exec "$MOCK_REAL_PWSH" "$@"
fi
printf 'pwsh %s\n' "$*"
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'pwsh'), ($pwshCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
    }
    $fixtureEnvironment = @{} + $Environment
    $fixtureEnvironment['MOCK_ASSET_NAME_RESPONSE'] = './asset-response.names'
    $fixtureEnvironment['MOCK_ASSET_TSV_RESPONSE'] = './asset-response.tsv'
    $fixtureEnvironment['MOCK_EXPECTED_ASSET_ENDPOINT'] = "/repos/$($Environment['REPOSITORY'])/releases/$($Environment['RELEASE_ID'])/assets?per_page=100"
    $fixtureEnvironment['MOCK_REAL_PWSH'] = (& $shellEnv.BashPath -c 'command -v pwsh').Trim()
    $fixtureEnvironment['RUNNER_TEMP'] = '.'
    return Invoke-BashFixtureStep -Body $Body -Environment $fixtureEnvironment -Setup $setup -RequiredTools @('pwsh')
}

function Invoke-ManagedReleaseIdentityShellStep {
    <#
    .SYNOPSIS
    Runs a managed release postcondition against deterministic GitHub responses.
    .PARAMETER Body
    Managed release identity step run text.
    .PARAMETER Environment
    Release-please outputs and expected identity supplied to the step.
    .PARAMETER TagObject
    Type and SHA returned by the mocked exact tag lookup.
    .PARAMETER ReleaseJson
    Paginated JSON array of release arrays returned by the mocked release list.
    .PARAMETER FailureEndpoint
    Optional endpoint substring whose mocked request fails.
    .OUTPUTS
    [pscustomobject] Exit code and captured output.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [hashtable]$Environment,

        [Parameter(Mandatory = $true)]
        [string]$TagObject,

        [Parameter(Mandatory = $true)]
        [string]$ReleaseJson,

        [Parameter(Mandatory = $false)]
        [string]$FailureEndpoint = ''
    )

    $setup = {
        param($FixturePath)
        $binDirectory = Join-Path $FixturePath 'bin'
        New-Item -ItemType Directory -Path $binDirectory -Force | Out-Null
        $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" != 'api' ]; then
    exit 10
fi
if [ "${2-}" = '--paginate' ] && [ "${3-}" = '--slurp' ]; then
    endpoint="$4"
else
    endpoint="$2"
fi
if [ -n "$MOCK_FAILURE_ENDPOINT" ] && [[ "$endpoint" == *"$MOCK_FAILURE_ENDPOINT"* ]]; then
    exit 1
fi
case "$endpoint" in
    */releases/tags/*)
        exit 11
        ;;
    */releases?per_page=100)
        if [ "${2-}" != '--paginate' ] || [ "${3-}" != '--slurp' ] || [ "$#" -ne 4 ]; then
            exit 12
        fi
        printf '%s
' "$MOCK_RELEASE_JSON"
        ;;
    */git/ref/tags/*|*/git/tags/*)
        printf '%s
' "$MOCK_TAG_OBJECT"
        ;;
    *)
        exit 13
        ;;
esac
'@
        [IO.File]::WriteAllText((Join-Path $binDirectory 'gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
    }
    $fixtureEnvironment = @{} + $Environment
    $fixtureEnvironment['MOCK_FAILURE_ENDPOINT'] = $FailureEndpoint
    $fixtureEnvironment['MOCK_RELEASE_JSON'] = $ReleaseJson
    $fixtureEnvironment['MOCK_TAG_OBJECT'] = $TagObject
    $fixtureEnvironment['RUNNER_TEMP'] = '.'
    return Invoke-BashFixtureStep -Body $Body -Environment $fixtureEnvironment -Setup $setup
}

function Invoke-ReleaseNotesShellStep {
    <#
    .SYNOPSIS
    Runs the Stable note mutation step against a persistent mocked release body.
    .PARAMETER Body
    Release-note workflow step body.
    .PARAMETER InitialBody
    Release body returned on the first read.
    .PARAMETER RunCount
    Number of sequential complete step applications.
    .OUTPUTS
    [pscustomobject] Exit codes, final body, and edit count.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Body,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$InitialBody,

        [Parameter(Mandatory = $false)]
        [ValidateRange(1, 3)]
        [int]$RunCount = 1
    )

    $shellEnv = Get-CachedWorkflowShellEnvironment -RequiredTools @('python3')
    if (-not $shellEnv.CanRun) {
        throw $shellEnv.SkipReason
    }

    $fixture = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString('n'))
    New-Item -ItemType Directory -Path (Join-Path $fixture 'bin') -Force | Out-Null
    try {
        $null = New-GnuToolShimDirectory -ShellEnvironment $shellEnv -Path (Join-Path $fixture 'gnu-bin')
        [IO.File]::WriteAllText((Join-Path $fixture 'step.sh'), ($Body -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $fixture 'release-body.md'), $InitialBody, [Text.UTF8Encoding]::new($false))
        [IO.File]::WriteAllText((Join-Path $fixture 'edit-count.txt'), '0', [Text.UTF8Encoding]::new($false))
        $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
if [ "$1" = 'release' ] && [ "$2" = 'view' ]; then
    cat "$MOCK_RELEASE_BODY"
    exit 0
fi
if [ "$1" = 'release' ] && [ "$2" = 'edit' ]; then
    notes_file=''
    while [ "$#" -gt 0 ]; do
        if [ "$1" = '--notes-file' ]; then
            notes_file="$2"
            break
        fi
        shift
    done
    test -n "$notes_file"
    cp -- "$notes_file" "$MOCK_RELEASE_BODY"
    count=$(cat "$MOCK_EDIT_COUNT")
    printf '%s' "$((count + 1))" > "$MOCK_EDIT_COUNT"
    exit 0
fi
exit 1
'@
        [IO.File]::WriteAllText((Join-Path $fixture 'bin/gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))

        Push-Location -LiteralPath $fixture
        try {
            & $shellEnv.BashPath -c 'chmod +x ./bin/gh'
            if ($LASTEXITCODE -ne 0) {
                throw 'Unable to make release-notes fixture gh mock executable'
            }
            $exitCodes = [System.Collections.Generic.List[int]]::new()
            $capturedOutput = [System.Collections.Generic.List[string]]::new()
            for ($run = 1; $run -le $RunCount; $run++) {
                $runOutput = & $shellEnv.BashPath -c 'export PATH="$PWD/bin:$PWD/gnu-bin:$PATH"; export GH_TOKEN=fixture-token REPOSITORY=microsoft/hve-core TAG=v3.4.0 RELEASE_MODE=push RECOVERY_CALLER_SHA= MOCK_RELEASE_BODY="$PWD/release-body.md" MOCK_EDIT_COUNT="$PWD/edit-count.txt"; bash ./step.sh' 2>&1
                $exitCode = $LASTEXITCODE
                foreach ($line in @($runOutput)) {
                    $capturedOutput.Add([string]$line)
                }
                $exitCodes.Add($exitCode)
                if ($exitCode -ne 0) { break }
            }
            $releaseBody = Get-Content -LiteralPath './release-body.md' -Raw -Encoding utf8
            # Windows fixture files use CRLF even though the workflow step runs on Linux.
            if ($IsWindows -and $null -ne $releaseBody) {
                $releaseBody = $releaseBody -replace "`r`n", "`n"
            }
            return [pscustomobject]@{
                ExitCode  = [int[]]$exitCodes
                Output    = [string]::Join("`n", [string[]]@($capturedOutput))
                Body      = $releaseBody
                EditCount = [int](Get-Content -LiteralPath './edit-count.txt' -Raw -Encoding utf8)
            }
        }
        finally {
            Pop-Location
        }
    }
    finally {
        Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Export-ModuleMember -Function @(
    'Get-JobStepText'
    'Get-NamedJobStep'
    'Get-PackagingRepositoryRoot'
    'Get-PackagingWorkflowDirectory'
    'Get-PackagingWorkflowList'
    'Get-WorkflowDocument'
    'Get-WorkflowText'
    'Invoke-AttestationInputShellStep'
    'Invoke-BashFixtureStep'
    'Invoke-ManagedReleaseIdentityShellStep'
    'Invoke-ReleaseAssetShellStep'
    'Invoke-ReleaseAuthorizationShellStep'
    'Invoke-ReleaseDiscoveryShellStep'
    'Invoke-ReleaseNotesShellStep'
    'Invoke-WorkflowShellStep'
)
