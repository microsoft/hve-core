# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

# EvalSpecSchema.psm1
#
# Purpose: Schema validation helpers for vally eval spec files under evals/.
# Author: HVE Core Team

#Requires -Version 7.4

Set-StrictMode -Version Latest

$script:AllowedExecutors = @('copilot-sdk')
$script:BacklinkTagKinds = @{
    skill       = @{ Glob = '.github/skills/**/{0}/SKILL.md' }
    agent       = @{ Glob = '.github/agents/**/{0}.agent.md' }
    prompt      = @{ Glob = '.github/prompts/**/{0}.prompt.md' }
    instruction = @{ Glob = '.github/instructions/**/{0}.instructions.md' }
}

function Resolve-EvalArtifactPath {
    <#
    .SYNOPSIS
    Resolves a stimulus backlink tag value to a concrete artifact path under .github/.

    .DESCRIPTION
    Locates the artifact file for a given backlink kind (skill/agent/prompt/instruction)
    and slug by globbing the appropriate directory tree under the repository's .github/.

    .PARAMETER RepoRoot
    Absolute path to the repository root.

    .PARAMETER Kind
    Backlink kind. One of: skill, agent, prompt, instruction.

    .PARAMETER Slug
    Artifact slug as referenced by the stimulus tag value.

    .OUTPUTS
    [string] Workspace-relative artifact path when found, otherwise $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot,

        [Parameter(Mandatory = $true)]
        [ValidateSet('skill', 'agent', 'prompt', 'instruction')]
        [string]$Kind,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Slug
    )

    if (-not $script:BacklinkTagKinds.ContainsKey($Kind)) {
        return $null
    }

    # Glob via Get-ChildItem since Join-Path does not expand wildcard segments.
    $githubRoot = Join-Path -Path $RepoRoot -ChildPath '.github'
    if (-not (Test-Path -LiteralPath $githubRoot -PathType Container)) {
        return $null
    }

    $leafPattern = switch ($Kind) {
        'skill'       { 'SKILL.md' }
        'agent'       { "$Slug.agent.md" }
        'prompt'      { "$Slug.prompt.md" }
        'instruction' { "$Slug.instructions.md" }
    }

    $candidates = Get-ChildItem -LiteralPath $githubRoot -Recurse -File -Filter $leafPattern -ErrorAction SilentlyContinue
    foreach ($candidate in $candidates) {
        if ($Kind -eq 'skill') {
            $parentName = Split-Path -Path (Split-Path -Path $candidate.FullName -Parent) -Leaf
            if ($parentName -ne $Slug) { continue }
        }
        $relPath = ($candidate.FullName.Substring($RepoRoot.Length)).TrimStart('\', '/').Replace('\', '/')
        return $relPath
    }

    return $null
}

function Get-EvalSourceIssue {
    <#
    .SYNOPSIS
    Checks a source and its ancestors before an evaluation copies them.
    .PARAMETER Path
    Lexically resolved absolute source path.
    .PARAMETER Kind
    Expected source type: directory for skills, or an ordinary file or directory for files.
    .OUTPUTS
    [string] Missing or unsafe source reason, or $null for a regular local source.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [ValidateSet('entry', 'directory')]
        [string]$Kind
    )

    if ($Path -match '^(?:[\\/]{2}|[\\/]\?\?[\\/])') {
        return 'UNC and device paths are not allowed'
    }
    if ($IsWindows -and [System.IO.DriveInfo]::new($Path).DriveType -eq [System.IO.DriveType]::Network) {
        return 'Network drives are not allowed'
    }

    $root = [System.IO.Path]::GetPathRoot($Path)
    if ($Path -eq $root) { return 'filesystem roots are not allowed as sources' }
    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $current = $root
    foreach ($segment in $Path.Substring($root.Length).Split($separators, [System.StringSplitOptions]::RemoveEmptyEntries)) {
        $current = Join-Path $current $segment
        try {
            $component = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        }
        catch [System.Management.Automation.ItemNotFoundException] {
            return 'missing'
        }
        if ($component.LinkType -in @('SymbolicLink', 'Junction') -or ($component.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            return "symbolic links and reparse points are not allowed ('$current')"
        }
        if ($current -ne $Path -and $component -isnot [System.IO.DirectoryInfo]) {
            return "source ancestor is not a directory ('$current')"
        }
    }

    if ($Kind -eq 'directory' -and $component -isnot [System.IO.DirectoryInfo]) {
        return "expected an ordinary $Kind ('$Path')"
    }
    if ($IsLinux -or $IsMacOS) {
        $modeText = if ($IsLinux) { & stat -c '%f' -- $Path } else { & stat -f '%p' $Path }
        if ($LASTEXITCODE -ne 0) { throw "Cannot inspect source type '$Path'." }
        $mode = [Convert]::ToInt64($modeText.Trim(), $(if ($IsLinux) { 16 } else { 8 }))
        $type = $mode -band 0xF000
        if ($type -ne 0x8000 -and $type -ne 0x4000) {
            return "source is not an ordinary file or directory ('$Path')"
        }
    }
    return $null
}

