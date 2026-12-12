#Requires -Modules Pester, powershell-yaml

# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

<#
    Locks the security properties of the shared test workflows.

    These two reusable workflows install dependencies from a caller-supplied
    directory while holding id-token: write for Codecov OIDC. That combination
    makes two properties load-bearing rather than stylistic:

      * Installs must not execute dependency lifecycle scripts, or any
        transitive package can run code in a job that can mint an identity
        token.
      * Caller input must not be interpolated into a run body, where its
        contents can terminate a shell word and inject commands.

    The workflow validator checks syntax and references, not either property, so a
    future edit could reintroduce them while CI stays green. These tests assert the
    properties directly.
#>

# Discovery-time state. Pester evaluates -ForEach while discovering tests, which
# happens before BeforeAll runs, so anything a -ForEach reads must be defined at
# script scope here rather than inside BeforeAll. Defining it there generates
# zero test cases and the file passes without asserting anything.
$RepoRoot = (& git rev-parse --show-toplevel 2>$null)
if (-not $RepoRoot) {
    $RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
}

$SharedTestWorkflows = @(
    (Join-Path $RepoRoot '.github/workflows/node-tests.yml'),
    (Join-Path $RepoRoot '.github/workflows/pytest-tests.yml')
)

$WorkflowNames = @(Get-ChildItem -Path (Join-Path $RepoRoot '.github/workflows') -Filter '*.yml' |
        ForEach-Object { $_.Name } |
        Sort-Object)

# Returns each line that sits inside a `run: |` block body. YAML block scalars
# end when indentation returns to the step-key level, so the body is everything
# more indented than the `run:` key itself.
function Get-RunBodyLine {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $lines = Get-Content -Path $Path
    $bodyIndent = -1
    $collected = @()

    for ($index = 0; $index -lt $lines.Count; $index++) {
        $line = $lines[$index]

        if ($bodyIndent -ge 0) {
            if ($line.Trim().Length -eq 0) {
                continue
            }
            $indent = $line.Length - $line.TrimStart().Length
            if ($indent -le $bodyIndent) {
                $bodyIndent = -1
            }
            else {
                $collected += [pscustomobject]@{
                    LineNumber = $index + 1
                    Text       = $line
                }
                continue
            }
        }

        if ($line -match '^\s*run:\s*\|') {
            $bodyIndent = $line.Length - $line.TrimStart().Length
        }
    }

    return $collected
}

Describe 'Shared test workflow injection surface' -Tag 'Unit', 'Security' {
    BeforeAll {
        # Pester runs discovery and execution in separate scopes, so the helper
        # and paths above are re-established here for the test bodies to use.
        $script:InstallScriptPath = Join-Path $RepoRoot 'scripts/ci/install-skill-node-deps.sh'

        function Get-RunBodyLine {
            param(
                [Parameter(Mandatory = $true)]
                [string]$Path
            )

            $lines = Get-Content -Path $Path
            $bodyIndent = -1
            $collected = @()

            for ($index = 0; $index -lt $lines.Count; $index++) {
                $line = $lines[$index]

                if ($bodyIndent -ge 0) {
                    if ($line.Trim().Length -eq 0) {
                        continue
                    }
                    $indent = $line.Length - $line.TrimStart().Length
                    if ($indent -le $bodyIndent) {
                        $bodyIndent = -1
                    }
                    else {
                        $collected += [pscustomobject]@{
                            LineNumber = $index + 1
                            Text       = $line
                        }
                        continue
                    }
                }

                if ($line -match '^\s*run:\s*\|') {
                    $bodyIndent = $line.Length - $line.TrimStart().Length
                }
            }

            return $collected
        }
    }
    It 'Keeps template interpolation out of run bodies in <_>' -ForEach $SharedTestWorkflows {
        $workflow = $_
        Test-Path $workflow | Should -BeTrue -Because 'the workflow under test must exist'

        $offending = Get-RunBodyLine -Path $workflow | Where-Object { $_.Text -match '\$\{\{' }

        $detail = ($offending | ForEach-Object { "line $($_.LineNumber): $($_.Text.Trim())" }) -join "`n"
        $offending.Count | Should -Be 0 -Because "caller input must reach the shell through env:, not interpolation:`n$detail"
    }

    It 'Passes caller input through the environment in <_>' -ForEach $SharedTestWorkflows {
        $workflow = $_
        $content = Get-Content -Path $workflow -Raw

        $content | Should -Match 'env:' -Because 'inputs are provided to steps as environment variables'
    }
}

