#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# Discovery-time state: -ForEach reads these before BeforeAll runs.
$RepoRoot = Join-Path $PSScriptRoot '../../..'
$WorkflowFiles = @(Get-ChildItem -Path (Join-Path $RepoRoot '.github/workflows') -Filter '*.yml' |
        Where-Object { $_.Name -notmatch '\.lock\.yml$' -and $_.Name -ne 'agentics-maintenance.yml' })

# Release app installation grants contents: write, pull-requests: write,
# workflows: write (for managed tag creation on release branches), and
# metadata: read. Each release job requests only the subset it uses.
$ReleaseTokenScopes = @(
    foreach ($Workflow in 'release-prerelease-prepare.yml', 'release-stable.yml') {
        @{ Workflow = $Workflow; Job = 'prepare-promotion'; Scopes = @{ 'permission-contents' = 'write' } }
        @{ Workflow = $Workflow; Job = 'open-promotion-pr'; Scopes = @{ 'permission-contents' = 'read'; 'permission-pull-requests' = 'write' } }
    }
    foreach ($Workflow in 'release-prerelease.yml', 'release-stable-publish.yml') {
        @{ Workflow = $Workflow; Job = 'sync-release-pr'; Scopes = @{ 'permission-contents' = 'write' } }
    }
)

$ReleasePleaseWorkflows = @('release-prerelease.yml', 'release-stable-publish.yml')

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop

    function Get-AppTokenStep {
        param([Parameter(Mandatory)][string]$Path)

        $document = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Yaml
        foreach ($job in $document['jobs'].GetEnumerator()) {
            foreach ($step in @($job.Value['steps'])) {
                if ($step -is [System.Collections.IDictionary] -and "$($step['uses'])" -match '^actions/create-github-app-token@') {
                    [pscustomobject]@{
                        Job  = $job.Key
                        Id   = [string]$step['id']
                        If   = [string]$step['if']
                        With = $step['with']
                    }
                }
            }
        }
    }
}

Describe 'GitHub App installation tokens' -Tag 'Unit' {
    It 'Requests explicit permissions and keeps revocation in <_.Name>' -ForEach $WorkflowFiles {
        foreach ($token in @(Get-AppTokenStep -Path $_.FullName)) {
            $permissions = @($token.With.Keys | Where-Object { $_ -like 'permission-*' })
            $permissions | Should -Not -BeNullOrEmpty -Because "job '$($token.Job)' must not inherit every installation permission"
            $token.With.Keys | Should -Not -Contain 'skip-token-revoke'
            if ($token.With.Contains('owner')) {
                $token.With.Keys | Should -Contain 'repositories' -Because "an owner without repositories grants every repository in the installation"
            }
        }
    }

    It 'Scopes the <Job> token in <Workflow> to exactly the permissions it uses' -ForEach $ReleaseTokenScopes {
        $tokens = @(Get-AppTokenStep -Path (Join-Path $RepoRoot ".github/workflows/$Workflow") | Where-Object Job -EQ $Job)
        $tokens | Should -HaveCount 1
        $actual = @{}
        foreach ($key in $tokens[0].With.Keys | Where-Object { $_ -like 'permission-*' }) { $actual[$key] = [string]$tokens[0].With[$key] }
        ($actual.Keys | Sort-Object) | Should -Be ($Scopes.Keys | Sort-Object)
        foreach ($key in $Scopes.Keys) { $actual[$key] | Should -BeExactly $Scopes[$key] }
    }

    It 'Grants permission-workflows only on managed tag creation in <_>' -ForEach $ReleasePleaseWorkflows {
        $tokens = @(Get-AppTokenStep -Path (Join-Path $RepoRoot ".github/workflows/$_") | Where-Object Job -EQ 'release-please')
        $tokens | Should -HaveCount 2

        $prToken = @($tokens | Where-Object Id -EQ 'app-token-pr')
        $prToken | Should -HaveCount 1
        $prToken[0].If | Should -Match "needs\.validate-trigger\.outputs\.mode != 'managed'"
        $prPermissions = @{}
        foreach ($key in $prToken[0].With.Keys | Where-Object { $_ -like 'permission-*' }) { $prPermissions[$key] = [string]$prToken[0].With[$key] }
        ($prPermissions.Keys | Sort-Object) | Should -Be @('permission-contents', 'permission-pull-requests')
        $prPermissions['permission-contents'] | Should -BeExactly 'write'
        $prPermissions['permission-pull-requests'] | Should -BeExactly 'write'

        $managedToken = @($tokens | Where-Object Id -EQ 'app-token-managed')
        $managedToken | Should -HaveCount 1
        $managedToken[0].If | Should -Match "needs\.validate-trigger\.outputs\.mode == 'managed'"
        $managedPermissions = @{}
        foreach ($key in $managedToken[0].With.Keys | Where-Object { $_ -like 'permission-*' }) { $managedPermissions[$key] = [string]$managedToken[0].With[$key] }
        ($managedPermissions.Keys | Sort-Object) | Should -Be @('permission-contents', 'permission-pull-requests', 'permission-workflows')
        $managedPermissions['permission-contents'] | Should -BeExactly 'write'
        $managedPermissions['permission-pull-requests'] | Should -BeExactly 'write'
        $managedPermissions['permission-workflows'] | Should -BeExactly 'write'
    }

    It 'Hands the promotion push token only to the push step in <_>' -ForEach @('release-prerelease-prepare.yml', 'release-stable.yml') {
        $document = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot ".github/workflows/$_") | ConvertFrom-Yaml
        $steps = @($document['jobs']['prepare-promotion']['steps'])
        $consumers = @($steps | Where-Object { ($_ | ConvertTo-Json -Depth 6 -Compress) -match 'steps\.app-token\.outputs\.token' } | ForEach-Object { $_['name'] })
        $consumers | Should -Be @('Push the promotion head')
        $checkout = $steps | Where-Object { $_['name'] -eq 'Checkout promotion working tree' }
        $checkout['with']['persist-credentials'] | Should -BeFalse
        $checkout['with'].Contains('token') | Should -BeFalse
    }
}

