#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    $script:ShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
    $script:BashCommand = $script:ShellEnv.BashPath
    $script:GnuShimDir = if ($script:ShellEnv.BashPath) {
        New-GnuToolShimDirectory -ShellEnvironment $script:ShellEnv
    }
    else {
        $null
    }
    $script:RepositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:SignerPath = Join-Path $script:RepositoryRoot '.github/workflows/extension-provenance-signer.yml'
    $script:SignerText = Get-Content -LiteralPath $script:SignerPath -Raw -Encoding utf8
    $script:Signer = $script:SignerText | ConvertFrom-Yaml

    function Get-SignerStepText {
        <#
        .SYNOPSIS
            Returns the uses and run text declared by a signer job.
        .PARAMETER JobName
            Signer job identifier.
        .OUTPUTS
            [string] Combined step text.
        #>
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory = $true)]
            [string]$JobName
        )

        return (@($script:Signer['jobs'][$JobName]['steps'] | ForEach-Object {
                    $Uses = if ($_.Contains('uses')) { [string]$_['uses'] } else { '' }
                    $Run = if ($_.Contains('run')) { [string]$_['run'] } else { '' }
                    "$Uses`n$Run"
                }) -join "`n")
    }

    function Invoke-BashFixtureStep {
        <#
        .SYNOPSIS
            Runs a Bash step body in a disposable fixture.
        .PARAMETER Body
            Step run text.
        .PARAMETER Environment
            Environment variables supplied to the step.
        .PARAMETER Setup
            Optional fixture setup callback receiving the fixture path.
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

            [Parameter(Mandatory = $false)]
            [scriptblock]$Setup
        )

        $Fixture = Join-Path ([System.IO.Path]::GetTempPath()) ([System.Guid]::NewGuid().ToString('n'))
        New-Item -ItemType Directory -Path $Fixture -Force | Out-Null
        try {
            if ($Setup) {
                & $Setup $Fixture
            }
            $StepPath = Join-Path $Fixture 'step.sh'
            [IO.File]::WriteAllText($StepPath, ($Body -replace "`r?`n", "`n"), [Text.UTF8Encoding]::new($false))
            $EnvironmentPath = Join-Path $Fixture 'environment.sh'
            $EnvironmentLines = [string[]]@($Environment.GetEnumerator() | ForEach-Object {
                    $EncodedValue = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes([string]$_.Value))
                    "export $($_.Key)=`"`$(printf '%s' '$EncodedValue' | base64 --decode)`""
                })
            [IO.File]::WriteAllText(
                $EnvironmentPath,
                ($EnvironmentLines -join "`n") + "`n",
                [Text.UTF8Encoding]::new($false)
            )

            Push-Location -LiteralPath $Fixture
            try {
                & $script:BashCommand -c 'chmod +x ./bin/*'
                if ($LASTEXITCODE -ne 0) {
                    throw 'Unable to make fixture commands executable'
                }
                $PreviousShimEnv = [Environment]::GetEnvironmentVariable('HVE_GNU_SHIM_DIR')
                try {
                    if ($script:GnuShimDir) {
                        $env:HVE_GNU_SHIM_DIR = Format-UnixPathForBash -Path $script:GnuShimDir
                        $Output = & $script:BashCommand -c 'source ./environment.sh; export PATH="$PWD/bin:$HVE_GNU_SHIM_DIR:$PATH"; bash ./step.sh' 2>&1
                    }
                    else {
                        $Output = & $script:BashCommand -c 'source ./environment.sh; export PATH="$PWD/bin:$PATH"; bash ./step.sh' 2>&1
                    }
                }
                finally {
                    if ($null -ne $PreviousShimEnv) {
                        $env:HVE_GNU_SHIM_DIR = $PreviousShimEnv
                    }
                    else {
                        Remove-Item -Path Env:HVE_GNU_SHIM_DIR -ErrorAction SilentlyContinue
                    }
                }
                return [pscustomobject]@{
                    ExitCode = $LASTEXITCODE
                    Output   = [string]::Join("`n", [string[]]@($Output))
                }
            } finally {
                Pop-Location
            }
        } finally {
            Remove-Item -LiteralPath $Fixture -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    function Invoke-ReleaseAuthorizationShellStep {
        <#
        .SYNOPSIS
            Runs signer authorization against deterministic API responses.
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
            Draft-capable release list response.
        .PARAMETER CompareStatus
            Channel containment comparison status.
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

        $Setup = {
            param($FixturePath)
            $BinDirectory = Join-Path $FixturePath 'bin'
            New-Item -ItemType Directory -Path $BinDirectory -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $FixturePath 'ruleset-list.json'), $RulesetList, [Text.UTF8Encoding]::new($false))
            [IO.File]::WriteAllText((Join-Path $FixturePath 'release-list.json'), $ReleaseList, [Text.UTF8Encoding]::new($false))
            [IO.File]::WriteAllText((Join-Path $FixturePath 'creation.json'), $CreationRuleset, [Text.UTF8Encoding]::new($false))
            [IO.File]::WriteAllText((Join-Path $FixturePath 'immutable.json'), $ImmutableRuleset, [Text.UTF8Encoding]::new($false))
            $GhCommand = @'
#!/usr/bin/env bash
set -euo pipefail
test "$1" = 'api'
shift
if [ "$1" = '--paginate' ] && [ "$2" = '--slurp' ]; then
    printf '['
    case "$3" in
        */releases?*) cat "$MOCK_RELEASE_LIST" ;;
        */rulesets?*) cat "$MOCK_RULESET_LIST" ;;
        *) exit 1 ;;
    esac
    printf ']'
    exit 0
