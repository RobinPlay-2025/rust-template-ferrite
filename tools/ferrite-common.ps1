# Shared constants and functions for the scripts in tools/.
# Sources of the server and Carbon, SteamCMD helpers, managed assembly detection.
# Keep this file ASCII-only: Windows PowerShell 5.1 reads BOM-less files as ANSI.

$FerriteSteamAppId = 258550
$FerriteSteamBranch = 'new-engine'
$FerriteSteamCmdUrl = 'https://steamcdn-a.akamaihd.net/client/installer/steamcmd.zip'
$FerriteCarbonRepository = 'CarbonCommunity/Carbon'
# Carbon build for Windows on Ferrite, matching the source RSM uses: the rustbeta staging release,
# Minimal variant. The tag is pinned explicitly; Carbon re-uploads new builds under the same tag,
# so change detection keeps working through the asset sha256. The Vanilla variant is excluded:
# it has no Carbon.Oxide package.
$FerriteCarbonTag = 'rustbeta_staging_ferrite_build'
$FerriteCarbonAssetPattern = '^Carbon\.Windows\.Minimal\.Ferrite\.zip$'
# Oxide for Ferrite ships a single artifact without a version in its name; the ETag header is the
# only cheap change indicator (a HEAD request instead of downloading the whole zip).
$FerriteOxideUrl = 'https://downloads.oxidemod.com/artifacts/Oxide.Rust/ferrite/Oxide.Rust.zip'
$FerriteVersionFileName = 'ferrite-version.json'
$FerriteRepositoryRoot = Split-Path $PSScriptRoot -Parent

function Initialize-FerriteTls {
    # Windows PowerShell 5.1 does not enable TLS 1.2 by default, while GitHub requires it.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
}

function New-FerriteWorkDir {
    $path = Join-Path ([IO.Path]::GetTempPath()) ('rust-template-ferrite-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $path | Out-Null
    $path
}

function Invoke-Download {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$Sha256
    )
    & curl.exe --fail --silent --show-error --location --output $Path $Url
    if ($LASTEXITCODE -ne 0) {
        throw "Download failed: $Url"
    }
    if ($Sha256) {
        $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actual -ne $Sha256) {
            throw "SHA-256 mismatch for $(Split-Path $Path -Leaf): expected $Sha256, got $actual"
        }
    }
}

function Expand-ZipTo {
    param(
        [Parameter(Mandatory = $true)][string]$ZipPath,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    # Extracts over existing files and keeps archive entries inside the destination folder.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $root = [IO.Path]::GetFullPath($Destination).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $archive = [IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $archive.Entries) {
            $target = [IO.Path]::GetFullPath((Join-Path $root $entry.FullName))
            if (-not $target.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
                throw "Archive entry leaves the destination folder: $($entry.FullName)"
            }
            if ($entry.FullName.EndsWith('/')) {
                New-Item -ItemType Directory -Force -Path $target | Out-Null
                continue
            }
            $directory = Split-Path $target -Parent
            if (-not (Test-Path -LiteralPath $directory)) {
                New-Item -ItemType Directory -Force -Path $directory | Out-Null
            }
            if (Test-Path -LiteralPath $target) {
                Remove-Item -LiteralPath $target -Force
            }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target)
        }
    }
    finally {
        $archive.Dispose()
    }
}

function Test-ManagedAssembly {
    param([Parameter(Mandatory = $true)][string]$Path)
    # Native DLLs produce MSBuild warnings as references, so only .NET assemblies are stored in the repository.
    try {
        $null = [Reflection.AssemblyName]::GetAssemblyName($Path)
        $true
    }
    catch {
        $false
    }
}

function Invoke-GitHubApi {
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [string]$GitHubToken
    )
    $headers = @{
        'User-Agent' = 'rust-template-ferrite'
        'Accept'     = 'application/vnd.github+json'
    }
    if ($GitHubToken) {
        $headers['Authorization'] = "Bearer $GitHubToken"
    }
    Invoke-RestMethod -Method Get -Uri $Uri -Headers $headers
}

function Find-FerriteCarbonAsset {
    param([string]$GitHubToken)
    # The pinned rustbeta staging release is the only source. Carbon re-uploads the asset under
    # the same tag, so the sha256 keeps serving as the change indicator.
    $release = Invoke-GitHubApi -Uri "https://api.github.com/repos/$FerriteCarbonRepository/releases/tags/$([Uri]::EscapeDataString($FerriteCarbonTag))" -GitHubToken $GitHubToken
    foreach ($asset in $release.assets) {
        if ($asset.name -notmatch $FerriteCarbonAssetPattern) {
            continue
        }
        $sha256 = $null
        if ($asset.digest) {
            $sha256 = $asset.digest -replace '^sha256:', ''
        }
        return [pscustomobject]@{
            Tag    = $release.tag_name
            Name   = $asset.name
            Sha256 = $sha256
        }
    }
    throw "No Carbon release asset matching '$FerriteCarbonAssetPattern' was found in the release '$FerriteCarbonTag' of $FerriteCarbonRepository."
}

