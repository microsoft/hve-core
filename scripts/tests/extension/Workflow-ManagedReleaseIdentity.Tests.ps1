#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:ShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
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

    It 'Rejects unsuffixed and arbitrary managed branches in <Workflow>' -ForEach @(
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
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Accepts exact current-run creation in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; Draft = $true; PreRelease = $false }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; Draft = $true; PreRelease = $false }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Accepts an exact completed rerun in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; PreRelease = $true }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; PreRelease = $false }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Finds an exact managed draft on page two' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a zero-match managed release discovery' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a duplicate managed release discovery' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a managed release whose target differs in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0' }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0' }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a published release with the wrong channel state in <Workflow>' -ForEach @(
        @{ Workflow = 'release-prerelease.yml'; Channel = 'PreRelease'; Tag = 'prerelease-v3.5.0'; PreRelease = $false }
        @{ Workflow = 'release-stable-publish.yml'; Channel = 'Stable'; Tag = 'v3.4.0'; PreRelease = $true }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a managed release with a <Name> id' -ForEach @(
        @{ Name = 'missing'; IdJson = '' }
        @{ Name = 'non-numeric'; IdJson = '"107"' }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a malformed slurped release page' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects a managed release list API error' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects tag API failures without using the tag release endpoint' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Rejects inconsistent current-run output cardinality' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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
