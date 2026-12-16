#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

<#
.SYNOPSIS
    Pester tests for Test-SHAStaleness.ps1 functions.

.DESCRIPTION
    Tests the staleness checking functions without executing the main script.
    Uses dot-source guard pattern for function isolation.
#>

BeforeAll {
    $scriptPath = Join-Path $PSScriptRoot '../../security/Test-SHAStaleness.ps1'
    . $scriptPath
    # Re-import CIHelpers so Pester can resolve its commands for mocking;
    # the nested-module import inside SecurityHelpers shadows the standalone copy.
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1') -Force

    $mockPath = Join-Path $PSScriptRoot '../Mocks/GitMocks.psm1'
    Import-Module $mockPath -Force

    # Save environment before tests
    Save-CIEnvironment

    # Fixture paths
    $script:FixturesPath = Join-Path $PSScriptRoot '../fixtures/Security'
}

AfterAll {
    # Restore environment after tests
    Restore-CIEnvironment
}

Describe 'Test-GitHubToken' -Tag 'Unit' {
    BeforeEach {
        Initialize-MockCIEnvironment
    }

    AfterEach {
        Clear-MockCIEnvironment
    }

    Context 'No token provided' {
        It 'Returns hashtable with Valid=false when empty token provided' {
            $result = Test-GitHubToken -Token ''
            $result | Should -BeOfType [hashtable]
            $result.Valid | Should -BeFalse
        }

        It 'Returns Authenticated=false when no token provided' {
            $result = Test-GitHubToken -Token ''
            $result.Authenticated | Should -BeFalse
        }

        It 'Returns rate limit of 0 when no token provided' {
            $result = Test-GitHubToken -Token ''
            $result.RateLimit | Should -Be 0
        }
    }

    Context 'Invalid token' {
        BeforeEach {
            Mock Invoke-RestMethod -ModuleName SecurityHelpers {
                throw 'Bad credentials'
            }
        }

        It 'Returns Valid=false for invalid token' {
            $result = Test-GitHubToken -Token 'invalid-token'
            $result.Valid | Should -BeFalse
        }
    }

    Context 'Valid token' {
        BeforeEach {
            Mock Invoke-RestMethod -ModuleName SecurityHelpers {
                return @{
                    data = @{
                        viewer    = @{ login = 'testuser' }
                        rateLimit = @{ limit = 5000; remaining = 4999; resetAt = '2024-01-01T00:00:00Z' }
                    }
                }
            }
        }

        It 'Returns Valid=true for valid token' {
            $result = Test-GitHubToken -Token 'ghp_validtoken123456789'
            $result.Valid | Should -BeTrue
        }

        It 'Returns user information for valid token' {
            $result = Test-GitHubToken -Token 'ghp_validtoken123456789'
            $result.User | Should -Be 'testuser'
        }

        It 'Returns rate limit information for valid token' {
            $result = Test-GitHubToken -Token 'ghp_validtoken123456789'
            $result.RateLimit | Should -Be 5000
            $result.Remaining | Should -Be 4999
        }
    }
}

Describe 'Invoke-GitHubAPIWithRetry' -Tag 'Unit' {
    BeforeEach {
        Initialize-MockCIEnvironment
    }

    AfterEach {
        Clear-MockCIEnvironment
    }

    Context 'Successful requests' {
        It 'Returns response on first successful call' {
            Mock Invoke-RestMethod -ModuleName SecurityHelpers {
                return @{ data = 'success' }
            }

            $headers = @{ 'Authorization' = 'Bearer test' }
            $result = Invoke-GitHubAPIWithRetry -Uri 'https://api.github.com/graphql' -Method 'POST' -Headers $headers -Body '{}'
            $result.data | Should -Be 'success'
        }
    }

    Context 'Non-retryable errors' {
        It 'Returns null on non-rate-limit errors' {
            Mock Write-Error {} -ModuleName SecurityHelpers
            Mock Invoke-RestMethod -ModuleName SecurityHelpers {
                throw [System.Exception]::new('Network error')
            }

            $headers = @{ 'Authorization' = 'Bearer test' }
            $result = Invoke-GitHubAPIWithRetry -Uri 'https://api.github.com/graphql' -Method 'POST' -Headers $headers -Body '{}'
            $result | Should -BeNullOrEmpty
        }
    }
}

Describe 'Compare-ToolVersion' -Tag 'Unit' {
    Context 'Semantic version comparison' {
        It 'Returns true when latest is newer major version' {
            Compare-ToolVersion -Current '1.0.0' -Latest '2.0.0' | Should -BeTrue
        }

        It 'Returns true when latest is newer minor version' {
            Compare-ToolVersion -Current '1.0.0' -Latest '1.1.0' | Should -BeTrue
        }

        It 'Returns true when latest is newer patch version' {
            Compare-ToolVersion -Current '1.0.0' -Latest '1.0.1' | Should -BeTrue
        }

        It 'Returns false when current equals latest' {
            Compare-ToolVersion -Current '1.0.0' -Latest '1.0.0' | Should -BeFalse
        }

        It 'Returns false when current is newer than latest' {
            Compare-ToolVersion -Current '2.0.0' -Latest '1.0.0' | Should -BeFalse
        }

        It 'Handles major version differences correctly' {
            Compare-ToolVersion -Current '7.0.0' -Latest '8.0.0' | Should -BeTrue
        }

        It 'Handles minor version differences correctly' {
            Compare-ToolVersion -Current '8.17.0' -Latest '8.18.0' | Should -BeTrue
        }

        It 'Handles patch version differences correctly' {
            Compare-ToolVersion -Current '8.18.1' -Latest '8.18.2' | Should -BeTrue
        }
    }

    Context 'Version with v prefix' {
        It 'Handles v-prefixed versions' {
            Compare-ToolVersion -Current 'v1.0.0' -Latest 'v2.0.0' | Should -BeTrue
        }

        It 'Handles mixed v-prefix versions' {
            Compare-ToolVersion -Current '1.0.0' -Latest 'v2.0.0' | Should -BeTrue
        }

        It 'Returns false for equal v-prefixed versions' {
            Compare-ToolVersion -Current 'v1.0.0' -Latest 'v1.0.0' | Should -BeFalse
        }
    }

    Context 'Pre-release versions' {
        It 'Strips pre-release metadata for comparison' {
            Compare-ToolVersion -Current '1.0.0-alpha' -Latest '1.0.0' | Should -BeFalse
        }

        It 'Handles build metadata' {
            Compare-ToolVersion -Current '1.0.0+build123' -Latest '2.0.0' | Should -BeTrue
        }
    }
}

Describe 'Get-ToolStaleness' -Tag 'Integration', 'RequiresNetwork' {
    Context 'With mock manifest' {
        BeforeEach {
            # Create a temporary manifest file
            $script:TempManifest = Join-Path $TestDrive 'tool-checksums.json'
            $manifestContent = @{
                tools = @(
                    @{
                        name    = 'test-tool'
                        repo    = 'test-org/test-repo'
                        version = '1.0.0'
                        sha256  = 'abc123'
                        notes   = 'Test tool'
                    }
                )
            } | ConvertTo-Json -Depth 10
            Set-Content -Path $script:TempManifest -Value $manifestContent
        }

        It 'Returns results array' -Skip:$true {
            # Skip by default - requires actual GitHub API access
            $result = Get-ToolStaleness -ManifestPath $script:TempManifest
            $result | Should -BeOfType [System.Object[]]
        }
    }

    Context 'Missing manifest' {
        It 'Handles missing manifest gracefully' {
            $result = Get-ToolStaleness -ManifestPath 'TestDrive:/nonexistent/manifest.json' -WarningAction SilentlyContinue
            $result | Should -BeNullOrEmpty
        }
    }
}

