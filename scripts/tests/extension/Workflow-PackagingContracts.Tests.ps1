#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# Running a workflow step body against fixtures needs the shell it declares and
# the jq available inside that shell, which may differ from the host command path.
$script:BashCommand = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1).Source
$script:SkipShellFixtureTests = -not $script:BashCommand
if (-not $script:SkipShellFixtureTests) {
    & $script:BashCommand -c 'command -v jq >/dev/null && command -v pwsh >/dev/null && command -v mapfile >/dev/null && find . -maxdepth 0 -printf "%f" >/dev/null' 2>$null
    $script:SkipShellFixtureTests = $LASTEXITCODE -ne 0
}
$script:PythonCommand = (Get-Command python3 -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1).Source
$script:SkipVexPythonFixtureTests = -not $script:PythonCommand

BeforeAll {
    $script:BashCommand = (Get-Command bash -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1).Source
    $script:PythonCommand = (Get-Command python3 -CommandType Application -ErrorAction SilentlyContinue |
            Select-Object -First 1).Source
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:WorkflowDirectory = Join-Path $script:RepositoryRoot '.github/workflows'

    # Every workflow that participates in building, attesting, publishing, or
    # reconciling the one hve-core package.
    $script:PackagingWorkflow = [string[]]@(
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
        Runs a Bash step body in a disposable fixture.
        .PARAMETER Body
        Step run text.
        .PARAMETER Environment
        Environment variables supplied to the step, including blank values.
        .PARAMETER Setup
        Optional fixture setup callback receiving the fixture path.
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
            [scriptblock]$Setup
        )

        $fixture = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory -Path $fixture -Force | Out-Null
        try {
            if ($Setup) {
                & $Setup $fixture
            }
            if (-not (Get-Command sha256sum -CommandType Application `
                    -ErrorAction SilentlyContinue) -and
                (Test-Path -LiteralPath '/usr/bin/shasum' -PathType Leaf)) {
                $fixtureBin = Join-Path $fixture 'bin'
                New-Item -ItemType Directory -Path $fixtureBin -Force | Out-Null
                $sha256Command = @'
#!/usr/bin/env bash
exec /usr/bin/shasum -a 256 "$@"
'@
                [IO.File]::WriteAllText(
                    (Join-Path $fixtureBin 'sha256sum'),
                    $sha256Command + "`n",
                    [Text.UTF8Encoding]::new($false)
                )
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
                    & $script:BashCommand -c 'chmod +x ./bin/*'
                    if ($LASTEXITCODE -ne 0) {
                        throw 'Unable to make fixture commands executable'
                    }
                }
                $output = & $script:BashCommand -c 'source ./environment.sh; export PATH="$PWD/bin:$PATH"; bash ./step.sh' 2>$null
                $exitCode = $LASTEXITCODE
                $githubOutputPath = Join-Path $fixture 'github-output.txt'
                $attemptCountPath = Join-Path $fixture 'attempt-count.txt'
                return [pscustomobject]@{
                    ExitCode    = $exitCode
                    Output      = [string]::Join("`n", [string[]]@($output))
                    GithubOutput = if (Test-Path -LiteralPath $githubOutputPath) {
                        Get-Content -LiteralPath $githubOutputPath -Raw -Encoding utf8
                    } else { '' }
                    AttemptCount = if (Test-Path -LiteralPath $attemptCountPath) {
                        [int](Get-Content -LiteralPath $attemptCountPath -Raw -Encoding utf8).Trim()
                    } else { 0 }
                }
            } finally {
                Pop-Location
            }
        } finally {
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
            [string]$ReleaseList = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false}]',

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
                sourceSha = '1111111111111111111111111111111111111111'
                releaseTag = 'v3.4.0'
                channel = 'Stable'
                version = '3.4.0'
                files = @(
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
        } -Setup $setup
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
                $fixtureEnvironment['MOCK_REAL_PWSH'] = (& $script:BashCommand -c 'command -v pwsh').Trim()
                $fixtureEnvironment['RUNNER_TEMP'] = '.'
                return Invoke-BashFixtureStep -Body $Body -Environment $fixtureEnvironment -Setup $setup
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

                $fixture = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString('n'))
                New-Item -ItemType Directory -Path (Join-Path $fixture 'bin') -Force | Out-Null
                try {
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
                        & $script:BashCommand -c 'chmod +x ./bin/gh'
                        $exitCodes = [System.Collections.Generic.List[int]]::new()
                        for ($run = 1; $run -le $RunCount; $run++) {
                            $null = & $script:BashCommand -c 'export PATH="$PWD/bin:$PATH"; export GH_TOKEN=fixture-token REPOSITORY=microsoft/hve-core TAG=v3.4.0 MOCK_RELEASE_BODY="$PWD/release-body.md" MOCK_EDIT_COUNT="$PWD/edit-count.txt"; bash ./step.sh' 2>$null
                            $exitCodes.Add($LASTEXITCODE)
                            if ($LASTEXITCODE -ne 0) { break }
                        }
                        $releaseBody = Get-Content -LiteralPath './release-body.md' `
                            -Raw -Encoding utf8
                        # Windows fixture files use CRLF even though the workflow step runs on Linux.
                        if ($IsWindows -and $null -ne $releaseBody) {
                            $releaseBody = $releaseBody -replace "`r`n", "`n"
                        }
                        return [pscustomobject]@{
                            ExitCode  = [int[]]$exitCodes
                            Body      = $releaseBody
                            EditCount = [int](Get-Content -LiteralPath './edit-count.txt' -Raw -Encoding utf8)
                        }
                    } finally {
                        Pop-Location
                    }
                } finally {
                    Remove-Item -LiteralPath $fixture -Recurse -Force -ErrorAction SilentlyContinue
                }
            }
}

Describe 'Retired multi-package contracts' -Tag 'Unit' {
    # Every retired contract is proved absent from the active packaging and
    # release surface, so a reintroduced matrix or ZIP job fails here first.
    It 'Declares no package matrix input or output in <Workflow>' -ForEach @(
        @{ Workflow = 'extension-provenance-signer.yml' }
        @{ Workflow = 'extension-marketplace-publish.yml' }
        @{ Workflow = 'release-marketplace-prerelease.yml' }
        @{ Workflow = 'release-marketplace-stable.yml' }
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-vsix-publish.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'packages-matrix'
        $text | Should -Not -Match 'matrix\.id'
        $text | Should -Not -Match 'PackageId'
    }

    It 'Declares no job-level matrix strategy in <Workflow>' -ForEach @(
        @{ Workflow = 'extension-provenance-signer.yml' }
        @{ Workflow = 'extension-marketplace-publish.yml' }
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-vsix-publish.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        foreach ($job in $document['jobs'].Keys) {
            $definition = $document['jobs'][$job]
            if ($definition.Contains('strategy')) {
                $definition['strategy'].Contains('matrix') |
                    Should -BeFalse -Because "$Workflow job '$job' packages one fixed identity"
            }
        }
    }

    It 'Invokes no retired package selection or discovery script in <Workflow>' -ForEach @(
        @{ Workflow = 'extension-provenance-signer.yml' }
        @{ Workflow = 'extension-marketplace-publish.yml' }
        @{ Workflow = 'release-marketplace-prerelease.yml' }
        @{ Workflow = 'release-marketplace-stable.yml' }
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-vsix-publish.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
        @{ Workflow = 'pr-validation.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'Get-MarketplacePackageMatrix'
        $text | Should -Not -Match 'Select-PackageVsix'
        $text | Should -Not -Match 'ExtensionIdentity'
        $text | Should -Not -Match 'Generate-Plugins'
        $text | Should -Not -Match 'Update-VersionFiles'
    }

    It 'Calls no plugin packaging workflow and uploads no plugin ZIP in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'plugin-package\.yml'
        $text | Should -Not -Match 'dist/plugins'
        $text | Should -Not -Match "\-p '\*\.zip'"
        $text | Should -Not -Match 'HVE_PLUGIN_STAGING_ROOT'

        $document = Get-WorkflowDocument -Name $Workflow
        [string[]]@($document['jobs'].Keys) | Should -Not -Contain 'upload-plugin-packages'
        @($document['jobs'].Keys | Where-Object { $_ -like 'plugin-package*' }) | Should -BeNullOrEmpty
    }

    It 'Reads no plugin release evidence or release candidate record in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
        @{ Workflow = 'pr-validation.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'plugin-release-evidence'
        $text | Should -Not -Match 'release-candidate'
        $text | Should -Not -Match 'CandidateAction'
    }

    # Catalog entries carry relative sources, so no workflow may derive
    # or assert an immutable per-package locator.
    It 'Derives no catalog source locator in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
        @{ Workflow = 'pr-validation.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'BASELINE_TAG'
        $text | Should -Not -Match 'source\.ref'
    }
}

Describe 'One-package build and artifact naming' -Tag 'Unit' {
    It 'Packages one hve-core VSIX from the explicit source ref' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        [string[]]@($document['jobs'].Keys | Sort-Object) | Should -Be @('attest', 'authorize', 'package')

        $inputs = $document['on']['workflow_call']['inputs']
        $inputs['source-ref']['required'] | Should -BeTrue
        $inputs['version']['required'] | Should -BeTrue
        $inputs.Contains('channel') | Should -BeTrue
        $document['on']['workflow_call'].Contains('outputs') | Should -BeFalse

        $steps = Get-JobStepText -Document $document -JobName 'package'
        @($steps | Where-Object { $_ -match 'Prepare-Extension\.ps1$' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'Package-Extension\.ps1 @arguments' }) | Should -HaveCount 1
    }

    It 'Validates the source ref before checkout and packaging inputs before dependencies' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $names = [string[]]@($document['jobs']['package']['steps'] | ForEach-Object { [string]$_['name'] })
        $names.IndexOf('Validate source ref') | Should -BeLessThan $names.IndexOf('Checkout code')
        $names.IndexOf('Checkout code') | Should -BeLessThan $names.IndexOf('Validate packaging inputs')
        $names.IndexOf('Validate packaging inputs') |
            Should -BeLessThan $names.IndexOf('Install packaging toolchain')
    }

    It 'Accepts a source-ref equal to the run commit before checkout' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate source ref'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            EVENT_SHA        = 'abcdef1111111111111111111111111111111111'
            INPUT_SOURCE_REF = 'abcdef1111111111111111111111111111111111'
        }
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects malformed source-ref <SourceRef> before checkout' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ SourceRef = '' }
        @{ SourceRef = '-branch' }
        @{ SourceRef = 'bad..ref' }
        @{ SourceRef = 'refs/heads/bad ref' }
        @{ SourceRef = 'main' }
        @{ SourceRef = 'v3.2.2' }
        @{ SourceRef = 'refs/tags/v3.2.2' }
        @{ SourceRef = 'ABCDEF1111111111111111111111111111111111' }
        @{ SourceRef = '2222222222222222222222222222222222222222' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate source ref'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            EVENT_SHA        = 'abcdef1111111111111111111111111111111111'
            INPUT_SOURCE_REF = $SourceRef
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'source-ref'
    }

    It 'Fails a committed template version mismatch in extension-provenance-signer.yml' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate packaging inputs'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            INPUT_CHANNEL    = 'Stable'
            INPUT_SOURCE_REF = '1111111111111111111111111111111111111111'
            INPUT_VERSION    = '3.5.0'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'is 3\.3\.0 but the caller requested 3\.5\.0'
    }

    It 'Fails a blank version in extension-provenance-signer.yml' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate packaging inputs'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            INPUT_SOURCE_REF = '1111111111111111111111111111111111111111'
            INPUT_VERSION    = ''
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'version must be canonical MAJOR.MINOR.PATCH'
    }

    # The builder and the attest workflow must agree on one artifact name, so
    # they can never disagree about what was signed within a run.
    It 'Matches the VSIX artifact producer and consumer names' {
        $text = Get-WorkflowText -Name 'extension-provenance-signer.yml'
        @([regex]::Matches($text, 'name: extension-attestation-input')) | Should -HaveCount 2
        @([regex]::Matches($text, 'name: extension-attested')) | Should -HaveCount 1
    }
}

