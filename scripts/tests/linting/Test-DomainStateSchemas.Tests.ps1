#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Validates domain state schemas (RAI, Security, SSSC) against their fixture
    corpora, negative cases, and the accessibility coverage workflow template.
#>

# Enumerated at discovery time so -ForEach receives the fixture corpora before BeforeAll runs.
$script:raiFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/rai-state')).Path
$script:raiFixtureCases = Get-ChildItem -Path $script:raiFixturesDir -Filter '*.json' -File | Sort-Object Name | ForEach-Object {
    @{ Name = $_.Name; Path = $_.FullName }
}

$script:securityFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/security-state')).Path
$script:securityFixtureCases = Get-ChildItem -Path $script:securityFixturesDir -Filter '*.json' -File | Sort-Object Name | ForEach-Object {
    @{ Name = $_.Name; Path = $_.FullName }
}

$script:ssscFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/sssc-state')).Path
$script:ssscFixtureCases = Get-ChildItem -Path $script:ssscFixturesDir -Filter '*.json' -File | Sort-Object Name | ForEach-Object {
    @{ Name = $_.Name; Path = $_.FullName }
}

BeforeAll {
    Import-Module PowerShell-Yaml -ErrorAction Stop

    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
    $script:raiFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/rai-state')).Path
    $script:securityFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/security-state')).Path
    $script:ssscFixturesDir = (Resolve-Path (Join-Path $PSScriptRoot '../fixtures/sssc-state')).Path
    $script:raiSchemaPath = Join-Path $script:repoRoot '.github/plugins/trust-and-safety/skills/rai/responsible-ai/assets/schemas/rai-state.schema.json'
    $script:securitySchemaPath = Join-Path $script:repoRoot '.github/plugins/trust-and-safety/skills/security/security/assets/schemas/security-state.schema.json'
    $script:ssscSchemaPath = Join-Path $script:repoRoot '.github/plugins/trust-and-safety/skills/security/supply-chain/assets/schemas/sssc-state.schema.json'
    $script:a11yWorkflowTemplatePath = Join-Path $script:repoRoot '.github/plugins/trust-and-safety/skills/accessibility/accessibility/references/ci/accessibility-coverage.workflow-template.yml'

    $script:raiSchemaJson = Get-Content -LiteralPath $script:raiSchemaPath -Raw
    $script:securitySchemaJson = Get-Content -LiteralPath $script:securitySchemaPath -Raw
    $script:ssscSchemaJson = Get-Content -LiteralPath $script:ssscSchemaPath -Raw

    function Test-Iso8601DateTime {
        param([object]$Value)
        if ($null -eq $Value) { return $true }
        if ($Value -is [DateTime] -or $Value -is [DateTimeOffset]) { return $true }
        if ($Value -isnot [string]) { return $false }
        if ($Value -notmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})$') {
            return $false
        }
        $parsed = [DateTimeOffset]::MinValue
        return [DateTimeOffset]::TryParse($Value, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$parsed)
    }

    function Assert-FixtureValidates {
        param(
            [string]$FixturePath,
            [string]$SchemaJson,
            [string]$SchemaName
        )

        $fixtureJson = Get-Content -LiteralPath $FixturePath -Raw
        $parsed = $fixtureJson | ConvertFrom-Json -AsHashtable
        $testErrors = $null
        $result = Test-Json -Json $fixtureJson -Schema $SchemaJson -ErrorAction SilentlyContinue -ErrorVariable testErrors
        if (-not $result) {
            $detail = ($testErrors | ForEach-Object { $_.ToString() }) -join '; '
            throw "Fixture $([System.IO.Path]::GetFileName($FixturePath)) failed $SchemaName validation: $detail"
        }
        $result | Should -BeTrue
        (Test-Iso8601DateTime -Value $parsed['disclaimerShownAt']) | Should -BeTrue
        foreach ($entry in @($parsed['noticeLog'])) {
            (Test-Iso8601DateTime -Value $entry['shownAt']) | Should -BeTrue
        }
        foreach ($gate in $parsed['phaseGates'].Values) {
            if ($gate -is [hashtable] -and $gate.ContainsKey('confirmedAt')) {
                (Test-Iso8601DateTime -Value $gate['confirmedAt']) | Should -BeTrue
            }
        }
    }
}

