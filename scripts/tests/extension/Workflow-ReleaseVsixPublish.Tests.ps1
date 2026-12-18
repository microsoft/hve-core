#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:DiscoveryShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
    $script:AssetShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('pwsh')
    $script:WorkflowDirectory = Get-PackagingWorkflowDirectory
}

Describe 'Sole post-tag release producer' -Tag 'Unit' {
    BeforeAll {
        $script:ReleaseProducer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        $script:ReleaseProducerText = Get-WorkflowText -Name 'release-vsix-publish.yml'
    }

    It 'Triggers for Stable and PreRelease tag pushes and main recovery dispatches with tag-scoped concurrency' {
        [string[]]@($script:ReleaseProducer['on'].Keys | Sort-Object) | Should -Be @('push', 'workflow_dispatch')
        [string[]]@($script:ReleaseProducer['on']['push']['tags']) | Should -Be @('v*', 'prerelease-v*')
        [bool]$script:ReleaseProducer['on']['workflow_dispatch']['inputs']['release-tag']['required'] | Should -BeTrue
        [string]$script:ReleaseProducer['concurrency']['group'] | Should -BeExactly 'release-vsix-${{ inputs.release-tag || github.ref_name }}'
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
        $source | Should -Match "RELEASE_MODE.*= 'push'"
        $source | Should -Match 'merge-base --is-ancestor "\$SOURCE_SHA" HEAD'
        $source | Should -Match 'source-sha=\$SOURCE_SHA'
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

    It 'Discovers the exact draft after bounded absence retries' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Classifies an exact published PreRelease without rebuilding artifacts' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery immediately on an API error' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery on a malformed API response' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery when slurped pagination returns no pages' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery when a later slurped page is malformed' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Finds an exact release on page two' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery when a tag matches multiple releases' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery when the release target differs from the tag source' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery when channel and prerelease state disagree' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Repairs and verifies a still-draft PreRelease prerelease flag' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Rejects failed still-draft PreRelease recheck <Name>' -ForEach @(
        @{ Name = 'published state'; Draft = $false; PreRelease = $true; Target = '1111111111111111111111111111111111111111' }
        @{ Name = 'prerelease state'; Draft = $true; PreRelease = $false; Target = '1111111111111111111111111111111111111111' }
        @{ Name = 'target state'; Draft = $true; PreRelease = $true; Target = '2222222222222222222222222222222222222222' }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Does not patch a published PreRelease with the wrong prerelease flag' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Does not patch a Stable draft marked as a PreRelease' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Fails release discovery after exactly twelve absent observations' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:DiscoveryShellEnv) { return }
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

    It 'Wires main recovery through the source SHA, recovery profile, and exact App draft' {
        $recoveryDraft = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'validate-release' `
            -StepName 'Authorize recovery draft'
        [string]$recoveryDraft['if'] | Should -BeExactly "`${{ steps.identity.outputs.mode == 'recovery' }}"
        [string]$recoveryDraft['run'] | Should -Match 'Recovery rebuilds only a draft release'
        [string]$recoveryDraft['run'] | Should -Match 'author\.login == "hve-core-release-please\[bot\]" and \.author\.id == 254602402'

        $verification = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'verify-provenance' `
            -StepName 'Verify build provenance'
        [string]$verification['env']['EXPECTED_PROFILE'] | Should -BeExactly '${{ needs.validate-release.outputs.mode }}'
        foreach ($name in @('EXPECTED_RECOVERY_CALLER_SHA', 'EXPECTED_VEX_SIGNER_SHA')) {
            [string]$verification['env'][$name] |
                Should -BeExactly "`${{ needs.validate-release.outputs.mode == 'recovery' && github.sha || '' }}"
        }
        [string]$verification['run'] | Should -Match '-ExpectedRecoveryCallerSha \$env:EXPECTED_RECOVERY_CALLER_SHA'
        [string]$verification['run'] | Should -Match '-ExpectedVexSignerSha \$env:EXPECTED_VEX_SIGNER_SHA'
        $script:ReleaseProducerText | Should -Not -Match 'source-ref: \$\{\{ github\.sha \}\}'
    }

    It 'Calls the consolidated authorized signer with all validated inputs' {
        $builder = $script:ReleaseProducer['jobs']['extension-provenance']
        [string[]]@($builder['needs']) | Should -Be @('validate-release')
        [string]$builder['uses'] | Should -BeExactly 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml@c9690686c886f925e614c781f5b8d1d937fb934b'
        [string]$builder['with']['source-ref'] | Should -BeExactly '${{ needs.validate-release.outputs.source-sha }}'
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
        [string]$publishedVerification['run'] | Should -Match 'ExpectedSignerSha.*c9690686c886f925e614c781f5b8d1d937fb934b'
        [string]$publishedVerification['run'] | Should -Match '-ExpectedProfile push'
        [string]$publishedVerification['env']['EXPECTED_SHA'] | Should -BeExactly '${{ steps.source.outputs.source-sha }}'
        [string]$script:ReleaseProducer['jobs']['validate-release']['permissions']['attestations'] | Should -BeExactly 'read'
    }

    It 'Executes published verification with the validated source SHA' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AssetShellEnv) { return }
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
            EXPECTED_SIGNER_SHA = 'c9690686c886f925e614c781f5b8d1d937fb934b'
            GH_TOKEN        = 'fixture-token'
            RELEASE_ID      = '123'
            RELEASE_TAG     = "v$version"
            RELEASE_VERSION = $version
            REPOSITORY      = 'microsoft/hve-core'
        }
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Match "ExpectedSourceSha $sourceSha"
        $result.Output | Should -Match 'ExpectedSignerSha c9690686c886f925e614c781f5b8d1d937fb934b'
    }

    It 'Fails published verification when the source SHA binding is absent' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AssetShellEnv) { return }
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
        $occupancy | Should -Not -Match 'GITHUB_SHA'
        $occupancyStep = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'publish-release' `
            -StepName 'Verify local artifacts and current draft occupancy'
        [string]$occupancyStep['env']['SOURCE_SHA'] |
            Should -BeExactly '${{ needs.validate-release.outputs.source-sha }}'

        $verification = Get-NamedJobStep -Document $script:ReleaseProducer -JobName 'verify-provenance' `
            -StepName 'Verify build provenance'
        [string]$verification['env']['EXPECTED_PROFILE'] | Should -BeExactly '${{ needs.validate-release.outputs.mode }}'
        [string]$verification['run'] | Should -Match '-ExpectedProfile \$env:EXPECTED_PROFILE'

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
