#Requires -Modules Pester
# Copyright (c) 2026 Microsoft Corporation. All rights reserved.
# SPDX-License-Identifier: MIT

BeforeAll {
    . (Join-Path $PSScriptRoot '../../security/Test-MarketplaceReleaseProvenance.ps1')
    Import-Module (Join-Path $PSScriptRoot '../../lib/Modules/CIHelpers.psm1') -Force

    $script:SecurityRoot = Join-Path $PSScriptRoot '../../security'
    $script:FixtureRoot = Join-Path $PSScriptRoot '../fixtures/Security/marketplace-release-watch'
    $script:ExtensionId = 'ise-hve-essentials.hve-core'
    $script:Repository = 'microsoft/hve-core'
    $script:SignerWorkflow = 'microsoft/hve-core/.github/workflows/extension-provenance-signer.yml'
    $script:SignerDigest = '3b36a825662603c0d564eb0f3b98ce5ba53857da'
    $script:SignersFile = Join-Path $script:SecurityRoot 'accepted-signers.json'

    function script:New-TestZip {
        param(
            [Parameter(Mandatory)][string]$Path,
            [Parameter(Mandatory)][hashtable]$Entries,
            [System.IO.Compression.CompressionLevel]$Compression = [System.IO.Compression.CompressionLevel]::Optimal
        )
        if (Test-Path -LiteralPath $Path) {
            Remove-Item -LiteralPath $Path -Force
        }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
        $zip = [System.IO.Compression.ZipFile]::Open($Path, [System.IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($name in $Entries.Keys) {
                $entry = $zip.CreateEntry($name, $Compression)
                $stream = $entry.Open()
                try {
                    $bytes = [System.Text.Encoding]::UTF8.GetBytes([string]$Entries[$name])
                    $stream.Write($bytes, 0, $bytes.Length)
                }
                finally {
                    $stream.Dispose()
                }
            }
        }
        finally {
            $zip.Dispose()
        }
        return $Path
    }

    function script:Write-JsonFile {
        param(
            [Parameter(Mandatory)][string]$Path,
            [Parameter(Mandatory)][object]$Value
        )
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
        $Value | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $Path -Encoding utf8
        return $Path
    }

    function script:New-GalleryPayload {
        param([Parameter(Mandatory)][hashtable[]]$Versions)
        $items = foreach ($item in $Versions) {
            $properties = @()
            if ($item.PreRelease) {
                $properties += @{ key = 'Microsoft.VisualStudio.Code.PreRelease'; value = 'true' }
            }
            if ($item.Sha) {
                $properties += @{ key = 'Microsoft.VisualStudio.Services.VsixSha256'; value = $item.Sha }
            }
            @{ version = $item.Version; lastUpdated = '2026-11-01T00:00:00Z'; properties = $properties }
        }
        $payload = @{
            results = @(@{
                    extensions = @(@{
                            extensionName      = 'hve-core'
                            publisher          = @{ publisherName = 'ise-hve-essentials' }
                            versionsTruncated  = $false
                            versions           = @($items)
                        })
                })
        }
        return ($payload | ConvertTo-Json -Depth 10 | ConvertFrom-Json)
    }

    function script:New-ReleaseSummary {
        param(
            [Parameter(Mandatory)][string]$Tag,
            [string[]]$Assets = @(),
            [bool]$Draft = $false,
            [bool]$Prerelease = $false,
            [hashtable]$AssetDigests = @{}
        )
        $assetSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
        foreach ($asset in $Assets) {
            [void]$assetSet.Add($asset)
        }
        $digestMap = [System.Collections.Generic.Dictionary[string, string]]::new(
            [System.StringComparer]::Ordinal
        )
        foreach ($entry in $AssetDigests.GetEnumerator()) {
            $digestMap[[string]$entry.Key] = [string]$entry.Value
        }
        [pscustomobject]@{
            TagName = $Tag
            Draft = $Draft
            Prerelease = $Prerelease
            AssetNames = $Assets
            AssetSet = $assetSet
            AssetDigests = $digestMap
        }
    }

    function script:New-VerifiedRecord {
        param(
            [Parameter(Mandatory)][string]$Version,
            [Parameter(Mandatory)][string]$MarketplaceSha256,
            [Parameter(Mandatory)][string]$ReleaseAssetSha256,
            [string]$Channel = 'Stable',
            [string]$PolicySha256 = ('d' * 64)
        )
        $releaseTag = if ($Channel -ceq 'PreRelease') {
            "prerelease-v$Version"
        }
        else {
            "v$Version"
        }
        $verificationKey = Get-WatchVerificationKey -Version $Version -Channel $Channel `
            -ReleaseTag $releaseTag -MarketplaceSha256 $MarketplaceSha256 `
            -PolicySha256 $PolicySha256
        return @{
            channel              = $Channel
            releaseTag           = $releaseTag
            marketplaceSha256    = $MarketplaceSha256
            releaseAssetSha256   = $ReleaseAssetSha256
            method               = 'content-equivalent'
            signerWorkflow       = $script:SignerWorkflow
            signerDigest         = $script:SignerDigest
            policySha256         = $PolicySha256
            verificationKey      = $verificationKey
            verifiedAt           = '2026-11-24T00:00:00Z'
        }
    }
}

Describe 'ConvertFrom-MarketplaceGalleryResponse' -Tag 'Unit' {
    BeforeAll {
        $script:GalleryFixture = Get-Content -Raw -LiteralPath (Join-Path $script:FixtureRoot 'gallery-response.json') | ConvertFrom-Json
    }

    It 'reads the channel and recorded digest of each version' {
        $listing = ConvertFrom-MarketplaceGalleryResponse -Response $script:GalleryFixture -ExtensionId $script:ExtensionId
        ($listing.Versions | Where-Object Version -eq '3.5.1').IsPreRelease | Should -BeTrue
        $stable = $listing.Versions | Where-Object Version -eq '3.4.0'
        $stable.IsPreRelease | Should -BeFalse
        $stable.VsixSha256 | Should -Be ('2' * 64)
    }

    It 'tolerates a version without properties' {
        $listing = ConvertFrom-MarketplaceGalleryResponse -Response $script:GalleryFixture -ExtensionId $script:ExtensionId
        $bare = $listing.Versions | Where-Object Version -eq '3.3.1'
        $bare.IsPreRelease | Should -BeFalse
        $bare.VsixSha256 | Should -BeNullOrEmpty
        @($listing.Versions).Count | Should -Be 4
    }

    It 'rejects <Name>' -ForEach @(
        @{ Name = 'a response without an extension'; Response = @{ results = @(@{ extensions = @() }) }; Pattern = 'no extension record' }
        @{ Name = 'a different extension'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'other'; publisher = @{ publisherName = 'ise-hve-essentials' }; versions = @(@{ version = '1.0.0' }) }) }) }; Pattern = "is for 'other'" }
        @{ Name = 'a different publisher'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'hve-core'; publisher = @{ publisherName = 'someone' }; versions = @(@{ version = '1.0.0' }) }) }) }; Pattern = "published by 'someone'" }
        @{ Name = 'a response that does not identify the extension'; Response = @{ results = @(@{ extensions = @(@{ versions = @(@{ version = '1.0.0' }) }) }) }; Pattern = 'does not identify' }
        @{ Name = 'a truncated version list'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'hve-core'; publisher = @{ publisherName = 'ise-hve-essentials' }; versionsTruncated = $true; versions = @(@{ version = '1.0.0' }) }) }) }; Pattern = 'truncated' }
        @{ Name = 'an empty version list'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'hve-core'; publisher = @{ publisherName = 'ise-hve-essentials' }; versions = @() }) }) }; Pattern = 'no versions' }
        @{ Name = 'a malformed version'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'hve-core'; publisher = @{ publisherName = 'ise-hve-essentials' }; versions = @(@{ version = '1.0' }) }) }) }; Pattern = 'MAJOR.MINOR.PATCH' }
        @{ Name = 'a repeated version'; Response = @{ results = @(@{ extensions = @(@{ extensionName = 'hve-core'; publisher = @{ publisherName = 'ise-hve-essentials' }; versions = @(@{ version = '1.0.0' }, @{ version = '1.0.0' }) }) }) }; Pattern = 'more than once' }
    ) {
        $message = ''
        try {
            $null = ConvertFrom-MarketplaceGalleryResponse -Response $Response -ExtensionId $script:ExtensionId
        }
        catch {
            $message = $_.Exception.Message
        }
        $message | Should -Match ([regex]::Escape($Pattern))
    }
}