Describe 'Shared test workflow install hardening' -Tag 'Unit', 'Security' {
    BeforeAll {
        function Get-RunBodyLine {
            param(
                [Parameter(Mandatory = $true)]
                [string]$Path
            )

            $lines = Get-Content -Path $Path
            $bodyIndent = -1
            $collected = @()

            for ($index = 0; $index -lt $lines.Count; $index++) {
                $line = $lines[$index]

                if ($bodyIndent -ge 0) {
                    if ($line.Trim().Length -eq 0) {
                        continue
                    }
                    $indent = $line.Length - $line.TrimStart().Length
                    if ($indent -le $bodyIndent) {
                        $bodyIndent = -1
                    }
                    else {
                        $collected += [pscustomobject]@{
                            LineNumber = $index + 1
                            Text       = $line
                        }
                        continue
                    }
                }

                if ($line -match '^\s*run:\s*\|') {
                    $bodyIndent = $line.Length - $line.TrimStart().Length
                }
            }

            return $collected
        }
    }
    It 'Routes dependency installation through the shared hardened script in <_>' -ForEach $SharedTestWorkflows {
        $workflow = $_
        $content = Get-Content -Path $workflow -Raw

        $content | Should -Match 'scripts/ci/install-skill-node-deps\.sh' -Because 'the install block has one owner'
    }

    It 'Does not run a bare npm ci in <_>' -ForEach $SharedTestWorkflows {
        $workflow = $_

        $bare = Get-RunBodyLine -Path $workflow |
            Where-Object { $_.Text -match 'npm ci' -and $_.Text -notmatch '--ignore-scripts' }

        $detail = ($bare | ForEach-Object { "line $($_.LineNumber): $($_.Text.Trim())" }) -join "`n"
        $bare.Count | Should -Be 0 -Because "a lifecycle script would execute in a job holding id-token: write:`n$detail"
    }
}

Describe 'Skill dependency install script' -Tag 'Unit', 'Security' {
    BeforeAll {
        $script:InstallScriptPath = Join-Path $RepoRoot 'scripts/ci/install-skill-node-deps.sh'
        $script:InstallScriptContent = Get-Content -Path $script:InstallScriptPath -Raw
    }

    It 'Exists at the path the workflows reference' {
        Test-Path $script:InstallScriptPath | Should -BeTrue
    }

    It 'Runs under strict mode' {
        $script:InstallScriptContent | Should -Match 'set -euo pipefail'
    }

    It 'Skips dependency lifecycle scripts' {
        $script:InstallScriptContent | Should -Match '--ignore-scripts'
    }

    It 'Bounds the number of installs' {
        $script:InstallScriptContent | Should -Match 'MAX_INSTALLS'
    }

    It 'Requires the search root rather than defaulting to a directory walk' {
        # ${VAR:?message} fails when the variable is unset, so an accidental
        # invocation cannot silently scan the repository root.
        $script:InstallScriptContent | Should -Match 'SEARCH_ROOT:\?'
    }

    It 'Omits optional dependencies by default' {
        # The screen-reader driver is a Windows-only optional dependency whose
        # chain writes to the registry; Linux CI never drives a screen reader.
        $script:InstallScriptContent | Should -Match '--omit=optional'
    }
}

