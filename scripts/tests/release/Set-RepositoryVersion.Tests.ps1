#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../release/Set-RepositoryVersion.ps1') -Version '0.0.0'
    Mock Write-Host {}

    function New-VersionFixture {
        <#
        .SYNOPSIS
            Builds a repository fixture holding every version-tracked file.
        #>
        param(
            [string]$Root,
            [string]$Version = '1.2.3'
        )

        $files = @{
            'package.json'                              = @"
{
  "metadata": {
    "version": "0.1.0"
  },
  "name": "fixture",
  "version": "$Version",
  "private": true,
  "devDependencies": {
    "left-pad": "1.2.3"
  }
}
"@
            'package-lock.json'                         = @"
{
  "name": "fixture",
  "version": "$Version",
  "lockfileVersion": 3,
  "requires": true,
  "packages": {
    "": {
      "name": "fixture",
      "version": "$Version",
      "license": "MIT",
      "devDependencies": {
        "left-pad": "1.2.3"
      }
    },
    "node_modules/left-pad": {
      "version": "1.2.3",
      "resolved": "https://registry.npmjs.org/left-pad/-/left-pad-1.2.3.tgz"
    }
  }
}
"@
            'extension/templates/package.template.json' = @"
{
  "name": "hve-core",
  "displayName": "HVE Core",
  "version": "$Version",
  "publisher": "ise-hve-essentials"
}
"@
            'plugin.json'                               = @"
{
  "name": "hve-core",
  "description": "Fixture plugin",
  "version": "$Version",
  "agents": [],
  "commands": [],
  "rules": [],
  "skills": []
}
"@
            'fixture/nested/plugin.json'                = @"
{ "name": "focus", "version": "$Version", "description": "Focused fixture" }
"@
            '.github/plugin/marketplace.json'           = @"
{
  "name": "hve-core",
  "metadata": {
    "description": "HVE Core",
    "version": "$Version"
  },
  "owner": {
    "name": "Microsoft"
  },
  "plugins": [
    { "name": "focus", "source": "./fixture/nested", "version": "$Version" },
    {
      "name": "hve-core",
      "source": ".",
      "description": "Fixture plugin",
      "version": "$Version"
    }
  ]
}
"@
            '.release-please-manifest.json'             = @"
{
  ".": "$Version"
}
"@
        }

        foreach ($relative in $files.Keys) {
            $path = Join-Path $Root $relative
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            Set-Content -LiteralPath $path -Value ($files[$relative] + "`n") -Encoding UTF8 -NoNewline
        }

        return $Root
    }

    function Get-FixtureInventory {
        <#
        .SYNOPSIS
            Maps every fixture file to its content hash.
        #>
        param([string]$Root)

        $inventory = [ordered]@{}
        foreach ($file in (Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName)) {
            $relative = $file.FullName.Substring($Root.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar)
            $inventory[$relative] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
        return $inventory
    }
}

