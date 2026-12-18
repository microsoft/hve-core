#!/usr/bin/env pwsh
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT
#Requires -Version 7.4
<#
.SYNOPSIS
    Formats Markdown tables across the repository using markdown-table-formatter.

.DESCRIPTION
    Cross-platform wrapper around the markdown-table-formatter Node library.
    Enumerates tracked Markdown files via 'git ls-files' (deterministic, respects
    .gitignore, and includes dot-prefixed directories such as .github/) and
    delegates formatting to the library API.

    The upstream CLI uses 'glob' with the v13 default of dot:false, which
    silently skips .github/** and other dot-prefixed paths on Windows. This
    wrapper bypasses that bug by passing an explicit file list to the library.

    File discovery includes tracked and untracked, nonignored Markdown files
    that exist in the working tree. Paths deleted without staging are skipped.

.PARAMETER Check
    Check only; exit with non-zero status if any tables would be reformatted.

.EXAMPLE
    ./scripts/linting/Format-MarkdownTables.ps1
    Reformat Markdown tables in place across the repository.

.EXAMPLE
    ./scripts/linting/Format-MarkdownTables.ps1 -Check
    Verify formatting without modifying files; exits non-zero on drift.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [switch]$Check
)

$ErrorActionPreference = 'Stop'
$script:MarkdownTableFormatterExitCode = 0

#region Functions
function Invoke-MarkdownTableFormatter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [switch]$Check
    )

    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..' '..')).Path
    $emitVerbose = $VerbosePreference -ne 'SilentlyContinue'
    $script:MarkdownTableFormatterExitCode = 0

    Push-Location $repoRoot
    try {
        $gitOutput = & git ls-files -z --cached --others --exclude-standard -- '*.md' '*.mdx'
        if ($LASTEXITCODE -ne 0) {
            [System.Console]::Error.WriteLine('git ls-files failed; not running inside a git checkout?')
            $script:MarkdownTableFormatterExitCode = 2
            return
        }

        $files = if ($gitOutput) {
            $gitOutput -split "`0" | Where-Object {
                $_ -and (Test-Path -LiteralPath $_ -PathType Leaf)
            }
        }
        else {
            @()
        }
        if ($files.Count -eq 0) {
            Write-Output 'No markdown files found.'
            $script:MarkdownTableFormatterExitCode = 0
            return
        }

        if ($emitVerbose) {
            [System.Console]::Error.WriteLine("Formatting $($files.Count) markdown file(s).")
        }

        $tempList = New-TemporaryFile
        try {
            Set-Content -Path $tempList.FullName -Value $files -Encoding utf8

            $nodeScript = @'
import { readFileSync, writeFileSync } from 'node:fs';
import pkg from 'markdown-table-formatter/lib/markdown-table-formatter.js';
const { MarkdownTableFormatter } = pkg;

const files = readFileSync(process.env.MTF_FILE_LIST, 'utf8')
    .split(/\r?\n/)
    .filter(Boolean);
const check = process.env.MTF_CHECK === '1';
const verbose = process.env.MTF_VERBOSE === '1';

const mdFiles = files.filter((file) => !file.toLowerCase().endsWith('.mdx'));
const mdxFiles = files.filter((file) => file.toLowerCase().endsWith('.mdx'));

// Shield JSX comments, ESM import/export lines, and JSX component blocks outside
// fenced code blocks so table formatting cannot alter JSX syntax in MDX files.
function formatMdxText(source) {
    const placeholders = [];
    const stash = (value) => {
        const token = `<!--MDX_JSX_SHIELD_${placeholders.length}-->`;
        placeholders.push(value);
        return token;
    };

    const segments = [];
    const fenceRe = /^( {0,3}(?:`{3,}|~{3,}))/;
    const lines = source.split(/(\r?\n)/);
    let inFence = false;
    let fenceChar = '';
    let fenceLen = 0;
    let buffer = '';

    const flushProse = () => {
        if (!buffer) {
            return;
        }
        let masked = buffer.replace(/\{\/\*[\s\S]*?\*\/\}/g, stash);
        masked = masked.replace(
            /<([A-Z][A-Za-z0-9._]*)\b[^>]*>[\s\S]*?<\/\1>/g,
            stash,
        );
        masked = masked.replace(/<[A-Z][A-Za-z0-9._]*\b[^>]*\/>/g, stash);
        masked = masked.replace(/^(?:import|export)\s+[^\r\n]+/gm, stash);
        segments.push(masked);
        buffer = '';
    };

    for (let i = 0; i < lines.length; i += 2) {
        const line = lines[i];
        const eol = lines[i + 1] ?? '';
        const match = line.match(fenceRe);
        if (match) {
            const marker = match[1].trimStart();
            if (!inFence) {
                flushProse();
                inFence = true;
                fenceChar = marker[0];
                fenceLen = marker.length;
                segments.push(line + eol);
                continue;
            }
            if (
                marker[0] === fenceChar &&
                marker.length >= fenceLen &&
                line.trim() === fenceChar.repeat(marker.length)
            ) {
                inFence = false;
                segments.push(line + eol);
                continue;
            }
        }
        if (inFence) {
            segments.push(line + eol);
        } else {
            buffer += line + eol;
        }
    }
    flushProse();

    const formatted = MarkdownTableFormatter.formatText(segments.join(''));
    return formatted.replace(
        /<!--MDX_JSX_SHIELD_(\d+)-->/g,
        (_, index) => placeholders[Number(index)],
    );
}

const updates = [];
let status = 0;

if (mdFiles.length > 0) {
    const formatter = new MarkdownTableFormatter({ check });
    const result = await formatter.run(mdFiles, { verbose });
    updates.push(...result.updates);
    if (result.status !== 0) {
        status = result.status;
    }
}

for (const file of mdxFiles) {
    const original = readFileSync(file, 'utf8');
    const formatted = formatMdxText(original);
    if (formatted !== original) {
        updates.push(file);
        if (!check) {
            writeFileSync(file, formatted, 'utf8');
        } else {
            status = 1;
        }
    }
}

for (const updated of updates) {
    console.log(`${check ? 'needs-format' : 'formatted'}: ${updated}`);
}
process.exit(status);
'@

            $env:MTF_FILE_LIST = $tempList.FullName
            $env:MTF_CHECK = $(if ($Check) { '1' } else { '0' })
            $env:MTF_VERBOSE = $(if ($emitVerbose) { '1' } else { '0' })

            & node --input-type=module -e $nodeScript
            $script:MarkdownTableFormatterExitCode = $LASTEXITCODE
            return
        }
        finally {
            Remove-Item -Path $tempList.FullName -ErrorAction SilentlyContinue
            Remove-Item Env:MTF_FILE_LIST, Env:MTF_CHECK, Env:MTF_VERBOSE -ErrorAction SilentlyContinue
        }
    }
    finally {
        Pop-Location
    }
}
#endregion

#region Main
if ($MyInvocation.InvocationName -ne '.') {
    try {
        Invoke-MarkdownTableFormatter -Check:$Check
        $exitCode = $script:MarkdownTableFormatterExitCode
        if ($null -eq $exitCode) {
            $exitCode = 0
        }
        exit $exitCode
    }
    catch {
        Write-Error -ErrorAction Continue "Format-MarkdownTables failed: $($_.Exception.Message)"
        exit 1
    }
}
#endregion
