#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Pester tests for Test-CopyrightHeaders.ps1 script
.DESCRIPTION
    Tests for copyright header validation script:
    - Files with valid headers
    - Files missing copyright line
    - Files missing SPDX line
    - Files with incorrect line positions
    - Parameter validation
#>

BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '../../linting/Test-CopyrightHeaders.ps1'
    $script:FixturesPath = Join-Path $PSScriptRoot '../fixtures/CopyrightHeaders'
    $script:CIHelpersPath = Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1'

    # Import modules for mocking
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/ArtifactHelpers.psm1') -Force
    Import-Module $script:CIHelpersPath -Force

    # Create test fixtures directory
    if (-not (Test-Path $script:FixturesPath)) {
        New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
    }

    . $script:ScriptPath
}

AfterAll {
    Remove-Module CIHelpers -Force -ErrorAction SilentlyContinue
    # Cleanup test fixtures
    if (Test-Path $script:FixturesPath) {
        Remove-Item -Path $script:FixturesPath -Recurse -Force -ErrorAction SilentlyContinue
    }
}

#region Test Fixtures Setup

Describe 'Test-CopyrightHeaders Test Fixtures' -Tag 'Setup' {
    BeforeAll {
        # Valid file with both headers
        $validContent = @"
#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@

        # File missing copyright
        $missingCopyrightContent = @"
#!/usr/bin/env pwsh
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@

        # File missing SPDX
        $missingSpdxContent = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.

Write-Host "Hello World"
"@

        # File missing both headers
        $missingBothContent = @"
#!/usr/bin/env pwsh

Write-Host "Hello World"
"@

        # Valid file with #Requires statement
        $validWithRequiresContent = @"
#!/usr/bin/env pwsh
#Requires -Version 7.4
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@

        # Create fixture files
        Set-Content -Path (Join-Path $script:FixturesPath 'valid.ps1') -Value $validContent
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-copyright.ps1') -Value $missingCopyrightContent
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-spdx.ps1') -Value $missingSpdxContent
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-both.ps1') -Value $missingBothContent
        Set-Content -Path (Join-Path $script:FixturesPath 'valid-with-requires.ps1') -Value $validWithRequiresContent
    }

    It 'Creates test fixture files' {
        Test-Path (Join-Path $script:FixturesPath 'valid.ps1') | Should -BeTrue
        Test-Path (Join-Path $script:FixturesPath 'missing-copyright.ps1') | Should -BeTrue
        Test-Path (Join-Path $script:FixturesPath 'missing-spdx.ps1') | Should -BeTrue
        Test-Path (Join-Path $script:FixturesPath 'missing-both.ps1') | Should -BeTrue
        Test-Path (Join-Path $script:FixturesPath 'valid-with-requires.ps1') | Should -BeTrue
    }
}

#endregion

#region Guidance Alignment Tests

Describe 'Test-CopyrightHeaders Guidance Alignment' -Tag 'Unit' {
    BeforeAll {
        Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CopyrightHeader.psm1') -Force

        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $script:GuidanceFiles = @(
            (Resolve-CanonicalArtifactPath -RepoRoot $repoRoot -Path '.github/instructions/coding-standards/bash/bash.instructions.md')
            (Resolve-CanonicalArtifactPath -RepoRoot $repoRoot -Path '.github/instructions/coding-standards/powershell/powershell.instructions.md')
            (Resolve-CanonicalArtifactPath -RepoRoot $repoRoot -Path '.github/instructions/coding-standards/powershell/pester.instructions.md')
            (Join-Path $repoRoot 'docs/contributing/copyright-headers.md')
        )
        $script:CanonicalHeaderLines = Get-CanonicalHeaderLines -CommentPrefix '#'
    }

    It 'Keeps contributor guidance aligned with the canonical header literals' {
        foreach ($filePath in $script:GuidanceFiles) {
            $content = Get-Content -Path $filePath -Raw

            $content | Should -Match ([regex]::Escape($script:CanonicalHeaderLines[0]))
            $content | Should -Match ([regex]::Escape($script:CanonicalHeaderLines[1]))
        }
    }
}

#endregion

#region Valid Header Tests

