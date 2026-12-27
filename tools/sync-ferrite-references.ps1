<#
    Copies the managed assemblies needed to compile plugins from a server installation into the
    repository: bin/*.dll and carbon/managed/**/*.dll. Writes ferrite-version.json.
    Plugins, configs, data and logs of the server are never copied.
#>
param(
    [Parameter(Mandatory = $true)][string]$ServerPath,
    [string]$Destination,
    # Latest builds reported by check-ferrite-updates.ps1; when omitted, the version file gets what
    # could be read from the installation itself.
    [string]$LatestJson
)

. (Join-Path $PSScriptRoot 'ferrite-common.ps1')
$ErrorActionPreference = 'Stop'

$ServerPath = (Get-Item -LiteralPath $ServerPath).FullName.TrimEnd('\')
if (-not $Destination) {
    $Destination = $FerriteRepositoryRoot
}
if (-not (Test-Path -LiteralPath $Destination)) {
    New-Item -ItemType Directory -Path $Destination | Out-Null
}
$Destination = (Get-Item -LiteralPath $Destination).FullName.TrimEnd('\')

foreach ($file in 'bin/Assembly-CSharp.dll', 'carbon/managed/Carbon.dll') {
    if (-not (Test-Path -LiteralPath (Join-Path $ServerPath $file) -PathType Leaf)) {
        throw "Ferrite server file is missing: $file"
    }
}

$bin = Join-Path $Destination 'bin'
$managed = Join-Path $Destination 'carbon/managed'
New-Item -ItemType Directory -Force -Path $bin, $managed | Out-Null
Sync-ManagedAssemblies -SourcePath (Join-Path $ServerPath 'bin') -TargetPath $bin
Sync-ManagedAssemblies -SourcePath (Join-Path $ServerPath 'carbon/managed') -TargetPath $managed -Recurse

$latest = $null
if ($LatestJson) {
    $latest = $LatestJson | ConvertFrom-Json
}
$buildId = Get-SteamManifestBuildId -ManifestPath (Join-Path $ServerPath "steamapps/appmanifest_$($FerriteSteamAppId).acf")
if (-not $buildId) {
    $buildId = $latest.steam.buildId
}
$tag = $latest.carbon.tag
$asset = $latest.carbon.asset
$sha256 = $latest.carbon.sha256
$version = (Get-Item -LiteralPath (Join-Path $ServerPath 'carbon/managed/Carbon.dll')).VersionInfo.ProductVersion

# The oxide section carries the last synced Oxide version and artifact etag. When Oxide is
# installed on the server its version is read from the installation and the etag comes from the
# fresh check; otherwise the section is preserved so a plain Carbon sync must not erase it
# (sync-oxide-references.ps1 keeps it up to date).
$versionFile = Join-Path $Destination $FerriteVersionFileName
$oxide = $null
if (Test-Path -LiteralPath (Join-Path $ServerPath 'oxide/.oxide/Oxide.Rust.dll')) {
    $latestUrl = $FerriteOxideUrl
    $latestEtag = $null
    if ($LatestJson -and $latest.oxide) {
        $latestUrl = $latest.oxide.url
        $latestEtag = $latest.oxide.etag
    }
    $oxide = [pscustomobject]@{
        url     = $latestUrl
        etag    = $latestEtag
        version = Get-OxideFerriteVersion -ServerPath $ServerPath
    }
}
elseif (Test-Path -LiteralPath $versionFile) {
    $existing = Get-Content -LiteralPath $versionFile -Raw | ConvertFrom-Json
    if ($existing.oxide) {
        $oxide = [pscustomobject]@{
            url          = $existing.oxide.url
            etag         = $existing.oxide.etag
            lastModified = $existing.oxide.lastModified
            version      = $existing.oxide.version
        }
    }
}

$steamSection = [pscustomobject]@{ appId = $FerriteSteamAppId; branch = $FerriteSteamBranch; buildId = $buildId }
$carbonSection = [pscustomobject]@{ tag = $tag; asset = $asset; sha256 = $sha256; version = $version }
Write-FerriteVersionFile -Path $versionFile -Steam $steamSection -Carbon $carbonSection -Oxide $oxide
Write-Host "Version file: $versionFile"
