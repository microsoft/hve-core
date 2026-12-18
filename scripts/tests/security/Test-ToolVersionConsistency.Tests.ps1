#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../security/Test-ToolVersionConsistency.ps1')

    $script:Amd = 'a' * 64
    $script:Arm = 'b' * 64
    $script:Wheel = 'c' * 64
    $script:Digest = 'sha256:' + ('d' * 64)

    function script:New-Manifest {
        param([object[]]$ExtraTools = @())
        $tools = @(
            [ordered]@{
                name = 'gitleaks'; repo = 'gitleaks/gitleaks'; version = '8.30.0'; verification = 'published-checksums'; envPrefix = 'GITLEAKS'
                sha256ByArch = @{ linux_amd64 = $script:Amd; linux_arm64 = $script:Arm }
                assetTemplateByArch = @{ linux_amd64 = 'https://x/{version}/amd64'; linux_arm64 = 'https://x/{version}/arm64' }
            }
            [ordered]@{
                name = 'uv'; repo = 'astral-sh/uv'; version = '0.10.9'; verification = 'published-checksums'; envPrefix = 'UV'
                sha256ByArch = @{ linux_amd64 = $script:Amd; linux_arm64 = $script:Arm }
                assetTemplateByArch = @{ linux_amd64 = 'https://x/{version}/amd64'; linux_arm64 = 'https://x/{version}/arm64' }
            }
            [ordered]@{
                name = 'vscode-cli'; repo = 'microsoft/vscode'; version = '1.139.0'; verification = 'published-checksums'; envPrefix = 'VSCODE_CLI'
                registry = 'vscode-update'; commit = '2242ebbb54efeeb0129e08e919e7e8d43033cd83'; sha256ByArch = @{ linux_amd64 = $script:Wheel }
            }
            [ordered]@{ name = 'gh-aw'; repo = 'github/gh-aw'; version = '0.86.2'; verification = 'published-checksums'; envPrefix = 'GH_AW'
                sha256ByArch = @{ linux_amd64 = $script:Amd }; assetTemplateByArch = @{ linux_amd64 = 'https://x/{version}/amd64' }
            }
            [ordered]@{ name = 'gh-aw-firewall'; repo = 'github/gh-aw-firewall'; version = '0.27.44'; verification = 'oci-digest'; images = @{ agent = $script:Digest } }
        ) + $ExtraTools
        return [ordered]@{ tools = $tools }
    }

    function script:New-Repo {
        param([hashtable]$Files = @{}, [object]$Manifest = (New-Manifest))
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString())
        New-Item -ItemType Directory -Path (Join-Path $root 'scripts/security') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root '.github/workflows') -Force | Out-Null
        $Manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $root 'scripts/security/tool-checksums.json') -Encoding utf8
        foreach ($relative in $Files.Keys) {
            $path = Join-Path $root $relative
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value $Files[$relative] -Encoding utf8
        }
        return $root
    }

    function script:Invoke-Check {
        param([string]$Root, [string]$Sarif)
        return Invoke-ToolVersionConsistency -RepoRoot $Root -SarifPath $Sarif
    }
}

Describe 'Manifest validation' -Tag 'Unit' {
    It 'accepts a well-formed manifest' {
        (Invoke-Check (New-Repo)).Findings | Should -BeNullOrEmpty
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'a bad verification'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'trust-me'; sha256ByArch = @{ linux_amd64 = ('e' * 64) } }; Pattern = 'verification' }
        @{ Name = 'a v-prefixed version'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = 'v1.0.0'; verification = 'pypi'; package = 'p'; sha256ByArch = @{ linux_amd64 = ('e' * 64) } }; Pattern = 'must not start with v' }
        @{ Name = 'a short digest'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'pypi'; package = 'p'; sha256ByArch = @{ linux_amd64 = 'abc' } }; Pattern = '64 lowercase hex' }
        @{ Name = 'missing attestation details'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'attestation'; sha256ByArch = @{ linux_amd64 = ('e' * 64) }; assetTemplateByArch = @{ linux_amd64 = 'u' } }; Pattern = 'attestation.repo' }
        @{ Name = 'a missing asset template'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'release-digest'; sha256ByArch = @{ linux_amd64 = ('e' * 64) } }; Pattern = 'assetTemplateByArch' }
        @{ Name = 'an image without a digest'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'oci-digest'; images = @{ x = 'latest' } }; Pattern = 'sha256: digest' }
        @{ Name = 'a duplicate envPrefix'; Tool = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'pypi'; package = 'p'; envPrefix = 'UV'; sha256ByArch = @{ linux_amd64 = ('e' * 64) } }; Pattern = 'duplicate envPrefix' }
    ) {
        $result = Invoke-Check (New-Repo -Manifest (New-Manifest -ExtraTools @($Tool)))
        $result.ExitCode | Should -Be 1
        $result.Findings.RuleId | Should -Contain 'tool-version/manifest-invalid'
        ($result.Findings.Message -join ' ') | Should -Match $Pattern
    }
}