Describe 'Get-ToolLatestVersion' -Tag 'Unit' {
    BeforeAll {
        $script:GitHubHeaders = @{ Accept = 'application/vnd.github+json'; Authorization = 'token-value' }
    }

    It 'reads the latest GitHub release and strips a v prefix' {
        Mock Invoke-GitHubAPIWithRetry { [pscustomobject]@{ tag_name = 'v1.31.0' } }
        Get-ToolLatestVersion -Tool ([pscustomobject]@{ repo = 'zizmorcore/zizmor' }) -GitHubHeaders $script:GitHubHeaders | Should -Be '1.31.0'
        Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/repos/zizmorcore/zizmor/releases/latest' -and $Headers.Authorization }
    }

    It 'reads PyPI without sending the GitHub token' {
        Mock Invoke-GitHubAPIWithRetry { [pscustomobject]@{ info = [pscustomobject]@{ version = '1.9.0' } } }
        Get-ToolLatestVersion -Tool ([pscustomobject]@{ registry = 'pypi'; package = 'pip-audit' }) -GitHubHeaders $script:GitHubHeaders | Should -Be '1.9.0'
        Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -eq 'https://pypi.org/pypi/pip-audit/json' -and -not $Headers.ContainsKey('Authorization') }
    }

    It 'reads the VS Code update service without sending the GitHub token' {
        Mock Invoke-GitHubAPIWithRetry { [pscustomobject]@{ productVersion = '1.140.0' } }
        Get-ToolLatestVersion -Tool ([pscustomobject]@{ registry = 'vscode-update' }) -GitHubHeaders $script:GitHubHeaders | Should -Be '1.140.0'
        Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like 'https://update.code.visualstudio.com/*' -and -not $Headers.ContainsKey('Authorization') }
    }

    It 'returns null when the registry does not respond' {
        Mock Invoke-GitHubAPIWithRetry { $null }
        Get-ToolLatestVersion -Tool ([pscustomobject]@{ repo = 'o/r' }) -GitHubHeaders $script:GitHubHeaders | Should -BeNullOrEmpty
    }
}

