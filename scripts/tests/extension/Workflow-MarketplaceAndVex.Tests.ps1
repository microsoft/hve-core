#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:ReleaseNotesShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('python3')
    $script:PythonCommand = $script:ReleaseNotesShellEnv.Tools['python3']
    $script:PackagingWorkflow = Get-PackagingWorkflowList
}

Describe 'Retained marketplace publication' -Tag 'Unit', 'MarketplacePublication' {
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

    It 'Requires the release tag and accepts only the channel flag and provenance profile inputs' {
        $inputs = $script:PublishDocument['on']['workflow_call']['inputs']
        [string[]]@($inputs.Keys) | Sort-Object |
            Should -Be @('pre-release', 'provenance-profile', 'recovery-caller-sha', 'tag')
        $inputs['tag']['required'] | Should -BeTrue
        [string]$inputs['provenance-profile']['default'] | Should -BeExactly 'push'
        $validate = (Get-JobStepText -Document $script:PublishDocument -JobName 'validate-inputs') -join "`n"
        $validate | Should -Match 'provenance-profile must be push or recovery'
        $validate | Should -Match 'recovery-caller-sha is only valid with the recovery provenance profile'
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

    It 'Uses no source checkout anywhere in the publisher workflow' {
        foreach ($job in $script:PublishDocument['jobs'].Values) {
            @($job['steps'] | Where-Object { $_['uses'] -like 'actions/checkout@*' }) |
                Should -BeNullOrEmpty
        }
    }

    It 'Maps the verified executable path locally without a shell environment export' {
        foreach ($name in @('Check publisher toolchain version', 'Publish to VS Code Marketplace')) {
            $step = Get-NamedJobStep -Document $script:PublishDocument -JobName 'publish' -StepName $name
            $step['env']['VSCE_BIN'] | Should -BeExactly '${{ runner.temp }}/publisher/node_modules/.bin/vsce'
        }
        $extract = Get-NamedJobStep -Document $script:PublishDocument -JobName 'publish' -StepName 'Extract publisher toolchain'
        $extract['run'] | Should -Not -Match 'GITHUB_ENV'
    }

    It 'Verifies attested provenance in both the verify and publish jobs' {
        $profileBodies = @()
        foreach ($job in @('verify', 'publish')) {
            $steps = Get-JobStepText -Document $script:PublishDocument -JobName $job
            @($steps | Where-Object { $_ -match 'gh attestation verify "\$VSIX_FILE"' }) |
                Should -HaveCount 1 -Because "job '$job' verifies before it trusts the artifact"
            @($steps | Where-Object { $_ -match '--signer-workflow "?\$SIGNER_WORKFLOW"?' }) | Should -HaveCount 1
            @($steps | Where-Object { $_ -match '--source-digest "\$SOURCE_DIGEST"' }) | Should -HaveCount 1
            @($steps | Where-Object { $_ -match '--source-ref "\$SOURCE_REF"' }) | Should -HaveCount 1
            $body = [string]@($steps | Where-Object { $_ -match 'gh attestation verify' })[0]
            $body | Should -Match 'SOURCE_DIGEST="\$RELEASE_DIGEST"'
            $body | Should -Match 'SOURCE_REF="refs/tags/\$RELEASE_TAG"'
            $body | Should -Match 'No recovery signer is trusted for Marketplace publication'
            $body | Should -Match 'resolvedDependencies\[0\]\.digest\.gitCommit == \$sha'
            $profileBodies += $body.Substring($body.IndexOf('case "$PROVENANCE_PROFILE"'))
        }
        $profileBodies[0] | Should -BeExactly $profileBodies[1] -Because 'both jobs apply one profile policy'
    }

    It 'Trusts the reviewed recovery-capable signer snapshot in both jobs' {
        foreach ($job in @('verify', 'publish')) {
            $step = @($script:PublishDocument['jobs'][$job]['steps'] |
                    Where-Object { ([string]$_['run']) -match 'gh attestation verify' })[0]
            [string]$step['env']['SIGNER_SHA'] | Should -BeExactly '041f28a0af66d86ff76556c16b1698de967b6b87'
            [string]$step['env']['RECOVERY_SIGNER_SHA'] | Should -BeExactly '041f28a0af66d86ff76556c16b1698de967b6b87'
            [string]$step['env']['PROVENANCE_PROFILE'] |
                Should -BeExactly '${{ needs.validate-inputs.outputs.provenance-profile }}'
        }
    }

    It 'Lets only a manual <Workflow> dispatch select the recovery profile' -ForEach @(
        @{ Workflow = 'release-marketplace-stable.yml' }
        @{ Workflow = 'release-marketplace-prerelease.yml' }
    ) {
        $document = Get-WorkflowDocument -Name $Workflow
        $with = $document['jobs']['publish']['with']
        [string]$with['provenance-profile'] |
            Should -BeExactly "`${{ github.event_name == 'workflow_dispatch' && inputs.provenance-profile || 'push' }}"
        [string]$with['recovery-caller-sha'] |
            Should -BeExactly "`${{ github.event_name == 'workflow_dispatch' && inputs.recovery-caller-sha || '' }}"
        [string]$document['on']['workflow_dispatch']['inputs']['provenance-profile']['default'] | Should -BeExactly 'push'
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

    It 'Binds the VEX checkout to the authorized release source' {
        $producer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string]$producer['jobs']['vex-attest']['with']['source-ref'] | Should -BeExactly '${{ needs.validate-release.outputs.source-sha }}'

        $vex = Get-WorkflowDocument -Name 'vex-attest.yml'
        [bool]$vex['on']['workflow_call']['inputs']['source-ref']['required'] | Should -BeTrue
        $steps = @($vex['jobs']['attest']['steps'])
        $checkout = $steps | Where-Object { [string]$_['name'] -eq 'Checkout VEX document' } | Select-Object -First 1
        $checkout['with'].Contains('ref') | Should -BeFalse
        [string]($steps | Where-Object { [string]$_['name'] -eq 'Verify trusted VEX event source' } |
                Select-Object -First 1)['run'] | Should -Match 'CHECKED_OUT_SOURCE.*EVENT_SHA'
        [string]($steps | Where-Object { [string]$_['name'] -eq 'Checkout authorized VEX source' } |
                Select-Object -First 1)['run'] | Should -Match 'git checkout --detach'
    }

    It 'Documents source-bound subject-specific verification without a plugin ZIP instruction' {
        $notes = [string](Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
                -JobName 'append-verification-notes' -StepName 'Append verification section to release notes')['run']
        $notes | Should -Match 'gh attestation verify <file>\.vsix'
        $notes | Should -Match 'gh attestation verify hve-core\.openvex\.json'
        $notes | Should -Match 'gh attestation verify dependencies\.spdx\.json'
        $notes | Should -Match 'SOURCE_SHA=\$\(gh api'
        $block = [regex]::Match($notes, "(?s)<<'EOF'\n(.*?)\nEOF").Groups[1].Value
        @([regex]::Matches($block, '--source-digest')) | Should -HaveCount 3
        @([regex]::Matches($block, '--source-ref')) | Should -HaveCount 3
        $notes | Should -Match 'extension-provenance-signer\.yml'
        $notes | Should -Match '041f28a0af66d86ff76556c16b1698de967b6b87'
        $notes | Should -Match "os\.environ\['RELEASE_MODE'\] == 'recovery'"
        $notes | Should -Match '--source-ref refs/heads/main'
        $notes | Should -Match 'SBOMs are\s+predicate payloads'
        $notes | Should -Not -Match 'All release assets include.*build-provenance'
        $notes | Should -Not -Match '<file>\.zip'
        $notes | Should -Not -Match 'Until statements are added|carries no vulnerability assessments'
    }

    It 'Applies one byte-stable managed verification block across sequential reruns' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ReleaseNotesShellEnv) { return }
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

    It 'Replaces one managed block while preserving surrounding prose exactly' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ReleaseNotesShellEnv) { return }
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

    It 'Rejects malformed managed marker state <Name> before editing' -ForEach @(
        @{ Name = 'lone start'; Body = 'before<!-- hve-core:verification:start -->after'; ExpectedError = 'verification markers are malformed: start=1, end=0' }
        @{ Name = 'lone end'; Body = 'before<!-- hve-core:verification:end -->after'; ExpectedError = 'verification markers are malformed: start=0, end=1' }
        @{ Name = 'reversed'; Body = '<!-- hve-core:verification:end --><!-- hve-core:verification:start -->'; ExpectedError = 'verification markers are reversed' }
        @{ Name = 'unknown marker'; Body = '<!-- hve-core:verification:begin --><!-- hve-core:verification:end -->'; ExpectedError = 'unknown verification marker' }
        @{ Name = 'nested markers'; Body = '<!-- hve-core:verification:start --><!-- hve-core:verification:start --><!-- hve-core:verification:end --><!-- hve-core:verification:end -->'; ExpectedError = 'verification markers are malformed: start=2, end=2' }
        @{ Name = 'duplicate pairs'; Body = '<!-- hve-core:verification:start --><!-- hve-core:verification:end --><!-- hve-core:verification:start --><!-- hve-core:verification:end -->'; ExpectedError = 'verification markers are malformed: start=2, end=2' }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ReleaseNotesShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'release-vsix-publish.yml') `
            -JobName 'append-verification-notes' -StepName 'Append verification section to release notes'
        $result = Invoke-ReleaseNotesShellStep -Body ([string]$step['run']) -InitialBody $Body

        [int[]]$result.ExitCode | Should -Be @(1)
        $result.Output | Should -Match $ExpectedError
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

    It 'Fails closed for a missing scan file' {
        if (-not $script:PythonCommand) { if ($IsLinux) { throw 'Missing required python3 interpreter' }; Set-ItResult -Skipped -Because 'Missing required python3 interpreter'; return }
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive -CreateScanFile $false

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Fails closed for <Name>' -ForEach @(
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
        if (-not $script:PythonCommand) { if ($IsLinux) { throw 'Missing required python3 interpreter' }; Set-ItResult -Skipped -Because 'Missing required python3 interpreter'; return }
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive `
            -ScanContent $ScanContent -ScanExitCode $ScanExitCode

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Fails closed for <Name>' -ForEach @(
        @{ Name = 'a missing VEX document'; CreateVexFile = $false; VexContent = '' }
        @{ Name = 'a malformed VEX document'; CreateVexFile = $true; VexContent = 'not json' }
    ) {
        if (-not $script:PythonCommand) { if ($IsLinux) { throw 'Missing required python3 interpreter' }; Set-ItResult -Skipped -Because 'Missing required python3 interpreter'; return }
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive `
            -CreateVexFile $CreateVexFile -VexContent $VexContent

        $result.ExitCode | Should -Not -Be 0
        $result.GithubOutput | Should -Not -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Not -Match '(?m)^count=0\r?$'
    }

    It 'Reports a valid clean scan as verified' {
        if (-not $script:PythonCommand) { if ($IsLinux) { throw 'Missing required python3 interpreter' }; Set-ItResult -Skipped -Because 'Missing required python3 interpreter'; return }
        $result = Invoke-VexDiffPythonFixture -Root $TestDrive

        $result.ExitCode | Should -Be 0
        $result.GithubOutput | Should -Match '(?m)^verified=true\r?$'
        $result.GithubOutput | Should -Match '(?m)^count=0\r?$'
    }

    It 'Reports only vulnerabilities without a terminal VEX statement' {
        if (-not $script:PythonCommand) { if ($IsLinux) { throw 'Missing required python3 interpreter' }; Set-ItResult -Skipped -Because 'Missing required python3 interpreter'; return }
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
