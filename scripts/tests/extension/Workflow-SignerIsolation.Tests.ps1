#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:AuthShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
    $script:AttestShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq', 'find', 'sha256sum')
    $script:RepositoryRoot = Get-PackagingRepositoryRoot
    $script:WorkflowDirectory = Get-PackagingWorkflowDirectory
}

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

    It 'Limits the reusable signer to the release producer on tag pushes and main recovery dispatches' {
        $callers = @(Get-ChildItem -LiteralPath $script:WorkflowDirectory -Filter '*.yml' |
            Select-String -Pattern 'uses:\s+microsoft/hve-core/\.github/workflows/extension-provenance-signer\.yml@9cbb31b7c6968ef290a7af4580ca0891c73de9dd\s+# snapshot-20261216-2\s*$')
        $callers | Should -HaveCount 1
        Split-Path -Path $callers[0].Path -Leaf | Should -BeExactly 'release-vsix-publish.yml'

        $document = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string[]]@($document['on'].Keys | Sort-Object) | Should -Be @('push', 'workflow_dispatch')
        [string[]]@($document['on']['push']['tags']) | Should -Be @('v*', 'prerelease-v*')
        [string[]]@($document['on']['workflow_dispatch']['inputs'].Keys) | Should -Be @('release-tag')
        $identity = Get-NamedJobStep -Document $document -JobName 'validate-release' `
            -StepName 'Validate tag event identity'
        [string]$identity['run'] | Should -Match "EVENT_NAME.*= 'push'.*EVENT_REF_TYPE.*= 'tag'"
        [string]$identity['run'] | Should -Match "EVENT_REF_PROTECTED.*!= 'true'"
        [string]$identity['run'] | Should -Match "EVENT_ACTOR.*EXPECTED_ACTOR"
        [string]$identity['run'] | Should -Match "EVENT_ACTOR_ID.*EXPECTED_ACTOR_ID"
        [string]$identity['run'] | Should -Match "EVENT_NAME.*= 'workflow_dispatch'"
        [string]$identity['run'] | Should -Match "EVENT_REF.*!= 'refs/heads/main'"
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

        $document['on']['workflow_call'].Contains('secrets') | Should -BeTrue
        [bool]$document['on']['workflow_call']['secrets']['RELEASE_APP_PRIVATE_KEY']['required'] |
            Should -BeTrue
        $token = Get-NamedJobStep -Document $document -JobName 'authorize' `
            -StepName 'Generate governance-read Release App token'
        $token['with'].Contains('permission-administration') | Should -BeFalse
        $token['with'].Contains('app-id') | Should -BeFalse
        [string]$token['with']['client-id'] | Should -BeExactly '${{ vars.RELEASE_APP_CLIENT_ID }}'
        [string]$token['with']['private-key'] | Should -BeExactly '${{ secrets.RELEASE_APP_PRIVATE_KEY }}'

        $authorizeText = (Get-JobStepText -Document $document -JobName 'authorize') -join "`n"
        foreach ($contract in @('hve-core-release-please\[bot\]', '254602402', 'release-tags-creation-by-release-app',
                'release-tags-immutable', 'target == "tag"', 'enforcement == "active"',
            'source_type == "Repository"', 'conditions\.ref_name\.include',
            'conditions\.ref_name\.exclude', 'rules\[\]\.type', '/releases\?per_page=100',
            '/compare/\$SOURCE_SHA\.\.\.\$BRANCH_SHA', 'Exact draft release identity',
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

    It 'Accepts the exact Release App and active tag rulesets before packaging' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset
        $result.ExitCode | Should -Be 0
        $result.Output | Should -Not -Match 'bypass list not visible'
    }

    It 'Accepts hidden bypass lists when the app reports its own bypass state' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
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

    It 'Rejects an unexpected release actor before packaging' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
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

    It 'Rejects invalid exact draft release state <Name> before packaging' -ForEach @(
        @{ Name = 'absent'; Releases = '[]' }
        @{ Name = 'duplicate'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false},{"id":202,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":false}]' }
        @{ Name = 'wrong target'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"2222222222222222222222222222222222222222","draft":true,"prerelease":false}]' }
        @{ Name = 'published'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":false,"prerelease":false}]' }
        @{ Name = 'wrong channel'; Releases = '[{"id":201,"tag_name":"v3.4.0","target_commitish":"1111111111111111111111111111111111111111","draft":true,"prerelease":true}]' }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
            -ReleaseList $Releases
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'Exact draft release identity does not match'
    }

    It 'Rejects a release commit outside the expected channel branch' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'authorize' -StepName 'Authenticate release principal and governance'
        $result = Invoke-ReleaseAuthorizationShellStep -Body ([string]$step['run']) `
            -Environment $script:AuthorizationEnvironment -RulesetList $script:RulesetList `
            -CreationRuleset $script:CreationRuleset -ImmutableRuleset $script:ImmutableRuleset `
            -CompareStatus 'diverged'
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'not contained in the expected release/stable branch'
    }

    It 'Rejects invalid governance state <Name> before packaging' -ForEach @(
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
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AuthShellEnv) { return }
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

    It 'Verifies the trusted signer event checkout before source execution' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $checkout = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Checkout code'
        $checkout['with'].Contains('ref') | Should -BeFalse
        $verify = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Verify checked-out source'
        [string]$verify['env']['EXPECTED_SOURCE'] | Should -BeExactly '${{ github.sha }}'
        [string]$verify['run'] | Should -Match 'git rev-parse HEAD'
        [string]$verify['run'] | Should -Match 'CHECKED_OUT_SOURCE.*EXPECTED_SOURCE'
        $select = Get-NamedJobStep -Document $document -JobName 'package' -StepName 'Checkout authorized release source'
        [string]$select['run'] | Should -Match 'git fetch --no-tags --depth 1 origin'
        [string]$select['run'] | Should -Match 'git checkout --detach'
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
        [string]$document['jobs']['validate-release']['outputs']['source-sha'] | Should -BeExactly '${{ steps.source.outputs.source-sha }}'
        [string[]]@($document['jobs']['extension-provenance']['needs']) | Should -Contain 'validate-release'
        [string[]]@($document['jobs']['verify-provenance']['needs']) | Should -Contain 'validate-release'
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
        @($script:ProvenanceSteps | Where-Object { $_ -match 'actions/attest@' }) | Should -HaveCount 3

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

    It 'Accepts only the exact fixed attestation input and local digests' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AttestShellEnv) { return }
        $step = Get-NamedJobStep -Document $script:ProvenanceDocument -JobName 'attest' `
            -StepName 'Validate fixed attestation input'
        $result = Invoke-AttestationInputShellStep -Body ([string]$step['run'])
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects forged attestation manifest field <Name>' -ForEach @(
        @{ Name = 'source SHA'; Mutate = { param($Manifest) $Manifest.sourceSha = '2222222222222222222222222222222222222222' } }
        @{ Name = 'release tag'; Mutate = { param($Manifest) $Manifest.releaseTag = 'v3.6.0' } }
        @{ Name = 'channel'; Mutate = { param($Manifest) $Manifest.channel = 'PreRelease' } }
        @{ Name = 'version'; Mutate = { param($Manifest) $Manifest.version = '3.6.0' } }
        @{ Name = 'basename'; Mutate = { param($Manifest) $Manifest.files[0].name = '../hve-core-3.4.0.vsix' } }
        @{ Name = 'digest'; Mutate = { param($Manifest) $Manifest.files[0].sha256 = ('a' * 64) } }
        @{ Name = 'duplicate'; Mutate = { param($Manifest) $Manifest.files[1] = $Manifest.files[0] } }
        @{ Name = 'unknown policy'; Mutate = { param($Manifest) $Manifest['unexpected'] = 'value' } }
    ) {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AttestShellEnv) { return }
        $step = Get-NamedJobStep -Document $script:ProvenanceDocument -JobName 'attest' `
            -StepName 'Validate fixed attestation input'
        $result = Invoke-AttestationInputShellStep -Body ([string]$step['run']) -ManifestMutation $Mutate
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'manifest does not match frozen attestation policy'
    }

    It 'Rejects an extra attestation input file before signing' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:AttestShellEnv) { return }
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
