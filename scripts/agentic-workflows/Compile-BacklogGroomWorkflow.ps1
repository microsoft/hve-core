# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

<#
.SYNOPSIS
Compiles backlog-groom and applies repository-owned workflow hardening.
.DESCRIPTION
Requires gh-aw v1.2.2. Rejects changed compiler step shapes and restores the
previous lock file if compilation or hardening fails.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

function ConvertTo-HardenedBacklogWorkflow {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Content)

    $text = $Content.Replace("`r`n", "`n")
    $header = ($text -split "`n", 2)[0]
    if (-not $header.StartsWith('# gh-aw-metadata: ')) {
        throw 'Missing gh-aw compiler metadata.'
    }
    $metadata = $header.Substring('# gh-aw-metadata: '.Length) | ConvertFrom-Json
    if ($metadata.compiler_version -ne 'v1.2.2') {
        throw "Unsupported gh-aw compiler version: $($metadata.compiler_version)"
    }
    foreach ($name in @('Checkout .github and .agents folders', 'Set runtime paths')) {
        if ([regex]::Matches($text, "(?m)^      - name: $([regex]::Escape($name))$").Count -ne 1) {
            throw "Expected exactly one '$name' step."
        }
    }

    $scriptPins = @([regex]::Matches($text, '(?m)^        uses: (actions/github-script@[0-9a-f]{40} # v[0-9.]+)$') |
            ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if ($scriptPins.Count -ne 1) {
        throw 'Expected one consistent pinned actions/github-script version.'
    }
    $checkoutPins = @([regex]::Matches($text, '(?m)^        uses: (actions/checkout@[0-9a-f]{40} # v[0-9.]+)$') |
            ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if ($checkoutPins.Count -ne 1) {
        throw 'Expected one consistent pinned actions/checkout version.'
    }
    $checkout = @'
      - name: Checkout .github and .agents folders
        if: steps.resolve-host-repo.outputs.target_repo == github.repository
        uses: CHECKOUT_PIN
        with:
          persist-credentials: false
          repository: ${{ steps.resolve-host-repo.outputs.target_repo }}
          ref: ${{ steps.resolve-host-repo.outputs.target_checkout_ref }}
          sparse-checkout: |
            .github
            .agents
            .claude
            .codex
            .gemini
            .pi
          sparse-checkout-cone-mode: true
          fetch-depth: 1
'@
    $checkout = $checkout.Replace("`r`n", "`n").Replace('CHECKOUT_PIN', $checkoutPins[0]) + "`n"
    $identityGuard = @'
      - name: Validate activation checkout identity
        if: steps.resolve-host-repo.outputs.target_repo == github.repository
        uses: SCRIPT_PIN
        env:
          JOB_WORKFLOW_SHA: ${{ job.workflow_sha }}
          EVENT_SHA: ${{ github.sha }}
        with:
          script: |
            const jobSha = process.env.JOB_WORKFLOW_SHA || '';
            if (jobSha.length !== 40 || /[^0-9a-f]/.test(jobSha) || jobSha !== process.env.EVENT_SHA) {
              throw new Error('Backlog activation requires the same-commit self-repository workflow caller.');
            }
'@
    $hardenedCheckout = $identityGuard.Replace("`r`n", "`n").Replace('SCRIPT_PIN', $scriptPins[0]) + "`n" + $checkout.Replace(
        '          repository: ${{ steps.resolve-host-repo.outputs.target_repo }}' + "`n", ''
    ).Replace(
        '          ref: ${{ steps.resolve-host-repo.outputs.target_checkout_ref }}' + "`n", ''
    )
    $runtime = @'
      - name: Set runtime paths
        id: set-runtime-paths
        env:
          GH_AW_RUNNER_TOOL_CACHE: ${{ runner.tool_cache }}
        run: | # zizmor: ignore[github-env] - runner.tool_cache is set by GitHub Actions, not user input.
          if [ -z "${RUNNER_TOOL_CACHE:-}" ]; then
            echo "RUNNER_TOOL_CACHE=${GH_AW_RUNNER_TOOL_CACHE}" >> "$GITHUB_ENV"
          fi
          {
            echo "GH_AW_SAFE_OUTPUTS=${RUNNER_TEMP}/gh-aw/safeoutputs/outputs.jsonl"
            echo "GH_AW_SAFE_OUTPUTS_CONFIG_PATH=${RUNNER_TEMP}/gh-aw/safeoutputs/config.json"
            echo "GH_AW_SAFE_OUTPUTS_TOOLS_PATH=${RUNNER_TEMP}/gh-aw/safeoutputs/tools.json"
          } >> "$GITHUB_OUTPUT"
'@
    $runtime = $runtime.Replace("`r`n", "`n") + "`n"
    $hardenedRuntime = @'
      - name: Set runtime paths
        id: set-runtime-paths
        uses: SCRIPT_PIN
        env:
          GH_AW_RUNNER_TOOL_CACHE: ${{ runner.tool_cache }}
        with:
          script: |
            if (!process.env.RUNNER_TOOL_CACHE) {
              core.exportVariable('RUNNER_TOOL_CACHE', process.env.GH_AW_RUNNER_TOOL_CACHE);
            }
            const root = `${process.env.RUNNER_TEMP}/gh-aw/safeoutputs`;
            core.setOutput('GH_AW_SAFE_OUTPUTS', `${root}/outputs.jsonl`);
            core.setOutput('GH_AW_SAFE_OUTPUTS_CONFIG_PATH', `${root}/config.json`);
            core.setOutput('GH_AW_SAFE_OUTPUTS_TOOLS_PATH', `${root}/tools.json`);
'@
    $hardenedRuntime = $hardenedRuntime.Replace("`r`n", "`n").Replace('SCRIPT_PIN', $scriptPins[0]) + "`n"

    foreach ($pair in @(@($checkout, $hardenedCheckout), @($runtime, $hardenedRuntime))) {
        $originalCount = [regex]::Matches($text, [regex]::Escape($pair[0])).Count
        $hardenedCount = [regex]::Matches($text, [regex]::Escape($pair[1])).Count
        if (($originalCount + $hardenedCount) -ne 1) {
            throw 'Unexpected backlog workflow step shape or duplicate hardening target.'
        }
        $text = $text.Replace($pair[0], $pair[1])
    }
    return $text
}

function Invoke-BacklogGroomCompilation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RepositoryRoot)

    $lockPath = Join-Path $RepositoryRoot '.github/workflows/backlog-groom.lock.yml'
    $previous = [IO.File]::ReadAllBytes($lockPath)
    Push-Location -LiteralPath $RepositoryRoot
    try {
        & gh aw compile backlog-groom --action-mode action --action-tag v1.2.2
        if ($LASTEXITCODE -ne 0) {
            throw "gh-aw compilation failed with exit code $LASTEXITCODE."
        }
        $hardened = ConvertTo-HardenedBacklogWorkflow -Content ([IO.File]::ReadAllText($lockPath))
        [IO.File]::WriteAllText($lockPath, $hardened, [Text.UTF8Encoding]::new($false))
    }
    catch {
        [IO.File]::WriteAllBytes($lockPath, $previous)
        throw
    }
    finally {
        Pop-Location
    }
}

if ($MyInvocation.InvocationName -ne '.') {
    Invoke-BacklogGroomCompilation -RepositoryRoot (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
}
