# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# ArtifactHelpers.psm1
# Purpose: Shared artifact, maturity, frontmatter, marker, path, and content utilities.

#Requires -Version 7.4
#Requires -Modules @{ ModuleName='PowerShell-Yaml'; RequiredVersion='0.4.7' }

Import-Module (Join-Path $PSScriptRoot 'CIHelpers.psm1') -Force

$script:PackageDocBeginMarker = '<!-- BEGIN AUTO-GENERATED ARTIFACTS -->'
$script:PackageDocEndMarker = '<!-- END AUTO-GENERATED ARTIFACTS -->'

# Anchored so only a real heading line matches, and case-insensitive through an
# inline flag rather than a caller-supplied option. The PowerShell match operator
# ignores case by default while [regex]::Match does not, so a pattern without the
# flag would mean different things to different consumers.
$script:PackageDocArtifactHeadingPattern = '(?im)^##\s+Included Artifacts\s*$'

function Set-ContentIfChanged {
    <#
    .SYNOPSIS
    Writes content only when its value changed.

    .PARAMETER Path
    File path to write.

    .PARAMETER Value
    Content to write.

    .OUTPUTS
    [bool] True when content was written.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value
    )

    if (Test-Path -LiteralPath $Path) {
        $existing = Get-Content -LiteralPath $Path -Raw -Encoding utf8
        if ([string]::Equals($existing, $Value, [System.StringComparison]::Ordinal)) {
            return $false
        }
    }

    $parentDir = Split-Path -Path $Path -Parent
    if ($parentDir -and -not (Test-Path -LiteralPath $parentDir)) {
        New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
    }

    Set-Content -LiteralPath $Path -Value $Value -Encoding utf8NoBOM -NoNewline
    return $true
}

function Test-DeprecatedPath {
    <#
    .SYNOPSIS
    Checks whether a path contains a deprecated directory segment.

    .PARAMETER Path
    File path to check.

    .OUTPUTS
    [bool] True when the path contains a deprecated segment.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    return ($Path -match '[/\\]deprecated[/\\]')
}

function Test-BuildArtifactPath {
    <#
    .SYNOPSIS
    Checks whether a file path sits inside a dependency or build artifact directory.

    .DESCRIPTION
    Returns true when the path contains a node_modules or .venv segment. A skill
    may vendor its own runtime dependencies, and those packages can ship their
    own agent, prompt, and skill files. Those belong to the dependency, not to
    this repository, so they must never be treated as distributable artifacts.

    .PARAMETER Path
    File path to check (absolute or relative, any slash style).

    .OUTPUTS
    [bool] True when the path is inside a dependency or build artifact directory.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    return ($Path -match '[/\\](node_modules|\.venv)[/\\]')
}

function Test-HveCoreRepoSpecificPath {
    <#
    .SYNOPSIS
    Checks whether a type-relative path is a root-level repository artifact.

    .PARAMETER RelativePath
    Path relative to an artifact type directory.

    .OUTPUTS
    [bool] True when the path is repository-specific.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RelativePath
    )

    return ($RelativePath -notlike '*/*')
}

function Test-HveCoreRepoRelativePath {
    <#
    .SYNOPSIS
    Checks whether a repository-relative path is a root-level artifact.

    .PARAMETER Path
    Repository-relative path.

    .OUTPUTS
    [bool] True when the path is repository-specific.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    return ($Path -match '^\.github/(agents|instructions|prompts|hooks|skills)/[^/]+$')
}

function Get-ArtifactKey {
    <#
    .SYNOPSIS
    Extracts a unique artifact key from a repository-relative path.

    .PARAMETER Kind
    Artifact kind.

    .PARAMETER Path
    Repository-relative artifact path.

    .OUTPUTS
    [string] Artifact key.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Kind,

        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    switch ($Kind) {
        'agent' {
            return ([System.IO.Path]::GetFileName($Path) -replace '\.agent\.md$', '')
        }
        'prompt' {
            return ([System.IO.Path]::GetFileName($Path) -replace '\.prompt\.md$', '')
        }
        'instruction' {
            return ($Path -replace '^(?:plugins/[^/]+|\.github(?:/plugins/[^/]+)?)/instructions/', '' -replace '\.instructions\.md$', '')
        }
        'skill' {
            return [System.IO.Path]::GetFileName($Path.TrimEnd('/'))
        }
        'hook' {
            return [System.IO.Path]::GetFileNameWithoutExtension($Path.TrimEnd('/'))
        }
        default {
            if ($Path -match "\.$([regex]::Escape($Kind))\.md$") {
                return ([System.IO.Path]::GetFileName($Path) -replace "\.$([regex]::Escape($Kind))\.md$", '')
            }

            if ($Path -like '*.md') {
                return [System.IO.Path]::GetFileNameWithoutExtension($Path)
            }

            return [System.IO.Path]::GetFileName($Path)
        }
    }
}

