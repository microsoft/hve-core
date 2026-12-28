#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

<#
.SYNOPSIS
    Pester tests for the demo-video PowerShell wrapper.
.DESCRIPTION
    Covers wrapper parameter handling and argument forwarding without invoking FFmpeg.
#>

BeforeAll {
    $script:WrapperPath = (Resolve-Path (Join-Path $PSScriptRoot '../scripts/Invoke-AssembleVideo.ps1')).Path
}

Describe 'Invoke-AssembleVideo.ps1 wrapper' -Tag 'Unit' {
    It 'Builds the expected Python argument list for all supported switches' {
        $scriptContent = Get-Content -Path $script:WrapperPath -Raw
        $scriptContent | Should -Match '\$PythonArgs = @\(\)'
        $scriptContent | Should -Match '--manifest'
        $scriptContent | Should -Match '--output'
        $scriptContent | Should -Match '--fps'
        $scriptContent | Should -Match '--resolution'
        $scriptContent | Should -Match "ContainsKey\('TimeoutSeconds'\)\) \{ \`$PythonArgs \+= '--timeout'"
    }

    It 'Defines the expected wrapper parameters' {
        $scriptContent = Get-Content -Path $script:WrapperPath -Raw
        $scriptContent | Should -Match '\[string\]\$ManifestPath'
        $scriptContent | Should -Match '\[string\]\$OutputPath'
        $scriptContent | Should -Match '\[int\]\$Fps'
        $scriptContent | Should -Match '\[string\]\$Resolution'
        $scriptContent | Should -Match '\[ValidateRange\(1, 86400\)\]\s+\[int\]\$TimeoutSeconds'
    }
}