Describe 'Resolve-ReleaseForVersion' -Tag 'Unit' {
    BeforeAll {
        $script:ReleaseIndex = @{
            'v3.4.0'            = New-ReleaseSummary -Tag 'v3.4.0' -Assets @('hve-core-3.4.0.vsix', 'dependencies.spdx.json')
            'prerelease-v3.5.1' = New-ReleaseSummary -Tag 'prerelease-v3.5.1' -Assets @('hve-core-3.5.1.vsix') -Prerelease $true
            'hve-core-v3.3.2'   = New-ReleaseSummary -Tag 'hve-core-v3.3.2' -Assets @('hve-core-3.3.2.vsix')
            'v3.3.1'            = New-ReleaseSummary -Tag 'v3.3.1' -Assets @('hve-core-3.3.1.vsix') -Draft $true
            'v3.3.0'            = New-ReleaseSummary -Tag 'v3.3.0' -Assets @('dependencies.spdx.json')
            'prerelease-v9.1.0' = New-ReleaseSummary -Tag 'prerelease-v9.1.0' -Assets @('hve-core-9.1.0.vsix')
        }
    }

    It 'matches a Stable version to its v tag' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '3.4.0'; IsPreRelease = $false }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeTrue
        $match.Tag | Should -Be 'v3.4.0'
        $match.AssetName | Should -Be 'hve-core-3.4.0.vsix'
    }

    It 'matches a PreRelease version to its prerelease-v tag' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '3.5.1'; IsPreRelease = $true }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeTrue
        $match.Tag | Should -Be 'prerelease-v3.5.1'
    }

    It 'does not match a legacy hve-core-v tag' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '3.3.2'; IsPreRelease = $false }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeFalse
        $match.Reason | Should -Be 'no GitHub release named v3.3.2; only the legacy tag hve-core-v3.3.2 exists'
    }

    It 'rejects a draft release' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '3.3.1'; IsPreRelease = $false }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeFalse
        $match.Reason | Should -Match 'still a draft'
    }

    It 'rejects a release without the VSIX asset' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '3.3.0'; IsPreRelease = $false }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeFalse
        $match.Reason | Should -Match 'has no hve-core-3.3.0.vsix asset'
    }

    It 'Rejects an asset name altered with a soft hyphen' {
        $softHyphen = [char]0x00ad
        $releaseIndex = @{
            'v3.4.0' = New-ReleaseSummary -Tag 'v3.4.0' `
                -Assets @("hve-core-3.4.0${softHyphen}.vsix")
        }

        $match = Resolve-ReleaseForVersion `
            -Version ([pscustomobject]@{ Version = '3.4.0'; IsPreRelease = $false }) `
            -ReleaseIndex $releaseIndex

        $match.Matched | Should -BeFalse
        $match.Reason | Should -Match 'has no hve-core-3\.4\.0\.vsix asset'
    }

    It 'rejects a release on the other channel' {
        $match = Resolve-ReleaseForVersion -Version ([pscustomobject]@{ Version = '9.1.0'; IsPreRelease = $true }) -ReleaseIndex $script:ReleaseIndex
        $match.Matched | Should -BeFalse
        $match.Reason | Should -Match 'channel differs'
    }
}

Describe 'Get-GitHubReleaseIndex' -Tag 'Unit' {
    It 'indexes releases by tag and flattens paginated pages' {
        $script:ReleasesText = Get-Content -Raw -LiteralPath (Join-Path $script:FixtureRoot 'github-releases.json')
        Mock gh {
            $global:LASTEXITCODE = 0
            return "[$script:ReleasesText,[{`"tag_name`":`"v9.0.0`",`"draft`":false,`"prerelease`":false,`"assets`":[]}]]"
        }
        $index = Get-GitHubReleaseIndex -Repository $script:Repository
        $index.Count | Should -Be 5
        $index['v3.3.1'].Draft | Should -BeTrue
        $index['prerelease-v3.5.1'].Prerelease | Should -BeTrue
    }

    It 'retains the normalized digest for the exact release asset' {
        $assetDigest = 'A' * 64
        Mock gh {
            $global:LASTEXITCODE = 0
            return @"
[{"tag_name":"v3.4.0","draft":false,"prerelease":false,"assets":[{"name":"dependencies.spdx.json","digest":"sha256:$('1' * 64)"},{"name":"hve-core-3.4.0.vsix","digest":"sha256:$assetDigest"}]}]
"@
        }

        $index = Get-GitHubReleaseIndex -Repository $script:Repository
        $match = Resolve-ReleaseForVersion `
            -Version ([pscustomobject]@{ Version = '3.4.0'; IsPreRelease = $false }) `
            -ReleaseIndex $index

        $match.Matched | Should -BeTrue
        $match.AssetSha256 | Should -BeExactly ($assetDigest.ToLowerInvariant())
    }

    It 'throws when the release listing fails' {
        Mock gh {
            $global:LASTEXITCODE = 1
            return 'HTTP 500: Internal Server Error'
        }
        { Get-GitHubReleaseIndex -Repository $script:Repository } | Should -Throw '*Release listing failed*'
    }
}