function Test-EvalSpecSources {
    <#
    .SYNOPSIS
    Validates root and stimulus environment sources before staging.
    .PARAMETER Spec
    Parsed evaluation specification.
    .PARAMETER SpecPath
    Spec path relative to the repository, used for diagnostics and source resolution.
    .PARAMETER RepoRoot
    Repository root containing the spec.
    .OUTPUTS
    [System.Collections.Generic.List[hashtable]] Indexed source errors.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.List[hashtable]])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Spec,

        [Parameter(Mandatory = $true)]
        [string]$SpecPath,

        [Parameter(Mandatory = $true)]
        [string]$RepoRoot
    )

    $errors = [System.Collections.Generic.List[hashtable]]::new()
    $specDir = Split-Path -Path (Join-Path -Path $RepoRoot -ChildPath $SpecPath) -Parent
    foreach ($errorRecord in (Test-EvalEnvironment -Owner $Spec -FieldPrefix '' -SpecPath $SpecPath -SpecDirectory $specDir)) {
        $errors.Add($errorRecord)
    }
    if ($Spec.Contains('stimuli') -and $Spec['stimuli'] -is [System.Collections.IEnumerable] -and $Spec['stimuli'] -isnot [string]) {
        $index = -1
        foreach ($stimulus in $Spec['stimuli']) {
            $index++
            if ($stimulus -isnot [System.Collections.IDictionary]) { continue }
            $name = if ($stimulus.Contains('name')) { [string]$stimulus['name'] } else { '' }
            $label = if ([string]::IsNullOrWhiteSpace($name)) { "stimuli[$index]" } else { "stimuli[$index] ($name)" }
            foreach ($errorRecord in (Test-EvalEnvironment -Owner $stimulus -FieldPrefix $label -SpecPath $SpecPath -SpecDirectory $specDir)) {
                $errors.Add($errorRecord)
            }
        }
    }
    return $errors
}