Describe 'Test-CopyrightHeaders Valid Files' -Tag 'Unit' {
    BeforeAll {
        # Ensure fixtures exist
        $validContent = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
        Set-Content -Path (Join-Path $script:FixturesPath 'valid.ps1') -Value $validContent
    }

    It 'Detects valid headers in file' {
        $outputPath = Join-Path $script:FixturesPath 'results.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('valid.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $validFile = $results.results | Where-Object { $_.file -like '*valid.ps1' }

        $validFile.hasCopyright | Should -BeTrue
        $validFile.hasSpdx | Should -BeTrue
        $validFile.valid | Should -BeTrue
    }

    It 'Detects the canonical 2026 header format' {
        $canonicalContent = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Write-Host "Canonical"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'canonical.ps1') -Value $canonicalContent

        $outputPath = Join-Path $script:FixturesPath 'results-canonical.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('canonical.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $validFile = $results.results | Where-Object { $_.file -like '*canonical.ps1' }

        $validFile.hasCopyright | Should -BeTrue
        $validFile.hasSpdx | Should -BeTrue
        $validFile.valid | Should -BeTrue
    }

    It 'Handles files with #Requires statement' {
        $validWithRequiresContent = @"
#!/usr/bin/env pwsh
#Requires -Version 7.4
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'valid-with-requires.ps1') -Value $validWithRequiresContent

        $outputPath = Join-Path $script:FixturesPath 'results-requires.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('valid-with-requires.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $validFile = $results.results | Where-Object { $_.file -like '*valid-with-requires.ps1' }

        $validFile.valid | Should -BeTrue
    }

    It 'Supports double-slash comment prefixes for source files' {
        $canonicalContent = @"
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

console.log('Canonical');
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'canonical.ts') -Value $canonicalContent

        $outputPath = Join-Path $script:FixturesPath 'results-canonical-ts.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('canonical.ts') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $validFile = $results.results | Where-Object { $_.file -like '*canonical.ts' }

        $validFile.hasCopyright | Should -BeTrue
        $validFile.hasSpdx | Should -BeTrue
        $validFile.valid | Should -BeTrue
    }

    It 'Supports double-slash comment prefixes for ES and CommonJS module extensions' {
        # .mjs and .cjs previously fell through to the '#' default, so a correct
        # // header was reported as missing. The check is only trustworthy if
        # every extension it scans maps to the right comment prefix.
        $canonicalContent = @"
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

export const value = 'Canonical';
"@
        foreach ($extension in @('mjs', 'mts', 'cjs')) {
            $fixture = "canonical.$extension"
            Set-Content -Path (Join-Path $script:FixturesPath $fixture) -Value $canonicalContent

            $outputPath = Join-Path $script:FixturesPath "results-canonical-$extension.json"
            Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @($fixture) -OutputPath $outputPath

            $results = Get-Content $outputPath | ConvertFrom-Json
            $validFile = $results.results | Where-Object { $_.file -like "*$fixture" }

            $validFile.hasCopyright | Should -BeTrue -Because "$extension uses // comments"
            $validFile.hasSpdx | Should -BeTrue -Because "$extension uses // comments"
            $validFile.valid | Should -BeTrue -Because "$extension uses // comments"
        }
    }
}

#endregion

#region Missing Header Tests

Describe 'Test-CopyrightHeaders Missing Headers' -Tag 'Unit' {
    BeforeAll {
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
    }

    It 'Detects missing copyright line' {
        $content = @"
#!/usr/bin/env pwsh
# SPDX-License-Identifier: MIT

Write-Host "Hello World"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-copyright.ps1') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-missing-copyright.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('missing-copyright.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*missing-copyright.ps1' }

        $file.hasCopyright | Should -BeFalse
        $file.hasSpdx | Should -BeTrue
        $file.valid | Should -BeFalse
    }

    It 'Detects missing SPDX line' {
        $content = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.

Write-Host "Hello World"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-spdx.ps1') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-missing-spdx.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('missing-spdx.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*missing-spdx.ps1' }

        $file.hasCopyright | Should -BeTrue
        $file.hasSpdx | Should -BeFalse
        $file.valid | Should -BeFalse
    }

    It 'Detects missing both headers' {
        $content = @"
#!/usr/bin/env pwsh

Write-Host "Hello World"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-both.ps1') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-missing-both.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('missing-both.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*missing-both.ps1' }

        $file.hasCopyright | Should -BeFalse
        $file.hasSpdx | Should -BeFalse
        $file.valid | Should -BeFalse
    }

    It 'Detects headers at incorrect line positions (too late in file)' {
        # Headers appearing after line 15 should not be detected
        $content = @"
#!/usr/bin/env pwsh
# Line 2
# Line 3
# Line 4
# Line 5
# Line 6
# Line 7
# Line 8
# Line 9
# Line 10
# Line 11
# Line 12
# Line 13
# Line 14
# Line 15
# Line 16
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

Write-Host "Headers too late"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'headers-too-late.ps1') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-headers-too-late.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('headers-too-late.ps1') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*headers-too-late.ps1' }

        # Headers should NOT be found because they're past line 15
        $file.hasCopyright | Should -BeFalse
        $file.hasSpdx | Should -BeFalse
        $file.valid | Should -BeFalse
    }

    It 'Detects missing copyright in Python files' {
        $content = @"
#!/usr/bin/env python3
# SPDX-License-Identifier: MIT

print("Hello World")
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-copyright.py') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-missing-copyright-py.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('missing-copyright.py') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*missing-copyright.py' }

        $file.hasCopyright | Should -BeFalse
        $file.hasSpdx | Should -BeTrue
        $file.valid | Should -BeFalse
    }

    It 'Detects missing SPDX in Python files' {
        $content = @"
#!/usr/bin/env python3
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.

print("Hello World")
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'missing-spdx.py') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-missing-spdx-py.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('missing-spdx.py') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*missing-spdx.py' }

        $file.hasCopyright | Should -BeTrue
        $file.hasSpdx | Should -BeFalse
        $file.valid | Should -BeFalse
    }

    It 'Detects Python headers at incorrect line positions (too late in file)' {
        $content = @"
#!/usr/bin/env python3
# Line 2
# Line 3
# Line 4
# Line 5
# Line 6
# Line 7
# Line 8
# Line 9
# Line 10
# Line 11
# Line 12
# Line 13
# Line 14
# Line 15
# Line 16
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

print("Headers too late")
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'headers-too-late.py') -Value $content

        $outputPath = Join-Path $script:FixturesPath 'results-headers-too-late-py.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('headers-too-late.py') -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*headers-too-late.py' }

        # Headers should NOT be found because they're past line 15
        $file.hasCopyright | Should -BeFalse
        $file.hasSpdx | Should -BeFalse
        $file.valid | Should -BeFalse
    }
}

