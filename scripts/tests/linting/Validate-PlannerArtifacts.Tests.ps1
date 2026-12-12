#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    # Dot-source the main script
    $scriptPath = Join-Path $PSScriptRoot '../../linting/Validate-PlannerArtifacts.ps1'
    . $scriptPath

    $script:TempTestDir = Join-Path ([System.IO.Path]::GetTempPath()) "AIArtifactTests_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $script:TempTestDir -Force | Out-Null

    $script:ConfigDir = Join-Path $script:TempTestDir '.github/config'
    New-Item -ItemType Directory -Path $script:ConfigDir -Force | Out-Null

    $script:InstructionDir = Join-Path $script:TempTestDir '.github/instructions'
    New-Item -ItemType Directory -Path $script:InstructionDir -Force | Out-Null

    # Footer text constants matching config
    $script:Tier1Text = '> **Note** — The author created this content with assistance from AI. All outputs should be reviewed and validated before use.'
    $script:CheckboxText = '> - [ ] Reviewed and validated by a human reviewer'
    $script:DisclaimerText = '> **Disclaimer** — This agent is an assistive tool only. It does not provide legal, regulatory, or compliance advice.'
    $script:SsscDisclaimerText = '> **Disclaimer** — This SSSC agent is an assistive tool only. It does not provide security, legal, or compliance advice.'

    # Create valid footer-with-review.yml
    $script:FooterConfigContent = @"
version: "1.0"

footers:
  ai-content-note:
    id: tier1-ai-content-note
    label: "AI Content Note"
    text: >-
      > **Note** — The author created this content with assistance from AI.
      All outputs should be reviewed and validated before use.

  human-review-checkbox:
    id: human-review-checkbox
    label: "Human Review Checkbox"
    text: "> - [ ] Reviewed and validated by a human reviewer"

artifact-classification:
  agentic:
    required-footers:
      - ai-content-note
    artifacts:
      - control-surface-catalog

  human-facing:
    required-footers:
      - ai-content-note
      - human-review-checkbox
    artifacts:
      - rai-review-summary

  rai-handoff-with-disclaimer:
    required-footers:
      - ai-content-note
      - human-review-checkbox
    requires-disclaimer: true
    disclaimer-ref: rai-full-disclaimer
    artifacts:
      - handoff-summary

  sssc-handoff-with-disclaimer:
    scope:
      - .github/instructions/security/sssc-*.instructions.md
    required-footers:
      - ai-content-note
      - human-review-checkbox
    requires-disclaimer: true
    disclaimer-ref: sssc-full-disclaimer
    artifacts:
      - sssc-handoff-summary
"@

    # Create a valid disclaimer-language skill file (markdown source of truth)
    $script:DisclaimerSourceContent = @"
---
description: "Test disclaimer source"
---

# Disclaimer Language

## RAI Planning

> [!CAUTION]
> **Disclaimer:** This agent is an assistive tool only. It does not provide legal, regulatory, or compliance advice.

## SSSC

> [!CAUTION]
> **Disclaimer:** This SSSC agent is an assistive tool only. It does not provide security, legal, or compliance advice.
"@

    $script:FooterConfigPath = Join-Path $script:ConfigDir 'footer-with-review.yml'
    Set-Content -Path $script:FooterConfigPath -Value $script:FooterConfigContent -Encoding utf8

    $script:DisclaimerSourceDir = Join-Path $script:TempTestDir '.github/skills/shared/disclaimer-language'
    New-Item -ItemType Directory -Path $script:DisclaimerSourceDir -Force | Out-Null
    $script:DisclaimerSourcePath = Join-Path $script:DisclaimerSourceDir 'SKILL.md'
    $script:DisclaimerSourceRelative = '.github/skills/shared/disclaimer-language/SKILL.md'
    Set-Content -Path $script:DisclaimerSourcePath -Value $script:DisclaimerSourceContent -Encoding utf8
}