function Install-SteamCmd {
    param([Parameter(Mandatory = $true)][string]$Path)
    $exe = Join-Path $Path 'steamcmd.exe'
    if (Test-Path -LiteralPath $exe) {
        return $exe
    }
    $work = New-FerriteWorkDir
    try {
        $zip = Join-Path $work 'steamcmd.zip'
        Invoke-Download -Url $FerriteSteamCmdUrl -Path $zip
        Expand-ZipTo -ZipPath $zip -Destination $Path
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    if (-not (Test-Path -LiteralPath $exe)) {
        throw "steamcmd.exe is missing after extracting $FerriteSteamCmdUrl"
    }
    $exe
}

function Invoke-SteamCmd {
    param(
        [Parameter(Mandatory = $true)][string]$SteamCmdPath,
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$LogPath,
        [TimeSpan]$Timeout = (New-TimeSpan -Minutes 30)
    )
    $quoted = foreach ($argument in $Arguments) {
        if ($argument -match '\s') { '"' + $argument + '"' } else { $argument }
    }
    $errorLog = "$LogPath.err"
    $process = Start-Process -FilePath $SteamCmdPath -ArgumentList $quoted -NoNewWindow -PassThru -RedirectStandardOutput $LogPath -RedirectStandardError $errorLog
    if (-not $process.WaitForExit($Timeout.TotalMilliseconds)) {
        $process.Kill()
        throw "SteamCMD did not finish in $Timeout. Log: $LogPath"
    }
    $text = ''
    foreach ($file in $LogPath, $errorLog) {
        if (Test-Path -LiteralPath $file) {
            $text += [IO.File]::ReadAllText($file) + "`n"
        }
    }
    $text
}

function Get-SteamBranchBuildId {
    param(
        [Parameter(Mandatory = $true)][string]$SteamCmdPath,
        [int]$AppId,
        [string]$Branch
    )
    # UpToDateCheck reports build IDs of the public branch only, so the build ID comes from SteamCMD app info.
    $work = New-FerriteWorkDir
    try {
        $log = Join-Path $work 'app-info.log'
        $arguments = @('+login', 'anonymous', '+app_info_update', '1', '+app_info_print', "$AppId", '+quit')
        $null = Invoke-SteamCmd -SteamCmdPath $SteamCmdPath -Arguments $arguments -LogPath $log -Timeout (New-TimeSpan -Minutes 10)
        if (-not (Test-Path -LiteralPath $log)) {
            throw "SteamCMD produced no app info for $AppId."
        }
        $text = [IO.File]::ReadAllText($log) -replace '[^\x20-\x7E]', ' '
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
    $pattern = '"branches"\s*\{.*?"' + [regex]::Escape($Branch) + '"\s*\{\s*"buildid"\s+"(\d+)"'
    $match = [regex]::Match($text, $pattern)
    if (-not $match.Success) {
        throw "Branch '$Branch' was not found in the Steam app info of $AppId."
    }
    $match.Groups[1].Value
}

function Get-SteamManifestBuildId {
    param([string]$ManifestPath)
    if (-not (Test-Path -LiteralPath $ManifestPath)) {
        return $null
    }
    $match = Select-String -LiteralPath $ManifestPath -Pattern '"buildid"\s+"(\d+)"' | Select-Object -First 1
    if ($match) {
        $match.Matches[0].Groups[1].Value
    }
    else {
        $null
    }
}

function Get-OxideFerriteVersion {
    param([Parameter(Mandatory = $true)][string]$ServerPath)
    # Oxide for Ferrite ships oxide/.oxide/Oxide.Rust.dll with the full version
    # ("2.0.8157-ferrite+<sha>") in ProductVersion.
    $dll = Join-Path $ServerPath 'oxide/.oxide/Oxide.Rust.dll'
    if (-not (Test-Path -LiteralPath $dll)) {
        return 'unknown'
    }
    (Get-Item -LiteralPath $dll).VersionInfo.ProductVersion
}

function Get-OxideFerriteLatest {
    # Resolves the current Oxide for Ferrite artifact. The download URL is fixed, so the change
    # indicator is the ETag of the artifact (and Last-Modified as a human-readable fallback).
    $headers = @{ 'User-Agent' = 'rust-template-ferrite' }
    $response = Invoke-WebRequest -Method Head -Uri $FerriteOxideUrl -Headers $headers
    # Header values can be single strings or arrays depending on the PowerShell version.
    $etag = @($response.Headers['ETag'])[0]
    if ($etag) {
        $etag = ([string]$etag).Trim('"')
    }
    if (-not $etag) {
        throw "The Oxide artifact at $FerriteOxideUrl did not report an ETag header."
    }
    $lastModified = @($response.Headers['Last-Modified'])[0]
    if ($lastModified) {
        try {
            $lastModified = ([DateTime]::Parse($lastModified, [Globalization.CultureInfo]::InvariantCulture)).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
        catch {
            # Keep the raw header when it does not parse; the ETag remains the identifier.
        }
    }
    [pscustomobject]@{
        url          = $FerriteOxideUrl
        etag         = $etag
        lastModified = $lastModified
    }
}

function Get-FerriteLatest {
    param(
        [Parameter(Mandatory = $true)][string]$SteamCmdPath,
        [string]$GitHubToken
    )
    $asset = Find-FerriteCarbonAsset -GitHubToken $GitHubToken
    [pscustomobject]@{
        steam  = [pscustomobject]@{
            appId   = $FerriteSteamAppId
            branch  = $FerriteSteamBranch
            buildId = Get-SteamBranchBuildId -SteamCmdPath $SteamCmdPath -AppId $FerriteSteamAppId -Branch $FerriteSteamBranch
        }
        carbon = [pscustomobject]@{
            tag    = $asset.Tag
            asset  = $asset.Name
            sha256 = $asset.Sha256
        }
    }
}

function Write-FerriteVersionFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)]$Steam,
        [Parameter(Mandatory = $true)]$Carbon,
        $Oxide
    )
    # Single writer for ferrite-version.json: every sync script passes the sections it knows and
    # the file always keeps the full set (steam, carbon, oxide). The JSON is assembled by hand so
    # that Windows PowerShell 5.1 and PowerShell 7 produce identical files.
    $lines = @(
        '{',
        '  "steam": {',
        "    `"appId`": $($Steam.appId),",
        "    `"branch`": `"$($Steam.branch)`",",
        "    `"buildId`": `"$($Steam.buildId)`"",
        '  },',
        '  "carbon": {',
        "    `"tag`": `"$($Carbon.tag)`",",
        "    `"asset`": `"$($Carbon.asset)`",",
        "    `"sha256`": `"$($Carbon.sha256)`",",
        "    `"version`": `"$($Carbon.version)`"",
        '  }'
    )
    if ($Oxide) {
        $lines += @(
            ',',
            '  "oxide": {',
            "    `"url`": `"$($Oxide.url)`",",
            "    `"etag`": `"$($Oxide.etag)`",",
            "    `"version`": `"$($Oxide.version)`""
        )
        if ($Oxide.lastModified) {
            $lines += "    `"lastModified`": `"$($Oxide.lastModified)`""
        }
        $lines += '  }'
    }
    $lines += '}'
    [IO.File]::WriteAllText($Path, (($lines -join "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
}

function Sync-ManagedAssemblies {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [switch]$Recurse
    )
    # Copies managed DLLs and removes from the target those that are no longer present in the source.
    $source = (Get-Item -LiteralPath $SourcePath).FullName.TrimEnd('\')
    $target = (Get-Item -LiteralPath $TargetPath).FullName.TrimEnd('\')
    $options = @{ LiteralPath = $source; Filter = '*.dll'; File = $true }
    if ($Recurse) {
        $options.Recurse = $true
    }
    $keep = @{}
    $updated = 0
    foreach ($file in Get-ChildItem @options | Where-Object { Test-ManagedAssembly -Path $_.FullName }) {
        $relative = $file.FullName.Substring($source.Length).TrimStart('\')
        $keep[$relative] = $true
        $destination = Join-Path $target $relative
        $same = (Test-Path -LiteralPath $destination) -and ((Get-FileHash -LiteralPath $file.FullName).Hash -eq (Get-FileHash -LiteralPath $destination).Hash)
        if ($same) {
            continue
        }
        $directory = Split-Path $destination -Parent
        if (-not (Test-Path -LiteralPath $directory)) {
            New-Item -ItemType Directory -Force -Path $directory | Out-Null
        }
        Copy-Item -LiteralPath $file.FullName -Destination $destination -Force
        $updated++
    }
    $options.LiteralPath = $target
    $removed = 0
    foreach ($file in Get-ChildItem @options) {
        $relative = $file.FullName.Substring($target.Length).TrimStart('\')
        if ($keep.ContainsKey($relative)) {
            continue
        }
        Remove-Item -LiteralPath $file.FullName -Force
        $removed++
    }
    Write-Host "$(Split-Path $target -Leaf): $updated updated, $removed removed, $($keep.Count) managed assemblies"
}