Describe 'Release app key governance' -Tag 'Unit' {
    # The key is a release-governance environment secret. The environment admits
    # only main, the release branches, and release tags, so a job reads the key
    # only when it runs on one of those refs.
    It 'Reads RELEASE_APP_PRIVATE_KEY only from release-governance in <_.Name>' -ForEach $WorkflowFiles {
        $document = Get-Content -Raw -LiteralPath $_.FullName | ConvertFrom-Yaml
        foreach ($job in $document['jobs'].GetEnumerator()) {
            if (($job.Value | ConvertTo-Json -Depth 12 -Compress) -notmatch 'secrets\.RELEASE_APP_PRIVATE_KEY') { continue }
            $environment = $job.Value['environment']
            # The signer's authorization records a deployment per signing as an
            # audit trail; every other key-reading job skips deployment records.
            if ($_.Name -eq 'extension-provenance-signer.yml' -and $job.Key -eq 'authorize') {
                [string]$environment | Should -BeExactly 'release-governance'
                continue
            }
            $environment | Should -BeOfType [System.Collections.IDictionary] -Because "job '$($job.Key)' reads the release app key"
            [string]$environment['name'] | Should -BeExactly 'release-governance'
            $environment['deployment'] | Should -BeFalse
        }
    }

    It 'Starts no key-reading workflow from a pull request event in <_.Name>' -ForEach $WorkflowFiles {
        $text = Get-Content -Raw -LiteralPath $_.FullName
        if ($text -notmatch 'secrets\.RELEASE_APP_PRIVATE_KEY') { return }
        $document = $text | ConvertFrom-Yaml
        $document['on'].Keys | Should -Not -Contain 'pull_request'
        $document['on'].Keys | Should -Not -Contain 'pull_request_target'
        $text | Should -Not -Match 'github\.event\.pull_request'
    }

    It 'Resolves the merged pull request read-only in <_>' -ForEach @('release-prerelease.yml', 'release-stable-publish.yml') {
        $document = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot ".github/workflows/$_") | ConvertFrom-Yaml
        $resolve = $document['jobs']['resolve-merge']
        $resolve.Contains('environment') | Should -BeFalse
        ($resolve['permissions'].Keys | Sort-Object) | Should -Be @('contents', 'pull-requests')
        $resolve['permissions'].Values | Should -Not -Contain 'write'
        $resolveSteps = @($resolve['steps'] | Where-Object { [string]$_['uses'] -eq '$/.github/actions/resolve-merged-pr' })
        $resolveSteps | Should -HaveCount 1
        $step = $resolveSteps[0]
        [string]$step['with']['token'] | Should -BeExactly '${{ github.token }}'
        [string]$step['with']['repository'] | Should -BeExactly '${{ github.repository }}'
        if ($_ -eq 'release-stable-publish.yml') {
            [string]$step['with']['event-sha'] | Should -BeExactly '${{ github.event_name == ''workflow_dispatch'' && inputs.expected-merge-sha || github.sha }}'
            [string]$step['with']['base-branch'] | Should -BeExactly 'release/stable'
        } else {
            [string]$step['with']['event-sha'] | Should -BeExactly '${{ github.sha }}'
            [string]$step['with']['base-branch'] | Should -BeExactly '${{ github.ref_name }}'
        }

        $action = Get-Content -Raw -LiteralPath (Join-Path $RepoRoot '.github/actions/resolve-merged-pr/action.yml') | ConvertFrom-Yaml
        $actionStep = $action['runs']['steps'][0]
        [string]$actionStep['env']['GH_TOKEN'] | Should -BeExactly '${{ inputs.token }}'
        [string]$actionStep['run'] | Should -Match 'commits/\$\{EVENT_SHA\}/pulls'
        [string]$actionStep['run'] | Should -Match '\.merge_commit_sha == \$sha and \.base\.ref == \$base'
    }
}