#endregion

#region Parameter Tests

Describe 'Test-CopyrightHeaders Parameters' -Tag 'Unit' {
    It 'Accepts Path parameter' {
        { Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -OutputPath (Join-Path $script:FixturesPath 'test.json') } | Should -Not -Throw
    }

    It 'Scans Python files with the default extension list' {
        $pythonFixturePath = Join-Path $script:FixturesPath 'python-default'
        New-Item -ItemType Directory -Path $pythonFixturePath -Force | Out-Null

        $content = @"
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

print("Hello World")
"@
        Set-Content -Path (Join-Path $pythonFixturePath 'valid.py') -Value $content

        $outputPath = Join-Path $pythonFixturePath 'results.json'
        Invoke-CopyrightHeaderCheck -Path $pythonFixturePath -OutputPath $outputPath

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*valid.py' }

        $file.hasCopyright | Should -BeTrue
        $file.hasSpdx | Should -BeTrue
        $file.valid | Should -BeTrue
    }

    It 'Scans JavaScript files with the default extension list' {
        $javascriptFixturePath = Join-Path $script:FixturesPath 'javascript-default'
        New-Item -ItemType Directory -Path $javascriptFixturePath -Force | Out-Null

        $content = @"
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

console.log("Hello World")
"@
        Set-Content -Path (Join-Path $javascriptFixturePath 'valid.js') -Value $content

        $outputPath = Join-Path $javascriptFixturePath 'results.json'
        Invoke-CopyrightHeaderCheck -Path $javascriptFixturePath -OutputPath $outputPath -FailOnMissing

        $results = Get-Content $outputPath | ConvertFrom-Json
        $file = $results.results | Where-Object { $_.file -like '*valid.js' }

        $file.hasCopyright | Should -BeTrue
        $file.hasSpdx | Should -BeTrue
        $file.valid | Should -BeTrue
    }

    It 'Fails on JavaScript files missing headers with the default extension list' {
        $javascriptFixturePath = Join-Path $script:FixturesPath 'javascript-default-missing'
        New-Item -ItemType Directory -Path $javascriptFixturePath -Force | Out-Null
        Set-Content -Path (Join-Path $javascriptFixturePath 'missing.js') -Value 'console.log("Missing headers")'

        $outputPath = Join-Path $javascriptFixturePath 'results.json'
        { Invoke-CopyrightHeaderCheck -Path $javascriptFixturePath -OutputPath $outputPath -FailOnMissing } |
            Should -Throw '*missing required headers*'
    }

    It 'Accepts FileExtensions parameter' {
        { Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('*.ps1') -OutputPath (Join-Path $script:FixturesPath 'test.json') } | Should -Not -Throw
    }

    It 'Accepts ExcludePaths parameter' {
        { Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -ExcludePaths @('node_modules') -OutputPath (Join-Path $script:FixturesPath 'test.json') } | Should -Not -Throw
    }

    It 'Throws with FailOnMissing when files missing headers' {
        $content = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'no-headers.ps1') -Value $content

        { Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('no-headers.ps1') -OutputPath (Join-Path $script:FixturesPath 'fail-test.json') -FailOnMissing } | Should -Throw '*missing required headers*'
    }
}

#endregion