# A caller-supplied ref must never select a checked-out tree; the run's own
# commit is the only trusted selector, and the gates below are what make it so.
Describe 'Trusted source binding' -Tag 'Unit', 'SignerIsolation' {
    BeforeAll {
        $script:AuthorizationEnvironment = @{
            EVENT_ACTOR       = 'hve-core-release-please[bot]'
            EVENT_ACTOR_ID    = '254602402'
            EVENT_NAME        = 'push'
            EVENT_REF         = 'refs/tags/v3.4.0'
            EVENT_REF_NAME    = 'v3.4.0'
            EVENT_REF_TYPE    = 'tag'
            EVENT_SHA         = '1111111111111111111111111111111111111111'
            GH_TOKEN          = 'fixture-token'
            INPUT_CHANNEL     = 'Stable'
            INPUT_RELEASE_TAG = 'v3.4.0'
            INPUT_SOURCE_REF  = '1111111111111111111111111111111111111111'
            INPUT_VERSION     = '3.4.0'
            RELEASE_APP_SLUG  = 'hve-core-release-please'
            REPOSITORY        = 'microsoft/hve-core'
        }
        $script:RulesetList = '[{"id":101,"name":"release-tags-creation-by-release-app"},{"id":102,"name":"release-tags-immutable"}]'
        $script:CreationRuleset = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"always","bypass_actors":[{"actor_id":2646666,"actor_type":"Integration","bypass_mode":"always"}],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"creation"}]}'
        $script:ImmutableRuleset = '{"id":102,"name":"release-tags-immutable","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"never","bypass_actors":[],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'
    }

    It 'Limits the reusable signer to one protected release-tag push caller' {
        $callers = @(Get-ChildItem -LiteralPath $script:WorkflowDirectory -Filter '*.yml' |
            Select-String -Pattern 'uses:\s+microsoft/hve-core/\.github/workflows/extension-provenance-signer\.yml@a2f0596280bff57996c534091194cbc92e73a472\s+# snapshot-20261215\s*$')
        $callers | Should -HaveCount 1
        Split-Path -Path $callers[0].Path -Leaf | Should -BeExactly 'release-vsix-publish.yml'

        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string[]]@($document['on'].Keys) | Should -Be @('push')
        [string[]]@($document['on']['push']['tags']) | Should -Be @('v*', 'prerelease-v*')
        $identity = Get-NamedJobStep -Document $document -JobName 'validate-release' `
            -StepName 'Validate tag event identity'
        [string]$identity['run'] | Should -Match "EVENT_NAME.*!= 'push'"
        [string]$identity['run'] | Should -Match "EVENT_REF_TYPE.*!= 'tag'"
        [string]$identity['run'] | Should -Match "EVENT_REF_PROTECTED.*!= 'true'"
        [string]$identity['run'] | Should -Match "EVENT_ACTOR.*EXPECTED_ACTOR"
        [string]$identity['run'] | Should -Match "EVENT_ACTOR_ID.*EXPECTED_ACTOR_ID"
    }

    It 'Keeps the release producer free of Actions cache use' {
        $text = Get-WorkflowText -Name 'release-vsix-publish.yml'
        $text | Should -Not -Match 'actions/cache@|(?:astral-sh/setup-uv@|\$/.github/actions/setup-uv)'
    }

    It 'Keeps every workflow the release producer calls free of Actions cache use' {
        # The pinned signer revision is a snapshot of the local signer file, so
        # the local file stands in for the next snapshot.
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $calledNames = @(foreach ($jobName in @($document['jobs'].Keys)) {
                $uses = [string]$document['jobs'][$jobName]['uses']
                if ($uses -match '^(?:\$/|\./|microsoft/hve-core/)\.github/workflows/([^@/]+\.ya?ml)(?:@[0-9a-f]{40})?$') {
                    $Matches[1]
                }
            })
        $calledNames | Should -Contain 'extension-provenance-signer.yml'
        $calledNames | Should -Contain 'vex-attest.yml'
        $calledNames | Should -Contain 'release-close-milestone.yml'
        foreach ($calledName in ($calledNames | Sort-Object -Unique)) {
            $text = Get-WorkflowText -Name $calledName
            $text | Should -Not -Match 'actions/cache@|(?:astral-sh/setup-uv@|\$/.github/actions/setup-uv)' `
                -Because "$calledName must not restore or save dependency caches during release production"
        }
    }

    It 'Authenticates source eligibility and exact governance without exposing the private key to source jobs' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $authorize = $document['jobs']['authorize']
        [string[]]@($authorize['permissions'].Keys) | Should -Be @('contents')
        [string]$authorize['permissions']['contents'] | Should -BeExactly 'read'
        [string]$authorize['environment'] | Should -BeExactly 'release-governance'
        [string[]]@($document['jobs']['package']['needs']) | Should -Be @('authorize')

        $document['on']['workflow_call'].Contains('secrets') | Should -BeFalse
        $token = Get-NamedJobStep -Document $document -JobName 'authorize' `
            -StepName 'Generate governance-read Release App token'
        $token['with'].Contains('permission-administration') | Should -BeFalse
        [string]$token['with']['private-key'] | Should -BeExactly '${{ secrets.RELEASE_APP_PRIVATE_KEY }}'

        $authorizeText = (Get-JobStepText -Document $document -JobName 'authorize') -join "`n"
        foreach ($contract in @('hve-core-release-please\[bot\]', '254602402', 'release-tags-creation-by-release-app',
                'release-tags-immutable', 'target == "tag"', 'enforcement == "active"',
            'source_type == "Repository"', 'conditions\.ref_name\.include',
            'conditions\.ref_name\.exclude', 'rules\[\]\.type', '/releases\?per_page=100',
            '/compare/\$EVENT_SHA\.\.\.\$BRANCH_SHA', 'Exact draft release identity',
            'current_user_can_bypass', 'bypass_actors', 'actor_type', 'actor_id', 'bypass_mode')) {
            $authorizeText | Should -Match $contract
        }

        foreach ($job in @('package', 'attest')) {
            $jobText = (Get-JobStepText -Document $document -JobName $job) -join "`n"
            $jobText | Should -Not -Match 'RELEASE_APP_PRIVATE_KEY|app-token\.outputs\.token'
        }

        $newSignerCallers = @(Get-ChildItem -LiteralPath $script:WorkflowDirectory -Filter '*.yml' |
            Select-String -Pattern 'uses:\s+.*extension-provenance-signer\.yml@')
        $newSignerCallers | Should -HaveCount 1
    }

    It 'Accepts the exact Release App and active tag rulesets before packaging' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Not -Match 'bypass list not visible'
    }

    It 'Accepts hidden bypass lists when the app reports its own bypass state' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $creation = $script:CreationRuleset -replace ',"bypass_actors":\[[^\]]*\]', ''
        $immutable = $script:ImmutableRuleset -replace ',"bypass_actors":\[[^\]]*\]', ''
        $creation | Should -Not -Match 'bypass_actors'
        $immutable | Should -Not -Match 'bypass_actors'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $creation -ImmutableRuleset $immutable
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Match '::notice::release-tags-creation-by-release-app: bypass list not visible to this token'
        $result.Output | Should -Match '::notice::release-tags-immutable: bypass list not visible to this token'
    }

    It 'Rejects an unexpected release actor before packaging' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $environment = @{} + $script:AuthorizationEnvironment
        $environment['EVENT_ACTOR'] = 'octocat'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $environment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'expected Release App principal'
    }

    It 'Rejects invalid exact draft release state <Name> before packaging' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'absent'; Releases = '[]' }
        @{ Name = 'duplicate'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false},{"id":202,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false}]' }
        @{ Name = 'wrong target'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"2222222222222222222222222222222222222222","draft":true,"prerelease":false}]' }
        @{ Name = 'published'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":false,"prerelease":false}]' }
        @{ Name = 'wrong channel'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":true}]' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
            -ReleaseList $Releases
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'Exact draft release identity does not match'
    }

    It 'Rejects a release commit outside the expected channel branch' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
            -CompareStatus 'diverged'
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'not contained in the expected release/stable branch'
    }

    It 'Rejects invalid governance state <Name> before packaging' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'missing ruleset'; List = '[{"id":101,"name":"release-tags-creation-by-release-app"}]'; Creation = $null; Immutable = $null; Error = 'match count 0' }
        @{ Name = 'inactive creation'; List = $null; Creation = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","enforcement":"evaluate","conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"creation"}]}'; Immutable = $null; Error = 'exact active release-tag creation boundary' }
        @{ Name = 'excluded tag'; List = $null; Creation = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":["refs/tags/v3.4.0"]}},"rules":[{"type":"creation"}]}'; Immutable = $null; Error = 'exact active release-tag creation boundary' }
        @{ Name = 'creation not bypassable by app'; List = $null; Creation = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"never","bypass_actors":[],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"creation"}]}'; Immutable = $null; Error = 'exact active release-tag creation boundary' }
        @{ Name = 'creation bypass state unreported'; List = $null; Creation = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"creation"}]}'; Immutable = $null; Error = 'exact active release-tag creation boundary' }
        @{ Name = 'extra visible creation bypass actor'; List = $null; Creation = '{"id":101,"name":"release-tags-creation-by-release-app","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"always","bypass_actors":[{"actor_id":2646666,"actor_type":"Integration","bypass_mode":"always"},{"actor_id":1,"actor_type":"User","bypass_mode":"always"}],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"creation"}]}'; Immutable = $null; Error = 'exact active release-tag creation boundary' }
        @{ Name = 'immutable bypassable by app'; List = $null; Creation = $null; Immutable = '{"id":102,"name":"release-tags-immutable","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"always","bypass_actors":[],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'; Error = 'exact active release-tag immutability boundary' }
        @{ Name = 'visible immutable bypass actor'; List = $null; Creation = $null; Immutable = '{"id":102,"name":"release-tags-immutable","target":"tag","source_type":"Repository","source":"microsoft/hve-core","enforcement":"active","current_user_can_bypass":"never","bypass_actors":[{"actor_id":1,"actor_type":"User","bypass_mode":"always"}],"conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"update"},{"type":"deletion"},{"type":"non_fast_forward"}]}'; Error = 'exact active release-tag immutability boundary' }
        @{ Name = 'mutable allocation'; List = $null; Creation = $null; Immutable = '{"id":102,"name":"release-tags-immutable","target":"tag","enforcement":"active","conditions":{"ref_name":{"include":["refs/tags/v*","refs/tags/prerelease-v*"],"exclude":[]}},"rules":[{"type":"deletion"},{"type":"non_fast_forward"}]}'; Error = 'exact active release-tag immutability boundary' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment `
            -RulesetList $(if ($List) { $List } else { $script:RulesetList }) `
            -CreationRuleset $(if ($Creation) { $Creation } else { $script:CreationRuleset }) `
            -ImmutableRuleset $(if ($Immutable) { $Immutable } else { $script:ImmutableRuleset })
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match $Error
    }

    It 'Acknowledges only the trusted signer path for the Poutine checkout rule' -Tag 'Poutine' {
        $config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.poutine.yml') -Raw -Encoding utf8 |
            ConvertFrom-Yaml
        $exceptions = @($config['skip'] | Where-Object {
                @($_['rule']) -contains 'untrusted_checkout_exec' -and
                @($_['path']) -contains '.github/workflows/extension-provenance-signer.yml'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('job', 'path', 'rule')
        [string[]]@($exceptions[0]['job']) | Should -Be @('package')

        Get-WorkflowText -Name 'extension-provenance-signer.yml' |
            Should -Not -Match 'poutine:ignore'
    }

    It 'Acknowledges only the exact setup-uv package for its creator finding' -Tag 'Poutine' {
        $config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.poutine.yml') -Raw -Encoding utf8 |
            ConvertFrom-Yaml
        $exceptions = @($config['skip'] | Where-Object {
                @($_['rule']) -contains 'github_action_from_unverified_creator_used' -and
                @($_['purl']) -contains 'pkg:githubactions/astral-sh/setup-uv'
            })
        $exceptions | Should -HaveCount 1
        @($exceptions[0].Keys | Sort-Object) | Should -Be @('purl', 'rule')
        [string[]]@($exceptions[0]['purl']) | Should -Be @('pkg:githubactions/astral-sh/setup-uv')
    }

    It 'Verifies the event-default signer checkout before source execution' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $checkout = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Checkout code'
        $checkout['with'].Contains('ref') | Should -BeFalse
        $verify = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Verify checked-out source'
        [string]$verify['env']['EXPECTED_SOURCE'] | Should -BeExactly '${{ github.sha }}'
        [string]$verify['run'] | Should -Match 'git rev-parse HEAD'
        [string]$verify['run'] | Should -Match 'CHECKED_OUT_SOURCE.*EXPECTED_SOURCE'
    }

    It 'Checks out the run commit for release verification' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'verify-provenance' -StepName 'Checkout verification script'
        [string]$step['with']['ref'] | Should -BeExactly '${{ github.sha }}'
    }

    It 'Retains the tag identity gate that makes the run commit trusted' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $identity = Get-NamedJobStep -Document $document -JobName 'validate-release' -StepName 'Validate tag source and committed release state'
        [string]$identity['run'] | Should -Match 'TAG_SHA.*EVENT_SHA'
        [string]$document['jobs']['validate-release']['outputs']['source-sha'] | Should -BeExactly '${{ steps.identity.outputs.source-sha }}'
        [string[]]@($document['jobs']['extension-provenance']['needs']) | Should -Contain 'validate-release'
        [string[]]@($document['jobs']['verify-provenance']['needs']) | Should -Contain 'validate-release'
    }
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
Describe 'Immutable promotion validation' -Tag 'Unit' {
    $script:PromotionJobs = @(
        @{ Workflow = 'pr-validation.yml'; JobName = 'gate-completeness-check' }
        @{ Workflow = 'release-stable-publish.yml'; JobName = 'validate-trigger' }
    )

    It 'Uses no pull-request Git transport in <Workflow> job <JobName>' -ForEach $script:PromotionJobs {
        $steps = Get-JobStepText -Document (Get-WorkflowDocument -Name $Workflow) -JobName $JobName
        @($steps | Where-Object { $_ -match 'git\s+fetch|git\s+pull|gh\s+pr\s+checkout|refs/pull/' }) | Should -HaveCount 0
    }

    It 'Pins every promotion content read to a resolved commit in <Workflow> job <JobName>' -ForEach $script:PromotionJobs {
        $text = (Get-JobStepText -Document (Get-WorkflowDocument -Name $Workflow) -JobName $JobName) -join "`n"
        $refs = @([regex]::Matches($text, '\?ref=\$(?<name>[A-Za-z_]+)') | ForEach-Object { $_.Groups['name'].Value } | Sort-Object -Unique)
        $refs | Should -Not -BeNullOrEmpty
        @($refs | Where-Object { $_ -notin @('HEAD_SHA', 'EVENT_SHA', 'TARGET_SHA', 'BASELINE_SHA', 'SOURCE_SHA', 'STABLE_SHA', 'PRERELEASE_SHA') }) |
            Should -BeNullOrEmpty
    }

    It 'Bounds annotated tag peeling in <Workflow> job <JobName>' -ForEach $script:PromotionJobs {
        $text = (Get-JobStepText -Document (Get-WorkflowDocument -Name $Workflow) -JobName $JobName) -join "`n"
        $text | Should -Match 'hop.*-lt 10'
        $text | Should -Match 'tag chain revisits'
        $text | Should -Match 'unsupported object type'
        $text | Should -Match 'did not peel to a commit'
    }

    It 'Proves containment through compare status rather than local ancestry in <Workflow> job <JobName>' -ForEach $script:PromotionJobs {
        $text = (Get-JobStepText -Document (Get-WorkflowDocument -Name $Workflow) -JobName $JobName) -join "`n"
        $text | Should -Match 'compare/\$SOURCE_SHA\.\.\.'
        $text | Should -Match "'ahead'"
        $text | Should -Match "'identical'"
        $text | Should -Not -Match 'merge-base'
    }

    It 'Declares only the token scope each promotion job needs' {
        $gate = (Get-WorkflowDocument -Name 'pr-validation.yml')['jobs']['gate-completeness-check']['permissions']
        [string]$gate['contents'] | Should -BeExactly 'read'
        [string]$gate['pull-requests'] | Should -BeExactly 'read'
        @($gate.Keys) | Should -HaveCount 2

        # The Stable trigger compares immutable event SHAs, so it needs no
        # pull-request scope at all.
        $trigger = (Get-WorkflowDocument -Name 'release-stable-publish.yml')['jobs']['validate-trigger']['permissions']
        [string]$trigger['contents'] | Should -BeExactly 'read'
        @($trigger.Keys) | Should -HaveCount 1
    }

    It 'Retains every Stable trigger gate without a validation checkout' {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $names = [string[]]@($document['jobs']['validate-trigger']['steps'] | ForEach-Object { [string]$_['name'] })
        $names | Should -Not -Contain 'Checkout Stable trigger validation workspace'

        $steps = Get-JobStepText -Document $document -JobName 'validate-trigger'
        foreach ($gate in @(
                'is not a merged same-repository pull request',
                'does not match event SHA',
                'is not an authorized Stable release head',
                'is not a published, non-draft GitHub PreRelease',
                'but the PreRelease manifest carries',
                'is not contained in release/prerelease',
                'does not contain selected source',
                'still carries release-as')) {
            @($steps | Where-Object { $_ -match [regex]::Escape($gate) }) |
                Should -Not -BeNullOrEmpty -Because "the '$gate' check must survive the API migration"
        }
    }
}

# The release preparation tree is untrusted data. These contracts keep the write
# credential out of it and bind the push to the commit the tree was built from.
Describe 'Release preparation transport' -Tag 'Unit' {
    $script:SyncWorkflows = @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    )

    It 'Fetches release preparation data without a credential in <Workflow>' -ForEach $script:SyncWorkflows {
        $document = Get-WorkflowDocument -Name $Workflow
        $names = [string[]]@($document['jobs']['sync-release-pr']['steps'] | ForEach-Object { [string]$_['name'] })
        $names | Should -Not -Contain 'Checkout release preparation data'

        $checkouts = @($document['jobs']['sync-release-pr']['steps'] | Where-Object { [string]$_['uses'] -match 'actions/checkout@' })
        $checkouts | Should -HaveCount 1
        [string]$checkouts[0]['with']['ref'] | Should -BeExactly '${{ github.sha }}'
        [string]$checkouts[0]['with']['persist-credentials'] | Should -Match '^[Ff]alse$'

        $prepare = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' `
            -StepName 'Resolve and fetch the release preparation commit'
        [string]$prepare['run'] | Should -Match 'credential\.helper= fetch'
        [string]$prepare['run'] | Should -Not -Match 'x-access-token'
    }

    It 'Binds the preparation tree to an API-resolved immutable commit in <Workflow>' -ForEach $script:SyncWorkflows {
        $prepare = Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) -JobName 'sync-release-pr' `
            -StepName 'Resolve and fetch the release preparation commit'
        $run = [string]$prepare['run']
        $run | Should -Match 'release-please--'
        $run | Should -Match 'is not a managed release preparation branch'
        $run | Should -Match 'did not resolve to a commit SHA'
        $run | Should -Match 'moved from .* during preparation'
        $run | Should -Match 'commit=\$resolved_object'
    }

    It 'Transforms the preparation tree without the write token in <Workflow>' -ForEach $script:SyncWorkflows {
        $transform = Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) -JobName 'sync-release-pr' `
            -StepName 'Update committed version fields and retire the promotion intent'
        $transformEnv = if ($transform.Contains('env')) { $transform['env'] } else { $null }
        $envKeys = if ($null -ne $transformEnv) { [string[]]@($transformEnv.Keys) } else { @() }
        @($envKeys | Where-Object { $_ -match 'TOKEN' }) | Should -BeNullOrEmpty
        [string]$transform['run'] | Should -Not -Match 'git push'
        [string]$transform['run'] | Should -Match 'committed=false'
        [string]$transform['run'] | Should -Match 'committed=true'
    }

    It 'Scopes the write token to a lease-guarded push in <Workflow>' -ForEach $script:SyncWorkflows {
        $document = Get-WorkflowDocument -Name $Workflow
        $push = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' `
            -StepName 'Push the synchronized release preparation commit'
        [string]$push['if'] | Should -Match "steps\.transform\.outputs\.committed == 'true'"
        [string]$push['env']['GH_APP_TOKEN'] | Should -BeExactly '${{ steps.app-token.outputs.token }}'
        [string]$push['run'] | Should -Match '--force-with-lease="refs/heads/\$RELEASE_BRANCH:\$EXPECTED_COMMIT"'

        $tokenSteps = @($document['jobs']['sync-release-pr']['steps'] | Where-Object {
                $stepEnv = if ($_.Contains('env')) { $_['env'] } else { $null }
                $null -ne $stepEnv -and @($stepEnv.Keys) -contains 'GH_APP_TOKEN'
            })
        $tokenSteps | Should -HaveCount 1
    }
}

