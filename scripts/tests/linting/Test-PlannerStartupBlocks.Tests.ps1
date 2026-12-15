#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
<#
.SYNOPSIS
    Asserts planner startup announcements and instruction-level disclaimer contracts are present.
.NOTES
    Effective case count: 8 (1 `It` block x `-ForEach $script:plannerAgents` arity 2, plus 3 Security cadence tests and 3 Accessibility contract tests).
#>

$script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path

$securityAttribution = 'OWASP ASVS • OWASP Top 10 • NIST SSDF'
$ssscAttribution = 'OpenSSF Scorecard • SLSA Build Levels • OpenSSF Best Practices Badge • Sigstore • SBOM'

$script:plannerAgents = @(
    @{ Name = 'security-planner'; Attribution = $securityAttribution }
    @{ Name = 'sssc-planner';     Attribution = $ssscAttribution }
)

Describe 'Planner startup disclosures' -Tag 'Unit' {
    BeforeAll {
        Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/ArtifactHelpers.psm1') -Force
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
        $script:accessibilityIdentityPath = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path '.github/instructions/accessibility/accessibility-identity.instructions.md'
        $script:securityAgentPath = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path '.github/agents/security/security-planner.agent.md'
        $script:securityIdentityPath = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path '.github/instructions/security/identity.instructions.md'
        $script:sharedBasePath = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path '.github/skills/shared/planner-identity/SKILL.md'
        $script:disclaimerSourcePath = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path '.github/skills/shared/disclaimer-language/SKILL.md'
    }

    Context 'Security and SSSC planner startup attribution' {
        It 'Agent <Name> displays its framework attribution in the Startup Announcement' -ForEach $script:plannerAgents {
            $path = Resolve-CanonicalArtifactPath -RepoRoot $script:repoRoot -Path ".github/agents/security/$Name.agent.md"
            Test-Path $path | Should -BeTrue -Because "$Name.agent.md must exist"
            $content = Get-Content -Path $path -Raw
            $content | Should -Match '(?m)^##\s+Startup Announcement\s*$' -Because "$Name must have a ## Startup Announcement heading"
            $content | Should -BeLike "*$Attribution*" -Because "$Name must display its framework attribution"
        }
    }

    Context 'Security disclaimer cadence contract' {
        It 'Security entry surfaces preload the canonical disclaimer skill and halt when it is unavailable' {
            $paths = @(
                $script:securityAgentPath
            )

            foreach ($path in $paths) {
                $content = Get-Content -Path $path -Raw
                $content | Should -Match '(?ms)^skills:\s*$.*?^\s+-\s+security-disclaimers\s*$'
                $content | Should -Not -Match 'instruction file named `(?:disclaimer-language|security-disclaimers)'
                $content | Should -Match '`Security Planning` section of the preloaded `security-disclaimers` skill'
                $content | Should -Match 'cannot be found or loaded, halt before questions, analysis, state initialization, or phase work'
            }
        }

        It 'Security entry surfaces use null-gated automatic display and explicit redisplay details' {
            $paths = @(
                $script:securityAgentPath
            )

            foreach ($path in $paths) {
                $content = Get-Content -Path $path -Raw
                $content | Should -Match 'disclaimerShownAt.*null'
                $content | Should -Match 'suppress automatic redisplay during normal continuation'
                $content | Should -Match 'details\.reason: "user-requested-redisplay"'
                $content | Should -Not -Match 'start of every new conversation'
            }
        }

        It 'Shared and Security instructions agree on latest-display semantics' {
            $sharedBase = Get-Content -Path $script:sharedBasePath -Raw
            $securityIdentity = Get-Content -Path $script:securityIdentityPath -Raw
            $disclaimerSource = Get-Content -Path $script:disclaimerSourcePath -Raw

            $sharedBase | Should -Match 'RAI, SSSC, Security, Accessibility, and Privacy planners do'
            $sharedBase | Should -Not -Match 'Security Planner does not'
            $sharedBase | Should -Match 'details\.reason: "user-requested-redisplay"'
            $securityIdentity | Should -Match 'details\.reason: "user-requested-redisplay"'
            $securityIdentity | Should -Match 'update `state\.disclaimerShownAt` to the current timestamp'
            $disclaimerSource | Should -Match 'most recent time the full disclaimer was shown'
            $disclaimerSource | Should -Not -Match 'never overwritten'
        }
    }

    Context 'Accessibility instruction disclaimer contract' {
        It 'Requires the canonical accessibility disclaimer before Phase 1 work begins' {
            Test-Path $script:accessibilityIdentityPath | Should -BeTrue -Because 'Accessibility identity instructions must exist'
            $content = Get-Content -Path $script:accessibilityIdentityPath -Raw

            $content | Should -Match '(?m)^###\s+Session Start Display\s*$' -Because 'Accessibility identity must own its Session Start Display cadence'
            $content | Should -Match 'state\.disclaimerShownAt.*null' -Because 'Accessibility startup display must gate on null disclaimerShownAt'
            $content | Should -Match 'details\.reason: "user-requested-redisplay"' -Because 'Accessibility identity must define explicit user-requested redisplay logging'
            $content | Should -Match 'emit the canonical accessibility disclaimer block below verbatim before Phase 1 work begins' -Because 'Accessibility disclaimer must be upfront, not handoff-only'
        }

        It 'Records session-start disclaimer state and notice log updates' {
            Test-Path $script:accessibilityIdentityPath | Should -BeTrue -Because 'Accessibility identity instructions must exist'
            $content = Get-Content -Path $script:accessibilityIdentityPath -Raw

            $content | Should -Match 'Record the timestamp in `state\.disclaimerShownAt`' -Because 'Startup display must update planner state'
            $content | Should -Match 'noticeType: "session-start-disclaimer"' -Because 'Startup display must log the session-start notice type'
        }

        It 'Keeps session-start logging distinct from handoff artifact disclaimer logging' {
            Test-Path $script:accessibilityIdentityPath | Should -BeTrue -Because 'Accessibility identity instructions must exist'
            $content = Get-Content -Path $script:accessibilityIdentityPath -Raw

            $content | Should -Match 'emit the canonical accessibility disclaimer block below verbatim before Phase 1 work begins' -Because 'Canonical disclaimer source must define startup behavior'
            $content | Should -Match 'noticeType: "session-start-disclaimer"' -Because 'Canonical disclaimer source must define startup notice logging'
            $content | Should -Match 'noticeType: "handoff-disclaimer"' -Because 'Handoff artifact logging must remain separate from startup display'
        }
    }
}