function Get-ArtifactFrontmatter {
    <#
    .SYNOPSIS
    Extracts YAML frontmatter from a Markdown file.

    .PARAMETER FilePath
    Markdown file to parse.

    .PARAMETER FallbackDescription
    Default description when none is present.

    .OUTPUTS
    [hashtable] Parsed description metadata.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $false)]
        [string]$FallbackDescription = ''
    )

    $content = Get-Content -Path $FilePath -Raw
    $description = ''

    if ($content -match '(?s)^---\s*\r?\n(.*?)\r?\n---') {
        $yamlContent = $Matches[1] -replace '\r\n', "`n" -replace '\r', "`n"
        try {
            $data = ConvertFrom-Yaml -Yaml $yamlContent
            if ($data.ContainsKey('description')) {
                $description = $data.description
            }
        }
        catch {
            Write-Warning "Failed to parse YAML frontmatter in $(Split-Path -Leaf $FilePath): $_"
        }
    }

    return @{
        description = if ($description) { $description } else { $FallbackDescription }
    }
}

function Get-YamlFrontmatterList {
    <#
    .SYNOPSIS
    Reads a top-level list field from YAML frontmatter text.

    .DESCRIPTION
    Parses the frontmatter with ConvertFrom-Yaml, so flow lists, block lists,
    quoted items, blank lines, and comments all yield the same items. A scalar
    value counts as a one-item list, and a missing or empty field yields an
    empty array. Throws when the YAML is malformed or the field holds a
    mapping, so callers can report the file.

    .PARAMETER Yaml
    Frontmatter text between the opening and closing `---` fences.

    .PARAMETER Field
    Top-level key to read, such as `skills`.

    .OUTPUTS
    [string[]] Trimmed, non-empty items in declaration order.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Yaml,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Field
    )

    if ([string]::IsNullOrWhiteSpace($Yaml)) { return @() }

    $data = ConvertFrom-Yaml -Yaml ($Yaml -replace '\r\n?', "`n")
    if ($data -isnot [System.Collections.IDictionary] -or -not $data.Contains($Field)) { return @() }

    $value = $data[$Field]
    if ($null -eq $value) { return @() }
    if ($value -is [System.Collections.IDictionary]) {
        throw "Frontmatter field '$Field' must be a list, not a mapping."
    }

    return @(@($value) | Where-Object { $null -ne $_ } | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
}