Describe 'Retained provenance and SBOM assurance' -Tag 'Unit', 'SignerIsolation' {
    BeforeAll {
        $script:ProvenanceDocument = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $script:ProvenanceSteps = Get-JobStepText -Document $script:ProvenanceDocument -JobName 'attest'
    }

    It 'Attests one VSIX with build provenance, per-VSIX SBOM, and dependency SBOM' {
        [string[]]@($script:ProvenanceDocument['jobs'].Keys | Sort-Object) | Should -Be @('attest', 'authorize', 'package')

        $packageSteps = Get-JobStepText -Document $script:ProvenanceDocument -JobName 'package'
        @($packageSteps | Where-Object { $_ -match 'anchore/sbom-action@' }) | Should -HaveCount 2
        @($script:ProvenanceSteps | Where-Object { $_ -match 'actions/attest-build-provenance@' }) | Should -HaveCount 1
        @($script:ProvenanceSteps | Where-Object { $_ -match 'actions/attest@' }) | Should -HaveCount 2

        $text = Get-WorkflowText -Name 'extension-provenance-signer.yml'
        $text | Should -Match 'sbom-path: input/\$\{\{ steps\.policy\.outputs\.sbom-name \}\}'
        $text | Should -Match 'sbom-path: input/dependencies\.spdx\.json'
    }

    It 'Resolves the built VSIX through the shared resolver' {
        $packageSteps = Get-JobStepText -Document $script:ProvenanceDocument -JobName 'package'
        @($packageSteps | Where-Object { $_ -match 'Resolve-VsixFile\.ps1 -DirectoryPath \$env:VSIX_DIRECTORY' }) | Should -HaveCount 1
        ($script:ProvenanceSteps -join "`n") | Should -Not -Match 'Resolve-VsixFile\.ps1'
    }

    It 'Exports fixed attestation sidecars without mutating a release' {
        $text = Get-WorkflowText -Name 'extension-provenance-signer.yml'
        $text | Should -Match 'attested/\$\{\{ steps\.policy\.outputs\.vsix-name \}\}\.sigstore\.json'
        $text | Should -Match 'attested/\$\{\{ steps\.policy\.outputs\.vsix-name \}\}\.intoto\.jsonl'
        ($script:ProvenanceSteps -join "`n") | Should -Not -Match 'gh release'
    }

    It 'Separates unprivileged packaging from privileged attestation' {
        $package = $script:ProvenanceDocument['jobs']['package']
        [string[]]@($package['permissions'].Keys) | Should -Be @('contents')
        [string]$package['permissions']['contents'] | Should -BeExactly 'read'
        [string[]]@($package['needs']) | Should -Be @('authorize')

        $attest = $script:ProvenanceDocument['jobs']['attest']
        [string[]]@($attest['needs']) | Should -Be @('authorize', 'package')
        [string[]]@($attest['permissions'].Keys) | Sort-Object |
            Should -Be @('artifact-metadata', 'attestations', 'contents', 'id-token')
        [string]$attest['permissions']['contents'] | Should -BeExactly 'read'
        [string]$attest['permissions']['id-token'] | Should -BeExactly 'write'
        [string]$attest['permissions']['attestations'] | Should -BeExactly 'write'
        [string]$attest['permissions']['artifact-metadata'] | Should -BeExactly 'write'

        $packageText = (Get-JobStepText -Document $script:ProvenanceDocument -JobName 'package') -join "`n"
        $packageText |
            Should -Match 'npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts'
        $packageText | Should -Not -Match 'npm ci --ignore-scripts=false'
        $packageText | Should -Match 'Package-Extension\.ps1'
        $packageText | Should -Not -Match 'actions/attest'

        $attestText = $script:ProvenanceSteps -join "`n"
        $attestText | Should -Not -Match 'npm ci'
        $attestText | Should -Not -Match 'Package-Extension\.ps1'
        $attestText | Should -Not -Match 'actions/checkout@|\./scripts/|(\./|\$/)\.github/actions/'
    }

    It 'Requires the attestation source ref to be this run commit' {
        $script:ProvenanceDocument['on']['workflow_call']['inputs']['source-ref']['required'] | Should -BeTrue
        @($script:ProvenanceSteps | Where-Object { $_ -match 'inputs do not match the immutable release event identity' }) | Should -HaveCount 1
    }

    It 'Accepts only the exact fixed attestation input and local digests' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document $script:ProvenanceDocument -JobName 'attest' `
            -StepName 'Validate fixed attestation input'
        $result = Invoke-AttestationInputShellStep -Body ([string]$step['run'])
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects forged attestation manifest field <Name>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'source SHA'; Mutate = { param($Manifest) $Manifest.sourceSha = '2222222222222222222222222222222222222222' } }
        @{ Name = 'release tag'; Mutate = { param($Manifest) $Manifest.releaseTag = 'v3.6.0' } }
        @{ Name = 'channel'; Mutate = { param($Manifest) $Manifest.channel = 'PreRelease' } }
        @{ Name = 'version'; Mutate = { param($Manifest) $Manifest.version = '3.6.0' } }
        @{ Name = 'basename'; Mutate = { param($Manifest) $Manifest.files[0].name = '../hve-core-3.4.0.vsix' } }
        @{ Name = 'digest'; Mutate = { param($Manifest) $Manifest.files[0].sha256 = ('a' * 64) } }
        @{ Name = 'duplicate'; Mutate = { param($Manifest) $Manifest.files[1] = $Manifest.files[0] } }
        @{ Name = 'unknown policy'; Mutate = { param($Manifest) $Manifest['unexpected'] = 'value' } }
    ) {
        $step = Get-NamedJobStep -Document $script:ProvenanceDocument -JobName 'attest' `
            -StepName 'Validate fixed attestation input'
        $result = Invoke-AttestationInputShellStep -Body ([string]$step['run']) -ManifestMutation $Mutate
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'manifest does not match frozen attestation policy'
    }

    It 'Rejects an extra attestation input file before signing' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document $script:ProvenanceDocument -JobName 'attest' `
            -StepName 'Validate fixed attestation input'
        $result = Invoke-AttestationInputShellStep -Body ([string]$step['run']) -ExtraFile 'alias.vsix'
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'exact fixed file set'
    }

    It 'Verifies release provenance for one VSIX in the tag producer' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $steps = Get-JobStepText -Document $document -JobName 'verify-provenance'
        @($steps | Where-Object { $_ -match 'Invoke-ProvenanceVerification\.ps1' }) | Should -HaveCount 1
        $download = Get-NamedJobStep -Document $document -JobName 'verify-provenance' `
            -StepName 'Download attested extension artifact'
        [string]$download['with']['name'] | Should -BeExactly 'extension-attested'
        [string]$download['with']['digest-mismatch'] | Should -BeExactly 'error'
    }

    It 'Generates the dependency SBOM only after authorization in the read-only package job' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $steps = Get-JobStepText -Document $document -JobName 'package'
        $dependencySbom = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Generate dependency SBOM'
        [string]$dependencySbom['with']['output-file'] | Should -BeExactly 'attestation-input/dependencies.spdx.json'
        @($steps | Where-Object { $_ -match 'gh release upload' }) | Should -HaveCount 0

        $artifactNames = [string[]]@($document['jobs']['attest']['steps'] |
                Where-Object { $_.Contains('with') -and $_['with'].Contains('name') } |
                ForEach-Object { [string]$_['with']['name'] })
        $artifactNames | Should -Contain 'sbom-dependencies'
        $attestedUpload = Get-NamedJobStep -Document $document -JobName 'attest' -StepName 'Upload fixed attested artifact'
        [string]$attestedUpload['with']['path'] | Should -Match 'attested/dependencies\.spdx\.json'

        $producer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $producer['jobs'].Contains('generate-dependency-sbom') | Should -BeFalse
        [string[]]@($producer['jobs']['vex-attest']['needs']) | Should -Contain 'extension-provenance'
        [string[]]@($producer['jobs']['sbom-diff']['needs']) | Should -Contain 'extension-provenance'
    }
}

Describe 'Retained marketplace publication' -Tag 'Unit' {
    BeforeAll {
        $script:PublishDocument = Get-WorkflowDocument -Name 'extension-marketplace-publish.yml'
    }

    It 'Runs validation, verification, preparation, and publication in that order' {
        # Parsed YAML mappings carry no key order, so membership and the needs
        # closure express the sequence instead.
        [string[]]@($script:PublishDocument['jobs'].Keys) | Sort-Object |
            Should -Be @('prepare-publisher', 'publish', 'validate-inputs', 'verify')
        [string[]]@($script:PublishDocument['jobs']['verify']['needs']) | Should -Be @('validate-inputs')
        [string[]]@($script:PublishDocument['jobs']['prepare-publisher']['needs']) | Should -Be @('validate-inputs', 'verify')
        [string[]]@($script:PublishDocument['jobs']['publish']['needs']) | Should -Be @('validate-inputs', 'verify', 'prepare-publisher')
    }

    It 'Requires only the release tag and channel flag' {
        $inputs = $script:PublishDocument['on']['workflow_call']['inputs']
        [string[]]@($inputs.Keys) | Sort-Object | Should -Be @('pre-release', 'tag')
        $inputs['tag']['required'] | Should -BeTrue
    }

    It 'Validates the channel tag namespace and minor parity before any credential' {
        $steps = Get-JobStepText -Document $script:PublishDocument -JobName 'validate-inputs'
        @($steps | Where-Object { $_ -match 'Release tag does not match the selected channel' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'requires an \$expected_parity_label minor version' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'azure/login@' }) | Should -HaveCount 0
    }

    It 'Downloads exactly one attested hve-core VSIX from the release tag' {
        $steps = Get-JobStepText -Document $script:PublishDocument -JobName 'verify'
        @($steps | Where-Object { $_ -match "--pattern 'hve-core-\*\.vsix'" }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'Expected exactly one hve-core VSIX' }) | Should -HaveCount 1
    }

    It 'Verifies attested provenance in both the verify and publish jobs' {
        foreach ($job in @('verify', 'publish')) {
            $steps = Get-JobStepText -Document $script:PublishDocument -JobName $job
            @($steps | Where-Object { $_ -match 'gh attestation verify "\$VSIX_FILE"' }) |
                Should -HaveCount 1 -Because "job '$job' verifies before it trusts the artifact"
            @($steps | Where-Object { $_ -match '--signer-workflow "?\$SIGNER_WORKFLOW"?' }) | Should -HaveCount 1
            @($steps | Where-Object { $_ -match '--source-digest "\$RELEASE_DIGEST"' }) | Should -HaveCount 1
        }
    }

    # Publish credentials become active only in the protected environment job,
    # and the toolchain install that runs lifecycle scripts stays outside it.
    It 'Holds the marketplace credentials boundary' {
        [string]$script:PublishDocument['jobs']['publish']['environment'] | Should -BeExactly 'marketplace'
        $script:PublishDocument['jobs']['prepare-publisher'].Contains('environment') | Should -BeFalse

        $prepareSteps = Get-JobStepText -Document $script:PublishDocument -JobName 'prepare-publisher'
        @($prepareSteps |
                Where-Object { $_ -match 'npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts' }) |
            Should -HaveCount 1
        ($prepareSteps -join "`n") | Should -Not -Match 'ignore-scripts=false'

        $publishSteps = Get-JobStepText -Document $script:PublishDocument -JobName 'publish'
        @($publishSteps | Where-Object { $_ -match 'npm ci' }) | Should -HaveCount 0
        @($publishSteps | Where-Object { $_ -match 'azure/login@' }) | Should -HaveCount 1
        @($publishSteps | Where-Object { $_ -match '"\$VSCE_BIN" "\$\{arguments\[@\]\}"' }) | Should -HaveCount 1
    }

    It 'Binds publication to the one hve-core identity inside the protected job' {
        $publishSteps = Get-JobStepText -Document $script:PublishDocument -JobName 'publish'
        @($publishSteps | Where-Object { $_ -match ([regex]::Escape("EXTENSION_NAME='hve-core'")) }) | Should -HaveCount 1
        @($publishSteps | Where-Object { $_ -match '\.psm1|Get-ExtensionIdentity|Get-ExtensionVsixGlob' }) | Should -HaveCount 0
    }

    It 'Carries the channel pre-release flag into vsce' {
        $publishSteps = Get-JobStepText -Document $script:PublishDocument -JobName 'publish'
        @($publishSteps | Where-Object { $_ -match 'arguments\+=\(--pre-release\)' }) | Should -HaveCount 1
    }

    It 'Publishes only from the marketplace publish workflow' {
        foreach ($workflow in $script:PackagingWorkflow) {
            if ($workflow -eq 'extension-marketplace-publish.yml') { continue }
            (Get-WorkflowText -Name $workflow) |
                Should -Not -Match '(^|\s)vsce\s+publish(\s|$)|"\$VSCE_BIN"\s+publish' `
                -Because "$workflow must route publication through the shared workflow"
        }
    }

    It 'Feeds the released tag into the publish workflow from <Workflow>' -ForEach @(
        @{ Workflow = 'release-marketplace-prerelease.yml'; Source = 'validate-version'; PreRelease = $true }
        @{ Workflow = 'release-marketplace-stable.yml'; Source = 'normalize-version'; PreRelease = $false }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $publish = $document['jobs']['publish']
        [string]$publish['uses'] | Should -BeExactly '$/.github/workflows/extension-marketplace-publish.yml'
        [string]$publish['with']['tag'] | Should -BeExactly "`${{ needs.$Source.outputs.tag }}"
        $publish['with']['pre-release'] | Should -Be $PreRelease
        $publish['with'].Contains('packages-matrix') | Should -BeFalse
        [string]$publish['if'] | Should -Match 'dry-run'
    }

    It 'Verifies the released catalog version before publishing in <Workflow>' -ForEach @(
        @{ Workflow = 'release-marketplace-prerelease.yml' }
        @{ Workflow = 'release-marketplace-stable.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $document['jobs'].Contains('verify-catalog') | Should -BeTrue
        $document['jobs'].Contains('discover') | Should -BeFalse
        $steps = Get-JobStepText -Document $document -JobName 'verify-catalog'
        @($steps | Where-Object { $_ -match 'Catalog version \$catalog_version at the release ref does not match' }) | Should -HaveCount 1
    }

    It 'Authenticates to Azure without a subscription' {
        $step = Get-NamedJobStep -Document $script:PublishDocument `
            -JobName 'publish' -StepName 'Azure Login (OIDC)'
        [string]$step['uses'] | Should -Match '^azure/login@'
        $step['with']['allow-no-subscriptions'] | Should -BeTrue
        $step['with'].Contains('subscription-id') | Should -BeFalse
        [string[]]@($script:PublishDocument['on']['workflow_call']['secrets'].Keys | Sort-Object) |
            Should -Be @('AZURE_CLIENT_ID', 'AZURE_TENANT_ID')
    }

    It 'Passes no subscription secret through the publish workflow or its callers' {
        foreach ($workflow in @(
                'extension-marketplace-publish.yml',
                'release-marketplace-stable.yml',
                'release-marketplace-prerelease.yml'
            )) {
            (Get-WorkflowText -Name $workflow) |
                Should -Not -Match 'AZURE_SUBSCRIPTION_ID' `
                -Because "$workflow must not pass the subscription secret"
        }
    }

    It 'Reads the expected toolchain digest from the protected publisher commit' {
        $validation = Get-NamedJobStep -Document $script:PublishDocument `
            -JobName 'validate-inputs' -StepName 'Validate publication inputs'
        [string]$validation['run'] |
            Should -Match 'contents/scripts/extension/marketplace-publisher/toolchain\.sha256\?ref=\$PUBLISHER_DIGEST'
        $validationOutputs = $script:PublishDocument['jobs']['validate-inputs']['outputs']
        $validationOutputs.Contains('toolchain-digest') | Should -BeTrue
        $verify = Get-NamedJobStep -Document $script:PublishDocument `
            -JobName 'publish' -StepName 'Verify publisher toolchain digest'
        [string]$verify['env']['EXPECTED_DIGEST'] |
            Should -BeExactly '${{ needs.validate-inputs.outputs.toolchain-digest }}'
    }

    It 'Verifies the toolchain digest before any extracted tool runs' {
        $steps = [string[]]@(
            $script:PublishDocument['jobs']['publish']['steps'] |
                ForEach-Object { [string]$_['name'] }
        )
        $steps.IndexOf('Extract publisher toolchain') | Should -BeGreaterThan -1
        $steps.IndexOf('Verify publisher toolchain digest') |
            Should -BeGreaterThan $steps.IndexOf('Extract publisher toolchain')
        $steps.IndexOf('Check publisher toolchain version') |
            Should -BeGreaterThan $steps.IndexOf('Verify publisher toolchain digest')
        $steps.IndexOf('Azure Login (OIDC)') |
            Should -BeGreaterThan $steps.IndexOf('Check publisher toolchain version')
        $extract = Get-NamedJobStep -Document $script:PublishDocument `
            -JobName 'publish' -StepName 'Extract publisher toolchain'
        [string]$extract['run'] | Should -Not -Match '--version'
    }
}

Describe 'Retained release reconciliation and OpenVEX' -Tag 'Unit', 'ReleaseRecovery' {
    It 'Reconciles a matching published release against channel-specific fixed assets' {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
            -JobName 'validate-release' -StepName 'Verify published release assets'
        $run = [string]$step['run']
        $run | Should -Match 'Assert-ReleaseAssetSet\.ps1'
        $run | Should -Match 'dependencies\.spdx\.json'
        $run | Should -Match 'hve-core\.openvex\.json'
        $run | Should -Match 'dependency-diff\.md'
        $run | Should -Match "CHANNEL.*Stable"
        [string]$step['if'] | Should -Match "release-state == 'published'"
    }

    It 'Verifies every committed version field at the tag event commit' -Tag 'PluginCatalog' {
        $steps = Get-JobStepText -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') -JobName 'validate-release'
        $verify = @($steps | Where-Object { $_ -match 'but the tag declares \$RELEASE_VERSION' })
        $verify | Should -HaveCount 1
        foreach ($path in @('package\.json', 'package-lock\.json',
                'package-lock\.json:\.packages\[""\]\.version', 'release-please.*manifest\.json',
                'extension/templates/package\.template\.json', 'plugin\.json',
                '\.github/plugin/marketplace\.json:\.metadata\.version',
                'length > 0 and all\(\.\[\]; \.version == \$version',
                'git cat-file blob "HEAD:\./\$source/plugin\.json"')) {
            $verify[0] | Should -Match $path
        }
    }

    It 'Attests and uploads the Stable OpenVEX document' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string]$document['jobs']['vex-attest']['uses'] | Should -BeExactly '$/.github/workflows/vex-attest.yml'
        [string]$document['jobs']['vex-attest']['with']['sbom-artifact'] | Should -BeExactly 'sbom-dependencies'
        [string]$document['jobs']['vex-attest']['if'] | Should -Match "channel == 'Stable'"

        $verifySteps = Get-JobStepText -Document $document -JobName 'verify-provenance'
        @($verifySteps | Where-Object { $_ -match "\-p 'hve-core\.openvex\.json'" }) | Should -HaveCount 1
        [string[]]@($document['jobs']['verify-provenance']['needs']) | Should -Contain 'vex-attest'
        [string[]]@($document['jobs']['publish-release']['needs']) | Should -Contain 'vex-attest'
    }

    It 'Documents source-bound subject-specific verification without a plugin ZIP instruction' {
        $notes = [string](Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
                -JobName 'append-verification-notes' -StepName 'Append verification section to release notes')['run']
        $notes | Should -Match 'gh attestation verify <file>\.vsix'
        $notes | Should -Match 'gh attestation verify hve-core\.openvex\.json'
        $notes | Should -Match 'gh attestation verify dependencies\.spdx\.json'
        $notes | Should -Match 'SOURCE_SHA=\$\(gh api'
        @([regex]::Matches($notes, '--source-digest')) | Should -HaveCount 3
        @([regex]::Matches($notes, '--source-ref')) | Should -HaveCount 3
        $notes | Should -Match 'extension-provenance-signer\.yml'
        $notes | Should -Match 'a2f0596280bff57996c534091194cbc92e73a472'
        $notes | Should -Match 'SBOMs are\s+predicate payloads'
        $notes | Should -Not -Match 'All release assets include.*build-provenance'
        $notes | Should -Not -Match '<file>\.zip'
        $notes | Should -Not -Match 'Until statements are added|carries no vulnerability assessments'
    }

    It 'Applies one byte-stable managed verification block across sequential reruns' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
            -JobName 'append-verification-notes' -StepName 'Append verification section to release notes'
        $initial = "Release-please prose.`n`nMaintainer prose.`n"
        $once = Invoke-ReleaseNotesShellStep -Body ([string]$step['run']) -InitialBody $initial -RunCount 1
        $twice = Invoke-ReleaseNotesShellStep -Body ([string]$step['run']) -InitialBody $initial -RunCount 2

        [int[]]$once.ExitCode | Should -Be @(0)
        [int[]]$twice.ExitCode | Should -Be @(0, 0)
        $once.Body | Should -BeExactly $twice.Body
        $twice.Body.StartsWith($initial, [System.StringComparison]::Ordinal) | Should -BeTrue
        @([regex]::Matches($twice.Body, '<!-- hve-core:verification:start -->')) | Should -HaveCount 1
        @([regex]::Matches($twice.Body, '<!-- hve-core:verification:end -->')) | Should -HaveCount 1
        $twice.EditCount | Should -Be 2
    }

    It 'Replaces one managed block while preserving surrounding prose exactly' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
            -JobName 'append-verification-notes' -StepName 'Append verification section to release notes'
        $prefix = "Before managed block.`n`n"
        $suffix = "`n`nAfter managed block.`n"
        $initial = $prefix + '<!-- hve-core:verification:start -->old<!-- hve-core:verification:end -->' + $suffix
        $result = Invoke-ReleaseNotesShellStep -Body ([string]$step['run']) -InitialBody $initial

        $result.ExitCode | Should -Be @(0)
        $result.Body.StartsWith($prefix, [System.StringComparison]::Ordinal) | Should -BeTrue
        $result.Body.EndsWith($suffix, [System.StringComparison]::Ordinal) | Should -BeTrue
        $result.Body | Should -Not -Match '>old<'
    }

    It 'Rejects malformed managed marker state <Name> before editing' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'lone start'; Body = 'before<!-- hve-core:verification:start -->after' }
        @{ Name = 'lone end'; Body = 'before<!-- hve-core:verification:end -->after' }
        @{ Name = 'reversed'; Body = '<!-- hve-core:verification:end --><!-- hve-core:verification:start -->' }
        @{ Name = 'unknown marker'; Body = '<!-- hve-core:verification:begin --><!-- hve-core:verification:end -->' }
        @{ Name = 'nested markers'; Body = '<!-- hve-core:verification:start --><!-- hve-core:verification:start --><!-- hve-core:verification:end --><!-- hve-core:verification:end -->' }
        @{ Name = 'duplicate pairs'; Body = '<!-- hve-core:verification:start --><!-- hve-core:verification:end --><!-- hve-core:verification:start --><!-- hve-core:verification:end -->' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
            -JobName 'append-verification-notes' -StepName 'Append verification section to release notes'
        $result = Invoke-ReleaseNotesShellStep -Body ([string]$step['run']) -InitialBody $Body

        $result.ExitCode | Should -Not -Be @(0)
        $result.EditCount | Should -Be 0
        $result.Body | Should -BeExactly $Body
    }

    It 'Skips every artifact-producing chain for a matching published release' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        foreach ($job in @('extension-provenance', 'vex-attest', 'sbom-diff', 'append-verification-notes')) {
            [string]$document['jobs'][$job]['if'] |
                Should -Match "release-state == 'draft'" -Because "job '$job' must not rebuild a published release"
        }
    }

    It 'Leaves both merged-pull-request workflows with pre-tag jobs only' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        [string[]]@($document['jobs'].Keys) | Sort-Object |
            Should -Be @('release-please', 'resolve-merge', 'sync-release-pr', 'validate-trigger')
        (Get-WorkflowText -Name $Workflow) | Should -Not -Match 'extension-vsix|sbom-dependencies|attest-build-provenance|vex-attest|verify-provenance|publish-release|close-milestone'
    }
}