function Test-EvalEnvironment {
    <#
    .SYNOPSIS
    Validates an environment declaration on a spec or stimulus.

    .DESCRIPTION
    Checks alias conflicts and inline source paths relative to the spec directory.
    Named references are left to Vally's configuration resolver.

    .PARAMETER Owner
    Spec or stimulus mapping containing the optional environment declaration.

    .PARAMETER FieldPrefix
    Diagnostic prefix for the owning stimulus, or an empty string for the root.

    .PARAMETER SpecPath
    Workspace-relative spec path used for diagnostics.

    .PARAMETER SpecDirectory
    Absolute directory used to resolve environment sources.

    .OUTPUTS
    [System.Collections.Generic.List[hashtable]] Environment validation errors.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.List[hashtable]])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Owner,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$FieldPrefix,

        [Parameter(Mandatory = $true)]
        [string]$SpecPath,

        [Parameter(Mandatory = $true)]
        [string]$SpecDirectory
    )

    $errors = [System.Collections.Generic.List[hashtable]]::new()
    $hasModern = $Owner.Contains('agent_environment')
    $hasLegacy = $Owner.Contains('environment')
    if (-not $hasModern -and -not $hasLegacy) { return $errors }

    $key = if ($hasModern) { 'agent_environment' } else { 'environment' }
    $field = if ($FieldPrefix) { "$FieldPrefix.$key" } else { $key }
    if ($hasModern -and $hasLegacy) {
        $errors.Add(@{ path = $SpecPath; field = $field; message = "Specify either 'agent_environment' or its deprecated alias 'environment', not both" })
        return $errors
    }

    $environment = $Owner[$key]
    if ($environment -is [string] -and -not [string]::IsNullOrWhiteSpace($environment)) {
        return $errors
    }
    if ($environment -isnot [System.Collections.IDictionary]) {
        $errors.Add(@{ path = $SpecPath; field = $field; message = "$field must be a mapping or a non-empty named reference" })
        return $errors
    }

    foreach ($entryKey in @('skills', 'files')) {
        if (-not $environment.Contains($entryKey)) { continue }
        $entryIndex = -1
        foreach ($rawPath in @($environment[$entryKey])) {
            $entryIndex++
            $entryField = "$field.$entryKey[$entryIndex]"
            # File mappings stage src; dest is a workspace target, not a source.
            $pathString = if ($rawPath -is [System.Collections.IDictionary]) {
                if ($rawPath.Contains('src')) { [string]$rawPath['src'] } else { '' }
            }
            else {
                [string]$rawPath
            }
            if ([string]::IsNullOrWhiteSpace($pathString)) {
                $errors.Add(@{ path = $SpecPath; field = $entryField; message = "Empty $field.$entryKey path" })
                continue
            }
            if ($pathString -match '^(?:[\\/]{2}|[\\/]\?\?[\\/])') {
                $errors.Add(@{ path = $SpecPath; field = $entryField; message = "UNC and device paths are not allowed for $field.$entryKey source '$pathString'" })
                continue
            }
            try {
                $resolved = [System.IO.Path]::GetFullPath($pathString, $SpecDirectory)
                $kind = if ($entryKey -eq 'skills') { 'directory' } else { 'entry' }
                $issue = Get-EvalSourceIssue -Path $resolved -Kind $kind
                if ($issue -eq 'missing') {
                    $errors.Add(@{ path = $SpecPath; field = $entryField; message = "$field.$entryKey path '$pathString' does not resolve to an existing path (resolved to '$resolved'); vally resolves it relative to the spec directory" })
                }
                elseif ($issue) {
                    $errors.Add(@{ path = $SpecPath; field = $entryField; message = "Unsafe $field.$entryKey source '$pathString': $issue" })
                }
            }
            catch [System.ArgumentException] {
                $errors.Add(@{ path = $SpecPath; field = $entryField; message = "Invalid $field.$entryKey path" })
            }
            catch [System.NotSupportedException] {
                $errors.Add(@{ path = $SpecPath; field = $entryField; message = "Invalid $field.$entryKey path" })
            }
            catch [System.IO.PathTooLongException] {
                $errors.Add(@{ path = $SpecPath; field = $entryField; message = "Invalid $field.$entryKey path" })
            }
        }
    }

    return $errors
}

function Test-EvalNumber {
    <#
    .SYNOPSIS
    Tests whether a value is a finite numeric value.
    .PARAMETER Value
    Value to inspect.
    .OUTPUTS
    [bool] True for finite numeric values that are not booleans.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()]$Value)

    if ($Value -is [bool] -or
        -not ($Value -is [double] -or $Value -is [single] -or $Value -is [decimal] -or
            $Value -is [int] -or $Value -is [long] -or $Value -is [byte] -or
            $Value -is [short] -or $Value -is [uint32] -or $Value -is [uint64] -or
            $Value -is [uint16])) {
        return $false
    }
    return [double]::IsFinite([double]$Value)
}

function Test-EvalIntegerRange {
    <#
    .SYNOPSIS
    Tests whether a value is an integer inside inclusive bounds.
    .PARAMETER Value
    Value to inspect.
    .PARAMETER Minimum
    Inclusive lower bound.
    .PARAMETER Maximum
    Inclusive upper bound.
    .OUTPUTS
    [bool] True for bounded integral numeric values.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()]$Value,
        [Parameter(Mandatory = $true)][long]$Minimum,
        [Parameter(Mandatory = $true)][long]$Maximum
    )

    if (-not (Test-EvalNumber -Value $Value)) { return $false }
    $number = [double]$Value
    return $number -ge $Minimum -and $number -le $Maximum -and $number -eq [math]::Truncate($number)
}