function Get-ArtifactFiles {
    <#
    .SYNOPSIS
    Discovers distributable artifacts from plugins and package-scoped .github directories.

    .PARAMETER RepoRoot
    Absolute repository root.

    .OUTPUTS
    [hashtable[]] Repository-relative artifact descriptors.
    #>
    [CmdletBinding()]
    [OutputType([hashtable[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $items = @()
    $gitHubDir = Join-Path -Path $RepoRoot -ChildPath '.github'
    if (Test-Path -Path $gitHubDir) {
        $suffixToKind = @{ instructions = 'instruction' }
        $artifactFiles = Get-ChildItem -Path $gitHubDir -Filter '*.*.md' -File -Recurse
        foreach ($file in $artifactFiles) {
            if ($file.Name -notmatch '\.(?<suffix>[^.]+)\.md$') {
                continue
            }

            $suffix = $Matches['suffix'].ToLowerInvariant()
            $kind = if ($suffixToKind.ContainsKey($suffix)) { $suffixToKind[$suffix] } else { $suffix }
            $relativePath = [System.IO.Path]::GetRelativePath($RepoRoot, $file.FullName) -replace '\\', '/'
            if (Test-BuildArtifactPath -Path $relativePath) {
                continue
            }
            if (Test-HveCoreRepoRelativePath -Path $relativePath) {
                continue
            }
            if (Test-DeprecatedPath -Path $relativePath) {
                continue
            }
            $items += @{ path = $relativePath; kind = $kind }
        }
    }

    $pluginsDir = Join-Path -Path $RepoRoot -ChildPath 'plugins'
    if (Test-Path -LiteralPath $pluginsDir -PathType Container) {
        foreach ($packageDir in Get-ChildItem -LiteralPath $pluginsDir -Directory) {
            foreach ($kindDir in @('agents', 'instructions', 'prompts')) {
                $artifactDir = Join-Path $packageDir.FullName $kindDir
                foreach ($file in Get-ChildItem -LiteralPath $artifactDir -Filter '*.*.md' -File -ErrorAction SilentlyContinue) {
                    if ($file.Name -notmatch '\.(?<suffix>[^.]+)\.md$') {
                        continue
                    }

                    $suffix = $Matches['suffix'].ToLowerInvariant()
                    $kind = if ($suffix -eq 'instructions') { 'instruction' } else { $suffix }
                    $relativePath = [System.IO.Path]::GetRelativePath($RepoRoot, $file.FullName) -replace '\\', '/'
                    if ((Test-BuildArtifactPath -Path $relativePath) -or
                        (Test-DeprecatedPath -Path $relativePath)) {
                        continue
                    }
                    $items += @{ path = $relativePath; kind = $kind }
                }
            }
        }
    }

    $skillDirectories = @(Get-Item -Path @(
        (Join-Path $gitHubDir 'skills'),
        (Join-Path $gitHubDir 'plugins/*/skills'),
        (Join-Path $pluginsDir '*/skills')
    ) -ErrorAction SilentlyContinue)
    foreach ($skillsDir in $skillDirectories) {
        foreach ($skillFile in Get-ChildItem -Path $skillsDir -Filter 'SKILL.md' -File -Recurse) {
            $relativePath = [System.IO.Path]::GetRelativePath($RepoRoot, $skillFile.Directory.FullName) -replace '\\', '/'
            if ($relativePath -match '^plugins/[^/]+/skills/' -and
                $relativePath -notmatch '^plugins/[^/]+/skills/[^/]+$') {
                continue
            }
            if (Test-BuildArtifactPath -Path $relativePath) {
                continue
            }
            if (Test-DeprecatedPath -Path $relativePath) {
                continue
            }
            if (Test-HveCoreRepoRelativePath -Path $relativePath) {
                continue
            }
            $items += @{ path = $relativePath; kind = 'skill' }
        }
    }

    $hooksDir = Join-Path -Path $RepoRoot -ChildPath '.github/hooks'
    if (Test-Path -Path $hooksDir) {
        foreach ($packageDir in Get-ChildItem -Path $hooksDir -Directory) {
            foreach ($hookFile in Get-ChildItem -Path $packageDir.FullName -Filter '*.json' -File) {
                $relativePath = [System.IO.Path]::GetRelativePath($RepoRoot, $hookFile.FullName) -replace '\\', '/'
                if (Test-HveCoreRepoRelativePath -Path $relativePath) {
                    continue
                }
                if (Test-DeprecatedPath -Path $relativePath) {
                    continue
                }
                $items += @{ path = $relativePath; kind = 'hook' }
            }
        }
    }

    return $items
}

function Split-PackageDocByMarkers {
    <#
    .SYNOPSIS
    Splits Markdown content at the artifact-generation markers.

    .PARAMETER Content
    Markdown content to split.

    .OUTPUTS
    [hashtable] Marker status, intro, and footer content.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Content
    )

    $beginIdx = $Content.IndexOf($script:PackageDocBeginMarker)
    $endIdx = $Content.IndexOf($script:PackageDocEndMarker)
    if ($beginIdx -lt 0 -or $endIdx -lt 0 -or $endIdx -le $beginIdx) {
        return @{ HasMarkers = $false; Intro = $Content; Footer = '' }
    }

    $intro = $Content.Substring(0, $beginIdx).TrimEnd()
    $endMarkerEnd = $endIdx + $script:PackageDocEndMarker.Length
    $footer = if ($endMarkerEnd -lt $Content.Length) {
        $Content.Substring($endMarkerEnd).TrimStart("`r", "`n")
    }
    else {
        ''
    }

    return @{ HasMarkers = $true; Intro = $intro; Footer = $footer }
}

function Get-ArtifactDescription {
    <#
    .SYNOPSIS
    Reads an artifact description from YAML frontmatter or JSON.

    .PARAMETER FilePath
    Artifact file to inspect.

    .OUTPUTS
    [string] Description text or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path $FilePath)) {
        return ''
    }

    if ([System.IO.Path]::GetExtension($FilePath) -eq '.json') {
        try {
            $json = Get-Content -Path $FilePath -Raw | ConvertFrom-Json
            $desc = $json.description
            if ($desc) {
                return ([string]$desc).Trim()
            }
        }
        catch {
            Write-Verbose "Failed to parse JSON description from $FilePath`: $_"
        }
        return ''
    }

    $content = Get-Content -Path $FilePath -Raw
    if ($content -match '(?s)^---\s*\r?\n(.*?)\r?\n---') {
        try {
            $frontmatter = ConvertFrom-Yaml -Yaml $Matches[1]
            if ($frontmatter -is [hashtable] -and $frontmatter.ContainsKey('description')) {
                return ([string]$frontmatter.description).Trim()
            }
        }
        catch {
            Write-Verbose "Failed to parse frontmatter from $FilePath`: $_"
        }
    }

    return ''
}

function Get-MaturityVocabulary {
    <#
    .SYNOPSIS
    Returns the ordered artifact maturity vocabulary.

    .OUTPUTS
    [string[]] Ordered maturity values, least to most restrictive.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    return , @('stable', 'preview', 'experimental', 'deprecated', 'removed')
}

function Get-PackageDocArtifactHeadingPattern {
    <#
    .SYNOPSIS
    Returns the canonical package-document artifact heading pattern.

    .DESCRIPTION
    Every consumer that locates the artifact heading in a package document uses
    this pattern, so the rule cannot drift between them. The pattern carries an
    inline case-insensitivity flag and is therefore safe under both the
    PowerShell match operator and [regex]::Match.

    .OUTPUTS
    [string] Regular expression matching the artifact heading line.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return $script:PackageDocArtifactHeadingPattern
}

function Get-MaturityRank {
    <#
    .SYNOPSIS
    Returns the maturity precedence map used for artifact aggregation.

    .OUTPUTS
    [hashtable] Maturity value to integer rank.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $rank = @{}
    $vocabulary = Get-MaturityVocabulary
    for ($i = 0; $i -lt $vocabulary.Count; $i++) {
        $rank[$vocabulary[$i]] = $i
    }

    return $rank
}

function Resolve-ArtifactMaturity {
    <#
    .SYNOPSIS
    Resolves effective artifact maturity from optional metadata.

    .PARAMETER Maturity
    Optional artifact maturity value.

    .OUTPUTS
    [string] Effective maturity value.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Maturity
    )

    if ([string]::IsNullOrWhiteSpace($Maturity)) {
        return 'stable'
    }

    return $Maturity
}