Describe 'VEX detection fail-closed contract' -Tag 'Unit', 'VexDetection' {
    BeforeAll {
        $script:VexWorkflow = Get-WorkflowDocument -Name 'vex-detect.yml'
        $script:VexWorkflowText = Get-WorkflowText -Name 'vex-detect.yml'
        $step = Get-NamedJobStep -Document $script:VexWorkflow -JobName 'vex-detect' `
            -StepName 'Diff findings against VEX document'
        $embedded = [regex]::Match(
            [string]$step['run'],
            "(?ms)\Apython3 - <<'PY'\r?\n(?<Body>.*?)\r?\nPY\s*\z"
        )
        if (-not $embedded.Success) {
            throw 'Unable to extract the VEX detection Python body from vex-detect.yml'
        }
        $script:VexDiffPython = $embedded.Groups['Body'].Value

        function Invoke-VexDiffPythonFixture {
            <#
            .SYNOPSIS
                Runs the workflow Python body against files in Pester TestDrive.
            #>
            [CmdletBinding()]
            [OutputType([pscustomobject])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$Root,

                [Parameter(Mandatory = $false)]
                [string]$ScanExitCode = '0',

                [Parameter(Mandatory = $false)]
                [bool]$CreateScanFile = $true,

                [Parameter(Mandatory = $false)]
                [AllowEmptyString()]
                [string]$ScanContent = '{"results":[]}',

                [Parameter(Mandatory = $false)]
                [bool]$CreateVexFile = $true,

                [Parameter(Mandatory = $false)]
                [AllowEmptyString()]
                [string]$VexContent = '{"statements":[]}'
            )

            $fixture = Join-Path $Root ('vex-' + [Guid]::NewGuid().ToString('n'))
            New-Item -ItemType Directory -Path $fixture -Force | Out-Null
            $scanPath = Join-Path $fixture 'osv-results.json'
            $vexPath = Join-Path $fixture 'hve-core.openvex.json'
            $issueBodyPath = Join-Path $fixture 'vex-issue-body.md'
            $outputPath = Join-Path $fixture 'github-output.txt'
            $utf8NoBom = [Text.UTF8Encoding]::new($false)
            if ($CreateScanFile) {
                [IO.File]::WriteAllText($scanPath, $ScanContent, $utf8NoBom)
            }
            if ($CreateVexFile) {
                [IO.File]::WriteAllText($vexPath, $VexContent, $utf8NoBom)
            }

            $environment = @{
                GITHUB_OUTPUT     = $outputPath
                ISSUE_BODY_PATH   = $issueBodyPath
                SCAN_EXIT_CODE    = $ScanExitCode
                SCAN_RESULTS_PATH = $scanPath
                VEX_PATH          = $vexPath
            }
            $previousEnvironment = @{}
            foreach ($name in $environment.Keys) {
                $previousEnvironment[$name] = [Environment]::GetEnvironmentVariable(
                    $name,
                    [EnvironmentVariableTarget]::Process
                )
                [Environment]::SetEnvironmentVariable(
                    $name,
                    $environment[$name],
                    [EnvironmentVariableTarget]::Process
                )
            }

            try {
                $output = & $script:PythonCommand -c $script:VexDiffPython 2>&1
                $exitCode = $LASTEXITCODE
                $githubOutput = if (Test-Path -LiteralPath $outputPath -PathType Leaf) {
                    Get-Content -LiteralPath $outputPath -Raw -Encoding utf8
                } else {
                    ''
                }
            } finally {
                foreach ($name in $environment.Keys) {
                    [Environment]::SetEnvironmentVariable(
                        $name,
                        $previousEnvironment[$name],
                        [EnvironmentVariableTarget]::Process
                    )
                }
            }

            return [pscustomobject]@{
                ExitCode     = $exitCode
                Output       = [string]::Join("`n", [string[]]@($output))
                GithubOutput = $githubOutput
            }
        }
    }

    It 'Rejects scanner and VEX fail-open fallbacks and gates issue mutation' {
        $failOpenFallback = 'echo ''{"results":[]}'' > /tmp/osv-results.json'
        $script:VexWorkflowText | Should -Not -Match ([regex]::Escape($failOpenFallback))
        $script:VexWorkflowText | Should -Not -Match 'except json\.JSONDecodeError'
        $script:VexWorkflowText | Should -Not -Match 'except \(FileNotFoundError, json\.JSONDecodeError\)'

        $fileStep = Get-NamedJobStep -Document $script:VexWorkflow -JobName 'vex-detect' `
            -StepName 'File or update detection issue'
        [string]$fileStep['if'] |
            Should -BeExactly '${{ steps.diff.outputs.verified == ''true'' && steps.diff.outputs.count != '''' && steps.diff.outputs.count != ''0'' }}'

        $closeStep = Get-NamedJobStep -Document $script:VexWorkflow -JobName 'vex-detect' `
            -StepName 'Close detection issue when all vulnerabilities are triaged'
        [string]$closeStep['if'] |
            Should -BeExactly '${{ steps.diff.outputs.verified == ''true'' && steps.diff.outputs.count == ''0'' }}'

        $diffStep = Get-NamedJobStep -Document $script:VexWorkflow -JobName 'vex-detect' `
            -StepName 'Diff findings against VEX document'
        [string]$diffStep['env']['SCAN_EXIT_CODE'] |
            Should -BeExactly '${{ steps.scan.outputs.exit_code }}'
        [string]$diffStep['run'] | Should -Not -Match '\$\{\{'
    }

    It 'Fails closed for a missing scan file' -Skip:$script:SkipVexPythonFixtureTests {
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive -CreateScanFile $false

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Fails closed for <Name>' -Skip:$script:SkipVexPythonFixtureTests -ForEach @(
        @{ Name = 'an empty scan file'; ScanContent = ''; ScanExitCode = '0' }
        @{ Name = 'truncated scan JSON'; ScanContent = '{"results": ['; ScanExitCode = '0' }
        @{ Name = 'malformed scan JSON'; ScanContent = 'not json'; ScanExitCode = '0' }
        @{ Name = 'a non-object scan root'; ScanContent = '[]'; ScanExitCode = '0' }
        @{ Name = 'a scan without results'; ScanContent = '{}'; ScanExitCode = '0' }
        @{ Name = 'a non-list results value'; ScanContent = '{"results": null}'; ScanExitCode = '0' }
        @{ Name = 'exit code 1 with no vulnerabilities'; ScanContent = '{"results":[]}'; ScanExitCode = '1' }
        @{
            Name         = 'exit code 0 with vulnerabilities'
            ScanContent  = '{"results":[{"packages":[{"vulnerabilities":[{"id":"CVE-2026-0001"}]}]}]}'
            ScanExitCode = '0'
        }
    ) {
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive `
            -ScanContent $ScanContent -ScanExitCode $ScanExitCode

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Fails closed for <Name>' -Skip:$script:SkipVexPythonFixtureTests -ForEach @(
        @{ Name = 'a missing VEX document'; CreateVexFile = $false; VexContent = '' }
        @{ Name = 'a malformed VEX document'; CreateVexFile = $true; VexContent = 'not json' }
    ) {
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive `
            -CreateVexFile $CreateVexFile -VexContent $VexContent

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Reports a valid clean scan as verified' -Skip:$script:SkipVexPythonFixtureTests {
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive

        $result.ExitCode | Should -Be 0
        $result.GithubOutput | Should -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Match '(?m)^count=0\r?$'
    }

    It 'Reports only vulnerabilities without a terminal VEX statement' -Skip:$script:SkipVexPythonFixtureTests {
        $scan = @'
{"results":[{"source":{"path":"package-lock.json"},"packages":[{"package":{"name":"left-pad","version":"1.2.3"},"groups":[],"vulnerabilities":[{"id":"CVE-2026-0001","aliases":[]},{"id":"CVE-2026-0002","aliases":[]}]}]}]}
'@
        $vex = @'
{"statements":[{"vulnerability":{"name":"CVE-2026-0002"},"status":"not_affected"}]}
'@
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive -ScanExitCode '1' `
            -ScanContent $scan -VexContent $vex

        $result.ExitCode | Should -Be 0
        $result.GithubOutput | Should -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Match '(?m)^count=1\r?$'
    }
}