Describe 'Set-RepositoryVersion' -Tag 'Unit' {
    Context 'when applying a new version' {
        BeforeAll {
            $script:Root = New-VersionFixture -Root (Join-Path $TestDrive 'apply')
            $script:Before = Get-FixtureInventory -Root $script:Root
            $script:Result = Set-RepositoryVersion -RepoRoot $script:Root -Version '3.3.0'
            $script:After = Get-FixtureInventory -Root $script:Root
        }

        It 'Updates the version in <Path>' -ForEach @(
            @{ Path = 'package.json' }
            @{ Path = 'package-lock.json' }
            @{ Path = 'extension/templates/package.template.json' }
            @{ Path = 'plugin.json' }
            @{ Path = 'fixture/nested/plugin.json' }
        ) {
            $json = Get-Content -LiteralPath (Join-Path $script:Root $Path) -Raw | ConvertFrom-Json -AsHashtable
            $json.version | Should -BeExactly '3.3.0'
        }

        It 'Reports every version-tracked file as changed' {
            @($script:Result | Where-Object { $_.Changed }).Path | Sort-Object |
                Should -Be @($script:Before.Keys | Where-Object { $_ -ne '.release-please-manifest.json' } | Sort-Object)
        }

        It 'Leaves dependency versions in the lockfile untouched' {
            $lock = Get-Content -LiteralPath (Join-Path $script:Root 'package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
            $lock['packages']['']['version'] | Should -BeExactly '3.3.0'
            $lock['packages']['']['devDependencies']['left-pad'] | Should -BeExactly '1.2.3'
            $lock['packages']['node_modules/left-pad']['version'] | Should -BeExactly '1.2.3'
        }

        It 'Updates the lockfile root package version when the top-level version already matches' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'lock-root-slot')
            $lockPath = Join-Path $root 'package-lock.json'
            $lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json -AsHashtable
            $lock['version'] = '3.3.0'
            $lock | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $lockPath -Encoding utf8NoBOM

            Set-RepositoryVersion -RepoRoot $root -Version '3.3.0' | Out-Null

            $updated = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json -AsHashtable
            $updated['version'] | Should -BeExactly '3.3.0'
            $updated['packages']['']['version'] | Should -BeExactly '3.3.0'
        }

        It 'Leaves an earlier nested package version untouched' {
            $package = Get-Content -LiteralPath (Join-Path $script:Root 'package.json') -Raw | ConvertFrom-Json
            $package.metadata.version | Should -BeExactly '0.1.0'
        }

        It 'Leaves <Path> unchanged' -ForEach @(
            @{ Path = '.release-please-manifest.json' }
        ) {
            $script:After[$Path] | Should -BeExactly $script:Before[$Path]
        }

        It 'Creates and removes no files' {
            @($script:After.Keys) | Should -Be @($script:Before.Keys)
        }

        It 'Updates every locator version without changing membership, order, or source' {
            $catalog = Get-Content -LiteralPath (Join-Path $script:Root '.github/plugin/marketplace.json') -Raw | ConvertFrom-Json -AsHashtable
            $catalog.metadata.version | Should -BeExactly '3.3.0'
            $catalog.plugins.name | Should -Be @('focus', 'hve-core')
            $catalog.plugins.source | Should -Be @('./fixture/nested', '.')
            $catalog.plugins.version | Should -Be @('3.3.0', '3.3.0')
        }
    }

    Context 'when reapplying the same version' {
        BeforeAll {
            $script:IdempotentRoot = New-VersionFixture -Root (Join-Path $TestDrive 'idempotent')
            Set-RepositoryVersion -RepoRoot $script:IdempotentRoot -Version '3.3.0' | Out-Null
            $script:FirstPass = Get-FixtureInventory -Root $script:IdempotentRoot
            $script:SecondResult = Set-RepositoryVersion -RepoRoot $script:IdempotentRoot -Version '3.3.0'
        }

        It 'Reports no file as changed' {
            @($script:SecondResult | Where-Object { $_.Changed }) | Should -HaveCount 0
        }

        It 'Produces byte-identical files' {
            Get-FixtureInventory -Root $script:IdempotentRoot | ConvertTo-Json |
                Should -BeExactly ($script:FirstPass | ConvertTo-Json)
        }
    }

    Context 'when the repository shape is unexpected' {
        It 'Throws when a version-tracked file is missing' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'missing')
            Remove-Item -LiteralPath (Join-Path $root 'plugin.json') -Force

            { Set-RepositoryVersion -RepoRoot $root -Version '3.3.0' } |
                Should -Throw '*has no plugin manifest: plugin.json*'
        }

        It 'Rejects a version that is not three numeric segments' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'invalid')

            { Set-RepositoryVersion -RepoRoot $root -Version '3.3' } | Should -Throw
        }

        It 'Rejects a prerelease suffix other than -dev: <Version>' -ForEach @(
            @{ Version = '4.1.0-beta' }
            @{ Version = '4.1.0-dev.3' }
            @{ Version = '4.1.0-DEV' }
        ) {
            $root = New-VersionFixture -Root (Join-Path $TestDrive "invalid-$Version")

            { Set-RepositoryVersion -RepoRoot $root -Version $Version } | Should -Throw
        }

        It 'Rewrites a version that differs only in case' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'case-only')
            $packagePath = Join-Path $root 'package.json'
            Set-RepositoryVersion -RepoRoot $root -Version '4.1.0-dev' | Out-Null
            (Get-Content -LiteralPath $packagePath -Raw).Replace('4.1.0-dev', '4.1.0-DEV') |
                Set-Content -LiteralPath $packagePath -NoNewline

            $result = Set-RepositoryVersion -RepoRoot $root -Version '4.1.0-dev'

            @($result | Where-Object { $_.Path -eq 'package.json' }).Changed | Should -BeTrue
            (Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json).version | Should -BeExactly '4.1.0-dev'
        }

        It 'Writes a main -dev version to every tracked file' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'dev-version')

            Set-RepositoryVersion -RepoRoot $root -Version '4.1.0-dev' | Out-Null

            foreach ($path in 'package.json', 'extension/templates/package.template.json', 'plugin.json', 'fixture/nested/plugin.json') {
                (Get-Content -LiteralPath (Join-Path $root $path) -Raw | ConvertFrom-Json).version |
                    Should -BeExactly '4.1.0-dev' -Because $path
            }
            $lock = Get-Content -LiteralPath (Join-Path $root 'package-lock.json') -Raw | ConvertFrom-Json -AsHashtable
            $lock['version'] | Should -BeExactly '4.1.0-dev'
            $lock['packages']['']['version'] | Should -BeExactly '4.1.0-dev'
            $catalog = Get-Content -LiteralPath (Join-Path $root '.github/plugin/marketplace.json') -Raw | ConvertFrom-Json
            $catalog.metadata.version | Should -BeExactly '4.1.0-dev'
            $catalog.plugins.version | Should -Be @('4.1.0-dev', '4.1.0-dev')
        }

        It 'Writes no file when a later target member is missing' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'atomic-failure')
            $catalogPath = Join-Path $root '.github/plugin/marketplace.json'
            $catalog = Get-Content -LiteralPath $catalogPath -Raw | ConvertFrom-Json -AsHashtable
            $catalog['metadata'].Remove('version')
            $catalog | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $catalogPath -Encoding utf8NoBOM
            $before = Get-FixtureInventory -Root $root

            { Set-RepositoryVersion -RepoRoot $root -Version '3.3.0' } |
                Should -Throw "Member location 'metadata.version' has no member 'version'."

            Get-FixtureInventory -Root $root | ConvertTo-Json |
                Should -BeExactly ($before | ConvertTo-Json)
        }

        It 'Writes no file when the lockfile root package version is missing' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'missing-lock-root-version')
            $lockPath = Join-Path $root 'package-lock.json'
            $lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json -AsHashtable
            $lock['packages'][''].Remove('version')
            $lock | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $lockPath -Encoding utf8NoBOM
            $before = Get-FixtureInventory -Root $root

            { Set-RepositoryVersion -RepoRoot $root -Version '3.3.0' } |
                Should -Throw "*Member location 'packages..version' has no member 'version'.*"

            Get-FixtureInventory -Root $root | ConvertTo-Json |
                Should -BeExactly ($before | ConvertTo-Json)
        }

        It 'Does not follow a linked source when planning version writes' {
            $root = New-VersionFixture -Root (Join-Path $TestDrive 'linked')
            $outside = New-VersionFixture -Root (Join-Path $TestDrive 'other')
            $path = Join-Path $root 'fixture/nested/plugin.json'
            Remove-Item -LiteralPath $path
            New-Item -ItemType SymbolicLink -Path $path -Target (Join-Path $outside 'plugin.json') | Out-Null
            $before = Get-FixtureInventory -Root $outside
            { Set-RepositoryVersion -RepoRoot $root -Version '3.3.0' } | Should -Throw '*symbolic link*'
            Get-FixtureInventory -Root $outside | ConvertTo-Json | Should -BeExactly ($before | ConvertTo-Json)
        }
    }
}

Describe 'Set-JsonMemberValue' -Tag 'Unit' {
    It 'Throws when the exact member is absent' {
        { Set-JsonMemberValue -Content '{ "name": "fixture" }' -Location @('version') -Value '3.3.0' } |
            Should -Throw "Member location 'version' has no member 'version'."
    }

    It 'Selects the top-level member when a nested member precedes it' {
        $content = '{ "nested": { "version": "1.0.0" }, "version": "2.0.0" }'
        Set-JsonMemberValue -Content $content -Location @('version') -Value '3.3.0' |
            Should -BeExactly '{ "nested": { "version": "1.0.0" }, "version": "3.3.0" }'
    }

    It 'Replaces only the captured value' {
        $content = "{`n  `"version`": `"1.0.0`",`n  `"other`": `"1.0.0`"`n}"
        Set-JsonMemberValue -Content $content -Location @('version') -Value '3.3.0' |
            Should -BeExactly "{`n  `"version`": `"3.3.0`",`n  `"other`": `"1.0.0`"`n}"
    }
}