Describe 'Read-VersionAllowlist and Read-AcceptedSigner' -Tag 'Unit' {
    It 'reads the shipped allowlist with a pinned digest and a reason for every entry' {
        $allowlist = Read-VersionAllowlist -Path (Join-Path $script:SecurityRoot 'marketplace-version-allowlist.json')
        $allowlist.Count | Should -Be 26
        foreach ($entry in $allowlist.Values) {
            $entry.VsixSha256 | Should -Match '^[0-9a-f]{64}$'
            $entry.Reason | Should -Not -BeNullOrEmpty
        }
    }

    It 'reads the shipped accepted signer list' {
        $signers = Read-AcceptedSigner -Path $script:SignersFile
        @($signers | ForEach-Object { $_.SignerWorkflow }) | Should -Contain $script:SignerWorkflow
        @($signers | ForEach-Object { $_.Digests }) | Should -Contain $script:SignerDigest
        @($signers | ForEach-Object { $_.Digests }) |
            Should -Contain 'fc6017fd30d827d1fcc2182235709190435a44f3'
        @($signers | ForEach-Object { $_.Digests }) |
            Should -Contain 'a2f0596280bff57996c534091194cbc92e73a472'
    }

    It 'accepts the signer digest that the publish workflow pins' {
        $publish = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '../../../.github/workflows/extension-marketplace-publish.yml')
        $pinned = [regex]::Match($publish, 'SIGNER_SHA:\s*([0-9a-f]{40})').Groups[1].Value
        $signers = Read-AcceptedSigner -Path $script:SignersFile
        @($signers | ForEach-Object { $_.Digests }) | Should -Contain $pinned
    }

    It 'rejects an allowlist entry with <Name>' -ForEach @(
        @{ Name = 'a version that is not MAJOR.MINOR.PATCH'; Json = '{"versions":[{"version":"3.3","vsixSha256":"' + ('a' * 64) + '","reason":"x"}]}'; Pattern = 'MAJOR.MINOR.PATCH' }
        @{ Name = 'a short digest'; Json = '{"versions":[{"version":"3.3.1","vsixSha256":"abc","reason":"x"}]}'; Pattern = '64-character' }
        @{ Name = 'no reason'; Json = '{"versions":[{"version":"3.3.1","vsixSha256":"' + ('a' * 64) + '"}]}'; Pattern = 'must state a reason' }
        @{ Name = 'a repeated version'; Json = '{"versions":[{"version":"3.3.1","vsixSha256":"' + ('a' * 64) + '","reason":"x"},{"version":"3.3.1","vsixSha256":"' + ('a' * 64) + '","reason":"y"}]}'; Pattern = 'more than once' }
    ) {
        $path = Join-Path $TestDrive "allowlist-$([guid]::NewGuid()).json"
        Set-Content -LiteralPath $path -Value $Json -Encoding utf8
        $message = ''
        try {
            $null = Read-VersionAllowlist -Path $path
        }
        catch {
            $message = $_.Exception.Message
        }
        $message | Should -Match ([regex]::Escape($Pattern))
    }

    It 'rejects an accepted signer with <Name>' -ForEach @(
        @{ Name = 'a path that is not a workflow'; Json = '{"signers":[{"signerWorkflow":"microsoft/hve-core/extension.yml","digests":["' + ('a' * 40) + '"]}]}'; Pattern = 'must be OWNER/REPO' }
        @{ Name = 'no digests'; Json = '{"signers":[{"signerWorkflow":"microsoft/hve-core/.github/workflows/x.yml","digests":[]}]}'; Pattern = 'lists no digests' }
        @{ Name = 'a short digest'; Json = '{"signers":[{"signerWorkflow":"microsoft/hve-core/.github/workflows/x.yml","digests":["abc"]}]}'; Pattern = 'lowercase 40-character' }
        @{ Name = 'an empty list'; Json = '{"signers":[]}'; Pattern = 'is empty' }
        @{ Name = 'an unknown profile'; Json = '{"signers":[{"signerWorkflow":"microsoft/hve-core/.github/workflows/x.yml","digests":["' + ('a' * 40) + '"],"profile":"dispatch"}]}'; Pattern = 'expected push or recovery' }
    ) {
        $path = Join-Path $TestDrive "signers-$([guid]::NewGuid()).json"
        Set-Content -LiteralPath $path -Value $Json -Encoding utf8
        $message = ''
        try {
            $null = Read-AcceptedSigner -Path $path
        }
        catch {
            $message = $_.Exception.Message
        }
        $message | Should -Match ([regex]::Escape($Pattern))
    }
}