Describe 'File checks' -Tag 'Unit' {
    It 'passes matching versions and checksums in workflows, actions, and devcontainer scripts' {
        $files = @{
            '.github/workflows/scan.yml'          = "env:`n  GITLEAKS_VERSION: '8.30.0'`n  GITLEAKS_SHA256: '$($script:Amd)'"
            '.github/actions/setup/action.yml'    = "env:`n  UV_VERSION: 0.10.9`n  UV_X86_64_SHA256: $($script:Amd)`n  UV_AARCH64_SHA256: $($script:Arm)"
            '.devcontainer/scripts/on-create.sh'  = "GITLEAKS_VERSION=`"8.30.0`"`nGITLEAKS_SHA256=`"$($script:Arm)`""
        }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.Findings | Should -BeNullOrEmpty
        @($result.ScannedFiles).Count | Should -Be 3
    }

    It 'reports a version and checksum that drifted' {
        $files = @{ '.devcontainer/scripts/on-create.sh' = "GITLEAKS_VERSION=`"8.18.2`"`nGITLEAKS_SHA256=`"$('f' * 64)`"" }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.ExitCode | Should -Be 1
        ($result.Findings.RuleId | Sort-Object) -join ',' | Should -Be 'tool-version/checksum-mismatch,tool-version/version-mismatch'
        ($result.Findings | Where-Object RuleId -EQ 'tool-version/version-mismatch').Line | Should -Be 1
        ($result.Findings | Where-Object RuleId -EQ 'tool-version/checksum-mismatch').Line | Should -Be 2
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'swapped arch-suffixed checksums'; Content = "env:`n  UV_X86_64_SHA256: '$('b' * 64)'`n  UV_AARCH64_SHA256: '$('a' * 64)'"; Lines = @(2, 3) }
        @{ Name = 'swapped checksums in per-arch branches'; Content = "if [[ `"`${ARCH}`" == `"x86_64`" ]]; then`n  GITLEAKS_SHA256=`"$('b' * 64)`"`nelif [[ `"`${ARCH}`" == `"aarch64`" ]]; then`n  GITLEAKS_SHA256=`"$('a' * 64)`"`nfi"; Lines = @(2, 4) }
    ) {
        $result = Invoke-Check (New-Repo -Files @{ '.devcontainer/scripts/on-create.sh' = $Content })
        $result.ExitCode | Should -Be 1
        @($result.Findings | Where-Object RuleId -EQ 'tool-version/checksum-mismatch').Line | Should -Be $Lines
        ($result.Findings.Message -join ' ') | Should -Match 'for linux_(amd64|arm64)'
    }

    It 'passes checksums that match their per-arch branches' {
        $content = "if [[ `"`${ARCH}`" == `"x86_64`" ]]; then`n  GITLEAKS_ARCH=`"x64`"`n  GITLEAKS_SHA256=`"$($script:Amd)`"`nelif [[ `"`${ARCH}`" == `"aarch64`" ]]; then`n  GITLEAKS_ARCH=`"arm64`"`n  GITLEAKS_SHA256=`"$($script:Arm)`"`nfi"
        (Invoke-Check (New-Repo -Files @{ '.devcontainer/scripts/on-create.sh' = $content })).Findings | Should -BeNullOrEmpty
    }

    It 'matches architecture tokens delimited by underscores' {
        $content = "case `"`${TARGET}`" in`n  linux_amd64)`n    GITLEAKS_SHA256=`"$($script:Amd)`"`n    ;;`n  linux_arm64)`n    GITLEAKS_SHA256=`"$($script:Arm)`"`n    ;;`nesac"
        (Invoke-Check (New-Repo -Files @{ '.devcontainer/scripts/on-create.sh' = $content })).Findings | Should -BeNullOrEmpty
    }

    It 'ignores non-arch checksums that share a prefix' {
        $files = @{ '.github/workflows/demo.yml' = "env:`n  UV_CACHE_SHA256: $('f' * 64)" }
        (Invoke-Check (New-Repo -Files $files)).Findings | Should -BeNullOrEmpty
    }

    It 'reports an unregistered tool pinned with a checksum' {
        $files = @{ '.github/workflows/new.yml' = "env:`n  TRIVY_VERSION: '0.60.0'`n  TRIVY_SHA256: $('f' * 64)" }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.Findings.RuleId | Should -Be 'tool-version/unregistered-tool'
        $result.Findings.Message | Should -Match 'TRIVY'
    }

    It 'does not treat a data version without a checksum as a tool' {
        $files = @{ '.github/workflows/release.yml' = "env:`n  RELEASE_VERSION: 1.2.3" }
        (Invoke-Check (New-Repo -Files $files)).Findings | Should -BeNullOrEmpty
    }

    It 'reports a download URL that does not use the manifest commit' {
        $files = @{ '.github/workflows/demo.yml' = "env:`n  VSCODE_CLI_URL: https://example/stable/0000000000000000000000000000000000000000/cli.tar.gz`n  VSCODE_CLI_SHA256: $($script:Wheel)" }
        (Invoke-Check (New-Repo -Files $files)).Findings.RuleId | Should -Be 'tool-version/commit-mismatch'
    }

    It 'reports any astral-sh/setup-uv step: <Name>' -ForEach @(
        @{ Name = 'matching version'; Uses = 'astral-sh/setup-uv@0123456789abcdef0123456789abcdef01234567 # v10'; With = "        with:`n          version: `"0.10.9`"" }
        @{ Name = 'no with block'; Uses = 'astral-sh/setup-uv@0123456789abcdef0123456789abcdef01234567 # v10'; With = '' }
        @{ Name = 'quoted tag ref'; Uses = "'astral-sh/setup-uv@v7'"; With = '' }
    ) {
        $workflow = "jobs:`n  a:`n    steps:`n      - name: Setup uv`n        uses: $Uses`n$With`n      - name: Next step`n        run: echo hi"
        $result = Invoke-Check (New-Repo -Files @{ '.github/workflows/py.yml' = $workflow })
        @($result.Findings.RuleId) | Should -Be @('tool-version/unpinned-install')
        $result.Findings.Line | Should -Be 5
        $result.Findings.Message | Should -Match '\$/\.github/actions/setup-uv'
    }

    It 'accepts the local setup-uv composite and similarly named actions' {
        $workflow = "jobs:`n  a:`n    steps:`n      - uses: $/.github/actions/setup-uv`n      - uses: ./.github/actions/setup-uv`n      - uses: astral-sh/setup-uv-extra@0123456789abcdef0123456789abcdef01234567`n      - run: echo astral-sh/setup-uv"
        (Invoke-Check (New-Repo -Files @{ '.github/workflows/py.yml' = $workflow })).Findings | Should -BeNullOrEmpty
    }

    It 'checks the gh-aw compiler version and firewall images in lock files' {
        $lock = "# gh-aw-metadata: {`"compiler_version`":`"v0.86.1`"}`nimage: ghcr.io/github/gh-aw-firewall/agent:0.27.44@sha256:$('0' * 64)`nimage2: ghcr.io/github/gh-aw-firewall/agent:0.27.40"
        $result = Invoke-Check (New-Repo -Files @{ '.github/workflows/x.lock.yml' = $lock })
        @($result.Findings).Count | Should -Be 3
        ($result.Findings.Message -join ' ') | Should -Match 'Compiled with gh-aw 0.86.1'
        @($result.Findings | Where-Object RuleId -EQ 'tool-version/image-mismatch').Count | Should -Be 2
    }

    It 'accepts a matching lock file' {
        $lock = "# gh-aw-metadata: {`"compiler_version`":`"v0.86.2`"}`nimage: ghcr.io/github/gh-aw-firewall/agent:0.27.44@$($script:Digest)`nimage2: ghcr.io/github/gh-aw-firewall/agent:0.27.44"
        (Invoke-Check (New-Repo -Files @{ '.github/workflows/x.lock.yml' = $lock })).Findings | Should -BeNullOrEmpty
    }

    It 'does not apply env checks inside lock files' {
        $lock = "env:`n  GITLEAKS_VERSION: 1.0.0"
        (Invoke-Check (New-Repo -Files @{ '.github/workflows/x.lock.yml' = $lock })).Findings | Should -BeNullOrEmpty
    }

    It 'checks the Copilot CLI install version in lock files: <Name>' -ForEach @(
        @{ Name = 'no version'; Run = 'run: bash "${RUNNER_TEMP}/gh-aw/actions/install_copilot_cli.sh"'; Rule = 'tool-version/unpinned-install' }
        @{ Name = 'only a flag'; Run = 'run: bash "${RUNNER_TEMP}/gh-aw/actions/install_copilot_cli.sh" --rootless'; Rule = 'tool-version/unpinned-install' }
        @{ Name = 'another version'; Run = 'run: bash "${RUNNER_TEMP}/gh-aw/actions/install_copilot_cli.sh" 1.0.90'; Rule = 'tool-version/version-mismatch' }
        @{ Name = 'the pinned version'; Run = 'run: bash "${RUNNER_TEMP}/gh-aw/actions/install_copilot_cli.sh" 1.0.87 --rootless'; Rule = $null }
    ) {
        $cli = [ordered]@{ name = 'copilot-cli'; repo = 'github/copilot-cli'; version = '1.0.87'; verification = 'published-checksums'
            sha256ByArch = @{ linux_amd64 = $script:Amd }; assetTemplateByArch = @{ linux_amd64 = 'https://x/{version}/amd64' }
        }
        $lock = "jobs:`n  agent:`n    steps:`n      - name: Install GitHub Copilot CLI`n        $Run"
        $result = Invoke-Check (New-Repo -Manifest (New-Manifest -ExtraTools @($cli)) -Files @{ '.github/workflows/x.lock.yml' = $lock })
        if ($Rule) {
            $result.Findings.RuleId | Should -Be $Rule
            $result.Findings.Line | Should -Be 5
        }
        else {
            $result.Findings | Should -BeNullOrEmpty
        }
    }
}