Describe 'RAI state schema validates fixture corpus and rejects invalid payloads' -Tag 'Unit' {
    It 'Has 6 RAI fixtures and parses schema as JSON' {
        @(Get-ChildItem -Path $script:raiFixturesDir -Filter '*.json' -File) | Should -HaveCount 6
        { $script:raiSchemaJson | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Fixture <Name> validates against rai-state schema' -ForEach $script:raiFixtureCases {
        Assert-FixtureValidates -FixturePath $Path -SchemaJson $script:raiSchemaJson -SchemaName 'rai-state'
    }

    It 'Rejects missing required field, invalid phase, invalid gate value, and invalid date' {
        $baseObj = Get-Content -LiteralPath (Join-Path $script:raiFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable

        $missingRequired = $baseObj.Clone()
        $missingRequired.Remove('projectSlug')
        (Test-Json -Json ($missingRequired | ConvertTo-Json -Depth 15) -Schema $script:raiSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidPhase = $baseObj.Clone()
        $invalidPhase['currentPhase'] = 9
        (Test-Json -Json ($invalidPhase | ConvertTo-Json -Depth 15) -Schema $script:raiSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidGate = Get-Content -LiteralPath (Join-Path $script:raiFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable
        $invalidGate['phaseGates']['phase1'] = 'bogus-gate'
        (Test-Json -Json ($invalidGate | ConvertTo-Json -Depth 15) -Schema $script:raiSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidDateType = $baseObj.Clone()
        $invalidDateType['disclaimerShownAt'] = 12345
        (Test-Json -Json ($invalidDateType | ConvertTo-Json -Depth 15) -Schema $script:raiSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse
        (Test-Iso8601DateTime -Value 'not-a-timestamp') | Should -BeFalse
    }
}

Describe 'Security state schema validates fixture corpus and rejects invalid payloads' -Tag 'Unit' {
    It 'Has 7 Security fixtures and parses schema as JSON' {
        @(Get-ChildItem -Path $script:securityFixturesDir -Filter '*.json' -File) | Should -HaveCount 7
        { $script:securitySchemaJson | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Fixture <Name> validates against security-state schema' -ForEach $script:securityFixtureCases {
        Assert-FixtureValidates -FixturePath $Path -SchemaJson $script:securitySchemaJson -SchemaName 'security-state'
    }

    It 'Rejects missing required field, invalid phase, invalid gate value, and invalid date' {
        $baseObj = Get-Content -LiteralPath (Join-Path $script:securityFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable

        $missingRequired = $baseObj.Clone()
        $missingRequired.Remove('securityPlanFile')
        (Test-Json -Json ($missingRequired | ConvertTo-Json -Depth 15) -Schema $script:securitySchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidPhase = $baseObj.Clone()
        $invalidPhase['currentPhase'] = 0
        (Test-Json -Json ($invalidPhase | ConvertTo-Json -Depth 15) -Schema $script:securitySchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidGate = Get-Content -LiteralPath (Join-Path $script:securityFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable
        $invalidGate['phaseGates']['phase1'] = 'invalid-status'
        (Test-Json -Json ($invalidGate | ConvertTo-Json -Depth 15) -Schema $script:securitySchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidDateType = $baseObj.Clone()
        $invalidDateType['disclaimerShownAt'] = 12345
        (Test-Json -Json ($invalidDateType | ConvertTo-Json -Depth 15) -Schema $script:securitySchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse
        (Test-Iso8601DateTime -Value '2026-99-99T00:00:00Z') | Should -BeFalse
    }
}

Describe 'SSSC state schema validates fixture corpus and rejects invalid payloads' -Tag 'Unit' {
    It 'Has 4 SSSC fixtures and parses schema as JSON' {
        @(Get-ChildItem -Path $script:ssscFixturesDir -Filter '*.json' -File) | Should -HaveCount 4
        { $script:ssscSchemaJson | ConvertFrom-Json } | Should -Not -Throw
    }

    It 'Fixture <Name> validates against sssc-state schema' -ForEach $script:ssscFixtureCases {
        Assert-FixtureValidates -FixturePath $Path -SchemaJson $script:ssscSchemaJson -SchemaName 'sssc-state'
    }

    It 'Rejects missing required field, invalid phase, invalid gate value, and invalid date' {
        $baseObj = Get-Content -LiteralPath (Join-Path $script:ssscFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable

        $missingRequired = $baseObj.Clone()
        $missingRequired.Remove('ssscPlanFile')
        (Test-Json -Json ($missingRequired | ConvertTo-Json -Depth 15) -Schema $script:ssscSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidPhase = $baseObj.Clone()
        $invalidPhase['currentPhase'] = 7
        (Test-Json -Json ($invalidPhase | ConvertTo-Json -Depth 15) -Schema $script:ssscSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidGate = Get-Content -LiteralPath (Join-Path $script:ssscFixturesDir 'phase-1-minimal.json') -Raw | ConvertFrom-Json -AsHashtable
        $invalidGate['phaseGates']['phase1'] = 'unknown-gate'
        (Test-Json -Json ($invalidGate | ConvertTo-Json -Depth 15) -Schema $script:ssscSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse

        $invalidDateType = $baseObj.Clone()
        $invalidDateType['disclaimerShownAt'] = 12345
        (Test-Json -Json ($invalidDateType | ConvertTo-Json -Depth 15) -Schema $script:ssscSchemaJson -ErrorAction SilentlyContinue) | Should -BeFalse
        (Test-Iso8601DateTime -Value 'not-an-iso-date') | Should -BeFalse
    }
}

Describe 'Accessibility coverage workflow template contract' -Tag 'Unit' {
    It 'Parses cleanly as valid YAML and retains required job and evidence structure' {
        Test-Path -LiteralPath $script:a11yWorkflowTemplatePath -PathType Leaf | Should -BeTrue
        $raw = Get-Content -LiteralPath $script:a11yWorkflowTemplatePath -Raw
        $workflow = $raw | ConvertFrom-Yaml

        $workflow | Should -Not -BeNullOrEmpty
        $workflow.name | Should -Not -BeNullOrEmpty
        $workflow.jobs | Should -Not -BeNullOrEmpty
        $workflow.jobs.ContainsKey('runtime-accessibility') | Should -BeTrue

        $job = $workflow.jobs['runtime-accessibility']
        $job.permissions['contents'] | Should -Be 'read'
        $job.env['TARGET_EVIDENCE_BUNDLE'] | Should -Not -BeNullOrEmpty
        $job.env['TARGET_VALIDATION_MANIFEST'] | Should -Not -BeNullOrEmpty
        $job.env['TARGET_SCHEMA_REPORT'] | Should -Not -BeNullOrEmpty
        $job.env['HARNESS_DIR'] | Should -Not -BeNullOrEmpty
        $job.env['HARNESS_PROJECT_DIR'] | Should -Not -BeNullOrEmpty

        $stepNames = @($job.steps | ForEach-Object { $_['name'] })
        $stepNames | Should -Contain 'Run runtime accessibility harness'
        $stepNames | Should -Contain 'Enforce accessibility probe failures (tier-graduated)'
    }
}