Describe 'Test-PackageAttestation' -Tag 'Unit' {
    BeforeAll {
        $script:AcceptedSigners = @([pscustomobject]@{
                SignerWorkflow = $script:SignerWorkflow
                Digests        = @(('c' * 40), $script:SignerDigest)
                Profile        = 'push'
            })
    }

    It 'passes when an accepted digest verifies and binds the release tag' {
        Mock gh {
            $global:LASTEXITCODE = 0
            return 'Verification succeeded!'
        }
        $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0'
        $result.Passed | Should -BeTrue
        $result.SignerWorkflow | Should -Be $script:SignerWorkflow
        Should -Invoke gh -ParameterFilter { $args -contains 'refs/tags/v3.4.0' } -Times 1 -Exactly
    }

    It 'verifies a recovery signer against main and the signed release tag dependency: <Name>' -ForEach @(
        @{ Name = 'tag bound'; DependencyRef = 'refs/tags/v3.4.0'; CallerDigest = ('2' * 40); TagOnly = $false; Passed = $true }
        @{ Name = 'other tag'; DependencyRef = 'refs/tags/v3.2.0'; CallerDigest = ('2' * 40); TagOnly = $false; Passed = $false }
        @{ Name = 'caller differs from certificate'; DependencyRef = 'refs/tags/v3.4.0'; CallerDigest = ('3' * 40); TagOnly = $false; Passed = $false }
        @{ Name = 'tag without caller'; DependencyRef = 'refs/tags/v3.4.0'; CallerDigest = ('2' * 40); TagOnly = $true; Passed = $false }
    ) {
        $recoverySigners = @([pscustomobject]@{
                SignerWorkflow = $script:SignerWorkflow
                Digests        = @($script:SignerDigest)
                Profile        = 'recovery'
            })
        $tagDependency = @{
            uri    = "git+https://github.com/$script:Repository@$DependencyRef"
            digest = @{ gitCommit = ('1' * 40) }
        }
        $dependencies = if ($TagOnly) { @($tagDependency) } else {
            @(
                @{ uri = "git+https://github.com/$script:Repository@refs/heads/main"; digest = @{ gitCommit = $CallerDigest } }
                $tagDependency
            )
        }
        $script:RecoveryStatement = ConvertTo-Json -Depth 30 -Compress -InputObject @(@{
                verificationResult = @{
                    signature = @{ certificate = @{ sourceRepositoryDigest = ('2' * 40) } }
                    statement = @{
                        predicate = @{
                            buildDefinition = @{
                                externalParameters   = @{ workflow = @{ ref = 'refs/heads/main' } }
                                internalParameters   = @{ github = @{ event_name = 'workflow_dispatch' } }
                                resolvedDependencies = $dependencies
                            }
                        }
                    }
                }
            })
        Mock gh {
            $global:LASTEXITCODE = 0
            return $script:RecoveryStatement
        }
        $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $recoverySigners -SourceRef 'refs/tags/v3.4.0'
        $result.Passed | Should -Be $Passed
        Should -Invoke gh -Times 1 -Exactly -ParameterFilter {
            $args -contains 'refs/heads/main' -and $args -notcontains 'refs/tags/v3.4.0' -and $args -contains '--format'
        }
    }

    It 'tries each accepted digest until one verifies' {
        $script:AttemptedDigests = [System.Collections.Generic.List[string]]::new()
        Mock gh {
            $digest = $args[$args.IndexOf('--signer-digest') + 1]
            $script:AttemptedDigests.Add([string]$digest)
            if ($digest -eq $script:SignerDigest) {
                $global:LASTEXITCODE = 0
                return 'Verification succeeded!'
            }
            $global:LASTEXITCODE = 1
            return 'Error: verifying with issuer "sigstore.dev"'
        }
        $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0'
        $result.Passed | Should -BeTrue
        $result.SignerDigest | Should -Be $script:SignerDigest
        $script:AttemptedDigests.Count | Should -Be 2
    }

    It 'reports a missing attestation as not passed' {
        Mock gh {
            $global:LASTEXITCODE = 1
            return 'Error: GET https://api.github.com/repos/microsoft/hve-core/attestations: HTTP 404: Not Found'
        }
        $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0'
        $result.Passed | Should -BeFalse
        $result.Detail | Should -Match 'no attestation exists'
    }

    It 'throws when attestation verification cannot be completed' {
        Mock gh {
            $global:LASTEXITCODE = 1
            return 'Error: HTTP 503: Service Unavailable'
        }
        { Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0' } |
            Should -Throw '*Attestation verification could not be completed*'
    }

    It 'Exits 1 for operational local CLI output: <Name>' -ForEach @(
        @{
            Name = 'TUF initialization HTTP 404'
            Output = 'Error: failed to initialize GitHub verifier: failed to get TUF root: HTTP 404: Not Found'
        }
        @{
            Name = 'HTTP 503 with an attestation digest beginning in 404'
            Output = 'Error: GET https://api.github.com/repos/microsoft/hve-core/attestations/sha256:404aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa: HTTP 503: Service Unavailable'
        }
        @{
            Name = 'HTTP 429 with an attestation digest beginning in 404'
            Output = 'Error: GET https://api.github.com/repos/microsoft/hve-core/attestations/sha256:404bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb: HTTP 429: Too Many Requests'
        }
    ) {
        $binDirectory = Join-Path $TestDrive 'attestation-bin'
        New-Item -ItemType Directory -Path $binDirectory -Force | Out-Null
        $ghDouble = Join-Path $binDirectory 'gh'
        @"
#!/bin/sh
printf '%s\n' '$Output' >&2
exit 1
"@ | Set-Content -LiteralPath $ghDouble -Encoding utf8NoBOM
        & chmod +x $ghDouble
        $driver = Join-Path $TestDrive 'invoke-attestation.ps1'
        @'
param(
    [string]$SourceScript,
    [string]$SignerWorkflow,
    [string]$SignerDigest
)
. $SourceScript
try {
    $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' `
        -Repository 'microsoft/hve-core' `
        -AcceptedSigners @([pscustomobject]@{
            SignerWorkflow = $SignerWorkflow
            Digests = @($SignerDigest)
            Profile = 'push'
        }) `
        -SourceRef 'refs/tags/v3.4.0'
    if ($result.Passed) { exit 0 }
    exit 2
}
catch {
    Write-Output $_.Exception.Message
    exit 1
}
'@ | Set-Content -LiteralPath $driver -Encoding utf8NoBOM

        $previousPath = $env:PATH
        try {
            $env:PATH = $binDirectory + [System.IO.Path]::PathSeparator + $previousPath
            $output = @(& pwsh -NoProfile -File $driver `
                    -SourceScript (Join-Path $PSScriptRoot '../../security/Test-MarketplaceReleaseProvenance.ps1') `
                    -SignerWorkflow $script:SignerWorkflow `
                    -SignerDigest $script:SignerDigest 2>&1)
            $exitCode = $LASTEXITCODE
        }
        finally {
            $env:PATH = $previousPath
        }

        $exitCode | Should -Be 1
        ($output -join "`n") | Should -Match 'Attestation verification could not be completed'
    }

    It 'throws for operational or unclassified output: <Name>' -ForEach @(
        @{ Name = 'blank output'; Output = '' }
        @{ Name = 'HTTP 401'; Output = 'Error: HTTP 401: Bad credentials' }
        @{ Name = 'context deadline'; Output = 'Error: context deadline exceeded' }
        @{ Name = 'TUF verifier initialization'; Output = 'Error: failed to initialize GitHub verifier: failed to get TUF root' }
        @{ Name = 'unknown command failure'; Output = 'Error: an unrecognized command failure occurred' }
    ) {
        $script:AttestationMockOutput = $Output
        Mock gh {
            $global:LASTEXITCODE = 1
            return $script:AttestationMockOutput
        }

        { Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0' } |
            Should -Throw '*Attestation verification could not be completed*'
    }

    It 'returns a mismatch for explicit output: <Name>' -ForEach @(
        @{ Name = 'missing attestation'; Output = 'Error: No attestations found for subject'; Detail = 'no attestation exists' }
        @{ Name = 'Sigstore verification'; Output = 'Error: verifying with issuer "sigstore.dev"'; Detail = 'does not verify' }
        @{ Name = 'policy verification'; Output = "Error: Policy verification failed`nError: expected BuildSignerDigest to be abc, got def"; Detail = 'does not verify' }
    ) {
        $script:AttestationMockOutput = $Output
        Mock gh {
            $global:LASTEXITCODE = 1
            return $script:AttestationMockOutput
        }

        $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0'

        $result.Passed | Should -BeFalse
        $result.Detail | Should -Match ([regex]::Escape($Detail))
    }

    It 'preserves mixed accepted-signer outcomes: <Name>' -ForEach @(
        @{ Name = 'operational error followed by success'; SecondExitCode = 0; SecondOutput = 'Verification succeeded!'; Throws = $false }
        @{ Name = 'operational error followed by mismatch'; SecondExitCode = 1; SecondOutput = 'Error: verifying with issuer "sigstore.dev"'; Throws = $true }
    ) {
        $script:AttestationMixedSecondExitCode = $SecondExitCode
        $script:AttestationMixedSecondOutput = $SecondOutput
        Mock gh {
            $digest = $args[$args.IndexOf('--signer-digest') + 1]
            if ($digest -eq ('c' * 40)) {
                $global:LASTEXITCODE = 1
                return 'Error: HTTP 401: Bad credentials'
            }
            $global:LASTEXITCODE = $script:AttestationMixedSecondExitCode
            return $script:AttestationMixedSecondOutput
        }

        if ($Throws) {
            { Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0' } |
                Should -Throw '*Attestation verification could not be completed*'
        }
        else {
            $result = Test-PackageAttestation -FilePath 'hve-core-3.4.0.vsix' -Repository $script:Repository -AcceptedSigners $script:AcceptedSigners -SourceRef 'refs/tags/v3.4.0'
            $result.Passed | Should -BeTrue
            $result.SignerDigest | Should -Be $script:SignerDigest
        }
    }
}

Describe 'Marketplace release watch workflow' -Tag 'Unit' {
    BeforeAll {
        $script:WatchWorkflowPath = Join-Path $PSScriptRoot '../../../.github/workflows/marketplace-release-watch.yml'
        $script:WatchWorkflow = Get-Content -Raw -LiteralPath $script:WatchWorkflowPath | ConvertFrom-Yaml
        $script:VerifyJob = $script:WatchWorkflow['jobs']['verify-marketplace']
        $script:IssueJob = $script:WatchWorkflow['jobs']['open-mismatch-issue']
    }

    It 'uploads and consumes a mismatch report after failure without running on cancellation' {
        $uploadStep = @($script:VerifyJob['steps']) |
            Where-Object { [string]$_['name'] -eq 'Upload mismatch report' } |
            Select-Object -First 1
        $downloadStep = @($script:IssueJob['steps']) |
            Where-Object { [string]$_['name'] -eq 'Download mismatch report' } |
            Select-Object -First 1

        $uploadCondition = [string]$uploadStep['if']
        $uploadCondition | Should -Match ([regex]::Escape('!cancelled()'))
        $uploadCondition | Should -Match ([regex]::Escape("steps.outcome.outputs.status == 'mismatch'"))
        $uploadCondition | Should -Not -Match 'success\(\)'

        $issueCondition = [string]$script:IssueJob['if']
        $issueCondition | Should -Match ([regex]::Escape('!cancelled()'))
        $issueCondition | Should -Match ([regex]::Escape("needs.verify-marketplace.outputs.status == 'mismatch'"))
        $issueCondition | Should -Not -Match 'success\(\)'
        [string]$downloadStep['uses'] | Should -Match '^actions/download-artifact@'
        [string]$uploadStep['id'] | Should -Be 'upload-report'
        [string]$script:VerifyJob['outputs']['report-artifact-id'] |
            Should -Be '${{ steps.upload-report.outputs.artifact-id }}'
        [string]$downloadStep['with']['artifact-ids'] |
            Should -Be '${{ needs.verify-marketplace.outputs.report-artifact-id }}'
        @(([string]$uploadStep['with']['path'] -split "`n") | Where-Object { $_ }) |
            Should -Contain 'logs/marketplace-release-watch/report.json'
        @(([string]$uploadStep['with']['path'] -split "`n") | Where-Object { $_ }) |
            Should -Contain 'logs/marketplace-release-watch/issue-body.md'
        [string]$uploadStep['with']['if-no-files-found'] | Should -Be 'error'
    }

    It 'downloads the verifier attempt 1 artifact when only the issue writer retries at attempt 2' {
        $uploadStep = @($script:VerifyJob['steps']) |
            Where-Object { [string]$_['name'] -eq 'Upload mismatch report' } |
            Select-Object -First 1
        $downloadStep = @($script:IssueJob['steps']) |
            Where-Object { [string]$_['name'] -eq 'Download mismatch report' } |
            Select-Object -First 1
        $producerAttempt = 1
        $consumerAttempt = 2

        ([string]$uploadStep['with']['name'] -replace '\$\{\{\s*github\.run_attempt\s*\}\}', "$producerAttempt") |
            Should -Be 'marketplace-release-watch-report-1'
        $consumerAttempt | Should -Not -Be $producerAttempt
        [string]$downloadStep['with']['artifact-ids'] |
            Should -Be '${{ needs.verify-marketplace.outputs.report-artifact-id }}'
        [string]$downloadStep['with']['artifact-ids'] | Should -Not -Match 'github\.run_attempt'
    }

    It 'serializes an hourly read-only comparison with only the issue writer granted write access' {
        [string]$script:WatchWorkflow['on']['schedule'][0]['cron'] | Should -Be '17 * * * *'
        [string]$script:WatchWorkflow['concurrency']['group'] | Should -Be '${{ github.workflow }}'
        [string[]]@($script:VerifyJob['permissions'].Keys | Sort-Object) |
            Should -Be @('attestations', 'contents')
        [string]$script:VerifyJob['permissions']['contents'] | Should -BeExactly 'read'
        [string[]]@($script:IssueJob['permissions'].Keys | Sort-Object) |
            Should -Be @('contents', 'issues')
        [string]$script:IssueJob['permissions']['issues'] | Should -BeExactly 'write'
    }

    It 'saves state only after a completed comparison and isolates manual drills from real alerts' {
        $save = @($script:VerifyJob['steps'] |
                Where-Object { [string]$_['name'] -eq 'Save verification state' })[0]
        [string]$save['if'] |
            Should -Match ([regex]::Escape("steps.outcome.outputs.completed == 'true'"))
        [string]$save['if'] | Should -Match 'always\(\)'
        [string]$script:IssueJob['if'] |
            Should -Match ([regex]::Escape("needs.verify-marketplace.outputs.drill != 'true'"))
    }
}

Describe 'Compare-PackageContent' -Tag 'Unit' {
    BeforeAll {
        $script:ZipRoot = Join-Path $TestDrive 'zips'
        $script:Entries = @{
            'extension/package.json' = '{"name":"hve-core"}'
            'extension/readme.md'    = '# hve-core'
        }
        $script:Reference = New-TestZip -Path (Join-Path $script:ZipRoot 'reference.vsix') -Entries $script:Entries
    }

    It 'ignores container differences when the entries match' {
        $candidate = New-TestZip -Path (Join-Path $script:ZipRoot 'same.vsix') -Entries $script:Entries -Compression ([System.IO.Compression.CompressionLevel]::NoCompression)
        (Get-PackageSha256 -Path $candidate) | Should -Not -Be (Get-PackageSha256 -Path $script:Reference)
        @(Compare-PackageContent -ReferencePath $script:Reference -CandidatePath $candidate).Count | Should -Be 0
    }

    It 'reports an entry whose content changed' {
        $changed = @{ 'extension/package.json' = '{"name":"tampered"}'; 'extension/readme.md' = '# hve-core' }
        $candidate = New-TestZip -Path (Join-Path $script:ZipRoot 'changed.vsix') -Entries $changed
        $differences = @(Compare-PackageContent -ReferencePath $script:Reference -CandidatePath $candidate)
        $differences.Count | Should -Be 1
        $differences | Should -Contain 'content differs: extension/package.json'
    }

    It 'reports entries that exist on only one side' {
        $extra = @{ 'extension/package.json' = '{"name":"hve-core"}'; 'extension/readme.md' = '# hve-core'; 'extension/injected.js' = 'x' }
        $candidate = New-TestZip -Path (Join-Path $script:ZipRoot 'extra.vsix') -Entries $extra
        @(Compare-PackageContent -ReferencePath $script:Reference -CandidatePath $candidate) | Should -Contain 'only in Marketplace package: extension/injected.js'
        @(Compare-PackageContent -ReferencePath $candidate -CandidatePath $script:Reference) | Should -Contain 'only in attested release: extension/injected.js'
    }

    It 'preserves case-distinct ZIP entry names' {
        $archivePath = Join-Path $script:ZipRoot 'case-distinct.vsix'
        $archive = [System.IO.Compression.ZipFile]::Open(
            $archivePath,
            [System.IO.Compression.ZipArchiveMode]::Create
        )
        try {
            foreach ($name in @('extension/README.md', 'extension/readme.md')) {
                $entry = $archive.CreateEntry($name)
                $writer = [System.IO.StreamWriter]::new($entry.Open())
                try { $writer.Write($name) } finally { $writer.Dispose() }
            }
        }
        finally {
            $archive.Dispose()
        }

        $index = Get-PackageEntryIndex -Path $archivePath
        $index.Keys | Should -Contain 'extension/README.md'
        $index.Keys | Should -Contain 'extension/readme.md'
        $index.Count | Should -Be 2
    }

    It 'rejects duplicate ZIP entry names instead of overwriting their hashes' {
        $archivePath = Join-Path $script:ZipRoot 'duplicate.vsix'
        $archive = [System.IO.Compression.ZipFile]::Open(
            $archivePath,
            [System.IO.Compression.ZipArchiveMode]::Create
        )
        try {
            foreach ($value in @('first', 'second')) {
                $entry = $archive.CreateEntry('extension/package.json')
                $writer = [System.IO.StreamWriter]::new($entry.Open())
                try { $writer.Write($value) } finally { $writer.Dispose() }
            }
        }
        finally {
            $archive.Dispose()
        }

        { Get-PackageEntryIndex -Path $archivePath } |
            Should -Throw '*duplicate entry*'
    }
}

Describe 'Read-WatchState and Write-WatchState' -Tag 'Unit' {
    It 'round-trips verified records' {
        $path = Join-Path $TestDrive 'state/state.json'
        $record = New-VerifiedRecord -Version '3.4.0' -MarketplaceSha256 ('2' * 64) `
            -ReleaseAssetSha256 ('3' * 64)
        Write-WatchState -Path $path -Verified @{ '3.4.0' = $record }
        $state = Read-WatchState -Path $path
        $state.Keys | Should -Contain '3.4.0'
        $state['3.4.0']['marketplaceSha256'] | Should -Be ('2' * 64)
    }

    It 'ignores an unreadable state file' {
        $path = Join-Path $TestDrive 'corrupt-state.json'
        Set-Content -LiteralPath $path -Value '{not json' -Encoding utf8
        Mock Write-Warning {}
        $state = Read-WatchState -Path $path
        $state.Count | Should -Be 0
        Should -Invoke Write-Warning -Times 1 -Exactly
    }

    It 'ignores a state file with an unknown schema version' {
        $path = Join-Path $TestDrive 'future-state.json'
        Set-Content -LiteralPath $path -Value '{"schemaVersion":2,"verified":{"3.4.0":{}}}' -Encoding utf8
        Mock Write-Warning {}
        (Read-WatchState -Path $path).Count | Should -Be 0
        Should -Invoke Write-Warning -Times 1 -Exactly
    }

    It 'ignores a state file whose schema version is not an integer' {
        $path = Join-Path $TestDrive 'string-schema-state.json'
        Set-Content -LiteralPath $path -Value '{"schemaVersion":"1","verified":{}}' -Encoding utf8
        Mock Write-Warning {}
        (Read-WatchState -Path $path).Count | Should -Be 0
        Should -Invoke Write-Warning -Times 1 -Exactly
    }

    It 'ignores a null state root without indexing it' {
        $path = Join-Path $TestDrive 'null-state.json'
        Set-Content -LiteralPath $path -Value 'null' -Encoding utf8
        Mock Write-Warning {}
        (Read-WatchState -Path $path).Count | Should -Be 0
        Should -Invoke Write-Warning -Times 1 -Exactly
    }

    It 'warns and removes an invalid record while retaining valid peers' {
        $path = Join-Path $TestDrive 'partial-state.json'
        $valid = New-VerifiedRecord -Version '3.4.0' -MarketplaceSha256 ('4' * 64) `
            -ReleaseAssetSha256 ('5' * 64)
        $document = @{
            schemaVersion = 1
            verified = @{
                '3.4.0' = $valid
                '3.5.0' = @{ releaseTag = 'v3.5.0' }
            }
        }
        $document | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $path -Encoding utf8
        Mock Write-Warning {}

        $state = Read-WatchState -Path $path

        $state.Keys | Should -Contain '3.4.0'
        $state.Keys | Should -Not -Contain '3.5.0'
        Should -Invoke Write-Warning -Times 1 -Exactly
    }
}

Describe 'Invoke-MarketplaceReleaseWatch' -Tag 'Unit' {
    BeforeAll {
        $script:Scratch = Join-Path $TestDrive 'scratch'
    }

    BeforeEach {
        $script:MarketplaceFiles = @{}
        $script:ReleaseFiles = @{}
        $script:ReleaseIndexPayload = @{}
        $script:AttestationPassed = $true
        $script:GalleryPayload = $null
        $script:StatePath = Join-Path $TestDrive "state-$([guid]::NewGuid()).json"
        $script:AllowlistPath = Write-JsonFile -Path (Join-Path $TestDrive "allow-$([guid]::NewGuid()).json") -Value @{ versions = @() }
        $script:WorkDirectory = Join-Path $TestDrive "work-$([guid]::NewGuid())"

        Mock Invoke-MarketplaceGalleryQuery { return $script:GalleryPayload }
        Mock Get-GitHubReleaseIndex { return $script:ReleaseIndexPayload }
        Mock Save-MarketplacePackage {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
            Copy-Item -LiteralPath $script:MarketplaceFiles[$Version] -Destination $Path -Force
            return $Path
        }
        Mock Save-ReleaseAsset {
            New-Item -ItemType Directory -Force -Path $Directory | Out-Null
            $destination = Join-Path $Directory $AssetName
            Copy-Item -LiteralPath $script:ReleaseFiles[$Tag] -Destination $destination -Force
            return $destination
        }
        Mock Test-PackageAttestation {
            return [pscustomobject]@{
                Passed         = $script:AttestationPassed
                SignerWorkflow = $script:SignerWorkflow
                SignerDigest   = $script:SignerDigest
                Detail         = 'attestation does not verify against the accepted signer'
            }
        }
    }

    BeforeAll {
        function script:New-ScenarioVersion {
            param(
                [Parameter(Mandatory)][string]$Version,
                [switch]$PreRelease,
                [switch]$WithRelease,
                [switch]$SameBytes,
                [hashtable]$MarketplaceEntries = @{ 'extension/package.json' = '{"name":"hve-core"}' },
                [hashtable]$ReleaseEntries = @{ 'extension/package.json' = '{"name":"hve-core"}' },
                [string]$RecordedSha
            )
            $marketplacePath = New-TestZip -Path (Join-Path $script:Scratch "marketplace/$Version.vsix") -Entries $MarketplaceEntries -Compression ([System.IO.Compression.CompressionLevel]::NoCompression)
            $script:MarketplaceFiles[$Version] = $marketplacePath
            $sha = Get-PackageSha256 -Path $marketplacePath
            if ($WithRelease) {
                $tag = if ($PreRelease) { "prerelease-v$Version" } else { "v$Version" }
                if ($SameBytes) {
                    $script:ReleaseFiles[$tag] = $marketplacePath
                }
                else {
                    $script:ReleaseFiles[$tag] = New-TestZip -Path (Join-Path $script:Scratch "release/$Version.vsix") -Entries $ReleaseEntries
                }
                $script:ReleaseIndexPayload[$tag] = New-ReleaseSummary -Tag $tag -Assets @("hve-core-${Version}.vsix") -Prerelease $PreRelease.IsPresent
            }
            $recorded = $sha
            if ($RecordedSha) {
                $recorded = $RecordedSha
            }
            return @{ Version = $Version; PreRelease = $PreRelease.IsPresent; Sha = $recorded }
        }

        function script:Invoke-Watch {
            param(
                [string]$SimulateUnknownVersion = '',
                [string]$AllowlistFile = $script:AllowlistPath,
                [string]$AcceptedSignersFile = $script:SignersFile
            )
            Invoke-MarketplaceReleaseWatch -Repository $script:Repository -ExtensionId $script:ExtensionId `
                -AllowlistPath $AllowlistFile -AcceptedSignersPath $AcceptedSignersFile `
                -StatePath $script:StatePath -WorkDirectory $script:WorkDirectory `
                -SimulateUnknownVersion $SimulateUnknownVersion
        }
    }

    It 'verifies a new version whose entries match the attested release' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Status | Should -Be 'ok'
        $result.Outcomes[0].Outcome | Should -Be 'verified'
        $result.Outcomes[0].Method | Should -Be 'content-equivalent'
        $result.State['3.4.0']['releaseTag'] | Should -Be 'v3.4.0'
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly -ParameterFilter { $SourceRef -eq 'refs/tags/v3.4.0' }
    }

    It 'verifies a package directly when its bytes equal the release asset' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease -SameBytes
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Outcomes[0].Method | Should -Be 'direct'
        $result.Status | Should -Be 'ok'
    }

    It 'reports a version with no release without downloading its package' {
        $version = New-ScenarioVersion -Version '9.9.9'
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Status | Should -Be 'mismatch'
        $result.Mismatches[0].FailedCheck | Should -Be 'release-match'
        Should -Invoke Save-MarketplacePackage -Times 0 -Exactly
    }

    It 'fails with an error, not a mismatch, when the gallery query fails' {
        Mock Invoke-MarketplaceGalleryQuery { throw 'HTTP 503: Service Unavailable' }
        { Invoke-Watch } | Should -Throw '*HTTP 503*'
    }

    It 'adds a simulated version without hiding a real one' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch -SimulateUnknownVersion '99.0.0'
        $result.Status | Should -Be 'mismatch'
        $result.Mismatches.Count | Should -Be 1
        $result.Mismatches[0].Version | Should -Be '99.0.0'
        $result.Mismatches[0].Simulated | Should -BeTrue
        Should -Invoke Save-MarketplacePackage -Times 1 -Exactly
    }

    It 'rejects a simulated version that the listing already contains' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        { Invoke-Watch -SimulateUnknownVersion '3.4.0' } | Should -Throw '*already listed*'
    }

    It 'reports an allowlisted package whose Marketplace digest changed' {
        $version = New-ScenarioVersion -Version '3.3.1' -RecordedSha ('f' * 64)
        $allowlist = Write-JsonFile -Path (Join-Path $TestDrive "pin-$([guid]::NewGuid()).json") -Value @{ versions = @(@{ version = '3.3.1'; vsixSha256 = ('e' * 64); reason = 'Pinned for the test.' }) }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch -AllowlistFile $allowlist
        $result.Mismatches[0].FailedCheck | Should -Be 'allowlist-digest'
    }

    It 'does not download an allowlisted package whose digest matches its pin' {
        $version = New-ScenarioVersion -Version '3.3.1' -RecordedSha ('e' * 64)
        $allowlist = Write-JsonFile -Path (Join-Path $TestDrive "pin-$([guid]::NewGuid()).json") -Value @{ versions = @(@{ version = '3.3.1'; vsixSha256 = ('e' * 64); reason = 'Pinned for the test.' }) }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch -AllowlistFile $allowlist
        $result.Status | Should -Be 'ok'
        $result.Outcomes[0].Outcome | Should -Be 'allowlisted'
        Should -Invoke Save-MarketplacePackage -Times 0 -Exactly
    }

    It 'downloads an allowlisted package when Marketplace metadata omits the digest' {
        $version = New-ScenarioVersion -Version '3.3.1'
        $version.Sha = ''
        $pinnedSha = Get-PackageSha256 -Path $script:MarketplaceFiles['3.3.1']
        $allowlist = Write-JsonFile -Path (Join-Path $TestDrive "pin-$([guid]::NewGuid()).json") `
            -Value @{ versions = @(@{
                    version = '3.3.1'
                    vsixSha256 = $pinnedSha
                    reason = 'Pinned for the test.'
                }) }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $result = Invoke-Watch -AllowlistFile $allowlist

        $result.Status | Should -Be 'ok'
        $result.Outcomes[0].Outcome | Should -Be 'allowlisted'
        Should -Invoke Save-MarketplacePackage -Times 1 -Exactly
    }

    It 'reports a package whose entries differ from the attested release' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease -MarketplaceEntries @{ 'extension/package.json' = '{"name":"hve-core"}'; 'extension/injected.js' = 'x' }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Mismatches[0].FailedCheck | Should -Be 'content-match'
        Should -Invoke Test-PackageAttestation -Times 0 -Exactly
    }

    It 'reports an attestation that no accepted signer verifies' {
        $script:AttestationPassed = $false
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Mismatches[0].FailedCheck | Should -Be 'attestation'
    }

    It 'reports a download that never matches the Marketplace record after one retry' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease -RecordedSha ('d' * 64)
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Mismatches[0].FailedCheck | Should -Be 'package-digest'
        Should -Invoke Save-MarketplacePackage -Times 2 -Exactly
    }

    It 'reuses a recorded verification without downloading again' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease -SameBytes
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 $version.Sha `
            -PolicySha256 $policySha
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $script:ReleaseIndexPayload['v3.4.0'].AssetDigests['hve-core-3.4.0.vsix'] = $version.Sha
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Status | Should -Be 'ok'
        $result.Outcomes[0].Outcome | Should -Be 'previously-verified'
        Should -Invoke Save-MarketplacePackage -Times 0 -Exactly
        $result.State.ContainsKey('3.4.0') | Should -BeTrue
    }

    It 'fully re-verifies when the release asset name and gallery version are unchanged but the API digest changes' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $releasePath = $script:ReleaseFiles['v3.4.0']
        $cachedReleaseSha = Get-PackageSha256 -Path $releasePath
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 $cachedReleaseSha `
            -PolicySha256 $policySha
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $replacementSha = ($(if ($cachedReleaseSha[0] -ceq 'a') { 'b' } else { 'a' })) +
            $cachedReleaseSha.Substring(1)
        $script:ReleaseIndexPayload['v3.4.0'].AssetDigests['hve-core-3.4.0.vsix'] = $replacementSha
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $result = Invoke-Watch

        $result.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Save-MarketplacePackage -Times 1 -Exactly
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly
    }

    It 'discards and re-verifies an inconsistent cached direct record' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 ('8' * 64) `
            -PolicySha256 $policySha
        $record['method'] = 'direct'
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        Mock Write-Warning {}

        $result = Invoke-Watch

        $result.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Write-Warning -Times 1 -Exactly
        Should -Invoke Save-MarketplacePackage -Times 1 -Exactly
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly
    }

    It 'Re-resolves <Name> before accepting a cached verification' -ForEach @(
        @{ Name = 'a deleted release'; Mutation = 'deleted' }
        @{ Name = 'a draft release'; Mutation = 'draft' }
        @{ Name = 'a reversed release channel'; Mutation = 'channel' }
        @{ Name = 'a missing expected asset'; Mutation = 'asset' }
    ) {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 $version.Sha `
            -PolicySha256 $policySha
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $tag = 'v3.4.0'
        switch ($Mutation) {
            'deleted' { [void]$script:ReleaseIndexPayload.Remove($tag) }
            'draft' {
                $script:ReleaseIndexPayload[$tag] = New-ReleaseSummary -Tag $tag `
                    -Assets @('hve-core-3.4.0.vsix') -Draft $true
            }
            'channel' {
                $script:ReleaseIndexPayload[$tag] = New-ReleaseSummary -Tag $tag `
                    -Assets @('hve-core-3.4.0.vsix') -Prerelease $true
            }
            'asset' {
                $script:ReleaseIndexPayload[$tag] = New-ReleaseSummary -Tag $tag `
                    -Assets @('dependencies.spdx.json')
            }
        }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $result = Invoke-Watch

        $result.Outcomes[0].Outcome | Should -Be 'mismatch'
        $result.Outcomes[0].FailedCheck | Should -Be 'release-match'
        Should -Invoke Save-MarketplacePackage -Times 0 -Exactly
        Should -Invoke Test-PackageAttestation -Times 0 -Exactly
    }

    It 'reports a recorded verification whose Marketplace digest changed' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease -RecordedSha ('9' * 64)
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 ('8' * 64) -ReleaseAssetSha256 ('8' * 64) `
            -PolicySha256 $policySha
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $result = Invoke-Watch
        $result.Mismatches[0].FailedCheck | Should -Be 'verified-digest'
    }

    It 'Rechecks a cached record from an unaccepted signer pair' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 $version.Sha `
            -PolicySha256 $policySha
        $record['signerDigest'] = 'f' * 40
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $result = Invoke-Watch

        $result.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly
        $result.State['3.4.0'].signerDigest | Should -Be $script:SignerDigest
    }

    It 'Rechecks a stale cache key before comparing a changed stored digest' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $policySha = Get-WatchPolicyFingerprint -Version $version.Version `
            -Allowlist (Read-VersionAllowlist -Path $script:AllowlistPath) `
            -AcceptedSigners (Read-AcceptedSigner -Path $script:SignersFile)
        $record = New-VerifiedRecord -Version $version.Version `
            -MarketplaceSha256 $version.Sha -ReleaseAssetSha256 $version.Sha `
            -PolicySha256 $policySha
        $record['marketplaceSha256'] = '8' * 64
        Write-WatchState -Path $script:StatePath -Verified @{ '3.4.0' = $record }
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $result = Invoke-Watch

        $result.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly
        $result.State['3.4.0'].marketplaceSha256 | Should -Be $version.Sha
    }

    It 'uses downloaded SHA-256 across consecutive property-free gallery runs' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $version.Sha = ''
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)

        $first = Invoke-Watch
        Write-WatchState -Path $script:StatePath -Verified $first.State
        $second = Invoke-Watch

        $first.Outcomes[0].Outcome | Should -Be 'verified'
        $second.Outcomes[0].Outcome | Should -Be 'previously-verified'
        Should -Invoke Save-MarketplacePackage -Times 2 -Exactly
        Should -Invoke Test-PackageAttestation -Times 1 -Exactly
    }

    It 'fully rechecks unchanged bytes after the accepted signer policy changes' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $first = Invoke-Watch
        Write-WatchState -Path $script:StatePath -Verified $first.State

        $changedSigners = Write-JsonFile -Path (
            Join-Path $TestDrive "signers-$([guid]::NewGuid()).json"
        ) -Value @{
            signers = @(@{
                    signerWorkflow = $script:SignerWorkflow
                    digests = @($script:SignerDigest, ('a' * 40))
                })
        }
        $second = Invoke-Watch -AcceptedSignersFile $changedSigners

        $second.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Save-MarketplacePackage -Times 2 -Exactly
        Should -Invoke Test-PackageAttestation -Times 2 -Exactly
    }

    It 'Does not carry verification state across an allowlist interval' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $first = Invoke-Watch
        Write-WatchState -Path $script:StatePath -Verified $first.State

        $allowlist = Write-JsonFile -Path (
            Join-Path $TestDrive "allow-$([guid]::NewGuid()).json"
        ) -Value @{
            versions = @(@{
                    version = $version.Version
                    vsixSha256 = $version.Sha
                    reason = 'Temporary test allowlist interval.'
                })
        }
        $second = Invoke-Watch -AllowlistFile $allowlist
        $second.Outcomes[0].Outcome | Should -Be 'allowlisted'
        $second.State.ContainsKey($version.Version) | Should -BeFalse
        Write-WatchState -Path $script:StatePath -Verified $second.State

        $third = Invoke-Watch

        $third.Outcomes[0].Outcome | Should -Be 'verified'
        Should -Invoke Test-PackageAttestation -Times 2 -Exactly
    }

    It 'fully rechecks unchanged bytes when the channel and canonical tag change' {
        $version = New-ScenarioVersion -Version '3.4.0' -WithRelease
        $script:GalleryPayload = New-GalleryPayload -Versions @($version)
        $first = Invoke-Watch
        Write-WatchState -Path $script:StatePath -Verified $first.State

        $preReleaseVersion = @{ Version = '3.4.0'; PreRelease = $true; Sha = $version.Sha }
        $script:ReleaseFiles['prerelease-v3.4.0'] = $script:ReleaseFiles['v3.4.0']
        $script:ReleaseIndexPayload['prerelease-v3.4.0'] = New-ReleaseSummary `
            -Tag 'prerelease-v3.4.0' -Assets @('hve-core-3.4.0.vsix') -Prerelease $true
        $script:GalleryPayload = New-GalleryPayload -Versions @($preReleaseVersion)
        $second = Invoke-Watch

        $second.Outcomes[0].Outcome | Should -Be 'verified'
        $second.Outcomes[0].Channel | Should -Be 'PreRelease'
        Should -Invoke Test-PackageAttestation -Times 2 -Exactly
    }
}

Describe 'New-MismatchIssueBody' -Tag 'Unit' {
    It 'lists only the version, the failed check and the run link' {
        $mismatches = @([pscustomobject]@{ version = '1.0.0'; label = 'Matching GitHub release'; simulated = $false })
        $body = New-MismatchIssueBody -Mismatches $mismatches -RunUrl 'https://github.com/microsoft/hve-core/actions/runs/1'
        $body | Should -Be ("| Version | Failed check |`n| --- | --- |`n| 1.0.0 | Matching GitHub release |`n`nRun: https://github.com/microsoft/hve-core/actions/runs/1`n")
    }

    It 'marks a simulated version' {
        $mismatches = @([pscustomobject]@{ version = '99.0.0'; label = 'Matching GitHub release'; simulated = $true })
        $body = New-MismatchIssueBody -Mismatches $mismatches -RunUrl 'https://github.com/microsoft/hve-core/actions/runs/2'
        $body | Should -Match '\| 99\.0\.0 \(simulated\) \| Matching GitHub release \|'
    }

    It 'finalizes no report when writing a completed mismatch issue body fails' {
        $reportDirectory = Join-Path $TestDrive 'failed-report'
        $statePath = Join-Path $TestDrive 'failed-state.json'
        $mismatch = [pscustomobject]@{
            Version = '99.0.0'; Channel = 'Stable'; Outcome = 'mismatch'
            FailedCheck = 'release-match'; Detail = 'drill'; Method = ''
            ReleaseTag = 'v99.0.0'; Simulated = $true; Record = $null
        }
        $result = [pscustomobject]@{
            Status = 'mismatch'
            Drill = $false
            Outcomes = @($mismatch)
            Mismatches = @($mismatch)
            State = @{}
        }
        Mock Write-CIStepSummary {}
        Mock Write-WatchTextAtomically {
            if ((Split-Path -Leaf $Path) -ceq 'issue-body.md') {
                throw 'simulated issue body write failure'
            }
        }

        {
            Write-WatchResultOutputs -Result $result -StatePath $statePath `
                -ReportDirectory $reportDirectory -Repository $script:Repository `
                -ExtensionId $script:ExtensionId
        } | Should -Throw '*simulated issue body write failure*'
        Test-Path -LiteralPath (Join-Path $reportDirectory 'report.json') | Should -BeFalse
        Should -Invoke Write-WatchTextAtomically -Times 0 -Exactly -ParameterFilter {
            (Split-Path -Leaf $Path) -ceq 'report.json'
        }
    }

    It 'marks report output as a non-deliverable manual drill' {
        $mismatch = [pscustomobject]@{
            Version = '99.0.0'; Channel = 'Stable'; Outcome = 'mismatch'
            FailedCheck = 'release-match'; Detail = 'drill'; Method = ''
            ReleaseTag = 'v99.0.0'; Simulated = $true; Record = $null
        }
        $result = [pscustomobject]@{
            Status = 'mismatch'; Drill = $true; Outcomes = @($mismatch)
            Mismatches = @($mismatch); State = @{}
        }

        $report = ConvertTo-WatchReport -Result $result -Repository $script:Repository `
            -ExtensionId $script:ExtensionId

        $report.drill | Should -BeTrue
        $report.issueTitle | Should -Be 'Marketplace verification mismatch'
    }
}
