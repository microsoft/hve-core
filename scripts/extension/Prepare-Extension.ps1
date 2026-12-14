#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4

<#
.SYNOPSIS
    Prepares the HVE Core VS Code extension from the plugin manifest.
.DESCRIPTION
    Reads root plugin.json as the sole component authority and writes the
    single hve-core extension manifest and README. Component membership is
    identical on every release channel.
.PARAMETER DryRun
    Reports the resolved contributions without writing extension output.
.EXAMPLE
    ./Prepare-Extension.ps1
.NOTES
    Runs through extension preparation package scripts.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot '../lib/Modules/CIHelpers.psm1') -Force
Import-Module (Join-Path $PSScriptRoot '../lib/Modules/ArtifactHelpers.psm1') -Force

#region Manifest generation

function Get-PluginManifest {
    <#
    .SYNOPSIS
    Reads the plugin manifest that declares extension membership.
    .PARAMETER Path
    Plugin manifest path.
    .OUTPUTS
    [pscustomobject] Parsed plugin manifest.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Plugin manifest not found: $Path" }
    return (Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json)
}

function Test-PluginComponentPath {
    <#
    .SYNOPSIS
    Tests whether a plugin component path is contained and well shaped.
    .PARAMETER Path
    Manifest-declared path relative to the repository root.
    .PARAMETER Shape
    Anchored expression describing the expected artifact shape.
    .OUTPUTS
    [bool] True when the path is contained and matches the expected shape.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string]$Path,
        [Parameter(Mandatory = $true)] [string]$Shape
    )

    if ($Path -match '[\\:]' -or $Path -match '[\x00-\x1f]' -or $Path.IndexOfAny([char[]]'*?[]') -ge 0) { return $false }
    foreach ($segment in ($Path -split '/')) {
        if ([string]::IsNullOrEmpty($segment) -or $segment -eq '.' -or $segment -eq '..') { return $false }
    }
    return [bool]($Path -match $Shape)
}

function Get-PluginComponent {
    <#
    .SYNOPSIS
    Projects plugin manifest membership into repository-relative components.
    .DESCRIPTION
    Manifest field names and their declared path roots differ, so the artifact
    kind comes from the field and the path is carried through unchanged. Hooks
    are omitted because VS Code has no hook contribution point.
    .PARAMETER Manifest
    Parsed plugin manifest.
    .OUTPUTS
    [hashtable[]] Component descriptors with Kind and SourcePath.
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Manifest
    )

    $fieldKinds = [ordered]@{
        agents   = @{ Kind = 'agent'; Shape = '^\.github/(?:plugins/[^/]+/)?agents/[^/]+/.+\.agent\.md$' }
        commands = @{ Kind = 'prompt'; Shape = '^\.github/(?:plugins/[^/]+/)?prompts/[^/]+/.+\.prompt\.md$' }
        rules    = @{ Kind = 'instruction'; Shape = '^\.github/(?:plugins/[^/]+/)?instructions/[^/]+/.+\.instructions\.md$' }
        skills   = @{ Kind = 'skill'; Shape = '^\.github/(?:plugins/[^/]+/)?skills/[^/]+/[^/]+$' }
    }
    $items = @()
    foreach ($field in $fieldKinds.Keys) {
        foreach ($path in @($Manifest.$field)) {
            $declared = [string]$path
            if ([string]::IsNullOrWhiteSpace($declared)) { continue }
            if (-not (Test-PluginComponentPath -Path $declared -Shape $fieldKinds[$field].Shape)) {
                throw "Plugin manifest $field entry '$declared' is not a contained artifact path."
            }
            $items += @{ Kind = $fieldKinds[$field].Kind; SourcePath = $declared }
        }
    }
    return [hashtable[]]$items
}

function Set-JsonFile {
    <#
    .SYNOPSIS
    Writes an object as UTF-8 JSON.
    .PARAMETER Path
    Destination path.
    .PARAMETER Content
    Object to serialize.
    .OUTPUTS
    [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [object]$Content
    )

    $parent = Split-Path -Path $Path -Parent
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -Path $parent -ItemType Directory -Force | Out-Null
    }
    $Content | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $Path -Encoding utf8NoBOM
}