AfterAll {
    if (Test-Path $script:TempTestDir) {
        Remove-Item -Path $script:TempTestDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe 'Import-FooterConfig' -Tag 'Unit' {
    It 'Loads a valid footer config' {
        $config = Import-FooterConfig -ConfigPath $script:FooterConfigPath
        $config.version | Should -Be '1.0'
        $config.footers | Should -Not -BeNullOrEmpty
        $config.'artifact-classification' | Should -Not -BeNullOrEmpty
    }

    It 'Throws when file does not exist' {
        { Import-FooterConfig -ConfigPath (Join-Path $script:TempTestDir 'nonexistent.yml') } | Should -Throw '*not found*'
    }

    It 'Throws when version is missing' {
        $badConfig = Join-Path $script:TempTestDir 'bad-footer.yml'
        Set-Content -Path $badConfig -Value "footers:`n  test:`n    id: test`nartifact-classification:`n  tier:`n    artifacts: []" -Encoding utf8
        { Import-FooterConfig -ConfigPath $badConfig } | Should -Throw "*missing 'version'*"
    }
}

Describe 'Import-DisclaimerSource' -Tag 'Unit' {
    It 'Loads a valid disclaimer markdown source' {
        $config = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath
        $config.version | Should -Be 'markdown-source'
        $config.disclaimers | Should -Not -BeNullOrEmpty
        $config.disclaimers['rai-planner'].id | Should -Be 'rai-full-disclaimer'
        $config.disclaimers['rai-planner'].label | Should -Be 'RAI Planning Disclaimer'
    }

    It 'Extracts disclaimer prose with the **Disclaimer** prefix stripped' {
        $config = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath
        $config.disclaimers['rai-planner'].text | Should -BeLike 'This agent is an assistive tool only*'
    }

    It 'Throws when file does not exist' {
        { Import-DisclaimerSource -SourcePath (Join-Path $script:TempTestDir 'nonexistent.md') } | Should -Throw '*not found*'
    }

    It 'Rejects a directory path via leaf-only path check' {
        { Import-DisclaimerSource -SourcePath $script:TempTestDir } | Should -Throw '*not found*'
    }

    It 'Rejects duplicate disclaimer slugs within a single source file' {
        $source = Join-Path $script:TempTestDir 'duplicate-within-file.md'
        $content = @"
# Disclaimer Language

## RAI Planning

> [!CAUTION]
> **Disclaimer:** First RAI text.

## RAI Review

<!-- disclaimer-id: rai -->
> [!CAUTION]
> **Disclaimer:** Duplicate RAI text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*already been added*'
    }

    It 'Throws when markdown contains no disclaimer sections' {
        $badSource = Join-Path $script:TempTestDir 'no-sections.md'
        Set-Content -Path $badSource -Value "# Empty`n`nNo H2 sections here." -Encoding utf8
        { Import-DisclaimerSource -SourcePath $badSource } | Should -Throw '*No disclaimer sections*'
    }

    It 'Retains prose verbatim when the **Disclaimer:** prefix is absent' {
        $source = Join-Path $script:TempTestDir 'no-prefix.md'
        $content = @"
# Disclaimer Language

## RAI Planning

> [!CAUTION]
> This text has no bolded prefix and should be retained verbatim.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers['rai-planner'].text | Should -Be 'This text has no bolded prefix and should be retained verbatim.'
    }

    It 'Joins multi-line CAUTION blockquote prose with single spaces' {
        $source = Join-Path $script:TempTestDir 'multi-line.md'
        $content = @"
# Disclaimer Language

## RAI Planning

> [!CAUTION]
> **Disclaimer:** First sentence continues
> across multiple
> blockquote lines.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers['rai-planner'].text | Should -Be 'First sentence continues across multiple blockquote lines.'
    }

    It 'Uses only the first CAUTION block when an H2 section contains multiple' {
        $source = Join-Path $script:TempTestDir 'multi-caution.md'
        $content = @"
# Disclaimer Language

## RAI Planning

> [!CAUTION]
> **Disclaimer:** First caution wins.

Some prose between blocks.

> [!CAUTION]
> **Disclaimer:** Second caution is ignored.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers['rai-planner'].text | Should -Be 'First caution wins.'
    }

    It 'Parses multiple H2 sections into distinct planner keys using the first heading word as slug' {
        $source = Join-Path $script:TempTestDir 'multi-section.md'
        $content = @"
# Disclaimer Language

## RAI Planning

> [!CAUTION]
> **Disclaimer:** RAI text.

## Security Engineering

> [!CAUTION]
> **Disclaimer:** Security text.

## SSSC

> [!CAUTION]
> **Disclaimer:** SSSC text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers.Keys | Sort-Object | Should -Be @('rai-planner', 'security-planner', 'sssc-planner')
        $config.disclaimers['security-planner'].id | Should -Be 'security-full-disclaimer'
        $config.disclaimers['security-planner'].label | Should -Be 'Security Engineering Disclaimer'
        $config.disclaimers['sssc-planner'].text | Should -Be 'SSSC text.'
    }

    It 'Uses an explicit lower-kebab disclaimer id while preserving the readable heading' {
        $source = Join-Path $script:TempTestDir 'explicit-id.md'
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

<!-- disclaimer-id: data-science-engineering -->
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers.ContainsKey('data-science-engineering-planner') | Should -BeTrue
        $config.disclaimers.ContainsKey('data-planner') | Should -BeFalse
        $config.disclaimers['data-science-engineering-planner'].id | Should -Be 'data-science-engineering-full-disclaimer'
        $config.disclaimers['data-science-engineering-planner'].label | Should -Be 'Data Science and Engineering Coaching Disclaimer'
    }

    It 'Preserves first-word fallback identifiers when metadata is absent' {
        $config = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath
        $config.disclaimers['rai-planner'].id | Should -Be 'rai-full-disclaimer'
        $config.disclaimers['sssc-planner'].id | Should -Be 'sssc-full-disclaimer'
    }

    It 'Rejects an empty disclaimer id marker' {
        $source = Join-Path $script:TempTestDir 'invalid-empty-marker.md'
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

<!-- disclaimer-id:  -->
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*disclaimer-id*'
    }

    It 'Rejects a non-kebab disclaimer id marker' {
        $source = Join-Path $script:TempTestDir 'invalid-non-kebab-marker.md'
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

<!-- disclaimer-id: Data_Science -->
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*disclaimer-id*'
    }

    It 'Rejects disclaimer id markers with noncanonical comment whitespace: <Marker>' -ForEach @(
        @{ Marker = '<!--disclaimer-id: data-science-engineering -->' }
        @{ Marker = '<!--  disclaimer-id: data-science-engineering -->' }
    ) {
        $source = Join-Path $script:TempTestDir "invalid-comment-whitespace-$([guid]::NewGuid().ToString('N')).md"
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

$Marker
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*disclaimer-id*'
    }

    It 'Rejects multiple disclaimer id markers in one section' {
        $source = Join-Path $script:TempTestDir 'invalid-multiple-markers.md'
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

<!-- disclaimer-id: data-science -->
<!-- disclaimer-id: data-science-engineering -->
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*multiple disclaimer-id*'
    }

    It 'Rejects a disclaimer id marker that is not immediately before CAUTION' {
        $source = Join-Path $script:TempTestDir 'invalid-misplaced-marker.md'
        $content = @"
# Disclaimer Language

## Data Science and Engineering Coaching

<!-- disclaimer-id: data-science-engineering -->

Intervening prose.
> [!CAUTION]
> **Disclaimer:** Data science and engineering text.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        { Import-DisclaimerSource -SourcePath $source } | Should -Throw '*immediately before*'
    }

    It 'Silently skips H2 sections that contain no CAUTION blockquote' {
        $source = Join-Path $script:TempTestDir 'empty-section.md'
        $content = @"
# Disclaimer Language

## RAI Planning

Some prose with no caution block here.

## Security Engineering

> [!CAUTION]
> **Disclaimer:** Security text only.
"@
        Set-Content -Path $source -Value $content -Encoding utf8
        $config = Import-DisclaimerSource -SourcePath $source
        $config.disclaimers.ContainsKey('rai-planner') | Should -BeFalse
        $config.disclaimers.Keys | Should -Be @('security-planner')
        $config.disclaimers['security-planner'].text | Should -Be 'Security text only.'
    }
}

Describe 'Get-FooterSearchText' -Tag 'Unit' {
    It 'Strips blockquote markers and normalizes whitespace' {
        $result = Get-FooterSearchText -FooterText '> **Note** — The author   created this content'
        $result | Should -Be '**Note** — The author created this content'
    }

    It 'Handles text without blockquote markers' {
        $result = Get-FooterSearchText -FooterText 'Plain text footer'
        $result | Should -Be 'Plain text footer'
    }
}

Describe 'Test-FooterInContent' -Tag 'Unit' {
    It 'Returns true when footer text is present' {
        $content = @"
# Heading

Some content here.

$($script:Tier1Text)
"@
        Test-FooterInContent -Content $content -FooterText $script:Tier1Text | Should -BeTrue
    }

    It 'Returns false when footer text is absent' {
        $content = '# Heading\n\nSome content with no footer.'
        Test-FooterInContent -Content $content -FooterText $script:Tier1Text | Should -BeFalse
    }
}

Describe 'Test-DisclaimerInContent' -Tag 'Unit' {
    It 'Returns true when disclaimer text is present' {
        $content = @"
# Heading

Some content here.

$($script:DisclaimerText)
"@
        Test-DisclaimerInContent -Content $content -DisclaimerText $script:DisclaimerText | Should -BeTrue
    }

    It 'Returns false when disclaimer text is absent' {
        $content = '# Heading\n\nSome content with no disclaimer.'
        Test-DisclaimerInContent -Content $content -DisclaimerText $script:DisclaimerText | Should -BeFalse
    }
}

Describe 'Find-ArtifactReferences' -Tag 'Unit' {
    BeforeAll {
        $script:FooterConfig = Import-FooterConfig -ConfigPath $script:FooterConfigPath
    }

    It 'Finds agentic artifact references' {
        $refs = Find-ArtifactReferences -ArtifactClassification $script:FooterConfig.'artifact-classification' -RelativePath 'rai-planning/control-surface-catalog.md'
        $refs.Count | Should -Be 1
        $refs[0].ArtifactName | Should -Be 'control-surface-catalog'
        $refs[0].Tier | Should -Be 'agentic'
    }

    It 'Finds rai-handoff-with-disclaimer artifact references' {
        $refs = Find-ArtifactReferences -ArtifactClassification $script:FooterConfig.'artifact-classification' -RelativePath 'rai-planning/handoff-summary.md'
        $refs.Count | Should -Be 1
        $refs[0].RequiresDisclaimer | Should -BeTrue
        $refs[0].DisclaimerRef | Should -Be 'rai-full-disclaimer'
    }

    It 'Returns empty when no artifacts match' {
        $refs = Find-ArtifactReferences -ArtifactClassification $script:FooterConfig.'artifact-classification' -RelativePath 'rai-planning/unrelated.md'
        $refs.Count | Should -Be 0
    }

    It 'Excludes tiers when file path falls outside scope' {
        # Add scope to the classification for this test
        $scopedClassification = @{
            agentic = @{
                scope             = @('rai-planning/**')
                'required-footers' = @('ai-content-note')
                artifacts         = @('control-surface-catalog')
            }
        }
        $refs = Find-ArtifactReferences -ArtifactClassification $scopedClassification -RelativePath 'github/control-surface-catalog.md'
        $refs.Count | Should -Be 0

        $refsInScope = Find-ArtifactReferences -ArtifactClassification $scopedClassification -RelativePath 'rai-planning/control-surface-catalog.md'
        $refsInScope.Count | Should -Be 1
    }
}

Describe 'Test-AIArtifactCompliance' -Tag 'Unit' {
    BeforeAll {
        $script:FooterConfig = Import-FooterConfig -ConfigPath $script:FooterConfigPath
        $script:DisclaimerConfig = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath
    }

    Context 'Agentic tier (Tier 1 only)' {
        It 'Passes when Tier 1 footer is present' {
            $filePath = Join-Path $script:InstructionDir 'control-surface-catalog.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for control-surface-catalog

Content here.

$($script:Tier1Text)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeTrue
            $result.Issues.Count | Should -Be 0
        }

        It 'Fails when Tier 1 footer is missing' {
            $filePath = Join-Path $script:InstructionDir 'control-surface-catalog.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for control-surface-catalog

Content here with no footer.
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeFalse
            $result.Issues.Count | Should -BeGreaterThan 0
        }
    }

    Context 'Human-facing tier (Tier 1 + checkbox)' {
        It 'Passes when both footers are present' {
            $filePath = Join-Path $script:InstructionDir 'rai-review-summary.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for rai-review-summary

Content here.

$($script:Tier1Text)

$($script:CheckboxText)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeTrue
        }

        It 'Fails when checkbox is missing' {
            $filePath = Join-Path $script:InstructionDir 'rai-review-summary.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for rai-review-summary

Content here.

$($script:Tier1Text)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeFalse
            $result.Issues | Should -HaveCount 1
            $result.Issues[0] | Should -BeLike '*Human Review Checkbox*'
        }
    }

    Context 'Rai-handoff-with-disclaimer tier (Tier 1 + checkbox + disclaimer)' {
        It 'Passes when all three elements are present' {
            $filePath = Join-Path $script:InstructionDir 'handoff-summary.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for handoff-summary

Content here.

$($script:Tier1Text)

$($script:CheckboxText)

$($script:DisclaimerText)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeTrue
        }

        It 'Fails when disclaimer is missing' {
            $filePath = Join-Path $script:InstructionDir 'handoff-summary.instructions.md'
            $content = @"
---
description: Test instruction
---

# Template for handoff-summary

Content here.

$($script:Tier1Text)

$($script:CheckboxText)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeFalse
            $result.Issues | Should -HaveCount 1
            $result.Issues[0] | Should -BeLike '*Disclaimer*'
        }
    }

    Context 'SSSC handoff with disclaimer tier (Tier 1 + checkbox + SSSC disclaimer)' {
        It 'Passes when all three elements are present in an SSSC handoff' {
            $ssscDir = Join-Path $script:TempTestDir '.github/instructions/security'
            New-Item -ItemType Directory -Path $ssscDir -Force | Out-Null
            $filePath = Join-Path $ssscDir 'sssc-handoff-summary.instructions.md'
            $content = @"
---
description: SSSC handoff
---

# Template for sssc-handoff-summary

Content here.

$($script:Tier1Text)

$($script:CheckboxText)

$($script:SsscDisclaimerText)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeTrue
        }

        It 'Fails when SSSC disclaimer is missing from an SSSC handoff' {
            $ssscDir = Join-Path $script:TempTestDir '.github/instructions/security'
            New-Item -ItemType Directory -Path $ssscDir -Force | Out-Null
            $filePath = Join-Path $ssscDir 'sssc-handoff-summary.instructions.md'
            $content = @"
---
description: SSSC handoff
---

# Template for sssc-handoff-summary

Content here.

$($script:Tier1Text)

$($script:CheckboxText)
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Passed | Should -BeFalse
            $result.Issues | Should -HaveCount 1
            $result.Issues[0] | Should -BeLike '*SSSC*Disclaimer*'
        }
    }

    Context 'Files without artifact references' {
        It 'Skips files with no matching artifacts' {
            $filePath = Join-Path $script:InstructionDir 'unrelated.instructions.md'
            $content = @"
---
description: Unrelated instruction
---

# This file has nothing to do with RAI artifacts
"@
            Set-Content -Path $filePath -Value $content -Encoding utf8
            $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:FooterConfig -DisclaimerConfig $script:DisclaimerConfig -RepoRoot $script:TempTestDir
            $result.Skipped | Should -BeTrue
            $result.Passed | Should -BeTrue
        }
    }
}

Describe 'Test-AIArtifactValidation' -Tag 'Unit' {
    BeforeAll {
        $script:FooterConfig = Import-FooterConfig -ConfigPath $script:FooterConfigPath
        $script:DisclaimerConfig = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath
    }

    BeforeEach {
        # Create compliant agentic file (control-surface-catalog)
        $agenticPath = Join-Path $script:InstructionDir 'control-surface-catalog.instructions.md'
        $agenticContent = @"
---
description: Control surface catalog
---

# Control Surface Catalog

$($script:Tier1Text)
"@
        Set-Content -Path $agenticPath -Value $agenticContent -Encoding utf8

        # Create non-compliant human-facing file (rai-review-summary) missing checkbox
        $humanPath = Join-Path $script:InstructionDir 'rai-review-summary.instructions.md'
        $humanContent = @"
---
description: RAI review summary
---

# RAI Review Summary

$($script:Tier1Text)
"@
        Set-Content -Path $humanPath -Value $humanContent -Encoding utf8
    }

    Context 'Multi-file processing' {
        It 'Returns correct summary counts' {
            Mock git { $script:TempTestDir } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-FilesRecursive {
                Get-ChildItem -Path $script:InstructionDir -Filter '*.instructions.md' -Recurse
            }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            $result = Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md'

            $result.TotalFiles | Should -BeGreaterOrEqual 2
            $result.FilesWithArtifacts | Should -BeGreaterOrEqual 2
            $result.FilesWithIssues | Should -BeGreaterOrEqual 1
        }
    }

    Context 'Exclude path filtering' {
        It 'Skips files matching exclude patterns' {
            $subDir = Join-Path $script:InstructionDir 'excluded'
            New-Item -ItemType Directory -Path $subDir -Force | Out-Null
            $excludedFile = Join-Path $subDir 'control-surface-catalog.instructions.md'
            Set-Content -Path $excludedFile -Value '# No footers' -Encoding utf8

            Mock git { $script:TempTestDir } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-FilesRecursive {
                Get-ChildItem -Path $script:InstructionDir -Filter '*.instructions.md' -Recurse
            }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            $result = Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md' `
                -ExcludePaths @('**/excluded/**')

            $excludedResults = $result.Results | Where-Object { $_.RelativePath -like '*excluded*' }
            $excludedResults | Should -BeNullOrEmpty
        }
    }

    Context 'FailOnMissing behavior' {
        It 'Sets HasFailures to true when FailOnMissing and issues exist' {
            Mock git { $script:TempTestDir } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-FilesRecursive {
                Get-ChildItem -Path $script:InstructionDir -Filter '*.instructions.md' -Recurse
            }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            $result = Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md' `
                -FailOnMissing

            $result.HasFailures | Should -BeTrue
        }

        It 'Sets HasFailures to false without FailOnMissing even when issues exist' {
            Mock git { $script:TempTestDir } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-FilesRecursive {
                Get-ChildItem -Path $script:InstructionDir -Filter '*.instructions.md' -Recurse
            }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            $result = Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md'

            $result.HasFailures | Should -BeFalse
        }
    }

    Context 'JSON export' {
        It 'Writes valid JSON to OutputPath' {
            $outputPath = '.github/config/test-results.json'
            $outputFullPath = Join-Path $script:TempTestDir $outputPath

            Mock git { $script:TempTestDir } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Get-FilesRecursive {
                Get-ChildItem -Path $script:InstructionDir -Filter '*.instructions.md' -Recurse
            }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md' `
                -OutputPath $outputPath

            $outputFullPath | Should -Exist
            $raw = Get-Content -Path $outputFullPath -Raw
            $raw | Should -Match '"timestamp"\s*:\s*"2025-01-01T00:00:00Z"'
            $json = $raw | ConvertFrom-Json
            $json.totalFiles | Should -BeGreaterOrEqual 2
            $json.results | Should -Not -BeNullOrEmpty
        }
    }

    Context 'Multi-source disclaimer loading and resolution' {
        BeforeAll {
            $script:MultiRepoRoot = Join-Path $script:TempTestDir 'multi-repo'
            $multiConfigDir = Join-Path $script:MultiRepoRoot '.github/config'
            $multiInstructionDir = Join-Path $script:MultiRepoRoot '.github/instructions'
            $multiSecurityDir = Join-Path $multiInstructionDir 'security'
            $script:MultiDisclaimerDir = Join-Path $script:MultiRepoRoot 'multi-disclaimers'
            foreach ($dir in @($multiConfigDir, $multiInstructionDir, $multiSecurityDir, $script:MultiDisclaimerDir)) {
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
            }
            Copy-Item -Path $script:FooterConfigPath -Destination (Join-Path $multiConfigDir 'footer-with-review.yml') -Force

            $script:RaiOnlyRelative = 'multi-disclaimers/rai.md'
            $script:RaiOnlyPath = Join-Path $script:MultiRepoRoot $script:RaiOnlyRelative
            Set-Content -Path $script:RaiOnlyPath -Value @"
# RAI Disclaimers

## RAI Planning

> [!CAUTION]
> **Disclaimer:** This agent is an assistive tool only. It does not provide legal, regulatory, or compliance advice.
"@ -Encoding utf8

            $script:SsscOnlyRelative = 'multi-disclaimers/sssc.md'
            $script:SsscOnlyPath = Join-Path $script:MultiRepoRoot $script:SsscOnlyRelative
            Set-Content -Path $script:SsscOnlyPath -Value @"
# Security Disclaimers

## SSSC

> [!CAUTION]
> **Disclaimer:** This SSSC agent is an assistive tool only. It does not provide security, legal, or compliance advice.
"@ -Encoding utf8

            $script:DuplicateRaiRelative = 'multi-disclaimers/rai-duplicate.md'
            $script:DuplicateRaiPath = Join-Path $script:MultiRepoRoot $script:DuplicateRaiRelative
            Set-Content -Path $script:DuplicateRaiPath -Value @"
# Duplicate RAI Disclaimers

## RAI Planning

> [!CAUTION]
> **Disclaimer:** Duplicate RAI disclaimer that must not shadow the primary source.
"@ -Encoding utf8

            Set-Content -Path (Join-Path $multiInstructionDir 'handoff-summary.instructions.md') -Value @"
---
description: RAI handoff
---

# Template for handoff-summary

$($script:Tier1Text)

$($script:CheckboxText)

$($script:DisclaimerText)
"@ -Encoding utf8

            Set-Content -Path (Join-Path $multiSecurityDir 'sssc-handoff-summary.instructions.md') -Value @"
---
description: SSSC handoff
---

# Template for sssc-handoff-summary

$($script:Tier1Text)

$($script:CheckboxText)

$($script:SsscDisclaimerText)
"@ -Encoding utf8
        }

        It 'Merges disclaimers across multiple -DisclaimerSourcePath entries' {
            Mock git { $script:MultiRepoRoot } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
            Mock Write-Host {}

            $result = Test-AIArtifactValidation `
                -Paths @('.github/instructions') `
                -FooterConfigPath '.github/config/footer-with-review.yml' `
                -DisclaimerSourcePath @($script:RaiOnlyRelative, $script:SsscOnlyRelative) `
                -FailOnMissing

            $result.FilesWithArtifacts | Should -Be 2
            $result.FilesWithIssues | Should -Be 0
            $result.HasFailures | Should -BeFalse
        }

        It 'Resolves absolute paths supplied in -DisclaimerSourcePath' {
            $outsideDir = Join-Path ([System.IO.Path]::GetTempPath()) "ExternalDisclaimer_$([guid]::NewGuid().ToString('N'))"
            New-Item -ItemType Directory -Path $outsideDir -Force | Out-Null
            try {
                $absoluteDisclaimerPath = Join-Path $outsideDir 'external-sssc.md'
                Copy-Item -Path $script:SsscOnlyPath -Destination $absoluteDisclaimerPath -Force

                Mock git { $script:MultiRepoRoot } -ParameterFilter { $args[0] -eq 'rev-parse' }
                Mock Write-CIAnnotation {}
                Mock Test-CIEnvironment { $false }
                Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
                Mock Write-Host {}

                $result = Test-AIArtifactValidation `
                    -Paths @('.github/instructions') `
                    -FooterConfigPath '.github/config/footer-with-review.yml' `
                    -DisclaimerSourcePath @($script:RaiOnlyPath, $absoluteDisclaimerPath) `
                    -FailOnMissing

                $result.FilesWithArtifacts | Should -Be 2
                $result.FilesWithIssues | Should -Be 0
                $result.HasFailures | Should -BeFalse
            }
            finally {
                Remove-Item -Path $outsideDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        It 'Rejects cross-file duplicate disclaimer slugs' {
            Mock git { $script:MultiRepoRoot } -ParameterFilter { $args[0] -eq 'rev-parse' }
            Mock Write-CIAnnotation {}
            Mock Test-CIEnvironment { $false }
            Mock Write-Host {}

            {
                Test-AIArtifactValidation `
                    -Paths @('.github/instructions') `
                    -FooterConfigPath '.github/config/footer-with-review.yml' `
                    -DisclaimerSourcePath @($script:RaiOnlyRelative, $script:DuplicateRaiRelative) `
                    -FailOnMissing
            } | Should -Throw '*already been added*'
        }

        It 'Declares and loads all seven default canonical disclaimer sources without duplicate slugs' {
            $scriptFile = (Resolve-Path (Join-Path $PSScriptRoot '../../linting/Validate-PlannerArtifacts.ps1')).Path
            $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
            $paramAst = (Get-Command $scriptFile).ScriptBlock.Ast.ParamBlock.Parameters |
                Where-Object { $_.Name.VariablePath.UserPath -eq 'DisclaimerSourcePath' }
            $defaultSources = @(
                $paramAst.DefaultValue.FindAll(
                    { param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] },
                    $true
                ) | ForEach-Object { $_.Value }
            )

            $defaultSources | Should -HaveCount 7
            $defaultSources | Should -Be @(
                '.github/plugins/sdlc-security/skills/project-planning/security-disclaimers/SKILL.md'
                '.github/plugins/sdlc-security/skills/privacy/privacy-disclaimers/SKILL.md'
                '.github/plugins/sdlc-security/skills/rai/rai-disclaimers/SKILL.md'
                '.github/plugins/project-planning/skills/project-planning/project-planning-disclaimers/SKILL.md'
                '.github/plugins/base/skills/coding-standards/code-review/references/code-review-disclaimer.md'
                '.github/plugins/sdlc-security/skills/accessibility/accessibility/references/accessibility-review-disclaimer.md'
                '.github/skills/shared/disclaimer-language/SKILL.md'
            )

            $mergedDisclaimers = @{}
            foreach ($source in $defaultSources) {
                $loaded = Import-DisclaimerSource -SourcePath ([IO.Path]::GetFullPath($source, $repoRoot))
                $mergedDisclaimers += $loaded.disclaimers
            }
            $mergedDisclaimers.Count | Should -BeGreaterOrEqual 14
        }
    }
}

Describe 'Backlog handoff classification' -Tag 'Unit' {
    BeforeAll {
        # These cases run against the real repository footer config so they prove the
        # shipped classification covers generated backlog handoffs, not a synthetic fixture.
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $script:RealFooterConfig = Import-FooterConfig -ConfigPath (Join-Path $repoRoot '.github/config/footer-with-review.yml')
        $script:RealDisclaimerConfig = Import-DisclaimerSource -SourcePath $script:DisclaimerSourcePath

        $script:RealNoteText = $script:RealFooterConfig.footers.'ai-content-note'.text
        $script:RealCheckboxText = $script:RealFooterConfig.footers.'human-review-checkbox'.text

        $script:HandoffRoot = Join-Path $script:TempTestDir 'handoff-scope'
        $script:HandoffScopes = @(
            '.copilot-tracking/workitems/execution/test-scope'
            '.copilot-tracking/github-issues/execution/test-scope'
            '.copilot-tracking/jira-issues/execution/test-scope'
        )
        foreach ($scope in $script:HandoffScopes) {
            New-Item -ItemType Directory -Path (Join-Path $script:HandoffRoot $scope) -Force | Out-Null
        }

        # Mirror the real footer config and a disclaimer source into the fixture root so
        # discovery can run unmocked against a realistic repository layout.
        $fixtureConfigDir = Join-Path $script:HandoffRoot '.github/config'
        New-Item -ItemType Directory -Path $fixtureConfigDir -Force | Out-Null
        Copy-Item -Path (Join-Path $repoRoot '.github/config/footer-with-review.yml') -Destination (Join-Path $fixtureConfigDir 'footer-with-review.yml') -Force

        $fixtureDisclaimerDir = Join-Path $script:HandoffRoot '.github/skills/shared/disclaimer-language'
        New-Item -ItemType Directory -Path $fixtureDisclaimerDir -Force | Out-Null
        Copy-Item -Path $script:DisclaimerSourcePath -Destination (Join-Path $fixtureDisclaimerDir 'SKILL.md') -Force
    }

    It 'Classifies a scoped handoff.md as human-facing under <_>' -ForEach @(
        '.copilot-tracking/workitems/execution/test-scope'
        '.copilot-tracking/github-issues/execution/test-scope'
        '.copilot-tracking/jira-issues/execution/test-scope'
    ) {
        $refs = Find-ArtifactReferences `
            -ArtifactClassification $script:RealFooterConfig.'artifact-classification' `
            -RelativePath "$_/handoff.md"

        $refs.Count | Should -Be 1
        $refs[0].Tier | Should -Be 'human-facing'
        $refs[0].RequiredFooters | Should -Contain 'human-review-checkbox'
    }

    It 'Fails a scoped handoff.md that omits the human review checkbox' {
        $filePath = Join-Path $script:HandoffRoot '.copilot-tracking/github-issues/execution/test-scope/handoff.md'
        $content = "# Handoff - Scope`n`n## Planned Operations`n`n* [ ] GH001 - Create - ``{{TEMP-1}}`` - Summary`n`n$($script:RealNoteText)`n"
        Set-Content -Path $filePath -Value $content -Encoding utf8

        $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:RealFooterConfig -DisclaimerConfig $script:RealDisclaimerConfig -RepoRoot $script:HandoffRoot
        $result.Passed | Should -BeFalse
        ($result.Issues -join ' ') | Should -Match 'Human Review Checkbox'
    }

    It 'Passes a scoped handoff.md that carries both required footers' {
        $filePath = Join-Path $script:HandoffRoot '.copilot-tracking/github-issues/execution/test-scope/handoff.md'
        $content = "# Handoff - Scope`n`n## Planned Operations`n`n* [ ] GH001 - Create - ``{{TEMP-1}}`` - Summary`n`n## Human Review`n`n$($script:RealNoteText)`n`n$($script:RealCheckboxText)`n"
        Set-Content -Path $filePath -Value $content -Encoding utf8

        $result = Test-AIArtifactCompliance -FilePath $filePath -FooterConfig $script:RealFooterConfig -DisclaimerConfig $script:RealDisclaimerConfig -RepoRoot $script:HandoffRoot
        $result.Passed | Should -BeTrue
        $result.Issues.Count | Should -Be 0
    }

    It 'Discovers a generated handoff.md, which does not use the .instructions.md suffix' {
        $filePath = Join-Path $script:HandoffRoot '.copilot-tracking/github-issues/execution/test-scope/handoff.md'
        $content = "# Handoff - Scope`n`n## Planned Operations`n`n* [ ] GH001 - Create - ``{{TEMP-1}}`` - Summary`n`n$($script:RealNoteText)`n"
        Set-Content -Path $filePath -Value $content -Encoding utf8

        Mock git { $script:HandoffRoot } -ParameterFilter { $args[0] -eq 'rev-parse' }
        Mock Write-CIAnnotation {}
        Mock Test-CIEnvironment { $false }
        Mock Get-StandardTimestamp { '2025-01-01T00:00:00Z' }
        Mock Write-Host {}

        $result = Test-AIArtifactValidation `
            -Paths @('.copilot-tracking/github-issues') `
            -FooterConfigPath '.github/config/footer-with-review.yml' `
            -DisclaimerSourcePath '.github/skills/shared/disclaimer-language/SKILL.md' `
            -FailOnMissing

        $result.FilesWithArtifacts | Should -Be 1
        $result.HasFailures | Should -BeTrue
    }
}
