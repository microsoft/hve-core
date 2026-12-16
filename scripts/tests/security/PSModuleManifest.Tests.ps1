#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeDiscovery {
    $script:PinnedModules = @((Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../../../scripts/security/ps-module-versions.json') |
            ConvertFrom-Json).modules.PSObject.Properties | ForEach-Object {
            @{ Name = $_.Name; Version = $_.Value.version; Sha256 = $_.Value.sha256 }
        })
}

BeforeAll {
    $script:ToolChecksums = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../../../scripts/security/tool-checksums.json') |
        ConvertFrom-Json
    $script:PinnedNames = @((Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../../../scripts/security/ps-module-versions.json') |
            ConvertFrom-Json).modules.PSObject.Properties.Name)
}

Describe 'PowerShell module manifests' -Tag 'Unit' {
    It 'Records a SHA-256 content hash for <Name>' -ForEach $script:PinnedModules {
        $Sha256 | Should -CMatch '^[0-9a-f]{64}$'
    }

    It 'Lists <Name> in tool-checksums psModules at the pinned version' -ForEach $script:PinnedModules {
        $entries = @($script:ToolChecksums.psModules | Where-Object { $_.name -eq $Name })
        $entries | Should -HaveCount 1
        $entries[0].version | Should -Be $Version
    }

    It 'Tracks no tool-checksums psModules entry that ps-module-versions.json does not pin' {
        @($script:ToolChecksums.psModules.name | Where-Object { $_ -notin $script:PinnedNames }) | Should -BeNullOrEmpty
    }
}