fi
case "$1" in
    /apps/hve-core-release-please)
        printf '%s\n' '{"id":2646666,"slug":"hve-core-release-please"}' ;;
    /users/hve-core-release-please%5Bbot%5D)
        printf '%s\n' '{"id":254602402,"login":"hve-core-release-please[bot]","type":"Bot"}' ;;
    */git/ref/tags/*)
        if [ "${3-}" = '.object.type + " " + .object.sha' ]; then
            printf '%s\n' 'commit 1111111111111111111111111111111111111111'
        else
            printf '%s\n' '{"object":{"type":"commit","sha":"1111111111111111111111111111111111111111"}}'
        fi ;;
    */git/ref/heads/release/stable)
        printf '%s\n' '{"object":{"sha":"3333333333333333333333333333333333333333"}}' ;;
    */compare/1111111111111111111111111111111111111111...3333333333333333333333333333333333333333)
        printf '{"status":"%s"}\n' "$MOCK_COMPARE_STATUS" ;;
    */rulesets/101?*) cat "$MOCK_CREATION_RULESET" ;;
    */rulesets/102?*) cat "$MOCK_IMMUTABLE_RULESET" ;;
    *) exit 1 ;;
esac
'@
            [IO.File]::WriteAllText(
                (Join-Path $BinDirectory 'gh'),
                ($GhCommand -replace "`r?`n", "`n"),
                [Text.UTF8Encoding]::new($false)
            )
        }
        $FixtureEnvironment = @{} + $Environment
        $FixtureEnvironment['MOCK_RULESET_LIST'] = './ruleset-list.json'
        $FixtureEnvironment['MOCK_RELEASE_LIST'] = './release-list.json'
        $FixtureEnvironment['MOCK_CREATION_RULESET'] = './creation.json'
        $FixtureEnvironment['MOCK_IMMUTABLE_RULESET'] = './immutable.json'
        $FixtureEnvironment['MOCK_COMPARE_STATUS'] = $CompareStatus
        $FixtureEnvironment['RUNNER_TEMP'] = '.'
        return Invoke-BashFixtureStep -Body $Body -Environment $FixtureEnvironment -Setup $Setup
    }
}