Describe 'Identity token job isolation' -Tag 'Unit', 'Security' {
    BeforeAll {
        Import-Module powershell-yaml -ErrorAction Stop

        $script:WorkflowRoot = Join-Path $RepoRoot '.github/workflows'
        # Steps that install packages or run a test suite. A job that can mint an
        # identity token must contain neither, so a poisoned package cannot reach it.
        $script:InstallOrTestRun = '(?i)\bnpm\s+(ci|install)\b|\buv\s+(sync|run)\b|\bpip\s+install\b|install-skill-node-deps|\bInstall-(Module|PSModules)\b|\bnpm\s+run\s+(ci:|test)|\bpytest\b|\bInvoke-Pester|\bnode\s+--test\b'
        $script:InstallOrTestUses = '(?i)setup-uv|setup-ps-modules|actions/cache'

        function Get-IdTokenJobFinding {
            <#
            .SYNOPSIS
                Lists steps of id-token jobs that install packages or run tests.
            .PARAMETER Path
                Workflow file to inspect.
            .OUTPUTS
                [string[]] findings formatted as job and step name.
            #>
            [CmdletBinding()]
            [OutputType([string[]])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$Path
            )

            $document = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Yaml
            if ($document -isnot [System.Collections.IDictionary] -or $document['jobs'] -isnot [System.Collections.IDictionary]) {
                return @()
            }

            $findings = [System.Collections.Generic.List[string]]::new()
            foreach ($job in $document['jobs'].GetEnumerator()) {
                $permissions = $job.Value['permissions']
                if ($permissions -isnot [System.Collections.IDictionary] -or [string]$permissions['id-token'] -ne 'write') {
                    continue
                }
                foreach ($step in @($job.Value['steps'])) {
                    if ($step -isnot [System.Collections.IDictionary]) { continue }
                    if ([string]$step['run'] -match $script:InstallOrTestRun -or [string]$step['uses'] -match $script:InstallOrTestUses) {
                        $findings.Add("$($job.Key) step '$($step['name'])'")
                    }
                }
            }
            return $findings.ToArray()
        }

        function Get-UnpinnedUvCacheStep {
            <#
            .SYNOPSIS
                Lists setup-uv steps in credential-holding jobs that leave the uv cache enabled.
            .PARAMETER Path
                Workflow file to inspect.
            .OUTPUTS
                [string[]] findings formatted as job and step name.
            #>
            [CmdletBinding()]
            [OutputType([string[]])]
            param(
                [Parameter(Mandatory = $true)]
                [string]$Path
            )

            $document = Get-Content -Raw -LiteralPath $Path | ConvertFrom-Yaml
            if ($document -isnot [System.Collections.IDictionary] -or $document['jobs'] -isnot [System.Collections.IDictionary]) {
                return @()
            }

            $findings = [System.Collections.Generic.List[string]]::new()
            foreach ($job in $document['jobs'].GetEnumerator()) {
                $permissions = $job.Value['permissions']
                $holdsIdToken = $permissions -is [System.Collections.IDictionary] -and [string]$permissions['id-token'] -eq 'write'
                $holdsSecret = (ConvertTo-Json -InputObject $job.Value -Depth 50 -Compress) -match 'secrets\.'
                if (-not ($holdsIdToken -or $holdsSecret)) { continue }

                foreach ($step in @($job.Value['steps'])) {
                    if ($step -isnot [System.Collections.IDictionary] -or [string]$step['uses'] -notmatch 'setup-uv') { continue }
                    $with = $step['with']
                    $cacheDisabled = $with -is [System.Collections.IDictionary] -and "$($with['enable-cache'])".ToLowerInvariant() -eq 'false'
                    if (-not $cacheDisabled) {
                        $findings.Add("$($job.Key) step '$($step['name'])'")
                    }
                }
            }
            return $findings.ToArray()
        }
    }

    It 'Keeps install and test steps out of id-token jobs in <_>' -ForEach $WorkflowNames {
        $findings = Get-IdTokenJobFinding -Path (Join-Path $script:WorkflowRoot $_)

        $findings | Should -BeNullOrEmpty -Because 'a job that can mint an identity token must not run package code'
    }

    It 'Keeps the uv cache out of jobs that hold id-token or a secret in <_>' -ForEach $WorkflowNames {
        $findings = Get-UnpinnedUvCacheStep -Path (Join-Path $script:WorkflowRoot $_)

        $findings | Should -BeNullOrEmpty -Because 'a cache seeded on main must not restore beside a credential; pass enable-cache: ''false'''
    }

    It 'Flags an id-token job that installs packages or runs tests' {
        $workflow = Join-Path $TestDrive 'id-token-install.yml'
        @'
jobs:
  build:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
      id-token: write
    steps:
      - name: Install dependencies
        run: npm ci
      - name: Run tests
        run: uv run pytest
'@ | Set-Content -LiteralPath $workflow -Encoding utf8NoBOM

        Get-IdTokenJobFinding -Path $workflow | Should -HaveCount 2
    }

    It 'Accepts an id-token job that only downloads and uploads' {
        $workflow = Join-Path $TestDrive 'id-token-upload.yml'
        @'
jobs:
  upload:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
      id-token: write
    steps:
      - name: Download coverage report
        uses: actions/download-artifact@9000827ccba6bdab643e8b6fd33ac0654aef8333 # v8.0.2
      - name: Upload to Codecov
        uses: codecov/codecov-action@303a32d7a59b442fa8d48b6a1cc6825c09c847a5 # v7.1.1
'@ | Set-Content -LiteralPath $workflow -Encoding utf8NoBOM

        Get-IdTokenJobFinding -Path $workflow | Should -BeNullOrEmpty
    }

    It 'Flags a credential job that restores the uv cache unless enable-cache is false' {
        $workflow = Join-Path $TestDrive 'credential-uv-cache.yml'
        @'
jobs:
  cached:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - name: Install uv
        uses: $/.github/actions/setup-uv
      - name: Use token
        env:
          TOKEN: ${{ secrets.COPILOT_GITHUB_TOKEN }}
        run: echo ok
  uncached:
    runs-on: ubuntu-24.04
    permissions:
      contents: read
    steps:
      - name: Install uv
        uses: $/.github/actions/setup-uv
        with:
          enable-cache: 'false'
      - name: Use token
        env:
          TOKEN: ${{ secrets.COPILOT_GITHUB_TOKEN }}
        run: echo ok
'@ | Set-Content -LiteralPath $workflow -Encoding utf8NoBOM

        Get-UnpinnedUvCacheStep -Path $workflow | Should -HaveCount 1
        Get-UnpinnedUvCacheStep -Path $workflow | Should -Match '^cached '
    }
}