#region Command Line Default Extension Tests

Describe 'Test-CopyrightHeaders Command Line JavaScript Defaults' -Tag 'Unit' {
    It 'Exits with failure for a JavaScript file missing headers' {
        $javascriptFixturePath = Join-Path $script:FixturesPath 'javascript-cli-missing'
        New-Item -ItemType Directory -Path $javascriptFixturePath -Force | Out-Null
        Set-Content -Path (Join-Path $javascriptFixturePath 'missing.js') -Value 'console.log("Missing headers")'
        $outputPath = Join-Path $javascriptFixturePath 'results.json'

        $processOutput = & pwsh -NoProfile -File $script:ScriptPath `
            -Path $javascriptFixturePath `
            -OutputPath $outputPath `
            -FailOnMissing 2>&1
        $exitCode = $LASTEXITCODE

        $exitCode | Should -Be 1 -Because ($processOutput -join "`n")
        $results = Get-Content -Path $outputPath | ConvertFrom-Json
        $results.filesMissingHeaders | Should -Be 1
    }

    It 'Exits successfully for a JavaScript file with canonical headers' {
        $javascriptFixturePath = Join-Path $script:FixturesPath 'javascript-cli-valid'
        New-Item -ItemType Directory -Path $javascriptFixturePath -Force | Out-Null
        $content = @"
// Copyright (c) 2026 Microsoft Corporation. All rights reserved.
// SPDX-License-Identifier: MIT

console.log("Canonical")
"@
        Set-Content -Path (Join-Path $javascriptFixturePath 'valid.js') -Value $content
        $outputPath = Join-Path $javascriptFixturePath 'results.json'

        $processOutput = & pwsh -NoProfile -File $script:ScriptPath `
            -Path $javascriptFixturePath `
            -OutputPath $outputPath `
            -FailOnMissing 2>&1
        $exitCode = $LASTEXITCODE

        $exitCode | Should -Be 0 -Because ($processOutput -join "`n")
        $results = Get-Content -Path $outputPath | ConvertFrom-Json
        $results.filesMissingHeaders | Should -Be 0
        $results.results[0].valid | Should -BeTrue
    }
}

#endregion

#region Fix Mode Tests

Describe 'Test-CopyrightHeaders Fix Mode' -Tag 'Unit' {
    BeforeAll {
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
    }

    It 'Rewrites a non-canonical header to the canonical header' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-rewrite'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'rewrite.ps1'
        $content = @"
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

Write-Host "Rewritten"
"@
        Set-Content -Path $filePath -Value $content

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('rewrite.ps1') -OutputPath (Join-Path $fixRoot 'rewrite.json') -Fix

        $updated = Get-Content -Path $filePath -Raw
        $updated | Should -Match ([regex]::Escape('# Copyright (c) 2026 Microsoft Corporation. All rights reserved.'))
        ($updated -match [regex]::Escape('# Copyright (c) Microsoft Corporation.')) | Should -BeFalse
    }

    It 'Inserts missing headers when fix mode runs' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-insert'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'insert.ps1'
        Set-Content -Path $filePath -Value 'Write-Host "Inserted"'

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('insert.ps1') -OutputPath (Join-Path $fixRoot 'insert.json') -Fix

        $updated = Get-Content -Path $filePath -Raw
        $lines = $updated -split '\r?\n'
        $lines | Should -Contain '# Copyright (c) 2026 Microsoft Corporation. All rights reserved.'
        $lines | Should -Contain '# SPDX-License-Identifier: MIT'
    }

    It 'Inserts headers after a shebang without moving the shebang' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-shebang'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'shebang.ps1'
        $content = @"
#!/usr/bin/env pwsh
Write-Host "Shebang"
"@
        Set-Content -Path $filePath -Value $content

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('shebang.ps1') -OutputPath (Join-Path $fixRoot 'shebang.json') -Fix

        $lines = Get-Content -Path $filePath
        $lines[0] | Should -Be '#!/usr/bin/env pwsh'
        $lines[1] | Should -Be '# Copyright (c) 2026 Microsoft Corporation. All rights reserved.'
        $lines[2] | Should -Be '# SPDX-License-Identifier: MIT'
    }

    It 'Is idempotent when fix runs twice' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-idempotent'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'idempotent.ps1'
        Set-Content -Path $filePath -Value 'Write-Host "Idempotent"'

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('idempotent.ps1') -OutputPath (Join-Path $fixRoot 'first.json') -Fix
        $firstPass = Get-Content -Path $filePath -Raw

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('idempotent.ps1') -OutputPath (Join-Path $fixRoot 'second.json') -Fix
        $secondPass = Get-Content -Path $filePath -Raw

        $secondPass | Should -Be $firstPass
    }

    It 'Uses double-slash comment prefixes for TypeScript files' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-typescript'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'main.ts'
        Set-Content -Path $filePath -Value 'console.log("typescript")'

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('main.ts') -OutputPath (Join-Path $fixRoot 'main.json') -Fix

        $updated = Get-Content -Path $filePath -Raw
        $lines = $updated -split '\r?\n'
        $lines | Should -Contain '// Copyright (c) 2026 Microsoft Corporation. All rights reserved.'
        $lines | Should -Contain '// SPDX-License-Identifier: MIT'
    }

    It 'Accepts a 2027 year during validation but rewrites it to 2026 during fix mode' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-year'
        New-Item -ItemType Directory -Path $fixRoot -Force | Out-Null
        $filePath = Join-Path $fixRoot 'year2027.ps1'
        $content = @"