function Get-PluginDocumentBody {
    <#
    .SYNOPSIS
    Reads the hand-authored introduction from a durable package document.
    .PARAMETER Path
    Package document path.
    .OUTPUTS
    [string] Hand-authored introduction.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $content = Get-Content -LiteralPath $Path -Raw -Encoding utf8
    $content = $content -replace '(?s)^---\s*\r?\n.*?\r?\n---\s*\r?\n', ''
    $headingMatch = [regex]::Match($content, '(?m)^##\s+')
    if ($headingMatch.Success) {
        $content = $content.Substring(0, $headingMatch.Index)
    }
    $content = $content -replace '\]\(([a-z0-9-]+)\)', '](https://github.com/microsoft/hve-core/blob/main/docs/plugins/$1.md)'
    return $content.Trim()
}

function Test-AgentUserInvocable {
    <#
    .SYNOPSIS
    Tests whether an agent may be selected by a user.
    .DESCRIPTION
    Reads the leading YAML frontmatter in an agent file and treats an explicit
    false declaration as non-user-invocable.
    .PARAMETER FilePath
    Agent Markdown file to inspect.
    .OUTPUTS
    [bool] False for an explicit user-invocable false declaration, otherwise true.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path -LiteralPath $FilePath -PathType Leaf)) {
        return $true
    }

    $content = Get-Content -LiteralPath $FilePath -Raw -Encoding utf8
    if ($content -notmatch '(?s)^---\s*\r?\n(.*?)\r?\n---(?:\s*\r?\n|$)') {
        return $true
    }

    return -not [bool]($Matches[1] -match '(?im)^user-invocable:\s*false\s*$')
}

function Get-ExtensionDescription {
    <#
    .SYNOPSIS
    Builds a VSIX-specific description from shipped component kinds.
    .DESCRIPTION
    Counts the resolved component inventory without using plugin-only metadata.
    .PARAMETER Items
    Resolved plugin components.
    .PARAMETER RepoRoot
    Repository root used to resolve agent files.
    .OUTPUTS
    [string] Description of the extension payload.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Items,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot
    )

    $labels = @()
    if (@($Items | Where-Object { $_.Kind -eq 'skill' }).Count -gt 0) {
        $labels += 'skills'
    }

    $agents = @($Items | Where-Object { $_.Kind -eq 'agent' })
    $userInvocableAgents = @($agents | Where-Object {
            Test-AgentUserInvocable -FilePath (Join-Path $RepoRoot $_.SourcePath)
        })
    if ($userInvocableAgents.Count -gt 0) {
        $labels += 'chat agents'
    }
    if (($agents.Count - $userInvocableAgents.Count) -gt 0) {
        $labels += 'non-user-invocable subagents'
    }
    if (@($Items | Where-Object { $_.Kind -eq 'prompt' }).Count -gt 0) {
        $labels += 'prompts'
    }
    if (@($Items | Where-Object { $_.Kind -eq 'instruction' }).Count -gt 0) {
        $labels += 'instructions'
    }

    $componentText = if ($labels.Count -eq 1) {
        $labels[0]
    }
    elseif ($labels.Count -eq 2) {
        "$($labels[0]) and $($labels[1])"
    }
    else {
        "$($labels[0..($labels.Count - 2)] -join ', '), and $($labels[-1])"
    }
    return "HVE Core $componentText for GitHub Copilot in VS Code."
}