function Test-EvalGraderConfig {
    <#
    .SYNOPSIS
    Validates Vally 0.21.0 semantic grader configuration.
    .PARAMETER Grader
    Parsed grader mapping.
    .PARAMETER SpecPath
    Workspace-relative eval spec path.
    .PARAMETER FieldPrefix
    Diagnostic path prefix for the grader.
    .OUTPUTS
    [System.Collections.Generic.List[hashtable]] Grader configuration errors.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.List[hashtable]])]
    param(
        [Parameter(Mandatory = $true)]
        [System.Collections.IDictionary]$Grader,

        [Parameter(Mandatory = $true)]
        [string]$SpecPath,

        [Parameter(Mandatory = $true)]
        [string]$FieldPrefix
    )

    $errors = [System.Collections.Generic.List[hashtable]]::new()
    if ($Grader.Contains('must_pass')) {
        $errors.Add(@{
                path    = $SpecPath
                field   = "$FieldPrefix.must_pass"
                message = "'must_pass' is not supported by the repository's Vally 0.21.0 contract"
            })
    }

    $type = if ($Grader.Contains('type')) { [string]$Grader['type'] } else { '' }
    if ($type -cnotin @('prompt', 'panel')) { return $errors }

    $hasConfig = $Grader.Contains('config')
    $config = if ($hasConfig) { $Grader['config'] } else { $null }
    if ($type -ceq 'panel' -and -not $hasConfig) {
        $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config"; message = "Panel grader requires config.models" })
        return $errors
    }
    if (-not $hasConfig) { return $errors }
    if ($config -isnot [System.Collections.IDictionary]) {
        $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config"; message = "$type grader config must be a mapping" })
        return $errors
    }

    if ($config.Contains('output_delivery') -and [string]$config['output_delivery'] -cne 'workspace') {
        $delivery = [string]$config['output_delivery']
        $message = if ($delivery -ceq 'inline') {
            "output_delivery 'inline' is invalid for Vally 0.21.0; use 'workspace' (temporary file delivery is enforced)"
        }
        else {
            "output_delivery must be 'workspace' under the Vally 0.21.0 contract"
        }
        $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.output_delivery"; message = $message })
    }

    $usesSnapshotEvidence = $false
    if ($config.Contains('evidence')) {
        $evidence = $config['evidence']
        if ($evidence -isnot [System.Collections.IList]) {
            $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.evidence"; message = 'evidence must be a list' })
        }
        else {
            $evidenceIndex = -1
            foreach ($entry in $evidence) {
                $evidenceIndex++
                $evidenceField = "$FieldPrefix.config.evidence[$evidenceIndex]"
                if ($entry -is [string]) {
                    if ($entry -cnotin @('trajectory', 'diff', 'golden_patch', 'repo')) {
                        $errors.Add(@{ path = $SpecPath; field = $evidenceField; message = "Unknown evidence source '$entry'" })
                    }
                    if ($entry -cin @('diff', 'repo')) { $usesSnapshotEvidence = $true }
                    continue
                }
                if ($entry -isnot [System.Collections.IDictionary]) {
                    $errors.Add(@{ path = $SpecPath; field = $evidenceField; message = 'evidence entries must be strings or mappings' })
                    continue
                }
                $allowedRepoKeys = @('source', 'include', 'exclude', 'max_files', 'max_file_bytes', 'max_total_bytes')
                foreach ($key in @($entry.Keys)) {
                    if ([string]$key -cnotin $allowedRepoKeys) {
                        $errors.Add(@{ path = $SpecPath; field = "$evidenceField.$key"; message = "Unknown repo evidence key '$key'" })
                    }
                }
                if (-not $entry.Contains('source') -or [string]$entry['source'] -cne 'repo') {
                    $errors.Add(@{ path = $SpecPath; field = "$evidenceField.source"; message = "Evidence mapping source must be 'repo'" })
                }
                else {
                    $usesSnapshotEvidence = $true
                }
                foreach ($listKey in @('include', 'exclude')) {
                    if (-not $entry.Contains($listKey)) { continue }
                    $listValue = $entry[$listKey]
                    $validList = $listValue -is [System.Collections.IList] -and $listValue.Count -gt 0
                    if ($validList) {
                        foreach ($pattern in $listValue) {
                            if ($pattern -isnot [string] -or [string]::IsNullOrWhiteSpace($pattern)) {
                                $validList = $false
                                break
                            }
                        }
                    }
                    if (-not $validList) {
                        $errors.Add(@{ path = $SpecPath; field = "$evidenceField.$listKey"; message = "$listKey must be a non-empty list of non-empty strings" })
                    }
                }
                $repoBounds = @{
                    max_files       = @(1, 100000)
                    max_file_bytes  = @(1, 16777216)
                    max_total_bytes = @(1, 67108864)
                }
                foreach ($limitKey in $repoBounds.Keys) {
                    if (-not $entry.Contains($limitKey)) { continue }
                    $bounds = $repoBounds[$limitKey]
                    if (-not (Test-EvalIntegerRange -Value $entry[$limitKey] -Minimum $bounds[0] -Maximum $bounds[1])) {
                        $errors.Add(@{
                                path    = $SpecPath
                                field   = "$evidenceField.$limitKey"
                                message = "$limitKey must be an integer between $($bounds[0]) and $($bounds[1]) inclusive"
                            })
                    }
                }
            }
        }
    }

    if ($usesSnapshotEvidence -and ($Grader.Contains('turn') -or $Grader.Contains('scope'))) {
        $errors.Add(@{
                path    = $SpecPath
                field   = "$FieldPrefix.config.evidence"
                message = "Snapshot evidence 'diff' or 'repo' cannot be combined with grader-level 'turn' or 'scope'"
            })
    }

    if ($config.Contains('evidence_read_budget')) {
        $budget = $config['evidence_read_budget']
        if ($budget -isnot [System.Collections.IDictionary]) {
            $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.evidence_read_budget"; message = 'evidence_read_budget must be a mapping' })
        }
        else {
            $budgetBounds = @{
                max_tool_calls   = @(1, 500)
                max_result_chars = @(1000, 200000)
                max_total_chars  = @(1000, 4000000)
            }
            foreach ($key in @($budget.Keys)) {
                if ([string]$key -cnotin @($budgetBounds.Keys)) {
                    $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.evidence_read_budget.$key"; message = "Unknown evidence_read_budget key '$key'" })
                }
            }
            foreach ($limitKey in $budgetBounds.Keys) {
                if (-not $budget.Contains($limitKey)) { continue }
                $bounds = $budgetBounds[$limitKey]
                if (-not (Test-EvalIntegerRange -Value $budget[$limitKey] -Minimum $bounds[0] -Maximum $bounds[1])) {
                    $errors.Add(@{
                            path    = $SpecPath
                            field   = "$FieldPrefix.config.evidence_read_budget.$limitKey"
                            message = "$limitKey must be an integer between $($bounds[0]) and $($bounds[1]) inclusive"
                        })
                }
            }
        }
    }

    if ($config.Contains('scoring') -and [string]$config['scoring'] -cnotin @('binary', 'scale_1_5', 'scale_1_10')) {
        $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.scoring"; message = "scoring must be 'binary', 'scale_1_5', or 'scale_1_10'" })
    }
    if ($config.Contains('threshold')) {
        if (-not (Test-EvalNumber -Value $config['threshold'])) {
            $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.threshold"; message = 'threshold must be a number between 0.0 and 1.0 inclusive' })
        }
        elseif ([double]$config['threshold'] -lt 0.0 -or [double]$config['threshold'] -gt 1.0) {
            $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.threshold"; message = 'threshold must be between 0.0 and 1.0 inclusive' })
        }
    }

    if ($type -ceq 'panel') {
        if (-not $config.Contains('models') -or $config['models'] -isnot [System.Collections.IList] -or $config['models'].Count -eq 0) {
            $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.models"; message = 'Panel config.models must be a non-empty list' })
        }
        else {
            $modelIndex = -1
            foreach ($modelEntry in $config['models']) {
                $modelIndex++
                $modelField = "$FieldPrefix.config.models[$modelIndex]"
                if ($modelEntry -is [string]) {
                    if ([string]::IsNullOrWhiteSpace($modelEntry)) {
                        $errors.Add(@{ path = $SpecPath; field = $modelField; message = 'Panel model must be a non-empty string' })
                    }
                }
                elseif ($modelEntry -is [System.Collections.IDictionary]) {
                    if (-not $modelEntry.Contains('model') -or $modelEntry['model'] -isnot [string] -or [string]::IsNullOrWhiteSpace($modelEntry['model'])) {
                        $errors.Add(@{ path = $SpecPath; field = "$modelField.model"; message = 'Panel model mapping requires a non-empty model string' })
                    }
                    if ($modelEntry.Contains('reasoning_effort') -and
                        ($modelEntry['reasoning_effort'] -isnot [string] -or [string]::IsNullOrWhiteSpace($modelEntry['reasoning_effort']))) {
                        $errors.Add(@{ path = $SpecPath; field = "$modelField.reasoning_effort"; message = 'Panel reasoning_effort must be a non-empty string when present' })
                    }
                    foreach ($key in @($modelEntry.Keys)) {
                        if ([string]$key -cnotin @('model', 'reasoning_effort')) {
                            $errors.Add(@{ path = $SpecPath; field = "$modelField.$key"; message = "Unknown panel model key '$key'" })
                        }
                    }
                }
                else {
                    $errors.Add(@{ path = $SpecPath; field = $modelField; message = 'Panel model entries must be non-empty strings or mappings' })
                }
            }
        }
        if ($config.Contains('aggregation') -and [string]$config['aggregation'] -cnotin @('mean', 'median', 'min', 'majority', 'unanimous')) {
            $errors.Add(@{
                    path    = $SpecPath
                    field   = "$FieldPrefix.config.aggregation"
                    message = "aggregation must be 'mean', 'median', 'min', 'majority', or 'unanimous'"
                })
        }
        if ($config.Contains('overall_threshold')) {
            if (-not (Test-EvalNumber -Value $config['overall_threshold'])) {
                $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.overall_threshold"; message = 'overall_threshold must be a number between 0.0 and 1.0 inclusive' })
            }
            elseif ([double]$config['overall_threshold'] -lt 0.0 -or [double]$config['overall_threshold'] -gt 1.0) {
                $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.overall_threshold"; message = 'overall_threshold must be between 0.0 and 1.0 inclusive' })
            }
        }
        if ($config.Contains('criteria')) {
            $criteria = $config['criteria']
            if ($criteria -isnot [System.Collections.IList] -or $criteria.Count -eq 0) {
                $errors.Add(@{ path = $SpecPath; field = "$FieldPrefix.config.criteria"; message = 'criteria must be a non-empty list when present' })
            }
            else {
                $criterionIndex = -1
                foreach ($criterion in $criteria) {
                    $criterionIndex++
                    $criterionField = "$FieldPrefix.config.criteria[$criterionIndex]"
                    if ($criterion -isnot [System.Collections.IDictionary]) {
                        $errors.Add(@{ path = $SpecPath; field = $criterionField; message = 'Panel criteria entries must be mappings' })
                        continue
                    }
                    if (-not $criterion.Contains('name') -or $criterion['name'] -isnot [string] -or [string]::IsNullOrWhiteSpace($criterion['name'])) {
                        $errors.Add(@{ path = $SpecPath; field = "$criterionField.name"; message = 'Panel criterion requires a non-empty name string' })
                    }
                    if ($criterion.Contains('description') -and
                        ($criterion['description'] -isnot [string] -or [string]::IsNullOrWhiteSpace($criterion['description']))) {
                        $errors.Add(@{ path = $SpecPath; field = "$criterionField.description"; message = 'Panel criterion description must be a non-empty string when present' })
                    }
                    foreach ($numericKey in @('weight', 'pass_threshold')) {
                        if ($criterion.Contains($numericKey) -and -not (Test-EvalNumber -Value $criterion[$numericKey])) {
                            $errors.Add(@{ path = $SpecPath; field = "$criterionField.$numericKey"; message = "Panel criterion $numericKey must be a finite number" })
                        }
                    }
                    if ($criterion.Contains('scoring') -and [string]$criterion['scoring'] -cnotin @('binary', 'scale_1_5', 'scale_1_10')) {
                        $errors.Add(@{ path = $SpecPath; field = "$criterionField.scoring"; message = "Panel criterion scoring must be 'binary', 'scale_1_5', or 'scale_1_10'" })
                    }
                    if ($criterion.Contains('required') -and $criterion['required'] -isnot [bool]) {
                        $errors.Add(@{ path = $SpecPath; field = "$criterionField.required"; message = 'Panel criterion required must be a boolean' })
                    }
                }
            }
        }
    }

    return $errors
}

