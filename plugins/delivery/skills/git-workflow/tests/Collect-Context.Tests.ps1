#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Describe 'Collect-Context dual Bash and PowerShell collectors' -Tag 'Unit' {
    BeforeAll {
        $script:psScriptPath = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/Collect-Context.ps1')).Path
        $script:bashScriptPath = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/collect-context.sh')).Path
        Get-Command git -ErrorAction Stop | Out-Null
        Get-Command bash -ErrorAction Stop | Out-Null

        function script:New-SyntheticGitRepo {
            param(
                [Parameter(Mandatory)]
                [string]$Path
            )

            New-Item -ItemType Directory -Path $Path -Force | Out-Null
            & git -C $Path init --quiet -b main
            if ($LASTEXITCODE -ne 0) { throw 'git init failed' }
            & git -C $Path config user.email 'test@example.invalid'
            & git -C $Path config user.name 'Test User'
            & git -C $Path config commit.gpgSign false

            Set-Content -Path (Join-Path $Path 'README.md') -Value 'baseline' -NoNewline
            & git -C $Path add -- README.md
            & git -C $Path commit --quiet -m 'chore: initial commit'
            if ($LASTEXITCODE -ne 0) { throw 'initial commit failed' }
        }

        function script:Invoke-Collector {
            param(
                [Parameter(Mandatory)]
                [ValidateSet('PowerShell', 'Bash')]
                [string]$Implementation,

                [Parameter(Mandatory)]
                [string]$RepoPath,

                [Parameter()]
                [string]$Base = 'main'
            )

            Push-Location $RepoPath
            try {
                if ($Implementation -eq 'PowerShell') {
                    $output = & $script:psScriptPath -Base $Base
                    if ($LASTEXITCODE -ne 0) { throw "PowerShell collector exited $LASTEXITCODE" }
                    return ($output -join "`n")
                }

                $output = & bash $script:bashScriptPath --base $Base
                if ($LASTEXITCODE -ne 0) { throw "Bash collector exited $LASTEXITCODE" }
                return ($output -join "`n")
            }
            finally {
                Pop-Location
            }
        }

        function script:Get-ContextSection {
            param(
                [Parameter(Mandatory)]
                [string]$Output,

                [Parameter(Mandatory)]
                [string]$SectionName
            )

            $lines = $Output -split "`r?`n"
            $inSection = $false
            $items = [System.Collections.Generic.List[string]]::new()
            foreach ($line in $lines) {
                if ($line -eq "[$SectionName]") {
                    $inSection = $true
                    continue
                }
                if ($inSection) {
                    if ($line -match '^\[.+\]$') {
                        break
                    }
                    if (-not [string]::IsNullOrWhiteSpace($line)) {
                        $null = $items.Add($line)
                    }
                }
            }
            return $items.ToArray()
        }

        function script:Get-ContextHeader {
            param(
                [Parameter(Mandatory)]
                [string]$Output,

                [Parameter(Mandatory)]
                [string]$Key
            )

            foreach ($line in ($Output -split "`r?`n")) {
                if ($line -match "^$([regex]::Escape($Key)):\s*(.*)$") {
                    return $Matches[1].Trim()
                }
            }
            return $null
        }
    }

    BeforeEach {
        $script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("collect-context-tests-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:tempRoot -Force | Out-Null
    }

    AfterEach {
        if ($script:tempRoot -and (Test-Path $script:tempRoot)) {
            Remove-Item -Path $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'returns exactly one template path with real spelling and no case-alias duplicates' {
        $repo = Join-Path $script:tempRoot 'single-template'
        New-SyntheticGitRepo -Path $repo
        $githubDir = Join-Path $repo '.github'
        New-Item -ItemType Directory -Path $githubDir -Force | Out-Null
        Set-Content -Path (Join-Path $githubDir 'PULL_REQUEST_TEMPLATE.md') -Value '# PR Template'

        $psOut = Invoke-Collector -Implementation PowerShell -RepoPath $repo
        $bashOut = Invoke-Collector -Implementation Bash -RepoPath $repo

        $psTemplates = @(Get-ContextSection -Output $psOut -SectionName 'templates')
        $bashTemplates = @(Get-ContextSection -Output $bashOut -SectionName 'templates')

        $psTemplates | Should -HaveCount 1
        $psTemplates[0] | Should -BeExactly '.github/PULL_REQUEST_TEMPLATE.md'
        ($bashTemplates -join "`n") | Should -BeExactly ($psTemplates -join "`n")
    }

    It 'discovers identical case-exact ordinal candidate sets across all standard GitHub template locations' {
        $repo = Join-Path $script:tempRoot 'all-locations'
        New-SyntheticGitRepo -Path $repo

        foreach ($relDir in @(
            '.github',
            '.github/PULL_REQUEST_TEMPLATE',
            'Docs',
            'Docs/PULL_REQUEST_TEMPLATE',
            'PULL_REQUEST_TEMPLATE'
        )) {
            New-Item -ItemType Directory -Path (Join-Path $repo $relDir) -Force | Out-Null
        }

        $expected = @(
            '.github/PULL_REQUEST_TEMPLATE.md',
            '.github/PULL_REQUEST_TEMPLATE/feature.md',
            'Docs/PULL_REQUEST_TEMPLATE/bug.md',
            'Docs/pull_request_template.md',
            'PULL_REQUEST_TEMPLATE.md',
            'PULL_REQUEST_TEMPLATE/hotfix.md'
        )
        foreach ($relFile in $expected) {
            Set-Content -Path (Join-Path $repo $relFile) -Value "# $relFile"
        }
        Set-Content -Path (Join-Path $repo '.github/PULL_REQUEST_TEMPLATE/notes.txt') -Value 'ignored non-md'

        $psTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation PowerShell -RepoPath $repo) -SectionName 'templates')
        $bashTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation Bash -RepoPath $repo) -SectionName 'templates')

        ($psTemplates -join "`n") | Should -BeExactly ($expected -join "`n")
        ($bashTemplates -join "`n") | Should -BeExactly ($expected -join "`n")
    }

    It 'excludes symlinked template files and directories pointing outside the repository root' {
        $repo = Join-Path $script:tempRoot 'symlink-repo'
        $outside = Join-Path $script:tempRoot 'outside-secret'
        New-SyntheticGitRepo -Path $repo
        New-Item -ItemType Directory -Path $outside -Force | Out-Null
        $outsideFile = Join-Path $outside 'leak.md'
        Set-Content -Path $outsideFile -Value 'outside content'

        $githubDir = Join-Path $repo '.github'
        New-Item -ItemType Directory -Path $githubDir -Force | Out-Null
        Set-Content -Path (Join-Path $githubDir 'PULL_REQUEST_TEMPLATE.md') -Value 'legitimate template'

        New-Item -ItemType SymbolicLink -Path (Join-Path $repo 'PULL_REQUEST_TEMPLATE.md') -Target $outsideFile | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $githubDir 'PULL_REQUEST_TEMPLATE') -Target $outside | Out-Null
        New-Item -ItemType SymbolicLink -Path (Join-Path $repo 'docs') -Target $outside | Out-Null

        $psTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation PowerShell -RepoPath $repo) -SectionName 'templates')
        $bashTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation Bash -RepoPath $repo) -SectionName 'templates')

        $psTemplates | Should -HaveCount 1
        $psTemplates[0] | Should -BeExactly '.github/PULL_REQUEST_TEMPLATE.md'
        ($bashTemplates -join "`n") | Should -BeExactly ($psTemplates -join "`n")
    }

    It 'returns an empty templates section when no PR template exists' {
        $repo = Join-Path $script:tempRoot 'no-template'
        New-SyntheticGitRepo -Path $repo

        $psTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation PowerShell -RepoPath $repo) -SectionName 'templates')
        $bashTemplates = @(Get-ContextSection -Output (Invoke-Collector -Implementation Bash -RepoPath $repo) -SectionName 'templates')

        $psTemplates | Should -HaveCount 0
        $bashTemplates | Should -HaveCount 0
    }

    It 'reports branch_needs_push false at zero commits ahead with missing upstream and true once ahead' {
        $repo = Join-Path $script:tempRoot 'push-state'
        New-SyntheticGitRepo -Path $repo
        & git -C $repo checkout --quiet -b feat/test-branch

        foreach ($impl in @('PowerShell', 'Bash')) {
            $outZero = Invoke-Collector -Implementation $impl -RepoPath $repo -Base 'main'
            Get-ContextHeader -Output $outZero -Key 'ahead_count' | Should -Be '0'
            Get-ContextHeader -Output $outZero -Key 'push_state' | Should -Be 'missing'
            Get-ContextHeader -Output $outZero -Key 'branch_needs_push' | Should -Be 'false'
        }

        Set-Content -Path (Join-Path $repo 'feature.txt') -Value 'one commit'
        & git -C $repo add -- feature.txt
        & git -C $repo commit --quiet -m 'feat: add feature file'

        foreach ($impl in @('PowerShell', 'Bash')) {
            $outAhead = Invoke-Collector -Implementation $impl -RepoPath $repo -Base 'main'
            Get-ContextHeader -Output $outAhead -Key 'ahead_count' | Should -Be '1'
            Get-ContextHeader -Output $outAhead -Key 'push_state' | Should -Be 'missing'
            Get-ContextHeader -Output $outAhead -Key 'branch_needs_push' | Should -Be 'true'
        }
    }

    It 'performs zero Git mutations and leaves .git/index unchanged even when file stats need refresh' {
        $repo = Join-Path $script:tempRoot 'read-only-index'
        New-SyntheticGitRepo -Path $repo

        # Shift file mtime so an unlocked git status would refresh and rewrite .git/index.
        $readme = Join-Path $repo 'README.md'
        (Get-Item $readme).LastWriteTimeUtc = (Get-Date).ToUniversalTime().AddMinutes(5)

        $indexPath = Join-Path $repo '.git/index'
        foreach ($impl in @('PowerShell', 'Bash')) {
            $headBefore = (& git -C $repo rev-parse HEAD)
            $refsBefore = (& git -C $repo show-ref) -join "`n"
            $statusBefore = (& git -C $repo --no-optional-locks status --porcelain=v1) -join "`n"
            $readmeBefore = Get-Content -Path $readme -Raw
            $indexHashBefore = (Get-FileHash -Path $indexPath -Algorithm SHA256).Hash

            $null = Invoke-Collector -Implementation $impl -RepoPath $repo -Base 'main'

            (Get-FileHash -Path $indexPath -Algorithm SHA256).Hash | Should -BeExactly $indexHashBefore
            (& git -C $repo rev-parse HEAD) | Should -BeExactly $headBefore
            ((& git -C $repo show-ref) -join "`n") | Should -BeExactly $refsBefore
            ((& git -C $repo --no-optional-locks status --porcelain=v1) -join "`n") | Should -BeExactly $statusBefore
            (Get-Content -Path $readme -Raw) | Should -BeExactly $readmeBefore
        }
    }
}