# Copyright (c) 2027 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

Write-Host "Year"
"@
        Set-Content -Path $filePath -Value $content

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('year2027.ps1') -OutputPath (Join-Path $fixRoot 'year.json')

        $results = Get-Content -Path (Join-Path $fixRoot 'year.json') -Raw | ConvertFrom-Json
        $result = $results.results | Where-Object { $_.file -like '*year2027.ps1' }
        $result.valid | Should -BeTrue

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('year2027.ps1') -OutputPath (Join-Path $fixRoot 'year-fixed.json') -Fix

        $updated = Get-Content -Path $filePath -Raw
        $updated | Should -Match '# Copyright \(c\) 2026 Microsoft Corporation\. All rights reserved\.'
        $updated | Should -Not -Match '2027'
    }

    It 'Excludes plugin files from discovery during fix mode' {
        $fixRoot = Join-Path $script:FixturesPath 'fix-plugins'
        New-Item -ItemType Directory -Path (Join-Path $fixRoot 'plugins') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $fixRoot 'src') -Force | Out-Null
        $pluginPath = Join-Path $fixRoot 'plugins/ignored.ps1'
        $srcPath = Join-Path $fixRoot 'src/kept.ps1'
        Set-Content -Path $pluginPath -Value 'Write-Host "Ignored"'
        Set-Content -Path $srcPath -Value 'Write-Host "Kept"'

        Invoke-CopyrightHeaderCheck -Path $fixRoot -FileExtensions @('*.ps1') -ExcludePaths @('plugins') -OutputPath (Join-Path $fixRoot 'plugins.json') -Fix

        $results = Get-Content -Path (Join-Path $fixRoot 'plugins.json') -Raw | ConvertFrom-Json
        $results.results.Count | Should -Be 1
        $normalizedFiles = $results.results.file | ForEach-Object { $_ -replace '\\', '/' }
        ($normalizedFiles | Where-Object { $_ -match '(^|/)src/kept\.ps1$' }).Count | Should -Be 1
        ($normalizedFiles | Where-Object { $_ -match '(^|/)plugins/ignored\.ps1$' }).Count | Should -Be 0
    }
}

#endregion

#region CI Annotation Tests

Describe 'Test-CopyrightHeaders CI Annotations' -Tag 'Unit' {
    BeforeAll {
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
    }

    BeforeEach {
        Mock Write-CIAnnotation {}
        Mock Write-CIStepSummary {}
    }

    It 'Calls Write-CIAnnotation for each failing file' {
        $missingBoth = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        $missingSpdx = @"
#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
Write-Host "Missing SPDX"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-missing1.ps1') -Value $missingBoth
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-missing2.ps1') -Value $missingSpdx

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-missing1.ps1', 'ci-missing2.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-ann.json')

        Should -Invoke Write-CIAnnotation -Times 2 -Exactly
    }

    It 'Does not call Write-CIAnnotation for passing files' {
        $valid = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
Write-Host "Valid"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-valid.ps1') -Value $valid

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-valid.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-ann-valid.json')

        Should -Invoke Write-CIAnnotation -Times 0 -Exactly
    }

    It 'Annotation message includes missing header types' {
        $missingSpdx = @"
#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
Write-Host "Missing SPDX"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-spdx-only.ps1') -Value $missingSpdx

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-spdx-only.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-ann-spdx.json')

        Should -Invoke Write-CIAnnotation -Times 1 -Exactly -ParameterFilter {
            $Message -like '*SPDX*' -and $Level -eq 'Warning' -and
            $File -eq ([System.IO.Path]::GetFullPath((Join-Path $script:FixturesPath 'ci-spdx-only.ps1')))
        }
    }

    It 'Annotation message lists both header types when both missing' {
        $missingBoth = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-both-missing.ps1') -Value $missingBoth

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-both-missing.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-ann-both.json')

        Should -Invoke Write-CIAnnotation -Times 1 -Exactly -ParameterFilter {
            $Message -like '*copyright*' -and $Message -like '*SPDX*' -and $Level -eq 'Warning'
        }
    }

    It 'Annotation uses Warning level' {
        $missing = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-warn.ps1') -Value $missing

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-warn.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-ann-warn.json')

        Should -Invoke Write-CIAnnotation -Times 1 -Exactly -ParameterFilter {
            $Level -eq 'Warning' -and $Line -eq 1
        }
    }
}

