#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:RepositoryRoot = Get-PackagingRepositoryRoot
}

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
        @($refs | Where-Object { $_ -notin @('HEAD_SHA', 'EVENT_SHA', 'BASELINE_SHA', 'SOURCE_SHA', 'STABLE_SHA', 'PRERELEASE_SHA') }) |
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