Describe 'Immutable extension provenance signer' -Tag 'Unit' {
    It 'Declares the immutable authorization, package, and attestation graph' {
        [string[]]@($script:Signer['jobs'].Keys | Sort-Object) |
            Should -Be @('attest', 'authorize', 'package')
        [string[]]@($script:Signer['jobs']['package']['needs']) | Should -Be @('authorize')
        [string[]]@($script:Signer['jobs']['attest']['needs']) | Should -Be @('authorize', 'package')
        [string]$script:Signer['concurrency']['group'] |
            Should -BeExactly 'extension-provenance-signer-${{ inputs.release-tag }}'
        [bool]$script:Signer['concurrency']['cancel-in-progress'] | Should -BeFalse
        [bool]$script:Signer['on']['workflow_call']['inputs']['recovery-mode']['required'] | Should -BeFalse
        [bool]$script:Signer['on']['workflow_call']['inputs']['recovery-mode']['default'] | Should -BeFalse
    }

    It 'Has one caller pinned to the merged signer revision' {
        $Callers = @(Get-ChildItem -LiteralPath (Join-Path $script:RepositoryRoot '.github/workflows') -Filter '*.yml' |
                Where-Object { $_.FullName -ne $script:SignerPath } |
                Select-String -Pattern 'uses:\s+microsoft/hve-core/\.github/workflows/extension-provenance-signer\.yml@c9690686c886f925e614c781f5b8d1d937fb934b\s+# snapshot-20261216-4\s*$')
        $Callers | Should -HaveCount 1
        Split-Path -Path $Callers[0].Path -Leaf | Should -BeExactly 'release-vsix-publish.yml'
        $Caller = Get-Content -LiteralPath $Callers[0].Path -Raw -Encoding utf8 | ConvertFrom-Yaml
        [string[]]@($Caller['jobs']['extension-provenance']['secrets'].Keys) | Should -Be @('RELEASE_APP_PRIVATE_KEY')
        [string]$Caller['jobs']['extension-provenance']['secrets']['RELEASE_APP_PRIVATE_KEY'] |
            Should -BeExactly '${{ secrets.RELEASE_APP_PRIVATE_KEY }}'
        [bool]$script:Signer['on']['workflow_call']['secrets']['RELEASE_APP_PRIVATE_KEY']['required'] |
            Should -BeTrue
    }

    It 'Excludes the pinned signer from Dependabot updates' {
        $Config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.github/dependabot.yml') -Raw -Encoding utf8 |
            ConvertFrom-Yaml
        $ActionsUpdates = @($Config['updates'] | Where-Object { $_['package-ecosystem'] -eq 'github-actions' })
        $ActionsUpdates | Should -HaveCount 1
        $Ignored = @($ActionsUpdates[0]['ignore'] | Where-Object {
                $_['dependency-name'] -ceq 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml'
            })
        $Ignored | Should -HaveCount 1
        $Ignored[0].Keys | Should -Be @('dependency-name')
    }

    It 'Limits the scanner acknowledgment to the read-only package job' {
        $Config = Get-Content -LiteralPath (Join-Path $script:RepositoryRoot '.poutine.yml') -Raw -Encoding utf8 |
            ConvertFrom-Yaml
        $Exceptions = @($Config['skip'] | Where-Object {
                @($_['rule']) -contains 'untrusted_checkout_exec' -and
                @($_['path']) -contains '.github/workflows/extension-provenance-signer.yml'
            })
        $Exceptions | Should -HaveCount 1
        @($Exceptions[0].Keys | Sort-Object) | Should -Be @('job', 'path', 'rule')
        [string[]]@($Exceptions[0]['job']) | Should -Be @('package')
    }

    It 'Isolates the governance credential to checkout-free authorization' {
        [string]$script:Signer['jobs']['authorize']['environment'] | Should -BeExactly 'release-governance'
        [string]$script:Signer['jobs']['authorize']['permissions']['contents'] | Should -BeExactly 'read'
        $Token = @($script:Signer['jobs']['authorize']['steps'] |
            Where-Object { [string]$_['name'] -eq 'Generate governance-read Release App token' })[0]
        $Token['with'].Contains('permission-administration') | Should -BeFalse
        [string]$Token['with']['permission-contents'] | Should -BeExactly 'write'
        [string]$Token['with']['private-key'] | Should -BeExactly '${{ secrets.RELEASE_APP_PRIVATE_KEY }}'
        [string]$script:Signer['jobs']['package']['permissions']['contents'] | Should -BeExactly 'read'
        $AuthorizeText = Get-SignerStepText -JobName 'authorize'
        $AuthorizeText | Should -Not -Match 'actions/checkout@|npm ci|Package-Extension\.ps1|gh release (upload|edit)'

        foreach ($Job in @('package', 'attest')) {
            (Get-SignerStepText -JobName $Job) |
                Should -Not -Match 'RELEASE_APP_PRIVATE_KEY|app-token\.outputs\.token'
        }
    }

    It 'Validates actor, draft, channel containment, and exact governance before checkout' {
        $AuthorizeText = Get-SignerStepText -JobName 'authorize'
        foreach ($Contract in @(
                'hve-core-release-please\[bot\]'
                '254602402'
                'CALLER_WORKFLOW_REF'
                'release-vsix-publish\.yml'
                'Exact draft release identity'
                'compare/\$SOURCE_SHA\.\.\.\$BRANCH_SHA'
                'release-tags-creation-by-release-app'
                'release-tags-immutable'
                'current_user_can_bypass == "always"'
                'current_user_can_bypass == "never"'
                '\(\.bypass_actors // \[\]\)'
                'actor_type == "Integration"'
                'actor_id == 2646666'
                'bypass_mode == "always"')) {
            $AuthorizeText | Should -Match $Contract
        }
    }

    It 'Executes release source only in the read-only package job' {
        [string]$script:Signer['jobs']['package']['permissions']['contents'] | Should -BeExactly 'read'
        $PackageText = Get-SignerStepText -JobName 'package'
        $PackageText | Should -Match 'actions/checkout@'
        $PackageText | Should -Match 'npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts'
        $PackageText | Should -Not -Match 'npm ci --ignore-scripts=false'
        $PackageText | Should -Match 'Package-Extension\.ps1'
        $PackageText | Should -Match 'Generate dependency SBOM|anchore/sbom-action@'

        foreach ($Job in @('authorize', 'attest')) {
            (Get-SignerStepText -JobName $Job) |
                Should -Not -Match 'actions/checkout@|npm ci|Package-Extension\.ps1|Prepare-Extension\.ps1|\.\/\.github\/actions\/'
        }
    }

    It 'Installs only the packaging toolchain with lifecycle scripts disabled' {
        $PackageSteps = @($script:Signer['jobs']['package']['steps'])
        $Installs = @($PackageSteps | Where-Object { ([string]$_['run']) -match '(^|\s)npm ci(\s|$)' })
        $Installs | Should -HaveCount 1
        [string]$Installs[0]['run'] |
            Should -BeExactly 'npm ci --prefix scripts/extension/marketplace-publisher --ignore-scripts'
        Test-Path -LiteralPath (
            Join-Path $script:RepositoryRoot 'scripts/extension/marketplace-publisher/package-lock.json'
        ) | Should -BeTrue
    }

    It 'Disables the PowerShell module cache in the package job' {
        $Setup = @($script:Signer['jobs']['package']['steps'] |
                Where-Object { [string]$_['name'] -eq 'Setup PowerShell modules' })
        $Setup | Should -HaveCount 1
        [string]$Setup[0]['uses'] | Should -BeExactly '$/.github/actions/setup-ps-modules'
        [string]$Setup[0]['with']['enable-cache'] | Should -BeExactly 'false'
    }

    It 'Checks the toolchain digest before packaging and binds archive verification before SBOM' {
        $Steps = @($script:Signer['jobs']['package']['steps'])
        $Names = [string[]]@($Steps | ForEach-Object { [string]$_['name'] })
        $Digest = $Names.IndexOf('Verify packaging toolchain digest')
        $Verify = $Names.IndexOf('Verify packaged files match source')
        $Digest | Should -BeGreaterOrEqual 0
        $Digest | Should -BeLessThan $Names.IndexOf('Package extension')
        $Names.IndexOf('Resolve packaged VSIX') | Should -BeLessThan $Verify
        $Verify | Should -BeLessThan $Names.IndexOf('Generate per-VSIX SBOM')
        [string]$Steps[$Digest]['run'] |
            Should -Match 'publisher-toolchain-digest\.sh scripts/extension/marketplace-publisher --expected scripts/extension/marketplace-publisher/toolchain\.sha256'
        [string]$Steps[$Verify]['run'] |
            Should -Match 'Test-ExtensionArchiveMembership\.ps1'
        [string]$Steps[$Verify]['run'] |
            Should -Match "Join-Path \`$env:TRUSTED_SCRIPTS 'extension/Test-ExtensionArchiveMembership\.ps1'"
        $Stage = @($Steps | Where-Object { [string]$_['name'] -eq 'Stage trusted packaging checks' })[0]
        [string]$Stage['run'] | Should -Match 'cp -R -- scripts "\$TRUSTED_SCRIPTS"'
        [string]$Stage['run'] | Should -Match 'TRUSTED_SCRIPTS=\$TRUSTED_SCRIPTS" >> "\$GITHUB_ENV"'
        $Package = @($Steps | Where-Object { [string]$_['name'] -eq 'Package extension' })[0]
        [string]$Package['run'] | Should -Match "Parameters\.ContainsKey\('VscePath'\)"
        [string]$Steps[$Verify]['run'] |
            Should -Match '-ExpectedCommitSha \$env:SOURCE_SHA'
        [string]$Steps[$Verify]['run'] |
            Should -Match '-ReleaseMode'
        [string]$Steps[$Verify]['env']['SOURCE_SHA'] |
            Should -BeExactly '${{ inputs.source-ref }}'
    }

    It 'Binds the trusted event checkout and any authorized recovery fetch' {
        $PackageSteps = @($script:Signer['jobs']['package']['steps'])
        $Checkout = @($PackageSteps | Where-Object { [string]$_['name'] -eq 'Checkout code' })[0]
        $Checkout['with'].Contains('ref') | Should -BeFalse
        [bool]$Checkout['with']['persist-credentials'] | Should -BeFalse

        $StepNames = [string[]]@($PackageSteps | ForEach-Object { [string]$_['name'] })
        $CheckoutIndex = [Array]::IndexOf($StepNames, 'Checkout code')
        $VerifyIndex = [Array]::IndexOf($StepNames, 'Verify checked-out source')
        $VerifyIndex | Should -Be ($CheckoutIndex + 1)

        $Verify = $PackageSteps[$VerifyIndex]
        [string]$Verify['env']['EXPECTED_SOURCE'] | Should -BeExactly '${{ github.sha }}'
        [string]$Verify['run'] | Should -Match 'git rev-parse HEAD'
        [string]$Verify['run'] | Should -Match 'CHECKED_OUT_SOURCE.*EXPECTED_SOURCE'

        $Select = @($PackageSteps | Where-Object { [string]$_['name'] -eq 'Checkout authorized release source' })[0]
        [string]$Select['env']['INPUT_SOURCE_REF'] | Should -BeExactly '${{ inputs.source-ref }}'
        [string]$Select['run'] | Should -Match 'git fetch --no-tags --depth 1 origin'
        [string]$Select['run'] | Should -Match 'git checkout --detach'
        [string]$Select['run'] | Should -Match 'CHECKED_OUT_SOURCE.*INPUT_SOURCE_REF'
    }

    It 'Keeps privileged attestation checkout-free and release-write-free' {
        $Permissions = $script:Signer['jobs']['attest']['permissions']
        [string[]]@($Permissions.Keys | Sort-Object) |
            Should -Be @('artifact-metadata', 'attestations', 'contents', 'id-token')
        [string]$Permissions['contents'] | Should -BeExactly 'read'
        [string]$Permissions['id-token'] | Should -BeExactly 'write'
        [string]$Permissions['attestations'] | Should -BeExactly 'write'
        [string]$Permissions['artifact-metadata'] | Should -BeExactly 'write'

        $AttestText = Get-SignerStepText -JobName 'attest'
        $AttestText | Should -Not -Match 'gh release (upload|edit)|actions/checkout@|\.\/scripts\/'
        @([regex]::Matches($AttestText, 'actions/attest-build-provenance@')) | Should -HaveCount 1
        @([regex]::Matches($AttestText, 'actions/attest@')) | Should -HaveCount 3
        $AttestText | Should -Match 'recovery-provenance-predicate\.json'
        $AttestText | Should -Match 'EVENT_NAME.*workflow_dispatch'
        $AttestText | Should -Match 'refs/heads/main'
        $AttestText | Should -Match 'CALLER_WORKFLOW_REF'
        $AttestText | Should -Match 'resolvedDependencies'
        $Predicate = @($script:Signer['jobs']['attest']['steps'] |
            Where-Object { [string]$_['name'] -eq 'Generate recovery build provenance predicate' })[0]
        [string]$Predicate['env']['SIGNER_SHA'] | Should -BeExactly '${{ job.workflow_sha }}'
    }

    It 'Closes the attestation input and output file sets' {
        $PackageText = Get-SignerStepText -JobName 'package'
        $AttestText = Get-SignerStepText -JobName 'attest'
        $PackageText | Should -Match 'dependencies\.spdx\.json'
        $PackageText | Should -Match 'manifest\.json'
        $AttestText | Should -Match 'EXPECTED_FILES='
        $AttestText | Should -Match 'Untrusted package manifest does not match frozen attestation policy'
        $AttestText | Should -Match 'attested/dependencies\.spdx\.json'
        $AttestText | Should -Match '\.sigstore\.json'
        $AttestText | Should -Match '\.intoto\.jsonl'
    }

    It 'Generates a schema-valid recovery predicate that binds the caller commit and then the tag' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
        $Predicate = @($script:Signer['jobs']['attest']['steps'] |
            Where-Object { [string]$_['name'] -eq 'Generate recovery build provenance predicate' })[0]
        $Body = [string]$Predicate['run'] + "`ncat recovery-provenance-predicate.json"
        $Result = Invoke-BashFixtureStep -Body $Body -Environment @{
            EVENT_NAME          = 'workflow_dispatch'
            EVENT_REF           = 'refs/heads/main'
            EVENT_RUN_ID        = '1234'
            EVENT_RUN_ATTEMPT   = '1'
            EVENT_SHA           = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
            RELEASE_TAG         = 'v4.0.0'
            REPOSITORY          = 'microsoft/hve-core'
            REPOSITORY_ID       = '1088382917'
            REPOSITORY_OWNER_ID = '6154722'
            SERVER_URL          = 'https://github.com'
            SIGNER_SHA          = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
            SIGNER_REF          = 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml@bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
            SOURCE_SHA          = 'cccccccccccccccccccccccccccccccccccccccc'
        } -Setup {
            param($FixturePath)
            $BinPath = Join-Path $FixturePath 'bin'
            New-Item -ItemType Directory -Path $BinPath -Force | Out-Null
            [IO.File]::WriteAllText((Join-Path $BinPath 'noop'), "#!/usr/bin/env bash`n", [Text.UTF8Encoding]::new($false))
        }
        $Result.ExitCode | Should -Be 0
        $PredicateJson = $Result.Output | ConvertFrom-Json
        $PredicateJson.buildDefinition.externalParameters.workflow.ref | Should -BeExactly 'refs/heads/main'
        $PredicateJson.buildDefinition.internalParameters.github.event_name | Should -BeExactly 'workflow_dispatch'
        $Dependencies = @($PredicateJson.buildDefinition.resolvedDependencies)
        $Dependencies.Count | Should -Be 2
        # GitHub requires the first dependency to match the certificate source (main at the caller).
        $Dependencies[0].uri | Should -BeExactly 'git+https://github.com/microsoft/hve-core@refs/heads/main'
        $Dependencies[0].digest.gitCommit | Should -BeExactly 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
        $Dependencies[1].uri | Should -BeExactly 'git+https://github.com/microsoft/hve-core@refs/tags/v4.0.0'
        $Dependencies[1].digest.gitCommit | Should -BeExactly 'cccccccccccccccccccccccccccccccccccccccc'
        $PredicateJson.runDetails.builder.id |
            Should -BeExactly 'https://github.com/microsoft/hve-core/.github/workflows/extension-provenance-signer.yml@bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'

        # GitHub rejects a provenance/v1 predicate with any field outside the SLSA v1 schema.
        $Slsa = @{
            '.'                  = @('buildDefinition', 'runDetails')
            'buildDefinition'    = @('buildType', 'externalParameters', 'internalParameters', 'resolvedDependencies')
            'runDetails'         = @('builder', 'metadata', 'byproducts')
            'runDetails.builder' = @('id', 'version', 'builderDependencies')
            'runDetails.metadata' = @('invocationId', 'startedOn', 'finishedOn')
        }
        foreach ($Path in $Slsa.Keys) {
            $Node = $PredicateJson
            if ($Path -ne '.') { foreach ($Part in $Path.Split('.')) { $Node = $Node.$Part } }
            foreach ($Field in $Node.PSObject.Properties.Name) {
                $Field | Should -BeIn $Slsa[$Path] -Because "$Path must use SLSA v1 fields"
            }
        }
        foreach ($Dependency in @($PredicateJson.buildDefinition.resolvedDependencies)) {
            foreach ($Field in $Dependency.PSObject.Properties.Name) {
                $Field | Should -BeIn @('name', 'uri', 'digest', 'content', 'downloadLocation', 'mediaType', 'annotations')
            }
        }
    }

    Context 'when authorization executes against API fixtures' {
        BeforeAll {
            $script:AuthorizationBody = [string]@($script:Signer['jobs']['authorize']['steps'] |
                Where-Object { [string]$_['name'] -eq 'Authenticate release principal and governance' })[0]['run']
            $script:AuthorizationEnvironment = @{
                EVENT_ACTOR       = 'hve-core-release-please[bot]'
                EVENT_ACTOR_ID    = '254602402'
                EVENT_NAME        = 'push'
                EVENT_REF         = 'refs/tags/v3.4.0'
                EVENT_REF_NAME    = 'v3.4.0'
                EVENT_REF_TYPE    = 'tag'
                EVENT_SHA         = '1111111111111111111111111111111111111111'
                CALLER_WORKFLOW_REF = 'microsoft/hve-core/.github/workflows/release-vsix-publish.yml@refs/tags/v3.4.0'
                GH_TOKEN          = 'fixture-token'
                INPUT_CHANNEL     = 'Stable'
                INPUT_RECOVERY_MODE = 'false'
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

        It 'Accepts the exact Release App, release, containment, and governance state' {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
            $Result.ExitCode | Should -Be 0
        }

        It 'Accepts an exact main recovery of the App-authored draft' {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Environment = @{} + $script:AuthorizationEnvironment
            $Environment['EVENT_ACTOR'] = 'WilliamBerryiii'
            $Environment['EVENT_ACTOR_ID'] = '4399970'
            $Environment['EVENT_NAME'] = 'workflow_dispatch'
            $Environment['EVENT_REF'] = 'refs/heads/main'
            $Environment['EVENT_REF_NAME'] = 'main'
            $Environment['EVENT_REF_TYPE'] = 'branch'
            $Environment['EVENT_SHA'] = '4444444444444444444444444444444444444444'
            $Environment['CALLER_WORKFLOW_REF'] = 'microsoft/hve-core/.github/workflows/release-vsix-publish.yml@refs/heads/main'
            $Environment['INPUT_RECOVERY_MODE'] = 'true'

            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $Environment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
            $Result.ExitCode | Should -Be 0
        }

        It 'Rejects recovery outside main' {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Environment = @{} + $script:AuthorizationEnvironment
            $Environment['EVENT_ACTOR'] = 'WilliamBerryiii'
            $Environment['EVENT_ACTOR_ID'] = '4399970'
            $Environment['EVENT_NAME'] = 'workflow_dispatch'
            $Environment['EVENT_REF'] = 'refs/heads/recovery'
            $Environment['EVENT_REF_NAME'] = 'recovery'
            $Environment['EVENT_REF_TYPE'] = 'branch'
            $Environment['CALLER_WORKFLOW_REF'] = 'microsoft/hve-core/.github/workflows/release-vsix-publish.yml@refs/heads/main'
            $Environment['INPUT_RECOVERY_MODE'] = 'true'

            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $Environment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
            $Result.ExitCode | Should -Not -Be 0
            $Result.Output | Should -Match 'workflow_dispatch from refs/heads/main'
        }

        It 'Rejects invalid <Name> identity or caller input before packaging' -ForEach @(
            @{ Name = 'actor'; Key = 'EVENT_ACTOR'; Value = 'octocat'; Error = 'expected Release App principal' }
            @{ Name = 'caller workflow'; Key = 'CALLER_WORKFLOW_REF'; Value = 'microsoft/hve-core/.github/workflows/other.yml@refs/tags/v3.4.0'; Error = 'Signer caller workflow ref' }
            @{ Name = 'source'; Key = 'INPUT_SOURCE_REF'; Value = '2222222222222222222222222222222222222222'; Error = 'immutable release event identity' }
        ) {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Environment = @{} + $script:AuthorizationEnvironment
            $Environment[$Key] = $Value
            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $Environment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
            $Result.ExitCode | Should -Not -Be 0
            $Result.Output | Should -Match $Error
        }

        It 'Rejects invalid <Name> release discovery before packaging' -ForEach @(
            @{ Name = 'absent release'; Releases = '[]'; Error = 'Exact draft release identity' }
            @{ Name = 'malformed release pages'; Releases = '{"malformed":true}'; Error = 'malformed response' }
            @{ Name = 'non-App release author'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false,"author":{"login":"octocat","id":1,"type":"User"}}]'; Error = 'Exact draft release identity' }
        ) {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
                -ReleaseList $Releases
            $Result.ExitCode | Should -Not -Be 0
            $Result.Output | Should -Match $Error
        }

        It 'Rejects a release commit outside its channel branch' {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
                -CompareStatus 'diverged'
            $Result.ExitCode | Should -Not -Be 0
            $Result.Output | Should -Match 'not contained in the expected release/stable branch'
        }

        It 'Rejects invalid <Name> governance discovery before packaging' -ForEach @(
            @{
                Name = 'missing ruleset'
                List = '[{"id":101,"name":"release-tags-creation-by-release-app"}]'
                Error = 'match count 0'
            }
            @{
                Name = 'malformed ruleset pages'
                List = '{"malformed":true}'
                Error = 'malformed response'
            }
        ) {
            if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
            $Result = Invoke-ReleaseAuthorizationShellStep -Body $script:AuthorizationBody `
                -Environment $script:AuthorizationEnvironment -RulesetList $List `
                -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
            $Result.ExitCode | Should -Not -Be 0
            $Result.Output | Should -Match $Error
        }
    }
}

AfterAll {
    if ($script:GnuShimDir -and (Test-Path -LiteralPath $script:GnuShimDir)) {
        Remove-Item -LiteralPath $script:GnuShimDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