function New-ExtensionArtifactSection {
    <#
    .SYNOPSIS
    Renders artifact tables from resolved plugin components.
    .PARAMETER Items
    Resolved plugin components.
    .PARAMETER RepoRoot
    Repository root.
    .OUTPUTS
    [string] Markdown artifact tables.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Items,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot
    )

    $groups = [ordered]@{
        skill        = @{ Title = 'Skills'; Items = @(); Explanation = '' }
        subagent     = @{
            Title       = 'Subagents (Non-User-Invocable)'
            Items       = @()
            Explanation = 'These subagents declare user-invocable: false and are dispatched automatically by skills rather than selected in the Copilot Chat agent picker.'
        }
        chatAgent    = @{ Title = 'Chat Agents'; Items = @(); Explanation = '' }
        prompt       = @{ Title = 'Prompts'; Items = @(); Explanation = '' }
        instruction  = @{ Title = 'Instructions'; Items = @(); Explanation = '' }
    }
    foreach ($item in $Items) {
        $source = Join-Path -Path $RepoRoot -ChildPath $item.SourcePath
        $descriptionPath = if ($item.Kind -eq 'skill') { Join-Path $source 'SKILL.md' } else { $source }
        $groupName = switch ($item.Kind) {
            'agent' {
                if (Test-AgentUserInvocable -FilePath $source) { 'chatAgent' } else { 'subagent' }
            }
            default { $item.Kind }
        }
        if (-not $groups.Contains($groupName)) { continue }
        $groups[$groupName].Items += @{
            Name        = Get-ArtifactKey -Kind $item.Kind -Path $item.SourcePath
            Description = Get-ArtifactDescription -FilePath $descriptionPath
        }
    }

    $output = [System.Text.StringBuilder]::new()
    foreach ($group in $groups.Values) {
        if ($group.Items.Count -eq 0) { continue }
        [void]$output.AppendLine("### $($group.Title)")
        [void]$output.AppendLine()
        if ($group.Explanation) {
            [void]$output.AppendLine($group.Explanation)
            [void]$output.AppendLine()
        }
        [void]$output.AppendLine('| Name | Description |')
        [void]$output.AppendLine('|------|-------------|')
        foreach ($item in $group.Items | Sort-Object Name) {
            [void]$output.AppendLine("| **$($item.Name)** | $($item.Description) |")
        }
        [void]$output.AppendLine()
    }
    return $output.ToString().TrimEnd()
}

function New-ExtensionReadme {
    <#
    .SYNOPSIS
    Generates the extension README from the plugin manifest and durable docs.
    .PARAMETER DisplayName
    Extension display name.
    .PARAMETER Description
    Extension-specific description.
    .PARAMETER Items
    Resolved plugin components.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER TemplatePath
    README template path.
    .PARAMETER OutputPath
    README output path.
    .OUTPUTS
    [void]
    #>
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$DisplayName,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Description,

        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Items,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [string]$TemplatePath,

        [Parameter(Mandatory = $true)]
        [string]$OutputPath
    )

    $body = Get-PluginDocumentBody -Path (Join-Path $RepoRoot 'docs/plugins/hve-core.md')
    $content = (Get-Content -LiteralPath $TemplatePath -Raw -Encoding utf8) `
        -replace '\{\{DISPLAY_NAME\}\}', $DisplayName `
        -replace '\{\{DESCRIPTION\}\}', $Description `
        -replace '\{\{BODY\}\}', $body `
        -replace '\{\{ARTIFACTS\}\}', (New-ExtensionArtifactSection -Items $Items -RepoRoot $RepoRoot)
    $content = ($content -replace '(\r?\n){3,}', "`n`n").TrimEnd() + "`n"
    Set-ContentIfChanged -Path $OutputPath -Value $content | Out-Null
}

#endregion Manifest generation

#region Contributions

function Get-ExtensionContributions {
    <#
    .SYNOPSIS
    Maps resolved plugin components to VS Code contribution objects.
    .PARAMETER Items
    Resolved plugin components.
    .OUTPUTS
    [hashtable] Contribution arrays by kind.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [hashtable[]]$Items
    )

    $result = @{ Agents = @(); Prompts = @(); Instructions = @(); Skills = @() }
    foreach ($item in $Items) {
        $path = "./$($item.SourcePath)"
        switch ($item.Kind) {
            'agent' {
                $result.Agents += [pscustomobject]@{ name = ((Split-Path -Leaf $item.SourcePath) -replace '\.agent\.md$', ''); path = $path }
            }
            'prompt' {
                $result.Prompts += [pscustomobject]@{ name = ((Split-Path -Leaf $item.SourcePath) -replace '\.prompt\.md$', ''); path = $path }
            }
            'instruction' {
                $name = ((Split-Path -Leaf $item.SourcePath) -replace '\.instructions\.md$', '')
                $result.Instructions += [pscustomobject]@{ name = "$name-instructions"; path = $path }
            }
            'skill' {
                $result.Skills += [pscustomobject]@{ name = (Split-Path -Leaf $item.SourcePath); path = "$path/SKILL.md" }
            }
        }
    }
    foreach ($key in @($result.Keys)) { $result[$key] = @($result[$key] | Sort-Object name) }
    return $result
}