Describe 'Release-please ownership and promotion transforms' -Tag 'Unit' {
    It 'Versions the root manifest and every locator in <Config>' -Tag 'PluginCatalog' -ForEach @(
        @{ Config = 'release-please-config.json' }
        @{ Config = 'release-please-prerelease-config.json' }
    ) {
        $path = Join-Path $script:RepositoryRoot $Config
        $config = Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json
        $extraFiles = @($config.packages.'.'.'extra-files')
        @($extraFiles | Where-Object { $_.path -eq 'plugin.json' -and $_.jsonpath -eq '$.version' }) |
            Should -HaveCount 1
        @($extraFiles | Where-Object { $_.path -eq '.github/plugin/marketplace.json' -and $_.jsonpath -eq '$.plugins[*].version' }) |
            Should -HaveCount 1
        $catalogPath = Join-Path $script:RepositoryRoot '.github/plugin/marketplace.json'
        $sources = (Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json).plugins.source
        $manifests = @($sources | ForEach-Object { [System.IO.Path]::GetFullPath((Join-Path $script:RepositoryRoot $_ 'plugin.json')) })
        foreach ($target in @($extraFiles | Where-Object { $_.path -match '(^|/)plugin\.json$' })) {
            $manifests | Should -Contain ([System.IO.Path]::GetFullPath((Join-Path $script:RepositoryRoot $target.path)))
        }
    }

    It 'Keeps matching valid bootstrap anchors in <Config>' -ForEach @(
        @{ Config = 'release-please-config.json' }
        @{ Config = 'release-please-prerelease-config.json' }
    ) {
        $path = Join-Path $script:RepositoryRoot $Config
        $config = Get-Content -LiteralPath $path -Raw -Encoding utf8 | ConvertFrom-Json
        $topLevel = [string]$config.'bootstrap-sha'
        $package = [string]$config.packages.'.'.'bootstrap-sha'
        $topLevel | Should -Match '^[0-9a-f]{40}$'
        $package | Should -Match '^[0-9a-f]{40}$'
        $topLevel | Should -BeExactly $package
    }

    It 'Creates no tag or GitHub release outside release-please in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
    ) {
        $text = Get-WorkflowText -Name $Workflow
        $text | Should -Not -Match 'gh release create'
        $text | Should -Not -Match 'git tag'
        $text | Should -Not -Match 'git push .*refs/tags'
    }

    It 'Runs release-please as the sole release pull request and tag creator in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $steps = Get-JobStepText -Document (Get-WorkflowDocument -Name $Workflow) -JobName 'release-please'
        @($steps | Where-Object { $_ -match 'googleapis/release-please-action@' }) | Should -HaveCount 1
    }

    It 'Normalizes versions and syncs the plugin manifest during <Workflow> promotion' -ForEach @(
        @{ Workflow = 'release-prerelease-prepare.yml'; Job = 'prepare-promotion'; Step = 'Refresh the promotion head' }
        @{ Workflow = 'release-stable.yml'; Job = 'prepare-promotion'; Step = 'Refresh the promotion head' }
    ) {
        $run = [string](Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) -JobName $Job -StepName $Step)['run']
        $run | Should -Match 'scripts/plugins/Sync-PluginManifest\.ps1'
        $run | Should -Match 'scripts/release/Set-RepositoryVersion\.ps1'
        $run | Should -Match '-Version "\$TARGET_VERSION"'
        $run | Should -Match '-RepoRoot "\$PWD"'

        $versionPosition = $run.IndexOf('scripts/release/Set-RepositoryVersion.ps1', [System.StringComparison]::Ordinal)
        $syncPosition = $run.IndexOf('scripts/plugins/Sync-PluginManifest.ps1', [System.StringComparison]::Ordinal)
        $finalCheckPosition = $run.LastIndexOf('scripts/plugins/Sync-PluginManifest.ps1', [System.StringComparison]::Ordinal)
        $versionPosition | Should -BeGreaterThan -1
        $syncPosition | Should -BeGreaterThan $versionPosition
        $finalCheckPosition | Should -BeGreaterThan $syncPosition
        $run.Substring($finalCheckPosition) | Should -Match '-Check'
    }

    It 'P01-T01 stages only release-owned files and checked locator manifests in <Workflow>' -Tag 'PluginCatalog', 'P01-T01' -ForEach @(
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
    ) {
        $run = [string](Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) `
                -JobName 'prepare-promotion' -StepName 'Refresh the promotion head')['run']
        $run | Should -Match 'RELEASE_OWNED_FILES=\('
        $run | Should -Match 'git add -- "\$\{RELEASE_OWNED_FILES\[@\]\}"'
        $run | Should -Match '\.plugins\[\] \| \(\.source \+ "/plugin\.json"\)'
        $run | Should -Match 'git --literal-pathspecs add -u -- "\$manifest"'
        $run | Should -Not -Match 'git add --all'
        $stageLines = @($run -split "`n" | Where-Object {
                $_ -match '\bgit(?:\s+--literal-pathspecs)?\s+add\b'
            })
        $stageLines | Should -HaveCount 2
        $ownedFiles = [regex]::Match($run, '(?m)^\s*RELEASE_OWNED_FILES=\(.*\)\s*$')
        $ownedFiles.Success | Should -BeTrue
        foreach ($globCharacter in @('*', '?', '[', ']')) {
            $ownedFiles.Value.Contains($globCharacter) | Should -BeFalse
        }
    }

    It 'P01-T01 uses bounded promotion merges and push preconditions in <Workflow>' -Tag 'P01-T01' -ForEach @(
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $refresh = Get-NamedJobStep -Document $document -JobName 'prepare-promotion' `
            -StepName 'Refresh the promotion head'
        $refreshRun = [string]$refresh['run']
        @([regex]::Matches($refreshRun, 'scripts/release/Merge-ReleasePromotion\.ps1')) | Should -HaveCount 2
        @([regex]::Matches($refreshRun, '-MergeKind\s+Base\b')) | Should -HaveCount 1
        @([regex]::Matches($refreshRun, '-MergeKind\s+Source\b')) | Should -HaveCount 1
        @([regex]::Matches($refreshRun, '-ExpectedHeadSha\b')) | Should -HaveCount 2
        @([regex]::Matches($refreshRun, 'scripts/release/Assert-ReleasePromotionParity\.ps1')) |
            Should -HaveCount 1
        $refreshRun |
            Should -Match 'echo "initial-head-sha=\$INITIAL_PROMOTION_HEAD_SHA" >> "\$GITHUB_OUTPUT"'

        $push = Get-NamedJobStep -Document $document -JobName 'prepare-promotion' `
            -StepName 'Push the promotion head'
        [string]$push['env']['INITIAL_PROMOTION_HEAD_SHA'] |
            Should -BeExactly '${{ steps.promote.outputs.initial-head-sha }}'
        $pushRun = [string]$push['run']
        $pushRun | Should -Match 'CURRENT_REMOTE_SHA=\$\(git ls-remote origin'
        $comparePosition = $pushRun.IndexOf(
            '"$CURRENT_REMOTE_SHA" != "$INITIAL_PROMOTION_HEAD_SHA"',
            [System.StringComparison]::Ordinal
        )
        $pushPosition = $pushRun.IndexOf('push origin', [System.StringComparison]::Ordinal)
        $comparePosition | Should -BeGreaterThan -1
        $pushPosition | Should -BeGreaterThan $comparePosition
        $pushRun | Should -Not -Match '--force'
    }

    It 'Checks out only trusted release tooling from main in <Workflow>' -Tag 'PluginCatalog' -ForEach @(
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) `
            -JobName 'prepare-promotion' -StepName 'Checkout trusted release tooling'
        [string]$step['with']['ref'] | Should -BeExactly 'main'
        $sparse = [string[]]@(([string]$step['with']['sparse-checkout']).Split("`n") |
                ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $sparse | Should -Be @(
            'scripts/release/Assert-ReleasePromotionParity.ps1'
            'scripts/release/Merge-ReleasePromotion.ps1'
            'scripts/release/Resolve-ReleasePromotionVersion.ps1'
            'scripts/release/Set-RepositoryVersion.ps1'
            'scripts/plugins/PluginCatalog.psm1'
            'scripts/plugins/Sync-PluginManifest.ps1'
        )
    }

    It 'Restores release-owned files without clobbering the promoted catalog in <Workflow>' -Tag 'PluginCatalog' -ForEach @(
        @{ Workflow = 'release-prerelease-prepare.yml' }
        @{ Workflow = 'release-stable.yml' }
    ) {
        $run = [string](Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) `
                -JobName 'prepare-promotion' -StepName 'Refresh the promotion head')['run']
        $run | Should -Match 'restore_from_base required CHANGELOG\.md\r?\n'
        $run | Should -Not -Match 'restore_from_base required CHANGELOG\.md \.github/plugin/marketplace\.json'
        $run | Should -Match 'git checkout "\$SOURCE_SHA" --[\s\S]*plugin\.json \.github/plugin/marketplace\.json'
        $run | Should -Match "'plugin\.json'"
        $run | Should -Not -Match 'release-candidate\.json'
    }

    It 'Passes the optional major-line target to the resolver only through env in <Workflow>' -ForEach @(
        @{ Workflow = 'release-stable.yml'; Step = 'Resolve exact Stable version' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $document['on']['workflow_dispatch']['inputs']['target-major']['required'] | Should -BeFalse
        $step = Get-NamedJobStep -Document $document -JobName 'prepare-promotion' -StepName $Step
        [string]$step['env']['TARGET_MAJOR'] | Should -BeExactly '${{ inputs.target-major }}'
        $run = [string]$step['run']
        $run | Should -Not -Match '\$\{\{'
        $run | Should -Match '\^\[1-9\]\[0-9\]\*\$'
        $run | Should -Match '-TargetMajor "\$TARGET_MAJOR"'
    }

    It 'Keeps PreRelease resolution ahead of Stable and falls back to the seed catalog only at the anchor' {
        $prepare = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-prerelease-prepare.yml') `
            -JobName 'prepare-promotion' -StepName 'Resolve exact PreRelease version'
        [string]$prepare['env']['STABLE_BASELINE'] | Should -BeExactly '${{ steps.state.outputs.stable-baseline }}'
        [string]$prepare['run'] | Should -Match '-CurrentStableVersion "\$STABLE_BASELINE"'

        $gate = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'pr-validation.yml') `
            -JobName 'gate-completeness-check' -StepName 'Validate PreRelease promotion intent advances release/prerelease'
        $run = [string]$gate['run']
        $run | Should -Match '\\\(HTTP 404\\\)'
        $run | Should -Match '"\$BASELINE_SHA" != "\$BOOTSTRAP_SHA"'
        $run | Should -Match 'marketplace\.json\?ref=\$BASELINE_SHA'
        $run | Should -Match 'failed without an explicit not-found result'
    }

    It 'Offers a one-time bootstrap from main only while release/stable sits at its seed' {
        $document = Get-WorkflowDocument -Name 'release-stable.yml'
        $inputs = $document['on']['workflow_dispatch']['inputs']
        [string]$inputs['bootstrap']['type'] | Should -BeExactly 'boolean'
        $inputs['bootstrap']['default'] | Should -BeFalse
        $inputs['prerelease-tag']['required'] | Should -BeFalse
        [string]$document['env']['BOOTSTRAP_HEAD'] | Should -BeExactly 'release-promotion--main--to--release-stable--bootstrap'

        $state = Get-NamedJobStep -Document $document -JobName 'prepare-promotion' -StepName 'Resolve promotion state'
        [string]$state['env']['DISPATCH_BOOTSTRAP'] | Should -BeExactly '${{ inputs.bootstrap }}'
        $run = [string]$state['run']
        $run | Should -Not -Match '\$\{\{'
        $run | Should -Match '"\$BASE_TIP" != "\$BOOTSTRAP_SHA"'
        $run | Should -Match 'A Stable vMAJOR\.MINOR\.PATCH tag already exists'
        $run | Should -Match 'A bootstrap promotion takes no prerelease-tag'
    }

    It 'Validates the bootstrap head in <Workflow> against the seed anchor read from main' -ForEach @(
        @{ Workflow = 'pr-validation.yml'; JobName = 'gate-completeness-check'; StepName = 'Validate Stable bootstrap promotion from main' }
        @{ Workflow = 'release-stable-publish.yml'; JobName = 'validate-trigger'; StepName = 'Validate bootstrap promotion source and intent' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name $Workflow) -JobName $JobName -StepName $StepName
        $run = [string]$step['run']
        $run | Should -Match 'release-please-config\.json\?ref=\$SOURCE_SHA'
        $run | Should -Match 'A Stable vMAJOR\.MINOR\.PATCH tag already exists'
        $run | Should -Match 'no main commit beyond'
        $run | Should -Match 'has an odd minor'
    }

    It 'Accepts the bootstrap head as its own Stable trigger mode' {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        [string]$document['jobs']['validate-trigger']['if'] |
            Should -Match "head-ref == 'release-promotion--main--to--release-stable--bootstrap'"
        $identity = Get-NamedJobStep -Document $document -JobName 'validate-trigger' -StepName 'Validate merged head identity'
        [string]$identity['run'] | Should -Match "MODE='bootstrap'"
        $capture = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Capture release preparation branch'
        [string]$capture['run'] | Should -Match '"\$VALIDATED_MODE" = ''bootstrap'''
    }

    It 'Syncs the managed release preparation branch through the bounded scripts in <Workflow>' -Tag 'PluginCatalog' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $step = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' `
            -StepName 'Update committed version fields and retire the promotion intent'
        $run = [string]$step['run']
        $run | Should -Match 'scripts/plugins/Sync-PluginManifest\.ps1'
        $run | Should -Match 'scripts/release/Set-RepositoryVersion\.ps1'
        $run.IndexOf('scripts/plugins/Sync-PluginManifest.ps1') |
            Should -BeGreaterThan $run.IndexOf('scripts/release/Set-RepositoryVersion.ps1')
        $run | Should -Match "del\(\.packages\[\`"\.\`"\]\[\`"release-as\`"\]\)"
        $run | Should -Not -Match 'release-candidate\.json'

        $checkout = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' -StepName 'Checkout trusted release updater'
        $sparse = [string[]]@(([string]$checkout['with']['sparse-checkout']).Split("`n") |
                ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $sparse | Should -Be @(
            'scripts/release/Set-RepositoryVersion.ps1'
            'scripts/plugins/PluginCatalog.psm1'
            'scripts/plugins/Sync-PluginManifest.ps1'
        )
    }

    It 'Retains the PreRelease promotion, branch, and release-as gates in pr-validation.yml' {
        $steps = Get-JobStepText -Document (Get-WorkflowDocument -Name 'pr-validation.yml') -JobName 'gate-completeness-check'
        @($steps | Where-Object { $_ -match 'is not the canonical promotion head' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'PreRelease candidate \$CANDIDATE has an even minor' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'Stable candidate \$CANDIDATE has an odd minor' }) | Should -HaveCount 1
        @($steps | Where-Object { $_ -match 'the PreRelease release identity is occupied' }) | Should -HaveCount 1
    }

    It 'Publishes the release only after provenance verification in the tag producer' {
        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string[]]@($document['jobs']['publish-release']['needs']) | Should -Contain 'verify-provenance'
        $steps = Get-JobStepText -Document $document -JobName 'publish-release'
        @($steps | Where-Object { $_ -match 'gh release edit .*--draft=false' }) | Should -HaveCount 1
    }
}

