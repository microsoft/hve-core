#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    Import-Module (Join-Path $PSScriptRoot '../Helpers/WorkflowShellHelpers.psm1') -Force
    Import-Module (Join-Path $PSScriptRoot 'WorkflowPackagingTestHelpers.psm1') -Force
    $script:ShellEnv = Get-WorkflowShellEnvironment -RequiredTools @('jq')
    $script:RepositoryRoot = Get-PackagingRepositoryRoot
    $script:WorkflowDirectory = Get-PackagingWorkflowDirectory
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

    It 'Validates the source ref before checkout and stages trusted tools before the source switch' {
        $document = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        $names = [string[]]@($document['jobs']['package']['steps'] | ForEach-Object { [string]$_['name'] })
        $names.IndexOf('Validate source ref') | Should -BeLessThan $names.IndexOf('Checkout code')
        $names.IndexOf('Verify checked-out source') | Should -BeLessThan $names.IndexOf('Stage trusted packaging checks')
        foreach ($trusted in @('Stage trusted packaging checks', 'Install packaging toolchain',
                'Verify packaging toolchain digest', 'Setup PowerShell modules')) {
            $names.IndexOf($trusted) | Should -BeGreaterOrEqual 0
            $names.IndexOf($trusted) | Should -BeLessThan $names.IndexOf('Checkout authorized release source')
        }
        $names.IndexOf('Checkout authorized release source') | Should -BeLessThan $names.IndexOf('Validate packaging inputs')
        $names.IndexOf('Validate packaging inputs') | Should -BeLessThan $names.IndexOf('Prepare extension resources')
    }

    It 'Accepts a source-ref equal to the run commit before checkout' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate source ref'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            EVENT_SHA        = 'abcdef1111111111111111111111111111111111'
            INPUT_SOURCE_REF = 'abcdef1111111111111111111111111111111111'
        }
        $result.ExitCode | Should -Be 0
    }

    It 'Rejects malformed source-ref <SourceRef> before checkout' -ForEach @(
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
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate source ref'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            EVENT_SHA        = 'abcdef1111111111111111111111111111111111'
            INPUT_SOURCE_REF = $SourceRef
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'source-ref'
    }

    It 'Fails a committed template version mismatch in extension-provenance-signer.yml' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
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

    It 'Fails a blank version in extension-provenance-signer.yml' {
        if (Test-SkipWorkflowShellFixture -ShellEnvironment $script:ShellEnv) { return }
        $step = Get-NamedJobStep -Document (Get-WorkflowDocument -Name 'extension-provenance-signer.yml') `
            -JobName 'package' -StepName 'Validate packaging inputs'
        $result = Invoke-WorkflowShellStep -Body ([string]$step['run']) -TemplateVersion '3.3.0' -Environment @{
            INPUT_SOURCE_REF = '1111111111111111111111111111111111111111'
            INPUT_VERSION    = ''
        }
        $result.ExitCode | Should -Not -Be 0
        $result.Output | Should -Match 'version must be canonical MAJOR.MINOR.PATCH'
    }

    It 'Passes exactly the named signer secret to the pinned recovery-capable signer' {
        $producer = Get-WorkflowDocument -Name 'release-vsix-publish.yml'
        [string[]]@($producer['jobs']['extension-provenance']['secrets'].Keys) | Should -Be @('RELEASE_APP_PRIVATE_KEY')
        [string]$producer['jobs']['extension-provenance']['with']['recovery-mode'] |
            Should -BeExactly "`${{ needs.validate-release.outputs.mode == 'recovery' }}"

        $signer = Get-WorkflowDocument -Name 'extension-provenance-signer.yml'
        [bool]$signer['on']['workflow_call']['secrets']['RELEASE_APP_PRIVATE_KEY']['required'] | Should -BeTrue
    }

    # The builder and the attest workflow must agree on one artifact name, so
    # they can never disagree about what was signed within a run.
    It 'Matches the VSIX artifact producer and consumer names' {
        $text = Get-WorkflowText -Name 'extension-provenance-signer.yml'
        @([regex]::Matches($text, 'name: extension-attestation-input')) | Should -HaveCount 2
        @([regex]::Matches($text, 'name: extension-attested')) | Should -HaveCount 1
    }
}

# The checkout action never derives its ref from caller inputs. A later guarded
# git step may fetch and select an exact authorized source after source validation.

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
        $pinMatches | Should -HaveCount 11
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