Describe 'Runtime checks' -Tag 'Unit' {
    BeforeAll {
        $script:Versions = @{ '.node-version' = '24.21.0'; '.python-version' = '3.12.15' }
    }

    It 'accepts version-file inputs, a matching literal, and matching devcontainer features' {
        $workflow = @"
jobs:
  build:
    steps:
      - name: Setup Node.js
        uses: actions/setup-node@0000000000000000000000000000000000000000 # v7.0.0
        with:
          node-version-file: .node-version
      - uses: actions/setup-python@0000000000000000000000000000000000000000 # v7.0.0
        with:
          python-version-file: ./.python-version
  publish:
    steps:
      - uses: actions/setup-node@0000000000000000000000000000000000000000 # v7.0.0
        with:
          node-version: "24.21.0"
"@
        $devcontainer = '{ "features": { "ghcr.io/devcontainers/features/node:1": { "version": "24.21.0" }, "ghcr.io/devcontainers/features/python:1": { "version": "3.12.15", "installTools": false } } }'
        $result = Invoke-Check (New-Repo -Files ($script:Versions + @{ '.github/workflows/ci.yml' = $workflow; '.devcontainer/devcontainer.json' = $devcontainer }))
        $result.Findings | Should -BeNullOrEmpty
        $result.ScannedFiles | Should -Contain '.devcontainer/devcontainer.json'
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'a floating literal'; With = "        with:`n          node-version: '24'"; Rule = 'tool-version/runtime-mismatch'; Pattern = 'pins node 24 but' }
        @{ Name = 'another version file'; With = "        with:`n          node-version-file: package.json"; Rule = 'tool-version/runtime-mismatch'; Pattern = 'reads package.json' }
        @{ Name = 'an expression'; With = "        with:`n          node-version: `${{ matrix.node }}"; Rule = 'tool-version/runtime-mismatch'; Pattern = 'matrix.node' }
        @{ Name = 'no version input'; With = "        with:`n          cache: npm"; Rule = 'tool-version/runtime-unpinned'; Pattern = 'sets no version' }
    ) {
        $workflow = "jobs:`n  build:`n    steps:`n      - name: Setup`n        uses: actions/setup-node@0000000000000000000000000000000000000000`n$With"
        $result = Invoke-Check (New-Repo -Files ($script:Versions + @{ '.github/workflows/ci.yml' = $workflow }))
        $result.ExitCode | Should -Be 1
        @($result.Findings).Count | Should -Be 1
        $result.Findings[0].RuleId | Should -Be $Rule
        $result.Findings[0].Message | Should -Match ([regex]::Escape($Pattern))
        $result.Findings[0].Line | Should -Be 5
    }

    It 'does not attribute a later step input to a setup step' {
        $workflow = @"
jobs:
  build:
    steps:
      - uses: actions/setup-python@0000000000000000000000000000000000000000
      - uses: example/other@0000000000000000000000000000000000000000
        with:
          python-version-file: .python-version
"@
        $result = Invoke-Check (New-Repo -Files ($script:Versions + @{ '.github/workflows/ci.yml' = $workflow }))
        @($result.Findings).RuleId | Should -Be @('tool-version/runtime-unpinned')
    }

    It 'checks setup steps in lock files and composite actions' {
        $step = "      - uses: actions/setup-node@0000000000000000000000000000000000000000`n        with:`n          node-version: '24'"
        $files = $script:Versions + @{
            '.github/workflows/x.lock.yml'     = "jobs:`n  agent:`n    steps:`n$step"
            '.github/actions/setup/action.yml' = "runs:`n  using: composite`n  steps:`n$step"
        }
        $result = Invoke-Check (New-Repo -Files $files)
        @($result.Findings | Where-Object RuleId -EQ 'tool-version/runtime-mismatch').Count | Should -Be 2
    }

    It 'reports a malformed version file and treats its setup steps as unpinned' {
        $workflow = "jobs:`n  build:`n    steps:`n      - uses: actions/setup-python@0000000000000000000000000000000000000000`n        with:`n          python-version-file: .python-version"
        $result = Invoke-Check (New-Repo -Files @{ '.node-version' = '24.21.0'; '.python-version' = '3.12'; '.github/workflows/ci.yml' = $workflow })
        $result.Findings.RuleId | Should -Contain 'tool-version/runtime-invalid'
        $result.Findings.RuleId | Should -Contain 'tool-version/runtime-unpinned'
    }

    It 'reports a devcontainer feature that differs from the version file' {
        $devcontainer = "{`n  `"features`": {`n    `"ghcr.io/devcontainers/features/python:1`": { `"version`": `"3.11`" }`n  }`n}"
        $result = Invoke-Check (New-Repo -Files ($script:Versions + @{ '.devcontainer/devcontainer.json' = $devcontainer }))
        @($result.Findings).Count | Should -Be 1
        $result.Findings[0].RuleId | Should -Be 'tool-version/runtime-mismatch'
        $result.Findings[0].Message | Should -Match 'uses 3\.11 but needs 3\.12\.15'
        $result.Findings[0].Line | Should -Be 3
    }

    It 'accepts pyproject.toml, uv.lock, and PEP 723 headers matching .python-version' {
        $files = $script:Versions + @{
            'plugins/base/skills/demo/pyproject.toml'  = "[project]`nname = `"demo`"`nrequires-python = `">=3.12`""
            'plugins/base/skills/demo/uv.lock'         = "version = 1`nrequires-python = `">=3.12`""
            'plugins/base/skills/demo/scripts/cli.py'  = "# /// script`n# requires-python = `">=3.12`"`n# ///`n"
            'plugins/base/skills/exact/pyproject.toml' = "[project]`nname = `"exact`"`nrequires-python = `"==3.12.*`""
            'plugins/base/skills/exact/uv.lock'        = "version = 1`nrequires-python = `"==3.12.*`""
            'plugins/base/skills/exact/scripts/lib.py' = 'requires = ">=3.11"'
        }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.Findings | Should -BeNullOrEmpty
        $result.ScannedFiles | Should -Contain 'plugins/base/skills/demo/pyproject.toml'
        $result.ScannedFiles | Should -Contain 'plugins/base/skills/demo/scripts/cli.py'
    }

    It 'reports Python requires-python drift for <Name>' -ForEach @(
        @{ Name = 'stale pyproject.toml'; Files = @{ 'plugins/x/pyproject.toml' = "[project]`nname = `"x`"`nrequires-python = `">=3.11`"" }; File = 'plugins/x/pyproject.toml'; Line = 3; Pattern = 'older than \.python-version floor 3\.12' }
        @{ Name = 'missing pyproject.toml requires-python'; Files = @{ 'plugins/x/pyproject.toml' = "[project]`nname = `"x`"" }; File = 'plugins/x/pyproject.toml'; Line = 1; Pattern = 'omits requires-python' }
        @{ Name = 'stale uv.lock'; Files = @{ 'plugins/x/uv.lock' = "version = 1`nrequires-python = `">=3.11`"" }; File = 'plugins/x/uv.lock'; Line = 2; Pattern = 'older than \.python-version floor 3\.12' }
        @{ Name = 'uv.lock mismatching pyproject.toml'; Files = @{ 'plugins/x/pyproject.toml' = "[project]`nrequires-python = `">=3.12`""; 'plugins/x/uv.lock' = "version = 1`nrequires-python = `">=3.13`"" }; File = 'plugins/x/uv.lock'; Line = 2; Pattern = 'differs from pyproject\.toml' }
        @{ Name = 'stale PEP 723 script header'; Files = @{ 'plugins/x/scripts/cli.py' = "#!/usr/bin/env python3`n# /// script`n# requires-python = `">=3.11`"`n# ///`n" }; File = 'plugins/x/scripts/cli.py'; Line = 3; Pattern = 'older than \.python-version floor 3\.12' }
    ) {
        $result = Invoke-Check (New-Repo -Files ($script:Versions + $Files))
        $result.ExitCode | Should -Be 1
        @($result.Findings).Count | Should -Be 1
        $result.Findings[0].RuleId | Should -Be 'tool-version/runtime-mismatch'
        $result.Findings[0].File | Should -Be $File
        $result.Findings[0].Line | Should -Be $Line
        $result.Findings[0].Message | Should -Match $Pattern
    }

    It 'dynamically enforces future .python-version bumps against >=3.12' {
        $files = @{
            '.node-version'          = '24.21.0'
            '.python-version'        = '3.13.0'
            'plugins/x/pyproject.toml' = "[project]`nrequires-python = `">=3.12`""
        }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.ExitCode | Should -Be 1
        $result.Findings[0].RuleId | Should -Be 'tool-version/runtime-mismatch'
        $result.Findings[0].Message | Should -Match 'older than \.python-version floor 3\.13'
    }

    It 'accepts matching SKILL.md compatibility, Python doc floors, and unrelated non-Python versions' {
        $files = $script:Versions + @{
            'plugins/base/skills/demo/SKILL.md'        = "---`nname: demo`ncompatibility: 'Requires Python 3.12+ and uv'`n---`nUse Python 3.12 or later.`nShapely requires GEOS >= 3.11.`n"
            'plugins/base/skills/demo/references/r.md' = "Requires Python >= 3.12.`nHistorical note: Python 3.10 added match syntax.`nControl 3.11 explains meaning.`n"
            'docs/getting-started/guide.md'            = "| Python 3.12+ | With uv |`n"
            'README.md'                                = "Example: Python 3.11+ outside plugins and docs.`n"
        }
        $result = Invoke-Check (New-Repo -Files $files)
        $result.Findings | Should -BeNullOrEmpty
        $result.ScannedFiles | Should -Contain 'plugins/base/skills/demo/SKILL.md'
        $result.ScannedFiles | Should -Contain 'plugins/base/skills/demo/references/r.md'
        $result.ScannedFiles | Should -Contain 'docs/getting-started/guide.md'
        $result.ScannedFiles | Should -Not -Contain 'README.md'
    }

    It 'reports stale Python doc floors for <Name>' -ForEach @(
        @{ Name = 'SKILL.md compatibility frontmatter'; Files = @{ 'plugins/x/skills/a/SKILL.md' = "---`nname: a`ncompatibility: 'Requires Python 3.11+ and uv'`n---`nBody text.`n" }; File = 'plugins/x/skills/a/SKILL.md'; Line = 3; Pattern = 'compatibility states Python 3\.11.*floor 3\.12' }
        @{ Name = 'SKILL.md compatibility without plus'; Files = @{ 'plugins/x/skills/a/SKILL.md' = "---`nname: a`ncompatibility: 'Requires Python 3.11'`n---`nBody text.`n" }; File = 'plugins/x/skills/a/SKILL.md'; Line = 3; Pattern = 'compatibility states Python 3\.11.*floor 3\.12' }
        @{ Name = 'skill reference Python X.Y or later'; Files = @{ 'plugins/x/skills/a/references/cli.md' = "# CLI`nRequires Python 3.11 or later.`n" }; File = 'plugins/x/skills/a/references/cli.md'; Line = 2; Pattern = 'Documents Python 3\.11.*floor 3\.12' }
        @{ Name = 'docs Python X.Y+ requirement'; Files = @{ 'docs/getting-started/tool.md' = "# Tool`n`n| Python 3.11+ | With uv |`n" }; File = 'docs/getting-started/tool.md'; Line = 3; Pattern = 'Documents Python 3\.11.*floor 3\.12' }
        @{ Name = 'docs Python >=X.Y requirement'; Files = @{ 'docs/agents/demo.md' = "# Demo`nRun with Python >= 3.11.`n" }; File = 'docs/agents/demo.md'; Line = 2; Pattern = 'Documents Python 3\.11.*floor 3\.12' }
    ) {
        $result = Invoke-Check (New-Repo -Files ($script:Versions + $Files))
        $result.ExitCode | Should -Be 1
        @($result.Findings).Count | Should -Be 1
        $result.Findings[0].RuleId | Should -Be 'tool-version/runtime-mismatch'
        $result.Findings[0].File | Should -Be $File
        $result.Findings[0].Line | Should -Be $Line
        $result.Findings[0].Message | Should -Match $Pattern
    }
}

