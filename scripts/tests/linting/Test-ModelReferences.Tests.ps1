#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    $script:ScriptPath = Join-Path $PSScriptRoot '../../linting/Test-ModelReferences.ps1'
    . $script:ScriptPath

    # Suppress Write-Host output during tests
    Mock Write-Host {}

    # Create temp directory for test fixtures
    $script:TempDir = Join-Path ([System.IO.Path]::GetTempPath()) "ModelRefTests_$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $script:TempDir -Force | Out-Null
}

AfterAll {
    if (Test-Path $script:TempDir) {
        Remove-Item -Path $script:TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

#region Get-FrontmatterFromFile Tests

Describe 'Get-FrontmatterFromFile' -Tag 'Unit' {
    BeforeAll {
        $script:FixtureDir = Join-Path $script:TempDir 'frontmatter'
        New-Item -ItemType Directory -Path $script:FixtureDir -Force | Out-Null
    }

    Context 'when file has valid frontmatter' {
        It 'Returns parsed hashtable with string model' {
            $filePath = Join-Path $script:FixtureDir 'valid-string.agent.md'
            @"
---
name: Test Agent
model: Claude Haiku 4.5 (copilot)
---

# Content
"@ | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['name'] | Should -Be 'Test Agent'
            $result['model'] | Should -Be 'Claude Haiku 4.5 (copilot)'
        }

        It 'Returns parsed hashtable with array model' {
            $filePath = Join-Path $script:FixtureDir 'valid-array.agent.md'
            @"
---
name: Test Agent
model:
  - Claude Haiku 4.5 (copilot)
  - GPT-5.4 mini (copilot)
---

# Content
"@ | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result | Should -Not -BeNullOrEmpty
            $result['model'] | Should -HaveCount 2
        }

        It 'Handles frontmatter with additional properties' {
            $filePath = Join-Path $script:FixtureDir 'extra-props.prompt.md'
            @"
---
description: 'A test prompt'
agent: 'agent'
model: GPT-5.4 mini (copilot)
---

# Content
"@ | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result['description'] | Should -Be 'A test prompt'
            $result['agent'] | Should -Be 'agent'
            $result['model'] | Should -Be 'GPT-5.4 mini (copilot)'
        }
    }

    Context 'when file has no frontmatter' {
        It 'Returns null for file without frontmatter' {
            $filePath = Join-Path $script:FixtureDir 'no-frontmatter.agent.md'
            @"
# Just a heading

No frontmatter here.
"@ | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result | Should -BeNullOrEmpty
        }

        It 'Returns null for empty file' {
            $filePath = Join-Path $script:FixtureDir 'empty.agent.md'
            '' | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result | Should -BeNullOrEmpty
        }
    }

    Context 'when file has invalid YAML' {
        It 'Returns null and writes warning for malformed YAML' {
            $filePath = Join-Path $script:FixtureDir 'bad-yaml.agent.md'
            @"
---
name: [unclosed bracket
model: bad: yaml: here
---

# Content
"@ | Set-Content -Path $filePath -Encoding utf8

            $result = Get-FrontmatterFromFile -FilePath $filePath
            $result | Should -BeNullOrEmpty
        }
    }
}

#endregion

#region Get-ModelReferences Tests

Describe 'Get-ModelReferences' -Tag 'Unit' {
    Context 'when frontmatter has no model property' {
        It 'Returns empty array' {
            $frontmatter = @{ name = 'Test Agent'; description = 'No model here' }
            $result = Get-ModelReferences -Frontmatter $frontmatter
            $result | Should -HaveCount 0
        }
    }

    Context 'when model is a string' {
        It 'Returns single-element array' {
            $frontmatter = @{ model = 'Claude Haiku 4.5 (copilot)' }
            $result = @(Get-ModelReferences -Frontmatter $frontmatter)
            $result | Should -HaveCount 1
            $result[0] | Should -Be 'Claude Haiku 4.5 (copilot)'
        }
    }

    Context 'when model is an array' {
        It 'Returns all model names' {
            $frontmatter = @{ model = @('Claude Haiku 4.5 (copilot)', 'GPT-5.4 mini (copilot)', 'Gemini 3 Flash (Preview) (copilot)') }
            $result = Get-ModelReferences -Frontmatter $frontmatter
            $result | Should -HaveCount 3
            $result[0] | Should -Be 'Claude Haiku 4.5 (copilot)'
            $result[1] | Should -Be 'GPT-5.4 mini (copilot)'
            $result[2] | Should -Be 'Gemini 3 Flash (Preview) (copilot)'
        }

        It 'Returns single-element array for single-item list' {
            $frontmatter = @{ model = @('GPT-5.4 mini (copilot)') }
            $result = @(Get-ModelReferences -Frontmatter $frontmatter)
            $result | Should -HaveCount 1
            $result[0] | Should -Be 'GPT-5.4 mini (copilot)'
        }
    }

    Context 'when model value is null' {
        It 'Returns empty array' {
            $frontmatter = @{ model = $null }
            $result = Get-ModelReferences -Frontmatter $frontmatter
            $result | Should -HaveCount 0
        }
    }
}

#endregion

#region Test-ModelValueIsArray Tests

Describe 'Test-ModelValueIsArray' -Tag 'Unit' {
    Context 'when model is a string' {
        It 'Returns false' {
            $frontmatter = @{ model = 'Claude Haiku 4.5 (copilot)' }
            Test-ModelValueIsArray -Frontmatter $frontmatter | Should -BeFalse
        }
    }

    Context 'when model is an array' {
        It 'Returns true for a multi-item list' {
            $frontmatter = @{ model = @('Claude Haiku 4.5 (copilot)', 'GPT-5.4 mini (copilot)') }
            Test-ModelValueIsArray -Frontmatter $frontmatter | Should -BeTrue
        }

        It 'Returns true for a single-item list' {
            $frontmatter = @{ model = @('GPT-5.4 mini (copilot)') }
            Test-ModelValueIsArray -Frontmatter $frontmatter | Should -BeTrue
        }
    }

    Context 'when model value is null' {
        It 'Returns false' {
            $frontmatter = @{ model = $null }
            Test-ModelValueIsArray -Frontmatter $frontmatter | Should -BeFalse
        }
    }

    Context 'when model property is absent' {
        It 'Returns false' {
            $frontmatter = @{ name = 'Test Agent' }
            Test-ModelValueIsArray -Frontmatter $frontmatter | Should -BeFalse
        }
    }
}

#endregion

#region Invoke-ModelReferenceValidation Tests

Describe 'Invoke-ModelReferenceValidation' -Tag 'Unit' {
    BeforeAll {
        $script:ValidationDir = Join-Path $script:TempDir 'validation'
        New-Item -ItemType Directory -Path $script:ValidationDir -Force | Out-Null

        # Create a minimal catalog
        $script:CatalogDir = Join-Path $script:TempDir 'catalog'
        New-Item -ItemType Directory -Path $script:CatalogDir -Force | Out-Null
        $script:TestCatalogPath = Join-Path $script:CatalogDir 'model-catalog.json'
    }

    Context 'when catalog does not exist' {
        It 'Throws error for missing catalog' {
            $nonexistentPath = Join-Path $script:CatalogDir 'nonexistent.json'
            { Invoke-ModelReferenceValidation -CatalogPath $nonexistentPath -ScanPath $script:ValidationDir } | Should -Throw '*not found*'
        }
    }

    Context 'when all models are valid' {
        BeforeAll {
            $script:ValidDir = Join-Path $script:ValidationDir 'valid-models'
            New-Item -ItemType Directory -Path $script:ValidDir -Force | Out-Null

            # Create catalog with known models
            $catalog = @{
                lastUpdated = '2026-05-06'
                source      = 'https://example.com'
                models      = @(
                    @{ name = 'Claude Haiku 4.5 (copilot)'; tier = 'fast'; multiplier = 0.33; status = 'ga' }
                    @{ name = 'GPT-5.4 mini (copilot)'; tier = 'fast'; multiplier = 0.33; status = 'ga' }
                    @{ name = 'Gemini 3 Flash (Preview) (copilot)'; tier = 'fast'; multiplier = 0.33; status = 'preview' }
                )
            }
            $catalog | ConvertTo-Json -Depth 5 | Set-Content -Path $script:TestCatalogPath -Encoding utf8

            # Create agent file with valid model array
            @"
---
name: Valid Agent
model: Claude Haiku 4.5 (copilot)
---

# Agent
"@ | Set-Content -Path (Join-Path $script:ValidDir 'test.agent.md') -Encoding utf8

            # Create prompt file with valid model array
            @"
---
description: Valid Prompt
model:
  - GPT-5.4 mini (copilot)
  - Gemini 3 Flash (Preview) (copilot)
---

# Prompt
"@ | Set-Content -Path (Join-Path $script:ValidDir 'test.prompt.md') -Encoding utf8

            $script:ValidResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:ValidDir
        }

        It 'Reports zero invalid references' {
            $script:ValidResult.invalidReferences | Should -Be 0
        }

        It 'Reports correct total references' {
            $script:ValidResult.totalReferences | Should -Be 3
        }

        It 'Reports correct valid references' {
            $script:ValidResult.validReferences | Should -Be 3
        }

        It 'Reports correct files with models count' {
            $script:ValidResult.filesWithModels | Should -Be 2
        }

        It 'Reports correct total file count' {
            $script:ValidResult.totalFiles | Should -Be 2
        }

        It 'Returns empty errors array' {
            $script:ValidResult.errors | Should -HaveCount 0
        }

        It 'Returns results for each file with models' {
            $script:ValidResult.results | Should -HaveCount 2
        }

        It 'Marks all results as valid status' {
            $script:ValidResult.results | ForEach-Object { $_.status | Should -Be 'valid' }
        }

        It 'Includes catalog last updated date' {
            $script:ValidResult.catalogLastUpdated | Should -Be '2026-05-06'
        }
    }

    Context 'when models are invalid' {
        BeforeAll {
            $script:InvalidDir = Join-Path $script:ValidationDir 'invalid-models'
            New-Item -ItemType Directory -Path $script:InvalidDir -Force | Out-Null

            # Create prompt file with invalid model in array
            @"
---
description: Bad Prompt
model:
  - Claude Haiku 4.5 (copilot)
  - Nonexistent Model (copilot)
---

# Prompt
"@ | Set-Content -Path (Join-Path $script:InvalidDir 'bad.prompt.md') -Encoding utf8

            $script:InvalidResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:InvalidDir
        }

        It 'Reports one invalid reference' {
            $script:InvalidResult.invalidReferences | Should -Be 1
        }

        It 'Reports one valid reference' {
            $script:InvalidResult.validReferences | Should -Be 1
        }

        It 'Contains error with model name' {
            $script:InvalidResult.errors | Should -HaveCount 1
            $script:InvalidResult.errors[0].model | Should -Be 'Nonexistent Model (copilot)'
        }

        It 'Contains descriptive error message' {
            $script:InvalidResult.errors[0].message | Should -Match 'Unrecognized model'
        }

        It 'Marks file result as invalid' {
            $script:InvalidResult.results[0].status | Should -Be 'invalid'
        }
    }

    Context 'when models are retiring' {
        BeforeAll {
            $script:RetiringDir = Join-Path $script:ValidationDir 'retiring-models'
            New-Item -ItemType Directory -Path $script:RetiringDir -Force | Out-Null

            # Create catalog with a retiring model
            $retiringCatalog = @{
                lastUpdated = '2026-05-06'
                source      = 'https://example.com'
                models      = @(
                    @{ name = 'Claude Haiku 4.5 (copilot)'; tier = 'fast'; multiplier = 0.33; status = 'ga' }
                    @{ name = 'Old Model (copilot)'; tier = 'fast'; multiplier = 0.33; status = 'retiring'; retiredDate = '2026-06-01' }
                )
            }
            $script:RetiringCatalogPath = Join-Path $script:CatalogDir 'retiring-catalog.json'
            $retiringCatalog | ConvertTo-Json -Depth 5 | Set-Content -Path $script:RetiringCatalogPath -Encoding utf8

            # Create prompt file with retiring model in array
            @"
---
description: Retiring Prompt
model:
  - Old Model (copilot)
  - Claude Haiku 4.5 (copilot)
---

# Prompt
"@ | Set-Content -Path (Join-Path $script:RetiringDir 'retiring.prompt.md') -Encoding utf8

            $script:RetiringResult = Invoke-ModelReferenceValidation -CatalogPath $script:RetiringCatalogPath -ScanPath $script:RetiringDir
        }

        It 'Reports one retiring reference' {
            $script:RetiringResult.retiringReferences | Should -Be 1
        }

        It 'Reports zero invalid references' {
            $script:RetiringResult.invalidReferences | Should -Be 0
        }

        It 'Counts retiring model as valid' {
            $script:RetiringResult.validReferences | Should -Be 2
        }

        It 'Contains warning with retiring model name' {
            $script:RetiringResult.warnings | Should -HaveCount 1
            $script:RetiringResult.warnings[0].model | Should -Be 'Old Model (copilot)'
        }

        It 'Contains descriptive warning message' {
            $script:RetiringResult.warnings[0].message | Should -Match 'retiring'
        }

        It 'Marks file result as warning status' {
            $script:RetiringResult.results[0].status | Should -Be 'warning'
        }
    }

    Context 'when file has both invalid and retiring models' {
        BeforeAll {
            $script:MixedDir = Join-Path $script:ValidationDir 'mixed-models'
            New-Item -ItemType Directory -Path $script:MixedDir -Force | Out-Null

            # Create prompt file with both invalid and retiring model
            @"
---
description: Mixed Prompt
model:
  - Old Model (copilot)
  - Fake Model (copilot)
---

# Prompt
"@ | Set-Content -Path (Join-Path $script:MixedDir 'mixed.prompt.md') -Encoding utf8

            $script:MixedResult = Invoke-ModelReferenceValidation -CatalogPath $script:RetiringCatalogPath -ScanPath $script:MixedDir
        }

        It 'Marks file as invalid when both retiring and invalid present' {
            $script:MixedResult.results[0].status | Should -Be 'invalid'
        }

        It 'Reports one invalid and one retiring' {
            $script:MixedResult.invalidReferences | Should -Be 1
            $script:MixedResult.retiringReferences | Should -Be 1
        }
    }

    Context 'when an agent file declares an array-form model' {
        BeforeAll {
            $script:AgentArrayDir = Join-Path $script:ValidationDir 'agent-array-model'
            New-Item -ItemType Directory -Path $script:AgentArrayDir -Force | Out-Null

            # Agent file with array-form model, both entries otherwise valid
            @"
---
name: Array Agent
model:
  - Claude Haiku 4.5 (copilot)
  - GPT-5.4 mini (copilot)
---

# Agent
"@ | Set-Content -Path (Join-Path $script:AgentArrayDir 'array.agent.md') -Encoding utf8

            $script:AgentArrayResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:AgentArrayDir
        }

        It 'Marks file result as invalid' {
            $script:AgentArrayResult.results[0].status | Should -Be 'invalid'
        }

        It 'Reports every array entry as an invalid reference' {
            $script:AgentArrayResult.invalidReferences | Should -Be 2
        }

        It 'Reports zero valid references' {
            $script:AgentArrayResult.validReferences | Should -Be 0
        }

        It 'Contains one descriptive error about array-form model' {
            $script:AgentArrayResult.errors | Should -HaveCount 1
            $script:AgentArrayResult.errors[0].message | Should -Match 'Array-form model is not supported for agent files'
        }
    }

    Context 'when an agent file declares an empty array-form model' {
        BeforeAll {
            $script:AgentEmptyArrayDir = Join-Path $script:ValidationDir 'agent-empty-array-model'
            New-Item -ItemType Directory -Path $script:AgentEmptyArrayDir -Force | Out-Null

            # Agent file with an empty array-form model (model: [])
            @"
---
name: Empty Array Agent
model: []
---

# Agent
"@ | Set-Content -Path (Join-Path $script:AgentEmptyArrayDir 'empty-array.agent.md') -Encoding utf8

            $script:AgentEmptyArrayResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:AgentEmptyArrayDir
        }

        It 'Does not skip the file via the zero-model early return' {
            $script:AgentEmptyArrayResult.results | Should -HaveCount 1
        }

        It 'Marks file result as invalid' {
            $script:AgentEmptyArrayResult.results[0].status | Should -Be 'invalid'
        }

        It 'Counts the file among files with models' {
            $script:AgentEmptyArrayResult.filesWithModels | Should -Be 1
        }

        It 'Reports one invalid reference' {
            $script:AgentEmptyArrayResult.invalidReferences | Should -Be 1
        }

        It 'Reports zero valid references' {
            $script:AgentEmptyArrayResult.validReferences | Should -Be 0
        }

        It 'Contains one descriptive error about array-form model' {
            $script:AgentEmptyArrayResult.errors | Should -HaveCount 1
            $script:AgentEmptyArrayResult.errors[0].message | Should -Match 'Array-form model is not supported for agent files'
        }
    }

    Context 'when agent references a Copilot App model ID' {
        BeforeAll {
            $script:ModelIdDir = Join-Path $script:ValidationDir 'model-ids'
            New-Item -ItemType Directory -Path $script:ModelIdDir -Force | Out-Null

            $idCatalog = @{
                lastUpdated       = '2026-12-09'
                source            = 'https://example.com'
                providerAllowlist = @('Google', 'Anthropic')
                models            = @(
                    @{ id = 'gemini-4-neon'; name = 'Gemini 4 Neon (copilot)'; family = 'gemini'; tier = 'standard'; multiplier = 1; status = 'ga'; provider = 'Google' }
                    @{ id = 'gemini-4-hydrogen'; name = 'Gemini 4 Hydrogen (copilot)'; family = 'gemini'; tier = 'fast'; multiplier = 0.33; status = 'ga'; provider = 'Google' }
                    @{ id = 'grok-4.7'; name = 'Grok 4.7 (copilot)'; family = 'grok'; tier = 'standard'; multiplier = 1; status = 'ga'; provider = 'xAI' }
                )
            }
            $script:IdCatalogPath = Join-Path $script:CatalogDir 'id-catalog.json'
            $idCatalog | ConvertTo-Json -Depth 5 | Set-Content -Path $script:IdCatalogPath -Encoding utf8

            @"
---
name: Fast Subagent
model: gemini-4-hydrogen
---

# Agent
"@ | Set-Content -Path (Join-Path $script:ModelIdDir 'fast.agent.md') -Encoding utf8

            @"
---
name: Disallowed Provider Agent
model: grok-4.7
---

# Agent
"@ | Set-Content -Path (Join-Path $script:ModelIdDir 'disallowed.agent.md') -Encoding utf8

            $script:ModelIdResult = Invoke-ModelReferenceValidation -CatalogPath $script:IdCatalogPath -ScanPath $script:ModelIdDir
        }

        It 'Accepts an allowlisted Copilot App model ID' {
            $fastResult = $script:ModelIdResult.results | Where-Object { $_.file -like '*fast.agent.md' }
            $fastResult.status | Should -Be 'valid'
        }

        It 'Rejects a Copilot App model ID whose provider is outside providerAllowlist' {
            $disallowedResult = $script:ModelIdResult.results | Where-Object { $_.file -like '*disallowed.agent.md' }
            $disallowedResult.status | Should -Be 'invalid'
            $script:ModelIdResult.invalidReferences | Should -Be 1
            $script:ModelIdResult.errors[0].message | Should -Match "Provider 'xAI' is not in the allowed providers list"
        }
    }

    Context 'when files have no model property' {
        BeforeAll {
            $script:NoModelDir = Join-Path $script:ValidationDir 'no-model'
            New-Item -ItemType Directory -Path $script:NoModelDir -Force | Out-Null

            @"
---
name: No Model Agent
description: Agent without model
---

# Agent
"@ | Set-Content -Path (Join-Path $script:NoModelDir 'no-model.agent.md') -Encoding utf8

            $script:NoModelResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:NoModelDir
        }

        It 'Reports zero files with models' {
            $script:NoModelResult.filesWithModels | Should -Be 0
        }

        It 'Reports zero total references' {
            $script:NoModelResult.totalReferences | Should -Be 0
        }

        It 'Returns empty results array' {
            $script:NoModelResult.results | Should -HaveCount 0
        }

        It 'Counts the file in total files' {
            $script:NoModelResult.totalFiles | Should -Be 1
        }
    }

    Context 'when scan path has no matching files' {
        BeforeAll {
            $script:EmptyDir = Join-Path $script:ValidationDir 'empty'
            New-Item -ItemType Directory -Path $script:EmptyDir -Force | Out-Null

            $script:EmptyResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:EmptyDir
        }

        It 'Reports zero total files' {
            $script:EmptyResult.totalFiles | Should -Be 0
        }

        It 'Reports zero references' {
            $script:EmptyResult.totalReferences | Should -Be 0
        }
    }

    Context 'when files have no frontmatter' {
        BeforeAll {
            $script:NoFmDir = Join-Path $script:ValidationDir 'no-frontmatter'
            New-Item -ItemType Directory -Path $script:NoFmDir -Force | Out-Null

            @"
# No Frontmatter Agent

Just content, no YAML.
"@ | Set-Content -Path (Join-Path $script:NoFmDir 'bare.agent.md') -Encoding utf8

            $script:NoFmResult = Invoke-ModelReferenceValidation -CatalogPath $script:TestCatalogPath -ScanPath $script:NoFmDir
        }

        It 'Counts file in total but not in models' {
            $script:NoFmResult.totalFiles | Should -Be 1
            $script:NoFmResult.filesWithModels | Should -Be 0
        }
    }
}

#endregion

#region Write-ModelReferenceOutput Tests

Describe 'Write-ModelReferenceOutput' -Tag 'Unit' {
    BeforeAll {
        $script:OutputDir = Join-Path $script:TempDir 'output'
        New-Item -ItemType Directory -Path $script:OutputDir -Force | Out-Null
    }

    Context 'when validation has no errors' {
        BeforeAll {
            $script:CleanOutputPath = Join-Path $script:OutputDir 'clean-results.json'
            $script:CleanValidation = @{
                timestamp          = '2026-05-06T00:00:00Z'
                catalogLastUpdated = '2026-05-06'
                totalFiles         = 5
                filesWithModels    = 3
                totalReferences    = 4
                validReferences    = 4
                invalidReferences  = 0
                retiringReferences = 0
                results            = @(
                    @{ file = 'test.agent.md'; models = @('Model A (copilot)'); status = 'valid' }
                )
                warnings           = @()
                errors             = @()
            }

            $script:CleanExitCode = Write-ModelReferenceOutput -ValidationResult $script:CleanValidation -OutputPath $script:CleanOutputPath
        }

        It 'Returns exit code 0' {
            $script:CleanExitCode | Should -Be 0
        }

        It 'Writes JSON output file' {
            Test-Path $script:CleanOutputPath | Should -BeTrue
        }

        It 'Written JSON contains correct totalFiles' {
            $written = Get-Content $script:CleanOutputPath -Raw | ConvertFrom-Json
            $written.totalFiles | Should -Be 5
        }

        It 'Written JSON contains correct validReferences' {
            $written = Get-Content $script:CleanOutputPath -Raw | ConvertFrom-Json
            $written.validReferences | Should -Be 4
        }
    }

    Context 'when validation has invalid references' {
        BeforeAll {
            $script:ErrorOutputPath = Join-Path $script:OutputDir 'error-results.json'
            $script:ErrorValidation = @{
                timestamp          = '2026-05-06T00:00:00Z'
                catalogLastUpdated = '2026-05-06'
                totalFiles         = 2
                filesWithModels    = 1
                totalReferences    = 2
                validReferences    = 1
                invalidReferences  = 1
                retiringReferences = 0
                results            = @(
                    @{ file = 'bad.agent.md'; models = @('Model A (copilot)', 'Fake (copilot)'); status = 'invalid' }
                )
                warnings           = @()
                errors             = @(
                    @{ file = 'bad.agent.md'; model = 'Fake (copilot)'; message = "Unrecognized model: 'Fake (copilot)'" }
                )
            }

            $script:ErrorExitCode = Write-ModelReferenceOutput -ValidationResult $script:ErrorValidation -OutputPath $script:ErrorOutputPath
        }

        It 'Returns exit code 1' {
            $script:ErrorExitCode | Should -Be 1
        }

        It 'Writes JSON output file' {
            Test-Path $script:ErrorOutputPath | Should -BeTrue
        }

        It 'Written JSON contains error details' {
            $written = Get-Content $script:ErrorOutputPath -Raw | ConvertFrom-Json
            $written.errors | Should -HaveCount 1
        }
    }

    Context 'when validation has retiring references' {
        BeforeAll {
            $script:WarnOutputPath = Join-Path $script:OutputDir 'warn-results.json'
            $script:WarnValidation = @{
                timestamp          = '2026-05-06T00:00:00Z'
                catalogLastUpdated = '2026-05-06'
                totalFiles         = 1
                filesWithModels    = 1
                totalReferences    = 1
                validReferences    = 1
                invalidReferences  = 0
                retiringReferences = 1
                results            = @(
                    @{ file = 'old.agent.md'; models = @('Old Model (copilot)'); status = 'warning' }
                )
                warnings           = @(
                    @{ file = 'old.agent.md'; model = 'Old Model (copilot)'; message = "Model 'Old Model (copilot)' is retiring" }
                )
                errors             = @()
            }

            $script:WarnExitCode = Write-ModelReferenceOutput -ValidationResult $script:WarnValidation -OutputPath $script:WarnOutputPath
        }

        It 'Returns exit code 0 for warnings only' {
            $script:WarnExitCode | Should -Be 0
        }

        It 'Writes JSON with warning details' {
            $written = Get-Content $script:WarnOutputPath -Raw | ConvertFrom-Json
            $written.warnings | Should -HaveCount 1
        }
    }

    Context 'when output directory does not exist' {
        BeforeAll {
            $script:NestedOutputPath = Join-Path $script:OutputDir 'nested/deep/results.json'
            if (Test-Path (Split-Path $script:NestedOutputPath -Parent)) {
                Remove-Item (Split-Path $script:NestedOutputPath -Parent) -Recurse -Force
            }

            $script:NestedValidation = @{
                timestamp          = '2026-05-06T00:00:00Z'
                catalogLastUpdated = '2026-05-06'
                totalFiles         = 0
                filesWithModels    = 0
                totalReferences    = 0
                validReferences    = 0
                invalidReferences  = 0
                retiringReferences = 0
                results            = @()
                warnings           = @()
                errors             = @()
            }

            $script:NestedExitCode = Write-ModelReferenceOutput -ValidationResult $script:NestedValidation -OutputPath $script:NestedOutputPath
        }

        It 'Creates the directory and writes file' {
            Test-Path $script:NestedOutputPath | Should -BeTrue
        }

        It 'Returns exit code 0' {
            $script:NestedExitCode | Should -Be 0
        }
    }
}

#endregion