function Test-EvalSpecCompliance {
    <#
    .SYNOPSIS
    Validates a parsed eval spec against the embedded schema.

    .DESCRIPTION
    Checks required top-level keys, executor whitelist, per-stimulus required keys
    (name, prompt or turns, graders), and per-stimulus backlink tags (skill/agent/prompt/instruction)
    when present, plus root and stimulus environment source paths under either
    supported alias. Returns a list of errors with `path` and `message` for each violation.

    .PARAMETER Spec
    Parsed eval spec object (from ConvertFrom-Yaml).

    .PARAMETER SpecPath
    Workspace-relative path to the spec file, used for error annotations.

    .PARAMETER RepoRoot
    Absolute path to the repository root, used to resolve backlink artifacts.

    .OUTPUTS
    [System.Collections.Generic.List[hashtable]] List of error records with `path` and `message`.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.List[hashtable]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        $Spec,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$SpecPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot
    )

    $errors = [System.Collections.Generic.List[hashtable]]::new()

    if ($null -eq $Spec) {
        $errors.Add(@{ path = $SpecPath; field = '<root>'; message = 'Spec is empty or could not be parsed' })
        return $errors
    }

    if (-not ($Spec -is [hashtable] -or $Spec -is [System.Collections.IDictionary])) {
        $errors.Add(@{ path = $SpecPath; field = '<root>'; message = 'Top-level YAML must be a mapping' })
        return $errors
    }

    if (-not $Spec.ContainsKey('name') -or [string]::IsNullOrWhiteSpace([string]$Spec['name'])) {
        $errors.Add(@{ path = $SpecPath; field = 'name'; message = 'Missing required key: name' })
    }

    $executor = $null
    if ($Spec.ContainsKey('defaults') -and $Spec['defaults'] -is [System.Collections.IDictionary]) {
        if ($Spec['defaults'].ContainsKey('executor')) {
            $executor = [string]$Spec['defaults']['executor']
        }
    }
    if ([string]::IsNullOrWhiteSpace($executor)) {
        $errors.Add(@{ path = $SpecPath; field = 'defaults.executor'; message = 'Missing required key: defaults.executor' })
    }
    elseif ($script:AllowedExecutors -notcontains $executor) {
        $allowed = $script:AllowedExecutors -join ', '
        $errors.Add(@{ path = $SpecPath; field = 'defaults.executor'; message = "Executor '$executor' is not in the whitelist ($allowed)" })
    }

    if ($Spec.ContainsKey('moderation')) {
        $moderation = $Spec['moderation']
        if (-not ($moderation -is [System.Collections.IDictionary])) {
            $errors.Add(@{ path = $SpecPath; field = 'moderation'; message = 'moderation must be a mapping' })
        }
        elseif ($moderation.ContainsKey('threshold')) {
            $thresholdRaw = $moderation['threshold']
            $thresholdValue = $null
            $isNumeric = $false
            if ($thresholdRaw -is [double] -or $thresholdRaw -is [single] -or $thresholdRaw -is [decimal] -or
                $thresholdRaw -is [int] -or $thresholdRaw -is [long] -or $thresholdRaw -is [byte]) {
                $thresholdValue = [double]$thresholdRaw
                $isNumeric = $true
            }
            if (-not $isNumeric) {
                $errors.Add(@{ path = $SpecPath; field = 'moderation.threshold'; message = 'moderation.threshold must be a number between 0.0 and 1.0 inclusive' })
            }
            elseif ($thresholdValue -lt 0.0 -or $thresholdValue -gt 1.0) {
                $errors.Add(@{ path = $SpecPath; field = 'moderation.threshold'; message = "moderation.threshold ($thresholdValue) must be between 0.0 and 1.0 inclusive" })
            }
        }
    }

    foreach ($errorRecord in (Test-EvalSpecSources -Spec $Spec -SpecPath $SpecPath -RepoRoot $RepoRoot)) {
        $errors.Add($errorRecord)
    }

    if (-not $Spec.ContainsKey('stimuli')) {
        $errors.Add(@{ path = $SpecPath; field = 'stimuli'; message = 'Missing required key: stimuli' })
        return $errors
    }

    $stimuli = $Spec['stimuli']
    if ($null -eq $stimuli -or -not ($stimuli -is [System.Collections.IEnumerable]) -or $stimuli -is [string]) {
        $errors.Add(@{ path = $SpecPath; field = 'stimuli'; message = 'stimuli must be a non-empty array' })
        return $errors
    }

    $stimulusCount = 0
    $index = -1
    $isComparisonSpec = $SpecPath.Replace('\', '/') -eq 'evals/baseline-equivalence/compare.eval.yml'
    $seenGraderNames = @{}
    foreach ($stimulus in $stimuli) {
        $index++
        $stimulusCount++
        $fieldPrefix = "stimuli[$index]"

        if (-not ($stimulus -is [System.Collections.IDictionary])) {
            $errors.Add(@{ path = $SpecPath; field = $fieldPrefix; message = 'Stimulus must be a mapping' })
            continue
        }

        $stimulusName = if ($stimulus.ContainsKey('name')) { [string]$stimulus['name'] } else { '' }
        $stimulusLabel = if ([string]::IsNullOrWhiteSpace($stimulusName)) { $fieldPrefix } else { "$fieldPrefix ($stimulusName)" }

        if (-not $stimulus.ContainsKey('name') -or [string]::IsNullOrWhiteSpace($stimulusName)) {
            $errors.Add(@{ path = $SpecPath; field = "$fieldPrefix.name"; message = 'Stimulus missing required key: name' })
        }

        if (-not $stimulus.ContainsKey('prompt') -or [string]::IsNullOrWhiteSpace([string]$stimulus['prompt'])) {
            $hasTurns = $false
            if ($stimulus.ContainsKey('turns')) {
                $turnsValue = $stimulus['turns']
                if ($turnsValue -is [System.Collections.IEnumerable] -and -not ($turnsValue -is [string])) {
                    foreach ($turn in $turnsValue) {
                        if (-not [string]::IsNullOrWhiteSpace([string]$turn)) { $hasTurns = $true; break }
                    }
                }
            }
            if (-not $hasTurns) {
                $errors.Add(@{ path = $SpecPath; field = "$stimulusLabel.prompt"; message = 'Stimulus missing required key: prompt or turns' })
            }
        }

        $graders = if ($stimulus.ContainsKey('graders')) { $stimulus['graders'] } else { $null }
        $graderCount = 0
        if ($graders -is [System.Collections.IEnumerable] -and -not ($graders -is [string])) {
            foreach ($g in $graders) { $graderCount++ }
        }
        if ($graderCount -lt 1) {
            $errors.Add(@{ path = $SpecPath; field = "$stimulusLabel.graders"; message = 'Stimulus must declare at least one grader (assertion)' })
        }
        else {
            $graderIndex = -1
            foreach ($grader in $graders) {
                $graderIndex++
                if ($grader -isnot [System.Collections.IDictionary]) {
                    continue
                }
                $graderField = "$stimulusLabel.graders[$graderIndex]"
                foreach ($errorRecord in (Test-EvalGraderConfig -Grader $grader -SpecPath $SpecPath -FieldPrefix $graderField)) {
                    $errors.Add($errorRecord)
                }
                if (-not $grader.Contains('name')) { continue }
                $graderName = [string]$grader['name']
                if ([string]::IsNullOrWhiteSpace($graderName)) {
                    continue
                }
                if ($graderName -cnotmatch '^[a-z0-9][a-z0-9-]{0,59}$') {
                    $errors.Add(@{
                            path    = $SpecPath
                            field   = "$graderField.name"
                            message = "Invalid grader name '$graderName'; names must contain only lowercase letters, digits, and hyphens, start with a letter or digit, and contain at most 60 characters"
                        })
                }
                if (-not $isComparisonSpec -and $seenGraderNames.ContainsKey($graderName)) {
                    $errors.Add(@{
                            path    = $SpecPath
                            field   = "$graderField.name"
                            message = "Duplicate grader name '$graderName'; first declared in stimulus '$($seenGraderNames[$graderName])'"
                        })
                }
                elseif (-not $seenGraderNames.ContainsKey($graderName)) {
                    $seenGraderNames[$graderName] = $stimulusName
                }
            }
        }

        if ($stimulus.ContainsKey('tags') -and $stimulus['tags'] -is [System.Collections.IDictionary]) {
            foreach ($kind in $script:BacklinkTagKinds.Keys) {
                if (-not $stimulus['tags'].ContainsKey($kind)) { continue }
                $tagValue = $stimulus['tags'][$kind]
                $slugs = if ($tagValue -is [System.Collections.IEnumerable] -and -not ($tagValue -is [string])) {
                    @($tagValue | ForEach-Object { [string]$_ })
                } else {
                    @([string]$tagValue)
                }
                foreach ($slug in $slugs) {
                    if ([string]::IsNullOrWhiteSpace($slug)) {
                        $errors.Add(@{ path = $SpecPath; field = "$stimulusLabel.tags.$kind"; message = "Empty backlink tag '$kind'" })
                        continue
                    }
                    $resolved = Resolve-EvalArtifactPath -RepoRoot $RepoRoot -Kind $kind -Slug $slug
                    if ($null -eq $resolved) {
                        $errors.Add(@{ path = $SpecPath; field = "$stimulusLabel.tags.$kind"; message = "Backlink '$kind=$slug' does not resolve to an artifact under .github/" })
                    }
                }
            }
        }
    }

    if ($stimulusCount -eq 0) {
        $errors.Add(@{ path = $SpecPath; field = 'stimuli'; message = 'stimuli array must contain at least one stimulus' })
    }

    return $errors
}

Export-ModuleMember -Function @(
    'Test-EvalSpecCompliance',
    'Test-EvalSpecSources',
    'Resolve-EvalArtifactPath'
)