function Resolve-StrictSafeMaturity {
    <#
    .SYNOPSIS
    Resolves a maturity to a rankable value, erring toward experimental.

    .PARAMETER Maturity
    Candidate maturity value.

    .PARAMETER Source
    Origin descriptor included in the warning.

    .OUTPUTS
    [string] A rankable maturity value.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Maturity,

        [Parameter(Mandatory = $false)]
        [string]$Source = 'an unspecified source'
    )

    $rank = Get-MaturityRank
    if ($rank.ContainsKey($Maturity)) {
        return $Maturity
    }

    $vocabulary = Get-MaturityVocabulary
    $fallback = 'experimental'
    $warning = @(
        "Unrankable maturity '$Maturity' from $Source.",
        "Strict-safe resolution defaults it to '$fallback' so the item surfaces as not-yet-stable instead of being silently treated as 'stable' (the `$null -gt rank comparison pitfall).",
        "Remediation: set maturity to one of [$($vocabulary -join ', ')] in the source metadata, then re-run artifact aggregation."
    ) -join ' '
    Write-CIAnnotation -Message $warning -Level Warning

    return $fallback
}

function Get-LegacyArtifactSubpaths {
    param([Parameter(Mandatory)][string]$Subpath)

    $candidates = [System.Collections.Generic.List[string]]::new()
    $candidates.Add($Subpath)
    $parts = @($Subpath -split '/')
    $flattened = $null
    if ($parts[0] -eq 'skills' -and
        ($parts.Count -ge 4 -or ($parts.Count -eq 3 -and $parts[2] -notmatch '\.[^/]+$'))) {
        $flattened = (@($parts[0]) + @($parts[2..($parts.Count - 1)])) -join '/'
    }
    elseif ($parts[0] -eq 'agents' -and $parts.Count -ge 4 -and $parts[2] -eq 'subagents') {
        $flattened = (@($parts[0]) + @($parts[3..($parts.Count - 1)])) -join '/'
    }
    elseif ($parts[0] -in @('agents', 'prompts', 'instructions') -and $parts.Count -ge 3) {
        $flattened = (@($parts[0]) + @($parts[2..($parts.Count - 1)])) -join '/'
    }
    if ($flattened -and -not $candidates.Contains($flattened)) {
        $candidates.Add($flattened)
    }
    return $candidates
}