Describe 'Lock project checks' -Tag 'Unit' {
    BeforeAll {
        $script:Wheel = 'e' * 64
        $script:LockTool = [ordered]@{
            name = 'pip-audit'; repo = 'pypa/pip-audit'; version = '2.10.0'; verification = 'pypi'; registry = 'pypi'; package = 'pip-audit'
            lockProject = 'scripts/tools/pip-audit'; sha256ByArch = @{ linux_amd64 = $script:Wheel }
        }
        function script:New-LockFiles {
            param([string]$Pin = 'pip-audit==2.10.0', [string]$Locked = '2.10.0', [string]$Digest = $script:Wheel)
            return @{
                'scripts/tools/pip-audit/pyproject.toml' = "[project]`nname = `"x`"`ndependencies = [`n    `"$Pin`",`n]"
                'scripts/tools/pip-audit/uv.lock'        = "version = 1`n`n[[package]]`nname = `"pip-audit`"`nversion = `"$Locked`"`nwheels = [`n    { url = `"https://x`", hash = `"sha256:$Digest`" },`n]"
            }
        }
    }

    It 'accepts a lock project that pins the manifest version and digest' {
        $result = Invoke-Check (New-Repo -Manifest (New-Manifest -ExtraTools @($script:LockTool)) -Files (New-LockFiles))
        $result.Findings | Should -BeNullOrEmpty
        $result.ScannedFiles | Should -Contain 'scripts/tools/pip-audit/uv.lock'
    }

    It 'reports <Name>' -ForEach @(
        @{ Name = 'a pyproject pin that differs'; Files = @{ Pin = 'pip-audit==2.9.0' }; Rule = 'tool-version/version-mismatch'; File = 'scripts/tools/pip-audit/pyproject.toml' }
        @{ Name = 'a pyproject range'; Files = @{ Pin = 'pip-audit>=2.10' }; Rule = 'tool-version/version-mismatch'; File = 'scripts/tools/pip-audit/pyproject.toml' }
        @{ Name = 'a lock that resolves another version'; Files = @{ Locked = '2.10.1' }; Rule = 'tool-version/version-mismatch'; File = 'scripts/tools/pip-audit/uv.lock' }
        @{ Name = 'a lock without the manifest digest'; Files = @{ Digest = ('f' * 64) }; Rule = 'tool-version/checksum-mismatch'; File = 'scripts/tools/pip-audit/uv.lock' }
    ) {
        $result = Invoke-Check (New-Repo -Manifest (New-Manifest -ExtraTools @($script:LockTool)) -Files (New-LockFiles @Files))
        @($result.Findings).Count | Should -Be 1
        $result.Findings[0].RuleId | Should -Be $Rule
        $result.Findings[0].File | Should -Be $File
    }

    It 'reports a missing lock project and a lockProject on a non-PyPI tool' {
        $bad = [ordered]@{ name = 't'; repo = 'o/r'; version = '1.0.0'; verification = 'published-checksums'; lockProject = 'scripts/tools/t'
            sha256ByArch = @{ linux_amd64 = ('e' * 64) }; assetTemplateByArch = @{ linux_amd64 = 'u' } }
        $result = Invoke-Check (New-Repo -Manifest (New-Manifest -ExtraTools @($script:LockTool, $bad)))
        ($result.Findings | Where-Object RuleId -EQ 'tool-version/manifest-invalid').Message -join ' ' | Should -Match "needs registry 'pypi'"
        ($result.Findings | Where-Object RuleId -EQ 'tool-version/manifest-invalid').Message -join ' ' | Should -Match 'needs pyproject.toml and uv.lock'
    }
}

Describe 'SARIF output' -Tag 'Unit' {
    It 'writes every rule and each finding to SARIF' {
        $sarif = Join-Path $TestDrive 'out/tool.sarif'
        $files = @{ '.devcontainer/scripts/on-create.sh' = 'GITLEAKS_VERSION="8.18.2"' }
        $null = Invoke-Check -Root (New-Repo -Files $files) -Sarif $sarif
        $doc = Get-Content -Raw $sarif | ConvertFrom-Json
        $doc.runs[0].tool.driver.name | Should -Be 'hve-tool-version-consistency'
        @($doc.runs[0].tool.driver.rules).Count | Should -Be 10
        @($doc.runs[0].results).Count | Should -Be 1
        $doc.runs[0].results[0].locations[0].physicalLocation.artifactLocation.uri | Should -Be '.devcontainer/scripts/on-create.sh'
    }
}

Describe 'Repository' -Tag 'Unit' {
    # Mirrors tool-version-consistency-scan.yml: every finding fails unless a tracked
    # exception in security/code-scanning-exceptions.yml excuses it.
    It 'has no tool version drift that a tracked exception does not excuse' {
        $root = Join-Path $PSScriptRoot '../../..'
        $sarif = Join-Path $TestDrive 'tool-version-consistency.sarif'
        $null = Invoke-ToolVersionConsistency -RepoRoot $root -SarifPath $sarif

        . (Join-Path $PSScriptRoot '../../security/Test-CodeQLSarifThreshold.ps1')
        $gate = Invoke-CodeQLSarifGate -SarifPath $sarif -Threshold All `
            -ExceptionsPath (Join-Path $root 'security/code-scanning-exceptions.yml') `
            -SummaryPath (Join-Path $TestDrive 'summary.md')

        @(
            @($gate.Failing | ForEach-Object { "$($_.Path):$($_.Line) $($_.RuleId)" })
            @($gate.ExceptionErrors)
            @($gate.InputErrors)
        ) | Should -BeNullOrEmpty
    }
}