#endregion

#region CI Step Summary Tests

Describe 'Test-CopyrightHeaders Step Summary' -Tag 'Unit' {
    BeforeAll {
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
    }

    BeforeEach {
        Mock Write-CIAnnotation {}
        Mock Write-CIStepSummary {}
    }

    It 'Calls Write-CIStepSummary when all files pass' {
        $valid = @"
#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
Write-Host "Valid"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-sum-valid.ps1') -Value $valid

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-sum-valid.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-sum-valid.json')

        Should -Invoke Write-CIStepSummary -Times 2 -Exactly
        Should -Invoke Write-CIStepSummary -Times 1 -Exactly -ParameterFilter {
            $Content -like '*Passed*'
        }
    }

    It 'Calls Write-CIStepSummary with failure table when files fail' {
        $missing = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-sum-fail.ps1') -Value $missing

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-sum-fail.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-sum-fail.json')

        Should -Invoke Write-CIStepSummary -Times 2 -Exactly
        Should -Invoke Write-CIStepSummary -Times 1 -Exactly -ParameterFilter {
            $Content -like '*Failed*' -and $Content -like '*Missing Headers*'
        }
    }

    It 'Summary contains compliance metrics' {
        $missing = @"
#!/usr/bin/env pwsh
Write-Host "No headers"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-sum-metrics.ps1') -Value $missing

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-sum-metrics.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-sum-metrics.json')

        Should -Invoke Write-CIStepSummary -Times 1 -Exactly -ParameterFilter {
            $Content -like '*Total Files*' -and $Content -like '*Compliance*'
        }
    }

    It 'Summary header always emitted' {
        $valid = @"
#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT
Write-Host "Valid"
"@
        Set-Content -Path (Join-Path $script:FixturesPath 'ci-sum-header.ps1') -Value $valid

        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('ci-sum-header.ps1') -OutputPath (Join-Path $script:FixturesPath 'ci-sum-header.json')

        Should -Invoke Write-CIStepSummary -Times 1 -Exactly -ParameterFilter {
            $Content -like '*Copyright Header Validation*'
        }
    }
}

#endregion

#region Output Format Tests

