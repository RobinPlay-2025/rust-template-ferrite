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

# The JSON is written by hand so that Windows PowerShell 5.1 and PowerShell 7 produce identical files.
$json = @"
{
  "steam": {
    "appId": $FerriteSteamAppId,
    "branch": "$FerriteSteamBranch",
    "buildId": "$buildId"
  },
  "carbon": {
    "tag": "$tag",
    "asset": "$asset",
    "sha256": "$sha256",
    "version": "$version"
  }
}
"@
$versionFile = Join-Path $Destination $FerriteVersionFileName
[IO.File]::WriteAllText($versionFile, (($json -replace "`r`n", "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
Write-Host "Version file: $versionFile"