function Resolve-CanonicalArtifactPath {
    <#
    .SYNOPSIS
    Resolves an artifact path across direct, plugins/, and legacy .github locations.

    .DESCRIPTION
    Accepts a repository-relative artifact path and returns an existing absolute
    path. Legacy .github/plugins/<pkg>/ paths resolve to plugins/<pkg>/, while
    .github/<subpath> paths can resolve through focused plugin packages. Falls
    back to the direct Join-Path when no candidate exists.

    .PARAMETER RepoRoot
    Absolute repository root.

    .PARAMETER Path
    Repository-relative artifact path.

    .OUTPUTS
    [string] Resolved absolute path.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $normalized = ($Path -replace '\\', '/') -replace '^\./', ''
    $direct = Join-Path $RepoRoot $normalized
    if (Test-Path -LiteralPath $direct) {
        return $direct
    }

    if ($normalized -match '^\.github/plugins/([^/]+)/(.+)$') {
        $pluginName = $Matches[1]
        $subpath = $Matches[2]
        foreach ($candidateSubpath in (Get-LegacyArtifactSubpaths -Subpath $subpath)) {
            $candidate = Join-Path $RepoRoot "plugins/$pluginName/$candidateSubpath"
            if (Test-Path -LiteralPath $candidate) {
                return $candidate
            }
            $legacyCandidate = Join-Path $RepoRoot ".github/$candidateSubpath"
            if (Test-Path -LiteralPath $legacyCandidate) {
                return $legacyCandidate
            }
        }
    }

    if ($normalized -match '^\.github/(.+)$') {
        $subpath = $Matches[1]
        $candidateSubpaths = @(Get-LegacyArtifactSubpaths -Subpath $subpath)
        foreach ($pluginsDir in @(
                (Join-Path $RepoRoot 'plugins'),
                (Join-Path $RepoRoot '.github/plugins')
            )) {
            if (Test-Path -LiteralPath $pluginsDir -PathType Container) {
                foreach ($pluginDir in (Get-ChildItem -LiteralPath $pluginsDir -Directory | Sort-Object Name)) {
                    foreach ($candidateSubpath in $candidateSubpaths) {
                        $candidate = Join-Path $pluginDir.FullName $candidateSubpath
                        if (Test-Path -LiteralPath $candidate) {
                            return $candidate
                        }
                    }
                }
            }
        }
    }

    return $direct
}

Export-ModuleMember -Function @(
    'Get-ArtifactDescription',
    'Get-ArtifactFiles',
    'Get-ArtifactFrontmatter',
    'Get-ArtifactKey',
    'Get-MaturityRank',
    'Get-MaturityVocabulary',
    'Get-PackageDocArtifactHeadingPattern',
    'Get-YamlFrontmatterList',
    'Resolve-ArtifactMaturity',
    'Resolve-CanonicalArtifactPath',
    'Resolve-StrictSafeMaturity',
    'Set-ContentIfChanged',
    'Split-PackageDocByMarkers',
    'Test-DeprecatedPath',
    'Test-HveCoreRepoRelativePath',
    'Test-HveCoreRepoSpecificPath'
)

Export-ModuleMember -Variable @(
    'PackageDocBeginMarker',
    'PackageDocEndMarker'
)