Describe 'Test-CopyrightHeaders Output Format' -Tag 'Unit' {
    BeforeAll {
        $content = @"
#!/usr/bin/env pwsh
# Copyright (c) Microsoft Corporation.
# SPDX-License-Identifier: MIT

Write-Host "Test"
"@
        if (-not (Test-Path $script:FixturesPath)) {
            New-Item -ItemType Directory -Path $script:FixturesPath -Force | Out-Null
        }
        Set-Content -Path (Join-Path $script:FixturesPath 'output-test.ps1') -Value $content

        $script:OutputPath = Join-Path $script:FixturesPath 'output-format.json'
        Invoke-CopyrightHeaderCheck -Path $script:FixturesPath -FileExtensions @('output-test.ps1') -OutputPath $script:OutputPath
    }

    It 'Outputs valid JSON' {
        { Get-Content $script:OutputPath | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Contains required fields' {
        $results = Get-Content $script:OutputPath | ConvertFrom-Json

        $results.PSObject.Properties.Name | Should -Contain 'Timestamp'
        $results.PSObject.Properties.Name | Should -Contain 'totalFiles'
        $results.PSObject.Properties.Name | Should -Contain 'filesWithHeaders'
        $results.PSObject.Properties.Name | Should -Contain 'filesMissingHeaders'
        $results.PSObject.Properties.Name | Should -Contain 'results'
    }

    It 'Timestamp field contains a UTC ISO 8601 value ending in Z' {
        $raw = Get-Content $script:OutputPath -Raw
        $raw | Should -Match '"Timestamp":\s*"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}.*Z"'
    }

    It 'Contains compliance percentage' {
        $results = Get-Content $script:OutputPath | ConvertFrom-Json

        $results.PSObject.Properties.Name | Should -Contain 'compliancePercentage'
        $results.compliancePercentage | Should -BeOfType [double]
    }

    It 'Results contain file details' {
        $results = Get-Content $script:OutputPath | ConvertFrom-Json

        $results.results.Count | Should -BeGreaterThan 0
        $results.results[0].PSObject.Properties.Name | Should -Contain 'file'
        $results.results[0].PSObject.Properties.Name | Should -Contain 'hasCopyright'
        $results.results[0].PSObject.Properties.Name | Should -Contain 'hasSpdx'
        $results.results[0].PSObject.Properties.Name | Should -Contain 'valid'
    }
}

#endregion

#region Exclusion Logic Tests

Describe 'Get-FilesToCheck Exclusion Logic' -Tag 'Unit' {
    BeforeAll {
        $guid = [System.Guid]::NewGuid().ToString('N').Substring(0, 8)
        $script:ExcludeTestRoot = Join-Path ([System.IO.Path]::GetTempPath()) "copyright-exclude-$guid"
        New-Item -ItemType Directory -Path $script:ExcludeTestRoot -Force | Out-Null

        # Create directory structure
        $dirs = @(
            '.git',
            '.github/skills',
            '.venv/lib',
            '.copilot-tracking/plans',
            'node_modules/pkg',
            'vendor/lib',
            'src',
            '.gitter',
            '.gitbook',
            'deep/nested/.venv/lib'
        )
        foreach ($d in $dirs) {
            New-Item -ItemType Directory -Path (Join-Path $script:ExcludeTestRoot $d) -Force | Out-Null
        }

        # Create test files in each directory
        $testContent = "# Copyright (c) Microsoft Corporation.`n# SPDX-License-Identifier: MIT`nWrite-Host 'test'"
        $fileLocations = @(
            '.git/hook.ps1',
            '.github/skills/check.ps1',
            '.venv/lib/activate.ps1',
            '.copilot-tracking/plans/helper.ps1',
            'node_modules/pkg/index.ps1',
            'vendor/lib/dep.ps1',
            'src/main.ps1',
            '.gitter/chat.ps1',
            '.gitbook/config.ps1',
            'deep/nested/.venv/lib/inner.ps1',
            'root-file.ps1'
        )
        foreach ($f in $fileLocations) {
            Set-Content -Path (Join-Path $script:ExcludeTestRoot $f) -Value $testContent
        }
    }

    AfterAll {
        if ($script:ExcludeTestRoot -and (Test-Path $script:ExcludeTestRoot)) {
            Remove-Item -Path $script:ExcludeTestRoot -Recurse -Force
        }
    }

    It 'Excludes files inside .git/ directory' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.git')
        $exactGitFiles = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]\.git[/\\]'
        }
        $exactGitFiles | Should -BeNullOrEmpty
    }

    It 'Does NOT exclude .github/ when .git is in ExcludePaths' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.git')
        $githubFiles = $files | Where-Object { $_.FullName -like '*\.github\*' -or $_.FullName -like '*/.github/*' }
        $githubFiles.Count | Should -BeGreaterThan 0
    }

    It 'Excludes files inside .venv/ directory' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.venv')
        $venvFiles = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]\.venv[/\\]'
        }
        $venvFiles | Should -BeNullOrEmpty
    }

    It 'Excludes files inside .copilot-tracking/ directory' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.copilot-tracking')
        $ctFiles = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]\.copilot-tracking[/\\]'
        }
        $ctFiles | Should -BeNullOrEmpty
    }

    It 'Excludes files inside node_modules/ directory' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('node_modules')
        $nmFiles = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]node_modules[/\\]'
        }
        $nmFiles | Should -BeNullOrEmpty
    }

    It 'Does NOT exclude .gitter/ when .git is in ExcludePaths' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.git')
        $gitterFiles = $files | Where-Object { $_.FullName -like '*\.gitter\*' -or $_.FullName -like '*/.gitter/*' }
        $gitterFiles.Count | Should -BeGreaterThan 0
    }

    It 'Does NOT exclude .gitbook/ when .git is in ExcludePaths' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.git')
        $gitbookFiles = $files | Where-Object { $_.FullName -like '*\.gitbook\*' -or $_.FullName -like '*/.gitbook/*' }
        $gitbookFiles.Count | Should -BeGreaterThan 0
    }

    It 'Returns files from dot-directories when not excluded' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('node_modules')
        $dotDirFiles = $files | Where-Object { $_.FullName -like '*\.github\*' -or $_.FullName -like '*/.github/*' }
        $dotDirFiles.Count | Should -BeGreaterThan 0
    }

    It 'Returns all files when ExcludePaths is empty' {
        $allFiles = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @()
        $allFiles.Count | Should -Be 11
    }

    It 'Applies multiple exclusions simultaneously' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.git', 'node_modules', 'vendor', '.venv', '.copilot-tracking')
        # Remaining: .github/skills/check.ps1, src/main.ps1, .gitter/chat.ps1, .gitbook/config.ps1, root-file.ps1
        $files.Count | Should -Be 5
    }

    It 'Excludes deeply nested .venv directory' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('.venv')
        $deepVenv = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]\.venv[/\\]'
        }
        $deepVenv | Should -BeNullOrEmpty
    }

    It 'Excludes only the specified custom path' {
        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude @('src')
        $srcFiles = $files | Where-Object {
            $rel = $_.FullName.Substring($script:ExcludeTestRoot.Length)
            $rel -match '[/\\]src[/\\]'
        }
        $srcFiles | Should -BeNullOrEmpty
        $files.Count | Should -BeGreaterThan 5
    }

    It 'Returns unique files when scanning overlapping extensions' {
        # Create a .psm1 file alongside .ps1
        $psm1Path = Join-Path $script:ExcludeTestRoot 'src/helper.psm1'
        Set-Content -Path $psm1Path -Value "# Copyright (c) Microsoft Corporation.`n# SPDX-License-Identifier: MIT`nfunction Get-Help {}"

        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1', '*.psm1') -Exclude @()
        $srcFiles = $files | Where-Object { $_.DirectoryName -like '*src*' }
        # Should have main.ps1 and helper.psm1, no duplicates
        $uniqueNames = $srcFiles | Select-Object -ExpandProperty Name -Unique
        $uniqueNames.Count | Should -Be $srcFiles.Count
    }

    It 'Excludes root plugins/ output while still scanning first-party scripts under .github/plugins/' {
        $pluginRootDir = Join-Path $script:ExcludeTestRoot 'plugins/generated'
        $githubPluginDir = Join-Path $script:ExcludeTestRoot '.github/plugins/base/scripts'
        New-Item -ItemType Directory -Path $pluginRootDir -Force | Out-Null
        New-Item -ItemType Directory -Path $githubPluginDir -Force | Out-Null

        $testContent = "# Copyright (c) Microsoft Corporation.`n# SPDX-License-Identifier: MIT`nWrite-Host 'test'"
        Set-Content -Path (Join-Path $pluginRootDir 'out.ps1') -Value $testContent
        Set-Content -Path (Join-Path $githubPluginDir 'owned.ps1') -Value $testContent

        $files = Get-FilesToCheck -RootPath $script:ExcludeTestRoot -Extensions @('*.ps1') -Exclude $DefaultExcludePaths
        $relPaths = @($files | ForEach-Object { [System.IO.Path]::GetRelativePath($script:ExcludeTestRoot, $_.FullName) -replace '\\', '/' })

        $relPaths | Should -Not -Contain 'plugins/generated/out.ps1'
        $relPaths | Should -Contain '.github/plugins/base/scripts/owned.ps1'
    }
}