Describe 'Get-RuntimeStaleness' -Tag 'Unit' {
    BeforeAll {
        function script:New-RuntimeRepo {
            param([string]$Node = '24.20.0', [string]$Python = '3.12.14', [string[]]$Labels = @('ubuntu-24.04', 'ubuntu-24.04-firewall'))
            $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
            New-Item -ItemType Directory -Path (Join-Path $root '.github/workflows') -Force | Out-Null
            if ($Node) { Set-Content -LiteralPath (Join-Path $root '.node-version') -Value $Node }
            if ($Python) { Set-Content -LiteralPath (Join-Path $root '.python-version') -Value $Python }
            $jobs = (0..($Labels.Count - 1) | ForEach-Object { "  j${_}:`n    runs-on: $($Labels[$_])" }) -join "`n"
            Set-Content -LiteralPath (Join-Path $root '.github/workflows/ci.yml') -Value "jobs:`n$jobs"
            return $root
        }
    }

    BeforeEach {
        Mock Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -eq 'https://nodejs.org/dist/index.json' } {
            @([pscustomobject]@{ version = 'v25.1.0' }, [pscustomobject]@{ version = 'v24.21.0' }, [pscustomobject]@{ version = 'v24.20.0' })
        }
        Mock Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like 'https://raw.githubusercontent.com/actions/python-versions/*' } {
            @([pscustomobject]@{ version = '3.13.16'; stable = $true }, [pscustomobject]@{ version = '3.12.16rc1'; stable = $false }, [pscustomobject]@{ version = '3.12.15'; stable = $true })
        }
        Mock Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/repos/actions/runner-images/contents/images/ubuntu' } {
            @('Ubuntu2204-Readme.md', 'Ubuntu2404-Arm64-Readme.md', 'Ubuntu2404-Readme.md', 'Ubuntu2604-Readme.md', 'scripts') | ForEach-Object { [pscustomobject]@{ name = $_ } }
        }
    }

    It 'compares each runtime with the newest stable release on its own line' {
        $results = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo) -GitHubToken 'token-value'
        $node = $results | Where-Object Runtime -EQ 'node'
        $node.LatestVersion | Should -Be '24.21.0'
        $node.IsStale | Should -BeTrue
        $python = $results | Where-Object Runtime -EQ 'python'
        $python.LatestVersion | Should -Be '3.12.15'
        $python.IsStale | Should -BeTrue
    }

    It 'reports current runtimes as not stale' {
        $results = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo -Node '24.21.0' -Python '3.12.15')
        ($results | Where-Object Runtime -In 'node', 'python').IsStale | Should -Not -Contain $true
    }

    It 'compares the newest dated runner label with the newest published Ubuntu image' {
        $result = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo -Labels @('ubuntu-22.04', 'ubuntu-24.04-arm', 'ubuntu-latest')) | Where-Object Runtime -EQ 'ubuntu-runner-image'
        $result.CurrentVersion | Should -Be '24.04'
        $result.LatestVersion | Should -Be '26.04'
        $result.IsStale | Should -BeTrue
    }

    It 'sends the GitHub token only to the GitHub API' {
        $null = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo) -GitHubToken 'token-value'
        Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/repos/actions/runner-images/*' -and $Headers.Authorization } -Times 1
        Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -notlike '*/repos/*' -and $Headers.ContainsKey('Authorization') } -Times 0
    }

    It 'reports an error for a missing or malformed version file' {
        $results = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo -Node '' -Python '3.12') -WarningAction SilentlyContinue
        ($results | Where-Object Runtime -EQ 'node').Error | Should -Match 'no X.Y.Z version'
        ($results | Where-Object Runtime -EQ 'python').Error | Should -Match 'no X.Y.Z version'
        @($results | Where-Object { $_.Runtime -in 'node', 'python' -and $null -ne $_.IsStale }) | Should -HaveCount 0
    }

    It 'skips the runner image when no workflow uses a dated label' {
        $results = Get-RuntimeStaleness -RepoRoot (New-RuntimeRepo -Labels @('ubuntu-latest'))
        $results.Runtime | Should -Not -Contain 'ubuntu-runner-image'
    }
}

Describe 'Repository tool manifest' -Tag 'Unit' {
    It 'gives every tool a name, repo, version, and verification' {
        $manifest = Get-Content -Raw (Join-Path $PSScriptRoot '../../security/tool-checksums.json') | ConvertFrom-Json
        foreach ($tool in $manifest.tools) {
            $tool.name | Should -Not -BeNullOrEmpty
            $tool.repo | Should -Match '^[^/]+/[^/]+$'
            $tool.version | Should -Not -BeNullOrEmpty
            $tool.verification | Should -Not -BeNullOrEmpty
        }
    }
}

Describe 'Get-PSModuleStaleness' -Tag 'Unit' {
    Context 'With mock manifest and mocked PSGallery' {
        BeforeEach {
            $script:TempManifest = Join-Path $TestDrive 'tool-checksums.json'
            $manifestContent = @{
                psModules = @(
                    @{ name = 'PowerShell-Yaml'; version = '0.4.7'; notes = 'YAML parser' }
                    @{ name = 'Pester'; version = '5.7.1'; notes = 'Test framework' }
                )
            } | ConvertTo-Json -Depth 10
            Set-Content -Path $script:TempManifest -Value $manifestContent

            Mock Invoke-RestMethod {
                if ($Uri -match "Id eq '([^']+)'") {
                    $name = $Matches[1]
                    $latest = switch ($name) {
                        'PowerShell-Yaml' { '0.4.12' }
                        'Pester'          { '5.7.1' }
                        default           { '0.0.0' }
                    }
                    return @{ properties = @{ Version = $latest } }
                }
                return @{}
            }
        }

        It 'Returns one result per pinned module' {
            $result = @(Get-PSModuleStaleness -ManifestPath $script:TempManifest)
            $result.Count | Should -Be 2
        }

        It 'Flags modules with newer versions as stale' {
            $result = @(Get-PSModuleStaleness -ManifestPath $script:TempManifest)
            $yaml = $result | Where-Object { $_.Module -eq 'PowerShell-Yaml' }
            $yaml.IsStale | Should -BeTrue
            $yaml.LatestVersion | Should -Be '0.4.12'
        }

        It 'Marks modules at the latest version as not stale' {
            $result = @(Get-PSModuleStaleness -ManifestPath $script:TempManifest)
            $pester = $result | Where-Object { $_.Module -eq 'Pester' }
            $pester.IsStale | Should -BeFalse
        }

        It 'Captures errors when PSGallery throws' {
            Mock Invoke-RestMethod { throw 'network down' }
            $result = @(Get-PSModuleStaleness -ManifestPath $script:TempManifest -WarningAction SilentlyContinue)
            $result[0].Error | Should -Match 'network down'
            $result[0].LatestVersion | Should -BeNullOrEmpty
        }
    }

    Context 'Manifest without psModules' {
        It 'Returns empty when psModules array is absent' {
            $manifestPath = Join-Path $TestDrive 'tools-only.json'
            @{ tools = @() } | ConvertTo-Json | Set-Content -Path $manifestPath
            $result = Get-PSModuleStaleness -ManifestPath $manifestPath
            $result | Should -BeNullOrEmpty
        }
    }

    Context 'Missing manifest' {
        It 'Handles missing manifest gracefully' {
            $result = Get-PSModuleStaleness -ManifestPath 'TestDrive:/nonexistent/manifest.json' -WarningAction SilentlyContinue
            $result | Should -BeNullOrEmpty
        }
    }

    Context 'With malformed psModules entries' {
        It 'Reports missing name field without throwing' {
            $manifestPath = Join-Path $TestDrive 'malformed-name.json'
            @{ psModules = @(@{ version = '1.0.0'; notes = 'missing name' }) } |
                ConvertTo-Json -Depth 10 | Set-Content -Path $manifestPath
            $result = @(Get-PSModuleStaleness -ManifestPath $manifestPath -WarningAction SilentlyContinue)
            $result[0].Module  | Should -Be '<unnamed>'
            $result[0].IsStale | Should -BeNullOrEmpty
            $result[0].Error   | Should -Match 'name'
        }

        It 'Reports missing version field without throwing' {
            $manifestPath = Join-Path $TestDrive 'malformed-ver.json'
            @{ psModules = @(@{ name = 'SomeModule'; notes = 'missing version' }) } |
                ConvertTo-Json -Depth 10 | Set-Content -Path $manifestPath
            $result = @(Get-PSModuleStaleness -ManifestPath $manifestPath -WarningAction SilentlyContinue)
            $result[0].Module  | Should -Be 'SomeModule'
            $result[0].IsStale | Should -BeNullOrEmpty
            $result[0].Error   | Should -Match 'version'
        }
    }
}

Describe 'Main Script Execution' {
    BeforeAll {
        Mock Write-Warning {}
        # The script reads the repository manifest; count the tools it checks through GitHub Releases.
        $script:GitHubToolCount = @((Get-Content -Raw (Join-Path $PSScriptRoot '../../security/tool-checksums.json') | ConvertFrom-Json).tools | Where-Object { -not $_.registry }).Count

        # Create test repo structure (script expects .github/workflows from current directory)
        $script:TestRepo = Join-Path $TestDrive 'test-repo'
        $script:WorkflowDir = Join-Path $script:TestRepo '.github' 'workflows'
        New-Item -ItemType Directory -Path $script:WorkflowDir -Force | Out-Null
        
        # Create logs directory
        $logsDir = Join-Path $script:TestRepo 'logs'
        New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
        
        # Create test manifest in scripts/security location
        $manifestDir = Join-Path $script:TestRepo 'scripts' 'security'
        New-Item -ItemType Directory -Path $manifestDir -Force | Out-Null
        $script:ManifestPath = Join-Path $manifestDir 'tool-checksums.json'
        @{
            tools = @(
                @{
                    name    = 'pwsh'
                    repo    = 'PowerShell/PowerShell'
                    version = '7.4.0'
                    sha256  = 'test-sha'
                    notes   = 'PowerShell'
                }
            )
            psModules = @(
                @{ name = 'Pester'; version = '5.7.1'; notes = 'Test framework' }
            )
        } | ConvertTo-Json -Depth 10 | Set-Content -Path $script:ManifestPath
        
        # Save current directory
        $script:OriginalLocation = Get-Location
        
        # Script-scope safety-net mock -- no direct Invoke-RestMethod calls remain in Test-SHAStaleness.ps1
        # after consolidation; all REST calls route through SecurityHelpers via Invoke-GitHubAPIWithRetry.
        Mock Invoke-RestMethod {
            if ($Uri -like '*/releases/latest') {
                $repoName = ($Uri -split '/')[-3]
                return @{
                    tag_name = switch ($repoName) {
                        'gitleaks'   { 'v8.30.0' }
                        'cosign'     { 'v3.0.5' }
                        default      { 'v0.0.1' }
                    }
                    published_at = (Get-Date).AddMonths(-1).ToString('o')
                }
            }
            elseif ($Uri -match "Id eq '([^']+)'") {
                # PowerShell Gallery OData lookup for pinned modules. Per-module versions
                # matching the manifest pins so module checks do not produce false stale entries.
                $modName = $Matches[1]
                $modVersion = switch ($modName) {
                    'PowerShell-Yaml'  { '0.4.7' }
                    'Pester'           { '5.7.1' }
                    'PSScriptAnalyzer' { '1.25.0' }
                    default            { '0.0.0' }
                }
                return @{ properties = @{ Version = $modVersion } }
            }
            elseif ($Uri -like '*/repos/*/branches/*') {
                return @{ commit = @{ sha = '9999999999999999999999999999999999999999' } }
            }
            elseif ($Uri -like '*/repos/*/commits/*') {
                return @{ commit = @{ author = @{ date = (Get-Date).AddDays(-60).ToString('o') } } }
            }
            elseif ($Uri -like '*/repos/*') {
                return @{ default_branch = 'main' }
            }
            return @{}
        }

        # Module-scope mock intercepts Invoke-RestMethod calls made inside SecurityHelpers
        # (Test-GitHubToken and Invoke-GitHubAPIWithRetry both call Invoke-RestMethod internally).
        # Uses aliased GraphQL response structure matching the script's batch queries.
        Mock Invoke-RestMethod -ModuleName SecurityHelpers {
            if ($Uri -like '*graphql*') {
                if ($Body -match 'viewer') {
                    # Test-GitHubToken validation query
                    return @{
                        data = @{
                            viewer    = @{ login = 'testuser' }
                            rateLimit = @{ remaining = 5000; limit = 5000; resetAt = (Get-Date).AddHours(1).ToString('o') }
                        }
                    }
                }
                elseif ($Body -match 'defaultBranchRef') {
                    # Repo batch query -- aliased structure (repo0, repo1, ...)
                    return @{
                        data = @{
                            rateLimit = @{ remaining = 5000; limit = 5000; used = 1; resetAt = (Get-Date).AddHours(1).ToString('o') }
                            repo0     = @{ name = 'checkout'; defaultBranchRef = @{ target = @{ oid = '9999999999999999999999999999999999999999'; committedDate = (Get-Date).ToString('o') } } }
                            repo1     = @{ name = 'setup-node'; defaultBranchRef = @{ target = @{ oid = '8888888888888888888888888888888888888888'; committedDate = (Get-Date).ToString('o') } } }
                        }
                    }
                }
                else {
                    # Commit batch query -- PSCustomObject required for PSObject.Properties iteration
                    return [PSCustomObject]@{
                        data = [PSCustomObject]@{
                            rateLimit = [PSCustomObject]@{ remaining = 5000; cost = 1 }
                            commit0   = [PSCustomObject]@{ object = [PSCustomObject]@{ oid = '8e5e7e5ab8b370d6c329ec480221332ada57f0ab'; committedDate = (Get-Date).AddDays(-60).ToString('o') } }
                            commit1   = [PSCustomObject]@{ object = [PSCustomObject]@{ oid = '64ed1c7eab4cce3362f8c340dee64e5eaeef8f7c'; committedDate = (Get-Date).AddDays(-45).ToString('o') } }
                        }
                    }
                }
            }
            elseif ($Uri -like 'https://pypi.org/*') { return @{ info = @{ version = '0.0.1' } } }
            elseif ($Uri -like 'https://update.code.visualstudio.com/*') { return @{ productVersion = '0.0.1' } }
            elseif ($Uri -like '*/releases/latest') {
                $repoName = ($Uri -split '/')[-3]
                return @{
                    tag_name = switch ($repoName) {
                        'gitleaks'   { 'v8.30.0' }
                        'cosign'     { 'v3.0.5' }
                        default      { 'v0.0.1' }
                    }
                    published_at = (Get-Date).AddMonths(-1).ToString('o')
                }
            }
            return @{}
        }

        # Script-scope mock for Invoke-GitHubAPIWithRetry -- prevents real HTTP calls
        # when Import-Module -Force in the production script resets module-scope mocks.
        Mock Invoke-GitHubAPIWithRetry {
            if ($Uri -like '*graphql*') {
                if ($Body -match 'viewer') {
                    return @{
                        data = @{
                            viewer    = @{ login = 'testuser' }
                            rateLimit = @{ remaining = 5000; limit = 5000; resetAt = (Get-Date).AddHours(1).ToString('o') }
                        }
                    }
                }
                elseif ($Body -match 'defaultBranchRef') {
                    return @{
                        data = @{
                            rateLimit = @{ remaining = 5000; limit = 5000; used = 1; resetAt = (Get-Date).AddHours(1).ToString('o') }
                            repo0     = @{ name = 'checkout'; defaultBranchRef = @{ target = @{ oid = '9999999999999999999999999999999999999999'; committedDate = (Get-Date).ToString('o') } } }
                            repo1     = @{ name = 'setup-node'; defaultBranchRef = @{ target = @{ oid = '8888888888888888888888888888888888888888'; committedDate = (Get-Date).ToString('o') } } }
                        }
                    }
                }
                else {
                    return [PSCustomObject]@{
                        data = [PSCustomObject]@{
                            rateLimit = [PSCustomObject]@{ remaining = 5000; cost = 1 }
                            commit0   = [PSCustomObject]@{ object = [PSCustomObject]@{ oid = '8e5e7e5ab8b370d6c329ec480221332ada57f0ab'; committedDate = (Get-Date).AddDays(-60).ToString('o') } }
                            commit1   = [PSCustomObject]@{ object = [PSCustomObject]@{ oid = '64ed1c7eab4cce3362f8c340dee64e5eaeef8f7c'; committedDate = (Get-Date).AddDays(-45).ToString('o') } }
                        }
                    }
                }
            }
            elseif ($Uri -like 'https://pypi.org/*') { return @{ info = @{ version = '0.0.1' } } }
            elseif ($Uri -like 'https://update.code.visualstudio.com/*') { return @{ productVersion = '0.0.1' } }
            elseif ($Uri -like '*/releases/latest') {
                $repoName = ($Uri -split '/')[-3]
                return @{
                    tag_name = switch ($repoName) {
                        'gitleaks'   { 'v8.30.0' }
                        'cosign'     { 'v3.0.5' }
                        default      { 'v0.0.1' }
                    }
                    published_at = (Get-Date).AddMonths(-1).ToString('o')
                }
            }
            return @{}
        }
    }
    
    AfterAll {
        # Restore original directory
        Set-Location $script:OriginalLocation
    }

    Context 'Array coercion in main execution block' {
        BeforeEach {
            # Create workflow with SHA-pinned action
            $workflowContent = @'
name: Test
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@8e5e7e5ab8b370d6c329ec480221332ada57f0ab
'@
            Set-Content -Path (Join-Path $script:WorkflowDir 'test.yml') -Value $workflowContent
            
            # Change to test repo directory
            Set-Location $script:TestRepo
        }
        
        AfterEach {
            # Return to original location
            Set-Location $script:OriginalLocation
        }

        It 'Executes array coercion when processing action repos' {
            # This test executes the main script block which includes:
            # - @($allActionRepos).Count checks (lines 532, 537)
            # - @($Dependencies).Count checks throughout result formatting
            
            $jsonPath = Join-Path $script:TestRepo 'logs' 'test-output.json'
            & $scriptPath -OutputFormat 'json' -OutputPath $jsonPath *>&1 | Out-Null
            
            # Validate JSON structure was created with array coercion
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            
            # Verify array coercion created proper structure
            $result.PSObject.Properties.Name | Should -Contain 'TotalStaleItems'
            # JSON deserialization creates Int64 (long) not Int32
            $result.TotalStaleItems | Should -BeOfType [long]
            $result.PSObject.Properties.Name | Should -Contain 'Dependencies'
            # Dependencies should be array (even if empty)
            , $result.Dependencies | Should -BeOfType [System.Object[]]

            # Verify mock API calls: 2 GraphQL batches (repos + commits) + 2 tool release checks
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*graphql*' } -Times 2 -Exactly
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/releases/latest' } -Times $script:GitHubToolCount -Exactly
        }

        It 'Processes stale dependencies with array count operations' {
            # Create multiple workflows to trigger grouping logic
            for ($i = 1; $i -le 3; $i++) {
                $workflowContent = @"
name: Test$i
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@8e5e7e5ab8b370d6c329ec480221332ada57f0ab
      - uses: actions/setup-node@64ed1c7eab4cce3362f8c340dee64e5eaeef8f7c
"@
                Set-Content -Path (Join-Path $script:WorkflowDir "test$i.yml") -Value $workflowContent
            }

            # This executes lines that group and count dependencies:
            # - @($Dependencies | Group-Object Type) (line 753)
            # - @($type.Group | Where-Object...).Count in summary building
            
            $jsonPath = Join-Path $script:TestRepo 'logs' 'grouped-test.json'
            & $scriptPath -OutputFormat 'json' -OutputPath $jsonPath *>&1 | Out-Null
            
            # Validate grouping and counting worked
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            
            # Should have processed multiple action repos (array coercion on line 532)
            $result.TotalStaleItems | Should -BeOfType [long]
            $result.TotalStaleItems | Should -Be 2
            
            # Log file should contain evidence of array counting
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            Test-Path $logPath | Should -BeTrue
            $logContent = Get-Content $logPath -Raw
            # Should log count of repos found (uses @($allActionRepos).Count)
            $logContent | Should -Match 'unique repositories.*SHA-pinned actions'
        }

        It 'Handles tool staleness checking with array coercion' {
            # This executes tool checking code:
            # - @($toolResults).Count (line 895)
            # - @($staleTools).Count (line 897-898)
            # - @($errorTools).Count (line 921-922)
            
            $jsonPath = Join-Path $script:TestRepo 'logs' 'tool-check.json'
            & $scriptPath -OutputPath $jsonPath -OutputFormat 'json' *>&1 | Out-Null
            
            # Validate tool processing used array coercion
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            
            # Result should have TotalStaleItems even if zero (proves @($toolResults).Count worked)
            $result.PSObject.Properties.Name | Should -Contain 'TotalStaleItems'
            
            # Check log for tool checking evidence
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            $logContent = Get-Content $logPath -Raw
            $logContent | Should -Match 'Checking tool staleness'

            # Verify API calls: 2 GraphQL batches + 2 tool release checks
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*graphql*' } -Times 2 -Exactly
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/releases/latest' } -Times $script:GitHubToolCount -Exactly
        }

        It 'Executes result formatting with array operations' {
            # This triggers formatting code with array coercion:
            # - @($Dependencies).Count in various output formats (lines 706, 721, 731, 742, 747, 752)
            # - TotalStaleItems = @($Dependencies).Count (line 676)
            
            $jsonPath = Join-Path $script:TestRepo 'logs' 'format-test.json'
            & $scriptPath -OutputFormat 'json' -OutputPath $jsonPath *>&1 | Out-Null
            
            # Validate JSON output format uses array coercion correctly
            Test-Path $jsonPath | Should -BeTrue
            $jsonResult = Get-Content $jsonPath | ConvertFrom-Json
            
            # Verify required fields from array operations
            $jsonResult.PSObject.Properties.Name | Should -Contain 'TotalStaleItems'
            $jsonResult.PSObject.Properties.Name | Should -Contain 'Dependencies'
            $jsonResult.PSObject.Properties.Name | Should -Contain 'Timestamp'
            
            # TotalStaleItems should be numeric from @($Dependencies).Count
            $jsonResult.TotalStaleItems | Should -BeOfType [long]
            $jsonResult.TotalStaleItems | Should -Be 2
            
            # Test Summary format exercises array coercion (@($Dependencies).Count)  
            # The key is that it executes the @($Dependencies).Count operations
            $summaryOutput = & $scriptPath -OutputFormat 'Summary' 2>&1 | Out-String
            $summaryOutput | Should -Match "(Total stale dependencies:|No stale dependencies detected)"
        }
    }

    Context 'CI environment integration' {
        BeforeEach {
            # Save original environment
            $script:OriginalGHA = $env:GITHUB_ACTIONS
            $script:OriginalADO = $env:TF_BUILD
            $script:OriginalGHOutput = $env:GITHUB_OUTPUT
            
            # Create test workflow
            $workflowContent = @'
name: CI Test
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@8e5e7e5ab8b370d6c329ec480221332ada57f0ab
'@
            Set-Content -Path (Join-Path $script:WorkflowDir 'ci.yml') -Value $workflowContent
            
            # Change to test repo
            Set-Location $script:TestRepo
        }

        AfterEach {
            $env:GITHUB_ACTIONS = $script:OriginalGHA
            $env:TF_BUILD = $script:OriginalADO
            $env:GITHUB_OUTPUT = $script:OriginalGHOutput
            Set-Location $script:OriginalLocation
        }

        It 'Executes GitHub Actions output formatting with array coercion' {
            $env:GITHUB_ACTIONS = 'true'
            $outputFile = Join-Path $script:TestRepo 'github-output.txt'
            $env:GITHUB_OUTPUT = $outputFile
            
            # This triggers GitHub Actions specific formatting (lines 706-715)
            # which includes @($Dependencies).Count checks
            
            & $scriptPath -OutputFormat 'github' *>&1 | Out-Null
            
            # GitHub Actions format writes to GITHUB_OUTPUT, verify it was created
            if ($outputFile -and (Test-Path $outputFile)) {
                # Output file should have workflow command format
                $content = Get-Content $outputFile -Raw
                $content | Should -Not -BeNullOrEmpty
            }
            
            # Verify log shows proper array counting
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            $logContent = Get-Content $logPath -Raw
            # Should mention "stale dependencies found" with count (uses @($Dependencies).Count)
            $logContent | Should -Match 'Stale dependencies found: \d+'
        }

        It 'Executes Azure DevOps output formatting with array coercion' {
            $env:TF_BUILD = 'true'
            
            # This triggers ADO specific formatting (lines 721-729)
            # which includes @($Dependencies).Count checks
            
            & $scriptPath -OutputFormat 'azdo' *>&1 | Out-Null
            
            # Azure DevOps format includes task.logissue commands
            # Validates that @($Dependencies).Count was evaluated
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            $logContent = Get-Content $logPath -Raw
            $logContent | Should -Match 'Stale dependencies found: \d+'
        }

        It 'Executes console output formatting with array coercion' {
            # No CI environment - uses console output (lines 731-755)
            # Includes @($Dependencies).Count and grouping operations
            
            # Console format doesn't create output file unless -OutputPath specified
            & $scriptPath -OutputFormat 'console' *>&1 | Out-Null
            
            # Verify log contains array coercion evidence
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            Test-Path $logPath | Should -BeTrue
            $logContent = Get-Content $logPath -Raw
            # Should have processed and counted (uses @($Dependencies).Count)
            $logContent | Should -Match 'SHA staleness monitoring completed'
            $logContent | Should -Match 'Stale dependencies found: \d+'
        }
    }

    Context 'Empty and edge case scenarios' {
        BeforeEach {
            Set-Location $script:TestRepo
        }
        
        AfterEach {
            Set-Location $script:OriginalLocation
        }
        
        It 'Handles empty workflow directory with array coercion' {
            # Remove all workflow files
            Get-ChildItem $script:WorkflowDir -Filter "*.yml" | Remove-Item -Force
            
            # This should execute array coercion on empty collections
            # Testing @($allActionRepos).Count -eq 0 branch (line 532)
            
            $jsonPath = Join-Path $script:TestRepo 'logs' 'empty-test.json'
            & $scriptPath -OutputFormat 'json' -OutputPath $jsonPath *>&1 | Out-Null
            
            # Validate empty array handling
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            
            # Should show 0 items (proves @($allActionRepos).Count -eq 0 worked)
            $result.TotalStaleItems | Should -Be 0
            
            # Log should indicate no SHA-pinned actions found
            $logPath = Join-Path $script:TestRepo 'logs' 'sha-staleness-monitoring.log'
            $logContent = Get-Content $logPath -Raw
            $logContent | Should -Match 'No SHA-pinned.*found|No stale dependencies'

            # No actions found so no GraphQL calls, but tool staleness still runs
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*graphql*' } -Times 0 -Exactly
            Should -Invoke Invoke-GitHubAPIWithRetry -ParameterFilter { $Uri -like '*/releases/latest' } -Times $script:GitHubToolCount -Exactly
        }

        It 'Processes single stale dependency with array coercion' {
            # Create single workflow
            $singleWorkflow = @'
name: Single
on: push
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@8e5e7e5ab8b370d6c329ec480221332ada57f0ab
'@
            Set-Content -Path (Join-Path $script:WorkflowDir 'single.yml') -Value $singleWorkflow
            
            # Script-scope safety-net mock -- REST fallback calls now route through SecurityHelpers.
            Mock Invoke-RestMethod {
                if ($Uri -like '*/repos/*/branches/*') {
                    return @{ commit = @{ sha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' } }
                }
                elseif ($Uri -like '*/repos/*/commits/*') {
                    return @{ commit = @{ author = @{ date = (Get-Date).AddMonths(-6).ToString('o') } } }
                }
                elseif ($Uri -like '*/repos/*') {
                    return @{ default_branch = 'main' }
                }
                return @{}
            }

            # Module-scope mock for Invoke-RestMethod calls inside SecurityHelpers.
            # Uses aliased GraphQL response structure matching the script's batch queries.
            Mock Invoke-RestMethod -ModuleName SecurityHelpers {
                if ($Uri -like '*graphql*') {
                    if ($Body -match 'viewer') {
                        return @{
                            data = @{
                                viewer    = @{ login = 'testuser' }
                                rateLimit = @{ remaining = 5000; limit = 5000; resetAt = (Get-Date).AddHours(1).ToString('o') }
                            }
                        }
                    }
                    elseif ($Body -match 'defaultBranchRef') {
                        # Single repo -- latest SHA differs from pinned SHA to trigger stale detection
                        return @{
                            data = @{
                                rateLimit = @{ remaining = 5000; limit = 5000; used = 1; resetAt = (Get-Date).AddHours(1).ToString('o') }
                                repo0     = @{ name = 'checkout'; defaultBranchRef = @{ target = @{ oid = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'; committedDate = (Get-Date).ToString('o') } } }
                            }
                        }
                    }
                    else {
                        # Commit batch -- PSCustomObject required for PSObject.Properties iteration
                        return [PSCustomObject]@{
                            data = [PSCustomObject]@{
                                rateLimit = [PSCustomObject]@{ remaining = 5000; cost = 1 }
                                commit0   = [PSCustomObject]@{ object = [PSCustomObject]@{ oid = '8e5e7e5ab8b370d6c329ec480221332ada57f0ab'; committedDate = (Get-Date).AddMonths(-6).ToString('o') } }
                            }
                        }
                    }
                }
                return @{}
            }
            
            # Single item return should be coerced to array, also tests stale detection
            $jsonPath = Join-Path $script:TestRepo 'logs' 'single-test.json'
            & $scriptPath -OutputFormat 'json' -OutputPath $jsonPath *>&1 | Out-Null
            
            # Validate single item is properly handled as array
            Test-Path $jsonPath | Should -BeTrue
            $result = Get-Content $jsonPath | ConvertFrom-Json
            
            # Single dependency should still produce numeric count (not $null)
            $result.TotalStaleItems | Should -BeOfType [long]
            $result.TotalStaleItems | Should -Be 1
            # Dependencies array should exist
            $result.PSObject.Properties.Name | Should -Contain 'Dependencies'
            $result.Dependencies | Should -Not -BeNullOrEmpty
            $result.Dependencies[0].PSObject.Properties.Name | Should -Contain 'Type'
        }
    }
}

Describe 'Get-BulkGitHubActionsStaleness' -Tag 'Unit' {
    BeforeAll {
        Save-CIEnvironment
    }
    AfterAll {
        Restore-CIEnvironment
    }

    Context 'Token resolution' {
        BeforeEach {
            $env:GITHUB_TOKEN = ''
            $env:SYSTEM_ACCESSTOKEN = ''
            $env:GH_TOKEN = ''
            $env:BUILD_REPOSITORY_PROVIDER = ''
        }

        It 'Uses GITHUB_TOKEN when available' {
            $env:GITHUB_TOKEN = 'ghp_test_token_123'
            Mock Test-GitHubToken { return @{ Valid = $true; Authenticated = $true; RateLimit = @{ remaining = 5000 }; Message = '' } }
            Mock Invoke-GitHubAPIWithRetry {
                return @{
                    data = @{
                        rateLimit = @{ remaining = 5000 }
                        repo0     = @{ defaultBranchRef = @{ target = @{ oid = 'bbbb' * 10; committedDate = (Get-Date).ToString('o') } } }
                    }
                }
            }

            $sha = 'aaaa' * 10
            $null = Get-BulkGitHubActionsStaleness -ActionRepos @('owner/repo') -ShaToActionMap @{
                "owner/repo@$sha" = @{ Repo = 'owner/repo'; SHA = $sha; File = 'test.yml' }
            }

            Should -Invoke Test-GitHubToken -Times 1
        }

        It 'Falls back to GH_TOKEN when GITHUB_TOKEN is empty' {
            $env:GH_TOKEN = 'ghp_fallback_token'
            Mock Test-GitHubToken { return @{ Valid = $true; Authenticated = $true; RateLimit = @{ remaining = 5000 }; Message = '' } }
            Mock Invoke-GitHubAPIWithRetry {
                return @{
                    data = @{
                        rateLimit = @{ remaining = 5000 }
                        repo0     = @{ defaultBranchRef = @{ target = @{ oid = 'bbbb' * 10; committedDate = (Get-Date).ToString('o') } } }
                    }
                }
            }

            $sha = 'aaaa' * 10
            $null = Get-BulkGitHubActionsStaleness -ActionRepos @('owner/repo') -ShaToActionMap @{
                "owner/repo@$sha" = @{ Repo = 'owner/repo'; SHA = $sha; File = 'test.yml' }
            }

            Should -Invoke Test-GitHubToken -Times 1
        }

        It 'Uses SYSTEM_ACCESSTOKEN for GitHub-hosted ADO repos' {
            $env:SYSTEM_ACCESSTOKEN = 'ado_token'
            $env:BUILD_REPOSITORY_PROVIDER = 'GitHub'
            Mock Test-GitHubToken { return @{ Valid = $true; Authenticated = $true; RateLimit = @{ remaining = 5000 }; Message = '' } }
            Mock Invoke-GitHubAPIWithRetry {
                return @{
                    data = @{
                        rateLimit = @{ remaining = 5000 }
                        repo0     = @{ defaultBranchRef = @{ target = @{ oid = 'bbbb' * 10; committedDate = (Get-Date).ToString('o') } } }
                    }
                }
            }

            $sha = 'aaaa' * 10
            $null = Get-BulkGitHubActionsStaleness -ActionRepos @('owner/repo') -ShaToActionMap @{
                "owner/repo@$sha" = @{ Repo = 'owner/repo'; SHA = $sha; File = 'test.yml' }
            }

            Should -Invoke Test-GitHubToken -Times 1
        }
    }

    Context 'GraphQL batch processing' {
        BeforeEach {
            $env:GITHUB_TOKEN = 'ghp_test_token'
        }

        It 'Returns stale result when SHA differs and age exceeds threshold' {
            Mock Test-GitHubToken { return @{ Valid = $true; Authenticated = $true; RateLimit = @{ remaining = 5000 }; Message = '' } }

            $latestSHA = 'bbbb' * 10
            $currentSHA = 'aaaa' * 10
            $oldDate = (Get-Date).AddDays(-60).ToString('o')
            $newDate = (Get-Date).ToString('o')

            # Default branch query
            Mock Invoke-GitHubAPIWithRetry {
                return @{
                    data = @{
                        rateLimit = @{ remaining = 5000 }
                        repo0     = @{ defaultBranchRef = @{ target = @{ oid = $latestSHA; committedDate = $newDate } } }
                    }
                }
            } -ParameterFilter { $Body -match 'defaultBranchRef' }

            # Commit query - use [PSCustomObject] so PSObject.Properties iteration works
            Mock Invoke-GitHubAPIWithRetry {
                return [PSCustomObject]@{
                    data = [PSCustomObject]@{
                        rateLimit = [PSCustomObject]@{ remaining = 5000 }
                        commit0   = [PSCustomObject]@{
                            object = [PSCustomObject]@{
                                oid           = $currentSHA
                                committedDate = $oldDate
                            }
                        }
                    }
                }
            } -ParameterFilter { $Body -match 'commit0' }

            $result = Get-BulkGitHubActionsStaleness -ActionRepos @('actions/checkout') -ShaToActionMap @{
                "actions/checkout@$currentSHA" = @{ Repo = 'actions/checkout'; SHA = $currentSHA; File = 'ci.yml' }
            }

            $result | Should -Not -BeNullOrEmpty
            @($result).Count | Should -BeGreaterOrEqual 1
            Should -Invoke Invoke-GitHubAPIWithRetry -Times 2
        }
    }

    Context 'Invalid token' {
        BeforeEach {
            $env:GITHUB_TOKEN = ''
            $env:SYSTEM_ACCESSTOKEN = ''
            $env:GH_TOKEN = ''
            $env:BUILD_REPOSITORY_PROVIDER = ''
        }

        It 'Returns empty when no valid token is available' {
            Mock Test-GitHubToken { return @{ Valid = $false; Authenticated = $false; Message = 'No token' } }
            Mock Write-SecurityLog { }
            Mock Invoke-GitHubAPIWithRetry {
                return @{
                    data = @{
                        rateLimit = @{ remaining = 60 }
                        repo0     = @{ defaultBranchRef = $null }
                    }
                }
            }

            $sha = 'aaaa' * 10
            $result = Get-BulkGitHubActionsStaleness -ActionRepos @('owner/repo') -ShaToActionMap @{
                "owner/repo@$sha" = @{ Repo = 'owner/repo'; SHA = $sha; File = 'test.yml' }
            }

            @($result).Count | Should -Be 0
            Should -Invoke Test-GitHubToken -Times 1
        }
    }
}

Describe 'Test-GitHubActionsForStaleness' -Tag 'Unit' {
    BeforeAll {
        Save-CIEnvironment
        $script:TestWorkflows = Join-Path $TestDrive '.github' 'workflows'
        New-Item -ItemType Directory -Path $script:TestWorkflows -Force | Out-Null
    }
    AfterAll {
        Restore-CIEnvironment
    }

    Context 'Workflow scanning' {
        It 'Returns empty when no SHA-pinned actions found' {
            $ymlContent = @'
name: test
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
'@
            Set-Content (Join-Path $script:TestWorkflows 'no-sha.yml') -Value $ymlContent

            Push-Location $TestDrive
            try {
                Mock Write-SecurityLog { }
                Mock Get-BulkGitHubActionsStaleness { return @() }

                $null = Test-GitHubActionsForStaleness

                # No SHA-pinned actions found = early return
                Should -Not -Invoke Get-BulkGitHubActionsStaleness
            }
            finally {
                Pop-Location
            }
        }

        It 'Detects SHA-pinned actions in workflow files' {
            $sha = 'a' * 40
            $ymlContent = @"
name: test
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@$sha
"@
            Set-Content (Join-Path $script:TestWorkflows 'pinned.yml') -Value $ymlContent

            Push-Location $TestDrive
            try {
                Mock Write-SecurityLog { }
                Mock Get-BulkGitHubActionsStaleness { return @() }

                $null = Test-GitHubActionsForStaleness

                Should -Invoke Get-BulkGitHubActionsStaleness -Times 1
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'Composite action scanning' {
        It 'Detects SHA-pinned actions in composite action files' {
            $actionsDir = Join-Path $TestDrive '.github' 'actions' 'setup-ps-modules'
            New-Item -ItemType Directory -Path $actionsDir -Force | Out-Null

            $sha = 'b' * 40
            $ymlContent = @"
name: Setup PS Modules
runs:
  using: composite
  steps:
    - uses: actions/cache@$sha
"@
            Set-Content (Join-Path $actionsDir 'action.yml') -Value $ymlContent

            Push-Location $TestDrive
            try {
                Mock Write-SecurityLog { }
                Mock Get-BulkGitHubActionsStaleness { return @() }

                $null = Test-GitHubActionsForStaleness

                Should -Invoke Get-BulkGitHubActionsStaleness -Times 1 -ParameterFilter {
                    $ActionRepos -contains 'actions/cache'
                }
            }
            finally {
                Pop-Location
            }
        }
    }

    Context 'No workflow directory' {
        It 'Returns empty when .github/workflows does not exist' {
            $emptyDir = Join-Path $TestDrive 'empty-project'
            New-Item -ItemType Directory -Path $emptyDir -Force | Out-Null

            Push-Location $emptyDir
            try {
                Mock Write-SecurityLog { }

                $result = Test-GitHubActionsForStaleness
                @($result).Count | Should -Be 0
            }
            finally {
                Pop-Location
            }
        }
    }
}

Describe 'Write-SecurityOutput' -Tag 'Unit' {
    Context 'JSON output format' {
        It 'Creates output file with correct structure' {
            $jsonPath = Join-Path $TestDrive 'output.json'
            $deps = @(
                @{ Type = 'GitHubAction'; Name = 'actions/checkout'; DaysOld = 45; Severity = 'Low' }
            )

            Write-SecurityOutput -Dependencies $deps -OutputFormat 'json' -OutputPath $jsonPath

            Test-Path $jsonPath | Should -BeTrue
            $content = Get-Content $jsonPath | ConvertFrom-Json
            $content.TotalStaleItems | Should -Be 1
        }
    }

    Context 'Console output format' {
        It 'Writes formatted output via Write-SecurityLog' {
            Mock Write-SecurityLog { }

            $deps = @(
                @{ Type = 'GitHubAction'; ActionRepo = 'actions/checkout'; DaysOld = 45; Severity = 'Low'; File = 'ci.yml' }
            )

            Write-SecurityOutput -Dependencies $deps -OutputFormat 'console'

            Should -Invoke Write-SecurityLog -Times 1
        }
    }

    Context 'Summary output format' {
        It 'Groups dependencies by type' {
            Mock Write-Output { }

            $deps = @(
                @{ Type = 'GitHubAction'; Name = 'actions/checkout'; DaysOld = 45; Severity = 'Low' }
                @{ Type = 'Tool'; Name = 'node'; DaysOld = 90; Severity = 'High' }
            )

            Write-SecurityOutput -Dependencies $deps -OutputFormat 'Summary'

            Should -Invoke Write-Output -Times 1
        }
    }

    Context 'GitHub output format with stale dependencies' {
        BeforeAll {
            # Write-SecurityOutput receives pre-filtered stale items; all entries are stale by definition
            $script:githubDeps = @(
                @{ Type = 'GitHubAction'; Name = 'actions/checkout'; DaysOld = 45; Severity = 'Low'; File = 'ci.yml'; Message = 'GitHub Action is 45 days old' }
                @{ Type = 'GitHubAction'; Name = 'actions/setup-node'; DaysOld = 90; Severity = 'High'; File = 'build.yml'; Message = 'GitHub Action is 90 days old' }
            )
        }

        BeforeEach {
            Mock Write-CIAnnotation { }
            Mock Write-CIStepSummary { }
            Write-SecurityOutput -Dependencies $script:githubDeps -OutputFormat 'github'
        }

        It 'Calls Write-CIAnnotation for each dependency with Warning level' {
            Should -Invoke Write-CIAnnotation -Times 2 -ParameterFilter { $Level -eq 'Warning' }
        }

        It 'Calls Write-CIAnnotation aggregate with Error level' {
            Should -Invoke Write-CIAnnotation -Times 1 -ParameterFilter { $Level -eq 'Error' }
        }

        It 'Calls Write-CIAnnotation total of 3 times (2 per-item + 1 aggregate)' {
            Should -Invoke Write-CIAnnotation -Times 3 -Exactly
        }

        It 'Calls Write-CIStepSummary exactly once' {
            Should -Invoke Write-CIStepSummary -Times 1 -Exactly
        }

        It 'Passes markdown containing the summary table header' {
            Should -Invoke Write-CIStepSummary -Times 1 -ParameterFilter {
                $Content -match '\| Dependency \| SHA Age \(days\) \| Threshold \(days\) \| Status \|'
            }
        }

        It 'Includes dependency names in summary content' {
            Should -Invoke Write-CIStepSummary -Times 1 -ParameterFilter {
                $Content -match 'actions/checkout' -and $Content -match 'actions/setup-node'
            }
        }

        It 'Shows stale status for all dependencies' {
            Should -Invoke Write-CIStepSummary -Times 1 -ParameterFilter {
                $Content -match 'Stale'
            }
        }

        It 'Includes totals in summary content' {
            Should -Invoke Write-CIStepSummary -Times 1 -ParameterFilter {
                $Content -match 'Found:.+2' -and $Content -match 'Stale:.+2'
            }
        }
    }

    Context 'GitHub output format with no stale dependencies' {
        BeforeEach {
            Mock Write-CIAnnotation { }
            Mock Write-CIStepSummary { }
            Write-SecurityOutput -Dependencies @() -OutputFormat 'github'
        }

        It 'Calls Write-CIAnnotation with Notice level for no stale deps' {
            Should -Invoke Write-CIAnnotation -Times 1 -ParameterFilter { $Level -eq 'Notice' }
        }

        It 'Calls Write-CIAnnotation exactly once' {
            Should -Invoke Write-CIAnnotation -Times 1 -Exactly
        }

        It 'Calls Write-CIStepSummary exactly once' {
            Should -Invoke Write-CIStepSummary -Times 1 -Exactly
        }

        It 'Passes all-clear summary when no dependencies' {
            Should -Invoke Write-CIStepSummary -Times 1 -ParameterFilter {
                $Content -match 'All Clear' -and $Content -match 'No stale dependencies detected'
            }
        }
    }
}

Describe 'Invoke-SHAStalenessCheck' -Tag 'Unit' {
    BeforeAll {
        Save-CIEnvironment
    }
    AfterAll {
        Restore-CIEnvironment
    }

    Context 'Log directory creation' {
        It 'Creates log directory when it does not exist' {
            $logPath = Join-Path $TestDrive 'staleness-logs' 'test.log'
            $env:GITHUB_TOKEN = 'ghp_test'

            Mock Test-GitHubActionsForStaleness { return @() }
            Mock Get-ToolStaleness { }
            Mock Get-RuntimeStaleness { }
            Mock Write-SecurityOutput { }
            Mock New-Item { } -ParameterFilter { $ItemType -eq 'Directory' }
            Mock Write-SecurityLog { }

            Invoke-SHAStalenessCheck -OutputFormat 'console' -LogPath $logPath

            Should -Invoke New-Item -Times 1
        }
    }

    Context 'FailOnStale behavior' {
        It 'Throws when stale dependencies are detected and FailOnStale is set' {
            $env:GITHUB_TOKEN = 'ghp_test'
            Mock Write-SecurityLog { }
            Mock New-Item { }
            Mock Test-GitHubActionsForStaleness {
                $script:StaleDependencies = @(
                    @{ Type = 'GitHubAction'; Name = 'actions/checkout'; DaysOld = 45 }
                )
            }
            Mock Get-ToolStaleness { }
            Mock Get-RuntimeStaleness { }
            Mock Get-PSModuleStaleness { }
            Mock Write-SecurityOutput { }

            { Invoke-SHAStalenessCheck -OutputFormat 'console' -FailOnStale } |
                Should -Throw '*Stale dependencies detected*'
        }

        It 'Does not throw when no stale dependencies and FailOnStale is set' {
            $env:GITHUB_TOKEN = 'ghp_test'
            Mock Write-SecurityLog { }
            Mock New-Item { }
            Mock Test-GitHubActionsForStaleness {
                $script:StaleDependencies = @()
            }
            Mock Get-ToolStaleness { }
            Mock Get-RuntimeStaleness { }
            Mock Get-PSModuleStaleness { }
            Mock Write-SecurityOutput { }

            { Invoke-SHAStalenessCheck -OutputFormat 'console' -FailOnStale } |
                Should -Not -Throw
        }
    }

    Context 'Runtime and runner image staleness' {
        It 'Adds stale runtimes and runner images to the report' {
            Mock Write-SecurityLog { }
            Mock New-Item { }
            Mock Test-GitHubActionsForStaleness { }
            Mock Get-ToolStaleness { }
            Mock Get-PSModuleStaleness { }
            Mock Get-RuntimeStaleness {
                @(
                    [pscustomobject]@{ Runtime = 'node'; Source = '.node-version'; CurrentVersion = '24.20.0'; LatestVersion = '24.21.0'; IsStale = $true; Error = $null }
                    [pscustomobject]@{ Runtime = 'python'; Source = '.python-version'; CurrentVersion = '3.12.15'; LatestVersion = '3.12.15'; IsStale = $false; Error = $null }
                    [pscustomobject]@{ Runtime = 'ubuntu-runner-image'; Source = '.github/workflows'; CurrentVersion = '24.04'; LatestVersion = '26.04'; IsStale = $true; Error = $null }
                )
            }
            Mock Write-SecurityOutput { $script:CapturedDependencies = $Dependencies }

            Invoke-SHAStalenessCheck -OutputFormat 'console'

            @($script:CapturedDependencies).Count | Should -Be 2
            ($script:CapturedDependencies | Where-Object Name -EQ 'node').Type | Should -Be 'Runtime'
            ($script:CapturedDependencies | Where-Object Name -EQ 'node').File | Should -Be '.node-version'
            ($script:CapturedDependencies | Where-Object Name -EQ 'ubuntu-runner-image').Type | Should -Be 'RunnerImage'
        }
    }
}

Describe 'Staleness report consumers' -Tag 'Unit' {
    BeforeAll {
        Save-CIEnvironment
        $script:RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path

        function Invoke-HostOutput {
            param([Parameter(Mandatory)][scriptblock]$ScriptBlock)

            return @(& $ScriptBlock 6>&1 | ForEach-Object { [string]$_ })
        }

        # Derive the loop variable each consumer iterates the report with, and
        # match member access in any form, so neither renaming the variable nor
        # dropping the $(...) wrapper hides a read of a property the report lacks.
        function Get-ReportPropertyRead {
            param([Parameter(Mandatory)][string]$WorkflowText)

            $loopVariables = [regex]::Matches(
                $WorkflowText, '(?i)foreach\s*\(\s*\$(\w+)\s+in\s+\$[\w.]*dependencies\b') |
                ForEach-Object { $_.Groups[1].Value } |
                Sort-Object -Unique
            $properties = foreach ($variable in $loopVariables) {
                [regex]::Matches($WorkflowText, '\$' + [regex]::Escape($variable) + '\.(\w+)') |
                    ForEach-Object { $_.Groups[1].Value }
            }

            return [pscustomobject]@{
                LoopVariables = @($loopVariables)
                Properties    = @($properties | Sort-Object -Unique)
            }
        }

        # Produce a report entry the way the script does, then round-trip it
        # through the JSON file the workflows read.
        $workflowDir = Join-Path $TestDrive 'consumer-project/.github/workflows'
        New-Item -ItemType Directory -Path $workflowDir -Force | Out-Null
        $sha = 'b' * 40
        Set-Content (Join-Path $workflowDir 'pinned.yml') -Value @"
name: test
on: push
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@$sha
"@
        $jsonPath = Join-Path $TestDrive 'consumer-report.json'
        Push-Location (Join-Path $TestDrive 'consumer-project')
        try {
            Mock Write-SecurityLog { }
            Mock Get-BulkGitHubActionsStaleness {
                return @(@{
                        ActionRepo = 'actions/checkout'
                        CurrentSHA = $sha
                        LatestSHA  = 'c' * 40
                        DaysOld    = 45
                        IsStale    = $true
                        File       = '.github/workflows/pinned.yml'
                    })
            }
            $script:StaleDependencies = [System.Collections.Generic.List[PSCustomObject]]::new()
            Test-GitHubActionsForStaleness
            Write-SecurityOutput -Dependencies $script:StaleDependencies -OutputFormat 'json' -OutputPath $jsonPath
        }
        finally {
            Pop-Location
        }
        $script:ReportEntry = (Get-Content $jsonPath -Raw | ConvertFrom-Json).Dependencies | Select-Object -First 1
    }

    AfterAll {
        Restore-CIEnvironment
    }

    It 'Reports the action repository as Name' {
        $script:ReportEntry.Name | Should -Be 'actions/checkout'
    }

    It 'Only reads report properties that exist: <_>' -ForEach @('.github/workflows/sha-staleness-check.yml', '.github/workflows/weekly-security-maintenance.yml') {
        $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot $_) -Raw
        $read = Get-ReportPropertyRead -WorkflowText $text
        $read.LoopVariables | Should -Not -BeNullOrEmpty -Because "$_ must iterate the staleness report"
        $read.Properties | Should -Not -BeNullOrEmpty
        $available = $script:ReportEntry.PSObject.Properties.Name
        foreach ($property in $read.Properties) {
            $available | Should -Contain $property -Because "$_ reads '$property' from the staleness report"
        }
    }

    It 'Follows a renamed loop variable instead of a fixed name' {
        $renamed = @'
              foreach ($entry in $report.Dependencies) {
                if ($entry.DaysOld -gt $thresholdDays) {
                  Write-CIAnnotation -Level Warning -File $entry.File -Message "Stale: $($entry.Action)@$($entry.CurrentVersion)"
                }
              }
'@
        $read = Get-ReportPropertyRead -WorkflowText $renamed
        $read.LoopVariables | Should -Be @('entry')
        $read.Properties | Should -Contain 'Action'
        $read.Properties |
            Should -Contain 'DaysOld' -Because 'the sample reads $entry.DaysOld bare in its if condition, so member access outside $(...) must be matched too'
        $script:ReportEntry.PSObject.Properties.Name |
            Should -Not -Contain 'Action' -Because 'the report exposes Name, so an $entry.Action read is the regression this contract catches'
    }

    It 'Routes report-derived annotations through Write-CIAnnotation' {
        $path = '.github/workflows/sha-staleness-check.yml'
        $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot $path) -Raw
        $read = Get-ReportPropertyRead -WorkflowText $text
        $read.LoopVariables | Should -Not -BeNullOrEmpty -Because "$path must iterate the staleness report"
        $text | Should -Match 'Write-CIAnnotation'
        $text | Should -Not -Match '::warning file='
        foreach ($variable in $read.LoopVariables) {
            $raw = [regex]::Matches(
                $text, '(?m)^(?!\s*Write-CIAnnotation\b).*"?::(?:warning|error|notice)[:\s].*\$' +
                    [regex]::Escape($variable) + '\.')
            $raw.Count |
                Should -Be 0 -Because "$path must emit report-derived annotations through Write-CIAnnotation"
        }
    }

    It 'Keeps report-derived text inert in the annotation it emits' {
        Initialize-MockCIEnvironment | Out-Null
        try {
            $output = Invoke-HostOutput {
                Write-CIAnnotation -Level Warning -File '.github/workflows/a,b.yml' -Message "Stale SHA detected: actions/checkout%0A::error::injected`r`nsecond"
            }
            $output | Should -Be '::warning file=.github/workflows/a%2Cb.yml::Stale SHA detected: actions/checkout%250A%3A%3Aerror%3A%3Ainjected%0D%0Asecond'
        }
        finally {
            Clear-MockCIEnvironment
        }
    }

    It 'Renders report entries into Markdown through Format-StaleDependencyLine' {
        $path = '.github/workflows/weekly-security-maintenance.yml'
        $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot $path) -Raw
        $read = Get-ReportPropertyRead -WorkflowText $text
        $read.LoopVariables | Should -Not -BeNullOrEmpty -Because "$path must iterate the staleness report"
        ([regex]::Matches($text, 'Format-StaleDependencyLine')).Count | Should -BeGreaterOrEqual 2
        foreach ($variable in $read.LoopVariables) {
            $text | Should -Not -Match ('\$\(\$' + [regex]::Escape($variable) + '\.(?:Name|CurrentVersion|LatestVersion|File)\)') -Because "$path must not interpolate report fields into Markdown unescaped"
        }
    }

    It 'Keeps a hostile report entry inert in the Markdown both consumers emit: <_>' -ForEach @('Summary', 'Issue') {
        $entry = [pscustomobject]@{
            File           = $script:ReportEntry.File
            Name           = 'actions/checkout`` [click](https://evil.example) ``'
            CurrentVersion = $script:ReportEntry.CurrentVersion
            LatestVersion  = $script:ReportEntry.LatestVersion
            DaysOld        = $script:ReportEntry.DaysOld
        }
        $line = Format-StaleDependencyLine -Dependency $entry -Style $_
        $line | Should -Not -Match 'evil\.example'
        $line | Should -Not -Match 'click'
        $line | Should -Match 'invalid value omitted'
        $clean = Format-StaleDependencyLine -Dependency $script:ReportEntry -Style $_
        $clean | Should -Match 'actions/checkout\\?@'
    }

    It 'Points maintainers at a staleness script that exists' {
        $text = Get-Content -LiteralPath (Join-Path $script:RepoRoot '.github/workflows/weekly-security-maintenance.yml') -Raw
        $text | Should -Not -Match 'npm run sha-staleness'
        $guidance = [regex]::Match($text, 'pwsh (?<path>scripts/security/[\w.-]+\.ps1)')
        $guidance.Success | Should -BeTrue -Because 'the issue body must name a pwsh staleness script'
        $guidance.Groups['path'].Value | Should -BeExactly 'scripts/security/Test-SHAStaleness.ps1'
        Join-Path $script:RepoRoot $guidance.Groups['path'].Value | Should -Exist
    }
}