function Update-PackageJsonContributes {
    <#
    .SYNOPSIS
    Updates extension contribution properties.
    .PARAMETER PackageJson
    Package object.
    .PARAMETER ChatAgents
    Agent contributions.
    .PARAMETER ChatPromptFiles
    Prompt contributions.
    .PARAMETER ChatInstructions
    Instruction contributions.
    .PARAMETER ChatSkills
    Skill contributions.
    .OUTPUTS
    [pscustomobject] Updated package object.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [pscustomobject]$PackageJson,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [array]$ChatAgents,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [array]$ChatPromptFiles,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [array]$ChatInstructions,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [array]$ChatSkills
    )

    $updated = $PackageJson | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    if (-not $updated.contributes) { $updated | Add-Member -NotePropertyName contributes -NotePropertyValue ([pscustomobject]@{}) }
    # Ordered so regenerating a manifest is byte-stable across runs and hosts.
    $properties = [ordered]@{
        chatAgents       = $ChatAgents
        chatPromptFiles  = $ChatPromptFiles
        chatInstructions = $ChatInstructions
        chatSkills       = $ChatSkills
    }
    foreach ($property in $properties.GetEnumerator()) {
        $updated.contributes | Add-Member -NotePropertyName $property.Key -NotePropertyValue $property.Value -Force
    }
    return $updated
}

function New-PrepareResult {
    <#
    .SYNOPSIS
    Creates a preparation result.
    .PARAMETER Success
    Success state.
    .PARAMETER Version
    Package version.
    .PARAMETER AgentCount
    Agent count.
    .PARAMETER UserInvocableAgentCount
    User-invocable agent count.
    .PARAMETER SubagentCount
    Non-user-invocable subagent count.
    .PARAMETER PromptCount
    Prompt count.
    .PARAMETER InstructionCount
    Instruction count.
    .PARAMETER SkillCount
    Skill count.
    .PARAMETER ErrorMessage
    Error message.
    .OUTPUTS
    [hashtable] Preparation result.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)] [bool]$Success,
        [Parameter(Mandatory = $false)] [string]$Version = '',
        [Parameter(Mandatory = $false)] [int]$AgentCount = 0,
        [Parameter(Mandatory = $false)] [int]$UserInvocableAgentCount = 0,
        [Parameter(Mandatory = $false)] [int]$SubagentCount = 0,
        [Parameter(Mandatory = $false)] [int]$PromptCount = 0,
        [Parameter(Mandatory = $false)] [int]$InstructionCount = 0,
        [Parameter(Mandatory = $false)] [int]$SkillCount = 0,
        [Parameter(Mandatory = $false)] [string]$ErrorMessage = ''
    )

    return @{
        Success          = $Success
        Version          = $Version
        AgentCount       = $AgentCount
        UserInvocableAgentCount = $UserInvocableAgentCount
        SubagentCount    = $SubagentCount
        PromptCount      = $PromptCount
        InstructionCount = $InstructionCount
        SkillCount       = $SkillCount
        ErrorMessage     = $ErrorMessage
    }
}