#endregion

#region Default Exclusion Tests

Describe 'Invoke-CopyrightHeaderCheck Default Exclusions' -Tag 'Unit' {
    BeforeAll {
        $scriptPath = Join-Path $PSScriptRoot '../../linting/Test-CopyrightHeaders.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)

        # Extract $DefaultExcludePaths array value from the script-level assignment
        $assignAst = $ast.FindAll({
            $args[0] -is [System.Management.Automation.Language.AssignmentStatementAst] -and
            $args[0].Left.VariablePath.UserPath -eq 'DefaultExcludePaths'
        }, $false) | Select-Object -First 1
        $script:DefaultExcludeValues = @($assignAst.FindAll({
            $args[0] -is [System.Management.Automation.Language.StringConstantExpressionAst]
        }, $true) | ForEach-Object { $_.Value })

        # Extract function parameter default expression text
        $funcAst = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Invoke-CopyrightHeaderCheck' }, $true) | Select-Object -First 1
        $paramAst = $funcAst.Body.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ExcludePaths' }
        $script:FuncDefaultText = $paramAst.DefaultValue.ToString()
    }

    It 'Has default ExcludePaths including .git, node_modules, vendor, and logs' {
        $script:DefaultExcludeValues | Should -Contain 'node_modules'
        $script:DefaultExcludeValues | Should -Contain '.git'
        $script:DefaultExcludeValues | Should -Contain 'vendor'
        $script:DefaultExcludeValues | Should -Contain 'logs'
    }

    It 'Has default ExcludePaths including .venv and .copilot-tracking' {
        $script:DefaultExcludeValues | Should -Contain '.venv'
        $script:DefaultExcludeValues | Should -Contain '.copilot-tracking'
    }

    It 'Scopes plugins exclusion to repo root rather than excluding .github/plugins' {
        $script:DefaultExcludeValues | Should -Contain '^plugins/'
        $script:DefaultExcludeValues | Should -Not -Contain 'plugins'
    }

    It 'Invoke-CopyrightHeaderCheck function default references the shared variable' {
        $script:FuncDefaultText | Should -Be '$script:DefaultExcludePaths'
    }
}

#endregion