Describe 'Sole post-tag release producer' -Tag 'Unit' {
    BeforeAll {
        $script:ReleaseProducer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $script:ReleaseProducerText = Get-WorkflowText -Name 'release-vsix-publish.yml'
    }

    It 'Triggers only for Stable and PreRelease tag pushes with tag-scoped concurrency' {
        [string[]]@($script:ReleaseProducer['on'].Keys) | Should -Be @('push')
        [string[]]@($script:ReleaseProducer['on']['push']['tags']) | Should -Be @('v*', 'prerelease-v*')
        [string]$script:ReleaseProducer['concurrency']['group'] | Should -BeExactly 'release-vsix-${{ github.ref }}'
        $script:ReleaseProducer['concurrency']['cancel-in-progress'] | Should -BeFalse
    }

    It 'Enforces exact tag grammar, parity, protected tag source, and branch containment' {
        $identity = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Validate tag event identity')['run']
        $identity | Should -Match "EVENT_NAME.*push"
        $identity | Should -Match "EVENT_REF_TYPE.*tag"
        $identity | Should -Match 'EVENT_REF_PROTECTED'
        $identity | Should -Match '\^v\(\[0-9\]\+\\\.\[0-9\]\+\\\.\[0-9\]\+\)\$'
        $identity | Should -Match '\^prerelease-v'
        $identity | Should -Match 'Stable version .* odd minor'
        $identity | Should -Match 'PreRelease version .* even minor'

        $source = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Validate tag source and committed release state')['run']
        $source | Should -Match 'refs/tags/\$RELEASE_TAG\^\{commit\}'
        $source | Should -Match 'TAG_SHA.*EVENT_SHA'
        $source | Should -Match 'merge-base --is-ancestor "\$EVENT_SHA" HEAD'
        $source | Should -Match 'stale release-as'
        $source | Should -Match 'CHANGELOG\.md has no release entry'
    }

    It 'Uses exactly twelve discovery attempts and ten-second waits only for absence' {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $discovery | Should -Match 'seq 1 12'
        $discovery | Should -Match 'gh api --paginate --slurp'
        $discovery | Should -Match 'length > 0 and all\(\.\[\]; type == "array"\)'
        $discovery | Should -Match '\[\.\[\]\[\] \| select'
        $discovery | Should -Match 'attempt.*-lt 12'
        $discovery | Should -Match 'sleep 10'
        $discovery.IndexOf('MATCH_COUNT" -eq 1', [System.StringComparison]::Ordinal) |
            Should -BeLessThan $discovery.IndexOf('sleep 10', [System.StringComparison]::Ordinal)
        $discovery | Should -Match 'API failed'
        $discovery | Should -Match 'malformed response'
        $discovery | Should -Match 'matches \$MATCH_COUNT GitHub releases'
        $discovery | Should -Match 'release target .* does not match'
        $discovery | Should -Match 'prerelease state .* does not match'
        $discovery | Should -Match 'absent after exactly 12'
    }

    It 'Discovers the exact draft after bounded absence retries' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '[{"id":123,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}]'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('[[]]', '[[]]', "[$release]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.AttemptCount | Should -Be 3
        $result.GithubOutput | Should -Match 'release-id=123'
        $result.GithubOutput | Should -Match 'release-state=draft'
    }

    It 'Classifies an exact published PreRelease without rebuilding artifacts' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '[{"id":124,"tag_name":"prerelease-v3.5.0","target_commitish":"' + $sourceSha + '","draft":false,"prerelease":true}]'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[$release]") -Environment @{
            EXPECTED_CHANNEL = 'PreRelease'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'prerelease-v3.5.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.AttemptCount | Should -Be 1
        $result.GithubOutput | Should -Match 'release-id=124'
        $result.GithubOutput | Should -Match 'release-state=published'
    }

    It 'Fails release discovery immediately on an API error' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('[[]]') -ApiFailureAttempt 1 -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 1
        $result.Output | Should -Match 'Release discovery API failed on attempt 1'
    }

    It 'Fails release discovery on a malformed API response' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('{"not":"an-array"}') -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 1
        $result.Output | Should -Match 'malformed response on attempt 1'
    }

    It 'Fails release discovery when slurped pagination returns no pages' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('[]') -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 1
        $result.Output | Should -Match 'malformed response on attempt 1'
    }

    It 'Fails release discovery when a later slurped page is malformed' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('[[ ],{"not":"a-page"}]') -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 1
        $result.Output | Should -Match 'malformed response on attempt 1'
    }

    It 'Finds an exact release on page two' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $nonmatch = '{"id":122,"tag_name":"v3.2.0","target_commitish":"' + $sourceSha + '","draft":false,"prerelease":false}'
        $match = '{"id":123,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$nonmatch],[$match]]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.AttemptCount | Should -Be 1
        $result.GithubOutput | Should -Match 'release-id=123'
    }

    It 'Fails release discovery when a tag matches multiple releases' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":123,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$release],[$release]]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 1
        $result.Output | Should -Match 'matches 2 GitHub releases'
    }

    It 'Fails release discovery when the release target differs from the tag source' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $release = '[{"id":123,"tag_name":"v3.4.0","target_commitish":"2222222222222222222222222222222222222222","draft":true,"prerelease":false}]'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[$release]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'release target .* does not match tag event commit'
    }

    It 'Fails release discovery when channel and prerelease state disagree' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '[{"id":123,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":true}]'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[$release]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'prerelease state true does not match Stable'
    }

    It 'Repairs and verifies a still-draft PreRelease prerelease flag' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":125,"tag_name":"prerelease-v3.5.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $recheck = '{"id":125,"tag_name":"prerelease-v3.5.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":true}'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$release]]") -RecheckJson $recheck -Environment @{
            EXPECTED_CHANNEL = 'PreRelease'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'prerelease-v3.5.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.AttemptCount | Should -Be 1
        @([regex]::Matches($result.Output, 'PATCH /repos/microsoft/hve-core/releases/125 prerelease=true')).Count |
            Should -Be 1
        $result.GithubOutput | Should -Match 'release-id=125'
        $result.GithubOutput | Should -Match 'release-state=draft'
    }

    It 'Rejects failed still-draft PreRelease recheck <Name>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'published state'; Draft = $false; PreRelease = $true; Target = '1111111111111111111111111111111111111111' }
        @{ Name = 'prerelease state'; Draft = $true; PreRelease = $false; Target = '1111111111111111111111111111111111111111' }
        @{ Name = 'target state'; Draft = $true; PreRelease = $true; Target = '2222222222222222222222222222222222222222' }
    ) {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":125,"tag_name":"prerelease-v3.5.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $recheck = @{
            id               = 125
            tag_name         = 'prerelease-v3.5.0'
            target_commitish = $Target
            draft            = $Draft
            prerelease       = $PreRelease
        } | ConvertTo-Json -Compress
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$release]]") -RecheckJson $recheck -Environment @{
            EXPECTED_CHANNEL = 'PreRelease'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'prerelease-v3.5.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'PATCH /repos/microsoft/hve-core/releases/125 prerelease=true'
        $result.Output | Should -Match 'failed prerelease flag verification'
    }

    It 'Does not patch a published PreRelease with the wrong prerelease flag' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":126,"tag_name":"prerelease-v3.5.0","target_commitish":"' + $sourceSha + '","draft":false,"prerelease":false}'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$release]]") -Environment @{
            EXPECTED_CHANNEL = 'PreRelease'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'prerelease-v3.5.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Not -Match 'PATCH '
        $result.Output | Should -Match 'Published .* prerelease state false does not match PreRelease'
    }

    It 'Does not patch a Stable draft marked as a PreRelease' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":127,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":true}'
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @("[[$release]]") -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = $sourceSha
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Not -Match 'PATCH '
        $result.Output | Should -Match 'prerelease state true does not match Stable'
    }

    It 'Fails release discovery after exactly twelve absent observations' -Skip:$script:SkipShellFixtureTests {
        $discovery = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
                -StepName 'Discover exact release')['run']
        $result = Invoke-ReleaseDiscoveryShellStep -Body $discovery -Response @('[[]]') -Environment @{
            EXPECTED_CHANNEL = 'Stable'
            EXPECTED_SHA     = '1111111111111111111111111111111111111111'
            EXPECTED_TAG     = 'v3.4.0'
            GH_TOKEN         = 'fixture-token'
            REPOSITORY       = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.AttemptCount | Should -Be 12
        $result.Output | Should -Match 'absent after exactly 12 release discovery attempts'
    }

    It 'Calls the consolidated authorized signer with all validated inputs' {
        $builder = $script:ReleaseProducer['jobs']['extension-provenance']
        [string[]]@($builder['needs']) | Should -Be @('validate-release')
        [string]$builder['uses'] | Should -BeExactly 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml@a2f0596280bff57996c534091194cbc92e73a472'
        [string]$builder['with']['source-ref'] | Should -BeExactly '${{ github.sha }}'
        [string]$builder['with']['version'] | Should -BeExactly '${{ needs.validate-release.outputs.version }}'
        [string]$builder['with']['channel'] | Should -BeExactly '${{ needs.validate-release.outputs.channel }}'
        [string]$builder['with']['release-tag'] | Should -BeExactly '${{ needs.validate-release.outputs.tag-name }}'
    }

    It 'Keeps published releases verification-only without producing artifacts' {
        foreach ($job in @('extension-provenance', 'vex-attest', 'sbom-diff', 'append-verification-notes', 'publish-release')) {
            [string]$script:ReleaseProducer['jobs'][$job]['if'] | Should -Match "release-state == 'draft'"
        }
        $publishedVerification = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
            -StepName 'Verify published release assets'
        [string]$publishedVerification['if'] | Should -Match "release-state == 'published'"
        [string]$publishedVerification['run'] | Should -Match 'Assert-ReleaseAssetSet\.ps1'
        [string]$publishedVerification['run'] | Should -Match 'VSIX_NAME="hve-core-\$RELEASE_VERSION\.vsix"'
        [string]$publishedVerification['run'] | Should -Match 'gh release download.*\-p "\$asset"'
        [string]$publishedVerification['run'] | Should -Match 'Invoke-ProvenanceVerification\.ps1'
        [string]$publishedVerification['run'] | Should -Match 'ExpectedSourceSha.*EXPECTED_SHA'
        [string]$publishedVerification['run'] | Should -Match 'ExpectedSignerSha.*a2f0596280bff57996c534091194cbc92e73a472'
        [string]$publishedVerification['env']['EXPECTED_SHA'] | Should -BeExactly '${{ steps.identity.outputs.source-sha }}'
        [string]$script:ReleaseProducer['jobs']['validate-release']['permissions']['attestations'] | Should -BeExactly 'read'
    }

    It 'Executes published verification with the validated source SHA' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
            -StepName 'Verify published release assets'
        $sourceSha = '1111111111111111111111111111111111111111'
        $version = '3.4.0'
        $vsix = "hve-core-$version.vsix"
        $result = Invoke-ReleaseAssetShellStep -Body ([string]$step['run']) -AssetName @(
            $vsix
            "$vsix.spdx.json"
            "$vsix.sigstore.json"
            "$vsix.intoto.jsonl"
            'dependencies.spdx.json'
            'hve-core.openvex.json'
        ) -Environment @{
            CHANNEL         = 'Stable'
            EXPECTED_SHA    = $sourceSha
            EXPECTED_SIGNER_SHA = 'a2f0596280bff57996c534091194cbc92e73a472'
            GH_TOKEN        = 'fixture-token'
            RELEASE_ID      = '123'
            RELEASE_TAG     = "v$version"
            RELEASE_VERSION = $version
            REPOSITORY      = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Match "ExpectedSourceSha $sourceSha"
        $result.Output | Should -Match 'ExpectedSignerSha a2f0596280bff57996c534091194cbc92e73a472'
    }

    It 'Fails published verification when the source SHA binding is absent' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
            -StepName 'Verify published release assets'
        $version = '3.4.0'
        $vsix = "hve-core-$version.vsix"
        $result = Invoke-ReleaseAssetShellStep -Body ([string]$step['run']) -AssetName @(
            $vsix
            "$vsix.spdx.json"
            "$vsix.sigstore.json"
            "$vsix.intoto.jsonl"
            'dependencies.spdx.json'
            'hve-core.openvex.json'
        ) -Environment @{
            CHANNEL         = 'Stable'
            GH_TOKEN        = 'fixture-token'
            RELEASE_ID      = '123'
            RELEASE_TAG     = "v$version"
            RELEASE_VERSION = $version
            REPOSITORY      = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Reconciles draft assets before minting the publication token' {
        $publish = $script:ReleaseProducer['jobs']['publish-release']
        [string]$publish['permissions']['contents'] | Should -BeExactly 'write'
        [string]$script:ReleaseProducer['jobs']['verify-provenance']['permissions']['contents'] |
            Should -BeExactly 'write'
        [string]$script:ReleaseProducer['jobs']['extension-provenance']['permissions']['contents'] |
            Should -BeExactly 'read'
        $stepNames = [string[]]@($publish['steps'] | ForEach-Object { [string]$_['name'] })
        $stepNames.IndexOf('Download verified extension artifact') |
            Should -BeLessThan $stepNames.IndexOf('Verify local artifacts and current draft occupancy')
        $stepNames.IndexOf('Verify local artifacts and current draft occupancy') |
            Should -BeLessThan $stepNames.IndexOf('Generate GitHub App Token')
        $stepNames.IndexOf('Generate GitHub App Token') |
            Should -BeLessThan $stepNames.IndexOf('Publish GitHub Release')
        $token = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'publish-release' `
            -StepName 'Generate GitHub App Token'
        [string]$token['with']['permission-contents'] | Should -BeExactly 'write'
    }

    It 'Uploads only the fixed verified extension artifact and reconciles before publication' {
        $verifyDownload = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'verify-provenance' `
            -StepName 'Download attested extension artifact'
        $publishDownload = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'publish-release' `
            -StepName 'Download verified extension artifact'
        [string]$verifyDownload['with']['name'] | Should -BeExactly 'extension-attested'
        [string]$publishDownload['with']['name'] | Should -BeExactly 'extension-attested'
        [string]$verifyDownload['with']['digest-mismatch'] | Should -BeExactly 'error'
        [string]$publishDownload['with']['digest-mismatch'] | Should -BeExactly 'error'

        $occupancy = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'publish-release' `
                -StepName 'Verify local artifacts and current draft occupancy')['run']
        $occupancy | Should -Match 'exact fixed release file set'
        $occupancy | Should -Match 'MISSING_UPLOAD'
        $occupancy | Should -Match 'PRESENT_UPLOAD'
        $occupancy | Should -Match 'Existing draft asset .* differs'
        $occupancy | Should -Match 'cmp --'

        $publish = [string](Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'publish-release' `
                -StepName 'Publish GitHub Release')['run']
        $publish | Should -Match 'gh release upload'
        $publish | Should -Not -Match '--clobber'
        $publish | Should -Match 'Release identity or draft state changed before publication mutation'
        $publish | Should -Match 'exact final release asset set'
        $publish.IndexOf('exact final release asset set', [System.StringComparison]::Ordinal) |
            Should -BeLessThan $publish.IndexOf('--draft=false', [System.StringComparison]::Ordinal)
    }

    It 'Removes the retired package workflow and every active caller' {
        Test-Path -LiteralPath (Join-Path $script:WorkflowDirectory 'extension-package.yml') | Should -BeFalse
        foreach ($workflow in Get-ChildItem -LiteralPath $script:WorkflowDirectory -Filter '*.yml') {
            (Get-Content -LiteralPath $workflow.FullName -Raw -Encoding utf8) |
                Should -Not -Match 'uses:\s+(\./|\$/)\.github/workflows/extension-package\.yml'
        }
    }
}

Describe 'Managed release identity postconditions' -Tag 'Unit' {
    It 'Enforces the exact component-suffixed managed branch in <Workflow>' -ForEach @(
        @{
            Workflow       = 'release-prerelease.yml'
            ManagedBranch  = 'release-please--branches--release/prerelease--components--prerelease'
            UnsuffixedHead = 'release-please--branches--release/prerelease'
        }
        @{
            Workflow       = 'release-stable-publish.yml'
            ManagedBranch  = 'release-please--branches--release/stable--components--hve-core'
            UnsuffixedHead = 'release-please--branches--release/stable'
        }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $validateCondition = [string]$document['jobs']['validate-trigger']['if']
        $validateCondition | Should -Match ([regex]::Escape("head-ref == '$ManagedBranch'"))
        $validateCondition | Should -Not -Match ([regex]::Escape("head-ref == '$UnsuffixedHead'"))

        if ($Workflow -eq 'release-prerelease.yml') {
            $releaseCondition = [string]$document['jobs']['release-please']['if']
            $releaseCondition | Should -Match ([regex]::Escape("head-ref == '$ManagedBranch'"))
            $releaseCondition | Should -Not -Match ([regex]::Escape("head-ref == '$UnsuffixedHead'"))
        }

        $identity = Get-NamedJobStep -Document $document -JobName 'validate-trigger' `
            -StepName 'Validate merged head identity'
        [string]$identity['env']['MANAGED_HEAD'] | Should -BeExactly $ManagedBranch

        $capture = Get-NamedJobStep -Document $document -JobName 'release-please' `
            -StepName 'Capture release preparation branch'
        [string]$capture['env']['MANAGED_HEAD'] | Should -BeExactly $ManagedBranch
        [string]$capture['run'] | Should -Match '\[ "\$branch" != "\$MANAGED_HEAD" \]'
        [string]$capture['run'] | Should -Match 'is not a managed release preparation branch'

        $sync = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' `
            -StepName 'Resolve and fetch the release preparation commit'
        [string]$sync['env']['MANAGED_HEAD'] | Should -BeExactly $ManagedBranch
        [string]$sync['run'] | Should -Match '\[ "\$RELEASE_BRANCH" != "\$MANAGED_HEAD" \]'
        [string]$sync['run'] | Should -Match 'is not a managed release preparation branch'
    }

    It 'Rejects unsuffixed and arbitrary managed branches in <Workflow>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{
            Workflow       = 'release-prerelease.yml'
            ManagedBranch  = 'release-please--branches--release/prerelease--components--prerelease'
            UnsuffixedHead = 'release-please--branches--release/prerelease'
        }
        @{
            Workflow       = 'release-stable-publish.yml'
            ManagedBranch  = 'release-please--branches--release/stable--components--hve-core'
            UnsuffixedHead = 'release-please--branches--release/stable'
        }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $capture = [string](Get-NamedJobStep -Document $document -JobName 'release-please' `
                -StepName 'Capture release preparation branch')['run']
        $validCapture = Invoke-BashFixtureStep -Body $capture -Environment @{
            GITHUB_OUTPUT = './github-output.txt'
            MANAGED_HEAD  = $ManagedBranch
            PRS_CREATED   = 'true'
            RELEASE_PR    = "{" + '"headBranchName"' + ':"' + $ManagedBranch + '"}'
            VALIDATED_MODE = 'managed'
        }
        $validCapture.ExitCode | Should -Be 0
        $validCapture.GithubOutput | Should -Match "branch=$([regex]::Escape($ManagedBranch))"

        $sync = [string](Get-NamedJobStep -Document $document -JobName 'sync-release-pr' `
                -StepName 'Resolve and fetch the release preparation commit')['run']
        foreach ($rejectedBranch in @($UnsuffixedHead, 'release-please--arbitrary-component')) {
            $captureResult = Invoke-BashFixtureStep -Body $capture -Environment @{
                GITHUB_OUTPUT = './github-output.txt'
                MANAGED_HEAD  = $ManagedBranch
                PRS_CREATED   = 'true'
                RELEASE_PR    = "{" + '"headBranchName"' + ':"' + $rejectedBranch + '"}'
                VALIDATED_MODE = 'managed'
            }
            $captureResult.ExitCode | Should -Not -Be 0
            $captureResult.Output | Should -Match 'is not a managed release preparation branch'

            $syncResult = Invoke-BashFixtureStep -Body $sync -Environment @{
                GH_TOKEN       = 'fixture-token'
                MANAGED_HEAD   = $ManagedBranch
                RELEASE_BRANCH = $rejectedBranch
                REPOSITORY     = 'microsoft/hve-core'
                SERVER_URL     = 'https://github.com'
            }
            $syncResult.ExitCode | Should -Not -Be 0
            $syncResult.Output | Should -Match 'is not a managed release preparation branch'
        }
    }

    It 'Exports a validated managed identity in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; TagPrefix = 'prerelease-v' }
        @{ Workflow = 'release-stable-publish.yml'; TagPrefix = 'v' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        [string]$document['jobs']['validate-trigger']['outputs']['release-tag'] |
            Should -BeExactly '${{ steps.managed.outputs.release-tag }}'
        [string]$document['jobs']['validate-trigger']['outputs']['release-version'] |
            Should -BeExactly '${{ steps.managed.outputs.release-version }}'
        $managed = Get-NamedJobStep -Document $document -JobName 'validate-trigger' `
            -StepName 'Validate managed release intent was consumed'
        [string]$managed['id'] | Should -BeExactly 'managed'
        [string]$managed['run'] | Should -Match "release-tag=$([regex]::Escape($TagPrefix))"
        [string]$managed['run'] | Should -Match 'release-version=\$VERSION'
    }

    It 'Discovers managed drafts through paginated release lists in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        (Get-WorkflowText -Name $Workflow) | Should -Not -Match '/releases/tags/'
        $run = [string](Get-NamedJobStep -Document $document `
                -JobName 'release-please' -StepName 'Verify managed release identity')['run']
        $run | Should -Match 'gh api --paginate --slurp "/repos/\$REPOSITORY/releases\?per_page=100"'
        $run | Should -Match 'length > 0 and all\(\.\[\]; type == "array"\)'
        $run | Should -Match '\[\.\[\]\[\] \| select\(\.tag_name == \$tag\)\]'
        $run | Should -Not -Match '/releases/tags/'
    }

    It 'Accepts exact current-run creation in <Workflow>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; Draft = $true; PreRelease = $false }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; Draft = $true; PreRelease = $false }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = @{
            id               = 101
            tag_name         = $Tag
            target_commitish = $sourceSha
            draft            = $Draft
            prerelease       = $PreRelease
        } | ConvertTo-Json -Compress
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release]]" -Environment @{
                CREATED_SHA          = $sourceSha
                CREATED_TAG          = $Tag
                EXPECTED_CHANNEL     = $Channel
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = $Tag
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '["."]'
                ROOT_RELEASE_CREATED = 'true'
                ANY_RELEASE_CREATED  = 'true'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Be 0
    }

    It 'Accepts an exact completed rerun in <Workflow>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; PreRelease = $true }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; PreRelease = $false }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = @{
            id               = 102
            tag_name         = $Tag
            target_commitish = $sourceSha
            draft            = $false
            prerelease       = $PreRelease
        } | ConvertTo-Json -Compress
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release]]" -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = $Channel
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = $Tag
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Be 0
    }

    It 'Finds an exact managed draft on page two' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $other = '{"id":100,"tag_name":"v3.2.0","target_commitish":"' + $sourceSha + '","draft":false,"prerelease":false}'
        $match = '{"id":103,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$other],[$match]]" -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects a zero-match managed release discovery' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson '[[]]' -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'returned match count 0'
    }

    It 'Rejects a duplicate managed release discovery' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":104,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release,$release]]" -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'returned match count 2'
    }

    It 'Rejects a managed release whose target differs in <Workflow>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0' }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = @{
            id               = 105
            tag_name         = $Tag
            target_commitish = '2222222222222222222222222222222222222222'
            draft            = $true
            prerelease       = $false
        } | ConvertTo-Json -Compress
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release]]" -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = $Channel
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = $Tag
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'does not target managed merge'
    }

    It 'Rejects a published release with the wrong channel state in <Workflow>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; PreRelease = $false }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; PreRelease = $true }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = @{
            id               = 106
            tag_name         = $Tag
            target_commitish = $sourceSha
            draft            = $false
            prerelease       = $PreRelease
        } | ConvertTo-Json -Compress
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release]]" -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = $Channel
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = $Tag
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Rejects a managed release with a <Name> id' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'missing'; IdJson = '' }
        @{ Name = 'non-numeric'; IdJson = '"107"' }
    ) {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $idProperty = if ($IdJson) { '"id":' + $IdJson + ',' } else { '' }
        $release = '[[' + '{' + $idProperty + '"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}' + ']]'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson $release -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'release has an invalid id'
    }

    It 'Rejects a malformed slurped release page' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson '[[ ],{"not":"a-page"}]' -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'malformed response'
    }

    It 'Rejects a managed release list API error' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson '[[]]' -FailureEndpoint '/releases?per_page=100' -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'release lookup API failed'
    }

    It 'Rejects tag API failures without using the tag release endpoint' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson '[[]]' -FailureEndpoint '/git/ref/tags/' -Environment @{
                CREATED_SHA          = ''
                CREATED_TAG          = ''
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[]'
                ROOT_RELEASE_CREATED = ''
                ANY_RELEASE_CREATED  = 'false'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
    }

    It 'Rejects inconsistent current-run output cardinality' -Skip:$script:SkipShellFixtureTests {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        $step = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        $sourceSha = '1111111111111111111111111111111111111111'
        $release = '{"id":108,"tag_name":"v3.4.0","target_commitish":"' + $sourceSha + '","draft":true,"prerelease":false}'
        $result = Invoke-ManagedReleaseIdentityShellStep -Body ([string]$step['run']) -TagObject "commit $sourceSha" `
            -ReleaseJson "[[$release]]" -Environment @{
                CREATED_SHA          = $sourceSha
                CREATED_TAG          = 'v3.4.0'
                EXPECTED_CHANNEL     = 'Stable'
                EXPECTED_SHA         = $sourceSha
                EXPECTED_TAG         = 'v3.4.0'
                GH_TOKEN             = 'fixture-token'
                PATHS_RELEASED       = '[".","other"]'
                ROOT_RELEASE_CREATED = 'true'
                ANY_RELEASE_CREATED  = 'true'
                REPOSITORY           = 'microsoft/hve-core'
            }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'unexpected managed release identity'
    }
}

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

Describe 'Release workflow consumers and metadata' -Tag 'Unit' {
    It 'Runs Scorecard on the default branch after the post-tag producer publishes' {
        $scorecard = Get-WorkflowDocument -Name 'scorecard.yml'
        $scorecard['on'].Contains('workflow_run') | Should -BeFalse
        $scorecard['on'].Contains('workflow_dispatch') | Should -BeTrue

        $producer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $refresh = $producer['jobs']['refresh-scorecard']
        @($refresh['needs']) | Should -Be @('publish-release')
        [string]$refresh['if'] | Should -Match "needs\.publish-release\.result == 'success'"
        $refresh['permissions'].Keys | Should -Be @('actions')
        [string]$refresh['permissions']['actions'] | Should -BeExactly 'write'
        $step = @($refresh['steps'])[0]
        [string]$step['env']['GH_TOKEN'] | Should -BeExactly '${{ github.token }}'
        [string]$step['env']['DEFAULT_BRANCH'] | Should -BeExactly '${{ github.event.repository.default_branch }}'
        [string]$step['run'] | Should -Match 'gh workflow run scorecard\.yml --ref "\$DEFAULT_BRANCH"'
    }

    It 'Re-checks VEX status when a Stable release is published' {
        $vex = Get-WorkflowDocument -Name 'vex-detect.yml'
        $vex['on'].Contains('workflow_run') | Should -BeFalse
        @($vex['on']['release']['types']) | Should -Be @('published')
        [string]$vex['jobs']['vex-detect']['if'] | Should -Match "!github\.event\.release\.prerelease && startsWith\(github\.event\.release\.tag_name, 'v'\)"
    }

    It 'Hands successful default-branch VEX scans to VEX Draft by dispatch' {
        $vex = Get-WorkflowDocument -Name 'vex-detect.yml'
        $dispatch = $vex['jobs']['dispatch-draft']
        @($dispatch['needs']) | Should -Be @('vex-detect')
        [string]$dispatch['if'] | Should -Match "needs\.vex-detect\.result == 'success'"
        [string[]]@($dispatch['permissions'].Keys) | Should -Be @('actions')
        [string]$dispatch['permissions']['actions'] | Should -BeExactly 'write'
        $script = [string]@($dispatch['steps'])[0]['with']['script']
        $script | Should -Match 'context\.ref !== `refs/heads/\$\{repository\.default_branch\}`'
        $script | Should -Match 'workflow_id: "vex-draft\.lock\.yml"'
        $script | Should -Match 'ref: repository\.default_branch'

        $draft = Get-WorkflowDocument -Name 'vex-draft.lock.yml'
        $draft['on'].Contains('workflow_run') | Should -BeFalse
        $draft['on'].Contains('workflow_dispatch') | Should -BeTrue
        $source = Get-Content -LiteralPath (Join-Path $script:WorkflowDirectory 'vex-draft.md') -Raw
        $source | Should -Match '(?m)^  bots: \["github-actions\[bot\]"\]\r?$'
        $source | Should -Match '(?m)^  skip-bots: \["dependabot\[bot\]"\]\r?$'
    }

    It 'Hands authored demo content to the render through a scheduled pickup' {
        $render = Get-WorkflowDocument -Name 'demo-material-render.yml'
        $render['on'].Contains('workflow_run') | Should -BeFalse
        @($render['on']['schedule'] | ForEach-Object { $_['cron'] }) | Should -Be @('47 3 * * *', '47 5 * * 1')
        $render['on']['workflow_dispatch']['inputs'].Contains('author-run-id') | Should -BeTrue
        $resolve = Get-NamedJobStep -Document $render -JobName 'resolve' -StepName 'Resolve author run and render mode'
        $resolveScript = [string]$resolve['with']['script']
        $resolveScript | Should -Match 'authorRun = await findPendingAuthorRun\(\)'
        $resolveScript | Should -Match 'workflow_id: "demo-material-author\.lock\.yml"'
        $resolveScript | Should -Match 'authorRun\.path !== "\.github/workflows/demo-material-author\.lock\.yml"'
        $resolveScript | Should -Match 'authorRun\.head_branch !== defaultBranch'
        $resolveScript | Should -Match 'demo-material-content-v2-\$\{authorRun\.id\}'

        $author = Get-WorkflowDocument -Name 'demo-material-author.lock.yml'
        $author['jobs'].Contains('dispatch-render') | Should -BeFalse
    }

    It 'Passes Pester coverage control through the environment' {
        $pester = Get-WorkflowDocument -Name 'pester-tests.yml'
        $step = Get-NamedJobStep -Document $pester -JobName 'pester-integration' -StepName 'Run Integration Tests'
        [string]$step['env']['CODE_COVERAGE'] | Should -BeExactly '${{ inputs.code-coverage }}'
        [string]$step['run'] | Should -Match '\$env:CODE_COVERAGE'
        [string]$step['run'] | Should -Not -Match '\$\{\{\s*inputs\.code-coverage\s*\}\}'
    }

    It 'Renders silent demo videos without Azure sign-in' {
        $render = Get-WorkflowDocument -Name 'demo-material-render.yml'
        foreach ($name in @('resolve', 'render', 'bundle', 'dispatch-deploy')) {
            $job = $render['jobs'][$name]
            $job.Contains('environment') | Should -BeFalse
            $job['permissions'].Contains('id-token') | Should -BeFalse
        }

        $steps = Get-JobStepText -Document $render -JobName 'render'
        @($steps | Where-Object { $_ -match 'azure/login@|az logout|SPEECH_' }) | Should -HaveCount 0
        @($steps | Where-Object { $_ -match '--narration none' }) | Should -HaveCount 1
    }

    It 'Uses one full SHA and version comment for all create-github-app-token consumers' {
        $pinMatches = @(Get-ChildItem -LiteralPath $script:WorkflowDirectory -Filter '*.yml' |
            Select-String -Pattern '^\s*uses:\s*actions/create-github-app-token@')
        $pinMatches | Should -HaveCount 13
        $pins = foreach ($pinMatch in $pinMatches) {
            $parsedPin = [regex]::Match($pinMatch.Line, '^\s*uses:\s*actions/create-github-app-token@(?<sha>[a-fA-F0-9]{40})\s+# (?<version>v\d+\.\d+\.\d+)\s*$')
            $parsedPin.Success | Should -BeTrue
            [pscustomobject]@{
                Sha = $parsedPin.Groups['sha'].Value.ToLowerInvariant()
                Version = $parsedPin.Groups['version'].Value
            }
        }
        @($pins.Sha | Sort-Object -Unique) | Should -HaveCount 1
        @($pins.Version | Sort-Object -Unique) | Should -HaveCount 1
    }

    It 'Removes superseded current-state release workflow names from operational documents' {
        $paths = @(
            (Join-Path $script:RepositoryRoot 'docs/contributing/release-process.md')
            (Join-Path $script:RepositoryRoot 'docs/architecture/workflows.md')
        )
        foreach ($path in $paths) {
            $text = Get-Content -LiteralPath $path -Raw -Encoding utf8
            $text | Should -Not -Match 'Pre-Release Pipeline'
            $text | Should -Not -Match 'Stable Release Publish'
        }
    }

    It 'Documents the Stable dependency diff as conditional and best effort' {
        foreach ($path in @(
                (Join-Path $script:WorkflowDirectory 'README.md')
                (Join-Path $script:RepositoryRoot 'docs/contributing/release-process.md')
                (Join-Path $script:RepositoryRoot 'docs/architecture/workflows.md')
            )) {
            $text = Get-Content -LiteralPath $path -Raw -Encoding utf8
            $text | Should -Match '(?s)best-effort.*dependency diff|dependency diff.*best-effort'
            $text | Should -Match 'previous|prior'
        }
    }
}

Describe 'Managed tag workflows permission and Stable recovery dispatch' -Tag 'Unit' {
    BeforeAll {
        $script:RecoveryCompareSetup = {
            param($FixturePath)
            $binDirectory = Join-Path $FixturePath 'bin'
            New-Item -ItemType Directory -Path $binDirectory -Force | Out-Null
            $ghCommand = @'
#!/usr/bin/env bash
set -euo pipefail
test "$1" = 'api'
shift
endpoint="$1"
case "$endpoint" in
    */git/ref/heads/release/stable)
        printf '%s\n' "$MOCK_STABLE_SHA"
        ;;
    */compare/*)
        printf '%s\n' "$MOCK_COMPARE_STATUS"
        ;;
    *)
        exit 1
        ;;
esac
'@
            [IO.File]::WriteAllText((Join-Path $binDirectory 'gh'), ($ghCommand -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
        }
    }

    It 'Grants permission-workflows write only on managed tag creation in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml' }
        @{ Workflow = 'release-stable-publish.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $prToken = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Generate GitHub App Token (PR preparation)'
        [string]$prToken['id'] | Should -BeExactly 'app-token-pr'
        [string]$prToken['if'] | Should -Match "needs\.validate-trigger\.outputs\.mode != 'managed'"
        $prPermissionKeys = @($prToken['with'].Keys | Where-Object { $_ -like 'permission-*' } | Sort-Object)
        $prPermissionKeys | Should -Be @('permission-contents', 'permission-pull-requests')
        [string]$prToken['with']['permission-contents'] | Should -BeExactly 'write'
        [string]$prToken['with']['permission-pull-requests'] | Should -BeExactly 'write'

        $managedToken = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Generate GitHub App Token (managed tag creation)'
        [string]$managedToken['id'] | Should -BeExactly 'app-token-managed'
        [string]$managedToken['if'] | Should -Match "needs\.validate-trigger\.outputs\.mode == 'managed'"
        $managedPermissionKeys = @($managedToken['with'].Keys | Where-Object { $_ -like 'permission-*' } | Sort-Object)
        $managedPermissionKeys | Should -Be @('permission-contents', 'permission-pull-requests', 'permission-workflows')
        [string]$managedToken['with']['permission-contents'] | Should -BeExactly 'write'
        [string]$managedToken['with']['permission-pull-requests'] | Should -BeExactly 'write'
        [string]$managedToken['with']['permission-workflows'] | Should -BeExactly 'write'

        $expectedTokenExpression = '${{ steps.app-token-managed.outputs.token || steps.app-token-pr.outputs.token }}'
        $releasePleaseStep = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Run release-please'
        [string]$releasePleaseStep['with']['token'] | Should -BeExactly $expectedTokenExpression
        $verifyStep = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        [string]$verifyStep['if'] | Should -Match "needs\.validate-trigger\.outputs\.mode == 'managed'"
        [string]$verifyStep['env']['GH_TOKEN'] | Should -BeExactly $expectedTokenExpression

        $syncJob = $document['jobs']['sync-release-pr']
        [string]$syncJob['if'] | Should -Match "needs\.validate-trigger\.outputs\.mode != 'managed'"
        $syncToken = Get-NamedJobStep -Document $document -JobName 'sync-release-pr' -StepName 'Generate GitHub App Token'
        $syncPermissionKeys = @($syncToken['with'].Keys | Where-Object { $_ -like 'permission-*' } | Sort-Object)
        $syncPermissionKeys | Should -Be @('permission-contents')
        [string]$syncToken['with']['permission-contents'] | Should -BeExactly 'write'
    }

    It 'Declares guarded workflow_dispatch tag-only recovery and zero raw input interpolation in release-stable-publish.yml' {
        $document = Get-WorkflowDocument -Name 'release-stable-publish.yml'
        [string[]]@($document['on']['push']['branches']) | Should -Be @('release/stable')
        $dispatchInputs = $document['on']['workflow_dispatch']['inputs']
        [string[]]@($dispatchInputs.Keys) | Should -Be @('expected-merge-sha')
        $dispatchInputs['expected-merge-sha']['required'] | Should -BeTrue
        [string]$dispatchInputs['expected-merge-sha']['type'] | Should -BeExactly 'string'

        foreach ($jobName in @($document['jobs'].Keys)) {
            foreach ($step in @($document['jobs'][$jobName]['steps'])) {
                if ($step.Contains('run')) {
                    [string]$step['run'] | Should -Not -Match '\$\{\{[^}]*inputs\.' -Because "job '$jobName' must pass workflow inputs via env only"
                }
            }
        }

        $resolveSteps = [string[]]@($document['jobs']['resolve-merge']['steps'] | ForEach-Object { [string]$_['name'] })
        $resolveSteps.IndexOf('Validate recovery dispatch target') | Should -BeLessThan $resolveSteps.IndexOf('Resolve the merged pull request')
        $resolveSteps.IndexOf('Resolve the merged pull request') | Should -BeLessThan $resolveSteps.IndexOf('Validate recovery dispatch resolved a managed release PR')

        $resolveAction = Get-NamedJobStep -Document $document -JobName 'resolve-merge' -StepName 'Resolve the merged pull request'
        [string]$resolveAction['with']['event-sha'] | Should -BeExactly '${{ github.event_name == ''workflow_dispatch'' && inputs.expected-merge-sha || github.sha }}'
        [string]$resolveAction['with']['base-branch'] | Should -BeExactly 'release/stable'

        $validateTrigger = $document['jobs']['validate-trigger']
        [string]$validateTrigger['if'] | Should -Match "github\.event_name == 'push'"
        [string]$validateTrigger['outputs']['target-sha'] | Should -BeExactly '${{ steps.identity.outputs.target-sha }}'
        $sourceStep = Get-NamedJobStep -Document $document -JobName 'validate-trigger' -StepName 'Validate selected promotion source and intent'
        [string]$sourceStep['if'] | Should -Match "github\.event_name == 'push'"
        $bootstrapStep = Get-NamedJobStep -Document $document -JobName 'validate-trigger' -StepName 'Validate bootstrap promotion source and intent'
        [string]$bootstrapStep['if'] | Should -Match "github\.event_name == 'push'"
        $managedStep = Get-NamedJobStep -Document $document -JobName 'validate-trigger' -StepName 'Validate managed release intent was consumed'
        [string]$managedStep['env']['TARGET_SHA'] | Should -BeExactly '${{ steps.identity.outputs.target-sha }}'

        $releaseJob = $document['jobs']['release-please']
        [string]$releaseJob['environment']['name'] | Should -BeExactly 'release-governance'
        $releaseJob['environment']['deployment'] | Should -BeFalse
        $releaseAction = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Run release-please'
        [string]$releaseAction['with']['target-branch'] | Should -BeExactly 'release/stable'
        [string]$releaseAction['with']['skip-github-release'] | Should -BeExactly '${{ needs.validate-trigger.outputs.mode != ''managed'' }}'
        [string]$releaseAction['with']['skip-github-pull-request'] | Should -BeExactly '${{ needs.validate-trigger.outputs.mode == ''managed'' }}'
        $verifyStep = Get-NamedJobStep -Document $document -JobName 'release-please' -StepName 'Verify managed release identity'
        [string]$verifyStep['env']['EXPECTED_SHA'] | Should -BeExactly '${{ needs.validate-trigger.outputs.target-sha }}'

        $syncJob = $document['jobs']['sync-release-pr']
        [string]$syncJob['if'] | Should -Match "github\.event_name == 'push'"
        [string]$syncJob['if'] | Should -Match "needs\.validate-trigger\.outputs\.mode != 'managed'"
    }

    It 'Accepts a contained recovery SHA with compare status <Status> in Validate recovery dispatch target' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Status = 'identical' }
        @{ Status = 'ahead' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'resolve-merge' -StepName 'Validate recovery dispatch target'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Setup $script:RecoveryCompareSetup -Environment @{
            EXPECTED_MERGE_SHA  = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            GH_TOKEN            = 'fixture-token'
            MOCK_COMPARE_STATUS = $Status
            MOCK_STABLE_SHA     = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            REPOSITORY          = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects malformed recovery SHA <Name> in Validate recovery dispatch target' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Name = 'empty'; Candidate = '' }
        @{ Name = 'short'; Candidate = '01fdbc76' }
        @{ Name = 'uppercase'; Candidate = '01FDBC76087AD9547BC1B1E0D98ADA86BEED1D93' }
        @{ Name = 'branch ref'; Candidate = 'release/stable' }
        @{ Name = 'shell metacharacters'; Candidate = '$(id)' }
        @{ Name = 'embedded newline'; Candidate = "01fdbc76087ad9547bc1b1e0d98ada86beed1d93`nextra" }
        @{ Name = 'carriage return'; Candidate = "01fdbc76087ad9547bc1b1e0d98ada86beed1d93`r" }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'resolve-merge' -StepName 'Validate recovery dispatch target'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Setup $script:RecoveryCompareSetup -Environment @{
            EXPECTED_MERGE_SHA  = $Candidate
            GH_TOKEN            = 'fixture-token'
            MOCK_COMPARE_STATUS = 'identical'
            MOCK_STABLE_SHA     = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            REPOSITORY          = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'expected-merge-sha must be a lowercase 40-character commit SHA'
    }

    It 'Rejects non-managed resolved PR <Name> in Validate recovery dispatch resolved a managed release PR' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{
            Name           = 'promotion head'
            HeadRef        = 'release-promotion--release-prerelease--to--release-stable--prerelease-v3.5.0'
            MergeSha       = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            HeadRepository = 'microsoft/hve-core'
            ErrorPattern   = 'Recovery dispatch only allows managed release head'
        }
        @{
            Name           = 'bootstrap head'
            HeadRef        = 'release-promotion--main--to--release-stable--bootstrap'
            MergeSha       = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            HeadRepository = 'microsoft/hve-core'
            ErrorPattern   = 'Recovery dispatch only allows managed release head'
        }
        @{
            Name           = 'merge SHA mismatch'
            HeadRef        = 'release-please--branches--release/stable--components--hve-core'
            MergeSha       = '2222222222222222222222222222222222222222'
            HeadRepository = 'microsoft/hve-core'
            ErrorPattern   = 'does not match expected-merge-sha'
        }
        @{
            Name           = 'fork repository'
            HeadRef        = 'release-please--branches--release/stable--components--hve-core'
            MergeSha       = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            HeadRepository = 'octocat/hve-core'
            ErrorPattern   = 'not a merged same-repository pull request'
        }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'resolve-merge' -StepName 'Validate recovery dispatch resolved a managed release PR'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Environment @{
            BASE_REF           = 'release/stable'
            EXPECTED_MERGE_SHA = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            HEAD_REF           = $HeadRef
            HEAD_REPOSITORY    = $HeadRepository
            MANAGED_HEAD       = 'release-please--branches--release/stable--components--hve-core'
            MERGED             = 'true'
            MERGE_SHA          = $MergeSha
            REPOSITORY         = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match $ErrorPattern
    }

    It 'Rejects a recovery SHA outside release/stable with compare status <Status>' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{ Status = 'diverged' }
        @{ Status = 'behind' }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'resolve-merge' -StepName 'Validate recovery dispatch target'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Setup $script:RecoveryCompareSetup -Environment @{
            EXPECTED_MERGE_SHA  = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            GH_TOKEN            = 'fixture-token'
            MOCK_COMPARE_STATUS = $Status
            MOCK_STABLE_SHA     = 'a2f0596280bff57996c534091194cbc92e73a472'
            REPOSITORY          = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'is not contained in release/stable'
    }

    It 'Accepts managed recovery dispatch and exports target-sha in Validate merged head identity' -Skip:$script:SkipShellFixtureTests {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'validate-trigger' -StepName 'Validate merged head identity'
        $mergeSha = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Setup $script:RecoveryCompareSetup -Environment @{
            BASE_REF            = 'release/stable'
            BOOTSTRAP_HEAD      = 'release-promotion--main--to--release-stable--bootstrap'
            EVENT_NAME          = 'workflow_dispatch'
            EVENT_SHA           = 'a2f0596280bff57996c534091194cbc92e73a472'
            EXPECTED_MERGE_SHA  = $mergeSha
            GH_TOKEN            = 'fixture-token'
            GITHUB_OUTPUT       = './github-output.txt'
            HEAD_REF            = 'release-please--branches--release/stable--components--hve-core'
            HEAD_REPOSITORY     = 'microsoft/hve-core'
            MANAGED_HEAD        = 'release-please--branches--release/stable--components--hve-core'
            MERGED              = 'true'
            MERGE_SHA           = $mergeSha
            MOCK_COMPARE_STATUS = 'identical'
            MOCK_STABLE_SHA     = $mergeSha
            REPOSITORY          = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.GithubOutput | Should -Match 'mode=managed'
        $result.GithubOutput | Should -Match "target-sha=$mergeSha"
    }

    It 'Rejects non-managed or mismatched workflow_dispatch case <Name> in Validate merged head identity' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{
            Name          = 'bootstrap head'
            HeadRef       = 'release-promotion--main--to--release-stable--bootstrap'
            MergeSha      = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            CompareStatus = 'identical'
            ErrorPattern  = 'workflow_dispatch recovery only supports managed release head'
        }
        @{
            Name          = 'promotion head'
            HeadRef       = 'release-promotion--release-prerelease--to--release-stable--prerelease-v3.5.0'
            MergeSha      = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            CompareStatus = 'identical'
            ErrorPattern  = 'workflow_dispatch recovery only supports managed release head'
        }
        @{
            Name          = 'merge SHA mismatch'
            HeadRef       = 'release-please--branches--release/stable--components--hve-core'
            MergeSha      = '2222222222222222222222222222222222222222'
            CompareStatus = 'identical'
            ErrorPattern  = 'does not match event SHA'
        }
        @{
            Name          = 'not contained in release/stable'
            HeadRef       = 'release-please--branches--release/stable--components--hve-core'
            MergeSha      = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
            CompareStatus = 'diverged'
            ErrorPattern  = 'is not contained in release/stable'
        }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'validate-trigger' -StepName 'Validate merged head identity'
        $expectedSha = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Setup $script:RecoveryCompareSetup -Environment @{
            BASE_REF            = 'release/stable'
            BOOTSTRAP_HEAD      = 'release-promotion--main--to--release-stable--bootstrap'
            EVENT_NAME          = 'workflow_dispatch'
            EVENT_SHA           = 'a2f0596280bff57996c534091194cbc92e73a472'
            EXPECTED_MERGE_SHA  = $expectedSha
            GH_TOKEN            = 'fixture-token'
            GITHUB_OUTPUT       = './github-output.txt'
            HEAD_REF            = $HeadRef
            HEAD_REPOSITORY     = 'microsoft/hve-core'
            MANAGED_HEAD        = 'release-please--branches--release/stable--components--hve-core'
            MERGED              = 'true'
            MERGE_SHA           = $MergeSha
            MOCK_COMPARE_STATUS = $CompareStatus
            MOCK_STABLE_SHA     = 'a2f0596280bff57996c534091194cbc92e73a472'
            REPOSITORY          = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match $ErrorPattern
    }

    It 'Preserves push event classification for <ExpectedMode> mode in Validate merged head identity' -Skip:$script:SkipShellFixtureTests -ForEach @(
        @{
            HeadRef      = 'release-please--branches--release/stable--components--hve-core'
            ExpectedMode = 'managed'
        }
        @{
            HeadRef      = 'release-promotion--main--to--release-stable--bootstrap'
            ExpectedMode = 'bootstrap'
        }
        @{
            HeadRef      = 'release-promotion--release-prerelease--to--release-stable--prerelease-v3.5.0'
            ExpectedMode = 'promotion'
        }
    ) {
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-stable-publish.yml') `
            -JobName 'validate-trigger' -StepName 'Validate merged head identity'
        $pushSha = '01fdbc76087ad9547bc1b1e0d98ada86beed1d93'
        $result = Invoke-BashFixtureStep -Body ([string]$step['run']) -Environment @{
            BASE_REF           = 'release/stable'
            BOOTSTRAP_HEAD     = 'release-promotion--main--to--release-stable--bootstrap'
            EVENT_NAME         = 'push'
            EVENT_SHA          = $pushSha
            EXPECTED_MERGE_SHA = ''
            GH_TOKEN           = 'fixture-token'
            GITHUB_OUTPUT      = './github-output.txt'
            HEAD_REF           = $HeadRef
            HEAD_REPOSITORY    = 'microsoft/hve-core'
            MANAGED_HEAD       = 'release-please--branches--release/stable--components--hve-core'
            MERGED             = 'true'
            MERGE_SHA          = $pushSha
            REPOSITORY         = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.GithubOutput | Should -Match "mode=$ExpectedMode"
        $result.GithubOutput | Should -Match "target-sha=$pushSha"
    }
}