function Invoke-PrepareExtension {
    <#
    .SYNOPSIS
    Prepares the hve-core extension from the plugin manifest.
    .PARAMETER ExtensionDirectory
    Extension directory.
    .PARAMETER RepoRoot
    Repository root.
    .PARAMETER DryRun
    Prevents extension output writes.
    .OUTPUTS
    [hashtable] Preparation result.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)] [ValidateNotNullOrEmpty()] [string]$ExtensionDirectory,
        [Parameter(Mandatory = $true)] [ValidateNotNullOrEmpty()] [string]$RepoRoot,
        [Parameter(Mandatory = $false)] [switch]$DryRun
    )

    try {
        $manifest = Get-PluginManifest -Path (Join-Path $RepoRoot 'plugin.json')
        $items = @(Get-PluginComponent -Manifest $manifest)
        if ($items.Count -eq 0) {
            return New-PrepareResult -Success $false -ErrorMessage 'Plugin manifest declares no extension components.'
        }

        $templatePath = Join-Path $RepoRoot 'extension/templates/package.template.json'
        $readmeTemplatePath = Join-Path $RepoRoot 'extension/templates/README.template.md'
        if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
            return New-PrepareResult -Success $false -ErrorMessage "Package template not found: $templatePath"
        }
        if (-not (Test-Path -LiteralPath $readmeTemplatePath -PathType Leaf)) {
            return New-PrepareResult -Success $false -ErrorMessage "README template not found: $readmeTemplatePath"
        }

        $packageJson = Get-Content -LiteralPath $templatePath -Raw -Encoding utf8 | ConvertFrom-Json
        if ([string]$packageJson.version -notmatch '^\d+\.\d+\.\d+$') {
            return New-PrepareResult -Success $false -ErrorMessage "Invalid version format in package template: $($packageJson.version)"
        }
        $description = Get-ExtensionDescription -Items $items -RepoRoot $RepoRoot
        $packageJson.description = $description

        $contributions = Get-ExtensionContributions -Items $items
        $packageJson = Update-PackageJsonContributes -PackageJson $packageJson `
            -ChatAgents $contributions.Agents -ChatPromptFiles $contributions.Prompts `
            -ChatInstructions $contributions.Instructions -ChatSkills $contributions.Skills

        if (-not $DryRun) {
            Set-JsonFile -Path (Join-Path $ExtensionDirectory 'package.json') -Content $packageJson
            New-ExtensionReadme -DisplayName ([string]$packageJson.displayName) -Description $description `
                -Items $items -RepoRoot $RepoRoot -TemplatePath $readmeTemplatePath `
                -OutputPath (Join-Path $ExtensionDirectory 'README.md')
        }

        $agentItems = @($items | Where-Object { $_.Kind -eq 'agent' })
        $userInvocableAgentCount = @($agentItems | Where-Object {
                Test-AgentUserInvocable -FilePath (Join-Path $RepoRoot $_.SourcePath)
            }).Count
        return New-PrepareResult -Success $true -Version ([string]$packageJson.version) `
            -AgentCount $contributions.Agents.Count -UserInvocableAgentCount $userInvocableAgentCount `
            -SubagentCount ($agentItems.Count - $userInvocableAgentCount) `
            -PromptCount $contributions.Prompts.Count `
            -InstructionCount $contributions.Instructions.Count -SkillCount $contributions.Skills.Count
    }
    catch {
        return New-PrepareResult -Success $false -ErrorMessage $_.Exception.Message
    }
}

#endregion Contributions

#region Main execution

if ($MyInvocation.InvocationName -ne '.') {
    try {
        $repoRoot = (Get-Item (Join-Path $PSScriptRoot '../..')).FullName
        $extensionDirectory = Join-Path $repoRoot 'extension'

        $result = Invoke-PrepareExtension -ExtensionDirectory $extensionDirectory -RepoRoot $repoRoot -DryRun:$DryRun
        if (-not $result.Success) { throw $result.ErrorMessage }

        Write-Host 'HVE Core extension prepared' -ForegroundColor Green
        Write-Host "  User-invocable agents: $($result.UserInvocableAgentCount)"
        Write-Host "  Subagents (non-user-invocable): $($result.SubagentCount)"
        Write-Host "  Prompts: $($result.PromptCount)"
        Write-Host "  Instructions: $($result.InstructionCount)"
        Write-Host "  Skills: $($result.SkillCount)"
        exit 0
    }
    catch {
        Write-CIAnnotation -Message $_.Exception.Message -Level Error
        Write-Error -ErrorAction Continue "Prepare-Extension failed: $($_.Exception.Message)"
        exit 1
    }
}

#endregion Main execution
